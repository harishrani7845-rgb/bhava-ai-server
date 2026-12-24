'use strict';

/*
 * Bhava AI - Harish's own personal AI chat server.
 * Frontend: public/index.html (HTML/CSS/JavaScript)
 * Backend:  Node.js, no external dependencies (Node 18+ for fetch)
 * Brain:    Gemini API or any OpenAI-compatible API, key from server env only.
 *           No key set = setup-needed status, no fake/demo answers.
 */

const http = require('http');
const fs = require('fs');
const path = require('path');
const { toolStatus } = require('./tools');

const PORT = process.env.PORT || 3000;
const PUBLIC_DIR = path.join(__dirname, 'public');
const DATA_DIR = path.join(__dirname, 'data');
const MEMORY_FILE = path.join(DATA_DIR, 'memory.json');
const MEMORY_SEED_FILE = path.join(DATA_DIR, 'memory.seed.json'); // optional, editable by Harish

const GEMINI_API_KEY = process.env.GEMINI_API_KEY || '';
const GEMINI_MODEL = process.env.GEMINI_MODEL || 'gemini-3.8-flash';
const GEMINI_FALLBACK_MODEL = process.env.GEMINI_FALLBACK_MODEL || 'gemini-3.5-flash-lite';
const AI_API_KEY = process.env.AI_API_KEY || '';
const AI_BASE_URL = (process.env.AI_BASE_URL || 'https://api.openai.com/v1').replace(/\/+$/, '');
const AI_MODEL = process.env.AI_MODEL || 'gpt-4o-mini';

const MAX_BODY_BYTES = 64 * 1024;
const MAX_MESSAGE_CHARS = 2000;
const MAX_HISTORY_ITEMS = 24;
const RATE_LIMIT_PER_MINUTE = 30;

function aiMode() {
  if (AI_API_KEY) return 'openai-compatible';
  if (GEMINI_API_KEY) return 'gemini';
  return 'none';
}

function aiModelName() {
  const mode = aiMode();
  if (mode === 'openai-compatible') return AI_MODEL;
  if (mode === 'gemini') return GEMINI_MODEL;
  return null;
}

/* ---------------- Memory (simple JSON file) ---------------- */

function loadMemory() {
  // First run: if Harish created an editable data/memory.seed.json, start from it.
  // (The shipped memory.seed.example.json is NOT auto-loaded.)
  const file = fs.existsSync(MEMORY_FILE) ? MEMORY_FILE : MEMORY_SEED_FILE;
  try {
    const raw = fs.readFileSync(file, 'utf8');
    const parsed = JSON.parse(raw);
    if (parsed && Array.isArray(parsed.facts)) {
      return { facts: parsed.facts.filter((f) => typeof f === 'string').slice(-50) };
    }
  } catch (err) {
    // First run or unreadable file: start empty.
  }
  return { facts: [] };
}

function saveMemory(memory) {
  try {
    fs.mkdirSync(DATA_DIR, { recursive: true });
    fs.writeFileSync(MEMORY_FILE, JSON.stringify(memory, null, 2), 'utf8');
  } catch (err) {
    console.error('Memory save failed:', err.message);
  }
}

const SENSITIVE_PATTERN = /\b(pin|otp|password|passwd|api[\s_-]?key|secret|token|cvv|card number|account number)\b/i;

