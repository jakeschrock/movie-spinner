// Flick Pick relay: a tiny Cloudflare Worker (free plan).
//
// Plex servers only let Plex's own website read from them in a browser, so the app
// can't talk to your server directly from GitHub Pages. This passes the app's
// requests through to your server's Plex address and back. No AI, nothing stored.
//
// Locked down: only requests from the app's own address, only https *.plex.direct
// servers (Plex's own addresses), and only the few read-only paths the app uses,
// plus one write: renaming a collection (that's how a TV channel's number changes).

const ALLOWED_ORIGINS = [
  'https://jakeschrock.github.io',
  'http://localhost:8932',
];

const PATHS = [
  /^\/identity$/,                         // which server is this?
  /^\/library\/sections$/,                // list of libraries
  /^\/library\/sections\/\d+\/all$/,      // the movies in one library
  /^\/photo\/:\/transcode$/,              // a poster, resized by Plex
  /^\/library\/sections\/\d+\/collections$/, // a library's collections (the TV channels)
  /^\/library\/collections\/\d+\/children$/, // what's in a channel (shows, seasons, episodes, movies)
  /^\/library\/metadata\/\d+\/(allLeaves|children)$/, // a show's (or season's) episodes, for the TV tab
  /^\/library\/metadata\/\d+\/similar$/,    // similar movies
  /^\/library\/metadata\/\d+$/,           // one program's details (its story), for the TV tab
];

// The only write allowed: PUT /library/sections/N/all?type=18&id=…&title.value=…&title.locked=1,
// which renames one collection. Any other setting in the query is refused.
const RENAME_KEYS = new Set(['type', 'id', 'title.value', 'title.locked', 'X-Plex-Token']);
function isRename(target) {
  if (!/^\/library\/sections\/\d+\/all$/.test(target.pathname)) return false;
  const q = target.searchParams;
  if ([...q.keys()].some((k) => !RENAME_KEYS.has(k))) return false;
  return q.get('type') === '18' && /^\d+$/.test(q.get('id') || '') && (q.get('title.value') || '').trim() !== '';
}

function corsHeaders(origin) {
  return {
    'Access-Control-Allow-Origin': ALLOWED_ORIGINS.includes(origin) ? origin : ALLOWED_ORIGINS[0],
    'Access-Control-Allow-Methods': 'GET, PUT, OPTIONS',
    'Access-Control-Allow-Headers': 'Accept',
    Vary: 'Origin',
  };
}
const fail = (msg, status, origin) => new Response(JSON.stringify({ error: msg }), {
  status, headers: { 'Content-Type': 'application/json', ...corsHeaders(origin) },
});

export default {
  async fetch(req) {
    const origin = req.headers.get('Origin') || '';
    if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders(origin) });
    if (req.method !== 'GET' && req.method !== 'PUT') return fail('Only GET or PUT', 405, origin);

    const url = new URL(req.url);
    if (url.pathname !== '/pms') return fail('Not found', 404, origin);

    let target;
    try { target = new URL(url.searchParams.get('u') || ''); } catch (e) { return fail('Bad address', 400, origin); }
    if (target.protocol !== 'https:' || !target.hostname.endsWith('.plex.direct')) return fail('Only Plex servers', 400, origin);
    if (req.method === 'PUT' ? !isRename(target) : !PATHS.some((re) => re.test(target.pathname))) {
      return fail('Not allowed', 403, origin);
    }

    // Posters load as <img>, which sends no Origin; everything else must come from the app.
    const isPhoto = target.pathname.startsWith('/photo/');
    const referer = req.headers.get('Referer') || '';
    const fromApp = ALLOWED_ORIGINS.includes(origin)
      || (isPhoto && !origin && ALLOWED_ORIGINS.some((o) => referer.startsWith(`${o}/`)));
    if (!fromApp) return fail('Not allowed', 403, origin);

    let res;
    try {
      res = await fetch(target, {
        method: req.method,
        headers: { Accept: isPhoto ? 'image/*' : 'application/json' },
        signal: AbortSignal.timeout(isPhoto ? 15000 : 25000),
      });
    } catch (e) {
      return fail('Can’t reach the Plex server', 502, origin);
    }
    const headers = { ...corsHeaders(origin), 'Content-Type': res.headers.get('Content-Type') || 'application/octet-stream' };
    headers['Cache-Control'] = isPhoto && res.ok ? 'private, max-age=604800' : 'no-store';
    return new Response(res.body, { status: res.status, headers });
  },
};
