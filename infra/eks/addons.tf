# EKS core add-on versions per Kubernetes minor.
#
# Source: `aws eks describe-addon-versions --addon-name <addon> --kubernetes-version <minor>`
# (the default version AWS marks for that minor), read 2026-12-02 in us-east-1.
#
# Upgrade ordering for each control-plane hop (1.32 -> 1.33 -> ... -> 1.37):
#   1. bump var.cluster_version one minor at a time, apply (control plane first);
#   2. the add-ons below follow automatically on the same apply, because
#      cluster_addons in eks.tf reads this table for var.cluster_version;
#   3. only then roll the node groups.
# CoreDNS is the add-on that changes across hops (v1.11 -> v1.12 -> v1.13 -> v1.14);
# the older CoreDNS builds are not offered for the newer minors, so it cannot be
# pre-upgraded while the cluster is still on 1.32.
# vpc-cni and aws-ebs-csi-driver are offered at one version across 1.32 - 1.37.
#
# Re-run the AWS command above and refresh this table before each upgrade; AWS
# publishes new eksbuild numbers continuously.

locals {
  addon_versions = {
    "1.32" = {
      coredns            = "v1.11.4-eksbuild.104"
      kube-proxy         = "v1.32.13-eksbuild.72"
      vpc-cni            = "v1.22.4-eksbuild.14"
      aws-ebs-csi-driver = "v1.69.0-eksbuild.1"
    }
    "1.33" = {
      coredns            = "v1.12.4-eksbuild.82"
      kube-proxy         = "v1.33.10-eksbuild.69"
      vpc-cni            = "v1.22.4-eksbuild.14"
      aws-ebs-csi-driver = "v1.69.0-eksbuild.1"
    }
    "1.34" = {
      coredns            = "v1.12.4-eksbuild.82"
      kube-proxy         = "v1.34.6-eksbuild.69"
      vpc-cni            = "v1.22.4-eksbuild.14"
      aws-ebs-csi-driver = "v1.69.0-eksbuild.1"
    }
    "1.35" = {
      coredns            = "v1.13.2-eksbuild.75"
      kube-proxy         = "v1.35.3-eksbuild.69"
      vpc-cni            = "v1.22.4-eksbuild.14"
      aws-ebs-csi-driver = "v1.69.0-eksbuild.1"
    }
    "1.36" = {
      coredns            = "v1.14.7-eksbuild.35"
      kube-proxy         = "v1.36.0-eksbuild.65"
      vpc-cni            = "v1.22.4-eksbuild.14"
      aws-ebs-csi-driver = "v1.69.0-eksbuild.1"
    }
    "1.37" = {
      coredns            = "v1.14.7-eksbuild.35"
      kube-proxy         = "v1.37.0-eksbuild.39"
      vpc-cni            = "v1.22.4-eksbuild.14"
      aws-ebs-csi-driver = "v1.69.0-eksbuild.1"
    }
  }

  addon_versions_for_cluster = local.addon_versions[var.cluster_version]
}
