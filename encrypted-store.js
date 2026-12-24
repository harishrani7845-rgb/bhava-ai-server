'use strict';

/*
 * AES-256-GCM encryption at rest for HB Phase 1 personal data
 * (memory / notes / reminders / background tasks / Google tokens).
 *
 * Key: DATA_ENCRYPTION_KEY env (base64 32 bytes, 64-char hex, or any
 * passphrase which is SHA-256 hashed to 32 bytes). Harish sets it himself
 * in Render Environment; it is never logged, returned, or committed.
 * If the env key is missing, a random key file is generated in DATA_DIR
 * (mode 0600) so local use still encrypts — but on Render free the disk
 * is ephemeral, so a restart can lose that key file AND the data. The
 * status endpoint / UI / README warn about this honestly.
 *
 * On-disk envelope (same JSON files as before):
 *   { hbEncrypted:true, version:1, algorithm:'AES-256-GCM',
 *     iv:<base64>, tag:<base64>, data:<base64> }
 * Plaintext files from older versions are read as-is and migrated to the
 * envelope on load (when migrate:true) or on the next save.
 */

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ALGORITHM = 'AES-256-GCM';
const KEY_FILE_NAME = '.data-encryption-key';

function dataDir() {
  return process.env.BHAVA_DATA_DIR || path.join(__dirname, 'data');
}

/* base64-32B / hex-64 / passphrase -> 32-byte Buffer. */
function deriveKey(raw) {
  const value = String(raw || '').trim();
  if (!value) return null;
  if (/^[0-9a-fA-F]{64}$/.test(value)) return Buffer.from(value, 'hex');
  if (/^[A-Za-z0-9+/=_-]+$/.test(value)) {
    try {
      const decoded = Buffer.from(value.replace(/-/g, '+').replace(/_/g, '/'), 'base64');
      if (decoded.length === 32) return decoded;
    } catch (err) { /* fall through to passphrase hashing */ }
  }
  return crypto.createHash('sha256').update(value, 'utf8').digest();
}

const keyCache = new Map();

function resolveKey() {
  const dir = dataDir();
  const envRaw = process.env.DATA_ENCRYPTION_KEY || '';
  const cacheId = dir + '\n' + (envRaw ? 'env' : 'file');
  if (keyCache.has(cacheId)) return keyCache.get(cacheId);

  let resolved;
  if (envRaw.trim()) {
    resolved = { key: deriveKey(envRaw), keySource: 'env' };
  } else {
    const keyFile = path.join(dir, KEY_FILE_NAME);
    let key = null;
    try {
      key = deriveKey(fs.readFileSync(keyFile, 'utf8'));
    } catch (err) { /* first run: generate below */ }
    if (!key) {
      key = crypto.randomBytes(32);
      try {
        fs.mkdirSync(dir, { recursive: true });
        fs.writeFileSync(keyFile, key.toString('base64') + '\n', { encoding: 'utf8', mode: 0o600 });
        try { fs.chmodSync(keyFile, 0o600); } catch (err) { /* best effort */ }
      } catch (err) {
        // Disk not writable: keep the in-memory key for this process only.
        console.error('Encryption key file save failed:', err.message);
      }
    }
    resolved = { key, keySource: 'generated-file' };
  }
  keyCache.set(cacheId, resolved);
  return resolved;
}

function encryptionStatus() {
  const { keySource } = resolveKey();
  return {
    atRest: true,
    algorithm: ALGORITHM,
    keySource,
    warning: keySource === 'env'
      ? 'DATA_ENCRYPTION_KEY Render Environment-la irukku. Adha secret-a vechuko; key-a maathina illa marandha pazhaya encrypted data padikka mudiyaadhu.'
      : 'DATA_ENCRYPTION_KEY set pannala da — server oru generated key file vechirukku. Render free disk ephemeral, restart aana key-um data-vum pogalam. Render Environment-la DATA_ENCRYPTION_KEY neeeye set pannu (README steps paaru).',
  };
}

function encryptJson(value, keyOverride) {
  const key = keyOverride ? (Buffer.isBuffer(keyOverride) ? keyOverride : deriveKey(keyOverride)) : resolveKey().key;
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  const data = Buffer.concat([
    cipher.update(JSON.stringify(value), 'utf8'),
    cipher.final(),
  ]);
  return {
    hbEncrypted: true,
    version: 1,
    algorithm: ALGORITHM,
    iv: iv.toString('base64'),
    tag: cipher.getAuthTag().toString('base64'),
    data: data.toString('base64'),
  };
}

function isEncryptedEnvelope(parsed) {
  return Boolean(parsed && parsed.hbEncrypted === true &&
    typeof parsed.iv === 'string' && typeof parsed.tag === 'string' &&
    typeof parsed.data === 'string');
}

function decryptJson(envelope, keyOverride) {
  const key = keyOverride ? (Buffer.isBuffer(keyOverride) ? keyOverride : deriveKey(keyOverride)) : resolveKey().key;
  const decipher = crypto.createDecipheriv(
    'aes-256-gcm', key, Buffer.from(envelope.iv, 'base64'));
  decipher.setAuthTag(Buffer.from(envelope.tag, 'base64'));
  const plain = Buffer.concat([
    decipher.update(Buffer.from(envelope.data, 'base64')),
    decipher.final(),
  ]).toString('utf8');
  return JSON.parse(plain);
}

/*
 * Read a JSON data file. Returns the decrypted/plaintext value, or null
 * when the file is missing/unreadable/undecryptable. Plaintext files are
 * migrated to the encrypted envelope immediately when migrate is true.
 */
function readEncryptedJsonFile(file, options) {
  const opts = options || {};
  let parsed;
  try {
    parsed = JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch (err) {
    return null;
  }
  if (isEncryptedEnvelope(parsed)) {
    try {
      return decryptJson(parsed);
    } catch (err) {
      console.error('Encrypted data padikka mudiyala (' + path.basename(file) +
        '): key maari irukkalam. Empty-a start pandren.');
      return null;
    }
  }
  if (opts.migrate) {
    try { writeEncryptedJsonFile(file, parsed); } catch (err) { /* next save migrates */ }
  }
  return parsed;
}

function writeEncryptedJsonFile(file, value) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify(encryptJson(value), null, 2), {
    encoding: 'utf8', mode: 0o600,
  });
  try { fs.chmodSync(file, 0o600); } catch (err) { /* best effort */ }
}

module.exports = {
  ALGORITHM,
  deriveKey,
  encryptionStatus,
  encryptJson,
  decryptJson,
  isEncryptedEnvelope,
  readEncryptedJsonFile,
  writeEncryptedJsonFile,
};
