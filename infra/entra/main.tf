# -----------------------------------------------------------------------------
# Microsoft Entra ID: the app registration users sign in to. It is both the
# SPA client (MSAL in the browser) and the protected API (scope
# Photos.ReadWrite) whose v2 access tokens API Gateway validates.
# Redirect URIs are added by the aws stack, which knows the CloudFront domain.
# -----------------------------------------------------------------------------

terraform {
  required_version = ">= 1.10"
  required_providers {
    azuread = { source = "hashicorp/azuread", version = "~> 3.0" }
    random  = { source = "hashicorp/random", version = "~> 3.6" }
  }
  backend "s3" {
    bucket       = "photo-gallery-tfstate-821507735381"
    key          = "entra/terraform.tfstate"
    region       = "eu-north-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "azuread" {
  tenant_id = var.entra_tenant_id
}

resource "random_uuid" "photos_scope" {}

resource "azuread_application" "photo_gallery" {
  display_name     = "Photo Gallery (CSE415 HW2)"
  sign_in_audience = "AzureADMyOrg"
  # The pipeline's service principal is the owner: its Graph permission
  # (Application.ReadWrite.OwnedBy) only covers apps it owns. A fixed list keeps
  # plans identical whether Terraform runs locally (as the tenant admin, who can
  # manage every app anyway) or in GitHub Actions.
  owners = [var.entra_ci_sp_object_id]

  api {
    # v2 tokens: aud = client id, iss = https://login.microsoftonline.com/<tenant>/v2.0
    requested_access_token_version = 2

    oauth2_permission_scope {
      id                         = random_uuid.photos_scope.result
      value                      = "Photos.ReadWrite"
      type                       = "User"
      enabled                    = true
      admin_consent_display_name = "Read and write your photos"
      admin_consent_description  = "Allows the app to list, upload and delete the signed-in user's photos."
      user_consent_display_name  = "Read and write your photos"
      user_consent_description   = "Allows the app to list, upload and delete your photos."
    }
  }

  # Managed by separate resources (identifier URI below, redirect URIs in the
  # aws stack); ignore them here so the two do not fight.
  lifecycle {
    ignore_changes = [identifier_uris, single_page_application]
  }
}

resource "azuread_application_identifier_uri" "photo_gallery" {
  application_id = azuread_application.photo_gallery.id
  identifier_uri = "api://${azuread_application.photo_gallery.client_id}"
}

resource "azuread_service_principal" "photo_gallery" {
  client_id = azuread_application.photo_gallery.client_id
  owners    = azuread_application.photo_gallery.owners
}
