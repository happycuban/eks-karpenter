# Agent Notes

## Repo Purpose
- This is a Terraform template repo for cloning, replacing example values, and deploying an EKS/Karpenter stack; keep changes template-friendly and avoid committing real account/domain values.
- Main deployable roots are `global/create-bucket`, `global/github-oidc`, `global/repos-ecr`, `environments/dev`, and `environments/pro`; shared logic lives under `modules/`.

## Setup And Deploy Order
- Terraform state bucket must be created first from `global/create-bucket` before any environment uses the S3 backend. The state bucket has `prevent_destroy = true`; set it to `false` in `modules/s3/s3.tf` before deliberately destroying it.
- Real deploys require copying both value files: `terraform.tfvars.example -> terraform.tfvars` and `backend.hcl.example -> backend.hcl` in the target root.
- Do not hardcode backend values in `backend.tf`; backends are intentionally empty and initialized with `terraform init -backend-config=backend.hcl`.
- `terraform.tfvars` and `backend.hcl` are ignored and should stay uncommitted; update the corresponding `.example` files for template changes.
- GitHub Actions EKS access is disabled by default via `enable_github_actions_access = false`; deploy `global/github-oidc` or provide an existing role before enabling it.

## Commands
- Format all Terraform: `terraform fmt -recursive .`
- Validate all roots without remote backend: `task validate-terraform` (formats, global roots, environments).
- Validate one environment: `terraform init -backend=false && terraform validate` from `environments/dev` or `environments/pro`.
- Initialize for a real environment: `terraform init -backend-config=backend.hcl` from that environment directory.
- Normal dev deploy shortcut: `task deploy-infrastructure ENV=dev`; it runs `terraform plan -out=tfplan`, asks for confirmation, then applies that exact plan file.
- Cluster diagnostics are Taskfile-based: `task check-cluster-health`, `task check-karpenter`, `task check-traefik`, `task check-certificates`, `task check-oidc`.

## Providers (where they are configured)
- Providers are configured in the roots, not in modules: `environments/<env>/providers.tf` (aws, aws.virginia, helm, kubernetes, kubectl default and `kubectl.alekc`) and `global/*/providers.tf` (aws).
- `modules/eks-karpenter` declares `configuration_aliases = [aws.virginia, kubectl.alekc]`; the environment passes them with the `providers = {...}` map. Do not remove `aws.virginia`: ECR Public auth tokens are only issued from us-east-1.
- Kubernetes providers authenticate with `aws eks get-token`, so local AWS credentials must work for apply-time Kubernetes resources.
- Provider lock files (`.terraform.lock.hcl`) are committed. Global roots use `>= 5.53` for the AWS provider so the locked version is accepted.

## Terraform Gotchas
- Kubernetes version is `cluster_version` (default `1.34`). Kubernetes 1.33 left standard support in July 2026. Changing the version upgrades the control plane and rotates nodes; do it deliberately.
- VPC CIDR `10.0.0.0/16` is still hardcoded in `modules/eks-karpenter/main.tf`; changing it replaces the VPC.
- Availability zones are the first three of the region's available AZs in alphabetical order. This matches the previous `${region}a/b/c` for any region where those zones are available, so existing subnets are not replaced.
- NAT: `single_nat_gateway = true` (default) uses one shared NAT gateway. Set `false` for one per AZ in production. Changing it creates or removes NAT gateways and EIPs.
- IAM names: `iam_name_prefix` (default empty) prefixes account-global IAM names. Set a unique value per environment if dev and pro share an AWS account. Changing it renames users, roles and policies, which replaces them.
- The EKS admin role trusts only the manager user plus `eks_admin_trusted_principal_arns`. Add your own IAM user or role there before relying on it; SSO assumed-role session ARNs are not valid principals.
- The Load Balancer Controller IAM role was renamed from `example-<cluster>-lbc` to `<cluster>-aws-load-balancer-controller`. That replaces the role on existing clusters.
- Karpenter `EC2NodeClass` uses `karpenter_ami_alias` (default `bottlerocket@latest`, which drifts with each AMI release). Pin it (e.g. `bottlerocket@v1.x.y`) for reproducible production nodes.
- ArgoCD Image Updater values are templated at `modules/eks-karpenter/values/image-updater.yaml.tpl`; keep account ID and region dynamic there. Its ECR auth script needs the AWS CLI in the updater image (unverified).

## CI And Releases
- `.github/workflows/eks-terraform.yml.example` is inactive by design; activating it requires renaming to `eks-terraform.yml` and replacing AWS account/region placeholders. It plans to a saved `tfplan` artifact and applies that file.
- GitHub Actions are pinned to commit SHAs with the version in a trailing comment; update them with the SHA of the new tag.
- The active release workflow runs semantic-release on pushes to `main` that touch `*.tf`, `*.tpl`, or `.github/workflows/release.yaml`; use conventional commit messages when changing infrastructure files.

## File Hygiene
- `.gitattributes` forces LF line endings; avoid CRLF-only churn.
- `.terraform.lock.hcl` files are committed (not ignored); commit lockfile changes together with provider/module version bumps.
- Saved plan files (`tfplan`, `*.tfplan`) are ignored because they can contain sensitive values.
