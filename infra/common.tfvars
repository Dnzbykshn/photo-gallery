# Shared, NON-SECRET settings used by every stack (passed with -var-file).
# Account / project / tenant ids are identifiers, not credentials.

github_repository = "Dnzbykshn/photo-gallery"
# OIDC sub prefix GitHub issues for this repo (immutable owner/repo ids).
github_oidc_subject_prefix = "repo:Dnzbykshn@148229018/photo-gallery@1479681712"

aws_region     = "eu-north-1"
aws_account_id = "821507735381"

gcp_project_id     = "photo-gallery-hw2"
gcp_project_number = "802322424585"
gcp_region         = "europe-north1"

entra_tenant_id = "6ec760da-78d0-456f-acb9-8b8ce118f2c5"
# Object id of the GitHub Actions service principal (output of infra/bootstrap).
entra_ci_sp_object_id = "e65f6c68-6324-45fc-998c-4e7e3a484ff6"

# Local development origin allowed by CORS and as an Entra redirect URI.
dev_origin = "http://localhost:5173"
