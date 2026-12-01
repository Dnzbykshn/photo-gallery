import { createHmac, timingSafeEqual } from 'node:crypto';
import { HttpError } from './http.js';

// The GCP thumbnail function calls back into this API. That route has no
// Entra authorizer (it is machine-to-machine), so every call must carry an
// HMAC-SHA256 signature over "<timestamp>.<raw body>" made with the shared
// callback secret. The secret lives only in AWS Secrets Manager and Google
// Secret Manager.

export function sign(secret, timestamp, rawBody) {
  return createHmac('sha256', secret).update(`${timestamp}.${rawBody}`).digest('hex');
}

export function verifySignature({ secret, timestamp, signature, rawBody, maxSkewSeconds, now = Date.now() }) {
  if (!timestamp || !signature) {
    throw new HttpError(401, 'Missing signature headers');
  }
  const ts = Number(timestamp);
  if (!Number.isInteger(ts) || Math.abs(now / 1000 - ts) > maxSkewSeconds) {
    throw new HttpError(401, 'Stale or invalid timestamp');
  }
  const expected = Buffer.from(sign(secret, timestamp, rawBody), 'hex');
  const given = Buffer.from(String(signature), 'hex');
  if (given.length !== expected.length || !timingSafeEqual(given, expected)) {
    throw new HttpError(401, 'Bad signature');
  }
}

// Object keys look like uploads/<userId>/<photoId>.<ext>
const KEY_PATTERN = /^uploads\/([0-9a-f-]{36})\/([0-9A-Za-z-]{1,64})\.(jpg|png|webp)$/i;

export function parseObjectKey(objectKey) {
  const match = KEY_PATTERN.exec(String(objectKey || ''));
  if (!match) {
    throw new HttpError(400, 'Unexpected object key');
  }
  return { userId: match[1], photoId: match[2] };
}
