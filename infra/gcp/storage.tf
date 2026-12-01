# ---------------- Object storage: private photo bucket -----------------------

resource "google_storage_bucket" "photos" {
  name                        = "${var.gcp_project_id}-photos" # referenced by the aws stack
  location                    = upper(var.gcp_region)
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced" # never public; access only via signed URLs
  force_destroy               = true       # so terraform destroy can remove test photos

  # Browsers upload/download directly with signed URLs, so the front end's
  # origins must be allowed by CORS.
  cors {
    origin          = [local.site_url, var.dev_origin]
    method          = ["GET", "PUT"]
    response_header = ["Content-Type", "x-goog-content-length-range"]
    max_age_seconds = 3600
  }

  # Keep storage cost at zero for a course project.
  lifecycle_rule {
    condition { age = 90 }
    action { type = "Delete" }
  }

  depends_on = [google_project_service.apis]
}

# ---------------- Keyless access for the AWS Lambda --------------------------
# The Lambda's AWS role is federated into this pool and may impersonate only
# the photo-signer service account, which can only touch the photo bucket.

resource "google_service_account" "signer" {
  account_id   = "photo-signer" # referenced by the aws stack
  display_name = "Signs upload/download URLs for the AWS API"
  depends_on   = [google_project_service.apis]
}

resource "google_storage_bucket_iam_member" "signer_objects" {
  bucket = google_storage_bucket.photos.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.signer.email}"
}

# Signed URLs are produced by IAM signBlob on behalf of the account itself.
resource "google_service_account_iam_member" "signer_sign_blob" {
  service_account_id = google_service_account.signer.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = "serviceAccount:${google_service_account.signer.email}"
}

resource "google_iam_workload_identity_pool" "aws" {
  workload_identity_pool_id = "aws-lambda" # referenced by the aws stack
  display_name              = "AWS Lambda (photo API)"
  depends_on                = [google_project_service.apis]
}

resource "google_iam_workload_identity_pool_provider" "aws" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.aws.workload_identity_pool_id
  workload_identity_pool_provider_id = "aws-account" # referenced by the aws stack
  display_name                       = "AWS account ${var.aws_account_id}"

  aws {
    account_id = var.aws_account_id
  }

  # Standard mapping: attribute.aws_role = arn:aws:sts::<acct>:assumed-role/<role>
  attribute_mapping = {
    "google.subject"     = "assertion.arn"
    "attribute.aws_role" = "assertion.arn.contains('assumed-role') ? assertion.arn.extract('{account_arn}assumed-role/') + 'assumed-role/' + assertion.arn.extract('assumed-role/{role_name}/') : assertion.arn"
  }
  # Only the photo API Lambda role is accepted, not any other AWS identity.
  attribute_condition = "attribute.aws_role == '${local.aws_lambda_role}'"
}

resource "google_service_account_iam_member" "signer_wif" {
  service_account_id = google_service_account.signer.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.aws.name}/attribute.aws_role/${local.aws_lambda_role}"
}
