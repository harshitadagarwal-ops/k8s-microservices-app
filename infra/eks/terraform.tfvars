region          = "us-east-1"
cluster_name    = "kube-pilot"
cluster_version = "1.32"   # extended support: $0.60/cluster-hr control plane (upgrade-test baseline)
vpc_cidr        = "10.0.0.0/16"

# Graviton (ARM) + Spot node group. >=2 vCPU types only (delegate needs 1 CPU).
node_instance_types = [
  "t4g.medium", "t4g.large", "t4g.xlarge",
  "m6g.large", "m7g.large", "m8g.large", "m6g.xlarge", "m7g.xlarge",
  "c6g.large", "c7g.large", "c8g.large", "c6g.xlarge", "c7g.xlarge",
  "r6g.large", "r7g.large",
]
node_min_size     = 2
node_max_size     = 3
node_desired_size = 2

# Cluster admins (EKS access entries + AmazonEKSClusterAdminPolicy). Add teammates here;
# whoever runs terraform does NOT get access automatically.
cluster_admin_arns = {
  harshita = "arn:aws:iam::105673693246:user/Harshita-Agarwal-Avyka"
  pragati  = "arn:aws:iam::105673693246:user/Pragati-Saxena-Avyka"
  greeshma = "arn:aws:iam::105673693246:user/Greeshma-Gokuldas-Avyka"
}

# On-Demand node reserved for the Harness delegate (not affected by Spot reclaims).
delegate_instance_types = ["t4g.medium"]

# AWS Load Balancer Controller (ALB/NLB for Ingress). Set false to skip.
enable_lb_controller        = true
lb_controller_chart_version = "1.8.1"
