// Runtime configuration. Every value comes from Lambda environment variables
// set by Terraform. None of them is a secret: the only secret (the callback
// signing key) is fetched from AWS Secrets Manager at runtime by its ARN.

function required(name) {
  const value = process.env[name];
  if (!value) {
    throw new Error(`Missing required environment variable ${name}`);
  }
  return value;
}

export const config = {
  get tableName() {
    return required('TABLE_NAME');
  },
  get bucket() {
    return required('GCS_BUCKET');
  },
  get gcpProjectId() {
    return required('GCP_PROJECT_ID');
  },
  // Workload Identity Federation config (JSON). Contains no key material:
  // it only tells google-auth-library how to trade this Lambda's AWS role
  // credentials for a short-lived Google token.
  get gcpExternalAccount() {
    return JSON.parse(required('GCP_EXTERNAL_ACCOUNT'));
  },
  get callbackSecretArn() {
    return required('CALLBACK_SECRET_ARN');
  },
  get requiredScope() {
    return process.env.REQUIRED_SCOPE || 'Photos.ReadWrite';
  },
};

export const limits = {
  maxUploadBytes: 10 * 1024 * 1024,
  uploadUrlTtlSeconds: 10 * 60,
  viewUrlTtlSeconds: 30 * 60,
  maxTitleLength: 100,
  maxListedPhotos: 60,
  callbackMaxSkewSeconds: 5 * 60,
  allowedContentTypes: {
    'image/jpeg': 'jpg',
    'image/png': 'png',
    'image/webp': 'webp',
  },
};
