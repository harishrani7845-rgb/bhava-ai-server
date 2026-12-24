'use strict';

/*
 * Google account connect for HB (Harish's own server).
 *
 * Official OAuth 2.0 authorization-code flow, READ-ONLY scopes only:
 *   gmail.readonly, drive.metadata.readonly, calendar.readonly
 * Harish creates his own Google Cloud project + Web OAuth client and puts
 * GOOGLE_CLIENT_ID / GOOGLE_CLIENT_SECRET / GOOGLE_REDIRECT_URI in Render
 * Environment himself. Secrets and tokens are never logged or returned.
 *
 * Tokens live server-side only in data/google-tokens.json (gitignored,
 * file mode 0600), encrypted at rest with AES-256-GCM (Phase 1, see
 * encrypted-store.js; old plaintext token files migrate on load).
 * Render free storage is ephemeral, so a restart/redeploy can drop the
 * connection and Harish reconnects.
 *
 * Instagram: official-only placeholder. No password, no scraping, no fake
 * connect. Personal saved posts / DMs / followers are not available through
 * the official API; a Business/Creator account + official app + review is
 * needed even for limited profile/media/insights.
 */

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const encryptedStore = require('./encrypted-store');

const DATA_DIR = process.env.BHAVA_DATA_DIR || path.join(__dirname, 'data');
const TOKENS_FILE = path.join(DATA_DIR, 'google-tokens.json');
const DEFAULT_REDIRECT_URI = 'https://bhava-ai-server.onrender.com/auth/google/callback';
const GOOGLE_SCOPES = [
  'https://www.googleapis.com/auth/gmail.readonly',
  'https://www.googleapis.com/auth/drive.metadata.readonly',
  'https://www.googleapis.com/auth/calendar.readonly',
];

const GOOGLE_SETUP_STEPS = [
  'Google Cloud Console-la sondha project create pannu, Gmail API + Drive API + Calendar API enable pannu.',
  'OAuth consent screen ready panni, un sondha email-a Test user-a add pannu (nee mattum use panna idhu podhum).',
  'Credentials-la Web application OAuth client create panni, redirect URI exact-a ' + DEFAULT_REDIRECT_URI + ' nu podu.',
  'Render Environment-la GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET, GOOGLE_REDIRECT_URI neeeye set pannu (chat-la anuppadha).',
  'Deploy mudinjadhum HB Tools/Connections-la Connect Google tap panni permission kodu.',
];

function googleConfig(env) {
  const source = env || process.env;
  return {
    clientId: source.GOOGLE_CLIENT_ID || '',
    clientSecret: source.GOOGLE_CLIENT_SECRET || '',
    redirectUri: source.GOOGLE_REDIRECT_URI || DEFAULT_REDIRECT_URI,
  };
}

function googleConfigured(env) {
  const config = googleConfig(env);
  return Boolean(config.clientId && config.clientSecret);
}

function instagramConfigured(env) {
  const source = env || process.env;
  return Boolean(source.INSTAGRAM_APP_ID && source.INSTAGRAM_APP_SECRET);
}

function buildGoogleAuthUrl(options) {
  const opts = options || {};
  const params = new URLSearchParams({
    client_id: opts.clientId || '',
    redirect_uri: opts.redirectUri || DEFAULT_REDIRECT_URI,
    response_type: 'code',
    scope: GOOGLE_SCOPES.join(' '),
    access_type: 'offline',
    prompt: 'consent',
    state: opts.state || '',
  });
  return 'https://accounts.google.com/o/oauth2/v2/auth?' + params.toString();
}

/* CSRF state: short-lived, single use, also mirrored in an HttpOnly cookie. */
const pendingStates = new Map();

function createOAuthState() {
  const state = crypto.randomBytes(24).toString('hex');
  pendingStates.set(state, Date.now() + 10 * 60 * 1000);
  return state;
}

function consumeOAuthState(state) {
  if (!state || !pendingStates.has(state)) return false;
  const expiresAt = pendingStates.get(state);
  pendingStates.delete(state);
  return expiresAt > Date.now();
}

/* ---------------- Token store (server-side only) ---------------- */

function loadTokens() {
  const parsed = encryptedStore.readEncryptedJsonFile(TOKENS_FILE, { migrate: true });
  if (parsed && (parsed.access_token || parsed.refresh_token)) return parsed;
  return null;
}

function saveTokens(tokens) {
  encryptedStore.writeEncryptedJsonFile(TOKENS_FILE, tokens);
}

function hasTokens() {
  return Boolean(loadTokens());
}

