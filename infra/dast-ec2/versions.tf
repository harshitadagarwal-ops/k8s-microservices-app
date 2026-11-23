terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }

  # Reuses the same state bucket/lock table as infra/eks, different key so
  # the two roots never collide.
  backend "s3" {
    bucket         = "kube-pilot-tfstate-105673693246-use1"
    key            = "dast-ec2/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "kube-pilot-tflock"
    encrypt        = true
  }
}

provider "aws" {
  region = var.region
}
