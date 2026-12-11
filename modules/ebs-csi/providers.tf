###############################################################################
# Required Providers (no provider configuration in modules)
#
# The kubectl provider is inherited from the calling root's default `kubectl` configuration.
###############################################################################
terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
    kubectl = {
      source  = "alekc/kubectl"
      version = ">= 2.1.3"
    }
  }
}