function clearTokens() {
  try { fs.unlinkSync(TOKENS_FILE); } catch (err) { /* already gone */ }
}

function connectionStatus(env) {
  const tokens = loadTokens();
  const configured = googleConfigured(env);
  const connected = Boolean(tokens && (tokens.access_token || tokens.refresh_token));
  return {
    google: {
      configured,
      connected,
      email: connected && tokens.email ? tokens.email : null,
      scopes: GOOGLE_SCOPES.slice(),
      redirectUri: googleConfig(env).redirectUri,
      note: connected
        ? 'Google connect aagiduchu, read-only mattum (mail/drive/calendar paakka mattum, delete/send panna mudiyaadhu). Render restart aana marubadiyum connect pannanum.'
        : configured
          ? 'Connect Google tap panni un Google permission kodu da.'
          : 'Google OAuth innum setup pannala da. Keezha steps paathu Render-la set pannu.',
      setupSteps: configured ? [] : GOOGLE_SETUP_STEPS.slice(),
    },
    gmail: { configured, connected },
    drive: { configured, connected },
    calendar: { configured, connected },
    instagram: {
      configured: instagramConfigured(env),
      connected: false,
      note: 'Instagram innum connect pannala da, indha version-la connect aagadhu. Personal saved posts / DM / followers official API-la kedayaadhu. Business/Creator account + official app + review irundha limited profile/media/insights mattum later mudiyum. Password/scraping vazhi kedayaave kedayaadhu.',
    },
  };
}

/* ---------------- Google API calls ---------------- */

async function fetchWithTimeout(url, options, timeoutMs) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs || 30000);
  try {
    return await fetch(url, Object.assign({}, options, { signal: controller.signal }));
  } finally {
    clearTimeout(timer);
  }
}

async function exchangeCodeForTokens(code) {
  const config = googleConfig();
  const response = await fetchWithTimeout('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      code,
      client_id: config.clientId,
      client_secret: config.clientSecret,
      redirect_uri: config.redirectUri,
      grant_type: 'authorization_code',
    }).toString(),
  });
  if (!response.ok) {
    const err = new Error('Google token exchange failed ' + response.status);
    err.status = response.status;
    throw err;
  }
  const data = await response.json();
  const tokens = {
    access_token: data.access_token || '',
    refresh_token: data.refresh_token || '',
    expiry_date: Date.now() + (Number(data.expires_in) || 3600) * 1000,
    scope: data.scope || GOOGLE_SCOPES.join(' '),
    connectedAt: new Date().toISOString(),
  };
  saveTokens(tokens);
  // Best effort: remember which account connected (Gmail profile, read-only).
  try {
    const profile = await googleApiFetch('https://gmail.googleapis.com/gmail/v1/users/me/profile');
    if (profile && profile.emailAddress) {
      tokens.email = profile.emailAddress;
      saveTokens(tokens);
    }
  } catch (err) { /* email is optional */ }
  return tokens;
}

async function refreshAccessToken(tokens) {
  const config = googleConfig();
  const response = await fetchWithTimeout('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      client_id: config.clientId,
      client_secret: config.clientSecret,
      refresh_token: tokens.refresh_token,
      grant_type: 'refresh_token',
    }).toString(),
  });
  if (!response.ok) {
    const err = new Error('Google token refresh failed ' + response.status);
    err.status = response.status;
    throw err;
  }
  const data = await response.json();
  tokens.access_token = data.access_token || tokens.access_token;
  tokens.expiry_date = Date.now() + (Number(data.expires_in) || 3600) * 1000;
  saveTokens(tokens);
  return tokens;
}

async function validAccessToken() {
  let tokens = loadTokens();
  if (!tokens) return null;
  const expiringSoon = !tokens.expiry_date || tokens.expiry_date < Date.now() + 60000;
  if (expiringSoon && tokens.refresh_token && googleConfigured()) {
    tokens = await refreshAccessToken(tokens);
  }
  return tokens.access_token || null;
}

async function googleApiFetch(url) {
  let accessToken = await validAccessToken();
  if (!accessToken) {
    const err = new Error('Google not connected');
    err.code = 'not-connected';
    throw err;
  }
  let response = await fetchWithTimeout(url, { headers: { Authorization: 'Bearer ' + accessToken } });
  if (response.status === 401) {
    const tokens = loadTokens();
    if (tokens && tokens.refresh_token && googleConfigured()) {
      const refreshed = await refreshAccessToken(tokens);
      accessToken = refreshed.access_token;
      response = await fetchWithTimeout(url, { headers: { Authorization: 'Bearer ' + accessToken } });
    }
  }
  if (!response.ok) {
    const err = new Error('Google API error ' + response.status);
    err.status = response.status;
    throw err;
  }
  return response.json();
}

