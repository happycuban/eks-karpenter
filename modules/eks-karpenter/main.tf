###############################################################################
# Local Values
###############################################################################
locals {
  # Combine base IPs from module with additional environment-specific IPs
  allowed_ips = concat(var.base_allowed_ips, var.additional_allowed_ips)

  # Optional prefix for account-global IAM names (users, roles, policies). Empty keeps the
  # historical names; set iam_name_prefix per environment when dev and pro share an account.
  iam_prefix = var.iam_name_prefix == "" ? "" : "${var.iam_name_prefix}-"

  # First three AZs in alphabetical order. For regions where ${region}a/b/c are available this
  # yields exactly the same list as before, so existing subnets are not replaced.
  azs = slice(sort(data.aws_availability_zones.available.names), 0, 3)
}

###############################################################################
# VPC
###############################################################################
resource "aws_eip" "nat" {
  # One shared EIP for the single NAT gateway. Multi-NAT mode lets the VPC module allocate EIPs.
  count  = var.single_nat_gateway ? 1 : 0
  domain = "vpc"

  tags = {
    Name = var.env
    Env  = var.env
  }
}

# Keeps the existing EIP in state when it became count-indexed.
moved {
  from = aws_eip.nat
  to   = aws_eip.nat[0]
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.13.0"

  name = "${var.env}-vpc"
  cidr = "10.0.0.0/16"

  azs             = local.azs
  private_subnets = var.private_subnets
  public_subnets  = var.public_subnets
  intra_subnets   = var.intra_subnets

  enable_dns_hostnames = true
  enable_dns_support   = true
  enable_nat_gateway   = true

  # single_nat_gateway = cheapest, but an AZ outage removes egress for the whole cluster.
  # Set false (one NAT per AZ) for production.
  single_nat_gateway     = var.single_nat_gateway
  one_nat_gateway_per_az = !var.single_nat_gateway
  reuse_nat_ips          = var.single_nat_gateway
  external_nat_ip_ids    = var.single_nat_gateway ? [aws_eip.nat[0].id] : []

  map_public_ip_on_launch = true

  public_subnet_tags = {
    "kubernetes.io/role/elb"                    = 1
    "kubernetes.io/cluster/${var.cluster_name}" = "owned"
  }

  private_subnet_tags = {
    "kubernetes.io/role/internal-elb"           = 1
    "kubernetes.io/cluster/${var.cluster_name}" = "owned"
    # Tags subnets for Karpenter auto-discovery
    "karpenter.sh/discovery" = var.cluster_name
  }

  tags = {
    Env = var.env
  }
}

