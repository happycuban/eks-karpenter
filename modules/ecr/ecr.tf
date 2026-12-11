module "ecr" {
  source  = "terraform-aws-modules/ecr/aws"
  version = "2.3.0"

  for_each = toset(var.github_repos)

  repository_name = lower(each.key)

  # AWS/Security Hub recommendation: immutable tags stop a release tag being silently overwritten.
  # Pipelines must push a new tag per build (e.g. v1.2.3 or a git SHA), not re-push `latest`.
  repository_image_tag_mutability = "IMMUTABLE"

  # Scan every pushed image for OS package vulnerabilities (basic scanning)
  repository_image_scan_on_push = true

  repository_lifecycle_policy = jsonencode({
    rules = [
      {
        rulePriority = 1,
        description  = "Keep last 30 tagged release images",
        selection = {
          tagStatus = "tagged",
          tagPatternList : ["v*"]
          countType   = "imageCountMoreThan",
          countNumber = 30
        },
        action = {
          type = "expire"
        }
      },
      {
        rulePriority = 2,
        description  = "Expire untagged images after 7 days",
        selection = {
          tagStatus   = "untagged",
          countType   = "sinceImagePushed",
          countUnit   = "days",
          countNumber = 7
        },
        action = {
          type = "expire"
        }
      }
    ]
  })
}