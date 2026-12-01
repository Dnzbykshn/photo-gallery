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
