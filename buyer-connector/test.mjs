import { askViewSeller } from './api/mcp.js';
const a = await askViewSeller("What's the rate for 2M CTV impressions?");
console.log(a.reply);
const b = await askViewSeller('I offer $36 CPM for 2M CTV impressions.', a.session_id);
console.log(b.reply, b.session_id === a.session_id ? '(same session)' : '(new session)');
