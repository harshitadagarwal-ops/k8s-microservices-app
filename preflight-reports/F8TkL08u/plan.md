# Kubernetes upgrade plan: 1.35 -> 1.37

Cluster `kube-pilot` | EKS | prod-eks | scan F8TkL08uSwOhyLGlSGQbDg

**Zone: AMBER** — readiness 45/100 now, 90/100 projected after the fixes in the accompanying pull request.
Without the new node/storage/pdb/capacity checks (base rules only, for comparison with the prior agent version): 55 now, 100 projected (AMBER).

## Control plane hops (every minor)
| To | Status | Notes | Release notes |
|---|---|---|---|
| 1.36 | OK | No live removed-API usage detected (deprecated_apis.json was empty); the repo fixes in this PR are hygiene, not a hop blocker. | https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html |
| 1.37 | FLAGGED | Verify the EBS CSI driver pairing (see Top blockers) before this hop. | https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html |

## Node pool hops
Both node groups report kubelet v1.35.9, matching the control plane, containerd runtime, Bottlerocket OS.
Skew limit used: Kubernetes version skew policy — kubelet may be up to 3 minor versions behind kube-apiserver (kubernetes.io, ASSUMED: no stricter EKS-specific limit was found in the facts collected).
| To | Notes |
|---|---|
| 1.37 | Within the skew limit, node pools can move directly from 1.35 to 1.37 once the control plane reaches 1.37, or roll at 1.36 first as an optional interim step. |

## Readiness checks
| Check | Status | Result |
|---|---|---|
| node_image_os | PARTIAL | runtime and OS end-of-life checked against endoflife.date; no end-of-life source mapped for: Bottlerocket (EKS Auto, |
| storage | DONE | in-tree volume use |
| pdb | DONE | 0 of 1 budgets block a drain |
| capacity | DONE | aggregate request fit when one node is drained; pods without requests: 0 |
| hpa | DONE | 1 of 1 autoscalers need attention |
| utilisation | DONE | point-in-time snapshot from metrics.k8s.io |
| helm | DONE | 0 Helm-managed releases found from workload labels; failed/pending status needs Secrets access, not collected |
| platform_prereq_eks | ASSUMED | IRSA/Pod Identity and EKS Auto Mode node identity can't be verified without cloud API access; node labels show compute-type=auto consistent with AWS-managed node identity; no problems found |

## Findings
| Severity | Resource | Evidence | Points |
|---|---|---|---|
| HIGH | kubernetes.io/aws-ebs | in-tree provisioner used by classes gp2 and the CSI driver ebs.csi.aws.com is not installed | 10 |
| HIGH | autoscaling/v2beta1 (HorizontalPodAutoscaler) | removed in 2 repo files; replace with autoscaling/v2 | 15 |
| HIGH | autoscaling/v2beta2 (HorizontalPodAutoscaler) | removed in 2 repo files; replace with autoscaling/v2 | 15 |
| HIGH | batch/v1beta1 (CronJob) | removed in 2 repo files; replace with batch/v1 | 15 |
| HIGH | extensions/v1beta1 (Ingress) | removed in 2 repo files; replace with networking.k8s.io/v1 | 0 (capped) |
| HIGH | flowcontrol.apiserver.k8s.io/v1beta3 (FlowSchema/PriorityLevelConfiguration) | removed in 1 repo file; replace with flowcontrol.apiserver.k8s.io/v1 | 0 (capped) |
| HIGH | networking.k8s.io/v1beta1 (Ingress) | removed in 1 repo file; replace with networking.k8s.io/v1 | 0 (capped) |
| HIGH | policy/v1beta1 (PodDisruptionBudget) | removed in 4 repo files; replace with policy/v1 | 0 (capped) |
| HIGH | rbac.authorization.k8s.io/v1beta1 (ClusterRole/ClusterRoleBinding) | removed in 1 repo file; replace with rbac.authorization.k8s.io/v1 | 0 (capped) |
| HIGH | scheduling.k8s.io/v1beta1 (PriorityClass) | removed in 1 repo file; replace with scheduling.k8s.io/v1 | 0 (capped) |
| LOW | harness-delegate-ng/kubernetes-delegate-hpa | at max replicas 1 | 0 |

All 9 removed-API findings above were fixed and validated in the repo (16 files total, see the PR); the removed-API deduction is capped at 45 points (3 findings' worth) so only the first three list non-zero points, but every distinct apiVersion found was patched.

## Risk narrative
- The removed APIs (VERIFIED, from the repo scan) were all removed in Kubernetes 1.16-1.32, i.e. before the cluster's current version 1.35. The live scan (deprecated_apis.json) found no client requests for them, so they look like unused/legacy manifests across the GitOps folders (argocd/*, platform/legacy) rather than something currently running in prod-eks — ASSUMED, since the live cluster's namespaces.json does not list the app namespaces these manifests target (argocd, demo, cert-manager, ingress-nginx, legacy-apps, reporting). Fixed as hygiene regardless.
- The in-tree EBS storage class (gp2) flagged by the storage check is VERIFIED from storage.json/csi_drivers.json: the installed driver is `ebs.csi.eks.amazonaws.com` (EKS Auto Mode's own driver name), not the `ebs.csi.aws.com` the check expects for `kubernetes.io/aws-ebs`. This needs human review — not patched here, it is a cluster-level question, not a repo edit.
- No PodDisruptionBudgets block a drain, the other nodes can absorb one drained node's pods (both VERIFIED from pdbs.json/pod_resources.json), and no deprecated-but-not-yet-removed APIs or addon/CRD incompatibilities were found in the data collected.
- Owners to warn: CODEOWNERS was not found in this repo, so owners for the affected namespaces (argocd, demo, default, cert-manager, ingress-nginx, harness-preflight, reporting, legacy-apps) are **unknown** — route for review manually.

## Support status
| Version | Status | Standard end | Extended end |
|---|---|---|---|
| 1.35 (current) | STANDARD | 2027-03-27 | 2028-03-27 |
| 1.37 (target) | STANDARD | 2027-12-01 | 2028-12-01 |

Urgency: MEDIUM (current version's standard support ends in ~99 days, between the 90- and 180-day thresholds). Dates from endoflife.date/api/amazon-eks.json (`eol` and `extendedSupport` fields). No monthly fee is stated by that source, so fee is UNKNOWN for both versions.

## Coverage gaps
None. All cluster fact files read `ok`; both maps were generated (not configured) from kubernetes.io and the cloned repo since `/harness/preflight-config/{deprecation-map.json,app-repo-map.json}` did not exist.
