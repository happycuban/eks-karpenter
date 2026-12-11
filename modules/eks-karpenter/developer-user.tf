resource "aws_iam_user" "developer" {
  name = "${local.iam_prefix}eks-developer"
}

resource "aws_iam_policy" "developer_eks" {
  name = "${local.iam_prefix}AmazonEKSDeveloperPolicy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["eks:DescribeCluster", "eks:ListClusters"]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_user_policy_attachment" "developer_eks" {
  user       = aws_iam_user.developer.name
  policy_arn = aws_iam_policy.developer_eks.arn
}

resource "aws_eks_access_entry" "developer" {
  cluster_name      = module.eks.cluster_name
  principal_arn     = aws_iam_user.developer.arn
  kubernetes_groups = ["my-viewer"]
}

# "my-viewer" has no RBAC binding in this repo, so grant read-only cluster access with the
# AWS-managed view policy (get/list/watch). Access policies are preferred over custom groups.
resource "aws_eks_access_policy_association" "developer_view" {
  cluster_name  = module.eks.cluster_name
  principal_arn = aws_iam_user.developer.arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy"

  access_scope {
    type = "cluster"
  }

  depends_on = [aws_eks_access_entry.developer]
}
