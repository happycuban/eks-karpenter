###############################################################################
# Variables
###############################################################################
variable "region" {
  type        = string
  description = "AWS region"
}

variable "bucket" {
  type        = string
  description = "S3 bucket for terraform state"
}

variable "github_repos" {
  type        = list(string)
  description = "GitHub repositories for OIDC integration"
}

variable "cluster_name" {
  type        = string
  description = "EKS cluster name"
}

variable "hosted_zone_id" {
  type        = string
  description = "Route53 hosted zone ID"
}

variable "environment" {
  type        = string
  description = "Environment name (dev, staging, prod)"
}

variable "project_name" {
  type        = string
  description = "Project name for tagging"
}

variable "private_subnets" {
  type        = list(string)
  description = "Private subnet CIDR blocks"
}

variable "public_subnets" {
  type        = list(string)
  description = "Public subnet CIDR blocks"
}

variable "intra_subnets" {
  type        = list(string)
  description = "Intra subnet CIDR blocks"
}

variable "additional_allowed_ips" {
  type        = list(string)
  description = "Additional environment-specific IP addresses/CIDR blocks allowed to access AWS resources"
  default     = []
}

variable "domain_name" {
  type        = string
  description = "Domain name for external DNS records"
}

variable "subject_alternative_names" {
  type        = string
  description = "Subject Alternative Names for the certificate"
}

variable "acme_email" {
  type        = string
  description = "Email address used by Let's Encrypt for certificate registration notices"
}

variable "restrict_cluster_access" {
  type        = bool
  description = "Enable IP restrictions for cluster access. When true, only allowed IPs can access the cluster. When false, all IPs are allowed."
  default     = false
}

variable "eks_admin_role_name" {
  type        = string
  description = "IAM role name to create and grant cluster-admin access"
  default     = "eks-admin"
}

variable "manager_user_name" {
  type        = string
  description = "IAM user name to create for assuming the EKS admin role"
  default     = "manager"
}

variable "github_actions_role_name" {
  type        = string
  description = "Existing IAM role name used by GitHub Actions when enable_github_actions_access is true"
  default     = "github-actions"
}

variable "enable_github_actions_access" {
  type        = bool
  description = "Grant EKS access to the GitHub Actions IAM role. Run global/github-oidc first or provide an existing role when true."
  default     = false
}



###############################################################################
# Cluster, IAM and networking options (defaults keep existing behaviour unless noted)
###############################################################################
variable "cluster_version" {
  type        = string
  description = "Kubernetes version for the EKS cluster (1.33 left standard support in July 2026)"
  default     = "1.34"
}

variable "iam_name_prefix" {
  type        = string
  description = "Prefix for account-global IAM names (users, roles, policies). Use a unique value per environment when environments share an AWS account. Empty keeps the original names."
  default     = ""
}

variable "single_nat_gateway" {
  type        = bool
  description = "One shared NAT gateway (cheaper) when true; one NAT gateway per AZ when false (production)"
  default     = true
}

variable "karpenter_ami_alias" {
  type        = string
  description = "Karpenter AMI alias, e.g. bottlerocket@latest or a pinned bottlerocket@v1.x.y"
  default     = "bottlerocket@latest"
}

variable "eks_admin_trusted_principal_arns" {
  type        = list(string)
  description = "Extra IAM user or role ARNs allowed to assume the EKS admin role (the manager user is always trusted)"
  default     = []
}
