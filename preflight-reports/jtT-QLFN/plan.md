# Upgrade readiness plan: kube-pilot (EKS, prod-eks), 1.32 -> 1.37

Zone: **AMBER** — readiness 50 now, 95 after the fixes in the accompanying pull request (PR review
and merge required; nothing has been upgraded).

## Control plane hops (every minor)
| To | Status | Notes | Release notes |
|---|---|---|---|
| 1.33 | OK | Bump `var.cluster_version` to 1.33 first. CoreDNS auto-bumps to v1.12.4-eksbuild.82, kube-proxy to v1.33.10-eksbuild.69 (`infra/eks/addons.tf`). vpc-cni and aws-ebs-csi-driver unchanged across all hops. | [EKS versions](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html) |
| 1.34 | OK | CoreDNS stays v1.12.4-eksbuild.82; kube-proxy bumps to v1.34.6-eksbuild.69. | [EKS versions](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html) |
| 1.35 | OK | CoreDNS bumps to v1.13.2-eksbuild.75; kube-proxy bumps to v1.35.3-eksbuild.69. | [EKS versions](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html) |
| 1.36 | OK | CoreDNS bumps to v1.14.7-eksbuild.35; kube-proxy bumps to v1.36.0-eksbuild.65. | [EKS versions](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html) |
| 1.37 | OK | Final hop. CoreDNS stays v1.14.7-eksbuild.35; kube-proxy bumps to v1.37.0-eksbuild.39. | [EKS versions](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html) |

Status is OK for every hop **conditional on merging the accompanying pull request first** — the
removed APIs below are already rejected by the live 1.32.13 API server and would block the first hop
otherwise (VERIFIED from the repo scan).

## Node pool hops (lag within the documented skew limit)
Skew limit used: upstream Kubernetes version-skew policy as applied by EKS — kubelet may run up to
3 minor versions behind kube-apiserver. Current nodes (`general`, `delegate` pools, AL2023 ARM64,
`infra/eks/eks.tf`) are at v1.32.13, matching the control plane (VERIFIED, `nodes.json`).

| To | Notes |
|---|---|
| 1.35 | Roll node pools from 1.32 to 1.35 once the control plane reaches 1.35 (skew 0). Doing it here, not later, keeps nodes within the 3-minor skew limit before the control plane would otherwise open a 4-minor gap at 1.36. |
| 1.37 | Final roll to match the control plane at 1.37, closing skew to 0. |

## Platform checks (EKS)
- **Node AMI**: `AL2023_ARM_64_STANDARD` (Graviton), matches the scanned node `os`/`arch`
  (Amazon Linux 2023, arm64) — VERIFIED.
- **IRSA**: `module.ebs_csi_irsa.iam_role_arn` wired to the EBS CSI addon's
  `service_account_role_arn` in `infra/eks/eks.tf` — IRSA is in use (VERIFIED from Terraform; IAM
  itself was not read, no cloud API access taken).
- **Pod Identity**: no EKS Pod Identity association found in the repo — ASSUMED not in use.
- **cgroup v2 / containerd**: nodes report `containerd://2.3.7` — ASSUMED compatible with 1.33-1.37;
  not independently confirmed against release notes (out of scope, no fetch).
- **Terraform provider versions** (`infra/eks/versions.tf`: aws ~>5.80, kubernetes ~>2.32, helm
  ~>2.16): compatibility with control-plane versions 1.33-1.37 not verified — coverage gap.

## Removed APIs found and fixed (pull request)
Six `apiVersion`s in `charts/three-tier/templates/` are already removed from the Kubernetes API
(VERIFIED against the deprecation guide) and were patched in the accompanying PR, each with only the
apiVersion and the minimal structural change the new version requires:

- `admin-ingress.yaml`: `extensions/v1beta1` (removed 1.22) -> `networking.k8s.io/v1`
- `backend-hpa.yaml`: `autoscaling/v2beta1` (removed 1.25) -> `autoscaling/v2`
- `backend-pdb.yaml`: `policy/v1beta1` (removed 1.25) -> `policy/v1`
- `mysql-pdb.yaml`: `policy/v1beta1` (removed 1.25) -> `policy/v1`
- `mysql-backup-cronjob.yaml`: `batch/v1beta1` (removed 1.25) -> `batch/v1`
- `frontend-hpa.yaml`: `autoscaling/v2beta2` (removed 1.26) -> `autoscaling/v2`

The live cluster scan (`deprecated_apis.json`) found no removed/deprecated API calls currently being
made against the 1.32.13 API server, so the exposure is in these repo templates, not live traffic.

## Owners to warn
The app-repo map was generated from manifests + CODEOWNERS (no configured map was present). The
cloned repo (`k8s-microservices-app`) has no CODEOWNERS file, so owners are **unknown** for all 8
namespaces found (`default`, `demo`, `harness-delegate-ng`, `harness-preflight`, `kube-node-lease`,
`kube-public`, `kube-system`) — do not guess; have the repo admins confirm before merge.

## Support status
- Current (1.32): status EXTENDED — standard support ended 2026-03-23 (already past), extended
  support runs through 2027-03-23 (endoflife.date `amazon-eks`, fields `eol`/`extendedSupport`).
- Target (1.37): status STANDARD — standard support ends 2027-12-01, extended support through
  2028-12-01.
- Monthly fees: UNKNOWN (no official AWS pricing page was fetched).
- Urgency: **CRITICAL** — standard support for the current version has already ended; the cluster is
  running on paid extended support.

## Top blockers
1. Terraform provider version compatibility with EKS 1.33-1.37 not independently verified
   (`infra/eks/versions.tf`) — confirm before the first hop.
2. `targetgroupbindings.elbv2.k8s.aws` CRD stores `v1alpha1` but serves `v1alpha1` and `v1beta1` —
   verify the stored-version migration before any CRD schema change on the path.

## Coverage gaps
- Terraform provider version compatibility (`infra/eks/versions.tf`) with target EKS minors —
  needs scan (read only): provider changelog / EKS provider compatibility matrix.

## Score
- Initial: 50 (100 - 45 removed-API deduction, capped, - 5 coverage gap)
- Projected after the PR: 95 (all 6 removed-API findings fixed and validated)
