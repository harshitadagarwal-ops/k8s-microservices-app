# Kubernetes upgrade plan: 1.32 -> 1.33 (dev-aks / AKS)

Cluster: dev-aks | scan RzYnwraFRUavUYHMZ7pFOQ | Zone: **RED** | Score: 15 now, 30 after the PR fixes

Plan only. Nothing was upgraded, patched, scaled or synced on the live cluster. Cluster facts were
read from `/harness/preflight/facts/` (collected by a prior read-only scan step); all six fact files
reported status `ok`.

## Control plane hops (one minor version per hop)
| To | Status | Notes |
|---|---|---|
| 1.33 | FLAGGED | Single hop (1.32.11 observed on both control plane and nodes -> 1.33). Blocked today by the unresolved PodSecurityPolicy removal and chart `kubeVersion` caps below. Release notes: https://github.com/Azure/AKS/releases |

## Node pool hops
AKS/Kubernetes version-skew policy allows kubelet to run up to 2 minor versions behind kube-apiserver.
VERIFIED: both `aks-system-*` nodes report kubelet v1.32.11, matching the control plane. Because only
one hop remains to the target, upgrade the system node pool to 1.33 together with, or immediately
after, the control plane — there is no skew-policy benefit to deferring it further.

## Platform checks (AKS) — VERIFIED where stated, otherwise ASSUMED
- Node OS image: Ubuntu 22.04.5 LTS, containerd 1.7.36-5 on both nodes — VERIFIED (nodes.json).
- Azure Workload Identity / managed identity bindings — ASSUMED compatible; not collected by the
  read-only scan (no cloud API access permitted). See coverage gaps.
- kube-system add-ons (coredns, metrics-server, azure-cns, azure-npm, konnectivity-agent, etc.) run
  AKS-managed `mcr.microsoft.com/oss/v2/...` images — VERIFIED present (addons.json); AKS manages their
  versions as part of the cluster upgrade, so no separate ordering finding was scored. ASSUMED
  compatible with 1.33 (not independently confirmed against a compatibility matrix).
- CRDs: `legacyconfigs.demo.kubepilot.io` still stores `v1alpha1` alongside `v1` (served: `v1` only).
  Not a removed-API finding (custom CRD, not scored) but worth a storage-version cleanup. Snapshot
  CRDs (`volumesnapshot*`) are single-version and fine. VERIFIED (crds.json).

## Removed / deprecated APIs found in the cloned repo (k8s-microservices-app)
Fixed and validated in this PR (apiVersion replaced per the Kubernetes deprecation guide, old string
confirmed gone, file still well-formed):
- `charts/three-tier/templates/mysql-backup-cronjob.yaml`: `batch/v1beta1` CronJob -> `batch/v1` (removed 1.25)
- `charts/three-tier/templates/backend-hpa.yaml`: `autoscaling/v2beta1` HPA -> `autoscaling/v2` (removed 1.26); the
  `targetAverageUtilization` metric field was also migrated to the `v2` `target.type`/`averageUtilization` shape,
  since the old field does not exist in the new API.
- `charts/three-tier/templates/frontend-hpa.yaml`: `autoscaling/v2beta2` HPA -> `autoscaling/v2` (removed 1.26)
- `charts/three-tier/templates/mysql-pdb.yaml`: `policy/v1beta1` PDB -> `policy/v1` (removed 1.25)
- `charts/three-tier/templates/backend-pdb.yaml`: `policy/v1beta1` PDB -> `policy/v1` (removed 1.25)
- `charts/three-tier/templates/admin-ingress.yaml`: `extensions/v1beta1` Ingress -> `networking.k8s.io/v1` (removed 1.22)

Needs human review — not patched (deprecation map gives no replacement, or the fix is not a plain
apiVersion swap):
- `charts/three-tier/templates/podsecuritypolicy.yaml` and `podsecuritypolicy-mysql.yaml`: `policy/v1beta1`
  PodSecurityPolicy, removed in 1.25, **no replacement API**. Must be migrated to Pod Security Admission
  (namespace labels) or an admission controller (OPA Gatekeeper / Kyverno) before this cluster can move
  past 1.24 — it is already on 1.32, so this blocks the 1.33 hop today.
- `charts/three-tier/Chart.yaml`, `platform/addons/external-dns/Chart.yaml`,
  `platform/addons/ingress-nginx/Chart.yaml`, `platform/addons/cert-manager/Chart.yaml`: each declares
  `kubeVersion: ">=1.2x.0-0 <1.33.0-0"`, which will refuse to install/reconcile once the control plane
  reports 1.33. The chart owners need to raise the upper bound and smoke-test on 1.33.

Owners to warn: none could be determined — no `CODEOWNERS` file was found in the repo, so ownership is
reported as unknown rather than guessed.

## Support status (endoflife.date, azure-kubernetes-service)
| Version | Status | Standard end | Extended end |
|---|---|---|---|
| 1.32 (current) | EXTENDED | 2026-03-31 | 2027-03-31 |
| 1.33 (target) | EXTENDED | 2026-07-31 | 2027-07-31 |

Urgency: **CRITICAL** — standard support for 1.32 already ended on 2026-03-31 (today is 2026-12-01);
the cluster is running on paid AKS extended support. Note 1.33's standard support also already ended
(2026-07-31), so upgrading alone does not restore a standard-support window; a further hop will be
needed later. Fees: UNKNOWN — no official pricing page was fetched, so no fee figure is reported.

## Score
- initial = 100 - 85 = **15** (RED: removed APIs in repo capped at 45, chart kubeVersion incompatibilities
  capped at 30, coverage gaps 10)
- projected (after this PR's validated fixes) = 100 - 70 = **30** (remaining: 2 unfixed PodSecurityPolicy
  findings capped at 45 -> 30 raw, 4 unfixed chart kubeVersion findings capped at 30, coverage gaps 10)
- zone = RED (projected is below the 60 needed for AMBER)

## Coverage gaps
- needs scan (read only): Terraform `kubernetes_version`/`cluster_version` values in `infra/aks` and
  `infra/eks` were not enumerated beyond the variable/output declarations.
- Cloud IAM / Azure Workload Identity bindings were not collected by the scan; node labels, runtime and
  OS image were used as a read-only proxy for platform checks, per the read-only rule.

## Maps used
- Deprecation map: generated from https://kubernetes.io/docs/reference/using-api/deprecation-guide/
  (configured path `/harness/preflight-config/deprecation-map.json` was not present).
- App-repo map: generated from manifests and CODEOWNERS in the cloned repo (configured path
  `/harness/preflight-config/app-repo-map.json` was not present; no CODEOWNERS found, owners unknown).
