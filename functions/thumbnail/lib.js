import { createHmac } from 'node:crypto';

// Only original uploads are processed. Thumbnails are written to thumbs/ in
// the same bucket and must not trigger the function again.
const UPLOAD_KEY = /^uploads\/[0-9a-f-]{36}\/[0-9A-Za-z-]{1,64}\.(jpg|png|webp)$/i;

export function shouldProcess(objectName) {
  return UPLOAD_KEY.test(String(objectName || ''));
}

export function thumbKeyFor(objectName) {
  return objectName.replace(/^uploads\//, 'thumbs/').replace(/\.[^.\/]+$/, '.webp');
}

// Same scheme as the AWS API: HMAC-SHA256 over "<timestamp>.<raw body>".
export function signCallback(secret, rawBody, now = Date.now()) {
  const timestamp = String(Math.floor(now / 1000));
  const signature = createHmac('sha256', secret).update(`${timestamp}.${rawBody}`).digest('hex');
  return { timestamp, signature };
}
