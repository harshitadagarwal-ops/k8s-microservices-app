# Kubernetes Upgrade Plan: 1.32 → 1.37
**Cluster:** preflight-onprem | **Platform:** SELF_MANAGED | **Env:** onprem-k8s | **Scan:** 51282999440
**Zone:** AMBER | **Score:** 42 initial → 87 projected (after PR merge)

---
## Support Status
| Version | Status | Standard End | Extended End |
|---------|--------|-------------|--------------|
| 1.32    | **EOL** | 2025-12-28 | 2026-02-28 |
| 1.37    | STANDARD | 2027-08-28 | 2027-10-28 |

**Urgency: CRITICAL** – Kubernetes 1.32 reached EOL 2026-02-28, which has already passed (today 2026-12-23).
Upgrade is overdue. Source: endoflife.date/api/kubernetes.json

---
## Hop Plan – Control Plane (every minor, kubeadm upgrade)
Skew policy: kubelet may lag kube-apiserver by at most **3 minor versions** (Kubernetes policy since 1.28).

| Hop | Status | Notes | Release |
|-----|--------|-------|---------|
| → 1.33 | FLAGGED | flowcontrol.apiserver.k8s.io/v1beta3 removed here (repo fixed). kubeadm upgrade apply 1.33.x. | [CHANGELOG-33](https://github.com/kubernetes/kubernetes/blob/master/CHANGELOG/CHANGELOG-33.md) |
| → 1.34 | OK | Standard hop. | [CHANGELOG-34](https://github.com/kubernetes/kubernetes/blob/master/CHANGELOG/CHANGELOG-34.md) |
| → 1.35 | OK | Recommended: upgrade ArgoCD and ingress-nginx at or before this hop. | [CHANGELOG-35](https://github.com/kubernetes/kubernetes/blob/master/CHANGELOG/CHANGELOG-35.md) |
| → 1.36 | OK | Standard hop. | [CHANGELOG-36](https://github.com/kubernetes/kubernetes/blob/master/CHANGELOG/CHANGELOG-36.md) |
| → 1.37 | OK | Final hop. Verify add-on compatibility before proceeding. | [CHANGELOG-37](https://github.com/kubernetes/kubernetes/blob/master/CHANGELOG/CHANGELOG-37.md) |

## Hop Plan – Node Pools
| Node Roll | Notes |
|-----------|-------|
| → 1.35 | Upgrade worker nodes after CP reaches 1.35. Nodes may stay at 1.32 until CP is 1.35 (within 3-minor skew). Drain/uncordon one node at a time. |
| → 1.37 | Upgrade remaining nodes to 1.37 after CP reaches 1.37. Nodes at 1.35 are within skew at 1.37 CP. |

---
## Findings

### Removed APIs in Repo (all fixed by this PR – 9 distinct apiVersions across 16 files)
All fixed in repo. Human review required before merge. Ingress spec fields
(serviceName/servicePort) need manual migration to networking.k8s.io/v1 format.

| File | Old apiVersion | New apiVersion | Removed in |
|------|---------------|----------------|-----------|
| platform/legacy/api-hpa.yaml | autoscaling/v2beta2 | autoscaling/v2 | 1.26 |
| platform/legacy/api-ingress.yaml | networking.k8s.io/v1beta1 | networking.k8s.io/v1 | 1.22 |
| platform/legacy/api-pdb.yaml | policy/v1beta1 | policy/v1 | 1.25 |
| platform/legacy/batch-flowschema.yaml | flowcontrol.apiserver.k8s.io/v1beta3 | flowcontrol.apiserver.k8s.io/v1 | 1.32 |
| platform/legacy/portal-ingress.yaml | extensions/v1beta1 | networking.k8s.io/v1 | 1.22 |
| platform/legacy/priorityclass.yaml | scheduling.k8s.io/v1beta1 | scheduling.k8s.io/v1 | 1.22 |
| platform/legacy/reader-rbac.yaml | rbac.authorization.k8s.io/v1beta1 | rbac.authorization.k8s.io/v1 | 1.22 |
| platform/legacy/report-cronjob.yaml | batch/v1beta1 | batch/v1 | 1.25 |
| platform/legacy/worker-hpa.yaml | autoscaling/v2beta1 | autoscaling/v2 | 1.25 |
| platform/legacy/worker-pdb.yaml | policy/v1beta1 | policy/v1 | 1.25 |
| charts/three-tier/templates/mysql-pdb.yaml | policy/v1beta1 | policy/v1 | 1.25 |
| charts/three-tier/templates/frontend-hpa.yaml | autoscaling/v2beta2 | autoscaling/v2 | 1.26 |
| charts/three-tier/templates/admin-ingress.yaml | extensions/v1beta1 | networking.k8s.io/v1 | 1.22 |
| charts/three-tier/templates/backend-pdb.yaml | policy/v1beta1 | policy/v1 | 1.25 |
| charts/three-tier/templates/backend-hpa.yaml | autoscaling/v2beta1 | autoscaling/v2 | 1.25 |
| charts/three-tier/templates/mysql-backup-cronjob.yaml | batch/v1beta1 | batch/v1 | 1.25 |

### Add-ons (ASSUMED – verify before upgrade)
- **ArgoCD v2.14.0-rc7** – pre-release running in production. Upgrade to a stable GA release before the cluster upgrade. (ASSUMED – check ArgoCD compatibility matrix)
- **ingress-nginx v1.11.3** – verify compatibility with 1.37 before the final hop. (ASSUMED)
- **cert-manager v1.16.2** – verify compatibility with 1.37. (ASSUMED)
- **kindnet v20241212-9f82dd49** – kind-specific CNI; ensure it is replaced or updated for self-managed production use.

### No live deprecated API calls detected (VERIFIED)
deprecated_apis.json from the cluster scan is empty.

---
## Owners to Warn
No CODEOWNERS file found in the repo. Owners: **unknown** – contact the repo maintainers manually.

---
## Coverage Gaps
1. needs scan (read only): kubeadm config and etcd health (self-managed prerequisites)
2. ASSUMED: ArgoCD v2.14.0-rc7 compatibility with Kubernetes 1.33–1.37
3. ASSUMED: ingress-nginx v1.11.3 compatibility with Kubernetes 1.37
4. ASSUMED: cert-manager v1.16.2 compatibility with Kubernetes 1.37
5. ASSUMED: Ingress spec fields may need migration beyond apiVersion change

---
## Score Deductions
- Removed APIs (9 distinct, capped at max 45): –45 (all fixed by this PR)
- Add-on ordering – ArgoCD RC: –4
- Add-on ordering – ingress-nginx: –4
- Coverage gap – kubeadm/etcd not scanned: –5
- **Initial: 42 | Projected after PR merge: 87 | Zone: AMBER**
