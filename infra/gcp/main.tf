# -----------------------------------------------------------------------------
# Google Cloud stack: private photo bucket, event-triggered thumbnail function
# (Cloud Run functions, Eventarc on object finalize), the callback secret in
# Secret Manager, and the Workload Identity pool that lets the AWS Lambda act
# as the "photo-signer" service account without any key.
# Reads the aws stack's outputs (API URL, callback secret), so apply it last.
# -----------------------------------------------------------------------------

terraform {
  required_version = ">= 1.10"
  required_providers {
    google  = { source = "hashicorp/google", version = "~> 7.0" }
    archive = { source = "hashicorp/archive", version = "~> 2.6" }
  }
  backend "gcs" {
    bucket = "photo-gallery-hw2-tfstate"
    prefix = "gcp"
  }
}

provider "google" {
  project = var.gcp_project_id
  region  = var.gcp_region
  default_labels = {
    project    = "photo-gallery"
    managed-by = "terraform"
  }
}

data "terraform_remote_state" "aws" {
  backend = "s3"
  config = {
    bucket = "photo-gallery-tfstate-${var.aws_account_id}"
    key    = "aws/terraform.tfstate"
    region = var.aws_region
  }
}

data "google_project" "this" {}

locals {
  aws      = data.terraform_remote_state.aws.outputs
  site_url = local.aws.site_url
  # The exact AWS role session the Lambda runs as.
  aws_lambda_role = "arn:aws:sts::${var.aws_account_id}:assumed-role/${local.aws.api_lambda_role_name}"
}

resource "google_project_service" "apis" {
  for_each = toset([
    "artifactregistry.googleapis.com",
    "cloudbuild.googleapis.com",
    "cloudfunctions.googleapis.com",
    "eventarc.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "logging.googleapis.com",
    "pubsub.googleapis.com",
    "run.googleapis.com",
    "secretmanager.googleapis.com",
    "storage.googleapis.com",
    "sts.googleapis.com",
  ])
  service            = each.value
  disable_on_destroy = false
}