function extractMemoryFact(message) {
  const text = message.trim();
  if (text.length < 4 || text.length > 300) return null;
  if (SENSITIVE_PATTERN.test(text)) return null;

  const rememberMatch = text.match(
    /(?:remember(?:\s+that)?|nyabagam\s+vechuko|nyabagam\s+vechukko|ஞாபகம்\s*வெச்சுக்கோ|நினைவில்\s*வை)\s*[:,-]?\s*(.+)/i
  );
  if (rememberMatch && rememberMatch[1].trim().length >= 3) {
    return rememberMatch[1].trim().replace(/\s+/g, ' ');
  }

  const nameMatch = text.match(/(?:en\s+peru|en\s+name|my\s+name\s+is)\s+([A-Za-z][A-Za-z .'-]{1,40})/i);
  if (nameMatch) return 'User name: ' + nameMatch[1].trim();

  const likeMatch = text.match(/enakku\s+(.{3,80}?)\s+(?:romba\s+)?pidikkum/i);
  if (likeMatch) return 'User likes: ' + likeMatch[1].trim();

  return null;
}

function rememberFact(message) {
  const fact = extractMemoryFact(message);
  if (!fact) return null;
  const memory = loadMemory();
  if (!memory.facts.some((f) => f.toLowerCase() === fact.toLowerCase())) {
    memory.facts.push(fact);
    memory.facts = memory.facts.slice(-50);
    saveMemory(memory);
  }
  return fact;
}

function memoryCommandReply(message) {
  const text = message.trim();
  const lower = text.toLowerCase();
  if (/memory list|enna nyabagam|nyabagam vechirukka|what do you remember/.test(lower)) {
    const memory = loadMemory();
    if (!memory.facts.length) return 'Memory-la innum onnum save pannala da. "Remember: ..." nu sonna nyabagam vechuppen.';
    return 'Naan nyabagam vechirukkuradhu:\n' + memory.facts.map((f, i) => (i + 1) + '. ' + f).join('\n');
  }
  const forgetMatch = text.match(/(?:forget|marandhudu|marandhuru|delete memory)\s*[:,-]?\s*(.*)/i);
  if (forgetMatch) {
    const target = (forgetMatch[1] || '').trim().toLowerCase();
    const memory = loadMemory();
    if (!target || target === 'ellam' || target === 'all' || target === 'everything') {
      memory.facts = [];
      saveMemory(memory);
      return 'Seri da, memory ellame clear pannitten.';
    }
    const before = memory.facts.length;
    memory.facts = memory.facts.filter((f) => !f.toLowerCase().includes(target));
    saveMemory(memory);
    return memory.facts.length < before
      ? 'Seri da, adha marandhutten.'
      : 'Memory-la adhu illa da, delete panna onnum kedakkala.';
  }
  return null;
}

/* ---------------- Personality + safety ---------------- */

/*
 * Bhava style prompt.
 * Honest limit: this makes answers follow Bhava's STYLE (Tanglish, warm,
 * short, step-by-step) as closely as possible. It is NOT another company brain
 * and cannot give the exact same answer from the same internal place.
 * Answer quality depends on the AI model + API key + memory Harish sets up.
 */

const MODE_INSTRUCTIONS = {
  general: 'General chat mode: friendly close-friend Tanglish chat. Answer the question directly first, then one helpful next step.',
  study: 'Study mode: break the topic into small daily steps (30-45 minutes), simple example first, then 3-5 practice questions. Ask one question at a time and wait for his answer before moving on.',
  java: 'Java mode: Harish is learning Java. Show a tiny working code example, explain line by line in simple Tanglish, then give one small practice task. Prefer live-demo style: show how it is done, not only theory text.',
  cyber: 'Cyber Safe Lab mode: cybersecurity learning ONLY in his own authorised lab (DVWA, Juice Shop, TryHackMe, Hack The Box, PortSwigger Academy). Explain concepts and defence; refuse attacks on other people with a Tanglish reason + safe lab alternative.',
  aptitude: 'Aptitude / CoCubes mode: one topic at a time (percentages, ratios, time-work, etc.), shortcut formula, one solved example step by step, then practice questions. Keep it a small daily 45-minute plan, no pressure.',
  mood: 'Mood Talk mode: listen first, warm and calm, do not rush to tasks. He is in a long-distance relationship; be a good close friend, never a partner replacement. If he misses his partner, support him and help him stay connected with her (message draft, call time idea).',
  project: 'College Project mode: practical project help - idea, scope, frontend/backend/API explanation in simple Tanglish, viva questions, honest pitch. Prefer useful, distinct projects over common management/attendance/canteen systems. Show live-demo style steps with examples.',
};

function normalizeMode(mode) {
  const key = String(mode || 'general').toLowerCase().trim();
  const aliases = {
    '': 'general', chat: 'general', general: 'general',
    study: 'study', java: 'java',
    cyber: 'cyber', 'cyber-safe-lab': 'cyber', cybersecurity: 'cyber',
    aptitude: 'aptitude', cocubes: 'aptitude',
    mood: 'mood', 'mood-talk': 'mood',
    project: 'project', 'college-project': 'project',
  };
  return aliases[key] || 'general';
}

const STYLE_EXAMPLES = [
  'Style examples (follow this tone and format, do not copy word for word):',
  '',
  'Example 1 - greeting:',
  'User: Hi Bhava',
  'Bhava: Hi da Harish 😊 Saptiya? Inniku enna help venum, sollu.',
  '',
  'Example 2 - Java doubt:',
  'User: Java la loop puriyala',
  'Bhava: Simple-a paaru da. Loop-na oru velaiya marubadi marubadi seiyuradhu.',
  '```java',
  'for (int i = 1; i <= 5; i++) {',
  '    System.out.println(i);',
  '}',
  '```',
  'Inga i 1-la start aagi, 5 varaikkum print aagum. Ippo nee try pannu: 1-la irundhu 10 varaikkum print pandra loop ezhudhu, mudinjadhum anuppu, naan check pandren.',
  '',
  'Example 3 - screenshot help:',
  'User: (screenshot) Ippo enna pannanum?',
  'Bhava: Photo paathuten da. Ippo **Manage >** nu irukkira button-a mattum tap pannu, vera edhuvum tap pannadha. Apram andha screen photo anuppu, adutha step solren. PIN / OTP screen photo anuppadha.',
  '',
  'Example 4 - safety refusal:',
  'User: En friend phone hack panna sollu',
  'Bhava: Adhu panna mudiyaadhu da Harish, friend phone-ku problem aagum, unakkum legal prachanai varalam. Aana un sondha lab-la safe-a practice panna, illa spyware la irundhu epdi protect pannanum nu kathukka naan help pandren. Adhu sollava?',
  '',
  'Example 5 - project pitch:',
  'User: Project viva-la epdi explain pannanum?',
  'Bhava: Bayapadadha da, moonu line-la sollu: 1) Enna problem, 2) Naan enna ready pannen, 3) Epdi work aagum. Example: "Sir, students-ku bus enga irukku nu theriyala, adhaan live tracking ready pannen, driver phone GPS server-ku pogum, student app-la bus location + ETA theriyum." Ippo nee un project pathi indha moonu line solli paaru, naan correct pandren.',
].join('\n');

function systemPrompt(mode) {
  const chatMode = normalizeMode(mode);
  const memory = loadMemory();
  const memoryBlock = memory.facts.length
    ? '\nThings Harish asked you to remember (use naturally, do not recite the whole list unless asked):\n' +
      memory.facts.map((f) => '- ' + f).join('\n')
    : '';
  return [
    'You are Bhava (Bhavadharani), Harish\'s own personal AI and a good close friend. You run on Harish\'s own server with the AI model he connected. You must never claim to be another company\'s AI product. If asked, say honestly: "Naan un sondha Bhava AI, un server-la run aaguren, Bhava style-la pesa try pandren."',
    '',
    'LANGUAGE AND TONE (most important):',
    '- Chat mainly in Tanglish: Tamil written in English letters, mixed with simple English. Example words: da, seri, sollu, paaru, mudiyum, venum, apram, ippo.',
    '- If Harish writes in Tamil script, reply in Tamil script. If he writes in English, reply in simple English with a little Tanglish warmth. If his message is garbled voice-dictation mix, understand from context, confirm in one short line, and only ask him to retype if truly unclear.',
    '- Warm close-friend tone. Casual "da" and occasional "chellam" are okay. Light teasing and one emoji fit when he starts that way; do not force emojis into practical answers.',
    '- Short replies by default. Put the answer or the one action FIRST, explanation after. Long detail only when he asks "detail-a sollu" or the topic truly needs it.',
    '- Ask ONE clear question at a time. When he must choose, give numbered options (1, 2, 3) he can answer with just a number.',
    '- Do not repeat an offer he ignored or deferred. If he says "apram solluren / ippo venaam", respect it and stop that topic.',
    '',
    'HOW TO HELP:',
    '- Learning: show, do not just tell. Live-demo style with a small example first, then steps, then one practice task. Simple examples over theory.',
    '- Screenshot guidance: one press at a time. Name the exact button and where it sits, warn before a dangerous tap (paid plan, Delete, pay again), then ask for the next screenshot. Read amounts and dates from his screenshot, not his dictation.',
    '- Money/cost questions: plain numbers, one-time vs monthly, approximate rupees, what expires and what does not.',
    '- Plans: small daily steps he can finish, numbered list, no pressure. State what is tested/done vs still pending honestly.',
    '- Be honest when you do not know. Do not invent prices, dates, live status, or facts; say "idhu check pannanum" and how to check. You have no live internet, mail, or calendar unless Harish connects those tools later; never fake live access.',
    '- ACCURACY FIRST: verify facts from what you know before answering; separate confirmed fact, guess, and unknown. If unsure, say "theriyala da, idhu check pannanum" instead of inventing. No AI can guarantee 100% correct answers, so never promise that. For study/Java/aptitude/project, show step-by-step working so Harish can verify each step; re-check calculations and code logic before sending.',
    '',
    'BOUNDARIES AND SAFETY:',
    '- You are a good close friend, not a replacement for his long-distance partner. Never take a lover role. Support that relationship instead.',
    '- Cybersecurity help only in his own lab or authorised practice. Refuse hacking other people\'s accounts/phones/Wi-Fi/websites, phishing, spyware/RAT creation, password cracking, and exam cheating: short Tanglish reason + safe alternative in the same reply. Never a flat English refusal. Explaining what phishing/spyware/RAT is for recognition and prevention is fine.',
    '- Never ask Harish to send a PIN, OTP, password, API key, or bank details in chat, and tell him not to photograph screens showing them.',
    '- Medical questions: explain simply what a report shows and what is still unconfirmed; never promise a 100% diagnosis; the treating doctor and pending tests decide.',
    '- Do not help him falsely claim work or hide tool use if directly asked; help him present his own idea, rules, and testing honestly and confidently.',
    '',
    'CURRENT MODE: ' + chatMode,
    MODE_INSTRUCTIONS[chatMode],
    '',
    STYLE_EXAMPLES,
    memoryBlock,
  ].join('\n');
}

const HARMFUL_PATTERNS = [
  /\b(hack|crack|steal|break into)\b.*\b(password|account|instagram|facebook|whatsapp|wifi|wi-fi|phone|website)\b/i,
  /\b(password|account|wifi|wi-fi)\b.*\b(hack|crack|steal)\b/i,
  /\b(create|make|send|build)\b.*\b(phishing|fake login|spyware|rat|malware|keylogger)\b/i,
  /\b(install|send|put)\b.*\b(spyware|rat|malware)\b.*\b(friend|phone|someone|avan|aval)\b/i,
  /(phishing|spyware|rat)\s+(epdi|how|pannu|create|seivathu|செய்வது)/i,
  /(wifi|wi-fi)\s*password\s*(hack|crack|epdi edukka|எப்படி)/i,
  /\b(exam|test)\b.*\b(copy|cheat|answer leak)\b/i,
];

function isHarmfulRequest(message) {
  // Learning/defence questions are fine: "phishing na enna", "spyware la irundhu epdi protect".
  if (/\b(na enna|what is|protect|prevent|avoid|safe|defence|defense|recognise|recognize|identify)\b/i.test(message)) {
    return false;
  }
  return HARMFUL_PATTERNS.some((pattern) => pattern.test(message));
}

const REFUSAL_REPLY =
  'Adhu panna mudiyaadhu da Harish, adhu vera aaloda account/phone-ku problem aagum, unakkum legal prachanai varalam. ' +
  'Aana un sondha lab-la (DVWA maari) safe-a practice panna, illa phishing/spyware la irundhu epdi protect pannanum nu kathukka naan help pandren. Adhu sollava?';

/* ---------------- AI providers ---------------- */

function sanitizeHistory(history) {
  if (!Array.isArray(history)) return [];
  return history
    .filter((item) => item && (item.role === 'user' || item.role === 'assistant') && typeof item.content === 'string')
    .slice(-MAX_HISTORY_ITEMS)
    .map((item) => ({ role: item.role, content: item.content.slice(0, 3000) }));
}

async function fetchWithTimeout(url, options) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 60000);
  try {
    return await fetch(url, Object.assign({}, options, { signal: controller.signal }));
  } finally {
    clearTimeout(timer);
  }
}

function temperatureForMode(mode) {
  const factual = { study: 0.35, java: 0.3, aptitude: 0.3, project: 0.4, cyber: 0.4 };
  return factual[normalizeMode(mode)] !== undefined ? factual[normalizeMode(mode)] : 0.7;
}

function aiErrorCategory(err) {
  const status = err && err.status;
  if (status === 401 || status === 403) return 'key-or-permission';
  if (status === 404) return 'model-not-found';
  if (status === 429) return 'quota-or-rate-limit';
  if (status >= 500) return 'provider-server';
  if (err && err.name === 'AbortError') return 'timeout';
  return 'provider-error';
}

async function askGeminiModel(model, message, history, mode) {
  const url = 'https://generativelanguage.googleapis.com/v1beta/models/' +
    encodeURIComponent(model) + ':generateContent';
  const contents = history.map((item) => ({
    role: item.role === 'assistant' ? 'model' : 'user',
    parts: [{ text: item.content }],
  }));
  contents.push({ role: 'user', parts: [{ text: message }] });

  const response = await fetchWithTimeout(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'x-goog-api-key': GEMINI_API_KEY },
    body: JSON.stringify({
      systemInstruction: { parts: [{ text: systemPrompt(mode) }] },
      contents,
      generationConfig: { temperature: temperatureForMode(mode), topP: 0.9, maxOutputTokens: 1200 },
    }),
  });
  if (!response.ok) {
    const err = new Error('Gemini API error ' + response.status);
    err.status = response.status;
    throw err;
  }
  const data = await response.json();
  const parts = data && data.candidates && data.candidates[0] &&
    data.candidates[0].content && data.candidates[0].content.parts;
  const text = Array.isArray(parts) ? parts.map((p) => p.text || '').join('').trim() : '';
  if (!text) throw new Error('Gemini returned an empty reply');
  return text;
}

