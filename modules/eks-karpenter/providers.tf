###############################################################################
# Required Providers (no provider configuration in this module)
#
# Provider blocks live in the calling root (environments/<env>/providers.tf) and are passed
# down implicitly (aws, helm, kubectl default, kubernetes) or explicitly (aws.virginia,
# kubectl.alekc). This follows HashiCorp's guidance that modules should not configure providers.
###############################################################################
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.53"
      # Used for ECR Public auth, which must be queried in us-east-1
      configuration_aliases = [aws.virginia]
    }
    helm = {
      # Helm provider v3 attribute syntax (`kubernetes = {...}`, `set = [...]`) is used below
      source  = "hashicorp/helm"
      version = "~> 3.1"
    }
    kubectl = {
      source  = "alekc/kubectl"
      version = ">= 2.1.3"
      # Alias used for the Karpenter NodePool/EC2NodeClass and Traefik/Argo CRD manifests
      configuration_aliases = [kubectl.alekc]
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23"
    }
  }
}
