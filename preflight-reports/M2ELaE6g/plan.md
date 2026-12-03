# Kubernetes upgrade plan: 1.32 -> 1.37 (kube-pilot, EKS, prod-eks)

Scan M2ELaE6gSD6oraCCIMTx5g. Readiness: **52 -> 97** after the fixes in the companion PR. Zone: **AMBER** (merge and review the PR, then re-assess; nothing is upgraded by this agent).

## Cluster facts (VERIFIED from the read-only scan)
- Control plane: v1.32.13-eks-91f89a9. Nodes: 3, all kubelet v1.32.13-eks-9adbfea, containerd 2.3.7, Amazon Linux 2023, two pools (`general-...`, `delegate-...`), all Ready. No live skew today.
- `deprecated_apis.json` is empty: no client is currently calling a deprecated/removed API against the live 1.32 control plane.
- Add-ons (kube-system): aws-load-balancer-controller v2.8.1, coredns v1.11.4-eksbuild.104, ebs-csi-driver v1.69.0, aws-node (vpc-cni) v1.22.4-eksbuild.14, kube-proxy, kube-proxy.
- CRDs: AWS VPC/ELB CRDs only (`*.k8s.aws`, `*.amazonaws.com`), all client-side AWS controllers, not core Kubernetes APIs.
- Namespaces: default, demo, harness-delegate-ng, harness-preflight, kube-node-lease, kube-public, kube-system.

## Repo scan (VERIFIED against the generated deprecation map, kubernetes.io)
16 manifest files in the cloned repo (`k8s-microservices-app`) use an apiVersion that is already removed at or before the 1.37 target — several (e.g. `flowcontrol.apiserver.k8s.io/v1beta3`) are already removed on the *current* 1.32 control plane, so applying them today would already fail. All 16 were mechanically patched to the replacement apiVersion named by the deprecation guide (field value only, no other changes) and validated (old value no longer present in the file). See the PR body for the full file list.

One finding could not be mechanically patched: `platform/base/legacy-endpoints-cronjob.yaml`'s `legacy-report-client` CronJob shells out to `kubectl` against the deprecated core/v1 Endpoints API (favor `discovery.k8s.io/v1` EndpointSlice, deprecated starting 1.33) — this is application/script logic, not a manifest apiVersion field. **Needs human review.**

`platform/base/flowcontrol.yaml` carries a comment claiming it uses "removed flowcontrol.apiserver.k8s.io/v1" — this is incorrect: `v1` is the *current stable* replacement (GA since 1.29), not a removed version. No deduction and no patch was applied to this file; flagged here so it isn't mistaken for a real blocker.

Owners to warn: no CODEOWNERS file exists in this repo, so owners are **unknown** (not guessed). Route PR review to whichever team owns the `three-tier` chart and `legacy-apps` namespace workloads.

## Control plane hops (one per minor, EKS add-on table from `infra/eks/addons.tf`)
| To | Status | Notes |
|---|---|---|
| 1.33 | OK | CoreDNS -> v1.12.4-eksbuild.82 same apply; vpc-cni/ebs-csi-driver unchanged. Merge the API-fix PR first. |
| 1.34 | OK | CoreDNS unchanged; kube-proxy -> v1.34.6-eksbuild.69. |
| 1.35 | OK | CoreDNS -> v1.13.2-eksbuild.75. Node pool hits the 3-minor skew limit here — roll nodes (see below). |
| 1.36 | OK | CoreDNS -> v1.14.7-eksbuild.35; kube-proxy -> v1.36.0-eksbuild.65. |
| 1.37 | OK | CoreDNS unchanged; kube-proxy -> v1.37.0-eksbuild.39 (final). |

Release notes: https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html (all hops, EKS-specific).

## Node pool hops (skew limit used: kubelet may be up to 3 minor versions older than kube-apiserver — Kubernetes version-skew policy)
| To | Notes |
|---|---|
| 1.35 | Mandatory at or before control plane reaches 1.35, to stay within the 3-minor skew limit. |
| 1.37 | Recommended final alignment to remove residual skew (not required by policy). |

## Platform checks (EKS) — ASSUMED unless noted
- IRSA / Pod Identity: not derivable from the collected facts (no cloud IAM API access); ASSUMED fine, not verified.
- Node OS / containerd: Amazon Linux 2023 + containerd 2.3.7 on all nodes — VERIFIED current, compatible baseline for EKS 1.33+.
- aws-load-balancer-controller v2.8.1 compatibility with 1.33-1.37: ASSUMED, not verified (no compatibility matrix available from the collected facts or the cloned repo); check AWS's controller compatibility docs before the hops that matter to it.

## Score
- Start 100. Removed API in use (repo, 9 distinct apiVersion/kind findings, capped at 45): **-45**, all fixed and validated in the companion PR.
- Deprecated-but-not-removed API in use (1 finding, the Endpoints CronJob): **-3**, unfixed (needs human review).
- Initial: **52**. Projected after the validated fixes: **97**.
- Zone: **AMBER** — review and merge the PR, then this moves toward GREEN.

## Support status (endoflife.date, amazon-eks)
| Version | Status | Standard end | Extended end |
|---|---|---|---|
| 1.32 (current) | EXTENDED | 2026-03-23 | 2027-03-23 |
| 1.37 (target) | STANDARD | 2027-12-01 | 2028-12-01 |

Urgency: **CRITICAL** — standard support for 1.32 already ended (2026-03-23); the cluster is running on paid extended support today (2026-12-03). Fees: UNKNOWN (no official AWS pricing page was fetched; do not infer).

## Coverage gaps
None — all six cluster fact files were collected with status `ok`, both maps were built successfully, and the repo scan completed.

## Plan only
This agent never upgraded or modified any live resource, never ran a cluster write, and never read a secret. The only write performed is the pull request described above, opened against a new feature branch.
