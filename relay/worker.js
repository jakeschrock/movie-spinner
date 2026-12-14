// Rental Roulette relay: a tiny Cloudflare Worker (free plan).
//
// Plex servers only let Plex's own website read from them in a browser, so the app
// can't talk to your server directly from GitHub Pages. This passes the app's
// read-only requests through to your server's Plex address and back. No AI, nothing stored.
//
// Locked down: only requests from the app's own address, only https *.plex.direct
// servers (Plex's own addresses), and only the few read-only paths the app uses.

const ALLOWED_ORIGINS = [
  'https://jakeschrock.github.io',
  'http://localhost:8932',
];

const PATHS = [
  /^\/identity$/,                         // which server is this?
  /^\/library\/sections$/,                // list of libraries
  /^\/library\/sections\/\d+\/all$/,      // the movies in one library
  /^\/photo\/:\/transcode$/,              // a poster, resized by Plex
];

function corsHeaders(origin) {
  return {
    'Access-Control-Allow-Origin': ALLOWED_ORIGINS.includes(origin) ? origin : ALLOWED_ORIGINS[0],
    'Access-Control-Allow-Methods': 'GET, OPTIONS',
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
    if (req.method !== 'GET') return fail('Only GET', 405, origin);

    const url = new URL(req.url);
    if (url.pathname !== '/pms') return fail('Not found', 404, origin);

    let target;
    try { target = new URL(url.searchParams.get('u') || ''); } catch (e) { return fail('Bad address', 400, origin); }
    if (target.protocol !== 'https:' || !target.hostname.endsWith('.plex.direct')) return fail('Only Plex servers', 400, origin);
    if (!PATHS.some((re) => re.test(target.pathname))) return fail('Not allowed', 403, origin);

    // Posters load as <img>, which sends no Origin; everything else must come from the app.
    const isPhoto = target.pathname.startsWith('/photo/');
    const referer = req.headers.get('Referer') || '';
    const fromApp = ALLOWED_ORIGINS.includes(origin)
      || (isPhoto && !origin && ALLOWED_ORIGINS.some((o) => referer.startsWith(`${o}/`)));
    if (!fromApp) return fail('Not allowed', 403, origin);

    let res;
    try {
      res = await fetch(target, {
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