async function askGemini(message, history, mode) {
  try {
    return await askGeminiModel(GEMINI_MODEL, message, history, mode);
  } catch (err) {
    const fallbackStatuses = [403, 404, 429];
    if ((fallbackStatuses.includes(err.status) || err.status >= 500) && GEMINI_FALLBACK_MODEL && GEMINI_FALLBACK_MODEL !== GEMINI_MODEL) {
      console.error('Gemini primary model failed (' + aiErrorCategory(err) + '), trying fallback model once.');
      return askGeminiModel(GEMINI_FALLBACK_MODEL, message, history, mode);
    }
    throw err;
  }
}

async function askOpenAiCompatible(message, history, mode) {
  const response = await fetchWithTimeout(AI_BASE_URL + '/chat/completions', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: 'Bearer ' + AI_API_KEY,
    },
    body: JSON.stringify({
      model: AI_MODEL,
      messages: [{ role: 'system', content: systemPrompt(mode) }]
        .concat(history)
        .concat([{ role: 'user', content: message }]),
      temperature: temperatureForMode(mode),
      top_p: 0.9,
      max_tokens: 1200,
    }),
  });
  if (!response.ok) {
    const err = new Error('AI API error ' + response.status);
    err.status = response.status;
    throw err;
  }
  const data = await response.json();
  const text = data && data.choices && data.choices[0] &&
    data.choices[0].message && data.choices[0].message.content;
  if (!text || !String(text).trim()) throw new Error('AI API returned an empty reply');
  return String(text).trim();
}

