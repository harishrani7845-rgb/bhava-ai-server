# HB — Harish oda sondha AI server

Idhu Harish oda sondha **HB** project. Ulla pesuradhu **Bhava** (Bhavadharani), un close friend. Chat website + Node.js server ready.
AI brain connect panna API key set pannanum. **Demo/fake answer kedayaadhu.** Key set pannalana setup venum nu clear-a kaattum, real AI dhaan answer pannum.

## Enna enna irukku?

| Part | Enna use pannirukku |
|---|---|
| Frontend (chat screen) | HTML + CSS + JavaScript, mobile-first, Tanglish UI |
| Backend (server) | Node.js, vera package thevai illa (dependency-free) |
| Brain (AI model) | Gemini API **illa** OpenAI-compatible API — key server-la mattum |
| Memory | `data/memory.json` file + browser-la chat history |
| Hosting | Render (free plan) ready, `render.yaml` irukku |

## Epdi work aagum?

1. Nee chat-la message type pandra (frontend).
2. Message un server-ku pogum (`POST /api/chat`).
3. Server AI model API-ku message + pazhaya chat + memory anuppum.
4. AI reply server vazhiya chat screen-ku varum.
5. **API key app/website ulla illa**, server secret-la mattum irukkum. Adhaan safe.

API list (Android app-um idhe API dhaan use pannum):
- `GET /api/health` — server live-a nu check (`service: "hb"`)
- `GET /api/status` — AI/tools/connections status, `styleVersion: "bhava-style-1.3"`, features, chatModes (search-um)
- `POST /api/chat` — `{ "message": "...", "history": [...], "mode": "java" }` anuppina `{ "reply": "..." }` varum.
  Web search: `"mode": "search"` illa `"search": true` — reply-oda `sources: [{title, url}]` varum, sources reply keezhayum list aagum.
- `POST /api/analyse` — `{ "question": "...", "fileName": "photo.jpg", "mimeType": "image/jpeg", "dataBase64": "..." }`
- `POST /api/video/free-script` — FREE slideshow script `{ "topic": "...", "durationSec": 30, "language": "Tanglish" }` → `{ title, scenes: [{caption, narration, visual, seconds}], totalSeconds }` (Gemini text mattum, video charge illa)
- `POST /api/video/generate` — PAID Omni video `{ "prompt": "...", "durationSec": 5, "resolution": "360p", "aspectRatio": "16:9", "confirmPaid": true }` (confirm illama generate aagadhu, auto-charge kedayaadhu)
- `GET /api/video/cost?durationSec=5&resolution=360p` — paid cost approx (USD + approx INR)
- `GET /api/video/file/:id` (`?download=1` download) — paid video, server memory-la ~30 nimisham mattum
- `GET/POST /api/notes`, `PUT/DELETE /api/notes/:id` — notes CRUD
- `GET/POST /api/reminders`, `PUT/DELETE /api/reminders/:id` — reminders/tasks CRUD
- `GET/POST /api/memory`, `PUT/DELETE /api/memory/:index`, `DELETE /api/memory`, `GET /api/memory/export` — Phase 1 memory CRUD + export
- `POST/GET /api/tasks`, `GET/DELETE /api/tasks/:id`, `POST /api/tasks/:id/cancel|retry` — Phase 1 background tasks
- `GET /api/data/export`, `DELETE /api/data` (`{confirm:"DELETE"}`) — Phase 1 data export/delete
- `GET /api/connections` — Google/Instagram connect status (token/secret varadhu)
- `GET /auth/google/start`, `GET /auth/google/callback`, `POST /auth/google/disconnect` — Google OAuth
- `GET /api/gmail/recent?q=`, `GET /api/drive/files?q=`, `GET /api/calendar/upcoming` — connect aanadhum mattum, read-only

## Phase 1 — Background Tasks, Memory, Encryption, Data export/delete

