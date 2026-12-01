import { HttpError } from './http.js';

// API Gateway's JWT authorizer has already validated the Entra ID access
// token (signature against Entra's JWKS, issuer, audience and expiry) before
// the Lambda runs. Here we read the validated claims and additionally enforce
// the delegated scope, so a token for another API of the same tenant cannot
// be replayed against this one.
export function getUser(event, requiredScope) {
  const claims = event.requestContext?.authorizer?.jwt?.claims;
  if (!claims) {
    throw new HttpError(401, 'Missing validated token');
  }

  const scopes = String(claims.scp || '').split(' ');
  if (!scopes.includes(requiredScope)) {
    throw new HttpError(403, `Token is missing the ${requiredScope} scope`);
  }

  // oid = immutable object id of the user in the tenant; safe to use as key.
  const userId = claims.oid;
  if (!userId || !/^[0-9a-f-]{36}$/i.test(userId)) {
    throw new HttpError(401, 'Token has no valid oid claim');
  }

  return {
    userId,
    name: claims.name || claims.preferred_username || 'User',
  };
}
