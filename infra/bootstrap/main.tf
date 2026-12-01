# -----------------------------------------------------------------------------
# Bootstrap stack: the few resources that must exist BEFORE the pipeline can
# run Terraform itself (chicken-and-egg). It is applied once, locally, by an
# administrator, then its state is migrated into the remote S3 backend.
#
#   * Remote state storage: S3 bucket (AWS stacks) + GCS bucket (GCP stack)
#   * GitHub Actions OIDC trust on all three clouds (no long-lived keys):
#       - AWS IAM OIDC provider + deploy role
#       - GCP Workload Identity pool/provider + deploy service account
#       - Entra ID app with federated credentials + Graph permission
# -----------------------------------------------------------------------------

terraform {
  required_version = ">= 1.10"
  required_providers {
    aws     = { source = "hashicorp/aws", version = "~> 6.0" }
    google  = { source = "hashicorp/google", version = "~> 7.0" }
    azuread = { source = "hashicorp/azuread", version = "~> 3.0" }
  }
  # First apply ran with local state (the bucket did not exist yet); the state
  # was then migrated here with `terraform init -migrate-state`.
  backend "s3" {
    bucket       = "photo-gallery-tfstate-821507735381"
    key          = "bootstrap/terraform.tfstate"
    region       = "eu-north-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = var.aws_region
  default_tags {
    tags = { Project = "photo-gallery", ManagedBy = "terraform", Stack = "bootstrap" }
  }
}

provider "google" {
  project = var.gcp_project_id
  region  = var.gcp_region
}

provider "azuread" {
  tenant_id = var.entra_tenant_id
}

locals {
  github_oidc_issuer = "https://token.actions.githubusercontent.com"
}

# ============================== AWS ==========================================

resource "aws_s3_bucket" "tfstate" {
  bucket = "photo-gallery-tfstate-${var.aws_account_id}"
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = local.github_oidc_issuer
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "github_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    # Only workflows of this one repository (PRs and main) can assume the role.
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${var.github_oidc_subject_prefix}:*"]
    }
  }
}

resource "aws_iam_role" "github_deploy" {
  name                 = "photo-gallery-github-deploy"
  assume_role_policy   = data.aws_iam_policy_document.github_trust.json
  max_session_duration = 3600
}

# Terraform must create IAM roles, Lambda, CloudFront, etc. For a course
# project we attach AdministratorAccess; the trust policy above is what limits
# who can use it. (Least-privilege policy is listed as an improvement.)
resource "aws_iam_role_policy_attachment" "github_deploy_admin" {
  role       = aws_iam_role.github_deploy.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

# ============================== Google Cloud ==================================

resource "google_project_service" "bootstrap" {
  for_each = toset([
    "cloudresourcemanager.googleapis.com",
    "serviceusage.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com",
    "storage.googleapis.com",
  ])
  service            = each.value
  disable_on_destroy = false
}

resource "google_storage_bucket" "tfstate" {
  name                        = "${var.gcp_project_id}-tfstate"
  location                    = upper(var.gcp_region)
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  versioning { enabled = true }
  depends_on = [google_project_service.bootstrap]
}

resource "google_iam_workload_identity_pool" "github" {
  workload_identity_pool_id = "github"
  display_name              = "GitHub Actions"
  depends_on                = [google_project_service.bootstrap]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  display_name                       = "GitHub OIDC"
  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
    "attribute.ref"        = "assertion.ref"
  }
  # Tokens from any other repository are rejected outright.
  attribute_condition = "assertion.repository == '${var.github_repository}'"
  oidc {
    issuer_uri = local.github_oidc_issuer
  }
}

resource "google_service_account" "github_deploy" {
  account_id   = "github-deploy"
  display_name = "GitHub Actions Terraform deployer"
  depends_on   = [google_project_service.bootstrap]
}

resource "google_project_iam_member" "github_deploy_owner" {
  project = var.gcp_project_id
  role    = "roles/owner"
  member  = "serviceAccount:${google_service_account.github_deploy.email}"
}

resource "google_service_account_iam_member" "github_wif" {
  service_account_id = google_service_account.github_deploy.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repository}"
}

# ============================== Microsoft Entra ID ===========================

data "azuread_client_config" "current" {}

resource "azuread_application" "github_terraform" {
  display_name     = "photo-gallery-github-terraform"
  sign_in_audience = "AzureADMyOrg"
  owners           = [data.azuread_client_config.current.object_id]
}

resource "azuread_service_principal" "github_terraform" {
  client_id = azuread_application.github_terraform.client_id
  owners    = [data.azuread_client_config.current.object_id]
}

resource "azuread_application_federated_identity_credential" "github_main" {
  application_id = azuread_application.github_terraform.id
  display_name   = "github-main"
  issuer         = local.github_oidc_issuer
  subject        = "${var.github_oidc_subject_prefix}:ref:refs/heads/main"
  audiences      = ["api://AzureADTokenExchange"]
}

resource "azuread_application_federated_identity_credential" "github_pr" {
  application_id = azuread_application.github_terraform.id
  display_name   = "github-pull-request"
  issuer         = local.github_oidc_issuer
  subject        = "${var.github_oidc_subject_prefix}:pull_request"
  audiences      = ["api://AzureADTokenExchange"]
}

# Lets the pipeline create and manage ONLY the app registrations it owns.
data "azuread_service_principal" "msgraph" {
  client_id = "00000003-0000-0000-c000-000000000000"
}

resource "azuread_app_role_assignment" "github_owned_apps" {
  app_role_id         = data.azuread_service_principal.msgraph.app_role_ids["Application.ReadWrite.OwnedBy"]
  principal_object_id = azuread_service_principal.github_terraform.object_id
  resource_object_id  = data.azuread_service_principal.msgraph.object_id
}