Phase 1-la pudhusa vandhadhu (pazhaya features ellame apdiye irukku, HB peru/logo/CSS maarala):

- **🧵 Background Tasks**: periya AI velaiya queue-la kodu, server background-la seiyum.
  Progress bar, result, **Cancel / Retry / Delete** irukku. Oru nerathula oru task dhaan run aagum.
- **🧠 Memory**: fact **add / edit / delete / clear / JSON export** ellame Memory panel-laye.
  Chat-la `Remember: ...` pazhaya vazhiyum work aagum.
- **🔐 Encryption at rest (AES-256-GCM)**: memory, notes, reminders, background tasks,
  Google tokens ellame server file-la encrypted-a dhaan save aagum. Pazhaya plaintext file
  irundha first load-laye encrypted-a maaridum (migration).
- **⬇ Data export / 🗑 Delete all**: Settings-la ella data-vum oru JSON-a export pannalam.
  `DELETE` nu type panni confirm panna memory/notes/reminders/tasks ellame delete aagum,
  Google-um disconnect aagum.
- **Chat**: Bhava yosikirapo **⏹ Stop** button (reply-a naduvula niruthalam), fail aana
  error bubble-la **↻ Retry** button varum.

### Phase 1 API (Android app-um idhe dhaan use pannum)

- `GET /api/memory` → `{ facts }` · `POST /api/memory {fact}` → 201 `{ facts }`
- `PUT /api/memory/:index {fact}` · `DELETE /api/memory/:index` · `DELETE /api/memory` (ellame clear)
- `GET /api/memory/export` → JSON file download (`hb-memory.json`)
- `POST /api/tasks {title, prompt, mode}` → 201 `{ task }` · `GET /api/tasks` → `{ tasks }` (pudhusudhu first)
- `GET /api/tasks/:id` → `{ task }` · `POST /api/tasks/:id/cancel` · `POST /api/tasks/:id/retry` · `DELETE /api/tasks/:id`
- Task fields: `id, title, prompt, mode, status (queued|running|completed|failed|cancelled),
  progress (0-100), result, error, attempts, createdAt, updatedAt, startedAt, finishedAt`
- `GET /api/data/export` → `{ exportedAt, memory:{facts}, notes, reminders, tasks }`
- `DELETE /api/data {confirm:"DELETE"}` → delete aanadhu counts + Google disconnect status
- `GET /api/status` la `phase:"phase-1"`, `encryption:{atRest, algorithm, keySource, warning}`, `tasksCount` varum.

### DATA_ENCRYPTION_KEY setup (neeeye pannanum, mukkiyam)

> ⚠️ **Indha key-a yaarkittayum solladha, chat-layum anuppadha, GitHub-layum podadha.**
> Key-a marandha illa maathina, pazhaya encrypted data padikka mudiyaadhu.

1. Un laptop-la random key generate pannu: `openssl rand -base64 32`
   (base64 32 bytes, illa 64-char hex, illa neelamana passphrase — moonume work aagum,
   aana random key dhaan best).
2. Render → `bhava-ai-server` service → **Environment** → `DATA_ENCRYPTION_KEY` add panni
   andha value-a neeeye podu. Save + deploy pannu.
3. Key set pannalana server oru **generated key file** (`data/.data-encryption-key`, 0600)
   vechu encrypt pannum — aana Render free disk **ephemeral**, restart aana key-um data-vum
   pogalam. Adhaan Render-la env key set pandradhu mukkiyam. `GET /api/status` la
   `encryption.keySource` paatha theriyum (`env` illa `generated-file`).

### Render free honest limits (tasks + data)

- Render free server **sleep** aagum (idle-na). Sleep apo background task **pause** aagum,
  yaarachum page open panni server wake aanadhum dhaan continue aagum. Adhaan task
  "background"-naalum server thoongina velai nikkum — idhu free plan limit.
