output "tenant_id" {
  value = var.entra_tenant_id
}

output "client_id" {
  value = azuread_application.photo_gallery.client_id
}

# Resource id (/applications/<object id>), used by the aws stack to attach
# the SPA redirect URIs.
output "application_id" {
  value = azuread_application.photo_gallery.id
}

output "api_scope" {
  value = "api://${azuread_application.photo_gallery.client_id}/Photos.ReadWrite"
}

output "issuer" {
  value = "https://login.microsoftonline.com/${var.entra_tenant_id}/v2.0"
}
