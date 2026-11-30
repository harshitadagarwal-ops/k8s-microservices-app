# dev-aks — AKS

Single-node-pool AKS cluster for the kube-pilot estate, managed by the Terraform
in this folder.

| Item | Value |
|---|---|
| Subscription | `fa278a85-3b0f-498c-9c49-80f32f3326aa` (Azure subscription 1) |
| Tenant | `avykaincoutlook.onmicrosoft.com` (`a1199515-1806-4cf2-bbb3-717ed7eaebc2`) |
| Resource group | `rg-hackathon-Kube-pilot` (pre-existing, not managed by Terraform) |
| Cluster | `dev-aks`, region `eastus2`, Free tier |
| Kubernetes | 1.35 |
| Node pool | `system`, 2 x `Standard_D2s_v7` |
| Networking | Azure CNI, Azure network policy |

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

# scale the node pool (quota: 10 vCPUs in the Dsv7 family; each node uses 2)
az aks scale -g rg-hackathon-Kube-pilot -n dev-aks --node-count 3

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

Then confirm `aks-delegate` shows **Connected** in Harness -> Delegates. In a
Kubernetes connector, choose "Use the credentials of a specific Harness
Delegate" and select the `aks-delegate` selector. The existing connector is
`dev-aks-connector` (id `devaksconnector`), selector `aks-delegate`.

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
  subscription in `eastus2`. `Standard_D2s_v7` works.
- **Terraform does not register providers** (`resource_provider_registrations = "none"`),
  because the account only has rights on the resource group.
- **`argocd/dev-aks/apps.yaml`** still points at a placeholder server URL. The
  real API server is the `fqdn` from `az aks show` (`https://<fqdn>:443`).