- Storage **ephemeral**: restart/redeploy aana memory/notes/reminders/tasks/Google connect
  reset aagalam. Encryption idha thadukkaadhu; adhu file-a padikira vera aal kitta irundhu
  mattum dhaan kaapaathum. Mukkiyamana data-ku **Settings → export** backup vechuko.
- Server restart apo `running`-la irundha task **oru thadava marubadiyum queue** aagum
  (requeue once). Marubadiyum interrupt aana `failed` nu kaattum, nee **Retry** tap pannalam.
- Permanent storage venumna later database (eg Postgres) + paid/always-on hosting venum;
  Phase 1-la adhu illa.

### Phase 1 demo epdi try pandradhu

1. **Memory**: Menu → 🧠 Memory → fact add pannu (eg `Enakku Java pidikkum`) → Edit panni
   maathu → ⬇ Memory export download pannu → chat-la `Memory list kaattu` nu kelu.
2. **Background Task**: Menu → 🧵 Background Tasks → prompt kodu
   (eg `Java loops full notes example-oda ready pannu`, mode Java) → Start pannu →
   progress paaru, vera panel poitu vandhalum result inga irukkum.
   Run aagumpo **Cancel** try pannu, apram **Retry** tap panna marubadiyum run aagum.
   AI key illana task honest-a `setup-needed` nu fail aagum, fake result varadhu.
3. **Chat Stop/Retry**: chat-la kelvi kelu, Bhava yosikirapo **⏹ Stop** tap pannu →
   error bubble-la **↻ Retry** varum.
4. **Data**: Settings → ⬇ Ella data-vum export (JSON download aagum) →
   delete try panna first export backup edu, apram `DELETE` type panni delete pannu,
   counts kaattum.

### Model choice: Gemini API vs open-weight GPU (cost / quality note)

HB ippo **Gemini API** use pannudhu. Reason simple:

- **Cost**: Gemini free quota-la start pannalam, use panna alavukku dhaan quota/bill.
  Open-weight model-a (eg Llama/Qwen) sondhama run panna **GPU server rent** venum —
  Render free-la GPU kedayaadhu, GPU machine vaadaga maasam periya selavu, use pannalanaalum
  bill varum. College project / personal use-ku adhu waste.
- **Quality**: Tanglish chat, Java/study explanation, Web Search grounding (sources-oda),
  photo analyse — idhellam Gemini API-la ready-a kedakkum. Chinna open-weight model
  CPU-la slow-um, Tanglish/search/photo quality kammi-yum irukkum.
- **Speed/maintenance**: API-na server sleep-la irundhu wake aanadhum reply varum;
  sondha GPU-na model load/cold-start, updates, security ellame neeeye paakanum.
- **Trade-off honest-a**: chat/task prompt Google Gemini-ku pogum (Privacy page paaru),
  quota mudinja reply nikkum. Data full-a un server-laye irukkanum-na later open-weight
  option paakkalam, aana cost + quality-la ippo Gemini dhaan correct choice.
  Venumna `AI_API_KEY` vechu OpenAI-compatible provider-um maathalam (web search/photo
  analyse Gemini-la dhaan varum).

## Local-la run pandradhu (un laptop-la)

Node.js 18 illa adhukku mela venum.

```bash
cd bhava-ai-server
npm start
```

Apram browser-la `http://localhost:3000` open pannu. Key set pannalana setup venum nu kaattum, fake answer varadhu.

Real AI local-la test panna, key-a terminal-la mattum set pannu (code-la ezhudhadha):

```bash
GEMINI_API_KEY=un_key_ingaye npm start
```

Test panna: `npm test` (key illama setup-needed status varudha, memory/refusal work aagudha nu check pannum).

## GitHub-la upload pandradhu

1. GitHub-la puthu repository create pannu, peru `bhava-ai-server`.
2. Indha folder files ellam upload pannu. **`.env` file-um `data/memory.json`-um upload pannadha** (`.gitignore` adha block pannum).
3. Key endha file-layum irukka koodadhu. `.env.example`-la placeholder mattum dhaan irukku.

