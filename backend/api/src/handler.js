import { randomUUID } from 'node:crypto';
import { getUser } from './auth.js';
import { parseObjectKey, verifySignature } from './callback.js';
import { config, limits } from './config.js';
import * as db from './db.js';
import { HttpError, json, parseJsonBody } from './http.js';
import { getSecret } from './secrets.js';
import * as gcs from './storage.js';

// Time-sortable id: ISO timestamp without separators + random suffix.
function newPhotoId() {
  const ts = new Date().toISOString().replace(/[-:.TZ]/g, '');
  return `${ts}-${randomUUID().slice(0, 8)}`;
}

async function listPhotos(event) {
  const user = getUser(event, config.requiredScope);
  const items = await db.listPhotos(config.tableName, user.userId, limits.maxListedPhotos);
  const photos = await Promise.all(
    items.map(async (item) => ({
      id: item.photoId,
      title: item.title,
      status: item.status,
      createdAt: item.createdAt,
      width: item.width,
      height: item.height,
      sizeBytes: item.sizeBytes,
      thumbUrl: item.status === 'READY' ? await gcs.signedViewUrl(item.thumbKey) : null,
      originalUrl: item.status === 'READY' ? await gcs.signedViewUrl(item.objectKey) : null,
    })),
  );
  return json(200, { user: { name: user.name }, photos });
}

async function createUpload(event) {
  const user = getUser(event, config.requiredScope);
  const { data } = parseJsonBody(event);

  const title = String(data.title || '').trim().slice(0, limits.maxTitleLength);
  if (!title) {
    throw new HttpError(400, 'Title is required');
  }
  const ext = limits.allowedContentTypes[data.contentType];
  if (!ext) {
    throw new HttpError(400, 'Only JPEG, PNG and WebP images are allowed');
  }
  const size = Number(data.size);
  if (!Number.isFinite(size) || size <= 0 || size > limits.maxUploadBytes) {
    throw new HttpError(400, 'Image must be smaller than 10 MB');
  }

  const photoId = newPhotoId();
  const objectKey = `uploads/${user.userId}/${photoId}.${ext}`;
  await db.createPhoto(config.tableName, {
    userId: user.userId,
    photoId,
    title,
    contentType: data.contentType,
    objectKey,
    status: 'PENDING',
    createdAt: new Date().toISOString(),
  });

  const uploadUrl = await gcs.signedUploadUrl(objectKey, data.contentType);
  return json(201, {
    id: photoId,
    uploadUrl,
    uploadHeaders: {
      'content-type': data.contentType,
      'x-goog-content-length-range': `0,${limits.maxUploadBytes}`,
    },
  });
}

async function removePhoto(event) {
  const user = getUser(event, config.requiredScope);
  const photoId = event.pathParameters?.id;
  const photo = photoId && (await db.getPhoto(config.tableName, user.userId, photoId));
  if (!photo) {
    throw new HttpError(404, 'Photo not found');
  }
  await gcs.deleteObjects([photo.objectKey, photo.thumbKey]);
  await db.deletePhoto(config.tableName, user.userId, photoId);
  return json(204);
}

async function photoProcessed(event) {
  const { raw, data } = parseJsonBody(event);
  const headers = event.headers || {};
  const secret = await getSecret(config.callbackSecretArn);
  verifySignature({
    secret,
    timestamp: headers['x-callback-timestamp'],
    signature: headers['x-callback-signature'],
    rawBody: raw,
    maxSkewSeconds: limits.callbackMaxSkewSeconds,
  });

  const { userId, photoId } = parseObjectKey(data.objectKey);
  const status = data.status === 'READY' ? 'READY' : 'FAILED';
  try {
    await db.markProcessed(config.tableName, userId, photoId, {
      status,
      thumbKey: status === 'READY' ? String(data.thumbKey) : undefined,
      width: Number(data.width) || undefined,
      height: Number(data.height) || undefined,
      sizeBytes: Number(data.sizeBytes) || undefined,
    });
  } catch (err) {
    if (err.name === 'ConditionalCheckFailedException') {
      // Photo was deleted before processing finished; nothing to update.
      return json(200, { ignored: true });
    }
    throw err;
  }
  return json(200, { ok: true });
}

const routes = {
  'GET /photos': listPhotos,
  'POST /photos': createUpload,
  'DELETE /photos/{id}': removePhoto,
  'POST /internal/photo-processed': photoProcessed,
};

export async function handler(event) {
  const route = routes[event.routeKey];
  try {
    if (!route) {
      throw new HttpError(404, 'Not found');
    }
    return await route(event);
  } catch (err) {
    if (err instanceof HttpError) {
      return json(err.statusCode, { error: err.message });
    }
    console.error('Unhandled error', { route: event.routeKey, message: err.message, stack: err.stack });
    return json(500, { error: 'Internal error' });
  }
}