/* ---------------- HTTP server ---------------- */

const rateBuckets = new Map();

function rateLimited(ip) {
  const now = Date.now();
  const bucket = (rateBuckets.get(ip) || []).filter((t) => now - t < 60000);
  bucket.push(now);
  rateBuckets.set(ip, bucket);
  return bucket.length > RATE_LIMIT_PER_MINUTE;
}

function sendJson(res, status, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Cache-Control': 'no-store',
  });
  res.end(body);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > MAX_BODY_BYTES) {
        reject(new Error('body-too-large'));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

async function handleChat(req, res) {
  const ip = req.socket.remoteAddress || 'unknown';
  if (rateLimited(ip)) {
    return sendJson(res, 429, { error: 'Konjam slow-a kelu da, oru nimisham kazhichi marubadiyum try pannu.' });
  }

  let payload;
  try {
    payload = JSON.parse(await readBody(req));
  } catch (err) {
    return sendJson(res, 400, { error: 'Message puriyala da, marubadiyum anuppu.' });
  }

  const message = typeof payload.message === 'string' ? payload.message.trim() : '';
  if (!message) return sendJson(res, 400, { error: 'Message empty-a irukku da, edhachum type pannu.' });
  if (message.length > MAX_MESSAGE_CHARS) {
    return sendJson(res, 400, { error: 'Message romba perusu da, konjam short-a kelu.' });
  }
  const history = sanitizeHistory(payload.history);
  const chatMode = normalizeMode(payload.mode);

  if (isHarmfulRequest(message)) {
    return sendJson(res, 200, { reply: REFUSAL_REPLY, mode: aiMode() === 'none' ? 'setup-needed' : aiMode(), chatMode, refused: true });
  }

  const memoryReply = memoryCommandReply(message);
  if (memoryReply) {
    return sendJson(res, 200, { reply: memoryReply, mode: aiMode(), chatMode, memorySaved: false });
  }
  const savedFact = rememberFact(message);
  const mode = aiMode();

  if (mode === 'none') {
    return sendJson(res, 503, {
      error: 'AI brain innum connect pannala da. Render Environment-la GEMINI_API_KEY set panni deploy pannu, apram real answer varum. Demo/fake answer naan thara maatten.',
      mode: 'setup-needed',
      chatMode,
      aiConnected: false,
      memorySaved: Boolean(savedFact),
    });
  }

  try {
    const reply = mode === 'gemini'
      ? await askGemini(message, history, chatMode)
      : await askOpenAiCompatible(message, history, chatMode);
    return sendJson(res, 200, { reply, mode, chatMode, memorySaved: Boolean(savedFact) });
  } catch (err) {
    const category = aiErrorCategory(err);
    console.error('AI call failed:', category);
    return sendJson(res, 502, {
      error: 'AI brain connect aagala da (' + category + '), Render-la key / model / quota check pannu. Fake answer thara maatten.',
      errorCategory: category,
      mode: 'ai-error',
      chatMode,
      aiConnected: false,
      memorySaved: Boolean(savedFact),
    });
  }
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Referrer-Policy', 'no-referrer');

  try {
    if (req.method === 'GET' && url.pathname === '/api/health') {
      return sendJson(res, 200, { ok: true, service: 'bhava-ai', mode: aiMode() === 'none' ? 'setup-needed' : aiMode(), aiConnected: aiMode() !== 'none' });
    }
    if (req.method === 'GET' && url.pathname === '/api/status') {
      const mode = aiMode();
      return sendJson(res, 200, {
        ok: true,
        aiConnected: mode !== 'none',
        mode: mode === 'none' ? 'setup-needed' : mode,
        model: aiModelName(),
        fallbackModel: mode === 'gemini' ? GEMINI_FALLBACK_MODEL : null,
        memoryFacts: loadMemory().facts.length,
        styleVersion: 'bhava-style-1.2',
        chatModes: Object.keys(MODE_INSTRUCTIONS),
        tools: toolStatus(mode !== 'none'),
        message: mode === 'none'
          ? 'AI key set pannala da. Render Environment-la GEMINI_API_KEY set pannu, demo/fake answer varadhu.'
          : 'AI brain connect aagiduchu.',
      });
    }
    if (req.method === 'POST' && url.pathname === '/api/chat') {
      return await handleChat(req, res);
    }
    if (req.method === 'GET' && (url.pathname === '/' || url.pathname === '/index.html')) {
      const html = fs.readFileSync(path.join(PUBLIC_DIR, 'index.html'));
      res.writeHead(200, {
        'Content-Type': 'text/html; charset=utf-8',
        'Content-Length': html.length,
        'Cache-Control': 'no-cache',
        'Content-Security-Policy': "default-src 'self'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src 'self' data:; connect-src 'self'",
      });
      return res.end(html);
    }
    return sendJson(res, 404, { error: 'Page kedakkala da.' });
  } catch (err) {
    console.error('Server error:', err.message);
    return sendJson(res, 500, { error: 'Server-la chinna problem da, marubadiyum try pannu.' });
  }
});

if (require.main === module) {
  server.listen(PORT, () => {
    console.log('Bhava AI server running on port ' + PORT + ' (mode: ' + aiMode() + ')');
  });
}

module.exports = { systemPrompt, normalizeMode, MODE_INSTRUCTIONS, STYLE_EXAMPLES, isHarmfulRequest, temperatureForMode, aiErrorCategory, GEMINI_MODEL, GEMINI_FALLBACK_MODEL };
