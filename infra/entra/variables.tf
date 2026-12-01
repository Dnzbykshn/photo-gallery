variable "entra_tenant_id" { type = string }

variable "entra_ci_sp_object_id" {
  type        = string
  description = "Object id of the GitHub Actions service principal (bootstrap output)"
}

# Declared so the shared common.tfvars can be passed without warnings.
variable "github_repository" {
  type    = string
  default = ""
}
variable "aws_region" {
  type    = string
  default = ""
}
variable "aws_account_id" {
  type    = string
  default = ""
}
variable "gcp_project_id" {
  type    = string
  default = ""
}
variable "gcp_project_number" {
  type    = string
  default = ""
}
variable "gcp_region" {
  type    = string
  default = ""
}
variable "dev_origin" {
  type    = string
  default = ""
}

variable "github_oidc_subject_prefix" {
  type    = string
  default = ""
}
