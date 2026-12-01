output "photos_bucket" {
  value = google_storage_bucket.photos.name
}

output "signer_service_account" {
  value = google_service_account.signer.email
}

output "workload_identity_pool_provider" {
  value = google_iam_workload_identity_pool_provider.aws.name
}

output "thumbnail_function" {
  value = google_cloudfunctions2_function.thumbnail.name
}

output "project_number" {
  value = data.google_project.this.number
}
