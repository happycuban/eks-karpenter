###############################################################################
# Module: S3
###############################################################################
#module "s3" {
#  source = "../../modules/s3"
#
#  region = var.region
#  bucket = var.bucket
#}

###############################################################################
# Module: EKS Karpenter
# Providers are configured in providers.tf; the module only declares what it needs.
###############################################################################
module "eks_karpenter" {
  source = "../../modules/eks-karpenter"

  providers = {
    aws.virginia  = aws.virginia
    kubectl.alekc = kubectl.alekc
  }

  region                           = var.region
  env                              = var.environment
  cluster_name                     = var.cluster_name
  cluster_version                  = var.cluster_version
  hosted_zone_id                   = var.hosted_zone_id
  private_subnets                  = var.private_subnets
  public_subnets                   = var.public_subnets
  intra_subnets                    = var.intra_subnets
  additional_allowed_ips           = var.additional_allowed_ips
  domain_name                      = var.domain_name
  subject_alternative_names        = var.subject_alternative_names
  acme_email                       = var.acme_email
  restrict_cluster_access          = var.restrict_cluster_access
  eks_admin_role_name              = var.eks_admin_role_name
  eks_admin_trusted_principal_arns = var.eks_admin_trusted_principal_arns
  manager_user_name                = var.manager_user_name
  github_actions_role_name         = var.github_actions_role_name
  enable_github_actions_access     = var.enable_github_actions_access
  iam_name_prefix                  = var.iam_name_prefix
  single_nat_gateway               = var.single_nat_gateway
  karpenter_ami_alias              = var.karpenter_ami_alias
}

###############################################################################
# Module: KMS Key
###############################################################################
module "kms-key" {
  source = "../../modules/kms-key"

  region       = var.region
  env          = var.environment
  cluster_name = var.cluster_name
}

###############################################################################
# Module: EBS CSI
###############################################################################
module "ebs_csi" {
  source = "../../modules/ebs-csi"

  region                       = var.region
  env                          = var.environment
  cluster_name                 = var.cluster_name
  kubernetes_version           = var.cluster_version
  ebs_csi_kms                  = module.kms-key.key_arn
  create_default_storage_class = true
}
