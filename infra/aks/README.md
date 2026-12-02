# dev-aks — AKS

Single-node-pool AKS cluster for the kube-pilot estate, managed by the Terraform
in this folder.

| Item | Value |
|---|---|
| Subscription | `fa278a85-3b0f-498c-9c49-80f32f3326aa` (Azure subscription 1) |
| Tenant | `avykaincoutlook.onmicrosoft.com` (`a1199515-1806-4cf2-bbb3-717ed7eaebc2`) |
| Resource group | `rg-hackathon-Kube-pilot` (pre-existing, not managed by Terraform) |
| Cluster | `dev-aks`, region `eastus2`, **Premium tier + AKSLongTermSupport** |
| Kubernetes | 1.32 (LTS-only in `eastus2`, so Premium is mandatory) |
| Node pool | `system`, `Standard_D2as_v7` (2 vCPU / 8 GiB), autoscaled 1..2, 64 GB OS disk |
| Networking | Azure CNI, Azure network policy |

All values come from `terraform.tfvars`. To move to a standard-support version
(>= 1.34) set `sku_tier = "Free"`, `support_plan = "KubernetesOfficial"` and the new
`kubernetes_version`.

## Cost (read this before leaving it running)

Approximate East US 2 list prices (Azure retail API, Nov 2026):

| Item | Rate | ~Per month (730 h) |
|---|---|---|
| Premium / LTS tier fee | $0.60/hr | ~$438 |
| `Standard_D2as_v7` node (x1 idle, x2 when scaled out) | $0.0908/hr each | ~$66 each |
| 64 GB OS disk + Standard SSD PVC + LB/public IP | small | a few $ |

**The tier fee is the dominant cost, not the nodes.** So:

- **Stop the cluster whenever you are not using it** (`az aks stop`, below). Compute
  stops billing. I have not verified whether the Premium tier fee also pauses while
  stopped, so check the first bill. If it does not, destroy instead of stop between
  sessions (`terraform destroy` ~4 min, `apply` ~6 min).
- Nodes autoscale 1..2 and scale down after 5 idle minutes.
- No Container Insights / Log Analytics / Defender is enabled (they bill per GB).
- Spot nodes are not used: this subscription has only 3 Spot vCPUs in `eastus2`, the
  system pool cannot be Spot, and MySQL must not be on Spot. The app chart also has
  no Spot tolerations.

## Current state (2026-12-01): shared cluster, NOT managed by this Terraform

`dev-aks` already exists in Azure. A teammate created it with the same settings as
`terraform.tfvars`, and it is in use (Harness `kubernetes-delegate`, a `reporting`
cronjob, `harness-preflight` RBAC). This folder's Terraform state is empty, so:

- **Do not run `terraform apply` or `terraform destroy` here.** `apply` fails because
  the name is taken, and `destroy` of an imported cluster would delete the teammate's
  workloads. To manage it from here, `terraform import` it first and agree it with the
  teammate.
- Just connect with `az aks get-credentials` (section 2) and use it.
- The Harness connector `dev-aks-connector` selects the delegate `kubernetes-delegate`
  (the one running on the cluster). The `aks-delegate` described in section 4 no longer
  exists; section 4 is only needed if you ever install your own delegate.
- The cost note below still applies: Premium/LTS is about $0.60/hr, so ask the owner
  before stopping the cluster.

## Layout

```
main.tf               provider, existing resource group (data source), AKS cluster
variables.tf          inputs (subscription, RG, cluster name, version, VM size, node count)
outputs.tf            cluster name/id and the get-credentials command
delegate-values.yaml  Helm values for the Harness delegate (no token)
README.md             this file
```

State is **local** (`terraform.tfstate`, git-ignored). Only the machine that ran
`apply` can manage the cluster until a remote backend is configured.

## Prerequisites

- Azure CLI, `kubectl`, `helm`, Terraform >= 1.6
- Access: **Contributor** and **Azure Kubernetes Service Cluster Admin Role** on
  `rg-hackathon-Kube-pilot`
- Subscription provider `Microsoft.ContainerService` registered (already done)

## 1. Log in and select the subscription

```powershell
az login --tenant avykaincoutlook.onmicrosoft.com
# no browser opens? use:
az login --tenant avykaincoutlook.onmicrosoft.com --use-device-code

az account set --subscription fa278a85-3b0f-498c-9c49-80f32f3326aa
az account show --query "{sub:id,tenant:tenantId,user:user.name}" -o table
```

## 2. Connect kubectl

```powershell
az aks get-credentials -g rg-hackathon-Kube-pilot -n dev-aks --overwrite-existing
kubectl config current-context     # dev-aks
kubectl get nodes -o wide
```

Azure Cloud Shell (portal `>_` icon) is already logged in, so only the
`get-credentials` line is needed there.

## 3. Everyday commands

