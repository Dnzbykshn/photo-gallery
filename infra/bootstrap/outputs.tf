# These values become GitHub repository *variables* (not secrets): they are
# identifiers, and possessing them grants nothing without a valid OIDC token.

output "aws_tfstate_bucket" {
  value = aws_s3_bucket.tfstate.bucket
}

output "aws_deploy_role_arn" {
  value = aws_iam_role.github_deploy.arn
}

output "gcp_tfstate_bucket" {
  value = google_storage_bucket.tfstate.name
}

output "gcp_workload_identity_provider" {
  value = google_iam_workload_identity_pool_provider.github.name
}

output "gcp_deploy_service_account" {
  value = google_service_account.github_deploy.email
}

output "entra_ci_client_id" {
  value = azuread_application.github_terraform.client_id
}

output "entra_ci_sp_object_id" {
  value = azuread_service_principal.github_terraform.object_id
}
