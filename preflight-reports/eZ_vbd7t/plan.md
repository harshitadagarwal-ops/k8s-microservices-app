# Kubernetes upgrade plan: 1.32 to 1.37

Cluster: dev-aks | Platform: AKS | Env: dev-aks | Scan: eZ_vbd7tTaG9sVCVxvh_Cw

Readiness: **RED** - score 20 now, 35 after the fixes in this PR are merged.

## Control plane hops (every minor)
| To | Status | Notes | Release notes |
|---|---|---|---|
| 1.33 | FLAGGED | Blocked until the PSP migration and the 4 Chart.yaml kubeVersion caps are resolved (see top_blockers); the extensions/v1beta1 Ingress removal is already fixed in this PR. | https://github.com/Azure/AKS/releases |
| 1.34 | OK | No additional repo or live findings at or before this hop beyond those already listed for 1.33; proceed once the 1.33 blockers are cleared. | https://github.com/Azure/AKS/releases |
| 1.35 | OK | No additional repo or live findings at or before this hop beyond those already listed for 1.33; proceed once the 1.33 blockers are cleared. | https://github.com/Azure/AKS/releases |
| 1.36 | OK | No additional repo or live findings at or before this hop beyond those already listed for 1.33; proceed once the 1.33 blockers are cleared. | https://github.com/Azure/AKS/releases |
| 1.37 | OK | No additional repo or live findings at or before this hop beyond those already listed for 1.33; proceed once the 1.33 blockers are cleared. | https://github.com/Azure/AKS/releases |

## Node pool hops
Kubernetes version skew policy (effective since v1.28): kubelet may be up to 3 minor versions older than kube-apiserver (n-3).
| To | Notes |
|---|---|
| 1.35 | Kubernetes version skew policy (effective since v1.28): kubelet may be up to 3 minor versions older than kube-apiserver (n-3). Nodes (currently v1.32.11, pool 'system') can stay on 1.32 while the control plane advances through 1.33-1.35 (skew reaches the n-3 limit at 1.35), so this is the first required node pool roll. |
| 1.37 | Kubernetes version skew policy (effective since v1.28): kubelet may be up to 3 minor versions older than kube-apiserver (n-3). Not strictly required by skew (1.35 nodes vs a 1.37 control plane is only n-2), but recommended so the node pool finishes the upgrade at the target version. |

## Risk narrative
- VERIFIED (from the scan): control plane v1.32.11, both nodes (pool 'system') on kubelet v1.32.11, containerd 1.7.36-5, Ubuntu 22.04.5 LTS. Live `deprecated_apis` scan returned no in-use removed/deprecated API calls - the removed-API findings below come only from the repo scan, not live traffic.
- VERIFIED (from the deprecation map): `extensions/v1beta1` Ingress (removed 1.22, replace with `networking.k8s.io/v1`) and `policy/v1beta1` PodSecurityPolicy (removed 1.25, no replacement) are present in the repo.
- VERIFIED (from the repo): charts/three-tier/Chart.yaml and 3 add-on charts (external-dns, ingress-nginx, cert-manager) pin `kubeVersion: ... <1.33.0-0`, which will refuse to install anywhere at or beyond the first hop (1.33).
- ASSUMED: AKS-specific prerequisites (node image freshness, Azure CNI/NPM compatibility with 1.33+) were not separately verified beyond what `addons.json` and `nodes.json` show; no cloud API calls were made.
- ASSUMED: the `legacyconfigs.demo.kubepilot.io` CRD stores both `v1alpha1` and `v1` but only serves `v1` - this is not a blocker but a storage-version cleanup worth doing before the upgrade.

## Owners to warn
No CODEOWNERS file was found in the repo, so owners for the affected namespaces (argocd, reporting, default, demo, cert-manager, ingress-nginx and others derived from the manifests) are **unknown** - route the PR to whoever owns `charts/three-tier` and `platform/addons/*` manually.

## Fixed in this PR
- charts/three-tier/templates/admin-ingress.yaml: `apiVersion: extensions/v1beta1` -> `networking.k8s.io/v1` for the (disabled-by-default) admin Ingress.

## Needs human review (not auto-fixed)
- Both PodSecurityPolicy manifests: no replacement API exists; migrate to Pod Security Admission labels or an admission controller (e.g. OPA Gatekeeper/Kyverno) before any hop, then delete the PSP objects and the `rbac.authorization.k8s.io` bindings that reference them.
- The 4 Chart.yaml `kubeVersion` caps: bump the upper bound once the target control plane version is validated against each chart; this is a values/metadata change, outside this agent's auto-fix scope.

## Coverage gaps
- kubernetes.io deprecation guide only documents releases through 1.32; removals for the unreleased 1.33-1.37 range could not be verified (scored as a coverage gap)
