# -----------------------------------------------------------------------------
# AWS stack: web front end (S3 + CloudFront), API (API Gateway HTTP API with an
# Entra ID JWT authorizer + Lambda), database (DynamoDB) and the callback
# secret (Secrets Manager). Also registers the CloudFront URL as an Entra
# redirect URI. Apply order: entra -> aws -> gcp.
# -----------------------------------------------------------------------------

terraform {
  required_version = ">= 1.10"
  required_providers {
    aws     = { source = "hashicorp/aws", version = "~> 6.0" }
    azuread = { source = "hashicorp/azuread", version = "~> 3.0" }
    random  = { source = "hashicorp/random", version = "~> 3.6" }
    archive = { source = "hashicorp/archive", version = "~> 2.6" }
  }
  backend "s3" {
    bucket       = "photo-gallery-tfstate-821507735381"
    key          = "aws/terraform.tfstate"
    region       = "eu-north-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = var.aws_region
  default_tags {
    tags = { Project = "photo-gallery", ManagedBy = "terraform", Stack = "aws" }
  }
}

provider "azuread" {
  tenant_id = var.entra_tenant_id
}

data "terraform_remote_state" "entra" {
  backend = "s3"
  config = {
    bucket = "photo-gallery-tfstate-${var.aws_account_id}"
    key    = "entra/terraform.tfstate"
    region = var.aws_region
  }
}

locals {
  name   = "photo-gallery"
  entra  = data.terraform_remote_state.entra.outputs
  origin = "https://${aws_cloudfront_distribution.site.domain_name}"

  # Names on the GCP side are deterministic (see infra/gcp), so this stack
  # does not need to read GCP state; that keeps the apply order acyclic.
  gcs_bucket       = "${var.gcp_project_id}-photos"
  gcp_signer_email = "photo-signer@${var.gcp_project_id}.iam.gserviceaccount.com"
  gcp_wif_audience = "//iam.googleapis.com/projects/${var.gcp_project_number}/locations/global/workloadIdentityPools/aws-lambda/providers/aws-account"
}
