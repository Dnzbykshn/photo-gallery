# ---------------- Secret: callback HMAC key (Secret Manager) -----------------

resource "google_secret_manager_secret" "callback" {
  secret_id = "photo-gallery-callback-hmac"
  replication {
    auto {}
  }
  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "callback" {
  secret      = google_secret_manager_secret.callback.id
  secret_data = local.aws.callback_secret
}

# ---------------- Serverless function: thumbnail on upload event -------------

resource "google_service_account" "thumbnail" {
  account_id   = "thumbnail-fn"
  display_name = "Thumbnail function runtime + Eventarc trigger"
  depends_on   = [google_project_service.apis]
}

resource "google_storage_bucket_iam_member" "thumbnail_objects" {
  bucket = google_storage_bucket.photos.name
  role   = "roles/storage.objectAdmin" # read originals, write thumbnails
  member = "serviceAccount:${google_service_account.thumbnail.email}"
}

resource "google_secret_manager_secret_iam_member" "thumbnail_secret" {
  secret_id = google_secret_manager_secret.callback.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.thumbnail.email}"
}

resource "google_project_iam_member" "thumbnail_event_receiver" {
  project = var.gcp_project_id
  role    = "roles/eventarc.eventReceiver"
  member  = "serviceAccount:${google_service_account.thumbnail.email}"
}

# Cloud Storage publishes object events through Pub/Sub for Eventarc.
data "google_storage_project_service_account" "gcs" {
  depends_on = [google_project_service.apis]
}

resource "google_project_iam_member" "gcs_pubsub" {
  project = var.gcp_project_id
  role    = "roles/pubsub.publisher"
  member  = "serviceAccount:${data.google_storage_project_service_account.gcs.email_address}"
}

# Dedicated build identity (new projects no longer give Cloud Build broad
# default permissions).
resource "google_service_account" "builder" {
  account_id   = "function-builder"
  display_name = "Builds the thumbnail function"
  depends_on   = [google_project_service.apis]
}

resource "google_project_iam_member" "builder" {
  for_each = toset([
    "roles/cloudbuild.builds.builder",
    "roles/logging.logWriter",
    "roles/artifactregistry.writer",
    "roles/storage.objectViewer",
  ])
  project = var.gcp_project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.builder.email}"
}

resource "google_storage_bucket" "function_source" {
  name                        = "${var.gcp_project_id}-fn-source"
  location                    = upper(var.gcp_region)
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true
  depends_on                  = [google_project_service.apis]
}

data "archive_file" "thumbnail" {
  type        = "zip"
  source_dir  = var.function_source_dir
  output_path = "${path.module}/build/thumbnail.zip"
  excludes    = ["node_modules", "test"] # lockfile kept so the build uses npm ci
}

resource "google_storage_bucket_object" "thumbnail_source" {
  # Content hash in the name forces a redeploy whenever the code changes.
  name   = "thumbnail-${data.archive_file.thumbnail.output_md5}.zip"
  bucket = google_storage_bucket.function_source.name
  source = data.archive_file.thumbnail.output_path
}

resource "google_cloudfunctions2_function" "thumbnail" {
  name        = "photo-thumbnail"
  location    = var.gcp_region
  description = "Creates a thumbnail when a photo upload finishes, then calls back the AWS API"

  build_config {
    runtime         = "nodejs22"
    entry_point     = "makeThumbnail"
    service_account = google_service_account.builder.id
    source {
      storage_source {
        bucket = google_storage_bucket.function_source.name
        object = google_storage_bucket_object.thumbnail_source.name
      }
    }
  }

  service_config {
    min_instance_count    = 0 # scales to zero
    max_instance_count    = 3
    available_memory      = "512Mi"
    timeout_seconds       = 60
    ingress_settings      = "ALLOW_INTERNAL_ONLY"
    service_account_email = google_service_account.thumbnail.email

    environment_variables = {
      CALLBACK_URL = local.aws.callback_url
    }
    # Injected from Secret Manager at runtime; not a plain app setting.
    secret_environment_variables {
      key        = "CALLBACK_SECRET"
      project_id = var.gcp_project_id
      secret     = google_secret_manager_secret.callback.secret_id
      version    = "latest"
    }
  }

  # Event trigger (not HTTP): fires on every finalized object in the bucket.
  event_trigger {
    trigger_region        = var.gcp_region
    event_type            = "google.cloud.storage.object.v1.finalized"
    retry_policy          = "RETRY_POLICY_DO_NOT_RETRY"
    service_account_email = google_service_account.thumbnail.email
    event_filters {
      attribute = "bucket"
      value     = google_storage_bucket.photos.name
    }
  }

  depends_on = [
    google_project_iam_member.builder,
    google_project_iam_member.gcs_pubsub,
    google_project_iam_member.thumbnail_event_receiver,
    google_secret_manager_secret_iam_member.thumbnail_secret,
    google_secret_manager_secret_version.callback,
  ]
}

# Eventarc invokes the underlying Cloud Run service as the trigger identity.
resource "google_cloud_run_service_iam_member" "thumbnail_invoker" {
  location = google_cloudfunctions2_function.thumbnail.location
  service  = google_cloudfunctions2_function.thumbnail.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.thumbnail.email}"
}
