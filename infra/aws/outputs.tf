output "site_url" {
  value = local.origin
}

output "site_bucket" {
  value = aws_s3_bucket.site.bucket
}

output "cloudfront_distribution_id" {
  value = aws_cloudfront_distribution.site.id
}

output "api_base_url" {
  value = aws_apigatewayv2_api.http.api_endpoint
}

output "callback_url" {
  value = "${aws_apigatewayv2_api.http.api_endpoint}/internal/photo-processed"
}

output "api_lambda_role_name" {
  value = aws_iam_role.api.name
}

# Read by the gcp stack to store the same key in Google Secret Manager.
# Terraform state is kept in an encrypted, private, versioned S3 bucket.
output "callback_secret" {
  value     = random_password.callback_secret.result
  sensitive = true
}

# Values the deploy pipeline writes into the front end's config.js.
output "frontend_config" {
  value = {
    apiBaseUrl = aws_apigatewayv2_api.http.api_endpoint
    tenantId   = local.entra.tenant_id
    clientId   = local.entra.client_id
    apiScope   = local.entra.api_scope
  }
}
