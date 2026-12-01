import * as functions from '@google-cloud/functions-framework';
import { Storage } from '@google-cloud/storage';
import sharp from 'sharp';
import { shouldProcess, signCallback, thumbKeyFor } from './lib.js';

const storage = new Storage();
const THUMB_SIZE = 480;

// CALLBACK_URL is plain config (the public AWS API endpoint).
// CALLBACK_SECRET is injected by Cloud Run from Google Secret Manager; it is
// never stored in code, in the repository or as a plain environment value.
const { CALLBACK_URL, CALLBACK_SECRET } = process.env;

async function reportToApi(payload) {
  const rawBody = JSON.stringify(payload);
  const { timestamp, signature } = signCallback(CALLBACK_SECRET, rawBody);
  const res = await fetch(CALLBACK_URL, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'x-callback-timestamp': timestamp,
      'x-callback-signature': signature,
    },
    body: rawBody,
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) {
    throw new Error(`Callback failed with HTTP ${res.status}: ${await res.text()}`);
  }
}

// Triggered by the Cloud Storage "object finalized" event (through Eventarc),
// i.e. every time an upload to the photos bucket completes. Not HTTP-invoked.
functions.cloudEvent('makeThumbnail', async (cloudEvent) => {
  const { bucket, name, size } = cloudEvent.data || {};
  if (!shouldProcess(name)) {
    console.log(JSON.stringify({ message: 'Skipping object', name }));
    return;
  }

  const file = storage.bucket(bucket).file(name);
  const thumbKey = thumbKeyFor(name);

  try {
    const [original] = await file.download();
    const meta = await sharp(original).metadata();
    const thumbnail = await sharp(original)
      .rotate() // respect EXIF orientation from phone cameras
      .resize(THUMB_SIZE, THUMB_SIZE, { fit: 'inside', withoutEnlargement: true })
      .webp({ quality: 80 })
      .toBuffer();

    await storage.bucket(bucket).file(thumbKey).save(thumbnail, {
      contentType: 'image/webp',
      resumable: false,
      metadata: { cacheControl: 'private, max-age=3600' },
    });

    await reportToApi({
      objectKey: name,
      thumbKey,
      status: 'READY',
      width: meta.width,
      height: meta.height,
      sizeBytes: Number(size) || original.length,
    });
    console.log(JSON.stringify({ message: 'Thumbnail created', name, thumbKey }));
  } catch (err) {
    console.error(JSON.stringify({ message: 'Processing failed', name, error: err.message }));
    // Tell the API so the photo does not stay "processing" forever.
    await reportToApi({ objectKey: name, status: 'FAILED' }).catch((cbErr) =>
      console.error(JSON.stringify({ message: 'Failure callback failed', error: cbErr.message })),
    );
  }
});