###############################################################################
# EKS
###############################################################################
# The cluster IAM role is created by the terraform-aws-eks module (create_iam_role defaults to true),
# which also attaches AmazonEKSClusterPolicy. The previous standalone role was never used by the
# cluster and AmazonEKSServicePolicy is legacy, so it was removed.
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "20.37.2"

  cluster_name = var.cluster_name
  # Kubernetes 1.33 left standard support in July 2026. Default is 1.34; see AGENTS.md before upgrading.
  cluster_version = var.cluster_version

  cluster_endpoint_public_access       = true
  cluster_endpoint_public_access_cidrs = var.restrict_cluster_access ? local.allowed_ips : ["0.0.0.0/0"]

  cluster_addons = {
    coredns = {}
    eks-pod-identity-agent = {
      before_compute = true
    }
    kube-proxy = {}
    vpc-cni = {
      before_compute = true
    }
  }

  vpc_id                   = module.vpc.vpc_id
  subnet_ids               = module.vpc.private_subnets
  control_plane_subnet_ids = module.vpc.intra_subnets

  eks_managed_node_groups = {
    karpenter = {
      # Starting on 1.30, AL2023 is the default AMI type for EKS managed node groups
      ami_type       = "BOTTLEROCKET_x86_64" # BOTTLEROCKET_x86_64: Best for Kubernetes-focused, security-conscious, immutable infrastructure. AL2023_x86_64_STANDARD: Best for general workloads that need package management, scripting, and flexibility.
      instance_types = ["t3.medium"]

      min_size     = 2
      max_size     = 5
      desired_size = 2

      labels = {
        # Used to ensure Karpenter runs on nodes that it does not manage
        "karpenter.sh/controller" = "true"
      }

      taints = {
        # This Taint aims to keep just EKS Addons and Karpenter running on this MNG
        # The pods that do not tolerate this taint should run on nodes created by Karpenter
        addons = {
          key    = "CriticalAddonsOnly"
          value  = "true"
          effect = "NO_SCHEDULE"
        },
      }
    }
  }

  # Cluster access entry
  # Disable automatic cluster creator to prevent GitHub Actions from becoming the creator
  # We explicitly manage access entries below to ensure consistent permissions
  enable_cluster_creator_admin_permissions = false

  # Grant access to both GitHub Actions and maintain personal cluster creator access
  access_entries = merge({
    # Cluster admin via the eks-admin role (assumed by the manager user and trusted principals)
    cluster_creator = {
      principal_arn = aws_iam_role.eks_admin.arn
      type          = "STANDARD"
      policy_associations = {
        admin = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
    }, var.enable_github_actions_access ? {
    # Grant GitHub Actions OIDC role deployment access
    github-actions = {
      principal_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${var.github_actions_role_name}"
      type          = "STANDARD"
      policy_associations = {
        edit = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
          access_scope = {
            namespaces = ["default", "kube-system", "argocd", "cert-manager"]
            type       = "namespace"
          }
        }
        cluster_view = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
  } : {})

  node_security_group_tags = {
    # NOTE - if creating multiple security groups with this module, only tag the
    # security group that Karpenter should utilize with the following tag
    # (i.e. - at most, only one security group should have this tag in your account)
    "karpenter.sh/discovery" = var.cluster_name
  }
}


###############################################################################
# Automatically Attach ECR Read-Only Policy to All EKS Node Groups
###############################################################################
resource "aws_iam_role_policy_attachment" "eks_nodes_ecr_readonly" {
  for_each = module.eks.eks_managed_node_groups # Loops over all node groups

  role       = each.value.iam_role_name # Gets IAM role for each node group
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"

  depends_on = [module.eks] # Ensures EKS is created first
}

###############################################################################
# Karpenter
###############################################################################
module "karpenter" {
  source  = "terraform-aws-modules/eks/aws//modules/karpenter"
  version = "20.37.2"

  cluster_name                    = module.eks.cluster_name
  create_pod_identity_association = true

  # Attach additional IAM policies to the Karpenter node IAM role
  node_iam_role_additional_policies = {
    AmazonSSMManagedInstanceCore = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  }
}

###############################################################################
# Data Sources
###############################################################################
data "aws_ecrpublic_authorization_token" "token" {
  provider = aws.virginia
}

###############################################################################
# Karpenter Helm
###############################################################################
resource "helm_release" "karpenter" {
  namespace  = "kube-system"
  name       = "karpenter"
  repository = "oci://public.ecr.aws/karpenter"
  chart      = "karpenter"
  version    = "1.8.1"

  # Don't specify credentials - let helm provider use system credentials
  repository_username = data.aws_ecrpublic_authorization_token.token.user_name
  repository_password = data.aws_ecrpublic_authorization_token.token.password

  values = [
    <<-EOT
    nodeSelector:
      karpenter.sh/controller: 'true'
    dnsPolicy: Default
    # Two replicas for controller high availability (AWS EKS best practice)
    replicas: 2
    controller:
      resources:
        requests:
          cpu: 500m
          memory: 1Gi
        limits:
          memory: 1Gi
    serviceAccount:
      name: ${module.karpenter.service_account}
    settings:
      clusterName: ${module.eks.cluster_name}
      clusterEndpoint: ${module.eks.cluster_endpoint}
      interruptionQueue: ${module.karpenter.queue_name}
      featureGates:
        staticCapacity: false
    EOT
  ]

  # Idempotent behavior: If release exists, this will upgrade it
  # If it doesn't exist, this will install it
  # Note: atomic implies waiting for the release, so no separate wait flag is set.
  atomic          = true
  cleanup_on_fail = true
}

###############################################################################
# Karpenter Kubectl
###############################################################################
resource "kubectl_manifest" "karpenter_node_pool" {
  provider  = kubectl.alekc
  yaml_body = <<-YAML
    apiVersion: karpenter.sh/v1
    kind: NodePool
    metadata:
      name: default
    spec:
      template:
        spec:
          nodeClassRef:
            group: karpenter.k8s.aws
            kind: EC2NodeClass
            name: default
          requirements:
            - key: "karpenter.k8s.aws/instance-category"
              operator: In
              values: ["c", "m", "r"]
            - key: "karpenter.k8s.aws/instance-cpu"
              operator: In
              values: ["4", "8", "16", "32"]
            - key: "karpenter.k8s.aws/instance-hypervisor"
              operator: In
              values: ["nitro"]
            - key: "karpenter.k8s.aws/instance-generation"
              operator: Gt
              values: ["2"]
            - key: "kubernetes.io/arch"
              operator: In
              values: ["amd64"]
          taints: []
          # Forced node rotation (Karpenter default is 720h). Rotation picks up patched AMIs
          # and avoids long-lived nodes. Expiration bypasses disruption budgets by design.
          expireAfter: 720h
      limits:
        cpu: 1000
      disruption:
        consolidationPolicy: WhenEmptyOrUnderutilized
        budgets:
        - nodes: "20%"
          reasons:
          - "Empty"
          - "Drifted"
        consolidateAfter: 30s
  YAML

  depends_on = [
    kubectl_manifest.karpenter_node_class
  ]
}

resource "kubectl_manifest" "karpenter_node_class" {
  provider  = kubectl.alekc
  yaml_body = <<-YAML
    apiVersion: karpenter.k8s.aws/v1
    kind: EC2NodeClass
    metadata:
      name: default
    spec:
      amiSelectorTerms:
        # Default bottlerocket@latest follows every AMI release (drift). Pin a version
        # (e.g. bottlerocket@v1.x.y) per environment when you need reproducible nodes.
        - alias: ${var.karpenter_ami_alias}
      role: ${module.karpenter.node_iam_role_name}
      subnetSelectorTerms:
        - tags:
            karpenter.sh/discovery: ${module.eks.cluster_name}
      securityGroupSelectorTerms:
        - tags:
            karpenter.sh/discovery: ${module.eks.cluster_name}
      tags:
        karpenter.sh/discovery: ${module.eks.cluster_name}
  YAML

  depends_on = [
    helm_release.karpenter
  ]
}
