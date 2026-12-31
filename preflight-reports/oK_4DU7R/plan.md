# Kubernetes upgrade plan: 1.32 -> 1.37 (EKS, kube-pilot, prod-eks)

Scan oK_4DU7RTMqcUG_a0HsVpQ. Plan only — nothing in the live cluster was changed.

## Readiness

- Zone: **AMBER** (needs the PR below reviewed and merged)
- Score: initial 55 / 100, projected 100 / 100 after the fixes in the pull request
- Deduction: "removed API in use" category, capped at 45 points (9 distinct removed
  apiVersion/kind findings in the cloned repo, 15 pts each, 135 nominal -> capped at 45). VERIFIED
  from the repo grep against the generated Kubernetes deprecation map.
- Live cluster `deprecated_apis.json` (client-requested removed/deprecated API calls) was empty —
  VERIFIED, no evidence the running workloads themselves call removed APIs today.

## Control plane hops (every minor)

| To | Status | Notes |
|---|---|---|
| 1.33 | FLAGGED | Merge the Preflight PR fixing removed apiVersions before/during this hop. |
| 1.34 | OK | No further removed-API usage once the PR merges. |
| 1.35 | OK | " |
| 1.36 | OK | " |
| 1.37 | OK | " |

Release notes for all hops: https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html
(EKS platform page; this is the single reference page AWS maintains per-version details on, not a
per-minor URL).

## Node pool hops

Skew limit used: kubelet may be up to 3 minor versions behind kube-apiserver (documented Kubernetes
version-skew policy, applies to EKS managed node groups). VERIFIED from the maps instructions, not
fetched live.

| To | Notes |
|---|---|
| 1.34 | Bump #1 while control plane rides 1.34-1.36, keeping skew <= 3. |
| 1.37 | Bump #2 (final), aligns nodes with control plane, skew 0. |

## Repo findings fixed in the pull request (apiVersion bump only, no other changes)

9 distinct removed apiVersion/kind combinations across 16 files in `k8s-microservices-app`:
Ingress (`extensions/v1beta1`, `networking.k8s.io/v1beta1` -> `networking.k8s.io/v1`),
HorizontalPodAutoscaler (`autoscaling/v2beta1`, `autoscaling/v2beta2` -> `autoscaling/v2`),
PodDisruptionBudget (`policy/v1beta1` -> `policy/v1`), CronJob (`batch/v1beta1` -> `batch/v1`),
FlowSchema/PriorityLevelConfiguration (`flowcontrol.apiserver.k8s.io/v1beta3` -> `.../v1`),
PriorityClass (`scheduling.k8s.io/v1beta1` -> `scheduling.k8s.io/v1`), ClusterRole/ClusterRoleBinding
(`rbac.authorization.k8s.io/v1beta1` -> `rbac.authorization.k8s.io/v1`). All replacements come from the
official Kubernetes deprecation guide (generated map); all were validated present-before/absent-after
in their file. VERIFIED.

A comment in `manifests/00-namespace.yaml` references `PodSecurityPolicy` (which has no replacement
API) but no PSP resource actually exists in this repo — the namespace already carries Pod Security
Admission labels instead. Not counted as a finding.

## Owners to warn

The repo has no CODEOWNERS file, so ownership for every namespace (default, demo, cert-manager,
ingress-nginx, argocd, reporting, legacy-apps, harness-preflight) is **unknown** — ASSUMED gap, flag
in the PR review rather than auto-routing to a team.

## Platform checks (EKS) — ASSUMED unless noted

- Nodes: 3x Amazon Linux 2023 arm64, containerd 2.3.7, kubelet v1.32.13-eks, all Ready. VERIFIED from
  nodes.json.
- IRSA vs EKS Pod Identity, cgroup driver, and control-plane-side etcd/kubeadm checks: no cloud API
  access was used; ASSUMED compatible pending manual confirmation, no evidence of a blocking gap in
  the collected facts.
- Add-on images (aws-load-balancer-controller v2.8.1, VPC CNI v1.22.4, EBS CSI v1.69.0, CoreDNS
  v1.11.4) and CRDs (aws-vpc CNI/ELB CRDs, all single-version stored/served except
  `targetgroupbindings.elbv2.k8s.aws` which serves both v1alpha1 and v1beta1) show no incompatibility
  evidence in the scanned facts; `infra/eks/addons.tf` already carries a per-cluster-version addon
  table for the upgrade path. ASSUMED compatible, not independently verified against release notes.

## Support status

| Version | Status | Standard end | Extended end |
|---|---|---|---|
| 1.32 (current) | EXTENDED | 2026-03-23 | 2027-03-23 |
| 1.37 (target) | STANDARD | 2027-12-01 | 2028-12-01 |

Source: endoflife.date amazon-eks API (`eol` field used as standard end, `extendedSupport` as
extended end). Urgency: **CRITICAL** — 1.32's standard support already ended on 2026-03-23 (today is
2026-12-03); the cluster is currently on paid extended support only. Fees: UNKNOWN (no fetched AWS
page in this run states the extended-support hourly/monthly rate).

## Coverage gaps

None — both maps were generated successfully, all 6 cluster fact files reported `status: ok`, and the
endoflife.date fetch succeeded.
