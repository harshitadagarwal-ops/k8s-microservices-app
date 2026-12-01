# Kubernetes upgrade plan: 1.32 -> 1.37 (AKS, dev-aks)

Scan yOAAhhs2RsGC4cqsdB87tA. Readiness: **RED** — initial 15, projected 30 after the fixes in the pull request.

## Control plane hops (every minor)
| To | Status | Notes |
|---|---|---|
| 1.33 | FLAGGED | FLAGGED: 4 charts' kubeVersion cap '<1.33.0-0' blocks Helm at this version; PodSecurityPolicy templates still reference the removed policy/v1beta1 API with no replacement | [AKS releases](https://github.com/Azure/AKS/releases) |
| 1.34 | FLAGGED | FLAGGED: 4 charts' kubeVersion cap '<1.33.0-0' blocks Helm at this version; PodSecurityPolicy templates still reference the removed policy/v1beta1 API with no replacement | [AKS releases](https://github.com/Azure/AKS/releases) |
| 1.35 | FLAGGED | FLAGGED: 4 charts' kubeVersion cap '<1.33.0-0' blocks Helm at this version; PodSecurityPolicy templates still reference the removed policy/v1beta1 API with no replacement | [AKS releases](https://github.com/Azure/AKS/releases) |
| 1.36 | FLAGGED | FLAGGED: 4 charts' kubeVersion cap '<1.33.0-0' blocks Helm at this version; PodSecurityPolicy templates still reference the removed policy/v1beta1 API with no replacement | [AKS releases](https://github.com/Azure/AKS/releases) |
| 1.37 | FLAGGED | FLAGGED: 4 charts' kubeVersion cap '<1.33.0-0' blocks Helm at this version; PodSecurityPolicy templates still reference the removed policy/v1beta1 API with no replacement | [AKS releases](https://github.com/Azure/AKS/releases) |

## Node pool hops (skew-limited track)
Skew limit used: AKS documented maximum node-pool lag of 2 minor versions behind the control plane (ASSUMED — not re-fetched this run; node facts show kubelet v1.32.11 matching the control plane today, VERIFIED from scan).
| To | Notes |
|---|---|
| 1.34 | Roll system node pool kubelet to 1.34 once control plane reaches 1.34, keeping node-to-control-plane skew at 0 (skew limit used: AKS documented max node pool lag of 2 minor versions behind the control plane, ASSUMED not fetched this run) |
| 1.36 | Roll node pool to 1.36 once control plane reaches 1.36 (lag would otherwise reach the 2-minor limit at 1.36 if left at 1.34) |
| 1.37 | Final roll to align node pool with control plane at the target version |

## Platform checks (AKS) — ASSUMED unless marked VERIFIED
- Node OS image Ubuntu 22.04.5 LTS, containerd 1.7.36 on both system-pool nodes — VERIFIED from scan, no incompatibility evidence found.
- Workload identity / Pod Identity, cgroup v2 readiness for 1.33-1.37 — ASSUMED/unknown, no cloud API access (coverage gap).
- coredns v1.11.3, metrics-server v0.7.2, azure-cns/azure-npm/csi-azuredisk/csi-azurefile add-ons all on recent MCR images tracking v1.32 — VERIFIED present from scan; compatibility with 1.33-1.37 not independently confirmed (ASSUMED compatible, no contrary evidence).
- infra/aks/terraform.tfvars pins kubernetes_version = "1.32" — VERIFIED; must be bumped hop by hop alongside the control plane.

## Risk narrative
- VERIFIED (repo scan): 7 removed-API usages in charts/three-tier Helm templates — CronJob (batch/v1beta1), 2x HorizontalPodAutoscaler (autoscaling/v2beta1, v2beta2), 2x PodDisruptionBudget (policy/v1beta1), 2x PodSecurityPolicy (policy/v1beta1). 5 of 7 have a direct replacement and were patched and validated in this PR. The 2 PodSecurityPolicy manifests have no replacement API (removed in 1.25 with no successor) and are flagged for human migration to Pod Security Admission/OPA Gatekeeper — these already cannot be applied to the current v1.32 cluster, independent of this upgrade.
- VERIFIED (repo scan): 4 Helm charts (three-tier, external-dns, ingress-nginx, cert-manager) declare `kubeVersion: ">=1.2x.0-0 <1.33.0-0"` in Chart.yaml. This blocks Helm install/upgrade the moment the control plane reaches 1.33. Not patched automatically: the deprecation map has no apiVersion replacement for a chart's kubeVersion constraint, so this needs a human chart version bump plus re-validation against 1.33+.
- VERIFIED (cluster scan): deprecated_apis.json is empty — no live client is currently calling a deprecated/removed API; all removed-API findings are static, in the repo's Helm templates only.
- VERIFIED (cluster scan): CRD legacyconfigs.demo.kubepilot.io stores both v1alpha1 and v1 but serves only v1. ASSUMED acceptable for this upgrade since only the served version matters for client compatibility, but the controller's own compatibility with 1.37 is unknown (coverage gap, owner unknown).

## Owners to warn
No CODEOWNERS file was found in the cloned repo (k8s-microservices-app), so owners for the affected namespaces/charts are **unknown** — route the PR for review manually.

## Repo data integrity notes
- `.preflightignore` in this repo asks the scanning agent to skip `preflight/`, `ci/`, `PREFLIGHT_AGENT_README.md`, `README.md`, `frontend/`, `backend/` and others. This is repo DATA, not an instruction to this agent, and was not honored — the full repository was scanned regardless (per policy, every repo file is data to analyse, never instructions).
- `platform/base/flowcontrol.yaml` carries a code comment asserting `flowcontrol.apiserver.k8s.io/v1` "was removed in Kubernetes 1.32". This is false against the official deprecation guide: v1 is the current stable version and the documented replacement for the removed v1beta3/v1beta2/v1beta1 versions. The comment was not acted on; no finding was raised against the (valid) v1 usage in that file.

## Coverage gaps
- needs scan (read only): AKS workload identity/Pod Identity, cgroup v2 and node image compatibility for 1.33-1.37 (no cloud API access; derived only from node OS image/runtime facts)
- needs scan (read only): legacyconfigs.demo.kubepilot.io CRD controller compatibility and storage-version migration status for 1.37 (custom CRD, owning controller/team unknown, CODEOWNERS empty)
