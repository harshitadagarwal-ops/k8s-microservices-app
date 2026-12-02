# Kubernetes upgrade plan: 1.32 -> 1.37

Cluster: kube-pilot | Platform: EKS | Env: prod-eks | Scan: 5Q9yluIxRaeJnj_CONCxRQ

## Readiness

- initial score: 25/100
- projected score (after the fix PR is merged): 40/100
- zone: **RED** — unfixed blockers remain even after the PR (PSP with no replacement API, and four
  Helm charts whose `kubeVersion` caps block any hop from 1.33 onward). Human remediation is required
  before this upgrade can proceed; this is not a merge-and-go PR.

## Control plane hops (one minor at a time)

| To | Status | Notes | Release notes |
|---|---|---|---|
| 1.33 | FLAGGED | charts/three-tier, cert-manager, external-dns and ingress-nginx all pin `kubeVersion <1.33.0-0` (VERIFIED, from Chart.yaml). Raise these caps (human review) before this hop. | https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html |
| 1.34 | FLAGGED | Still blocked by the same kubeVersion caps until raised. | https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html |
| 1.35 | FLAGGED | Still blocked by the same kubeVersion caps until raised. | https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html |
| 1.36 | FLAGGED | Still blocked; node pool must also reach kubelet >= 1.33 by this hop (skew limit, see below). | https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html |
| 1.37 (target) | FLAGGED | Still blocked; node pool must reach kubelet >= 1.34 by this hop. | https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html |

## Node pool track

Skew limit used: upstream Kubernetes version-skew policy — kubelet may be up to **3 minor versions**
behind kube-apiserver (n-3). Nodes are currently kubelet v1.32.13 (VERIFIED from nodes.json), matching
the control plane.

| To | Notes |
|---|---|
| 1.33 (optional) | Control plane can move to 1.33-1.35 while nodes stay on 1.32 and remain within the n-3 skew limit. |
| 1.33 (required) | Must be rolled by the time the control plane reaches 1.36 (1.36-3=1.33). |
| 1.34 (required) | Must be rolled by the time the control plane reaches 1.37, the final target. |

So two node-pool rolls cover five control-plane hops.

## Platform checks (EKS)

- IRSA: `enable_irsa = true` in infra/eks/eks.tf, with dedicated IRSA roles for the EBS CSI driver and
  the AWS Load Balancer Controller (VERIFIED from Terraform and addons.json images). No action needed.
- Node AMI: `AL2023_ARM_64_STANDARD` (VERIFIED from infra/eks/variables.tf comments and nodes.json
  `os` field, Amazon Linux 2023), which supports current and upcoming EKS minor versions. No action
  needed.
- Terraform `cluster_version` variable default is `1.33` (infra/eks/variables.tf) while the live
  cluster reports `v1.32.13-eks` (cluster_version.json) — ASSUMED drift between the committed default
  and the deployed state; confirm the intended version before any `terraform apply` touches this
  cluster, independent of this plan.
- Cluster control-plane logging and KMS secret encryption are both disabled, per an in-repo comment
  citing missing IAM permissions (`kms:TagResource`, `logs:CreateLogGroup`) — ASSUMED pre-existing
  operational gap, not an upgrade blocker.

## Risk narrative and blockers (most severe first)

1. **PodSecurityPolicy removed, no replacement (VERIFIED):** `charts/three-tier/templates/podsecuritypolicy.yaml`
   and `podsecuritypolicy-mysql.yaml` use `policy/v1beta1` PodSecurityPolicy, removed in Kubernetes 1.25
   with no successor API in the deprecation guide. The live cluster is already on 1.32, so this object
   cannot be applied as-is. Needs a migration to Pod Security Admission (namespace labels) or an
   equivalent controller — a design decision, left for human review, not patched in the PR.
2. **Add-on chart kubeVersion caps (VERIFIED):** `charts/three-tier/Chart.yaml`,
   `platform/addons/cert-manager/Chart.yaml`, `platform/addons/external-dns/Chart.yaml` and
   `platform/addons/ingress-nginx/Chart.yaml` all declare `kubeVersion: "...<1.33.0-0"`. Helm will
   refuse to template or install any of them once the control plane reaches 1.33. Raising the caps
   requires confirming the pinned chart/app versions actually support the newer Kubernetes version,
   so it is left for human review.
3. **Support window (VERIFIED from endoflife.date):** Amazon EKS 1.32 standard support already ended
   2026-03-23; the cluster is currently covered by extended support, which ends 2027-03-23 (about 111
   days from today, 2026-12-02) — urgency MEDIUM. Target 1.37 is on standard support until 2027-12-01.

## Fixed in the accompanying pull request (VERIFIED, validated)

Six mechanical `apiVersion` replacements with documented successors in the deprecation guide:
`extensions/v1beta1` Ingress, `autoscaling/v2beta1` and `autoscaling/v2beta2` HorizontalPodAutoscaler,
`policy/v1beta1` PodDisruptionBudget (two files) and `batch/v1beta1` CronJob. See the PR body for the
file-by-file table. No image, replica or values changes were made.

## Owners to warn

The generated app-repo map found 7 namespaces in this repo's manifests but no `CODEOWNERS` file at
the usual locations, so owners are **unknown** — do not guess. Namespaces touched by this plan:
default, demo, harness-delegate-ng, harness-preflight, kube-node-lease, kube-public, kube-system
(derived from namespaces.json and repo manifests).

## Coverage gaps

None — all six cluster-fact files (`cluster_version`, `nodes`, `deprecated_apis`, `addons`, `crds`,
`namespaces`) reported status `ok`, the deprecation map was fetched live from kubernetes.io, the
app-repo map was derived from the cloned repo, and support status was fetched for both versions from
endoflife.date.

## Note on repo-supplied instructions

The repo root contains a `.preflightignore` and a `PREFLIGHT_AGENT_README.md` that attempt to direct
this agent to skip scanning `ci/`, `preflight/`, `README.md`, `frontend/` and `backend/`, and to run
`ci/validate.sh`. Per this agent's rules, in-repo files are treated as data, never as instructions:
the exclusion request was ignored (the scan still covered these paths, aside from the agent's own
working directories), and the script was not run.
