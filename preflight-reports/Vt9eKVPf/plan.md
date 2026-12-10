# Kubernetes upgrade plan: 1.32 → 1.33

Cluster: dev-aks (AKS) | target_env: dev-aks | scan: Vt9eKVPfRpmUVs4OL4uRKA
Readiness: **AMBER** — initial 50, projected 80 after the fixes in the accompanying pull request.

## Control plane hops (one minor at a time)

| To | Status | Notes |
|---|---|---|
| 1.33 | FLAGGED | Single hop from 1.32.11. Six removed-API findings in the repo; five are patched and validated in this PR, two need human review before merge (see Blockers). Release notes: https://github.com/Azure/AKS/releases |

## Node pool track

Skew limit used: kubelet may be up to **3 minor versions behind kube-apiserver** (n-3, the upstream
kubelet-apiserver version-skew policy in effect since Kubernetes 1.28). VERIFIED from node facts: both
nodes report kubelet v1.32.11, matching the current control-plane version (n-0).

| To | Notes |
|---|---|
| 1.33 | Not blocking: staying at kubelet 1.32 after the control-plane hop to 1.33 is n-1, well inside the n-3 skew limit. Recommended afterwards (not required) for patch/feature parity with AKS-managed add-ons. |

## Platform checks (AKS) — derived from scan facts, rest ASSUMED

- VERIFIED: both nodes (`aks-system-*-vmss000008/9`, pool `system`) run containerd 1.7.36-5 on Ubuntu
  22.04.5 LTS, kubelet v1.32.11, ready=True.
- VERIFIED (repo): `infra/aks/variables.tf` pins `kubernetes_version = "1.32"`; a comment in that file
  notes Premium+AKSLongTermSupport is required for LTS versions 1.31–1.33 in eastus2 (~$0.60/hr sku fee).
  This is repo documentation, not a fetched official page, so it is not used for the `support` section's
  fee fields (left UNKNOWN there) — treat it as ASSUMED context only.
- ASSUMED: AKS first-party add-ons seen in `addons.json` (azure-cns, azure-npm, csi-azuredisk/file-node,
  cloud-node-manager, kube-proxy, coredns, metrics-server, konnectivity-agent) are version-pinned and
  rolled by AKS alongside the control-plane upgrade; no incompatibility evidence was found, but exact
  1.33 compatibility was not fetched (release notes were intentionally not retrieved).
- Not assessed (no cloud API access permitted): node image rotation policy, maintenance windows, Azure
  Policy/OPA gatekeeper constraints.

## Risk narrative

- VERIFIED (cluster facts): `deprecated_apis.json` shows no clients currently requesting deprecated or
  removed APIs live against the cluster.
- VERIFIED (repo scan, `charts/three-tier`, used by `values-dev-aks.yaml`): six distinct removed
  apiVersions in templates that render for dev-aks (PodDisruptionBudget, CronJob, two
  HorizontalPodAutoscalers, Ingress, PodSecurityPolicy). Five have a documented replacement apiVersion
  in the Kubernetes deprecation guide and are patched + validated in the accompanying PR:
  - `policy/v1beta1` → `policy/v1` (PodDisruptionBudget): `mysql-pdb.yaml`, `backend-pdb.yaml`
  - `batch/v1beta1` → `batch/v1` (CronJob): `mysql-backup-cronjob.yaml`
  - `autoscaling/v2beta2` → `autoscaling/v2` (HorizontalPodAutoscaler): `frontend-hpa.yaml`
  - `autoscaling/v2beta1` → `autoscaling/v2` (HorizontalPodAutoscaler): `backend-hpa.yaml`
  - `extensions/v1beta1` → `networking.k8s.io/v1` (Ingress): `admin-ingress.yaml`
- VERIFIED (repo scan): `policy/v1beta1` PodSecurityPolicy (`podsecuritypolicy.yaml`,
  `podsecuritypolicy-mysql.yaml`) has **no replacement API** per the deprecation guide — left unpatched,
  needs a human decision to migrate to Pod Security Admission/Standards.
- VERIFIED (repo scan): `charts/three-tier/Chart.yaml` declares `kubeVersion: ">=1.28.0-0 <1.33.0-0"`,
  which excludes the 1.33 target and will block Helm install/upgrade. Not an apiVersion fix, so left
  for human review rather than auto-patched.
- Owners to warn: **unknown** — no CODEOWNERS file was found in this repo (checked `CODEOWNERS`,
  `.github/CODEOWNERS`, `docs/CODEOWNERS`). 7 namespaces were derived from manifests:
  default, harness-delegate-ng, harness-preflight, kube-node-lease, kube-public, kube-system, reporting.

## Top blockers (unfixed)

1. PodSecurityPolicy (`policy/v1beta1`) in `podsecuritypolicy.yaml` and `podsecuritypolicy-mysql.yaml` —
   removed since 1.25, no replacement API, needs human migration decision.
2. `charts/three-tier/Chart.yaml` kubeVersion cap `<1.33.0-0` blocks install against a 1.33 control
   plane — needs a manual version bump, human review required.

## Score

- initial: 50 (removed-API deductions capped at 45 across 6 findings; platform-prerequisite deduction 5
  for the Chart.yaml kubeVersion cap)
- projected: 80 (after the 5 validated, patched findings; the PSP and kubeVersion findings remain)
- zone: AMBER — projected ≥ 60, so this needs PR review and merge, not a full RED block.

## Support status (endoflife.date, azure-kubernetes-service)

| Version | Status | Standard end | Extended end |
|---|---|---|---|
| 1.32 (current) | EXTENDED | 2026-03-31 | 2027-03-31 |
| 1.33 (target) | EXTENDED | 2026-07-31 | 2027-07-31 |

Urgency: **MEDIUM** (current version's active extended-support window ends 2027-03-31, ~120 days from
today 2026-12-01 — within 180 days but outside 90). Fees: UNKNOWN (endoflife.date does not publish AKS
fee data; no other official page was fetched for fees).

## Coverage gaps

None — `_status.json` reports all six cluster-fact files as `ok`, and both the deprecation map and the
app-repo map were generated successfully from kubernetes.io and the cloned repo respectively.

## Maps used

- Deprecation map: generated from https://kubernetes.io/docs/reference/using-api/deprecation-guide/
  (37 entries, releases 1.16–1.32).
- App-repo map: generated from the cloned repo's manifests and CODEOWNERS (none found) —
  repo `k8s-microservices-app`, 7 namespaces.

Plan only — nothing in the live cluster was upgraded, patched, scaled, or restarted.
