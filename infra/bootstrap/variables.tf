variable "github_repository" {
  type        = string
  description = "owner/name of the GitHub repository allowed to deploy"
}

variable "aws_region" { type = string }
variable "aws_account_id" { type = string }

variable "gcp_project_id" { type = string }
variable "gcp_region" { type = string }

variable "entra_tenant_id" { type = string }

# Declared so the shared common.tfvars can be passed without warnings.
variable "gcp_project_number" {
  type    = string
  default = ""
}
variable "entra_ci_sp_object_id" {
  type    = string
  default = ""
}
variable "dev_origin" {
  type    = string
  default = ""
}

# GitHub's OIDC `sub` claim for this repository. Newer repositories use the
# immutable form "repo:<owner>@<owner_id>/<repo>@<repo_id>" (see
# GET /repos/{owner}/{repo}/actions/oidc/customization/sub). AWS and Entra
# match on `sub`, so it must be exact.
variable "github_oidc_subject_prefix" {
  type = string
}
