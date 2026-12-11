###############################################################################
# EKS admin role and the manager user that may assume it
###############################################################################
resource "aws_iam_role" "eks_admin" {
  name = "${local.iam_prefix}${var.eks_admin_role_name}"

  # Trust only named principals. The previous trust used the whole account root plus the caller ARN,
  # which allowed any principal with sts:AssumeRole permission to escalate, and an assumed-role
  # session ARN (e.g. from SSO) is not a valid IAM principal.
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = "sts:AssumeRole"
        Principal = {
          AWS = concat([aws_iam_user.manager.arn], var.eks_admin_trusted_principal_arns)
        }
      }
    ]
  })
}

resource "aws_iam_policy" "eks_admin" {
  name = "${local.iam_prefix}AmazonEKSAdminPolicy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["eks:*"]
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = "*"
        Condition = {
          StringEquals = {
            "iam:PassedToService" = "eks.amazonaws.com"
          }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "eks_admin" {
  role       = aws_iam_role.eks_admin.name
  policy_arn = aws_iam_policy.eks_admin.arn
}

resource "aws_iam_user" "manager" {
  name = "${local.iam_prefix}${var.manager_user_name}"
}

resource "aws_iam_policy" "eks_assume_admin" {
  name = "${local.iam_prefix}AmazonEKSAssumeAdminPolicy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["sts:AssumeRole"]
        Resource = aws_iam_role.eks_admin.arn
      }
    ]
  })
}

resource "aws_iam_user_policy_attachment" "manager" {
  user       = aws_iam_user.manager.name
  policy_arn = aws_iam_policy.eks_assume_admin.arn
}
