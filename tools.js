'use strict';

/*
 * Tool registry for Bhava AI.
 * Honest status: memory works locally; chat needs the AI API key set on the server. No demo/fake answers.
 * Web search / Gmail / Calendar / Drive / browser actions are NOT connected.
 * Each one needs Harish to connect that service with his own permission later.
 * Nothing here fakes live access.
 */

function toolStatus(aiConnected) {
  return [
    { id: 'chat', name: 'Chat (Tanglish Bhava)', connected: true },
    { id: 'ai-brain', name: 'AI brain (Gemini / OpenAI-compatible)', connected: aiConnected },
    { id: 'memory', name: 'Memory (remember / forget / list)', connected: true },
    { id: 'web-search', name: 'Web search', connected: false, note: 'Search API connect pannanum' },
    { id: 'gmail', name: 'Gmail', connected: false, note: 'Harish permission-oda Gmail connect pannanum' },
    { id: 'calendar', name: 'Google Calendar', connected: false, note: 'Harish permission-oda Calendar connect pannanum' },
    { id: 'drive', name: 'Google Drive', connected: false, note: 'Harish permission-oda Drive connect pannanum' },
    { id: 'browser-computer', name: 'Browser / computer actions', connected: false, note: 'Indha starter-la illa, later add pannanum' },
  ];
}

module.exports = { toolStatus };