```powershell
# cluster health
kubectl get nodes
kubectl get pods -A
kubectl top nodes                         # needs metrics-server (installed by AKS)
kubectl get events -A --sort-by=.lastTimestamp | Select-Object -Last 20

# work in a namespace
kubectl create namespace demo
kubectl -n demo get all
kubectl -n demo logs deploy/<name> --tail=100 -f
kubectl -n demo describe pod <pod>
kubectl -n demo exec -it <pod> -- sh

# deploy the app chart
helm upgrade -i three-tier ../../charts/three-tier -n demo --create-namespace

# switch between clusters (EKS / AKS contexts live in the same kubeconfig)
kubectl config get-contexts
kubectl config use-context dev-aks
```

### Cluster operations (Azure CLI)

```powershell
# status, version, FQDN
az aks show -g rg-hackathon-Kube-pilot -n dev-aks `
  --query "{state:provisioningState,power:powerState.code,k8s:kubernetesVersion,fqdn:fqdn}" -o table

# stop / start to save cost (control plane and nodes stop billing compute)
az aks stop  -g rg-hackathon-Kube-pilot -n dev-aks
az aks start -g rg-hackathon-Kube-pilot -n dev-aks

# node count is managed by the autoscaler (min/max in terraform.tfvars).
# To change the range without Terraform:
az aks nodepool update -g rg-hackathon-Kube-pilot --cluster-name dev-aks -n system `
  --update-cluster-autoscaler --min-count 1 --max-count 3   # quota: 10 vCPUs, 2 per node

# available upgrades
az aks get-upgrades -g rg-hackathon-Kube-pilot -n dev-aks -o table
```

For anything that changes the cluster spec (version, VM size, node count), edit
`variables.tf` and run Terraform instead, so state stays in sync:

```powershell
terraform plan
terraform apply
```

## 4. Install the Harness delegate

The delegate runs as a pod in namespace `harness-delegate-ng` and shows up in
Harness as `aks-delegate` (tag `dev-aks`), project `Team_KubePilots`.

The token is a secret and is never committed. This delegate uses the
project-scoped token `aks-delegate-token`. Harness only shows a token's value
when it is created, so for a reinstall either reuse the value you saved or create
a new token in `Team_KubePilots` -> Project Settings -> Delegates -> Tokens
(or New Delegate). The Harness API key in `.env` can also create one.

Status: installed on 2026-11-30 and **Connected** in Harness.

```powershell
$env:HARNESS_DELEGATE_TOKEN = '<token from Harness UI>'

helm repo add harness-delegate https://app.harness.io/storage/harness-download/delegate-helm-chart/
helm repo update harness-delegate

helm upgrade -i aks-delegate harness-delegate/harness-delegate-ng `
  --namespace harness-delegate-ng --create-namespace `
  -f delegate-values.yaml `
  --set delegateToken="$env:HARNESS_DELEGATE_TOKEN"
```

Verify:

```powershell
kubectl -n harness-delegate-ng rollout status deploy/aks-delegate
kubectl -n harness-delegate-ng get pods
kubectl -n harness-delegate-ng logs deploy/aks-delegate --tail=50
```

Then confirm the delegate shows **Connected** in Harness -> Delegates. In a
Kubernetes connector, choose "Use the credentials of a specific Harness
Delegate" and select the delegate's name as the selector. The existing connector is
`dev-aks-connector` (id `devaksconnector`), selector `kubernetes-delegate` (the
teammate's delegate on the cluster; it was `aks-delegate` before 2026-12-01).

Remove it:

```powershell
helm uninstall aks-delegate -n harness-delegate-ng
kubectl delete namespace harness-delegate-ng
```

## 5. Recreate or destroy the cluster

```powershell
terraform init
terraform apply      # ~6 minutes
terraform destroy    # removes only the cluster; the resource group stays
```

## Gotchas

- **`AuthorizationFailed` on `az` calls:** you are logged in to the wrong tenant.
  `az account show` must report tenant `a1199515-…`, not `94716c18-…`.
- **`MissingSubscriptionRegistration` on apply:** someone with subscription-level
  rights must run `az provider register --namespace Microsoft.ContainerService`.
- **VM size errors:** `DSv5` has zero quota here and `D2s_v3` is blocked for this
  subscription in `eastus2`. `Standard_D2as_v7` (cheapest 8 GiB size) works; the
  4 GiB `*l*` sizes are too small for the delegate plus AKS system pods.
- **`LTS requires Premium` / version rejected:** 1.31, 1.32 and 1.33 are LTS-only in
  `eastus2`; they need `sku_tier = "Premium"` and `support_plan = "AKSLongTermSupport"`.
- **Terraform does not register providers** (`resource_provider_registrations = "none"`),
  because the account only has rights on the resource group.
- **`argocd/dev-aks/apps.yaml`** still points at a placeholder server URL. The
  real API server is the `fqdn` from `az aks show` (`https://<fqdn>:443`).