async function disconnectGoogle() {
  const tokens = loadTokens();
  clearTokens();
  // Best effort revoke so Google also drops the grant; local delete already done.
  const tokenToRevoke = tokens && (tokens.refresh_token || tokens.access_token);
  if (tokenToRevoke) {
    try {
      await fetchWithTimeout('https://oauth2.googleapis.com/revoke', {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams({ token: tokenToRevoke }).toString(),
      }, 5000);
    } catch (err) { /* ignore: token file is already deleted */ }
  }
}

/* ---------------- Read-only data (metadata/snippets only) ---------------- */

function headerValue(headers, name) {
  if (!Array.isArray(headers)) return '';
  const found = headers.find((h) => h && String(h.name).toLowerCase() === name.toLowerCase());
  return found ? String(found.value || '') : '';
}

async function getRecentGmail(query, maxResults) {
  const limit = Math.min(Math.max(Number(maxResults) || 10, 1), 20);
  const params = new URLSearchParams({ maxResults: String(limit) });
  if (query) params.set('q', query);
  const list = await googleApiFetch('https://gmail.googleapis.com/gmail/v1/users/me/messages?' + params.toString());
  const ids = Array.isArray(list.messages) ? list.messages.map((m) => m.id).filter(Boolean) : [];
  const messages = await Promise.all(ids.map(async (id) => {
    const metaParams = new URLSearchParams({ format: 'metadata' });
    ['Subject', 'From', 'Date'].forEach((h) => metaParams.append('metadataHeaders', h));
    const msg = await googleApiFetch(
      'https://gmail.googleapis.com/gmail/v1/users/me/messages/' + encodeURIComponent(id) + '?' + metaParams.toString()
    );
    const headers = msg.payload && msg.payload.headers;
    return {
      id: msg.id,
      threadId: msg.threadId || '',
      snippet: msg.snippet || '',
      subject: headerValue(headers, 'Subject') || '(subject illa)',
      from: headerValue(headers, 'From'),
      date: headerValue(headers, 'Date'),
    };
  }));
  return messages;
}

async function getDriveFiles(query, maxResults) {
  const limit = Math.min(Math.max(Number(maxResults) || 20, 1), 50);
  const params = new URLSearchParams({
    pageSize: String(limit),
    fields: 'files(id,name,mimeType,modifiedTime,size,webViewLink)',
    orderBy: 'modifiedTime desc',
  });
  if (query) {
    params.set('q', "name contains '" + String(query).replace(/\\/g, '\\\\').replace(/'/g, "\\'") + "' and trashed = false");
  } else {
    params.set('q', 'trashed = false');
  }
  const data = await googleApiFetch('https://www.googleapis.com/drive/v3/files?' + params.toString());
  return (Array.isArray(data.files) ? data.files : []).map((file) => ({
    id: file.id,
    name: file.name || '',
    mimeType: file.mimeType || '',
    modifiedTime: file.modifiedTime || '',
    size: file.size || null,
    webViewLink: file.webViewLink || '',
  }));
}

async function getUpcomingCalendar(maxResults) {
  const limit = Math.min(Math.max(Number(maxResults) || 10, 1), 25);
  const params = new URLSearchParams({
    timeMin: new Date().toISOString(),
    maxResults: String(limit),
    singleEvents: 'true',
    orderBy: 'startTime',
  });
  const data = await googleApiFetch(
    'https://www.googleapis.com/calendar/v3/calendars/primary/events?' + params.toString()
  );
  return (Array.isArray(data.items) ? data.items : []).map((event) => ({
    id: event.id,
    summary: event.summary || '(peru illa)',
    start: (event.start && (event.start.dateTime || event.start.date)) || '',
    end: (event.end && (event.end.dateTime || event.end.date)) || '',
    location: event.location || '',
    htmlLink: event.htmlLink || '',
  }));
}

module.exports = {
  GOOGLE_SCOPES,
  GOOGLE_SETUP_STEPS,
  DEFAULT_REDIRECT_URI,
  googleConfig,
  googleConfigured,
  instagramConfigured,
  buildGoogleAuthUrl,
  createOAuthState,
  consumeOAuthState,
  loadTokens,
  hasTokens,
  clearTokens,
  connectionStatus,
  exchangeCodeForTokens,
  disconnectGoogle,
  getRecentGmail,
  getDriveFiles,
  getUpcomingCalendar,
};
