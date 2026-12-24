'use strict';

/*
 * Tool registry for HB.
 * Honest status only. Nothing here fakes live access.
 * - Chat / notes / reminders / memory run on Harish's own server.
 * - Web search + photo/file analyse need the Gemini AI key set on the server
 *   (Google Search grounding + Gemini multimodal). With an OpenAI-compatible
 *   key they are honestly shown as not available.
 * - AI Video: FREE animated slideshow (Gemini text script + browser render)
 *   is the default. Real AI motion video (Gemini Omni) is PAID only, no
 *   free tier, approx $0.023/sec (360p) / $0.07/sec (720p), and runs only
 *   after an explicit cost confirm + button tap. Never auto-charged.
 * - Gmail / Calendar / Drive connect only through Harish's own Google
 *   OAuth (read-only) after he sets up his Google Cloud client; they show
 *   connected only when a token is really stored on the server.
 * - Instagram is never connected in this version (official API limits).
 * - Browser / computer actions are not in this server.
 * - Phase 1: background tasks (queued AI jobs), memory add/edit/export,
 *   full data export/delete, AES-256-GCM encryption at rest.
 * - Notes / reminders / memory / tasks are encrypted JSON files on the
 *   server. Render free storage is ephemeral and the server sleeps when
 *   idle: tasks pause while it sleeps, and a restart/redeploy can reset
 *   data until a permanent database is connected later.
 */

function toolStatus(aiConnected, mode, connections) {
  // mode: 'gemini' | 'openai-compatible' | 'none' (optional for old callers)
  const geminiConnected = mode ? mode === 'gemini' : Boolean(aiConnected);
  const searchNote = geminiConnected
    ? 'Gemini Google Search grounding, sources-oda answer varum'
    : (mode === 'openai-compatible'
      ? 'Indha AI mode-la web search illa da, Gemini key connect panna dhaan varum'
      : 'AI key (GEMINI_API_KEY) server-la set panna dhaan work aagum');
  const photoNote = geminiConnected
    ? 'Photo (jpg/png/webp) + text/code file analyse, file save aagadhu'
    : (mode === 'openai-compatible'
      ? 'Photo analyse Gemini-la dhaan da; text file analyse mattum indha mode-la work aagum'
      : 'AI key (GEMINI_API_KEY) server-la set panna dhaan work aagum');
  const conn = connections || {};
  const googleConnected = Boolean(conn.google && conn.google.connected);
  const googleConfigured = Boolean(conn.google && conn.google.configured);
  const instagramConfigured = Boolean(conn.instagram && conn.instagram.configured);
  const oauthNote = googleConnected
    ? 'Google OAuth connect aagiduchu, read-only mattum'
    : googleConfigured
      ? 'OAuth setup ready da, Tools/Connections-la Connect Google tap panni permission kodu'
      : 'Innum connect pannala da. Google Cloud OAuth setup panni Render-la GOOGLE_CLIENT_ID / SECRET set panna dhaan connect panna mudiyum (steps Tools/Connections-la irukku)';
  const ephemeralNote = 'Server-la encrypted-a (AES-256-GCM) save aagum. Render free restart/redeploy aana reset aagalam, permanent database later';
  return [
    { id: 'chat', name: 'Chat (Tanglish Bhava)', connected: true },
    { id: 'ai-brain', name: 'AI brain (Gemini / OpenAI-compatible)', connected: Boolean(aiConnected), note: aiConnected ? 'Server key vechu connect aagiduchu' : 'Render Environment-la key set pannu, demo/fake answer varadhu' },
    { id: 'web-search', name: 'Web Search (sources-oda)', connected: geminiConnected, note: searchNote },
    { id: 'photo-file', name: 'Photo / File Analyse', connected: geminiConnected, note: photoNote },
    { id: 'free-slideshow-video', name: 'AI Video — Free Slideshow (default)', connected: geminiConnected, note: geminiConnected ? 'FREE animated slideshow video da, best quality render (1080p/vertical). Real AI motion video illa, video charge illa, Gemini text quota mattum.' : 'Gemini key connect panna dhaan free slideshow script varum da.' },
    { id: 'ai-video', name: 'AI Video — Paid Omni (optional)', connected: geminiConnected, note: geminiConnected ? 'PAID billing venum da, free tier illa. Approx 360p $0.023/sec, 720p $0.07/sec (~₹93/$ approx). Confirm tick + button tap pannina mattum dhaan charge aagum, auto-charge kedayaadhu.' : 'Gemini key + paid billing venum da, free tier illa. Approx 360p $0.023/sec, 720p $0.07/sec.' },
    { id: 'notes', name: 'Notes', connected: true, note: ephemeralNote },
    { id: 'reminders', name: 'Reminders / Tasks', connected: true, note: ephemeralNote },
    { id: 'memory', name: 'Memory (remember / forget / list)', connected: true, note: ephemeralNote },
    { id: 'background-tasks', name: 'Background Tasks', connected: true, note: 'Long AI velai queue-la run aagum, progress/cancel/retry irukku. Render free server sleep aana task pause aagum; restart aana running task oru thadava requeue aagum. ' + ephemeralNote },
    { id: 'data-encryption', name: 'Data encryption (AES-256-GCM)', connected: true, note: 'Memory/notes/reminders/tasks/Google tokens server-la encrypted-a save aagum. DATA_ENCRYPTION_KEY Render-la set pannina dhaan key restart-la-yum safe; illana generated key file-um ephemeral dhaan.' },
    { id: 'data-export-delete', name: 'Data export / delete all', connected: true, note: 'Settings-la memory/notes/reminders/tasks JSON export pannalam, DELETE confirm panni ellame delete + Google disconnect pannalam.' },
    { id: 'gmail', name: 'Gmail (read-only)', connected: googleConnected, configured: googleConfigured, note: oauthNote },
    { id: 'calendar', name: 'Google Calendar (read-only)', connected: googleConnected, configured: googleConfigured, note: oauthNote },
    { id: 'drive', name: 'Google Drive (metadata read-only)', connected: googleConnected, configured: googleConfigured, note: oauthNote },
    { id: 'instagram', name: 'Instagram', connected: false, configured: instagramConfigured, note: 'Indha version-la connect aagadhu da. Personal saved/DM/followers official API-la kedayaadhu; Business/Creator + official app + review irundha limited profile/media/insights mattum later. Password/scraping kedayaadhu.' },
    { id: 'browser-computer', name: 'Browser / computer actions', connected: false, note: 'Indha server-la illa da, later dhaan' },
  ];
}

const FEATURES = [
  'chat', 'study', 'java', 'cyber-safe-lab', 'aptitude-cocubes', 'mood', 'project',
  'web-search', 'photo-file-analyse', 'ai-video', 'free-slideshow-video',
  'notes', 'reminders', 'memory', 'background-tasks',
  'encrypted-data', 'data-export', 'data-delete',
  'tools-status', 'export-chat', 'voice-input', 'voice-reply', 'copy-share',
];

module.exports = { toolStatus, FEATURES };
