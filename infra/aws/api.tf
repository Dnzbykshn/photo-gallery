# ---------------- Backend: Lambda + API Gateway HTTP API ---------------------

# The role name is fixed because the GCP workload identity pool trusts exactly
# this assumed role (arn:aws:sts::<account>:assumed-role/photo-gallery-api).
resource "aws_iam_role" "api" {
  name = "${local.name}-api"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "api_logs" {
  role       = aws_iam_role.api.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "api" {
  name = "app-access"
  role = aws_iam_role.api.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem",
          "dynamodb:DeleteItem",
          "dynamodb:Query",
        ]
        Resource = aws_dynamodb_table.photos.arn
      },
      {
        Effect   = "Allow"
        Action   = "secretsmanager:GetSecretValue"
        Resource = aws_secretsmanager_secret.callback.arn
      },
    ]
  })
}

resource "aws_cloudwatch_log_group" "api" {
  name              = "/aws/lambda/${local.name}-api"
  retention_in_days = 7
}

data "archive_file" "api" {
  type        = "zip"
  source_dir  = var.lambda_zip_source_dir
  output_path = "${path.module}/build/api.zip"
}

resource "aws_lambda_function" "api" {
  function_name    = "${local.name}-api"
  role             = aws_iam_role.api.arn
  runtime          = "nodejs22.x"
  architectures    = ["arm64"]
  handler          = "index.handler"
  filename         = data.archive_file.api.output_path
  source_code_hash = data.archive_file.api.output_base64sha256
  memory_size      = 256 # the API only signs URLs and talks to DynamoDB
  timeout          = 10  # signing a URL or a DynamoDB call never needs more

  environment {
    variables = {
      TABLE_NAME          = aws_dynamodb_table.photos.name
      CALLBACK_SECRET_ARN = aws_secretsmanager_secret.callback.arn
      REQUIRED_SCOPE      = "Photos.ReadWrite"
      GCS_BUCKET          = local.gcs_bucket
      GCP_PROJECT_ID      = var.gcp_project_id
      # Workload Identity Federation config. No key material: Google STS
      # verifies a signed AWS GetCallerIdentity request made with the
      # Lambda's own temporary credentials.
      GCP_EXTERNAL_ACCOUNT = jsonencode({
        type                              = "external_account"
        audience                          = local.gcp_wif_audience
        subject_token_type                = "urn:ietf:params:aws:token-type:aws4_request"
        token_url                         = "https://sts.googleapis.com/v1/token"
        service_account_impersonation_url = "https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/${local.gcp_signer_email}:generateAccessToken"
        credential_source = {
          environment_id                 = "aws1"
          regional_cred_verification_url = "https://sts.{region}.amazonaws.com?Action=GetCallerIdentity&Version=2011-06-15"
        }
      })
    }
  }

  depends_on = [aws_cloudwatch_log_group.api, aws_iam_role_policy_attachment.api_logs]
}

resource "aws_apigatewayv2_api" "http" {
  name          = "${local.name}-api"
  protocol_type = "HTTP"

  cors_configuration {
    allow_origins = [local.origin, var.dev_origin]
    allow_methods = ["GET", "POST", "DELETE", "OPTIONS"]
    allow_headers = ["authorization", "content-type"]
    max_age       = 3600
  }
}

# API Gateway itself validates the Entra ID token (signature via the tenant's
# JWKS, issuer, audience, expiry) before the Lambda is invoked.
resource "aws_apigatewayv2_authorizer" "entra" {
  api_id           = aws_apigatewayv2_api.http.id
  name             = "entra-id"
  authorizer_type  = "JWT"
  identity_sources = ["$request.header.Authorization"]
  jwt_configuration {
    issuer   = local.entra.issuer
    audience = [local.entra.client_id]
  }
}

resource "aws_apigatewayv2_integration" "api" {
  api_id                 = aws_apigatewayv2_api.http.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.api.invoke_arn
  payload_format_version = "2.0"
}

locals {
  user_routes = ["GET /photos", "POST /photos", "DELETE /photos/{id}"]
}

resource "aws_apigatewayv2_route" "user" {
  for_each           = toset(local.user_routes)
  api_id             = aws_apigatewayv2_api.http.id
  route_key          = each.value
  target             = "integrations/${aws_apigatewayv2_integration.api.id}"
  authorization_type = "JWT"
  authorizer_id      = aws_apigatewayv2_authorizer.entra.id
}

# Machine-to-machine route for the GCP function; protected by the HMAC
# signature checked in the Lambda instead of a user token.
resource "aws_apigatewayv2_route" "callback" {
  api_id    = aws_apigatewayv2_api.http.id
  route_key = "POST /internal/photo-processed"
  target    = "integrations/${aws_apigatewayv2_integration.api.id}"
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.http.id
  name        = "$default"
  auto_deploy = true

  # Low limits keep the bill (and any abuse) bounded.
  default_route_settings {
    throttling_burst_limit = 20
    throttling_rate_limit  = 10
  }
}

resource "aws_lambda_permission" "apigw" {
  statement_id  = "AllowApiGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.api.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.http.execution_arn}/*/*"
}
