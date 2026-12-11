###############################################################################
# Provider configuration (root-level; modules inherit it)
###############################################################################
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.53"
    }
  }
}

provider "aws" {
  region = var.region
}
