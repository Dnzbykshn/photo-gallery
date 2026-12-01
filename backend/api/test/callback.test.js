import assert from 'node:assert/strict';
import { test } from 'node:test';
import { parseObjectKey, sign, verifySignature } from '../src/callback.js';
import { getUser } from '../src/auth.js';

const secret = 'test-secret';
const body = JSON.stringify({ objectKey: 'uploads/x' });

test('accepts a correctly signed, fresh callback', () => {
  const ts = String(Math.floor(Date.now() / 1000));
  assert.doesNotThrow(() =>
    verifySignature({ secret, timestamp: ts, signature: sign(secret, ts, body), rawBody: body, maxSkewSeconds: 300 }),
  );
});

test('rejects a tampered body', () => {
  const ts = String(Math.floor(Date.now() / 1000));
  const signature = sign(secret, ts, body);
  assert.throws(
    () => verifySignature({ secret, timestamp: ts, signature, rawBody: body + ' ', maxSkewSeconds: 300 }),
    /Bad signature/,
  );
});

test('rejects a stale timestamp', () => {
  const ts = String(Math.floor(Date.now() / 1000) - 3600);
  assert.throws(
    () => verifySignature({ secret, timestamp: ts, signature: sign(secret, ts, body), rawBody: body, maxSkewSeconds: 300 }),
    /Stale/,
  );
});

test('parses object keys and rejects path tricks', () => {
  const uid = '0b7c1f3e-1111-4222-8333-944455556666';
  assert.deepEqual(parseObjectKey(`uploads/${uid}/20261201120000000-abcd1234.jpg`), {
    userId: uid,
    photoId: '20261201120000000-abcd1234',
  });
  assert.throws(() => parseObjectKey(`uploads/${uid}/../other.jpg`), /Unexpected object key/);
  assert.throws(() => parseObjectKey('thumbs/a.webp'), /Unexpected object key/);
});

test('requires the API scope and an oid claim', () => {
  const event = (claims) => ({ requestContext: { authorizer: { jwt: { claims } } } });
  const oid = '0b7c1f3e-1111-4222-8333-944455556666';
  assert.equal(getUser(event({ scp: 'Photos.ReadWrite', oid }), 'Photos.ReadWrite').userId, oid);
  assert.throws(() => getUser(event({ scp: 'User.Read', oid }), 'Photos.ReadWrite'), /scope/);
  assert.throws(() => getUser(event({ scp: 'Photos.ReadWrite' }), 'Photos.ReadWrite'), /oid/);
  assert.throws(() => getUser({}, 'Photos.ReadWrite'), /Missing validated token/);
});