## Render-la live pandradhu (mukkiyam)

1. [render.com](https://render.com) la GitHub vechu login pannu.
2. **New → Web Service** → un `bhava-ai-server` repo select pannu.
3. Settings: Runtime **Node**, Build Command `npm install`, Start Command `npm start`, Plan **Free**.
4. **Deploy** pannu. Konja nerathula unakku oru link varum, eg `https://bhava-ai-server.onrender.com`.
5. Link open panna chat screen varum. First time free server sleep-la irundha open aaga ~50 seconds aagalam, adhu normal.

### AI brain connect pandradhu (key set pandradhu)

> ⚠️ **API key-a yaarkittayum solladha, chat-layum anuppadha.** Neeeye Render-la mattum podu.

1. Google AI Studio-la Gemini API key create pannu (free quota irukkum).
2. Render dashboard → un `bhava-ai-server` service → left menu **Environment**.
3. **Add variable**: Key `GEMINI_API_KEY`, Value un key. Save pannu.
4. Venumna `GEMINI_MODEL` variable-um add pannalam (default `gemini-3.8-flash`, fallback `gemini-3.5-flash-lite`).
5. **Save, rebuild, and deploy** pannu.
6. Deploy mudinjadhum chat page refresh pannu. Mela **"✅ Real AI mode"** nu vandha brain connect aagiduchu.
7. Innum setup venum nu kaatina, key correct-a, model peru correct-a, deploy mudinjidha nu check pannu.

OpenAI-compatible API use panna virumbina, `GEMINI_API_KEY` ku badhila `AI_API_KEY`, `AI_BASE_URL`, `AI_MODEL` set pannu.

## Cost / free quota warning

- Render free plan: amount illa, aana server sleep aagum, first open slow.
- Gemini free quota: oru limit varaikkum free, adhigam use panna quota mudiyum illa bill varalam. Google AI Studio-la usage check pannitu iru.
- Key leak aana vera aal use panni unakku bill varalam. Adhaan key-a server secret-la mattum veikanum, GitHub-la poda koodadhu.

## Memory epdi work aagum?

- Chat history un browser-la save aagum (localStorage). Clear chat button-la delete pannalam.
- "Remember: ..." illa "Nyabagam vechuko ..." nu sonna, andha vishayam server `data/memory.json`-la save aagi, adutha answer-la Bhava use pannuva.
- **PIN, OTP, password, API key, bank details memory-la save aagadhu, nee sollavum koodadhu.**
- Limitation: Render free server restart aana `data/memory.json` reset aagalam. Permanent memory venumna apram database (eg Postgres) connect pannanum.

## Tools status (honest-a)

Menu-la ellame irukku: Chat, Study, Java, Cyber Safe Lab, Aptitude/CoCubes, Mood, Project,
Web Search, AI Video (FREE badge), Photo/File Analyse, Notes, Reminders/Tasks, Background Tasks, Memory, Tools/Connections, Settings/About.
Mobile-la ☰ menu tap panna sidebar varum.

- **Web Search**: Gemini Google Search grounding. Answer-oda real `sources` list varum.
  Search/grounding fail aana honest Tanglish error dhaan, fake search answer varadhu.
  OpenAI-compatible mode-la web search illa, adhayum clear-a sollum.
- **AI Video — Free Slideshow (default, FREE badge)**: topic → Gemini text scene script → browser-laye best quality animated slideshow render
  (1080p 1920×1080 default / vertical 1080×1920 Reels-Shorts / 720p faster, gradient scenes, particles, Ken Burns zoom/pan,
  fade/slide transitions, periya captions word highlight-oda, HB title/end card, progress bar) → WebM download (MediaRecorder,
  8–12 Mbps). TTS narration preview optional (voice WebM-la record aagaama irukkalam). MediaRecorder support illana scenes +
  script .txt download varum. **Idhu animated slideshow dhaan, real AI motion video illa. Video charge illa, Gemini text quota mattum.**
- **AI Video — Paid Omni (optional, collapsed section)**: real AI motion video, **paid billing venum, free tier illa**.
  Confirm tick + button tap pannina mattum dhaan generate aagum, **auto-charge/auto-generate kedayaadhu** (keezha cost/setup).
- **Photo/File Analyse**: photo jpg/png/webp (4MB-kulla) Gemini multimodal-la paakkum;
  text/code file (.txt .md .java .py .js .html .css .json .csv, 200KB-kulla) padichi explain pannum.
  Vera type / periya file reject aagum. File permanent-a save aagadhu.
- **Notes / Reminders / Memory**: server `data/notes.json`, `data/reminders.json`, `data/memory.json`.
  ⚠️ **Render free storage ephemeral** — restart/redeploy aana reset aagalam. Permanent database later.
- **Gmail / Drive / Calendar**: un Google OAuth permission kudutha mattum read-only work aagum (keezha guide).
- **Instagram**: indha version-la connect aagadhu (keezha reason).
- **Browser/computer actions**: illa.
`GET /api/status` la endha tool connect aagirukku, endhadhu illa nu honest list varum. Fake connect kaatala.

Web chat-layum Mic (voice input), Voice toggle (reply padikkum), Copy/Share, Export chat download,
mode chips irukku. Memory commands: `Remember: ...`, `Memory list kaattu`, `Forget ellam`.
Google connect aanadhum chat-la `Mail check pannu`, `Drive files kaattu`, `Calendar kaattu` nu ketta
recent list solluva; connect pannalana setup venum nu honest-a solluva, fake data varadhu.

## Safety

- Vera aal account/phone/Wi-Fi hack pandradhu, phishing, spyware maari kelvi ketta Bhava refuse panni safe vazhi solluva.
- Oru nimishathukku 30 message limit irukku (spam/bill control). Paid video-ku innum strict: 10 nimishathukku 3 paid attempt mattum (accidental bill guard).
- Key log-la print aagadhu.

## AI Video — Free default, Paid Omni optional

**Free mode dhaan default-um perusum (FREE badge).** Paid section collapsed-a keezha dhaan irukkum.
Honest unmai: **100% free real AI video API illa.** Free mode animated slideshow video, best quality render.
Real AI motion video (Omni) paid dhaan. Google Flow-la free credits irundha anga real AI video try pannalam external-a.

### Free Slideshow Video (charge illa)

1. Menu → **🎬 AI Video** → topic ezhudhu, duration (15/30/60s), quality select pannu:
   **1080p best (1920×1080, default)** / **Vertical (1080×1920, Reels/Shorts)** / **720p faster (1280×720)**, language Tanglish default.
2. **Free Video Generate pannu** tap pannu. Cost confirm thevai illa, charge kedayaadhu.
3. Server Gemini text model (`gemini-3.8-flash`, fallback `gemini-3.5-flash-lite`) vechu scene script ready pannum
   (normal Gemini text quota mattum). Apram un browser-laye canvas render nadakkum: shifting gradients, shapes/particles,
   Ken Burns zoom/pan, fade/slide transitions, periya captions word highlight-oda, HB title card + end card, progress bar.
4. Render real-time-la nadakkum (title/end card serthu duration + ~5s), page close pannadha. Mudinjadhum preview + **WebM download**
   (30fps, 8–12 Mbps). TTS narration preview optional — voice WebM-la record aagaama irukkalam, captions dhaan video-la varum.
5. Browser-la MediaRecorder support illana (sila Safari), scenes list + preview + script `.txt` download varum; Chrome-la WebM varum.

### Paid AI Video (Gemini Omni) — cost + billing setup

Real AI motion video venumna mattum idhu. **Paid only, free tier kedayaadhu.**

Approx cost (₹93/$ approx, Google bill dhaan final):

| Duration | 360p ($0.023/sec) | 720p ($0.07/sec) |
|---|---|---|
| 3s | $0.069 (~₹6.42) | $0.21 (~₹19.53) |
| 5s | $0.115 (~₹10.70) | $0.35 (~₹32.55) |
| 10s | $0.23 (~₹21.39) | $0.70 (~₹65.10) |

**Billing setup (neeeye pannanum, oru time):**

1. Google AI Studio / Google Cloud-la, un `GEMINI_API_KEY` irukkira **adhe project**-ku billing enable pannu (paid Tier 1).
   Vera project-la billing on panna indha key-ku video varadhu.
2. Google Cloud Billing-la **spend cap / budget alert** set pannu (eg chinna amount-la alert), bill surprise varaama irukka.
3. Render Environment-la venumna `VIDEO_MODEL` set pannalam (default `gemini-omni-1.2-flash`). Key-a chat-la anuppadha.
4. First test: **3s + 360p** mattum try pannu (~$0.07 / ~₹7 approx). Work aanadhum dhaan periya duration/720p.
5. HB-la Paid section open panni prompt ezhudhu, cost paathu, **"Paid video, cost puriyudhu, generate pannu"** tick panni,
   button tap pannu. Confirm + tap illama generate aagadhu, auto-charge kedayaadhu. Oru attempt mudinjadhum tick automatic-a
   off aagidum, adutha video-ku marubadiyum confirm pannanum.
6. Video ready aaga 1–3 nimisham aagalam, page close pannadha. Ready aanadhum **ippove download pannidu** —
   video server memory-la ~30 nimisham dhaan irukkum, apram delete aagidum (server restart aanalum pogum).
7. Error vandha (billing/quota/model/timeout) honest Tanglish error varum, fake video varadhu. Timeout/fail aanalum
   Google charge pannirukka chance irukku, marubadiyum try panna munnadi billing usage check pannu.
   Paid limit: 10 nimishathukku 3 paid attempt mattum (accidental bill guard).


## Adutha step: APK

Website live aanadhum, adhe chat-a Android app-a maathalam:

1. Simple vazhi: phone browser-la website open panni **Add to Home Screen** — app maari icon varum.
2. Real APK venumna: Android Studio-la WebView app create panni, un Render link load panna veikanum. Driver GPS maari native feature thevai illana WebView podhum.
3. Play Store publish panna Play Console developer account venum (one-time US$25).

## Problem vandha?

| Problem | Check panna vendiyadhu |
|---|---|
| Setup venum nu varudhu | Render Environment-la `GEMINI_API_KEY` set panniya, deploy mudinjidha |
| "AI brain connect aagala" reply | Key correct-a, model peru correct-a, free quota mudinjidha |
| Page open aaga romba time | Free server sleep, 1 minute wait panni refresh pannu |
| Memory marandhuduchu | Server restart aagirukkalam, permanent database adutha step |

— Harish

## Bhava style upgrade (v1.1) — answer epdi Bhava maari varum?

Server-la detailed **Bhava style prompt** add pannirukku:
- Tanglish, warm close-friend tone, short reply, answer/action first
- Oru time-ku oru question, choice-na numbered options (1, 2, 3)
- Learning-na live-demo style: chinna example first, apram steps, apram practice
- Screenshot help-na oru button at a time, dangerous tap warning
- Safety refusal Tanglish-la reason + safe alternative-oda
- Few-shot style examples (greeting, Java doubt, screenshot help, safety refusal, project pitch)
- Mode instructions: `general`, `study`, `java`, `cyber`, `aptitude`, `mood`, `project`
  App/web chip tap panna andha mode server-ku pogum (`POST /api/chat` la `"mode": "java"`).
- Pazhaya chat 24 message varaikkum model-ku pogum, memory facts answer-la use aagum.
- Model settings: factual modes (study/Java/aptitude/project/cyber) temperature 0.3-0.4, general/mood 0.7, topP 0.9, max tokens 1200.
- Best model upgrade: default `gemini-3.8-flash`; model/quota error (403/404/429) vandha oru time `gemini-3.5-flash-lite` fallback try pannum, apramum fail-na honest Tanglish error + error category varum, fake answer varadhu.
- Accuracy: fact check panni, theriyala-na theriyala nu sollanum, step-by-step working kaattanum nu prompt-la irukku. **Endha AI-yum 100% correct answer guarantee panna mudiyaadhu** — adhaan verify panna steps-um varum.

### Honest unmai — same style, same brain illa

- Indha upgrade **Bhava pesura style-a** mudinja alavukku close-a follow pannum.
- Aana idhu **vera company brain illa**, adhe internal place-la irundhu answer varadhu. Adha copy panna mudiyaadhu, fake-a sollavum koodadhu.
- **Exact adhe answer varum-nu guarantee illa.** Answer quality nee connect pandra AI model, API key, memory facts poruthu maarum. Periya nalla model connect panna answer innum Bhava maariye nalla varum.
- Demo/fake answer innum kedayaadhu. Key illana setup-needed dhaan varum.

### Memory seed (editable)

`data/memory.seed.example.json` la example facts irukku (Tanglish preference, Java, CSE, cyber lab, CoCubes, live-demo learning).
Use panna: adha copy panni `data/memory.seed.json` nu rename panni, unakku venumna edit pannu.
First run-la `memory.json` illana seed-la irundhu start aagum. `memory.seed.json` gitignore-la irukku, GitHub-ku pogadhu.
PIN/OTP/password/API key/bank details seed-layum poda koodadhu.

## Publish pandradhu — net-la live (exact steps)

App display peru **HB**. Ulla personality Bhava (Bhavadharani). Harish peru app name illa, owner/author mattum.
Vera company branding, logo, copyrighted asset edhuvum app/server-la illa. Icon sondha "B" design.
Package peru `com.harish.bhavaai` — adhu phone-la theriyura peru illa, Android ID mattum.

1. **GitHub repo create pannu** (neeeye pannanum, app create panna mudiyaadhu):
   - https://github.com/new?name=bhava-ai-server&visibility=public open pannu
   - Repository name exact: `bhava-ai-server`, Public select pannu
   - "Add a README" tick pannadha, **Create repository** tap pannu
   - Apram GitHub App settings-la indha repo-va select pannu (Select repositories)
   - Chat-la "repo ready" nu sollu, server code push panna help varum. `.env`, key, `data/memory.json` push aagadhu.
2. **Render-la deploy pannu:**
   - https://render.com/deploy?repo=https://github.com/harishrani7845-rgb/bhava-ai-server open pannu
   - GitHub vechu login, Blueprint `render.yaml` select aagum, **Deploy Blueprint** tap pannu
   - Illana manual: New → Web Service → `bhava-ai-server` repo → Node, Build `npm install`, Start `npm start`, Free plan
3. **AI key set pannu:** Render → `bhava-ai-server` → Environment → `GEMINI_API_KEY` = un key → Save, rebuild, and deploy.
   ⚠️ Key-a chat-la anuppadha, GitHub-la podadha, app-layum podadha.
4. **Live test:** Render link open pannu → "✅ Real AI mode" varanum → "Hi Bhava" anuppu → Tanglish reply varanum.
5. **APK connect:** HB app → Settings → Render link paste → Save → "✅ real AI mode" varanum → Java chip tap panni question kelu.

Free Render sleep aagum, first open ~50 seconds aagalam. Adhu normal.

## HB upgrade (v1.3) — menu, search, analyse, notes, reminders, account connect

App display peru **HB**, ulla pesuradhu Bhava dhaan. Style version `bhava-style-1.3`.
Model apdiye: default `gemini-3.8-flash`, fallback `gemini-3.5-flash-lite`. Demo/fake answer innum kedayaadhu.

### Google account connect (Gmail + Drive + Calendar, read-only)

Idhu official OAuth 2.0 vazhi dhaan. Password kekka maatta, nee Google page-la dhaan permission koduppa.
Permission read-only mattum: `gmail.readonly`, `drive.metadata.readonly`, `calendar.readonly`.
Mail anuppa/delete panna mudiyaadhu, Drive file content edukka mudiyaadhu (peru/type/date mattum).

**Neeeye panna vendiya setup (oru time):**

1. [Google Cloud Console](https://console.cloud.google.com/) la sondha project create pannu.
2. **APIs & Services → Library** la **Gmail API**, **Google Drive API**, **Google Calendar API** enable pannu.
3. **OAuth consent screen** ready pannu (app peru HB). **Test users** la un sondha email add pannu —
   nee mattum use panna idhu podhum. Later ellarukkum public-a kodukka sensitive-scope
   verification review venum, adhu apram paakkalam.
4. **Credentials → Create credentials → OAuth client ID → Web application** select pannu.
   Authorized redirect URI exact-a idhu podu (oru letter kooda maarina work aagadhu):
   `https://bhava-ai-server.onrender.com/auth/google/callback`
5. Client ID + Client Secret varum. **Secret-a chat-la anuppadha, GitHub-la podadha.**
   Render → `bhava-ai-server` service → **Environment** la neeeye podu:
   - `GOOGLE_CLIENT_ID` = un client ID
   - `GOOGLE_CLIENT_SECRET` = un client secret
   - `GOOGLE_REDIRECT_URI` = `https://bhava-ai-server.onrender.com/auth/google/callback`
6. **Save, rebuild, and deploy** pannu. Deploy mudinjadhum HB open panni
   **Menu → Tools/Connections → Connect Google** tap pannu, un Google account-la permission kodu.
7. Thirumba HB-ku varum, Gmail/Drive/Calendar card-la "✅ Connect aagiduchu" varanum.
   Apram "Recent mail paaru" button illa chat-la `Mail check pannu` nu kelu.

**Disconnect:** Tools/Connections-la **Disconnect pannu** tap pannu. Server token delete aagum,
Google grant-um revoke panna try pannum. Venumna Google account settings → third-party access-layum remove pannalam.

**Token enga irukkum?** Server-la mattum `data/google-tokens.json` (gitignored, GitHub-ku pogadhu,
app/website-ku token varadhu, log-layum print aagadhu). ⚠️ Render free storage ephemeral,
restart/redeploy aana token pogalam, marubadiyum Connect Google tap panna podhum.
Public/multi-user aakkuradhukku munnadi token file encryption + permanent database add pannanum.

Setup pannalana / connect pannalana, mail/drive/calendar ketta setup steps-oda honest Tanglish
error dhaan varum. **Fake mail/file/event eppovum varadhu.**

### Instagram — honest limit

Indha version-la Instagram connect aagadhu, connect button-um illa.
Personal account oda **saved posts, DM, followers** official API-la kedayaave kedayaadhu.
Business/Creator account + official Meta app + app review irundha kooda limited
profile/media/insights dhaan mudiyum. Password vechu login pandradhu, scraping pandradhu
rendume kedayaadhu — account ban aagalam, adhu safe-um illa.
`INSTAGRAM_APP_ID` / `INSTAGRAM_APP_SECRET` Render-la set panna config irukku nu status-la
kaattum, aana `connected` eppovum `false` dhaan indha version-la.

### Test

`npm test` — key illama setup-needed, search request shape + grounding sources (mock),
upload bad-type/oversize reject, notes/reminders/memory CRUD, Google OAuth URL dummy env-la,
connections disconnected status, response-la secret illa nu ellaame check pannum. Real account connect aagadhu.
