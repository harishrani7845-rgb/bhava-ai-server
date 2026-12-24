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
- `GET/POST /api/notes`, `PUT/DELETE /api/notes/:id` — notes CRUD
- `GET/POST /api/reminders`, `PUT/DELETE /api/reminders/:id` — reminders/tasks CRUD
- `GET /api/memory`, `DELETE /api/memory` (ellame clear), `DELETE /api/memory/:index` (onnu delete)
- `GET /api/connections` — Google/Instagram connect status (token/secret varadhu)
- `GET /auth/google/start`, `GET /auth/google/callback`, `POST /auth/google/disconnect` — Google OAuth
- `GET /api/gmail/recent?q=`, `GET /api/drive/files?q=`, `GET /api/calendar/upcoming` — connect aanadhum mattum, read-only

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
Web Search, Photo/File Analyse, Notes, Reminders/Tasks, Memory, Tools/Connections, Settings/About.
Mobile-la ☰ menu tap panna sidebar varum.

- **Web Search**: Gemini Google Search grounding. Answer-oda real `sources` list varum.
  Search/grounding fail aana honest Tanglish error dhaan, fake search answer varadhu.
  OpenAI-compatible mode-la web search illa, adhayum clear-a sollum.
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
- Oru nimishathukku 30 message limit irukku (spam/bill control).
- Key log-la print aagadhu.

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
