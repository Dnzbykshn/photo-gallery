variable "aws_region" { type = string }
variable "aws_account_id" { type = string }

variable "gcp_project_id" { type = string }
variable "gcp_project_number" { type = string }

variable "entra_tenant_id" { type = string }

variable "dev_origin" {
  type        = string
  description = "Local dev server origin, allowed by CORS and as a redirect URI"
}

variable "lambda_zip_source_dir" {
  type        = string
  default     = "../../backend/api/dist"
  description = "Directory with the bundled Lambda (npm run build in backend/api)"
}

# Declared so the shared common.tfvars can be passed without warnings.
variable "github_repository" {
  type    = string
  default = ""
}
variable "gcp_region" {
  type    = string
  default = ""
}
variable "entra_ci_sp_object_id" {
  type    = string
  default = ""
}

variable "github_oidc_subject_prefix" {
  type    = string
  default = ""
}
