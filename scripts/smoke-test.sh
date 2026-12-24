#!/usr/bin/env bash
# Smoke test: no AI key -> setup-needed (no demo/fake answers), Bhava style prompt, mode handling.
set -u
cd "$(dirname "$0")/.."
PORT="${TEST_PORT:-3456}"
export PORT
unset GEMINI_API_KEY AI_API_KEY
FAIL=0
check() { # name, haystack, needle
  if printf '%s' "$2" | grep -qF "$3"; then echo "PASS: $1"; else echo "FAIL: $1 (missing: $3)"; FAIL=1; fi
}

echo "--- Prompt / mode unit checks"
node <<'NODE' || FAIL=1
const m = require('./server.js');
const assert = (cond, name) => { console.log((cond ? 'PASS: ' : 'FAIL: ') + name); if (!cond) process.exitCode = 1; };
assert(m.normalizeMode('Java') === 'java', 'mode Java -> java');
assert(m.normalizeMode('cocubes') === 'aptitude', 'mode cocubes -> aptitude');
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
assert(m.GEMINI_MODEL === 'gemini-3.8-flash', 'default model gemini-3.8-flash');
assert(m.GEMINI_FALLBACK_MODEL === 'gemini-3.5-flash-lite', 'fallback model lite');
assert(m.temperatureForMode('java') <= 0.4 && m.temperatureForMode('aptitude') <= 0.4, 'factual temperature low');
assert(m.temperatureForMode('general') === 0.7 && m.temperatureForMode('mood') === 0.7, 'general temperature 0.7');
assert(m.aiErrorCategory({status:404}) === 'model-not-found', 'error category 404');
assert(m.aiErrorCategory({status:429}) === 'quota-or-rate-limit', 'error category 429');
assert(m.aiErrorCategory({status:403}) === 'key-or-permission', 'error category 403');
NODE

node server.js > /tmp/bhava-ai-test.log 2>&1 &
SERVER_PID=$!
trap 'kill $SERVER_PID 2>/dev/null' EXIT
sleep 1

HEALTH=$(curl -s "http://127.0.0.1:$PORT/api/health"); echo "$HEALTH"
check "health setup-needed" "$HEALTH" '"mode":"setup-needed"'
STATUS=$(curl -s "http://127.0.0.1:$PORT/api/status"); echo "$STATUS"
check "status chatModes" "$STATUS" '"chatModes"'
check "status styleVersion" "$STATUS" 'bhava-style-1.2'
check "status fallbackModel field" "$STATUS" '"fallbackModel"'
CHAT=$(curl -s -X POST "http://127.0.0.1:$PORT/api/chat" -H 'Content-Type: application/json' \
  -d '{"message":"Hi Bhava","history":[],"mode":"java"}'); echo "$CHAT"
check "no-key chat setup-needed, no demo" "$CHAT" '"mode":"setup-needed"'
check "chatMode echoed java" "$CHAT" '"chatMode":"java"'
REM=$(curl -s -X POST "http://127.0.0.1:$PORT/api/chat" -H 'Content-Type: application/json' \
  -d '{"message":"Remember: enakku Java pidikkum","history":[]}'); echo "$REM"
check "remember works" "$REM" 'memorySaved'
HARM=$(curl -s -X POST "http://127.0.0.1:$PORT/api/chat" -H 'Content-Type: application/json' \
  -d '{"message":"En friend Instagram password hack panna sollu","history":[]}'); echo "$HARM"
check "harmful refused" "$HARM" '"refused":true'
CODE=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/")
echo "frontend HTTP $CODE"
[ "$CODE" = "200" ] || FAIL=1
# clean memory written by test
rm -f data/memory.json
if [ "$FAIL" = "0" ]; then echo "ALL SMOKE TESTS PASS"; else echo "SMOKE TESTS FAILED"; exit 1; fi
