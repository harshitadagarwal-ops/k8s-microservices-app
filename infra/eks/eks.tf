# kube-pilot EKS cluster — deployable and reachable.
#   - public API endpoint        -> so kubectl / Argo CD work from your laptop
#   - Graviton (ARM) + Spot nodes -> cost-optimized (see node group below)
#   - EBS CSI driver add-on + IRSA -> so the app's MySQL gp3 PVC can bind

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "20.31.6"

  cluster_name    = var.cluster_name
  cluster_version = var.cluster_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # Reachable from outside the VPC for a hands-on practical.
  cluster_endpoint_public_access  = true
  cluster_endpoint_private_access = true

  enable_irsa = true

  # This account's role lacks kms:TagResource and logs:CreateLogGroup, so the
  # module's optional KMS secret-encryption key and CloudWatch control-plane
  # logging are disabled. Secrets still work (stored unencrypted-at-rest by the
  # default AWS-managed mechanism); control-plane logs just aren't shipped.
  create_kms_key                         = false
  cluster_encryption_config              = {}
  create_cloudwatch_log_group            = false
  cluster_enabled_log_types              = []

  # Cluster admins are listed explicitly (var.cluster_admin_arns). The module's
  # "cluster creator" option is OFF on purpose: it grants admin only to whoever runs
  # `terraform apply` and removes the previous person's entry, which locked a team
  # member out of the cluster on 2026-11-18.
  enable_cluster_creator_admin_permissions = false

  access_entries = {
    for name, arn in var.cluster_admin_arns : name => {
      principal_arn = arn
      policy_associations = {
        admin = {
          policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = { type = "cluster" }
        }
      }
    }
  }

  # Versions are pinned per Kubernetes minor from addons.tf (verified against
  # `aws eks describe-addon-versions`), so each control-plane hop moves the add-ons
  # with it instead of floating.
  cluster_addons = {
    coredns = {
      addon_version = local.addon_versions_for_cluster["coredns"]
    }
    kube-proxy = {
      addon_version = local.addon_versions_for_cluster["kube-proxy"]
    }
    vpc-cni = {
      addon_version = local.addon_versions_for_cluster["vpc-cni"]
    }
    aws-ebs-csi-driver = {
      addon_version            = local.addon_versions_for_cluster["aws-ebs-csi-driver"]
      service_account_role_arn = module.ebs_csi_irsa.iam_role_arn
    }
  }

  eks_managed_node_groups = {
    # Graviton (ARM) + Spot for cost savings:
    #   - AL2023_ARM_64_STANDARD  -> Graviton AMI (~20% cheaper than x86)
    #   - capacity_type SPOT       -> up to ~70% off on-demand
    #   - t4g.medium               -> Graviton equiv of t3.medium (2 vCPU / 4 GiB)
    #     kept at medium (not smaller) because node memory requests ~83% and the
    #     Harness delegate alone requests ~2Gi; smaller would break scheduling.
    # NOTE: all container images must have arm64 builds (app images rebuilt
    # multi-arch; delegate image is already multi-arch).
    general = {
      ami_type       = "AL2023_ARM_64_STANDARD"
      capacity_type  = "SPOT"
      instance_types = var.node_instance_types

      min_size     = var.node_min_size
      max_size     = var.node_max_size
      desired_size = var.node_desired_size
    }

    # Small On-Demand Graviton node reserved for the Harness delegate, so Spot
    # reclaims of the "general" group can't take the delegate down. The taint
    # keeps app pods off it; the delegate gets a matching toleration and a
    # nodeSelector (see infra/delegate/values.yaml).
    delegate = {
      ami_type       = "AL2023_ARM_64_STANDARD"
      capacity_type  = "ON_DEMAND"
      instance_types = var.delegate_instance_types

      min_size     = 1
      max_size     = 1
      desired_size = 1

      labels = {
        workload = "harness-delegate"
      }
      taints = {
        delegate = {
          key    = "dedicated"
          value  = "harness-delegate"
          effect = "NO_SCHEDULE"
        }
      }
    }
  }

  tags = var.tags
}

# IRSA role for the EBS CSI driver so it can create/attach EBS volumes.
module "ebs_csi_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.44"

  # "-v2": the original kube-pilot-ebs-csi role is orphaned in IAM (this user
  # can't delete or re-trust IAM roles), so rebuilds use a fresh role name.
  role_name             = "${var.cluster_name}-ebs-csi-v5"
  attach_ebs_csi_policy = true

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["kube-system:ebs-csi-controller-sa"]
    }
  }

  tags = var.tags
}

# Default gp3 StorageClass so PVCs like the app's MySQL volume bind automatically.
resource "kubernetes_storage_class_v1" "gp3" {
  metadata {
    name = "gp3"
    annotations = {
      "storageclass.kubernetes.io/is-default-class" = "true"
    }
  }
  storage_provisioner    = "ebs.csi.aws.com"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true
  parameters = {
    type = "gp3"
  }

  depends_on = [module.eks]
}
