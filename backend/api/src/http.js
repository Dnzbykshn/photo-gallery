// Small helpers for API Gateway HTTP API (payload format 2.0) responses.

export class HttpError extends Error {
  constructor(statusCode, message) {
    super(message);
    this.statusCode = statusCode;
  }
}

export function json(statusCode, body) {
  return {
    statusCode,
    headers: { 'content-type': 'application/json' },
    body: body === undefined ? '' : JSON.stringify(body),
  };
}

export function parseJsonBody(event) {
  if (!event.body) {
    throw new HttpError(400, 'Request body is required');
  }
  const raw = event.isBase64Encoded
    ? Buffer.from(event.body, 'base64').toString('utf8')
    : event.body;
  try {
    return { raw, data: JSON.parse(raw) };
  } catch {
    throw new HttpError(400, 'Request body must be valid JSON');
  }
}
