import { Storage } from '@google-cloud/storage';
import { config, limits } from './config.js';

let storage;

// Google Cloud Storage client authenticated with Workload Identity Federation:
// the Lambda's temporary AWS credentials (AWS_ACCESS_KEY_ID etc. in the
// environment) are exchanged at Google STS for a token of the "signer"
// service account. URL signatures are produced by IAM signBlob, so no Google
// private key exists anywhere in AWS.
function bucket() {
  if (!storage) {
    storage = new Storage({
      projectId: config.gcpProjectId,
      credentials: config.gcpExternalAccount,
    });
  }
  return storage.bucket(config.bucket);
}

export async function signedUploadUrl(objectKey, contentType) {
  const [url] = await bucket()
    .file(objectKey)
    .getSignedUrl({
      version: 'v4',
      action: 'write',
      expires: Date.now() + limits.uploadUrlTtlSeconds * 1000,
      contentType,
      // The browser must send this header; GCS rejects bigger uploads.
      extensionHeaders: { 'x-goog-content-length-range': `0,${limits.maxUploadBytes}` },
    });
  return url;
}

export async function signedViewUrl(objectKey) {
  const [url] = await bucket()
    .file(objectKey)
    .getSignedUrl({
      version: 'v4',
      action: 'read',
      expires: Date.now() + limits.viewUrlTtlSeconds * 1000,
    });
  return url;
}

export async function deleteObjects(keys) {
  await Promise.all(
    keys.filter(Boolean).map((key) => bucket().file(key).delete({ ignoreNotFound: true })),
  );
}
