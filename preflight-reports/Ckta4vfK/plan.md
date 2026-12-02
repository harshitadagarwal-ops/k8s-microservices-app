# Preflight upgrade plan: EKS 1.32 -> 1.33 (kube-pilot, prod-eks)

Scan `Ckta4vfKQYaSmWQTWjmePA`. Plan only — nothing was upgraded, no live resource was changed.

## Readiness
- Initial score: 20/100 (zone RED)
- Projected score after the fixes in the pull request: 35/100 (still RED — see unfixed blockers below)
- Zone rule: GREEN needs initial >= 85; AMBER needs projected >= 60; otherwise RED.

## Control plane hops (every minor)
1. **1.32 -> 1.33** (single hop). Status: FLAGGED.
   - Release notes: https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html
     and https://github.com/kubernetes/kubernetes/blob/master/CHANGELOG/CHANGELOG-1.33.md
   - Blocking (VERIFIED, from the repo scan): 2 `PodSecurityPolicy` manifests have no
     automated replacement (PSP removed in 1.25; the official deprecation guide names no
     successor API) — needs manual migration to Pod Security Admission before this hop.
   - Blocking (VERIFIED, from the repo scan): 4 Helm charts declare `kubeVersion` upper
     bounds below `1.33.0-0` (three-tier, cert-manager, external-dns, ingress-nginx) and will
     refuse to install/upgrade on a 1.33 control plane until chart owners raise the bound.

## Node pool hops (may lag within the platform's skew limit)
1. **1.32 -> 1.33.** Nodes (`general-*`, `delegate-*` pools) are on kubelet v1.32.13 today.
   Skew limit used: EKS documents managed node groups may run up to 2 minor versions behind
   the control plane (n-2). Nodes can stay at 1.32 through the control-plane hop and be
   rolled to 1.33 afterward in a separate maintenance window. (ASSUMED: AWS's published n-2
   skew policy for EKS managed node groups, not fetched live in this run.)

## Platform checks (EKS)
- Node OS/runtime: Amazon Linux 2023, containerd 2.3.7 on all 3 nodes — VERIFIED from the
  node facts, no concerns for 1.33.
- IRSA / EKS Pod Identity: not checked — the cluster scan does not collect IAM role
  associations for service accounts. See coverage gaps.
- Add-on images (VERIFIED from `addons.json`): aws-load-balancer-controller v2.8.1, CoreDNS
  v1.11.4-eksbuild.104, EBS CSI driver v1.69.0, VPC CNI (aws-node) v1.22.4-eksbuild.14,
  kube-proxy — present and reporting ready; specific 1.33 compatibility for each was not
  fetched (ASSUMED compatible pending AWS's EKS 1.33 add-on compatibility page).

## Risk narrative
- No live deprecated API requests were seen by the cluster scan (`deprecated_apis.json` is
  empty) — VERIFIED. This means nothing currently running against the API server would break
  immediately, but the manifests below are still stored in the repo and would fail to apply
  as-is on a 1.33 (or even current 1.32) cluster.
- 6 removed `apiVersion` references were found in `charts/three-tier/templates/` and have
  been patched and validated in the accompanying pull request (VERIFIED, repo scan).
- 2 `PodSecurityPolicy` manifests (also `policy/v1beta1`, removed 1.25) could not be
  auto-fixed because the deprecation guide names no replacement API — flagged for human
  review (VERIFIED).
- 4 Helm charts pin `kubeVersion` ceilings below 1.33 — flagged for human review, not
  patched (out of scope for an automated apiVersion fix) (VERIFIED, repo scan).

## Owners to warn
No `CODEOWNERS` file was found in the repo, so owners are **unknown** — do not guess. Route
the pull request to whoever owns `charts/three-tier/`, `platform/addons/cert-manager/`,
`platform/addons/external-dns/`, and `platform/addons/ingress-nginx/`.

## Coverage gaps
- needs scan (read only): IAM IRSA / EKS Pod Identity service account associations not
  collected by the cluster scan.

## Maps used
- Deprecation map: generated from https://kubernetes.io/docs/reference/using-api/deprecation-guide/
  (configured path `/harness/preflight-config/deprecation-map.json` did not exist).
- App-repo map: generated from manifests and CODEOWNERS in the cloned repo
  (configured path `/harness/preflight-config/app-repo-map.json` did not exist).

## Support status (endoflife.date, amazon-eks)
- Current (1.32): status EXTENDED (standard support — the API's `eol` field — ended
  2026-03-23; extended support — the API's `extendedSupport` field — runs to 2027-03-23).
  Urgency MEDIUM (111 days to extended_end as of 2026-12-02).
- Target (1.33): status EXTENDED (standard support ended 2026-07-29; extended support runs
  to 2027-07-29). Urgency LOW (239 days to extended_end).
- Fees: UNKNOWN — no fetched official page in this run stated EKS extended-support pricing.
- Overall urgency: MEDIUM.
