// Offline support.
// Online: always get the latest files from the network (and save a copy).
// Offline, or the network is very slow: use the saved copy.
// Requests to Plex (plex.tv and your server) are never touched here.
// Bump CACHE (and APP_VERSION in app.js) when you change files.
// The app's saved title logos live in their own store ('rental-roulette-logos'), kept across updates.
const CACHE = 'movie-spinner-v54';
const ASSETS = [
  './',
  './index.html',
  './styles.css',
  './fonts/vt323.woff2',
  './fonts/vhs-vcr-osd.woff',
  './img/cassette.jpg',
  ...Array.from({ length: 8 }, (_, i) => [`./img/sleeves/front-${i}.png`, `./img/sleeves/spine-${i}.png`]).flat(),
  './img/vcr/vcr_shadow.png',
  './img/vcr/vcr_top.png',
  './img/vcr/vcr_tray.png',
  './img/vcr/vcr_front.png',
  './img/vcr/vcr_key_down.png',
  './img/vcr/vcr_led.png',
  './img/vcr/vcr_glass.png',
  './img/vcr/vcr_chan_lit.png',
  './img/vcr/vcr_shine.png',
  './sounds/Clicky.mp3',
  './sounds/FlickPickIntro.mp3',
  './app.js',
  './auth-done.html',
  './manifest.webmanifest',
  './icons/icon-192.png',
  './icons/icon-512.png',
  './icons/apple-touch-icon.png',
];
const NETWORK_TIMEOUT_MS = 4000;

self.addEventListener('install', (e) => {
  e.waitUntil(
    caches.open(CACHE).then((c) => c.addAll(ASSETS.map((u) => new Request(u, { cache: 'reload' }))))
  );
  self.skipWaiting();
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => {
        const old = /^movie-spinner-v(\d+)$/.exec(k);
        return old && Number(old[1]) < Number(CACHE.split('-v')[1]);
      }).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET' || new URL(req.url).origin !== location.origin) return;

  e.respondWith((async () => {
    const cache = await caches.open(CACHE);
    const fromNetwork = fetch(req, { cache: 'no-cache' }).then((res) => {
      if (res.ok) cache.put(req, res.clone());
      return res;
    });
    fromNetwork.catch(() => {});
    const timeout = new Promise((resolve) => setTimeout(resolve, NETWORK_TIMEOUT_MS));
    try {
      const res = await Promise.race([fromNetwork, timeout]);
      if (res) return res;
    } catch (err) { /* offline: fall through to the saved copy */ }
    const cached = await cache.match(req, { ignoreSearch: true });
    return cached || fromNetwork;
  })());
});
