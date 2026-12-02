# Kubernetes upgrade plan: 1.32 -> 1.37

Cluster `kube-pilot` (EKS, prod-eks), scan `bE8NTNfUSKClDvzIaIbg5A`.

**Readiness: AMBER** — initial score 55/100, projected 70/100 after the fixes in the pull request.

## Control plane hops (one minor per hop)
- -> **1.33** [FLAGGED]: standard control-plane hop; merge the apiVersion fixes in this PR first — the chart still has 2 PodSecurityPolicy manifests (no replacement, policy/v1beta1) that are already unusable on the current 1.32 control plane and must be migrated to Pod Security Admission or an admission controller (e.g. OPA Gatekeeper/Kyverno) before this chart is applied again
  Release notes: https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html
- -> **1.34** [OK]: standard control-plane hop
  Release notes: https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html
- -> **1.35** [OK]: standard control-plane hop
  Release notes: https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html
- -> **1.36** [OK]: standard control-plane hop
  Release notes: https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html
- -> **1.37** [OK]: standard control-plane hop
  Release notes: https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html

## Node pool hops (kubelet version-skew limited, n-3 ASSUMED)
- -> **1.32**: starting point, in sync with the control plane (skew 0). Skew limit used: kubelet may lag the control plane by up to 3 minor versions (n-3, ASSUMED from the general Kubernetes version-skew policy, not fetched this run).
- -> **1.34**: roll node pools (general + delegate AMI/kubelet bump) once the control plane reaches 1.35, to stay within the n-3 skew limit
- -> **1.36**: roll node pools again before the final control-plane hop so skew never exceeds the limit
- -> **1.37**: final node pool roll, matches the target control-plane version

## Platform checks (EKS) — VERIFIED from scanned facts, else ASSUMED
- VERIFIED: IRSA is enabled for the cluster (infra/eks/eks.tf `enable_irsa = true`) and the EBS CSI driver add-on uses an IRSA role; no EKS Pod Identity associations found in Terraform.
- VERIFIED: node pools use AL2023 (general + delegate), arm64 (Graviton); kubelet v1.32.13 matches the control plane, so there is no skew violation today.
- ASSUMED: add-on images (aws-load-balancer-controller v2.8.1, coredns v1.11.4, ebs-csi-driver v1.69.0, VPC CNI v1.22.4, kube-proxy v1.32.13) were only read from the cluster; their compatibility with 1.33-1.37 was not checked against AWS release notes in this run (out of scope — no cloud API or release-note fetch was performed), so verify each against the EKS add-on version matrix before every hop.
- ASSUMED: kubelet/control-plane version-skew limit used for the node-hop plan is n-3 (standard Kubernetes policy), not fetched this run.

## Risk narrative
- VERIFIED (repo scan): 8 removed Kubernetes APIs are still referenced in `charts/three-tier/templates/` — all removed at or before 1.32, so they are already unusable on the *current* control plane, not just a future blocker.
- 6 of 8 were patched in this PR (apiVersion swapped to the documented replacement; validated that the old apiVersion is gone and the templates still parse). 2 are `PodSecurityPolicy` (`policy/v1beta1`), which has no replacement API and needs a human migration to Pod Security Admission or an admission controller (e.g. Kyverno/OPA Gatekeeper).
- ASSUMED/flagged: the Ingress fix (`admin-ingress.yaml`) and the backend HPA fix (`backend-hpa.yaml`) only swap `apiVersion` as scoped; their field bodies (`serviceName`/`servicePort`, `targetAverageUtilization`) still use the old API's field names and need a follow-up structural edit before `networking.k8s.io/v1` / `autoscaling/v2` will accept them.
- VERIFIED (endoflife.date): EKS 1.32 is in EXTENDED support (standard support ended 2026-03-23, extended support ends 2027-03-23). EKS 1.37 is in STANDARD support (ends 2027-12-01, extended support ends 2028-12-01). Urgency: **MEDIUM**.

## Owners to warn (namespaces found in the cloned repo's manifests)
- `argocd` (repo k8s-microservices-app, files: argocd/dev-aks/apps.yaml, argocd/onprem/apps.yaml, argocd/prod-eks/apps.yaml) — owners: unknown
- `demo` (repo k8s-microservices-app, files: argocd/dev-aks/apps.yaml, argocd/onprem/apps.yaml, argocd/prod-eks/apps.yaml) — owners: unknown
- `default` (repo k8s-microservices-app, files: argocd/dev-aks/apps.yaml, argocd/onprem/apps.yaml, argocd/prod-eks/apps.yaml) — owners: unknown
- `cert-manager` (repo k8s-microservices-app, files: argocd/dev-aks/apps.yaml, argocd/onprem/apps.yaml, argocd/prod-eks/apps.yaml) — owners: unknown
- `ingress-nginx` (repo k8s-microservices-app, files: argocd/dev-aks/apps.yaml, argocd/onprem/apps.yaml, argocd/prod-eks/apps.yaml) — owners: unknown
- `harness-preflight` (repo k8s-microservices-app, files: evals/harness/judge_test_pipeline.yaml, harness-backups/K8sPreflightAgentPipelineKubePilot.before-fee-removal.yaml, harness-backups/PreflightAgentPipelineKubePilot.before-fee-removal.yaml) — owners: unknown
- `reporting` (repo k8s-microservices-app, files: gitops/onprem/apps.yaml, platform/flowcontrol/base/flowschema.yaml, platform/service-inventory/base/kustomization.yaml) — owners: unknown

## Coverage gaps
- none — all 6 cluster fact files were collected `ok`, and both the deprecation map and app-repo map were generated successfully since no configured map files existed at the configured paths.

_Plan only: nothing was upgraded, no cluster writes were made._