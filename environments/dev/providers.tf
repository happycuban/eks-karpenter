###############################################################################
# Provider configuration (lives in the root, not in modules)
#
# Kubernetes providers authenticate with `aws eks get-token` (see AGENTS.md).
###############################################################################
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.53"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.1"
    }
    kubectl = {
      source  = "alekc/kubectl"
      version = ">= 2.1.3"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23"
    }
  }
}

provider "aws" {
  region = var.region
}

# ECR Public authorization tokens are only issued from us-east-1
provider "aws" {
  alias  = "virginia"
  region = "us-east-1"
}

provider "helm" {
  kubernetes = {
    host                   = module.eks_karpenter.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks_karpenter.cluster_certificate_authority_data)
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", var.cluster_name, "--region", var.region]
    }
  }
}

provider "kubernetes" {
  host                   = module.eks_karpenter.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks_karpenter.cluster_certificate_authority_data)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", var.cluster_name, "--region", var.region]
  }
}

# Default kubectl provider (used by modules/ebs-csi and any module that does not pick an alias)
provider "kubectl" {
  apply_retry_count      = 5
  host                   = module.eks_karpenter.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks_karpenter.cluster_certificate_authority_data)
  load_config_file       = false
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", var.cluster_name, "--region", var.region]
  }
}

# Aliased kubectl provider used by modules/eks-karpenter
provider "kubectl" {
  alias                  = "alekc"
  apply_retry_count      = 5
  host                   = module.eks_karpenter.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks_karpenter.cluster_certificate_authority_data)
  load_config_file       = false
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", var.cluster_name, "--region", var.region]
  }
}
