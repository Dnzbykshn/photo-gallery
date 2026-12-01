// Copy to config.js for local development. In the cloud, the deploy pipeline
// writes config.js from Terraform outputs. Nothing here is secret: a client id,
// a tenant id, a public API URL and a GA4 measurement id are all public values.
window.APP_CONFIG = {
  apiBaseUrl: 'https://xxxxxxxxxx.execute-api.eu-north-1.amazonaws.com',
  tenantId: '00000000-0000-0000-0000-000000000000',
  clientId: '00000000-0000-0000-0000-000000000000',
  apiScope: 'api://00000000-0000-0000-0000-000000000000/Photos.ReadWrite',
  ga4MeasurementId: 'G-XXXXXXXXXX',
};
