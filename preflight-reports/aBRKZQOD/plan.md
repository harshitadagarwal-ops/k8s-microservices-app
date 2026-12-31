# Kubernetes upgrade plan: 1.32 -> 1.37 (dev-aks, AKS)

Scan `aBRKZQODTniMd9lz_AZm1A`. Plan only: nothing in the cluster was changed.

## Readiness

- initial score: **45** (zone AMBER before the fix PR)
- projected score: **90** (zone AMBER after the fix PR is merged)
- zone AMBER: needs PR review and merge before the first hop.

## Score deductions

| Finding | Points | Fixed |
|---|---|---|
| 9 distinct removed `apiVersion`/kind pairs across 16 repo files (see PR table) | 45 | yes |
| `charts/three-tier/Chart.yaml` `kubeVersion` caps at `<1.33.0-0` | 5 | no (human review) |
| `infra/aks/variables.tf` `sku_tier`/`support_plan` may not match the documented eastus2 LTS requirement for 1.31-1.33 | 5 | no (human review) |

## Control plane hops (one minor per hop)

| To | Status | Notes | Release notes |
|---|---|---|---|
| 1.33 | FLAGGED | Chart.yaml kubeVersion cap blocks Helm here; sku_tier/support_plan need verifying for eastus2 LTS | https://github.com/Azure/AKS/releases |
| 1.34 | FLAGGED | Still blocked by the Chart.yaml cap until widened past `1.33.0-0` | https://github.com/Azure/AKS/releases |
| 1.35 | FLAGGED | Still blocked by the Chart.yaml cap | https://github.com/Azure/AKS/releases |
| 1.36 | FLAGGED | Still blocked by the Chart.yaml cap | https://github.com/Azure/AKS/releases |
| 1.37 | FLAGGED | Still blocked by the Chart.yaml cap | https://github.com/Azure/AKS/releases |

## Node pool hops

Skew limit used: 2 minor versions (**ASSUMED** -- AKS node pool version-skew policy, not fetched this run).

| To | Notes |
|---|---|
| 1.34 | Roll the `system` node pool to 1.34 at or before control plane reaches 1.35, to stay within the 2-minor skew limit. |
| 1.37 | Final roll to match control plane 1.37 (skew 0). 2 node rolls total instead of 5. |

Current nodes (`aks-system-*`) are all at kubelet `v1.32.11`, matching the control plane `v1.32.11` -- **VERIFIED** from the cluster scan, no skew violation today.

## Platform checks (AKS)

- Node OS image `Ubuntu 22.04.5 LTS`, runtime `containerd://1.7.36-5` on both scanned nodes -- **VERIFIED**.
- `automatic_upgrade_channel = "patch"` in `infra/aks/main.tf`: patch versions auto-upgrade, every minor hop in this plan still needs a manual `kubernetes_version` bump -- **VERIFIED** from the repo.
- `sku_tier`/`support_plan`: repo comment states eastus2 requires `Premium` + `AKSLongTermSupport` for versions 1.31-1.33, but the variable defaults are `Free` + `KubernetesOfficial`; the comment also says 1.34+ can stay on `Free`/`KubernetesOfficial` -- **VERIFIED** from the repo comment, not cross-checked against the Azure API (read-only, no cloud API access).
- Cloud API access (IRSA/Pod Identity equivalents, quota, regional capacity) was not queried -- **ASSUMED** adequate, not verified live.

## Support status (endoflife.date, azure-kubernetes-service)

| Version | Status | Standard end | Extended end |
|---|---|---|---|
| 1.32 (current) | EXTENDED | 2026-03-31 | 2027-03-31 |
| 1.37 (target) | STANDARD | 2027-10-31 | 2028-10-31 |

Urgency: **CRITICAL** -- standard AKS support for 1.32 ended 2026-03-31 (today is 2026-12-02); the cluster is running on paid extended support until 2027-03-31. Monthly fees: UNKNOWN (not stated on a fetched official page).

## Risk narrative

- The 16-file API fix in the PR is mechanical (apiVersion swap only) and low risk -- **VERIFIED** against the Kubernetes deprecation guide.
- The Chart.yaml `kubeVersion` cap and the AKS tier/support-plan question are **not** fixed by this PR: they need a human to pick new values, which this agent will not guess.
- `flowcontrol.apiserver.k8s.io/v1beta3` in `platform/legacy/batch-flowschema.yaml` was already removed as of 1.32 (the current version) -- this file is not referenced by any Argo CD Application in `gitops/dev-aks/apps.yaml` or `argocd/dev-aks/apps.yaml` (only `platform/flowcontrol/overlays/dev-aks` and `platform/overlays/dev-aks` are), so it is **ASSUMED** not live, but it is fixed anyway since it is in the cloned repo.
- `gitops/dev-aks/apps.yaml` pins `cert-manager` to `v1.16.2` and `ingress-nginx` to `4.11.3`, and `platform/argocd-install/kustomization.yaml` pins Argo CD to `v2.14.0`. No compatibility deduction was taken for these because compatibility with 1.37 was not verified against release notes (out of scope for this run) -- flagging for human review ahead of the later hops.

## Owners to warn

No `CODEOWNERS` file was found in the repo, so per-namespace owners are **unknown** (not guessed). Namespaces seen in the repo manifests: `demo` (via Helm `namespace:` values, not static YAML), plus the cluster-scanned namespaces `default, harness-delegate-ng, harness-preflight, kube-node-lease, kube-public, kube-system, reporting`.

## Coverage gaps

None. All cluster fact files (`cluster_version`, `nodes`, `deprecated_apis`, `addons`, `crds`, `namespaces`) read `status: ok`. The deprecation map was fetched live from kubernetes.io and the app-repo map was derived from the cloned repo (no configured map files were present at `DEPRECATION_MAP_PATH` / `APP_REPO_MAP_PATH`).
