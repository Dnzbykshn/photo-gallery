import { InteractionRequiredAuthError, PublicClientApplication } from '@azure/msal-browser';
import { initAnalytics, trackEvent } from './analytics.js';

const cfg = window.APP_CONFIG;
const $ = (id) => document.getElementById(id);

const msal = new PublicClientApplication({
  auth: {
    clientId: cfg.clientId,
    // Single-tenant app: only accounts of our Entra ID directory can sign in.
    authority: `https://login.microsoftonline.com/${cfg.tenantId}`,
    redirectUri: window.location.origin + '/',
    postLogoutRedirectUri: window.location.origin + '/',
  },
  cache: { cacheLocation: 'sessionStorage' },
});

const tokenRequest = { scopes: [cfg.apiScope] };

async function getAccessToken() {
  const account = msal.getActiveAccount();
  try {
    const result = await msal.acquireTokenSilent({ ...tokenRequest, account });
    return result.accessToken;
  } catch (err) {
    if (err instanceof InteractionRequiredAuthError) {
      await msal.acquireTokenRedirect(tokenRequest);
    }
    throw err;
  }
}

// Every API call carries the Entra access token; API Gateway validates it.
async function api(path, options = {}) {
  const token = await getAccessToken();
  const res = await fetch(cfg.apiBaseUrl + path, {
    ...options,
    headers: {
      authorization: `Bearer ${token}`,
      ...(options.body ? { 'content-type': 'application/json' } : {}),
      ...options.headers,
    },
  });
  if (!res.ok) {
    const body = await res.json().catch(() => ({}));
    throw new Error(body.error || body.message || `Request failed (${res.status})`);
  }
  return res.status === 204 ? null : res.json();
}

function showError(message) {
  $('error').textContent = message || '';
  $('error').hidden = !message;
}

function formatDate(iso) {
  return new Date(iso).toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' });
}

function renderPhoto(photo) {
  const li = document.createElement('li');
  li.className = 'card';

  const thumb = document.createElement('div');
  thumb.className = 'thumb';
  if (photo.thumbUrl) {
    const link = document.createElement('a');
    link.href = photo.originalUrl;
    link.target = '_blank';
    link.rel = 'noopener';
    const img = document.createElement('img');
    img.src = photo.thumbUrl;
    img.alt = photo.title;
    img.loading = 'lazy';
    link.append(img);
    thumb.append(link);
  } else {
    thumb.textContent = photo.status === 'FAILED' ? 'Could not process image' : 'Making thumbnail…';
  }

  const body = document.createElement('div');
  body.className = 'card-body';
  const title = document.createElement('div');
  title.className = 'card-title';
  title.textContent = photo.title;

  const meta = document.createElement('div');
  meta.className = 'card-meta';
  const badge = document.createElement('span');
  badge.className = `badge badge-${photo.status}`;
  badge.textContent = { READY: 'Ready', PENDING: 'Processing', FAILED: 'Failed' }[photo.status] || photo.status;
  const date = document.createElement('span');
  date.textContent = formatDate(photo.createdAt);
  const del = document.createElement('button');
  del.className = 'btn btn-danger';
  del.type = 'button';
  del.textContent = 'Delete';
  del.addEventListener('click', () => deletePhoto(photo, del));
  meta.append(badge, date, del);

  body.append(title, meta);
  li.append(thumb, body);
  return li;
}

let pollTimer;

async function loadGallery() {
  showError('');
  const data = await api('/photos');
  const list = $('gallery');
  list.replaceChildren(...data.photos.map(renderPhoto));
  $('empty').hidden = data.photos.length > 0;
  $('photo-count').textContent = `(${data.photos.length})`;

  // While a thumbnail is being made on GCP, poll until the callback has
  // updated DynamoDB.
  clearTimeout(pollTimer);
  const status = $('upload-status');
  if (data.photos.some((p) => p.status === 'PENDING')) {
    pollTimer = setTimeout(() => loadGallery().catch((e) => showError(e.message)), 3000);
  } else if (status.dataset.waiting) {
    delete status.dataset.waiting;
    status.textContent = 'Thumbnail ready.';
  }
}

async function uploadPhoto(event) {
  event.preventDefault();
  const file = $('file').files[0];
  const title = $('title').value.trim();
  if (!file || !title) return;

  const button = $('upload-btn');
  const status = $('upload-status');
  button.disabled = true;
  showError('');
  try {
    status.textContent = 'Requesting an upload link…';
    const upload = await api('/photos', {
      method: 'POST',
      body: JSON.stringify({ title, contentType: file.type, size: file.size }),
    });

    // The file goes straight from the browser to the private GCS bucket via
    // a short-lived signed URL; it never passes through the AWS Lambda.
    status.textContent = 'Uploading to Google Cloud Storage…';
    const put = await fetch(upload.uploadUrl, { method: 'PUT', headers: upload.uploadHeaders, body: file });
    if (!put.ok) {
      throw new Error(`Upload failed (${put.status})`);
    }

    trackEvent('upload_photo', {
      file_type: file.type.replace('image/', ''),
      file_size_kb: Math.round(file.size / 1024),
    });
    status.textContent = 'Uploaded. A thumbnail is being created…';
    status.dataset.waiting = '1';
    $('upload-form').reset();
    await loadGallery();
  } catch (err) {
    status.textContent = '';
    showError(err.message);
  } finally {
    button.disabled = false;
  }
}

async function deletePhoto(photo, button) {
  if (!window.confirm(`Delete "${photo.title}"?`)) return;
  button.disabled = true;
  try {
    await api(`/photos/${encodeURIComponent(photo.id)}`, { method: 'DELETE' });
    trackEvent('delete_photo', {});
    await loadGallery();
  } catch (err) {
    showError(err.message);
    button.disabled = false;
  }
}

function showSignedIn(account) {
  $('welcome').hidden = true;
  $('app').hidden = false;
  $('sign-in').hidden = true;
  $('sign-out').hidden = false;
  $('user-name').hidden = false;
  $('user-name').textContent = account.name || account.username;
}

function showSignedOut() {
  $('welcome').hidden = false;
  $('app').hidden = true;
  $('sign-in').hidden = false;
  $('sign-out').hidden = true;
  $('user-name').hidden = true;
}

async function main() {
  initAnalytics(cfg.ga4MeasurementId);
  await msal.initialize();

  const redirect = await msal.handleRedirectPromise();
  if (redirect?.account) {
    msal.setActiveAccount(redirect.account);
    trackEvent('login', { method: 'entra_id' });
  }
  const account = msal.getActiveAccount() || msal.getAllAccounts()[0];

  $('sign-in').addEventListener('click', () => msal.loginRedirect(tokenRequest));
  $('sign-out').addEventListener('click', () => msal.logoutRedirect({ account: msal.getActiveAccount() }));
  $('upload-form').addEventListener('submit', uploadPhoto);
  $('refresh').addEventListener('click', () => loadGallery().catch((e) => showError(e.message)));

  if (!account) {
    showSignedOut();
    return;
  }
  msal.setActiveAccount(account);
  showSignedIn(account);
  await loadGallery();
}

main().catch((err) => {
  console.error(err);
  showError(err.message);
});
