#!/usr/bin/env bash
# HB smoke test: no AI key -> setup-needed (no demo/fake answers), Bhava style,
# web-search request shape + grounding parse (mock), photo/file validation,
# notes/reminders/memory CRUD, Google OAuth URL/status (dummy env, no real
# account), Instagram disconnected, and no secrets in any response.
set -u
cd "$(dirname "$0")/.."
PORT="${TEST_PORT:-3456}"
PORT2=$((PORT + 1))
export PORT
unset GEMINI_API_KEY AI_API_KEY VIDEO_MODEL GOOGLE_CLIENT_ID GOOGLE_CLIENT_SECRET GOOGLE_REDIRECT_URI INSTAGRAM_APP_ID INSTAGRAM_APP_SECRET DATA_ENCRYPTION_KEY
TEST_DATA_DIR="$(mktemp -d)"
export BHAVA_DATA_DIR="$TEST_DATA_DIR"
FAIL=0
SERVER_PID=""
SERVER2_PID=""
cleanup() {
  [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null
  [ -n "$SERVER2_PID" ] && kill "$SERVER2_PID" 2>/dev/null
  rm -rf "$TEST_DATA_DIR"
}
trap cleanup EXIT
check() { # name, haystack, needle
  if printf '%s' "$2" | grep -qF "$3"; then echo "PASS: $1"; else echo "FAIL: $1 (missing: $3)"; FAIL=1; fi
}
check_not() { # name, haystack, needle
  if printf '%s' "$2" | grep -qF "$3"; then echo "FAIL: $1 (should not contain: $3)"; FAIL=1; else echo "PASS: $1"; fi
}
json_field() { # json, python-expression-on-d
  printf '%s' "$1" | python3 -c "import sys,json; d=json.load(sys.stdin); print($2)"
}

echo "--- Prompt / mode / request-shape unit checks"
node <<'NODE' || FAIL=1
const m = require('./server.js');
const assert = (cond, name) => { console.log((cond ? 'PASS: ' : 'FAIL: ') + name); if (!cond) process.exitCode = 1; };
assert(m.normalizeMode('Java') === 'java', 'mode Java -> java');
assert(m.normalizeMode('cocubes') === 'aptitude', 'mode cocubes -> aptitude');
assert(m.normalizeMode('search') === 'search', 'mode search -> search');
assert(m.normalizeMode('web-search') === 'search', 'mode web-search -> search');
assert(m.normalizeMode('bogus') === 'general', 'unknown mode -> general');
const p = m.systemPrompt('java');
assert(p.includes('Tanglish'), 'prompt has Tanglish style');
assert(p.includes('ONE clear question'), 'prompt has one-question rule');
assert(p.includes('Example 2 - Java doubt'), 'prompt has few-shot examples');
assert(p.includes('CURRENT MODE: java'), 'prompt has mode instructions');
assert(p.includes('not a replacement for his long-distance partner'), 'prompt has close-friend boundary');
assert(p.includes('never claim to be'), 'prompt honest identity rule');
assert(p.includes('ACCURACY FIRST'), 'prompt accuracy rule');
assert(p.includes('theriyala da'), 'prompt say theriyala when unsure');
assert(m.systemPrompt('search').includes('Web Search grounding is ON'), 'search prompt grounding on');
assert(m.GEMINI_MODEL === 'gemini-3.8-flash', 'default model gemini-3.8-flash');
assert(m.GEMINI_FALLBACK_MODEL === 'gemini-3.5-flash-lite', 'fallback model lite');
assert(m.temperatureForMode('java') <= 0.4 && m.temperatureForMode('search') <= 0.4, 'factual/search temperature low');
assert(m.temperatureForMode('general') === 0.7 && m.temperatureForMode('mood') === 0.7, 'general temperature 0.7');
assert(m.aiErrorCategory({status:404}) === 'model-not-found', 'error category 404');
assert(m.aiErrorCategory({status:429}) === 'quota-or-rate-limit', 'error category 429');
assert(m.aiErrorCategory({status:403}) === 'key-or-permission', 'error category 403');

// Web search request shape (mock, no network/key)
const searchReq = m.buildGeminiRequest({ message: 'latest news', history: [], mode: 'search', search: true });
assert(JSON.stringify(searchReq.tools) === JSON.stringify([{ google_search: {} }]), 'search request has google_search tool');
const normalReq = m.buildGeminiRequest({ message: 'hi', history: [], mode: 'general' });
assert(!('tools' in normalReq), 'normal request has no search tool');
// Search/analyse reliability: 90s timeout, 800 output tokens, concise prompt,
// primary -> fallback on 403/404/429/5xx and on search/analyse timeout.
assert(m.SEARCH_ANALYSE_TIMEOUT_MS === 90000, 'search/analyse timeout 90s');
assert(m.SEARCH_ANALYSE_MAX_OUTPUT_TOKENS === 800, 'search/analyse maxOutputTokens 800');
assert(searchReq.generationConfig.maxOutputTokens === 800, 'search request maxOutputTokens 800');
assert(normalReq.generationConfig.maxOutputTokens === 1200, 'normal request maxOutputTokens 1200');
const analyseReq = m.buildGeminiRequest({ message: 'analyse', history: [], mode: 'general', analyse: true });
assert(analyseReq.generationConfig.maxOutputTokens === 800, 'analyse request maxOutputTokens 800');
assert(m.systemPrompt('search').includes('concise'), 'search prompt concise');
const abortErr = new Error('aborted'); abortErr.name = 'AbortError';
assert(m.isFallbackEligible({status:403}, {search:true}) === true, 'fallback on 403');
assert(m.isFallbackEligible({status:404}, {analyse:true}) === true, 'fallback on 404');
assert(m.isFallbackEligible({status:429}, {search:true}) === true, 'fallback on 429 quota');
assert(m.isFallbackEligible({status:503}, {analyse:true}) === true, 'fallback on 5xx');
assert(m.isFallbackEligible(abortErr, {search:true}) === true, 'fallback on search timeout');
assert(m.isFallbackEligible(abortErr, {analyse:true}) === true, 'fallback on analyse timeout');
assert(m.isFallbackEligible(abortErr, {}) === false, 'no timeout fallback for normal chat');
assert(m.isFallbackEligible({status:400}, {search:true}) === false, 'no fallback on 400');
const imgReq = m.buildGeminiRequest({ message: 'paaru', history: [], mode: 'general', inlineData: { mimeType: 'image/png', data: 'AAAA' } });
const imgPart = imgReq.contents[imgReq.contents.length - 1].parts[1];
assert(imgPart.inlineData.mimeType === 'image/png' && imgPart.inlineData.data === 'AAAA', 'analyse request has inlineData');

// Grounding sources parse (mock Gemini response)
const mock = { candidates: [{ groundingMetadata: { groundingChunks: [
  { web: { uri: 'https://example.com/a', title: 'Example A' } },
  { web: { uri: 'https://example.com/a', title: 'Dupe' } },
  { web: { uri: 'https://example.com/b', title: '' } },
  { retrievedContext: { uri: 'https://ignored.example' } },
] } }] };
const sources = m.parseGroundingSources(mock);
assert(sources.length === 2 && sources[0].title === 'Example A' && sources[1].url === 'https://example.com/b', 'grounding sources parsed + deduped');
assert(m.appendSources('Answer da.', sources).includes('Sources') && m.appendSources('Answer da.', sources).includes('https://example.com/a'), 'sources appended to reply');
assert(m.parseGroundingSources({}).length === 0, 'no grounding -> no fake sources');

// Upload validation
const b64 = (n) => Buffer.alloc(n, 97).toString('base64');
assert(m.validateAnalysePayload({ question: 'q', fileName: 'x.exe', mimeType: '', dataBase64: b64(10) }).ok === false, 'analyse rejects .exe');
assert(m.validateAnalysePayload({ question: 'q', fileName: 'x.pdf', mimeType: 'application/pdf', dataBase64: b64(10) }).ok === false, 'analyse rejects .pdf');
assert(m.validateAnalysePayload({ question: 'q', fileName: 'big.png', mimeType: 'image/png', dataBase64: b64(4 * 1024 * 1024 + 1) }).ok === false, 'analyse rejects image >4MB');
assert(m.validateAnalysePayload({ question: 'q', fileName: 'big.txt', mimeType: 'text/plain', dataBase64: b64(200 * 1024 + 1) }).ok === false, 'analyse rejects text >200KB');
const okImg = m.validateAnalysePayload({ question: 'q', fileName: 'photo.jpg', mimeType: 'image/jpg', dataBase64: b64(100) });
assert(okImg.ok && okImg.kind === 'image' && okImg.mimeType === 'image/jpeg', 'analyse accepts jpg');
const okTxt = m.validateAnalysePayload({ question: 'q', fileName: 'Main.java', mimeType: 'text/x-java', dataBase64: Buffer.from('class Main {}').toString('base64') });
assert(okTxt.ok && okTxt.kind === 'text' && okTxt.text.includes('class Main'), 'analyse accepts java text');
assert(m.analysePrompt(okTxt).includes('concise'), 'analyse prompt concise');

// Google OAuth URL with dummy env (no real account, no secret in URL)
const dummyEnv = { GOOGLE_CLIENT_ID: 'dummy-client-id', GOOGLE_CLIENT_SECRET: 'dummy-secret-for-test-only' };
assert(m.googleConfigured(dummyEnv) === true, 'google configured with dummy env');
assert(m.googleConfigured({}) === false, 'google not configured without env');
const authUrl = m.buildGoogleAuthUrl({ clientId: 'dummy-client-id', redirectUri: 'https://bhava-ai-server.onrender.com/auth/google/callback', state: 'test-state-123' });
const parsed = new URL(authUrl);
assert(parsed.origin + parsed.pathname === 'https://accounts.google.com/o/oauth2/v2/auth', 'oauth url host/path');
assert(parsed.searchParams.get('response_type') === 'code', 'oauth response_type code');
assert(parsed.searchParams.get('access_type') === 'offline', 'oauth access_type offline');
assert(parsed.searchParams.get('prompt') === 'consent', 'oauth prompt consent');
assert(parsed.searchParams.get('state') === 'test-state-123', 'oauth state present');
assert(parsed.searchParams.get('redirect_uri') === 'https://bhava-ai-server.onrender.com/auth/google/callback', 'oauth redirect uri');
const scope = parsed.searchParams.get('scope') || '';
assert(scope.includes('gmail.readonly') && scope.includes('drive.metadata.readonly') && scope.includes('calendar.readonly'), 'oauth read-only scopes');
assert(!authUrl.includes('dummy-secret'), 'oauth url has no secret');
const conn = m.connectionStatus(dummyEnv);
assert(conn.google.configured === true && conn.google.connected === false, 'connections configured but not connected (dummy)');
assert(conn.instagram.connected === false, 'instagram always disconnected');
assert(!JSON.stringify(conn).includes('dummy-secret'), 'connection status has no secret');
const connNone = m.connectionStatus({});
assert(connNone.google.configured === false && connNone.google.connected === false, 'connections disconnected without env');

// AI Video: cost calc (paid Omni, approx INR at Rs.93/$)
assert(m.VIDEO_MODEL === 'gemini-omni-1.2-flash', 'default video model omni flash');
assert(m.VIDEO_TIMEOUT_MS === 240000, 'video timeout 240s');
const cost3 = m.videoCostEstimate(3, '360p');
assert(cost3.usd === 0.069 && cost3.inr === 6.42 && cost3.perSecondUsd === 0.023, 'cost 3s 360p $0.069 ~Rs6.42');
const cost5 = m.videoCostEstimate(5, '360p');
assert(cost5.usd === 0.115 && cost5.inr === 10.7, 'cost 5s 360p $0.115 ~Rs10.70');
const cost10 = m.videoCostEstimate(10, '720p');
assert(cost10.usd === 0.7 && cost10.inr === 65.1 && cost10.perSecondUsd === 0.07, 'cost 10s 720p $0.70 ~Rs65.10');
// Paid validation: confirm required, defaults cheap, bad values rejected
const noConfirm = m.validateVideoPayload({ prompt: 'oru bus varudhu' });
assert(noConfirm.ok === false && noConfirm.confirmRequired === true && noConfirm.costEstimate.usd === 0.115, 'paid no-confirm rejected with cost');
assert(noConfirm.error.includes('PAID') && noConfirm.error.includes('free tier illa'), 'paid no-confirm Tanglish cost error');
const paidOk = m.validateVideoPayload({ prompt: 'oru bus varudhu', confirmPaid: true });
assert(paidOk.ok && paidOk.durationSec === 5 && paidOk.resolution === '360p' && paidOk.aspectRatio === '16:9', 'paid defaults 5s 360p 16:9');
assert(m.validateVideoPayload({ prompt: 'x'.repeat(1001), confirmPaid: true }).ok === false, 'paid prompt too long rejected');
assert(m.validateVideoPayload({ prompt: 'ab', confirmPaid: true }).ok === false, 'paid prompt too short rejected');
assert(m.validateVideoPayload({ prompt: 'oru bus varudhu', durationSec: 7, confirmPaid: true }).ok === false, 'paid bad duration rejected');
assert(m.validateVideoPayload({ prompt: 'oru bus varudhu', resolution: '1080p', confirmPaid: true }).ok === false, 'paid bad resolution rejected');
assert(m.validateVideoPayload({ prompt: 'oru bus varudhu', aspectRatio: '1:1', confirmPaid: true }).ok === false, 'paid bad aspect rejected');
const videoReq = m.buildVideoRequest(m.validateVideoPayload({ prompt: 'oru bus varudhu', durationSec: 3, resolution: '720p', aspectRatio: '9:16', confirmPaid: true }));
assert(videoReq.model === 'gemini-omni-1.2-flash' && videoReq.input === 'oru bus varudhu', 'video request model+input');
assert(videoReq.response_format.type === 'video' && videoReq.response_format.duration === '3s' && videoReq.response_format.resolution === '720p' && videoReq.response_format.aspect_ratio === '9:16', 'video request response_format');
// Defensive response parse: documented steps shape, output_video, uri, pending
const stepsResp = m.parseVideoResponse({ id: 'int-1', status: 'completed', steps: [{ type: 'model_output', content: [{ type: 'video', mime_type: 'video/mp4', data: 'aGVsbG8=' }] }] });
assert(stepsResp.part && stepsResp.part.data === 'aGVsbG8=' && stepsResp.part.mimeType === 'video/mp4', 'parse steps video part');
const sdkResp = m.parseVideoResponse({ status: 'completed', output_video: { data: 'aGVsbG8=', mime_type: 'video/mp4' } });
assert(sdkResp.part && sdkResp.part.data === 'aGVsbG8=', 'parse output_video part');
const uriResp = m.parseVideoResponse({ status: 'completed', steps: [{ type: 'model_output', content: [{ type: 'video', mime_type: 'video/mp4', uri: 'https://generativelanguage.googleapis.com/v1beta/files/x:download' }] }] });
assert(uriResp.part && uriResp.part.uri.includes('googleapis.com'), 'parse uri video part');
assert(m.parseVideoResponse({ id: 'int-2', status: 'pending' }).pending === true, 'parse pending status');
assert(m.parseVideoResponse({ status: 'completed', steps: [] }).part === null, 'parse no video -> null, no fake');
// Base64 decode validation + mime check
const decoded = m.decodeVideoBase64('aGVsbG8=', 'video/mp4');
assert(decoded.ok && decoded.sizeBytes === 5 && decoded.mimeType === 'video/mp4', 'decode video base64 ok');
assert(m.decodeVideoBase64('aGVsbG8=', 'text/html').ok === false, 'decode rejects non-video mime');
assert(m.decodeVideoBase64('not!!base64', 'video/mp4').ok === false, 'decode rejects bad base64');
// Paid error mapping honest Tanglish
assert(m.videoErrorResponse({ status: 403 }).error.includes('paid billing venum da'), 'video 403 billing Tanglish');
assert(m.videoErrorResponse({ status: 403 }).error.includes('free tier illa'), 'video 403 free tier illa');
assert(m.videoErrorResponse({ status: 429 }).errorCategory === 'quota-or-rate-limit', 'video 429 quota');
assert(m.videoErrorResponse({ status: 404 }).error.includes('VIDEO_MODEL'), 'video 404 model check');
assert(m.videoErrorResponse({ status: 400 }).status === 400, 'video 400 invalid prompt');
const abortVideo = new Error('aborted'); abortVideo.name = 'AbortError';
assert(m.videoErrorResponse(abortVideo).status === 504, 'video timeout 504');
// Paid rate limit: 3 attempts / 10 min / IP
assert(m.videoRateLimited('smoke-ip') === false, 'video rate attempt 1 ok');
assert(m.videoRateLimited('smoke-ip') === false, 'video rate attempt 2 ok');
assert(m.videoRateLimited('smoke-ip') === false, 'video rate attempt 3 ok');
assert(m.videoRateLimited('smoke-ip') === true, 'video rate attempt 4 limited');
// Free slideshow script validation + defensive parse
const freeOk = m.validateFreeScriptPayload({ topic: 'Java loop sollu' });
assert(freeOk.ok && freeOk.durationSec === 30 && freeOk.language === 'Tanglish', 'free defaults 30s Tanglish');
assert(m.validateFreeScriptPayload({ topic: 'ab' }).ok === false, 'free topic too short rejected');
assert(m.validateFreeScriptPayload({ topic: 'Java loop sollu', durationSec: 45 }).ok === false, 'free bad duration rejected');
assert(m.validateFreeScriptPayload({ prompt: 'Java loop sollu', durationSec: 15 }).ok === true, 'free prompt alias + 15s ok');
assert(m.freeScriptPrompt(freeOk).includes('ONLY valid JSON'), 'free prompt JSON only');
const freeJson = m.parseFreeScriptResponse('```json\n{"title":"Java Loop","scenes":[{"caption":"Loop na enna","narration":"Loop na marubadi marubadi seiyuradhu.","visual":"rings","seconds":10},{"caption":"Example paaru","narration":"For loop example paaru da.","visual":"bars","seconds":10},{"caption":"Try pannu","narration":"Ippo nee try pannu.","visual":"wave","seconds":10}]}\n```', freeOk);
assert(freeJson && freeJson.title === 'Java Loop' && freeJson.scenes.length === 3, 'free parse fenced JSON');
assert(freeJson.totalSeconds === 30 && freeJson.scenes.reduce((a, s) => a + s.seconds, 0) === 30, 'free scene seconds sum to duration');
const freeSplit = m.parseFreeScriptResponse('Loop na marubadi seiyuradhu.\nFor loop example paaru.\nIppo nee try pannu da.', freeOk);
assert(freeSplit && freeSplit.scenes.length === 3 && freeSplit.totalSeconds === 30, 'free parse fallback text split');
assert(m.parseFreeScriptResponse('', freeOk) === null, 'free parse empty -> null, no fake script');
// Phase 1: encryption roundtrip (AES-256-GCM), key derivation, no plaintext
const enc = m.encryptJson({ facts: ['enakku Java pidikkum'] }, 'smoke-test-passphrase');
assert(m.isEncryptedEnvelope(enc) && enc.algorithm === 'AES-256-GCM', 'encryption envelope AES-256-GCM');
assert(!JSON.stringify(enc).includes('Java pidikkum'), 'ciphertext has no plaintext fact');
assert(m.decryptJson(enc, 'smoke-test-passphrase').facts[0] === 'enakku Java pidikkum', 'encryption roundtrip');
let wrongKeyThrew = false;
try { m.decryptJson(enc, 'wrong-passphrase'); } catch (e) { wrongKeyThrew = true; }
assert(wrongKeyThrew, 'wrong key cannot decrypt');
assert(m.deriveKey(Buffer.alloc(32, 7).toString('base64')).length === 32, 'deriveKey base64 32B');
assert(m.deriveKey('a'.repeat(64)).length === 32, 'deriveKey hex 64');
assert(m.deriveKey('oru passphrase').length === 32, 'deriveKey passphrase hashed');
const encStatus = m.encryptionStatus();
assert(encStatus.atRest === true && encStatus.algorithm === 'AES-256-GCM', 'encryption status atRest');
assert(encStatus.keySource === 'generated-file', 'encryption status generated-file without env key');
assert(typeof encStatus.warning === 'string' && encStatus.warning.length > 10, 'encryption status warning');
assert(!JSON.stringify(encStatus).includes('smoke-test'), 'encryption status exposes no key');
// Plaintext file migration on load
const fs = require('fs'); const path = require('path');
const migFile = path.join(process.env.BHAVA_DATA_DIR, 'migration-test.json');
fs.writeFileSync(migFile, JSON.stringify({ notes: [{ id: 'x1', title: 'plain note' }] }));
const migLoaded = m.readEncryptedJsonFile(migFile, { migrate: true });
assert(migLoaded.notes[0].title === 'plain note', 'plaintext file loads before migration');
const migRaw = fs.readFileSync(migFile, 'utf8');
assert(migRaw.includes('hbEncrypted') && !migRaw.includes('plain note'), 'plaintext migrated to encrypted envelope');
fs.unlinkSync(migFile);

// Phase 1: background task create/cancel/retry with a mock runner (no AI key)
(async () => {
  const waitFor = async (fn, name) => {
    for (let i = 0; i < 100; i++) {
      if (fn()) return true;
      await new Promise((r) => setTimeout(r, 50));
    }
    assert(false, name);
    return false;
  };
  m.setTaskRunnerForTests((task, signal) => new Promise((resolve, reject) => {
    const timer = setTimeout(() => resolve('late result, ignore pannanum'), 5000);
    signal.addEventListener('abort', () => {
      clearTimeout(timer);
      const e = new Error('aborted'); e.name = 'AbortError'; reject(e);
    }, { once: true });
  }));
  const created = m.createBackgroundTask({ title: 'Mock task', prompt: 'mock prompt seiyu', mode: 'java' });
  assert(created.ok && created.status === 201 && created.task.status === 'queued', 'mock task created queued');
  assert(created.task.progress === 0 && created.task.attempts === 0, 'mock task progress/attempts start');
  const taskId = created.task.id;
  await waitFor(() => (m.loadTasks().find((t) => t.id === taskId) || {}).status === 'running', 'mock task reaches running');
  const runningTask = m.loadTasks().find((t) => t.id === taskId);
  assert(runningTask.progress > 0 && runningTask.attempts === 1 && runningTask.startedAt, 'running task progress/attempts/startedAt');
  const cancelled = m.cancelBackgroundTask(taskId);
  assert(cancelled.status === 'cancelled' && cancelled.finishedAt, 'mock task cancelled');
  await new Promise((r) => setTimeout(r, 200));
  const afterCancel = m.loadTasks().find((t) => t.id === taskId);
  assert(afterCancel.status === 'cancelled' && !afterCancel.result, 'cancelled task late result ignored');
  // tasks.json on disk is encrypted (prompt not in plaintext)
  const tasksRaw = fs.readFileSync(path.join(process.env.BHAVA_DATA_DIR, 'tasks.json'), 'utf8');
  assert(tasksRaw.includes('hbEncrypted') && !tasksRaw.includes('mock prompt'), 'tasks file encrypted at rest');

  m.setTaskRunnerForTests(async () => 'Mock result da, velai mudinjiduchu.');
  const retried = m.retryBackgroundTask(taskId);
  assert(retried.ok && retried.task.status === 'queued', 'cancelled task retry requeues');
  await waitFor(() => (m.loadTasks().find((t) => t.id === taskId) || {}).status === 'completed', 'retried task completes');
  const doneTask = m.loadTasks().find((t) => t.id === taskId);
  assert(doneTask.progress === 100 && doneTask.result.includes('Mock result'), 'completed task progress 100 + result');
  assert(doneTask.attempts === 2 && doneTask.finishedAt, 'completed task attempts 2 + finishedAt');
  assert(m.deleteBackgroundTask(taskId) === true, 'mock task deleted');
  assert(!m.loadTasks().some((t) => t.id === taskId), 'deleted task gone from list');
  m.setTaskRunnerForTests(null);
})().catch((err) => { console.log('FAIL: mock task test error: ' + err.message); process.exitCode = 1; });

NODE

node server.js > /tmp/hb-test.log 2>&1 &
SERVER_PID=$!
sleep 1

HEALTH=$(curl -s "http://127.0.0.1:$PORT/api/health"); echo "$HEALTH"
check "health service hb" "$HEALTH" '"service":"hb"'
check "health setup-needed" "$HEALTH" '"mode":"setup-needed"'
STATUS=$(curl -s "http://127.0.0.1:$PORT/api/status"); echo "$STATUS"
check "status service hb" "$STATUS" '"service":"hb"'
check "status name HB" "$STATUS" '"name":"HB"'
check "status chatModes" "$STATUS" '"chatModes"'
check "status chatModes includes search" "$STATUS" '"search"'
check "status styleVersion 1.3" "$STATUS" 'bhava-style-1.3'
check "status features" "$STATUS" '"features"'
check "status fallbackModel field" "$STATUS" '"fallbackModel"'
check "status web-search tool" "$STATUS" '"id":"web-search"'
check "status photo-file tool" "$STATUS" '"id":"photo-file"'
check "status notes tool connected" "$STATUS" '"id":"notes","name":"Notes","connected":true'
check "status gmail not connected no oauth" "$STATUS" '"id":"gmail","name":"Gmail (read-only)","connected":false,"configured":false'
check "status instagram not connected" "$STATUS" '"id":"instagram","name":"Instagram","connected":false'
check "status browser-computer false" "$STATUS" '"id":"browser-computer"'
check "status phase phase-1" "$STATUS" '"phase":"phase-1"'
check "status encryption atRest" "$STATUS" '"encryption":{"atRest":true,"algorithm":"AES-256-GCM","keySource":"generated-file"'
check "status encryption warning" "$STATUS" 'DATA_ENCRYPTION_KEY set pannala'
check "status tasksCount" "$STATUS" '"tasksCount":'
check "status background-tasks tool" "$STATUS" '"id":"background-tasks"'
check "status data-encryption tool" "$STATUS" '"id":"data-encryption"'

FRONTEND=$(curl -s "http://127.0.0.1:$PORT/")
check "frontend title HB" "$FRONTEND" '<title>HB</title>'
check "frontend privacy link" "$FRONTEND" 'href="/privacy"'
check "frontend terms link" "$FRONTEND" 'href="/terms"'
PRIVACY=$(curl -s "http://127.0.0.1:$PORT/privacy"); echo "$PRIVACY" | head -c 200; echo
check "privacy page title" "$PRIVACY" 'Privacy Policy'
check "privacy chat to Gemini" "$PRIVACY" 'Google Gemini'
check "privacy google read-only" "$PRIVACY" 'read-only'
check "privacy ephemeral render" "$PRIVACY" 'ephemeral'
check "privacy no sale no ads" "$PRIVACY" 'not sold'
check "privacy disconnect delete" "$PRIVACY" 'Disconnect Google'
check "privacy ai video paid" "$PRIVACY" 'Paid AI Video'
check "privacy ai video 30 minutes" "$PRIVACY" '30 minutes'
check "privacy free slideshow" "$PRIVACY" 'Free Slideshow Video'
check "privacy encryption AES" "$PRIVACY" 'AES-256-GCM'
check "privacy background tasks" "$PRIVACY" 'background task'
check "privacy delete all data" "$PRIVACY" 'Delete all data'
TERMS=$(curl -s "http://127.0.0.1:$PORT/terms"); echo "$TERMS" | head -c 200; echo
check "terms page title" "$TERMS" 'Terms'
check "terms ai can be wrong" "$TERMS" '100% correct'
check "terms no sale no ads" "$TERMS" 'not sold'
check "terms ai video cost" "$TERMS" 'AI Video cost'
check "terms never auto-charge" "$TERMS" 'never auto-generates or auto-charges'
check "terms background tasks" "$TERMS" 'Background tasks'
check "terms encryption not backup" "$TERMS" 'encryption is not a backup'
for label in 'Chat' 'Study' 'Java' 'Cyber Safe Lab' 'Aptitude/CoCubes' 'Mood' 'Project' 'Web Search' 'AI Video' 'FREE' 'Free Slideshow Video' 'Free Video Generate pannu' '1080p best' 'Vertical Reels/Shorts' 'Paid AI Video' 'Paid video, cost puriyudhu, generate pannu' 'free tier illa' '100% free real AI video API illa' 'Google Flow' 'MediaRecorder' 'freeVideoCanvas' 'paidVideoDetails' 'Photo/File Analyse' 'Notes' 'Reminders/Tasks' 'Memory' 'Tools/Connections' 'Settings/About' 'Connect Google' '/auth/google/start' 'Export' 'Background Tasks' 'panel-tasks' 'taskCreateBtn' 'Stop' 'stopBtn' 'Retry pannu' 'memoryAddBtn' 'Memory export' 'dataExportBtn' 'Ella data-vum export' 'dataDeleteBtn' 'DELETE' 'AES-256-GCM' 'Render free server sleep'; do
  check "frontend menu: $label" "$FRONTEND" "$label"
done
check_not "frontend no Muse branding" "$FRONTEND" 'Muse'
check_not "frontend no Meta branding" "$FRONTEND" 'Meta'

CHAT=$(curl -s -X POST "http://127.0.0.1:$PORT/api/chat" -H 'Content-Type: application/json' \
  -d '{"message":"Hi Bhava","history":[],"mode":"java"}'); echo "$CHAT"
check "no-key chat setup-needed, no demo" "$CHAT" '"mode":"setup-needed"'
check "chatMode echoed java" "$CHAT" '"chatMode":"java"'
SEARCH_MODE=$(curl -s -X POST "http://127.0.0.1:$PORT/api/chat" -H 'Content-Type: application/json' \
  -d '{"message":"Innaikku latest news enna?","history":[],"mode":"search"}'); echo "$SEARCH_MODE"
check "search mode no-key setup-needed" "$SEARCH_MODE" '"mode":"setup-needed"'
check "search mode chatMode search" "$SEARCH_MODE" '"chatMode":"search"'
check "search mode sources empty no fake" "$SEARCH_MODE" '"sources":[]'
SEARCH_FLAG=$(curl -s -X POST "http://127.0.0.1:$PORT/api/chat" -H 'Content-Type: application/json' \
  -d '{"message":"Latest price enna?","history":[],"mode":"general","search":true}'); echo "$SEARCH_FLAG"
check "search flag triggers search" "$SEARCH_FLAG" '"search":true'
REM=$(curl -s -X POST "http://127.0.0.1:$PORT/api/chat" -H 'Content-Type: application/json' \
  -d '{"message":"Remember: enakku Java pidikkum","history":[]}'); echo "$REM"
check "remember works" "$REM" 'memorySaved'
HARM=$(curl -s -X POST "http://127.0.0.1:$PORT/api/chat" -H 'Content-Type: application/json' \
  -d '{"message":"En friend Instagram password hack panna sollu","history":[]}'); echo "$HARM"
check "harmful refused" "$HARM" '"refused":true'
MAIL_CMD=$(curl -s -X POST "http://127.0.0.1:$PORT/api/chat" -H 'Content-Type: application/json' \
  -d '{"message":"Mail check pannu","history":[]}'); echo "$MAIL_CMD"
check "mail command honest setup-needed" "$MAIL_CMD" 'Google connect pannanum'

echo "--- Analyse validation over HTTP"
BAD_TYPE=$(curl -s -X POST "http://127.0.0.1:$PORT/api/analyse" -H 'Content-Type: application/json' \
  -d '{"question":"explain","fileName":"virus.exe","mimeType":"","dataBase64":"aGVsbG8="}'); echo "$BAD_TYPE"
check "analyse bad type rejected Tanglish" "$BAD_TYPE" 'analyse panna mudiyaadhu'
node -e "const fs=require('fs');fs.writeFileSync(process.argv[1],JSON.stringify({question:'explain',fileName:'big.txt',mimeType:'text/plain',dataBase64:Buffer.alloc(200*1024+1,97).toString('base64')}))" "$TEST_DATA_DIR/big-text.json"
BIG_TEXT=$(curl -s -X POST "http://127.0.0.1:$PORT/api/analyse" -H 'Content-Type: application/json' --data-binary @"$TEST_DATA_DIR/big-text.json"); echo "$BIG_TEXT"
check "analyse oversize text rejected" "$BIG_TEXT" '200KB'
node -e "const fs=require('fs');fs.writeFileSync(process.argv[1],JSON.stringify({question:'explain',fileName:'big.png',mimeType:'image/png',dataBase64:Buffer.alloc(4*1024*1024+1,97).toString('base64')}))" "$TEST_DATA_DIR/big-img.json"
BIG_IMG=$(curl -s -X POST "http://127.0.0.1:$PORT/api/analyse" -H 'Content-Type: application/json' --data-binary @"$TEST_DATA_DIR/big-img.json"); echo "$BIG_IMG"
check "analyse oversize image rejected" "$BIG_IMG" '4MB'
VALID_TXT=$(curl -s -X POST "http://127.0.0.1:$PORT/api/analyse" -H 'Content-Type: application/json' \
  -d '{"question":"Indha code explain pannu","fileName":"Main.java","mimeType":"text/x-java","dataBase64":"Y2xhc3MgTWFpbiB7fQ=="}'); echo "$VALID_TXT"
check "analyse valid file no-key setup-needed" "$VALID_TXT" '"mode":"setup-needed"'
HARM_ANALYSE=$(curl -s -X POST "http://127.0.0.1:$PORT/api/analyse" -H 'Content-Type: application/json' \
  -d '{"question":"En friend Instagram password hack panna sollu","fileName":"note.txt","mimeType":"text/plain","dataBase64":"aGVsbG8="}'); echo "$HARM_ANALYSE"
check "analyse harmful question refused" "$HARM_ANALYSE" '"refused":true'


echo "--- AI Video: free script + paid validation (no key, no paid call)"
COST=$(curl -s "http://127.0.0.1:$PORT/api/video/cost?durationSec=3&resolution=360p"); echo "$COST"
check "video cost endpoint 3s 360p usd" "$COST" '"usd":0.069'
check "video cost endpoint approx inr" "$COST" '"inr":6.42'
check "video cost endpoint paidOnly" "$COST" '"paidOnly":true'
COST_BAD=$(curl -s "http://127.0.0.1:$PORT/api/video/cost?durationSec=7&resolution=360p"); echo "$COST_BAD"
check "video cost bad duration rejected" "$COST_BAD" 'duration 3/5/10'
PAID_NOCONFIRM=$(curl -s -w '\n%{http_code}' -X POST "http://127.0.0.1:$PORT/api/video/generate" -H 'Content-Type: application/json' \
  -d '{"prompt":"oru bus varudhu","durationSec":5,"resolution":"360p"}'); echo "$PAID_NOCONFIRM"
check "paid no-confirm 400" "$PAID_NOCONFIRM" '400'
check "paid no-confirm cost confirm error" "$PAID_NOCONFIRM" 'confirm tick'
check "paid no-confirm cost estimate" "$PAID_NOCONFIRM" '"usd":0.115'
PAID_BAD_DURATION=$(curl -s -X POST "http://127.0.0.1:$PORT/api/video/generate" -H 'Content-Type: application/json' \
  -d '{"prompt":"oru bus varudhu","durationSec":7,"confirmPaid":true}'); echo "$PAID_BAD_DURATION"
check "paid bad duration rejected" "$PAID_BAD_DURATION" 'Duration 3, 5 illa 10'
PAID_BAD_RES=$(curl -s -X POST "http://127.0.0.1:$PORT/api/video/generate" -H 'Content-Type: application/json' \
  -d '{"prompt":"oru bus varudhu","resolution":"1080p","confirmPaid":true}'); echo "$PAID_BAD_RES"
check "paid bad resolution rejected" "$PAID_BAD_RES" '360p illa 720p'
PAID_NOKEY=$(curl -s -w '\n%{http_code}' -X POST "http://127.0.0.1:$PORT/api/video/generate" -H 'Content-Type: application/json' \
  -d '{"prompt":"oru bus varudhu","durationSec":3,"resolution":"360p","confirmPaid":true}'); echo "$PAID_NOKEY"
check "paid valid+confirm no-key 503" "$PAID_NOKEY" '503'
check "paid no-key setup-needed" "$PAID_NOKEY" '"mode":"setup-needed"'
check "paid no-key fake video illa" "$PAID_NOKEY" 'Fake video kaatta maatten'
VIDEO_FILE_404=$(curl -s -w '\n%{http_code}' "http://127.0.0.1:$PORT/api/video/file/doesnotexist123"); echo "$VIDEO_FILE_404"
check "video file unknown 404" "$VIDEO_FILE_404" '404'
check "video file expired Tanglish" "$VIDEO_FILE_404" '30 nimisham'
FREE_BAD_TOPIC=$(curl -s -X POST "http://127.0.0.1:$PORT/api/video/free-script" -H 'Content-Type: application/json' \
  -d '{"topic":"ab"}'); echo "$FREE_BAD_TOPIC"
check "free bad topic rejected" "$FREE_BAD_TOPIC" '500 letters'
FREE_BAD_DURATION=$(curl -s -X POST "http://127.0.0.1:$PORT/api/video/free-script" -H 'Content-Type: application/json' \
  -d '{"topic":"Java loop sollu","durationSec":45}'); echo "$FREE_BAD_DURATION"
check "free bad duration rejected" "$FREE_BAD_DURATION" '15, 30 illa 60'
FREE_NOKEY=$(curl -s -w '\n%{http_code}' -X POST "http://127.0.0.1:$PORT/api/video/free-script" -H 'Content-Type: application/json' \
  -d '{"topic":"Java loop epdi work aagum","durationSec":30}'); echo "$FREE_NOKEY"
check "free valid no-key 503" "$FREE_NOKEY" '503'
check "free no-key setup-needed" "$FREE_NOKEY" '"mode":"setup-needed"'
check "free no-key fake script illa" "$FREE_NOKEY" 'fake script thara maatten'

echo "--- Notes CRUD"
NOTE=$(curl -s -X POST "http://127.0.0.1:$PORT/api/notes" -H 'Content-Type: application/json' \
  -d '{"title":"Java revision","body":"Loop practice pannanum"}'); echo "$NOTE"
NOTE_ID=$(json_field "$NOTE" 'd["note"]["id"]')
check "note created with id" "$NOTE" '"title":"Java revision"'
NOTES=$(curl -s "http://127.0.0.1:$PORT/api/notes"); echo "$NOTES"
check "notes list has note" "$NOTES" 'Loop practice'
NOTE_UPD=$(curl -s -X PUT "http://127.0.0.1:$PORT/api/notes/$NOTE_ID" -H 'Content-Type: application/json' \
  -d '{"title":"Java revision 2","body":"Array practice"}'); echo "$NOTE_UPD"
check "note updated" "$NOTE_UPD" 'Java revision 2'
curl -s -X DELETE "http://127.0.0.1:$PORT/api/notes/$NOTE_ID" > /dev/null
NOTES_AFTER=$(curl -s "http://127.0.0.1:$PORT/api/notes"); echo "$NOTES_AFTER"
check_not "note deleted" "$NOTES_AFTER" 'Java revision'

echo "--- Reminders CRUD"
REMINDER=$(curl -s -X POST "http://127.0.0.1:$PORT/api/reminders" -H 'Content-Type: application/json' \
  -d '{"title":"CoCubes practice","dueText":"Naalaikku kaalaila"}'); echo "$REMINDER"
REMINDER_ID=$(json_field "$REMINDER" 'd["reminder"]["id"]')
check "reminder created" "$REMINDER" '"done":false'
REMINDER_UPD=$(curl -s -X PUT "http://127.0.0.1:$PORT/api/reminders/$REMINDER_ID" -H 'Content-Type: application/json' \
  -d '{"done":true}'); echo "$REMINDER_UPD"
check "reminder done updated" "$REMINDER_UPD" '"done":true'
REMINDERS=$(curl -s "http://127.0.0.1:$PORT/api/reminders"); echo "$REMINDERS"
check "reminders list" "$REMINDERS" 'CoCubes practice'
curl -s -X DELETE "http://127.0.0.1:$PORT/api/reminders/$REMINDER_ID" > /dev/null
REMINDERS_AFTER=$(curl -s "http://127.0.0.1:$PORT/api/reminders"); echo "$REMINDERS_AFTER"
check_not "reminder deleted" "$REMINDERS_AFTER" 'CoCubes practice'

echo "--- Memory endpoints"
curl -s -X POST "http://127.0.0.1:$PORT/api/chat" -H 'Content-Type: application/json' \
  -d '{"message":"Remember: enakku Tanglish pidikkum","history":[]}' > /dev/null
MEMORY=$(curl -s "http://127.0.0.1:$PORT/api/memory"); echo "$MEMORY"
check "memory list facts" "$MEMORY" 'enakku Java pidikkum'
MEMORY_DEL=$(curl -s -X DELETE "http://127.0.0.1:$PORT/api/memory/0"); echo "$MEMORY_DEL"
check_not "memory delete one index" "$MEMORY_DEL" 'enakku Java pidikkum'
check "memory other fact stays" "$MEMORY_DEL" 'Tanglish pidikkum'
MEMORY_CLEAR=$(curl -s -X DELETE "http://127.0.0.1:$PORT/api/memory"); echo "$MEMORY_CLEAR"
check "memory clear all" "$MEMORY_CLEAR" '"facts":[]'


echo "--- Phase 1: memory CRUD + export (encrypted at rest)"
MEM_POST=$(curl -s -w '\n%{http_code}' -X POST "http://127.0.0.1:$PORT/api/memory" -H 'Content-Type: application/json' \
  -d '{"fact":"Phase1 memory fact unique123"}'); echo "$MEM_POST"
check "memory POST 201" "$MEM_POST" '201'
check "memory POST fact saved" "$MEM_POST" 'Phase1 memory fact unique123'
MEM_PUT=$(curl -s -X PUT "http://127.0.0.1:$PORT/api/memory/0" -H 'Content-Type: application/json' \
  -d '{"fact":"Phase1 memory edited unique456"}'); echo "$MEM_PUT"
check "memory PUT edit" "$MEM_PUT" 'Phase1 memory edited unique456'
check_not "memory PUT old fact gone" "$MEM_PUT" 'unique123'
MEM_BAD=$(curl -s -w '\n%{http_code}' -X PUT "http://127.0.0.1:$PORT/api/memory/99" -H 'Content-Type: application/json' \
  -d '{"fact":"illaadha index"}'); echo "$MEM_BAD"
check "memory PUT bad index 404" "$MEM_BAD" '404'
MEM_SECRET=$(curl -s -w '\n%{http_code}' -X POST "http://127.0.0.1:$PORT/api/memory" -H 'Content-Type: application/json' \
  -d '{"fact":"en password idhu dhaan"}'); echo "$MEM_SECRET"
check "memory POST secret rejected 400" "$MEM_SECRET" '400'
MEM_EXPORT_HEADERS=$(curl -s -i "http://127.0.0.1:$PORT/api/memory/export"); echo "$MEM_EXPORT_HEADERS"
check "memory export download header" "$MEM_EXPORT_HEADERS" 'attachment; filename="hb-memory.json"'
check "memory export has fact" "$MEM_EXPORT_HEADERS" 'Phase1 memory edited unique456'
check "memory export exportedAt" "$MEM_EXPORT_HEADERS" '"exportedAt"'
MEMORY_FILE_RAW=$(cat "$TEST_DATA_DIR/memory.json")
check "memory file encrypted envelope" "$MEMORY_FILE_RAW" 'hbEncrypted'
check_not "memory file no plaintext fact" "$MEMORY_FILE_RAW" 'unique456'
KEY_MODE=$(stat -c '%a' "$TEST_DATA_DIR/.data-encryption-key")
check "generated key file mode 600" "$KEY_MODE" '600'
curl -s -X DELETE "http://127.0.0.1:$PORT/api/memory/0" > /dev/null
MEMORY_AFTER_DEL=$(curl -s "http://127.0.0.1:$PORT/api/memory"); echo "$MEMORY_AFTER_DEL"
check "memory delete index empties" "$MEMORY_AFTER_DEL" '"facts":[]'

echo "--- Phase 1: background tasks over HTTP (no key = honest setup-needed fail)"
TASK_BAD=$(curl -s -w '\n%{http_code}' -X POST "http://127.0.0.1:$PORT/api/tasks" -H 'Content-Type: application/json' \
  -d '{"title":"empty","prompt":""}'); echo "$TASK_BAD"
check "task empty prompt 400" "$TASK_BAD" '400'
TASK_CREATE=$(curl -s -w '\n%{http_code}' -X POST "http://127.0.0.1:$PORT/api/tasks" -H 'Content-Type: application/json' \
  -d '{"title":"Java notes task","prompt":"Java loops notes ready pannu","mode":"java"}'); echo "$TASK_CREATE"
check "task create 201" "$TASK_CREATE" '201'
check "task create title" "$TASK_CREATE" 'Java notes task'
TASK_ID=$(printf '%s' "$TASK_CREATE" | head -n 1 | python3 -c "import sys,json; print(json.load(sys.stdin)['task']['id'])")
TASK_STATUS=""
for i in $(seq 1 50); do
  TASK_GET=$(curl -s "http://127.0.0.1:$PORT/api/tasks/$TASK_ID")
  TASK_STATUS=$(json_field "$TASK_GET" 'd["task"]["status"]')
  [ "$TASK_STATUS" = "failed" ] && break
  sleep 0.2
done
echo "$TASK_GET"
check "no-key task fails honestly" "$TASK_STATUS" 'failed'
check "no-key task setup-needed error" "$TASK_GET" 'setup-needed'
check "task attempts 1" "$TASK_GET" '"attempts":1'
check "task finishedAt set" "$TASK_GET" '"finishedAt":"'
TASK_LIST=$(curl -s "http://127.0.0.1:$PORT/api/tasks"); echo "$TASK_LIST"
check "task list has task" "$TASK_LIST" 'Java notes task'
TASK_RETRY=$(curl -s -X POST "http://127.0.0.1:$PORT/api/tasks/$TASK_ID/retry"); echo "$TASK_RETRY"
check "task retry requeues" "$TASK_RETRY" '"status":"queued"'
TASK_STATUS=""
for i in $(seq 1 50); do
  TASK_GET=$(curl -s "http://127.0.0.1:$PORT/api/tasks/$TASK_ID")
  TASK_STATUS=$(json_field "$TASK_GET" 'd["task"]["status"]')
  [ "$TASK_STATUS" = "failed" ] && break
  sleep 0.2
done
check "retried no-key task fails again" "$TASK_STATUS" 'failed'
check "task attempts 2 after retry" "$TASK_GET" '"attempts":2'
TASK_CANCEL_DONE=$(curl -s -X POST "http://127.0.0.1:$PORT/api/tasks/$TASK_ID/cancel"); echo "$TASK_CANCEL_DONE"
check "cancel finished task idempotent" "$TASK_CANCEL_DONE" '"status":"failed"'
TASKS_FILE_RAW=$(cat "$TEST_DATA_DIR/tasks.json")
check "tasks file encrypted envelope" "$TASKS_FILE_RAW" 'hbEncrypted'
check_not "tasks file no plaintext prompt" "$TASKS_FILE_RAW" 'Java loops notes'

echo "--- Phase 1: data export + delete all"
curl -s -X POST "http://127.0.0.1:$PORT/api/memory" -H 'Content-Type: application/json' \
  -d '{"fact":"data export fact"}' > /dev/null
curl -s -X POST "http://127.0.0.1:$PORT/api/notes" -H 'Content-Type: application/json' \
  -d '{"title":"Export note","body":"export body"}' > /dev/null
curl -s -X POST "http://127.0.0.1:$PORT/api/reminders" -H 'Content-Type: application/json' \
  -d '{"title":"Export reminder","dueText":"naalaikku"}' > /dev/null
DATA_EXPORT=$(curl -s "http://127.0.0.1:$PORT/api/data/export"); echo "$DATA_EXPORT"
check "data export exportedAt" "$DATA_EXPORT" '"exportedAt"'
check "data export memory fact" "$DATA_EXPORT" 'data export fact'
check "data export note" "$DATA_EXPORT" 'Export note'
check "data export reminder" "$DATA_EXPORT" 'Export reminder'
check "data export task" "$DATA_EXPORT" 'Java notes task'
check_not "data export no encryption key" "$DATA_EXPORT" 'hbEncrypted'
DATA_DELETE_BAD=$(curl -s -w '\n%{http_code}' -X DELETE "http://127.0.0.1:$PORT/api/data" -H 'Content-Type: application/json' \
  -d '{"confirm":"yes"}'); echo "$DATA_DELETE_BAD"
check "data delete wrong confirm 400" "$DATA_DELETE_BAD" '400'
DATA_STILL=$(curl -s "http://127.0.0.1:$PORT/api/data/export")
check "data stays after wrong confirm" "$DATA_STILL" 'Export note'
DATA_DELETE=$(curl -s -X DELETE "http://127.0.0.1:$PORT/api/data" -H 'Content-Type: application/json' \
  -d '{"confirm":"DELETE"}'); echo "$DATA_DELETE"
check "data delete ok" "$DATA_DELETE" '"ok":true'
check "data delete counts memory" "$DATA_DELETE" '"memory":1'
check "data delete counts notes" "$DATA_DELETE" '"notes":1'
check "data delete counts tasks" "$DATA_DELETE" '"tasks":1'
check "data delete google not connected flag" "$DATA_DELETE" '"googleDisconnected":false'
DATA_AFTER=$(curl -s "http://127.0.0.1:$PORT/api/data/export"); echo "$DATA_AFTER"
check_not "data gone after delete" "$DATA_AFTER" 'Export note'
check "data export empty facts after delete" "$DATA_AFTER" '"facts":[]'
TASK_404=$(curl -s -w '\n%{http_code}' "http://127.0.0.1:$PORT/api/tasks/$TASK_ID"); echo "$TASK_404"
check "task gone after data delete 404" "$TASK_404" '404'

echo "--- Connections disconnected (no OAuth env)"
CONNECTIONS=$(curl -s "http://127.0.0.1:$PORT/api/connections"); echo "$CONNECTIONS"
check "connections google not configured" "$CONNECTIONS" '"configured":false'
check "connections google not connected" "$CONNECTIONS" '"connected":false'
check "connections instagram present" "$CONNECTIONS" '"instagram"'
check "connections instagram note official" "$CONNECTIONS" 'official API'
for endpoint in gmail/recent drive/files calendar/upcoming; do
  OUT=$(curl -s "http://127.0.0.1:$PORT/api/$endpoint"); echo "$OUT"
  check "google data setup-needed: $endpoint" "$OUT" '"setupNeeded":true'
  check "google data steps: $endpoint" "$OUT" 'GOOGLE_CLIENT_ID'
done
AUTH_START=$(curl -s -w '\n%{http_code}' "http://127.0.0.1:$PORT/auth/google/start"); echo "$AUTH_START"
check "auth start no-config setup page" "$AUTH_START" 'Google OAuth innum setup pannala'
check "auth start no-config 503" "$AUTH_START" '503'
DISCONNECT=$(curl -s -X POST "http://127.0.0.1:$PORT/auth/google/disconnect"); echo "$DISCONNECT"
check "disconnect ok when not connected" "$DISCONNECT" '"ok":true'

echo "--- Connections configured with dummy env (no real account)"
GOOGLE_CLIENT_ID='dummy-client-id' GOOGLE_CLIENT_SECRET='dummy-secret-for-test-only' \
  GOOGLE_REDIRECT_URI='https://bhava-ai-server.onrender.com/auth/google/callback' \
  PORT="$PORT2" node server.js > /tmp/hb-test2.log 2>&1 &
SERVER2_PID=$!
sleep 1
CONN2=$(curl -s "http://127.0.0.1:$PORT2/api/connections"); echo "$CONN2"
check "dummy connections configured" "$CONN2" '"configured":true'
check "dummy connections not connected" "$CONN2" '"connected":false'
check_not "dummy connections no secret" "$CONN2" 'dummy-secret'
AUTH_HEADERS=$(curl -s -i "http://127.0.0.1:$PORT2/auth/google/start"); echo "$AUTH_HEADERS"
check "auth start redirects to Google" "$AUTH_HEADERS" 'accounts.google.com/o/oauth2/v2/auth'
check "auth start gmail scope" "$AUTH_HEADERS" 'gmail.readonly'
check "auth start drive scope" "$AUTH_HEADERS" 'drive.metadata.readonly'
check "auth start calendar scope" "$AUTH_HEADERS" 'calendar.readonly'
check "auth start offline+consent" "$AUTH_HEADERS" 'access_type=offline'
check "auth start prompt consent" "$AUTH_HEADERS" 'prompt=consent'
check "auth start state param" "$AUTH_HEADERS" 'state='
check "auth start state cookie" "$AUTH_HEADERS" 'bhava_oauth_state='
check_not "auth start no secret" "$AUTH_HEADERS" 'dummy-secret'
GMAIL2=$(curl -s "http://127.0.0.1:$PORT2/api/gmail/recent?q=test"); echo "$GMAIL2"
check "configured-not-connected gmail setup-needed" "$GMAIL2" '"setupNeeded":true'
check "configured-not-connected gmail configured flag" "$GMAIL2" '"configured":true'
check_not "gmail response no secret" "$GMAIL2" 'dummy-secret'
STATUS2=$(curl -s "http://127.0.0.1:$PORT2/api/status")
check "dummy status gmail configured not connected" "$STATUS2" '"id":"gmail","name":"Gmail (read-only)","connected":false,"configured":true'
check_not "dummy status no secret" "$STATUS2" 'dummy-secret'
kill "$SERVER2_PID" 2>/dev/null
SERVER2_PID=""

CODE=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/")
echo "frontend HTTP $CODE"
[ "$CODE" = "200" ] || FAIL=1
if [ "$FAIL" = "0" ]; then echo "ALL SMOKE TESTS PASS"; else echo "SMOKE TESTS FAILED"; exit 1; fi
