import { GetSecretValueCommand, SecretsManagerClient } from '@aws-sdk/client-secrets-manager';

const client = new SecretsManagerClient({});
const cache = new Map();
const TTL_MS = 5 * 60 * 1000;

// Reads a secret from AWS Secrets Manager and caches it for a few minutes so
// warm Lambda invocations do not call Secrets Manager every time.
export async function getSecret(secretArn) {
  const hit = cache.get(secretArn);
  if (hit && hit.expiresAt > Date.now()) {
    return hit.value;
  }
  const out = await client.send(new GetSecretValueCommand({ SecretId: secretArn }));
  if (!out.SecretString) {
    throw new Error('Secret has no string value');
  }
  cache.set(secretArn, { value: out.SecretString, expiresAt: Date.now() + TTL_MS });
  return out.SecretString;
}
