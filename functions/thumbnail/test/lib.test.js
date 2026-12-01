import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { test } from 'node:test';
import sharp from 'sharp';
import { shouldProcess, signCallback, thumbKeyFor } from '../lib.js';

const uid = '0b7c1f3e-1111-4222-8333-944455556666';

test('processes only original uploads, never its own thumbnails', () => {
  assert.equal(shouldProcess(`uploads/${uid}/20261201-abcd1234.jpg`), true);
  assert.equal(shouldProcess(`thumbs/${uid}/20261201-abcd1234.webp`), false);
  assert.equal(shouldProcess(`uploads/${uid}/notes.txt`), false);
  assert.equal(shouldProcess(undefined), false);
});

test('maps upload keys to webp thumbnail keys', () => {
  assert.equal(thumbKeyFor(`uploads/${uid}/p1.png`), `thumbs/${uid}/p1.webp`);
});

test('signature matches the API verification scheme', () => {
  const now = Date.UTC(2026, 11, 1);
  const { timestamp, signature } = signCallback('s3cret', '{"a":1}', now);
  assert.equal(timestamp, String(now / 1000));
  const expected = createHmac('sha256', 's3cret').update(`${timestamp}.{"a":1}`).digest('hex');
  assert.equal(signature, expected);
});

test('sharp produces a bounded webp thumbnail', async () => {
  const input = await sharp({
    create: { width: 2000, height: 1000, channels: 3, background: { r: 200, g: 80, b: 40 } },
  })
    .jpeg()
    .toBuffer();
  const out = await sharp(input)
    .resize(480, 480, { fit: 'inside', withoutEnlargement: true })
    .webp()
    .toBuffer({ resolveWithObject: true });
  assert.equal(out.info.format, 'webp');
  assert.equal(out.info.width, 480);
  assert.equal(out.info.height, 240);
});
