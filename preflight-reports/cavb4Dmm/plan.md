# Kubernetes upgrade plan: 1.35 -> 1.36

Cluster `kube-pilot` | EKS | prod-eks | scan `cavb4DmmST-xhsDv16tTdg`

**Zone: AMBER** — readiness 25 now, 70 after the fixes in the pull request (base-rules-only comparison: 30 -> 75, also AMBER).

This is a plan only. Nothing was upgraded and no live resource was changed.

## Control plane hop
| To | Status | Notes |
|---|---|---|
| 1.36 | FLAGGED | Single minor hop. EKS add-ons (coredns, kube-proxy, vpc-cni, aws-ebs-csi-driver) are already pinned per-minor in `infra/eks/addons.tf` and roll automatically with `var.cluster_version` (verified in repo). Blocked today by the Helm chart's `kubeVersion` cap and by unverifiable live cluster state. |

Release notes: https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html

## Node pool track
| To | Notes |
|---|---|
| 1.36 | EKS/Kubernetes version-skew policy allows kubelet to lag the control plane by up to 3 minors (n-3), used here as the skew limit. Since this is a single-minor hop, node groups can roll straight to 1.36 after the control plane — no separate intermediate node step required. ASSUMED from `infra/eks/eks.tf` (AL2023 Graviton AMI, containerd — no dockershim exposure); not confirmed on the running cluster because `nodes.json` could not be read. |

## Platform checks (EKS)
- IRSA: `enable_irsa = true` and `module.ebs_csi_irsa` wired to the EBS CSI add-on — VERIFIED from `infra/eks/eks.tf`, not confirmed live.
- Node AMI: `AL2023` Graviton (ARM) nodes per repo comments — VERIFIED from Terraform, not confirmed live; containerd-based, so no dockershim removal risk assumed.
- Pod Identity: not referenced in the Terraform; only IRSA is used. ASSUMED no Pod Identity migration needed for this hop.

## Risk narrative
- **Removed APIs (repo), VERIFIED**: 16 manifests across `charts/three-tier/templates/` and `platform/legacy/` used `apiVersion`s removed by Kubernetes 1.22–1.32 (extensions/v1beta1 Ingress, autoscaling/v2beta1 and v2beta2 HPA, policy/v1beta1 PDB, batch/v1beta1 CronJob, flowcontrol.apiserver.k8s.io/v1beta3, scheduling.k8s.io/v1beta1, rbac.authorization.k8s.io/v1beta1, networking.k8s.io/v1beta1). All 16 were patched to their GA replacement in this run's PR; only the `apiVersion` line changed in each file.
- **Blocker, VERIFIED**: `charts/three-tier/Chart.yaml:7` sets `kubeVersion: ">=1.28.0-0 <1.33.0-0"`, which rejects a 1.36 install outright. Not patched (out of this fix's scope — needs a human to widen the range, e.g. to `<1.37.0-0`).
- **Coverage, VERIFIED**: the `preflight-readonly` service account got RBAC Forbidden on every live-cluster read except `cluster_version` (server reports `v1.35.9-eks-91f89a9`). Nodes, add-ons, CRDs, namespaces, deprecated-API-usage telemetry, storage, PodDisruptionBudgets, HPAs, Helm releases, and utilisation are all unverified live. The section 2b readiness checks (node image/OS end-of-life, in-tree storage vs CSI, PDB drain blocking, node drain capacity) could not run for the same reason.
- **Owners to warn**: the app-repo map found 8 namespaces referencing this repo in manifests, but no `CODEOWNERS` file exists in the repo, so owners are **unknown** — route the PR to whoever owns `k8s-microservices-app` manually.
- **Out of scope for this cluster**: `infra/gke/main.tf` (cgroup v1, staging-gke) and `infra/aks/main.tf` (dev-aks) belong to other environments in the same repo, not to `kube-pilot`/prod-eks, and were not scored here.

## Readiness checks
| Check | Status | Result |
|---|---|---|
| node_image_os | NOT_SCANNED | nodes.json missing or unreadable |
| storage | NOT_SCANNED | storage.json missing or unreadable |
| pdb | NOT_SCANNED | pdbs.json missing or unreadable |
| capacity | NOT_SCANNED | pod_resources.json missing or unreadable |
| hpa | NOT_SCANNED | hpas.json missing or unreadable |
| utilisation | NOT_SCANNED | metrics.k8s.io not available (metrics-server missing or not readable); no points taken |
| helm | NOT_SCANNED | helm_managed.json missing; release status needs Secrets access and is not collected |

## Findings (top, see output.json for the full list)
| Severity | Resource | Evidence | Points |
|---|---|---|---|
| HIGH | charts/three-tier/templates/admin-ingress.yaml | extensions/v1beta1 Ingress removed in 1.22; target is 1.36 | 15 |
| HIGH | charts/three-tier/templates/backend-hpa.yaml | autoscaling/v2beta1 HPA removed in 1.25; target is 1.36 | 15 |
| HIGH | charts/three-tier/templates/frontend-hpa.yaml | autoscaling/v2beta2 HPA removed in 1.26; target is 1.36 | 15 |
| HIGH | charts/three-tier/templates/backend-pdb.yaml | policy/v1beta1 PDB removed in 1.25 (cap reached, 0 pts) | 0 |
| HIGH | charts/three-tier/templates/mysql-pdb.yaml | policy/v1beta1 PDB removed in 1.25 (cap reached, 0 pts) | 0 |
| HIGH | charts/three-tier/templates/mysql-backup-cronjob.yaml | batch/v1beta1 CronJob removed in 1.25 (cap reached, 0 pts) | 0 |
| ... | platform/legacy/*.yaml (10 more files) | same pattern, removed_api cap (45) already reached | 0 |
| HIGH | charts/three-tier/Chart.yaml:7 | kubeVersion caps below 1.33.0-0, rejects target 1.36 | 10 |
| LOW | nodes.json / deprecated_apis.json / addons.json / crds.json / namespaces.json | RBAC Forbidden, live fact unreadable (coverage gap, capped at 15) | 5 each (3 counted) |

## Coverage gaps
- needs scan (read only): nodes
- needs scan (read only): deprecated_apis
- needs scan (read only): addons
- needs scan (read only): crds
- needs scan (read only): namespaces
- needs scan (read only): node_image_os, storage, pdb, capacity

## Support status
| Version | Status | Standard end | Extended end |
|---|---|---|---|
| 1.35 (current) | STANDARD | 2027-03-27 | 2028-03-27 |
| 1.36 (target) | STANDARD | 2027-08-02 | 2028-08-02 |

Source: endoflife.date/api/amazon-eks.json (`eol` field used as standard_end, `extendedSupport` field used as extended_end). Fees: UNKNOWN (no official page with a stated hourly/monthly figure was fetched). Urgency: **MEDIUM** (current version's standard support ends in 99 days, within the 180-day window but outside 90).
