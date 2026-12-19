'use strict';

const APP_VERSION = 49; // keep in step with CACHE in sw.js

/* ================= Helpers ================= */
const $ = (sel, el = document) => el.querySelector(sel);
const $$ = (sel, el = document) => [...el.querySelectorAll(sel)];
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => (
  { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]
));
const TAU = Math.PI * 2;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function ago(t) {
  if (!t) return 'never';
  const s = Math.round((Date.now() - t) / 1000);
  if (s < 60) return 'just now';
  if (s < 3600) return `${Math.round(s / 60)} min ago`;
  if (s < 86400) return `${Math.round(s / 3600)} h ago`;
  return new Date(t).toLocaleDateString();
}

let toastTimer;
function toast(msg, actionLabel, onAction) {
  const t = $('#toast');
  t.innerHTML = `<span class="toast-msg">${esc(msg)}</span>`;
  if (actionLabel) {
    const b = document.createElement('button');
    b.className = 'toast-action';
    b.textContent = actionLabel;
    b.addEventListener('click', () => { t.hidden = true; onAction(); });
    t.appendChild(b);
  }
  t.hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { t.hidden = true; }, actionLabel ? 5000 : 2500);
}

// Close buttons inside any dialog.
document.addEventListener('click', (e) => {
  const c = e.target.closest('[data-close]');
  if (c) c.closest('dialog').close();
});
// Tapping the dark backdrop closes a sheet.
$$('dialog').forEach((d) => d.addEventListener('click', (e) => { if (e.target === d) d.close(); }));

/* ================= State ================= */
// Your own settings (on this phone only).
const STORE_KEY = 'movieSpinner.v1';
function defaults() {
  return {
    sound: true,
    wheelMode: 'all',       // 'all' | 'unwatched' | 'watchlist'
    sort: 'az',             // Movies tab order: 'az' | 'new' | 'year' | 'unwatched'
    offWheel: [],           // ratingKeys you've left off the wheel
  };
}
function load(key, fallback) {
  try {
    const s = JSON.parse(localStorage.getItem(key));
    if (s && typeof s === 'object') return Object.assign(fallback(), s);
  } catch (e) { /* fall through */ }
  return fallback();
}
const state = load(STORE_KEY, defaults);
state.wheelMode = 'all'; // the app always opens on All movies
const save = () => localStorage.setItem(STORE_KEY, JSON.stringify(state));

// Plex sign-in and which server/libraries to read.
const PLEX_KEY = 'movieSpinner.plex';
const plex = load(PLEX_KEY, () => ({
  clientId: '',     // this phone's id, as Plex sees it
  userToken: '',    // your plex.tv sign-in
  server: null,     // { id, name, token, conns: [{ uri, local, relay }], uri: last one that worked }
  sections: [],     // movie library keys to read
}));
if (!plex.clientId) plex.clientId = `movie-spinner-${crypto.randomUUID ? crypto.randomUUID() : Date.now().toString(36) + Math.random().toString(36).slice(2)}`;
const savePlex = () => localStorage.setItem(PLEX_KEY, JSON.stringify(plex));
savePlex();

// The movie list as it was last read from Plex (so the app works offline and opens instantly).
const MOVIES_KEY = 'movieSpinner.movies';
const lib = load(MOVIES_KEY, () => ({ at: 0, movies: [] }));
function saveLib() {
  try {
    localStorage.setItem(MOVIES_KEY, JSON.stringify(lib));
  } catch (e) {
    // Too big for this phone's storage: keep everything but the plot summaries.
    try {
      localStorage.setItem(MOVIES_KEY, JSON.stringify({ ...lib, movies: lib.movies.map((m) => ({ ...m, s: '' })) }));
    } catch (e2) { /* still fine for this session */ }
  }
}
const movieByKey = (k) => lib.movies.find((m) => m.k === k);
const isConnected = () => !!(plex.server && plex.sections.length);

/* ================= Movie facts ================= */
const NEW_DAYS = 14; // "New" tag on movies added in the last two weeks
const isNew = (m) => m.a && Date.now() / 1000 - m.a < NEW_DAYS * 86400;
const runtime = (min) => (!min ? '' : min < 60 ? `${min}m` : `${Math.floor(min / 60)}h ${String(min % 60).padStart(2, '0')}m`);
// Rotten Tomatoes: Tomatometer (critics) and audience score, when Plex's ratings source is Rotten Tomatoes.
const rtLine = (m) => [m.rt ? `🍅 ${m.rt}%` : '', m.ra ? `🍿 ${m.ra}%` : ''].filter(Boolean).join(' · ');
const metaLine = (m, score = true) => [m.y, runtime(m.d), m.r,
  score && (m.rt ? `🍅 ${m.rt}%` : (m.ar ? `★ ${m.ar.toFixed(1)}` : ''))].filter(Boolean).join(' · ');

/* ================= Tabs ================= */
function showTab(tab) {
  $$('.view').forEach((v) => { v.hidden = v.id !== `view-${tab}`; });
  $$('.tabbar button').forEach((b) => b.setAttribute('aria-selected', b.dataset.tab === tab));
  if (tab === 'spin') renderSpin();
  if (tab === 'library') renderMovieList();
  if (tab === 'vault') renderVault(); else closeVaultPeek();
  window.scrollTo(0, 0);
}
$$('.tabbar button').forEach((b) => b.addEventListener('click', () => showTab(b.dataset.tab)));

/* ================= Sound ================= */
let audioCtx = null;
function unlockAudio() {
  if (!audioCtx) {
    const AC = window.AudioContext || window.webkitAudioContext;
    if (AC) audioCtx = new AC();
  }
  if (audioCtx && audioCtx.state === 'suspended') audioCtx.resume();
}
// VCR noises, made on the fly with Web Audio (no sound files).
let noiseBuf = null;
function noise() {
  if (!noiseBuf) {
    noiseBuf = audioCtx.createBuffer(1, audioCtx.sampleRate, audioCtx.sampleRate);
    const d = noiseBuf.getChannelData(0);
    for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
  }
  const src = audioCtx.createBufferSource();
  src.buffer = noiseBuf;
  return src;
}
const soundOn = () => state.sound && audioCtx;
// A short filtered click: relays, keys, the counter flipping.
function clickSound(at = 0, vol = 0.12, freq = 2400) {
  if (!soundOn()) return;
  const t = audioCtx.currentTime + at;
  const n = noise();
  const f = audioCtx.createBiquadFilter();
  f.type = 'bandpass'; f.frequency.value = freq; f.Q.value = 3;
  const g = audioCtx.createGain();
  g.gain.setValueAtTime(vol, t);
  g.gain.exponentialRampToValueAtTime(0.0001, t + 0.03);
  n.connect(f).connect(g).connect(audioCtx.destination);
  n.start(t, Math.random() * 0.5);
  n.stop(t + 0.04);
}
// A low thud, for the tray hitting its stop.
function thudSound(at = 0, vol = 0.35, from = 150, to = 55) {
  if (!soundOn()) return;
  const t = audioCtx.currentTime + at;
  const o = audioCtx.createOscillator();
  const g = audioCtx.createGain();
  o.type = 'sine';
  o.frequency.setValueAtTime(from, t);
  o.frequency.exponentialRampToValueAtTime(to, t + 0.16);
  g.gain.setValueAtTime(vol, t);
  g.gain.exponentialRampToValueAtTime(0.0001, t + 0.2);
  o.connect(g).connect(audioCtx.destination);
  o.start(t);
  o.stop(t + 0.22);
}
function keySound() { clickSound(0, 0.18, 1800); thudSound(0.01, 0.12, 220, 120); }
// The tray springing up: latch click, spring, thud, a little rattle.
function ejectSound() {
  clickSound(0, 0.2, 3000);
  clickSound(0.05, 0.08, 1200);
  thudSound(0.12, 0.4);
  clickSound(0.2, 0.06, 2000);
  clickSound(0.27, 0.04, 2600);
}
// The tray pushed back down.
function loadSound() { clickSound(0, 0.1, 1500); thudSound(0.38, 0.25, 120, 60); clickSound(0.4, 0.12, 2200); }
// Tape motor and heads whirring while it searches. setRate(0..1) slows it down.
function motorSound() {
  if (!soundOn()) return { setRate() {}, stop() {} };
  const t = audioCtx.currentTime;
  const out = audioCtx.createGain();
  out.gain.setValueAtTime(0.0001, t);
  out.gain.exponentialRampToValueAtTime(1, t + 0.15);
  out.connect(audioCtx.destination);
  const hum = audioCtx.createOscillator();
  hum.type = 'sawtooth';
  hum.frequency.value = 70;
  const lp = audioCtx.createBiquadFilter();
  lp.type = 'lowpass'; lp.frequency.value = 320;
  const humG = audioCtx.createGain();
  humG.gain.value = 0.06;
  hum.connect(lp).connect(humG).connect(out);
  const whir = noise();
  whir.loop = true;
  const bp = audioCtx.createBiquadFilter();
  bp.type = 'bandpass'; bp.frequency.value = 1400; bp.Q.value = 1.5;
  const whirG = audioCtx.createGain();
  whirG.gain.value = 0.07;
  whir.connect(bp).connect(whirG).connect(out);
  hum.start(t);
  whir.start(t);
  return {
    setRate(r) {
      const now = audioCtx.currentTime;
      hum.frequency.setTargetAtTime(40 + 40 * r, now, 0.05);
      bp.frequency.setTargetAtTime(500 + 1100 * r, now, 0.05);
    },
    stop() {
      const now = audioCtx.currentTime;
      out.gain.setTargetAtTime(0.0001, now, 0.05);
      hum.stop(now + 0.3);
      whir.stop(now + 0.3);
    },
  };
}
function renderSoundBtn() { $('#soundBtn').textContent = state.sound ? 'SOUND ON' : 'MUTE'; }
$('#soundBtn').addEventListener('click', () => {
  state.sound = !state.sound;
  save();
  renderSoundBtn();
  unlockAudio();
});

/* ================= Wheel filters (plain rules, no AI) ================= */
const spinFilter = { genre: '', holiday: '', length: '', decade: '', rt: '' }; // not saved: each visit starts with everything
const LENGTHS = { 90: '≤ 1½ h', 120: '≤ 2 h', 150: '≤ 2½ h' };
const RT_MINS = { 60: '🍅 60%+', 75: '🍅 75%+', 90: '🍅 90%+' };
// Holiday movies: a Plex collection with the holiday in its name (say "Halloween") decides, when you
// have one. Without one, they're spotted by the words in the title, tagline and summary.
const HOLIDAY_WORDS = {
  xmas: /christmas|xmas|santa claus|\bsanta\b|north pole|scrooge|grinch|krampus|nutcracker|polar express|\bnoel\b|yuletide|\bsleigh\b/i,
  halloween: /halloween|trick[- ]or[- ]treat|jack[- ]o[’'-]?[- ]?lantern|all hallows|samhain|hocus pocus|great pumpkin|nightmare before christmas/i,
};
const HOLIDAY_COLLECTIONS = { xmas: /christmas|xmas/i, halloween: /halloween/i };
let holidaySets = null; // lib.hol as Sets, made when first needed
const holidayCache = new WeakMap();
function isHoliday(m, id) {
  if (!holidaySets) {
    holidaySets = {};
    for (const [h, keys] of Object.entries(lib.hol || {})) if (keys) holidaySets[h] = new Set(keys);
  }
  if (holidaySets[id]) return holidaySets[id].has(m.k);
  let c = holidayCache.get(m);
  if (!c) holidayCache.set(m, c = {});
  if (!(id in c)) c[id] = HOLIDAY_WORDS[id].test(`${m.t} ${m.tl || ''} ${m.s || ''}`) || (id === 'xmas' && m.t === 'Elf');
  return c[id];
}
const HOLIDAYS = { xmas: '🎄 Christmas', halloween: '🎃 Halloween' };
// The movies in your holiday collections, as { xmas: [ids] or null, halloween: … } (null: no such collection)
async function loadHolidayCollections(sections) {
  const out = { xmas: null, halloween: null };
  for (const key of sections) {
    const c = await pms(`/library/sections/${key}/collections`);
    for (const x of (c.MediaContainer && c.MediaContainer.Metadata) || []) {
      for (const [h, re] of Object.entries(HOLIDAY_COLLECTIONS)) {
        if (!re.test(x.title || '')) continue;
        const kids = await pms(`/library/sections/${key}/all`, { type: 1, collection: x.index || x.ratingKey, includeGuids: 0 });
        out[h] = (out[h] || []).concat(((kids.MediaContainer && kids.MediaContainer.Metadata) || []).map((k) => String(k.ratingKey)));
      }
    }
  }
  return out;
}
const decadeOf = (m) => (m.y ? `${Math.floor(m.y / 10) * 10}` : '');

// Every movie the current mode allows (before the chips).
const modeMovies = () => lib.movies.filter((m) => !state.offWheel.includes(m.k)
  && (state.wheelMode === 'all'
    || (state.wheelMode === 'unwatched' && !m.w)
    || (state.wheelMode === 'watchlist' && onWatchlist(m))));

function passes(m, f = spinFilter) {
  return (!f.genre || m.g.includes(f.genre))
    && (!f.holiday || isHoliday(m, f.holiday))
    && (!f.length || (m.d && m.d <= Number(f.length)))
    && (!f.decade || decadeOf(m) === f.decade)
    && (!f.rt || (m.rt || 0) >= Number(f.rt));
}
const filteredMovies = () => modeMovies().filter((m) => passes(m));

// Chips only for genres/decades you actually have, so none leads to an empty wheel.
function renderSpinFilters() {
  const pool = modeMovies();
  const count = (field, fn) => {
    const c = new Map();
    for (const m of pool) for (const v of [].concat(fn(m))) if (v) c.set(v, (c.get(v) || 0) + 1);
    return c;
  };
  const genres = count('genre', (m) => m.g);
  const decades = count('decade', decadeOf);
  const groups = [
    ['genre', 'Genre', [...genres.keys()].sort((a, b) => genres.get(b) - genres.get(a) || a.localeCompare(b)).map((g) => [g, g])],
    ['holiday', 'Holiday', Object.entries(HOLIDAYS).filter(([id]) => pool.some((m) => isHoliday(m, id)))],
    ['length', 'Length', Object.entries(LENGTHS).filter(([n]) => pool.some((m) => m.d && m.d <= Number(n)))],
    ['decade', 'Decade', [...decades.keys()].sort().reverse().map((d) => [d, `${d}s`])],
    ['rt', 'Rotten Tomatoes', Object.entries(RT_MINS).filter(([n]) => pool.some((m) => m.rt >= Number(n)))],
  ];
  $('#spinFilters').innerHTML = groups.map(([group, title, opts]) => {
    if (!opts.length && !spinFilter[group]) return '';
    return `<div class="filter-row"><span class="filter-title">${title}</span>
      ${opts.map(([id, label]) => `<button type="button" class="chip" data-group="${group}" data-id="${esc(id)}"
        aria-pressed="${spinFilter[group] === id}">${esc(label)}</button>`).join('')}
    </div>`;
  }).join('');
  const all = pool.length;
  const n = filteredMovies().length;
  const on = Object.values(spinFilter).some(Boolean);
  $('#spinCount').innerHTML = !lib.movies.length ? ''
    : !all ? (state.wheelMode === 'unwatched' ? 'You’ve seen everything! Switch to All movies.'
      : state.wheelMode === 'watchlist' ? (watchlist.loading ? 'Loading your Plex watchlist…'
        : watchlist.error ? `Couldn’t load your watchlist: ${esc(watchlist.error)}`
          : 'None of your Plex watchlist is in your library yet.')
        : 'Every movie is off the wheel.')
      : on ? `${n} of ${all} movies match · <button type="button" class="link-btn" id="spinClear">Show all</button>`
        : `${all} movies to pick from`;
}

$('#spinFilters').addEventListener('click', (e) => {
  const b = e.target.closest('.chip');
  if (!b || spinning) return;
  const g = b.dataset.group;
  spinFilter[g] = spinFilter[g] === b.dataset.id ? '' : b.dataset.id;
  reshuffle();
});
$('#spinCount').addEventListener('click', (e) => {
  if (spinning) return;
  if (e.target.closest('#spinClear')) {
    Object.keys(spinFilter).forEach((k) => { spinFilter[k] = ''; });
    reshuffle();
  }
});

/* ================= VCR (picks the movie) ================= */
// Every matching movie is in the pool, in random order. PLAY shuttles through titles on
// the display, slows down, then the tray pops up with the pick's tape.
let wheelSample = null; // the movies in the pool right now
let spinning = false;

function wheelItems() {
  if (!wheelSample) {
    const pool = filteredMovies().slice();
    for (let i = pool.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      [pool[i], pool[j]] = [pool[j], pool[i]];
    }
    wheelSample = pool.map((m) => ({ id: m.k, name: m.t }));
  }
  return wheelSample;
}
function reshuffle() {
  wheelSample = null;
  renderSpinFilters();
  drawWheel();
}

const vcr = $('#vcr');
const tray = $('#vcrTray');
$('#vcrChans').innerHTML = Array.from({ length: 12 }, (_, i) => `<span>${i + 2}</span>`).join('');
const chans = $$('#vcrChans span');
const pad4 = (n) => String(n % 10000).padStart(4, '0');

function emptyWheelText() {
  if (!isConnected()) return 'Connect Plex';
  if (!lib.movies.length) return 'Loading…';
  if (state.wheelMode === 'watchlist' && watchlist.loading) return 'Loading…';
  return 'No match';
}

// The resting display: how many movies are in the pool.
function drawWheel() {
  if (spinning) return;
  const n = wheelItems().length;
  $('#vcrMode').textContent = tray.classList.contains('up') ? 'EJECT ⏏' : 'STOP ■';
  const ch = ['all', 'unwatched', 'watchlist'].indexOf(state.wheelMode);
  $('#vcrCount').textContent = `CH0${ch + 1}`;
  $('#vcrBig').textContent = n ? `${n} ${n === 1 ? 'MOVIE' : 'MOVIES'}` : emptyWheelText();
  chans.forEach((c, i) => c.classList.toggle('on', i === ch));
}

// Big title on the label; long ones shrink, then wrap to two lines.
function fitTapeTitle() {
  const el = $('#vcrTitle');
  const box = el.parentElement.clientHeight;
  el.classList.remove('two');
  let s = Math.round(box * 0.5);
  el.style.fontSize = `${s}px`;
  while (el.scrollWidth > el.clientWidth && s > box * 0.3) el.style.fontSize = `${--s}px`;
  if (el.scrollWidth <= el.clientWidth) return;
  el.classList.add('two');
  s = Math.round(box * 0.4);
  el.style.fontSize = `${s}px`;
  while ((el.scrollHeight > box * 0.95 || el.scrollWidth > el.clientWidth) && s > 6) el.style.fontSize = `${--s}px`;
}

async function playVcr() {
  const items = wheelItems();
  if (!items.length) {
    if (!isConnected()) openPlex();
    else toast(lib.movies.length ? 'No movies match those filters' : 'Still loading your movies…');
    return;
  }
  if (spinning) return;
  unlockAudio();
  spinning = true;
  keySound();
  $('#vcrPlayKey').classList.add('down');

  const hadBox = hideVhsBox();
  if (tray.classList.contains('up')) { // put the last tape away first
    tray.classList.remove('up');
    $('#vcrMode').textContent = 'LOAD';
    loadSound();
    await sleep(500);
  }

  const winner = items[Math.floor(Math.random() * items.length)];
  if (hadBox) await sleep(250); // let the old box fade before swapping its art
  fillVhsBox(winner.id); // loads the poster while the VCR searches
  $('#vcrMode').textContent = 'SEARCH ▶▶';
  $('#vcrRec').classList.add('on');
  vcr.classList.add('running');
  const motor = motorSound();
  const steps = 24;
  let counter = Math.floor(Math.random() * 3000);
  for (let i = 0; i < steps; i++) {
    const show = i === steps - 1 ? winner : items[Math.floor(Math.random() * items.length)];
    $('#vcrBig').textContent = show.name;
    counter += 37 + i * 11;
    $('#vcrCount').textContent = pad4(counter);
    chans.forEach((c, j) => c.classList.toggle('on', j === i % chans.length));
    clickSound(0, 0.05 + 0.05 * (i / steps), 2600);
    motor.setRate(1 - i / steps);
    await sleep(40 + i * i * 0.6);
  }
  motor.stop();
  vcr.classList.remove('running');
  $('#vcrRec').classList.remove('on');
  $('#vcrPlayKey').classList.remove('down');

  // Pop the tray up with the tape.
  $('#vcrTitle').textContent = winner.name;
  fitTapeTitle();
  $('#vcrMode').textContent = 'EJECT ⏏';
  await sleep(220);
  tray.classList.add('up');
  ejectSound();
  vcr.classList.remove('thunk');
  void vcr.offsetWidth; // restart the jolt
  vcr.classList.add('thunk');
  if (navigator.vibrate) navigator.vibrate(40);
  await sleep(450); // tape pops, then its box drops in above the VCR
  showVhsBox();
  spinning = false;
  drawWheel();
}

/* The picked movie's VHS box sits above the VCR; tap it for the details. */
const vhsSlot = $('#vhsSlot');
// Spine and frame colors seen on real sleeves: [sleeve, ink]
const SLEEVES = [
  ['#111111', '#f2efe6'], ['#111111', '#e8c547'], ['#111111', '#d8332b'],
  ['#ece7d8', '#b3121b'], ['#ece7d8', '#1c1c1c'], ['#1d2c63', '#f2efe6'],
  ['#7a1114', '#f4e3a8'], ['#b9babc', '#151515'], ['#16402c', '#f2efe6'],
];
// Generic studio marks for the spine: [mark, name]
const STUDIOS = [
  ['★', 'HOME<br>VIDEO'], ['◆', 'VIDEO<br>CLASSICS'], ['▲', 'FEATURE<br>FILMS'],
  ['●', 'HOME<br>THEATRE'], ['✦', 'MOVIE<br>VAULT'], ['■', 'PICTURES<br>ON TAPE'],
];
// Small seeded random numbers, so a movie's box looks the same every time
function seededRandom(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6D2B79F5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
function fillVhsBox(k) {
  const m = movieByKey(k);
  if (!m) return;
  $('#vhsBox').dataset.k = k;
  $('#vhsBox').setAttribute('aria-label', `${m.t}. Tap for details. Drag, or use the arrow keys, to turn the box over.`);
  $('#vhsTitle').textContent = m.t;
  $('#vhsSideTitle').textContent = m.t;
  // The cassette label's title fills the sticker's width, shrinking only when a long title needs the room
  // (a long one takes two lines, like a hand-typed label)
  const lines = m.t.length > 20 ? 2 : 1;
  const labelFs = Math.min(lines === 1 ? 11 : 6, 116 / Math.max(1, (m.t.length / lines) * .8));
  $('#vhsSideTitle').style.setProperty('--label-fs', labelFs.toFixed(2) + 'cqw');
  // Each movie gets its own sleeve and its own history of wear, the same every time.
  const h = [...String(k)].reduce((a, c) => (a * 31 + c.charCodeAt(0)) >>> 0, 7);
  const rnd = seededRandom(h);
  const pick = (list) => list[Math.floor(rnd() * list.length)];
  const [sleeve, ink] = SLEEVES[h % SLEEVES.length];
  const box = $('#vhsBox');
  box.style.setProperty('--sleeve', sleeve);
  box.style.setProperty('--ink', ink);
  const d = box.dataset;
  const [mark, studio] = pick(STUDIOS);
  $('#vhsMark').textContent = mark;
  $('#vhsStudio').innerHTML = studio; // fixed text from STUDIOS
  $('#vhsLabelMark').textContent = mark;
  $('#vhsLabelStudio').textContent = studio.replace('<br>', ' ');
  $('#vhsFrontMark').textContent = mark;
  $('#vhsFrontStudio').textContent = studio.replace('<br>', ' ');
  $('#vhsCatNo').textContent = String(10000 + (h % 89999));

  // Wear: kept light, so the box reads clean
  d.wear = pick(['light', 'light', 'medium']);
  box.style.setProperty('--wear-x', rnd() < .5 ? 1 : -1); // so the scuffs aren't in the same spots
  box.style.setProperty('--wear-y', rnd() < .5 ? 1 : -1);
  const fade = (rnd() ** 1.5) * .6; // most are mildly faded, a few sat in a sunny window
  box.style.setProperty('--sat', (.88 - fade * .35).toFixed(2));
  box.style.setProperty('--sepia', (.08 + fade * .3).toFixed(2));
  box.style.setProperty('--bright', (.98 - fade * .1).toFixed(2));
  box.style.setProperty('--sun', (fade * .2).toFixed(2));
  d.tape = ''; // no old tape or creases: the box stays minimal
  d.crease = '';

  const img = $('#vhsPoster');
  const noArt = $('#vhsNoArt');
  const src = posterUrl(m, 400);
  const stills = $('#vhsStills');
  img.onerror = () => { img.hidden = true; noArt.textContent = m.t; stills.dataset.art = ''; fillVhsBack(m); };
  const cssUrl = (u) => `url("${u.replace(/["\\]/g, '')}")`;
  let hasBackdrop = false;
  img.onload = () => {
    img.hidden = false; noArt.textContent = '';
    if (hasBackdrop) return;
    // No backdrop: crop two "stills" from the poster
    box.style.setProperty('--still', cssUrl(img.src));
    box.dataset.still = 'poster';
    stills.dataset.art = 'yes'; fillVhsBack(m);
  };
  stills.dataset.art = '';
  box.dataset.still = '';
  // Real frames from the film when Plex has a backdrop: the left and right of it
  const bgSrc = backdropUrl(m);
  if (bgSrc) {
    const bg = new Image();
    bg.onload = () => {
      if (box.dataset.k !== String(m.k)) return; // a newer pick took the box
      hasBackdrop = true;
      box.style.setProperty('--still', cssUrl(bg.src));
      box.dataset.still = 'backdrop';
      stills.dataset.art = 'yes'; fillVhsBack(m);
    };
    bg.src = bgSrc;
  }
  img.hidden = true;
  noArt.textContent = src ? '' : m.t;
  img.removeAttribute('src');
  if (src) img.src = src;

  // The back: same sleeve colors, the body text in plain black or off-white so it reads easily
  const lum = parseInt(sleeve.slice(1, 3), 16) + parseInt(sleeve.slice(3, 5), 16) + parseInt(sleeve.slice(5, 7), 16);
  box.style.setProperty('--body', lum > 380 ? '#1c1a17' : '#ebe7dc');
  $('#vhsBackTag').textContent = m.tl || '';
  $('#vhsBackTitle').textContent = m.t;
  $('#vhsBackRating').textContent = m.r || 'NR';
  $('#vhsBackSpecs').textContent = [m.y, m.d && `${m.d} min`, 'Color', 'Hi\u2011Fi Stereo'].filter(Boolean).join(' · ');
  $('#vhsBackScores').textContent = rtLine(m);
  $('#vhsBackCredits').textContent = [
    m.dr && m.dr.length ? `Directed by ${m.dr.slice(0, 2).join(' & ')}` : '',
    m.c && m.c.length ? `Starring ${m.c.slice(0, 3).join(', ')}` : '',
  ].filter(Boolean).join(' · ');
  // A barcode made from the movie's own numbers
  const bars = seededRandom(h ^ 0x5bd1e995);
  let x = 0;
  const stops = [];
  while (x < 100) {
    const w = 1 + Math.floor(bars() * 3) * 1.2;
    const gap = 1 + Math.floor(bars() * 2) * 1.4;
    stops.push(`#111 ${x.toFixed(1)}% ${Math.min(100, x + w).toFixed(1)}%`, `transparent ${Math.min(100, x + w).toFixed(1)}% ${Math.min(100, x + w + gap).toFixed(1)}%`);
    x += w + gap;
  }
  box.style.setProperty('--bars', `linear-gradient(90deg, ${stops.join(', ')})`);
  fillVhsBack(m);
  turnVhsTo(VHS_REST + Math.round((vhsTurn - VHS_REST) / 360) * 360, { animate: false }); // a new pick shows its front
}
// Fit the summary on the back: drop the stills if it's long, then shrink the type until it all fits.
function fillVhsBack(m) {
  const sum = $('#vhsBackSum');
  const stills = $('#vhsStills');
  sum.textContent = m.s || 'No description on this tape.';
  const fits = () => sum.scrollHeight <= sum.clientHeight + 1;
  const tryFit = (lo) => {
    for (let size = 6; size >= lo; size -= .25) {
      $('#vhsBox').style.setProperty('--sum-size', `${size}cqw`);
      if (fits()) return true;
    }
    return false;
  };
  // Wrap the text around the thumb notch cut into the back's left edge, wherever it lands in the summary
  const wrapNotch = () => {
    sum.querySelectorAll('.vhs-notch-gap').forEach((el) => el.remove());
    const cq = $('#vhsBox').offsetWidth / 100;
    const back = sum.parentElement;
    const ry = 11 * cq + cq * 1.5; // the notch's half height, plus a little air
    const cy = back.clientHeight / 2 - sum.offsetTop; // its middle, measured from the summary's top
    const top = Math.max(0, cy - ry), bottom = Math.min(sum.clientHeight, cy + ry);
    if (bottom <= top) return;
    const pad = parseFloat(getComputedStyle(back).paddingLeft);
    const push = Object.assign(document.createElement('span'), { className: 'vhs-notch-gap' });
    push.style.height = `${top}px`;
    const gap = Object.assign(document.createElement('span'), { className: 'vhs-notch-gap' });
    Object.assign(gap.style, {
      clear: 'left', width: `${12 * cq - pad}px`, height: `${bottom - top}px`,
      shapeOutside: `ellipse(${11.5 * cq}px ${ry}px at ${-pad}px ${cy - top}px)`,
    });
    sum.prepend(push, gap);
  };
  stills.hidden = stills.dataset.art !== 'yes';
  wrapNotch();
  if (!tryFit(5) && !stills.hidden) { stills.hidden = true; wrapNotch(); }
  const ok = tryFit(4.2);
  sum.classList.toggle('clipped', !ok);
}

/* Drag the box sideways to spin it. Let go and it settles on its front or its back. */
const VHS_REST = 28; // the resting angle that shows the front and the spine
let vhsTurn = VHS_REST;
let vhsShown = VHS_REST; // the angle on screen right now, mid-turn included
let vhsDrag = null;
let vhsDragged = false; // the drag that just ended shouldn't also count as a tap
// Each face is shown only while it points at you. iOS Safari doesn't reliably honor
// backface-visibility on faces with layered children (the scuffs, poster), so the
// face turned away would show through mirrored. JS runs the turn so it always knows the angle.
let vhsAnim = 0;
function showVhsAngle(deg) {
  const box = $('#vhsBox');
  const a = (deg * Math.PI) / 180;
  const c = Math.cos(a), s = Math.sin(a);
  vhsShown = deg;
  box.style.setProperty('--ry', `${deg.toFixed(2)}deg`);
  box.classList.toggle('show-front', c > 0);
  box.classList.toggle('show-back', c < 0);
  box.classList.toggle('show-spine', s > 0); // the left spine faces you when turned right
  box.classList.toggle('show-side', s < 0);
  // Turned to the back, the box grows over the VCR for reading
  const back = Math.max(0, Math.min(1, (1 - Math.cos(((deg - VHS_REST) * Math.PI) / 180)) / 2));
  const w = box.offsetWidth || 1;
  const big = Math.max(1, Math.min(1.45, (document.documentElement.clientWidth - 32) / w));
  box.style.setProperty('--zoom', (1 + (big - 1) * back).toFixed(3));
  box.classList.toggle('reading', back > .5);
}
function turnVhsTo(deg, { animate = true } = {}) {
  cancelAnimationFrame(vhsAnim);
  const from = vhsTurn;
  vhsTurn = deg;
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (!animate || reduce || from === deg) { showVhsAngle(deg); return; }
  const start = performance.now();
  const dur = Math.min(800, 350 + Math.abs(deg - from) * 2);
  const ease = (t) => 1 - (1 - t) ** 3;
  const step = (now) => {
    const t = Math.min(1, (now - start) / dur);
    showVhsAngle(from + (deg - from) * ease(t));
    if (t < 1) vhsAnim = requestAnimationFrame(step);
  };
  vhsAnim = requestAnimationFrame(step);
}
const VHS_BACK = 180; // the back lies flat, facing you, so it's easy to read
// The nearest resting angle: the front (turned a little) or the back (flat)
const settleVhs = (deg) => {
  const f = VHS_REST + Math.round((deg - VHS_REST) / 360) * 360;
  const b = VHS_BACK + Math.round((deg - VHS_BACK) / 360) * 360;
  return Math.abs(deg - f) <= Math.abs(deg - b) ? f : b;
};
showVhsAngle(VHS_REST);
{
  const box = $('#vhsBox');
  box.addEventListener('pointerdown', (e) => {
    vhsDragged = false;
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    cancelAnimationFrame(vhsAnim);
    vhsTurn = vhsShown;
    vhsDrag = { id: e.pointerId, x: e.clientX, y: e.clientY, from: vhsShown, moved: false, lx: e.clientX, t: e.timeStamp, v: 0 };
  });
  box.addEventListener('pointermove', (e) => {
    const d = vhsDrag;
    if (!d || e.pointerId !== d.id) return;
    const dx = e.clientX - d.x;
    if (!d.moved) {
      if (Math.abs(e.clientY - d.y) > 10 && Math.abs(e.clientY - d.y) > Math.abs(dx)) { vhsDrag = null; return; } // scrolling
      if (Math.abs(dx) < 8) return;
      d.moved = true;
      box.setPointerCapture(e.pointerId);
      box.classList.add('dragging');
    }
    const dt = e.timeStamp - d.t;
    if (dt > 0) d.v = d.v * .3 + ((e.clientX - d.lx) / dt) * .7; // px per ms, smoothed
    d.lx = e.clientX;
    d.t = e.timeStamp;
    turnVhsTo(d.from + dx * .9, { animate: false });
  });
  const endDrag = (e) => {
    const d = vhsDrag;
    if (!d || e.pointerId !== d.id) return;
    vhsDrag = null;
    if (!d.moved) return;
    vhsDragged = true;
    box.classList.remove('dragging');
    const v = e.timeStamp - d.t > 90 ? 0 : d.v; // held still before letting go: no fling
    turnVhsTo(settleVhs(vhsTurn + Math.max(-2.5, Math.min(2.5, v)) * 220));
    if (navigator.vibrate) navigator.vibrate(10);
  };
  box.addEventListener('pointerup', endDrag);
  box.addEventListener('pointercancel', endDrag);
  box.addEventListener('keydown', (e) => {
    if (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return;
    e.preventDefault();
    turnVhsTo(settleVhs(settleVhs(vhsTurn) + (e.key === 'ArrowRight' ? 180 : -180)));
  });
}
function showVhsBox() {
  vhsSlot.inert = false;
  vhsSlot.classList.add('show');
  clearTimeout(vhsOpenTimer);
  vhsOpenTimer = setTimeout(() => vhsSlot.classList.add('open'), 450); // once it has grown open, the box may zoom past it
}
let vhsOpenTimer = 0;
function hideVhsBox() {
  const was = vhsSlot.classList.contains('show');
  vhsSlot.classList.remove('show', 'open');
  clearTimeout(vhsOpenTimer);
  vhsSlot.inert = true;
  return was;
}
$('#vhsBox').addEventListener('click', () => {
  if (vhsDragged) { vhsDragged = false; return; }
  const k = $('#vhsBox').dataset.k;
  if (k && !spinning) showResult(k);
});

$('#spinBtn').addEventListener('click', playVcr);
vcr.addEventListener('click', playVcr);
vcr.addEventListener('keydown', (e) => {
  if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); playVcr(); }
});

/* ================= Mode switch ================= */
function renderSpin() {
  $$('#modeSwitch button').forEach((b) => b.setAttribute('aria-selected', b.dataset.mode === state.wheelMode));
  $('#connectPanel').hidden = isConnected();
  renderSpinFilters();
  drawWheel();
}
$('#modeSwitch').addEventListener('click', (e) => {
  const b = e.target.closest('button[data-mode]');
  if (!b || spinning) return;
  state.wheelMode = b.dataset.mode;
  save();
  if (state.wheelMode === 'watchlist') loadWatchlist();
  $$('#modeSwitch button').forEach((x) => x.setAttribute('aria-selected', x.dataset.mode === state.wheelMode));
  reshuffle();
});
$('#connectBtn').addEventListener('click', () => openPlex());

/* ================= Result ================= */
const plexWebUrl = (m) => (plex.server
  ? `https://app.plex.tv/desktop/#!/server/${plex.server.id}/details?key=${encodeURIComponent(`/library/metadata/${m.k}`)}`
  : 'https://app.plex.tv/');

function showResult(k) {
  const m = movieByKey(k);
  if (!m) return;
  const dlg = $('#resultDialog');
  dlg.dataset.k = k;
  const poster = $('#resultPoster');
  const src = posterUrl(m, 400);
  poster.onerror = () => { poster.hidden = true; };
  poster.hidden = !src;
  poster.removeAttribute('src');
  if (src) poster.src = src;
  $('.result-label').textContent = 'Tonight it’s…';
  $('#resultName').textContent = m.t;
  $('#resultMeta').textContent = [metaLine(m, !m.rt), m.g.slice(0, 3).join(', ')].filter(Boolean).join(' · ');
  $('#resultScores').textContent = rtLine(m);
  $('#resultScores').hidden = !rtLine(m);
  const sum = $('#resultSummary');
  sum.textContent = m.s || '';
  sum.classList.remove('open');
  resultButtons(m);
  hideSimilar();
  if (!dlg.open) dlg.showModal();
  dlg.scrollTop = 0;
  // Only offer "More" when the 4-line clamp actually cut the summary off.
  $('#resultMore').hidden = sum.scrollHeight <= sum.clientHeight + 1;
}
$('#resultMore').addEventListener('click', () => {
  $('#resultSummary').classList.add('open');
  $('#resultMore').hidden = true;
});
function resultButtons(m) {
  $('#resultActions').innerHTML = `
    <button class="primary" data-res="again">◀◀ Spin again</button>
    <button data-res="similar">≈ Find similar</button>
    <button data-res="watchlist">+ Add to watchlist</button>
    <button data-res="close">Done</button>`;
}

$('#resultActions').addEventListener('click', (e) => {
  const dlg = $('#resultDialog');
  const m = movieByKey(dlg.dataset.k);
  const b = e.target.closest('[data-res]');
  if (!b) return;
  if (b.dataset.res === 'similar') { if (m) showSimilar(m); return; }
  if (b.dataset.res === 'watchlist') { if (m) addToWatchlist(m, b); return; }
  dlg.close();
  if (b.dataset.res === 'again') { reshuffle(); $('#spinBtn').click(); }
});

/* ================= Plex watchlist ================= */
// Your Plex account's watchlist lives on Plex's "Discover" service, which lets any
// website call it. It needs Plex's own id for the movie (from the plex://movie/… guid).
const DISCOVER = 'https://discover.provider.plex.tv';
const watchlistToken = () => plex.userToken || (plex.server && plex.server.token) || '';

async function discoverFetch(path, params = {}, method = 'GET') {
  const q = new URLSearchParams({
    ...params,
    'X-Plex-Product': PRODUCT,
    'X-Plex-Client-Identifier': plex.clientId,
    'X-Plex-Token': watchlistToken(),
  });
  const res = await fetch(`${DISCOVER}${path}?${q}`, {
    method, headers: { Accept: 'application/json' }, signal: AbortSignal.timeout(15000),
  });
  if (res.status === 401) throw Object.assign(new Error('signed out'), { auth: true });
  if (!res.ok) throw new Error(`Plex answered ${res.status}`);
  const text = await res.text();
  return text ? JSON.parse(text) : {};
}

// Plex's id for a movie: from its guid, or (older agent-matched movies) by title and year.
async function discoverId(m) {
  const g = /^plex:\/\/movie\/([0-9a-f]+)/i.exec(m.gu || '');
  if (g) return g[1];
  const j = await discoverFetch('/library/search', {
    query: m.t, limit: 10, searchTypes: 'movies', searchProviders: 'discover', includeMetadata: 1,
  });
  const found = [];
  for (const group of (j.MediaContainer && j.MediaContainer.SearchResults) || []) {
    for (const r of group.SearchResult || []) if (r.Metadata) found.push(r.Metadata);
  }
  const norm = (t) => String(t || '').toLowerCase().replace(/[^a-z0-9]/g, '');
  const movies = found.filter((x) => x.type === 'movie' && x.ratingKey);
  const hit = movies.find((x) => norm(x.title) === norm(m.t) && (!m.y || Math.abs((x.year || 0) - m.y) <= 1))
    || movies.find((x) => norm(x.title) === norm(m.t));
  return hit ? String(hit.ratingKey) : '';
}

// Your watchlist, matched to movies in your library: by Plex id, else by title and year.
const watchlist = { ids: new Set(), titles: new Set(), at: 0, loading: false, error: '' };
const normTitle = (t) => String(t || '').toLowerCase().replace(/[^a-z0-9]/g, '');
const plexIdOf = (gu) => (/^plex:\/\/movie\/([0-9a-f]+)/i.exec(gu || '') || [])[1] || '';
function onWatchlist(m) {
  const id = plexIdOf(m.gu);
  if (id && watchlist.ids.has(id)) return true;
  return watchlist.titles.has(`${normTitle(m.t)}|${m.y || 0}`);
}
async function loadWatchlist({ force = false } = {}) {
  if (watchlist.loading || (!force && Date.now() - watchlist.at < 5 * 60 * 1000)) return;
  if (!watchlistToken()) { watchlist.error = 'sign in to Plex first'; reshuffle(); return; }
  watchlist.loading = true;
  watchlist.error = '';
  reshuffle();
  try {
    const ids = new Set();
    const titles = new Set();
    const size = 100;
    for (let start = 0; start < 5000; start += size) {
      const j = await discoverFetch('/library/sections/watchlist/all', {
        'X-Plex-Container-Start': start, 'X-Plex-Container-Size': size, includeGuids: 1,
      });
      const mc = j.MediaContainer || {};
      const items = mc.Metadata || [];
      for (const x of items) {
        if (x.type && x.type !== 'movie') continue;
        const id = plexIdOf(x.guid) || String(x.ratingKey || '');
        if (id) ids.add(id);
        titles.add(`${normTitle(x.title)}|${x.year || 0}`);
      }
      const total = Number(mc.totalSize) || 0;
      if (items.length < size || (total && start + size >= total)) break;
    }
    watchlist.ids = ids;
    watchlist.titles = titles;
    watchlist.at = Date.now();
  } catch (e) {
    watchlist.error = e.auth ? 'Plex sign-in expired' : 'can’t reach Plex';
  } finally {
    watchlist.loading = false;
    if (!spinning) reshuffle();
    if (!$('#view-vault').hidden) renderVault();
  }
}

async function addToWatchlist(m, btn) {
  if (!watchlistToken()) { toast('Sign in to Plex first'); return; }
  btn.disabled = true;
  try {
    const id = await discoverId(m);
    if (!id) { toast('Plex couldn’t find this movie to add'); return; }
    await discoverFetch('/actions/addToWatchlist', { ratingKey: id }, 'PUT');
    watchlist.ids.add(id);
    btn.textContent = '✓ On your watchlist';
    toast('Added to your Plex watchlist');
  } catch (e) {
    btn.disabled = false;
    toast(e.auth ? 'Plex sign-in expired. Sign out and back in.' : 'Couldn’t reach Plex. Try again.');
  }
}

/* ================= Find similar (plain rules + Plex's own list, no AI) ================= */
// Plex's "similar" list for a movie, kept to movies in your library. Empty if Plex has none.
const plexSimilarCache = new Map();
async function plexSimilar(k) {
  if (plexSimilarCache.has(k)) return plexSimilarCache.get(k);
  let keys = [];
  try {
    const j = await pms(`/library/metadata/${k}/similar`, { count: 30 });
    keys = ((j.MediaContainer && j.MediaContainer.Metadata) || []).map((x) => String(x.ratingKey));
  } catch { /* fall back to our own scoring */ }
  plexSimilarCache.set(k, keys);
  return keys;
}

// Score every other movie by what it shares with this one.
function similarScore(m, o, plexRank) {
  const share = (a = [], b = []) => a.filter((x) => b.includes(x)).length;
  const g = share(m.g, o.g);
  const people = share(m.dr, o.dr) * 3 + share(m.c, o.c) * 1.5;
  if (!g && !people && plexRank < 0) return 0;
  let s = m.g.length ? (g / Math.max(m.g.length, o.g.length)) * 6 : 0;
  s += people;
  if (plexRank >= 0) s += 6 - plexRank * 0.15; // Plex's own pick, best first
  if (m.y && o.y) s += Math.max(0, 2 - Math.abs(m.y - o.y) / 10); // same era
  if (m.r && m.r === o.r) s += 0.5;
  s += (o.rt || 0) / 100; // nudge toward well-reviewed
  return s;
}

const SIMILAR_MAX = 10;
async function showSimilar(m) {
  const box = $('#resultSimilar');
  box.hidden = false;
  box.innerHTML = '<p class="footnote center">Looking for similar movies…</p>';
  const plexKeys = isConnected() ? await plexSimilar(m.k) : [];
  if ($('#resultDialog').dataset.k !== m.k) return; // moved on while waiting
  const unseenOnly = state.wheelMode === 'unwatched';
  const list = lib.movies
    .filter((o) => o.k !== m.k && (!unseenOnly || !o.w))
    .map((o) => ({ o, s: similarScore(m, o, plexKeys.indexOf(o.k)) }))
    .filter((x) => x.s > 0)
    .sort((a, b) => b.s - a.s)
    .slice(0, SIMILAR_MAX)
    .map((x) => x.o);
  box.innerHTML = `<p class="similar-head">Like ${esc(m.t)}${unseenOnly ? ' (haven’t seen)' : ''}</p>`
    + (list.length
      ? `<ul class="list movies similar-list">${list.map((o) => `<li>${movieRowHtml(o)}</li>`).join('')}</ul>`
      : '<p class="footnote center">Nothing close in your library.</p>');
  box.scrollIntoView({ behavior: 'smooth', block: 'start' });
}
function hideSimilar() {
  $('#resultSimilar').hidden = true;
  $('#resultSimilar').innerHTML = '';
}
// Tap a similar movie to make it the pick, no respin needed.
$('#resultSimilar').addEventListener('click', (e) => {
  const row = e.target.closest('[data-k]');
  if (!row) return;
  showResult(row.dataset.k);
  if (vhsSlot.classList.contains('show')) fillVhsBox(row.dataset.k); // the box follows the new pick
});

/* ================= Posters ================= */
// Plex resizes the poster for us; the image comes straight from your server.
function posterUrl(m, width = 92) {
  return plexPhoto(m.th, width, Math.round(width * 1.5));
}
// A movie's backdrop (a frame from the film), 16:9
function backdropUrl(m, width = 640) {
  return plexPhoto(m.bg, width, Math.round(width * 9 / 16));
}
function plexPhoto(path, width, height) {
  const uri = plex.server && plex.server.uri;
  if (!path || !uri) return '';
  const q = new URLSearchParams({ width, height, minSize: 1, upscale: 1, url: path, 'X-Plex-Token': plex.server.token });
  return via(`${uri}/photo/:/transcode?${q}`);
}
function logoUrl(m) {
  const uri = plex.server && plex.server.uri;
  const path = m.lg === null || m.lg === undefined ? `/library/metadata/${m.k}/clearLogo` : m.lg;
  if (!path || !uri) return '';
  const q = new URLSearchParams({ width: 360, height: 120, format: 'png', url: path, 'X-Plex-Token': plex.server.token });
  return via(`${uri}/photo/:/transcode?${q}`);
}
const thumbHtml = (m, w = 92) => {
  const src = m && posterUrl(m, w);
  return src ? `<img class="thumb" src="${esc(src)}" alt="" loading="lazy" onerror="this.replaceWith(Object.assign(document.createElement('span'),{className:'thumb-none',textContent:'🎬'}))">`
    : '<span class="thumb-none">🎬</span>';
};

/* ================= Movies tab ================= */
const fold = (s) => (s || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
const sortTitle = (m) => fold(m.st || m.t).replace(/^(the|a|an) /, '');
const byTitle = (a, b) => sortTitle(a).localeCompare(sortTitle(b));

function movieRowHtml(m) {
  const off = state.offWheel.includes(m.k);
  const tags = [
    isNew(m) ? '<span class="tag new">New</span>' : '',
    m.w ? '<span class="tag seen">Seen</span>' : '',
    off ? '<span class="tag off">Off wheel</span>' : '',
    ...m.g.slice(0, 2).map((g) => `<span class="tag">${esc(g)}</span>`),
  ].join('');
  return `<button type="button" class="movie-row ${off ? 'off' : ''}" data-k="${esc(m.k)}">${thumbHtml(m)}
    <span class="movie-text"><strong>${esc(m.t)}</strong><small>${esc(metaLine(m))}</small>
    <span class="movie-tags">${tags}</span></span></button>`;
}

const LIST_STEP = 150; // rows drawn at a time, so a big library stays quick
let listLimit = LIST_STEP;

function renderMovieList() {
  $$('#movieSort button').forEach((b) => b.setAttribute('aria-selected', b.dataset.sort === state.sort));
  renderLibStatus();
  const words = fold($('#movieFilter').value).split(/\s+/).filter(Boolean);
  let list = lib.movies.filter((m) => words.every((w) => fold(`${m.t} ${m.y || ''} ${m.g.join(' ')}`).includes(w)));
  const sorts = {
    az: byTitle,
    new: (a, b) => b.a - a.a,
    year: (a, b) => (b.y || 0) - (a.y || 0) || byTitle(a, b),
    unwatched: (a, b) => (a.w - b.w) || byTitle(a, b),
  };
  list = list.sort(sorts[state.sort] || byTitle);
  const ul = $('#movieList');
  if (!lib.movies.length) {
    ul.innerHTML = `<li class="empty">${isConnected() ? 'Loading your movies…' : 'Connect Plex (🔌 at the top) to see your movies.'}</li>`;
    return;
  }
  if (!list.length) { ul.innerHTML = `<li class="empty">Nothing matches “${esc($('#movieFilter').value.trim())}”.</li>`; return; }
  ul.innerHTML = list.slice(0, listLimit).map((m) => `<li>${movieRowHtml(m)}</li>`).join('')
    + (list.length > listLimit ? `<li><button type="button" class="more-btn" id="moreBtn">Show more (${list.length - listLimit} left)</button></li>` : '');
}
function renderLibStatus() {
  const unseen = lib.movies.filter((m) => !m.w).length;
  $('#libStatus').textContent = !isConnected() ? 'Not connected to Plex'
    : refreshing ? 'Updating from Plex…'
      : `${lib.movies.length} movies · ${unseen} unwatched · updated ${ago(lib.at)}${syncError ? ` · ⚠️ ${syncError}` : ''}`;
  $('#refreshBtn').hidden = !isConnected();
}
$('#movieFilter').addEventListener('input', () => { listLimit = LIST_STEP; renderMovieList(); });
$('#movieSort').addEventListener('click', (e) => {
  const b = e.target.closest('[data-sort]');
  if (!b) return;
  state.sort = b.dataset.sort;
  save();
  listLimit = LIST_STEP;
  renderMovieList();
});
$('#movieList').addEventListener('click', (e) => {
  if (e.target.closest('#moreBtn')) { listLimit += LIST_STEP; renderMovieList(); return; }
  const row = e.target.closest('[data-k]');
  if (row) openMovie(row.dataset.k);
});
$('#refreshBtn').addEventListener('click', () => refreshLibrary({ manual: true }));

function openMovie(k) {
  const m = movieByKey(k);
  if (!m) return;
  const dlg = $('#movieDialog');
  dlg.dataset.k = k;
  const on = !state.offWheel.includes(k);
  $('#movieBody').innerHTML = `
    <div class="movie-hero">${thumbHtml(m, 220).replace('class="thumb"', '')}
      <div><h3>${esc(m.t)}</h3><p class="footnote">${esc(metaLine(m, !m.rt))}</p>${m.rt ? `<p class="result-scores">${esc(rtLine(m))}</p>` : ''}
      <div class="movie-tags">${isNew(m) ? '<span class="tag new">New</span>' : ''}${m.w ? '<span class="tag seen">Seen</span>' : ''}
      ${m.g.map((g) => `<span class="tag">${esc(g)}</span>`).join('')}</div></div>
    </div>
    ${m.s ? `<p class="movie-summary">${esc(m.s)}</p>` : '<p></p>'}
    <label class="switch-row">On the wheel <input type="checkbox" id="movieOnWheel" ${on ? 'checked' : ''}></label>
    <div class="stack">
      <a class="btn plex" href="${plexWebUrl(m)}" target="_blank" rel="noopener">▶ Open in Plex</a>
    </div>`;
  if (!dlg.open) dlg.showModal();
}
$('#movieBody').addEventListener('change', (e) => {
  if (e.target.id !== 'movieOnWheel') return;
  const k = $('#movieDialog').dataset.k;
  state.offWheel = state.offWheel.filter((x) => x !== k);
  if (!e.target.checked) state.offWheel.push(k);
  save();
  wheelSample = null;
  renderMovieList();
});
/* ================= The Vault ================= */
// The whole library as tapes on video-store shelves: one shelf per genre, A–Z along each.
// Each spine is drawn from the movie's own seed, in the same colors and studio as its VHS box.
const VAULT_MIN_SHELF = 3; // a genre with fewer tapes than this doesn't get its own shelf
const SPINE_ACCENTS = ['#c8102e', '#e8b923', '#b3121b', '#e8c547', '#f1d38a', '#1c1c1c', '#d9c27a', '#3fa9f5', '#0d3b8c', '#ff6f3c', '#3b2414'];
// [size px, uppercase] for spine typefaces .vf0–.vf11
const SPINE_FONTS = [[15, true], [15, true], [15, true], [14, false], [12, true], [14, false], [15, true], [12, false], [13, true], [14, false], [13, true], [13, true]];
const isDark = (hex) => parseInt(hex.slice(1, 3), 16) + parseInt(hex.slice(3, 5), 16) + parseInt(hex.slice(5, 7), 16) < 300;
const spineRating = (r) => {
  const x = String(r || '').split('/').pop().trim();
  return !x || /not rated|unrated/i.test(x) ? 'NR' : x.slice(0, 6);
};

// Each movie goes on its best-fitting shelf: its main (first) genre, unless that genre is too
// rare to fill a shelf; then its next genre that has a real shelf. Anything left is "Other".
function vaultShelves(movies) {
  const main = new Map();
  for (const m of movies) if (m.g[0]) main.set(m.g[0], (main.get(m.g[0]) || 0) + 1);
  const shelves = new Map();
  for (const m of movies) {
    const g = m.g.find((x) => (main.get(x) || 0) >= VAULT_MIN_SHELF) || 'Other';
    if (!shelves.has(g)) shelves.set(g, []);
    shelves.get(g).push(m);
  }
  return [...shelves.entries()]
    .map(([g, list]) => [g, list.sort(byTitle)])
    .sort((a, b) => (a[0] === 'Other') - (b[0] === 'Other') || b[1].length - a[1].length || a[0].localeCompare(b[0]));
}

function spineHtml(m) {
  const h = [...String(m.k)].reduce((a, c) => (a * 31 + c.charCodeAt(0)) >>> 0, 7);
  const rnd = seededRandom(h);
  const [mark, studio] = STUDIOS[Math.floor(rnd() * STUDIOS.length)]; // same first draw as the VHS box
  const [a, ink] = SLEEVES[h % SLEEVES.length];
  // The rest comes from a second stream, so the box's own wear doesn't shift
  const r = seededRandom(h ^ 0x5bd1e995);
  const pick = (l) => l[Math.floor(r() * l.length)];
  let b = SPINE_ACCENTS[(h >>> 5) % SPINE_ACCENTS.length];
  if (b.toLowerCase() === a.toLowerCase()) b = ink;
  const fi = Math.floor(r() * SPINE_FONTS.length);
  const [size, upper] = SPINE_FONTS[fi];
  const layout = pick(isDark(a) ? ['band', 'band', 'rule', 'art', 'art', 'stripes', 'frame'] : ['band', 'band', 'rule', 'stripes', 'frame']);
  const vars = [`--a:${a}`, `--b:${b}`, `--c:${pick(['#c84a1a', '#2a6fb0', '#7a1f6b', '#c79a2a'])}`, `--ink:${ink}`,
    `--bi:${isDark(b) ? '#f2efe6' : '#111'}`,
    `--wx:${r() < .5 ? -1 : 1}`, `--wy:${r() < .5 ? -1 : 1}`, `--wo:${(.3 + r() * .6).toFixed(2)}`,
    `--sun:${r() < .25 ? (.06 + r() * .1).toFixed(2) : 0}`, `--gy:${Math.round(25 + r() * 40)}%`,
    `--edge:${(.15 + r() * .45).toFixed(2)}`];
  const logo = `<span class="vlt-logo"><span class="vlt-mk">${mark}</span><span class="vlt-st">${studio}</span></span>`;
  const lg = logoUrl(m);
  const ttl = `<span class="vlt-tw"><span class="vlt-ttl vf${fi}" data-fs="${size}" style="font-size:${size}px">${esc(upper ? m.t.toUpperCase() : m.t)}</span>`
    + (lg ? `<img class="vlt-lg" data-src="${esc(lg)}" data-key="${esc(logoKey(m))}" alt="" decoding="async">` : '')
    + '</span>';
  const foot = `<span class="vlt-foot"><span class="vlt-rating">${esc(spineRating(m.r))}</span><span class="vlt-vhs">VHS</span><span class="vlt-cat">${10000 + (h % 89999)}</span></span>`;
  const inner = {
    band: `<span class="vlt-band">${logo}</span>${ttl}${foot}`,
    rule: `${logo}<span class="vlt-r"></span>${ttl}<span class="vlt-r lo"></span>${foot}`,
    art: `${logo}${ttl}${foot}`,
    stripes: `<span class="vlt-s"></span>${logo}${ttl}<span class="vlt-s lo"></span>${foot}`,
    frame: `${logo}${ttl}${foot}`,
  }[layout];
  // Store stickers: new arrivals get NEW RELEASE, your Plex watchlist gets a staff pick
  let stk = '';
  if (r() < .45) stk += `<span class="vlt-stk vlt-barcode" style="--rot:${(r() * 3 - 1.5).toFixed(1)}deg"><span></span></span>`;
  if (r() < .3) stk += `<span class="vlt-stk vlt-dot" style="--dc:${pick(['#ff3fa4', '#39ff6a', '#ffb000', '#ff4b2b'])}"></span>`;
  if (isNew(m)) stk += '<span class="vlt-stk vlt-new">NEW<br>RELEASE</span>';
  else if (onWatchlist(m)) stk += '<span class="vlt-stk vlt-staff">Staff<br>pick!</span>';
  const crease = r() < .3 ? `<span class="vlt-crease" style="--cy:${Math.round(30 + r() * 120)}px;--cr:${(r() * 6 - 3).toFixed(1)}deg"></span>` : '';
  const cls = `vlt-tape${m.w ? ' seen' : ''}${h % 11 === 3 ? ' lean' : ''}${isDark(a) ? '' : ' light'}`;
  return `<div class="${cls}${lg ? ' lg-wait' : ''}" role="button" tabindex="0" data-k="${esc(m.k)}" aria-label="${esc(m.t)}" style="--h:${183 + Math.round(r() * 2)}px">`
    + `<div class="vlt-sp L-${layout}" style="${vars.join(';')}">${inner}${crease}${stk}</div></div>`;
}

// Title logos are saved on the phone for good, so after the first time they show at once.
// Saved under the movie and its logo's Plex path (which changes when Plex gets a new logo),
// not under the server's address, so a different connection doesn't mean downloading again.
// New ones download as their tapes come into view, a few at a time (through the Plex relay each
// takes about a second, and dozens at once time out); a failed one is tried twice more.
// The ones not yet seen trickle in behind them, two at a time, so in the end every tape has its logo;
// the Vault header counts them and says when they're all set.
const LOGO_STORE = 'rental-roulette-logos'; // old name kept on purpose (saved logos on phones); sw.js leaves this one alone when it updates
const LOGO_AT_ONCE = 4;
const logoKey = (m) => `${location.origin}/__logo/${encodeURIComponent(m.k)}?p=${encodeURIComponent(m.lg || 'clearLogo')}`;
const logoBlobs = new Map(); // key -> object URL, so a redraw reuses them
const logoStore = ('caches' in window) ? caches.open(LOGO_STORE).catch(() => null) : Promise.resolve(null);
if (navigator.storage && navigator.storage.persist) navigator.storage.persist().catch(() => {}); // ask iOS not to clear it
const logoQueue = [];
const logoLater = []; // not on screen yet: downloaded in the background when nothing seen is waiting
const LOGO_LATER_AT_ONCE = 2;
let logosLoading = 0;
// Every tape with a logo to show, and which of them are settled (on the tape, or Plex has none, or it gave up)
const logoTally = { keys: new Set(), done: new Set(), failed: new Set(), downloaded: 0, told: false };
function logoSettled(key, failed) {
  if (!key || !logoTally.keys.has(key)) return;
  logoTally.done.add(key);
  if (failed) logoTally.failed.add(key); else logoTally.failed.delete(key);
  showLogoTally();
}
function showLogoTally() {
  const el = $('#vaultLogos');
  const all = logoTally.keys.size;
  const done = logoTally.done.size;
  const failed = logoTally.failed.size;
  const finished = all > 0 && done >= all;
  el.classList.toggle('done', finished && !failed);
  if (!all) el.textContent = '';
  else if (!finished) el.textContent = `logos ${done} of ${all}`;
  else el.textContent = failed ? `logos set · ${failed} wouldn’t load` : 'all logos set ✓';
  // Say so once, when this visit had to download some (not when they all came off the phone)
  if (finished && logoTally.downloaded && !logoTally.told) {
    logoTally.told = true;
    toast(failed ? `Vault logos done · ${failed} wouldn’t load` : 'All Vault logos are set');
  }
}
const logoSeen = new IntersectionObserver((entries) => {
  for (const e of entries) {
    if (!e.isIntersecting) continue;
    logoSeen.unobserve(e.target);
    if (e.target.dataset.q) continue; // already on its way in the background
    e.target.dataset.q = '1';
    logoQueue.push(e.target);
  }
  nextLogo();
}, { rootMargin: '150px' });

function showLogo(img, url) {
  const key = img.dataset.key;
  img.onload = () => {
    const wait = img.closest('.vlt-tape');
    if (img.naturalWidth < 40 || img.naturalHeight < 10) img.remove(); // a tiny or blank image doesn't count
    else img.closest('.vlt-sp').classList.add('has-logo');
    if (wait) wait.classList.remove('lg-wait');
    logoSettled(key);
  };
  img.onerror = () => { const t = img.closest('.vlt-tape'); if (t) t.classList.remove('lg-wait'); img.remove(); logoSettled(key); };
  img.src = url;
}
// After drawing the shelves: saved logos go straight on; the rest wait for their tape to be seen.
async function placeLogos(box) {
  const store = await logoStore;
  const imgs = $$('.vlt-lg', box);
  const keys = new Set();
  logoTally.keys = new Set(imgs.map((i) => i.dataset.key));
  for (const k of [...logoTally.done]) if (!logoTally.keys.has(k)) logoTally.done.delete(k);
  for (const k of [...logoTally.failed]) if (!logoTally.keys.has(k)) logoTally.failed.delete(k);
  if (logoTally.done.size < logoTally.keys.size) logoTally.told = false; // new movies with logos to fetch
  showLogoTally();
  await Promise.all(imgs.map(async (img) => {
    const key = img.dataset.key;
    keys.add(key);
    let url = logoBlobs.get(key);
    if (!url && store) {
      const hit = await store.match(key).catch(() => null);
      if (hit) { url = URL.createObjectURL(await hit.blob()); logoBlobs.set(key, url); }
    }
    if (!img.isConnected) return;
    if (url) { showLogo(img, url); return; }
    img.closest('.vlt-tape').classList.remove('lg-wait'); // typed title until it downloads
    logoSeen.observe(img);
    logoLater.push(img);
  }));
  nextLogo(); // start on the ones off screen
  // Forget logos of movies that have left the library
  if (store && imgs.length) {
    for (const req of await store.keys()) if (!keys.has(req.url)) store.delete(req);
  }
}
function nextLogo() {
  while (logosLoading < LOGO_AT_ONCE) {
    let img = logoQueue.shift();
    if (!img) {
      // Nothing on screen waiting: take an unseen one, leaving room for tapes scrolled to
      if (logosLoading >= LOGO_LATER_AT_ONCE) break;
      do img = logoLater.shift(); while (img && (img.dataset.q || !img.isConnected));
      if (!img) break;
      img.dataset.q = '1';
      logoSeen.unobserve(img);
    }
    if (!img.isConnected) continue; // the shelves were redrawn meanwhile
    logosLoading++;
    downloadLogo(img).finally(() => { logosLoading--; nextLogo(); });
  }
}
async function downloadLogo(img) {
  const key = img.dataset.key;
  try {
    const res = await fetch(img.dataset.src, { cache: 'no-store' });
    if (!res.ok) throw new Error(res.status);
    const blob = await res.blob();
    if (!/^image\//.test(blob.type)) throw new Error('not an image');
    const store = await logoStore;
    if (store) store.put(key, new Response(blob, { headers: { 'Content-Type': blob.type } })).catch(() => {});
    const url = URL.createObjectURL(blob);
    logoBlobs.set(key, url);
    logoTally.downloaded++;
    if (img.isConnected) showLogo(img, url);
  } catch (e) {
    if (String(e.message) === '404') { img.remove(); logoSettled(key); return; } // Plex has no logo for this one
    const tries = (+img.dataset.tries || 0) + 1;
    img.dataset.tries = tries;
    if (tries <= 2) setTimeout(() => { if (img.isConnected) { logoQueue.push(img); nextLogo(); } }, tries * 3000);
    else logoSettled(key, true); // gave up for now; the next visit tries again
  }
}

// Shrink each title to fit its spine; a long one goes to two lines, like real sleeves.
// Measures everything at once (a few layout passes in all, not one per tape).
function fitSpineTitles(root) {
  const els = $$('.vlt-ttl', root);
  const ratio = (el) => Math.min(el.clientHeight / Math.max(1, el.scrollHeight), el.clientWidth / Math.max(1, el.scrollWidth));
  const fixes = els.map((el) => [el, ratio(el)]).filter(([, q]) => q < .99);
  const two = [];
  for (const [el, q] of fixes) {
    const fs = Math.floor(+el.dataset.fs * q * 2) / 2;
    if (fs >= 10) el.style.fontSize = `${fs}px`;
    else { el.classList.add('two'); el.style.fontSize = `${Math.min(+el.dataset.fs, 11)}px`; two.push(el); }
  }
  const twoFix = two.map((el) => [el, ratio(el)]);
  for (const [el, q] of twoFix) if (q < .99) el.style.fontSize = `${Math.max(6, Math.floor(parseFloat(el.style.fontSize) * q * 2) / 2)}px`;
}

let vaultDrawn = '';
let vaultWatchlistTry = 0;
function renderVault() {
  const box = $('#vaultShelves');
  const n = lib.movies.length;
  $('#vaultCount').textContent = n ? `${n} tape${n === 1 ? '' : 's'}` : '';
  if (!n) {
    vaultDrawn = '';
    logoTally.keys = new Set();
    showLogoTally();
    box.innerHTML = `<p class="empty">${isConnected() ? 'Loading your movies…' : 'Connect Plex to stock the shelves.'}</p>`;
    return;
  }
  // For the staff-pick stickers; at most one try every 5 minutes, so a failed load can't loop
  if (Date.now() - vaultWatchlistTry > 5 * 60 * 1000) { vaultWatchlistTry = Date.now(); loadWatchlist(); }
  const sig = `${watchlist.ids.size}|${watchlist.titles.size}|${lib.movies.map((m) => `${m.k}:${m.t}:${m.w}:${m.a}:${m.lg ? 1 : 0}:${m.g.join(',')}`).join('|')}`;
  if (sig === vaultDrawn) return; // already on the shelves
  vaultDrawn = sig;
  closeVaultPeek();
  box.innerHTML = vaultShelves(lib.movies).map(([g, list]) => `<section class="vlt-shelf">
    <div class="vlt-sign"><span class="vlt-sign-lbl">${esc(g)}</span><small>${list.length} tape${list.length === 1 ? '' : 's'} ›</small></div>
    <div class="vlt-bay"><div class="vlt-row">${list.map(spineHtml).join('')}</div>
    <div class="vlt-board"><span class="vlt-chan">${esc(g)} · A–Z</span><span class="vlt-chan price">3 DAY</span></div></div></section>`).join('');
  fitSpineTitles(box);
  logoQueue.length = 0;
  logoLater.length = 0;
  placeLogos(box);
}

// Tap a tape: it slides up off the shelf and its card shows below
let vaultPulled = null;
function closeVaultPeek() {
  if (vaultPulled) vaultPulled.classList.toggle('pulled', false);
  vaultPulled = null;
  $('#vaultPeek').hidden = true;
}
function pullTape(el) {
  if (vaultPulled === el) { closeVaultPeek(); return; }
  const m = movieByKey(el.dataset.k);
  if (!m) return;
  if (vaultPulled) vaultPulled.classList.toggle('pulled', false);
  vaultPulled = el;
  el.classList.add('pulled');
  $('#vaultPeekArt').innerHTML = thumbHtml(m, 160);
  $('#vaultPeekTitle').textContent = m.t;
  $('#vaultPeekMeta').textContent = metaLine(m);
  $('#vaultPeekPlex').href = plexWebUrl(m);
  $('#vaultPeek').hidden = false;
}
$('#vaultShelves').addEventListener('click', (e) => {
  const t = e.target.closest('.vlt-tape');
  if (t) pullTape(t);
});
$('#vaultShelves').addEventListener('keydown', (e) => {
  const t = e.target.closest('.vlt-tape');
  if (t && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); pullTape(t); }
});
$('#vaultPeekClose').addEventListener('click', closeVaultPeek);
$('#vaultPeekInfo').addEventListener('click', () => {
  const k = vaultPulled && vaultPulled.dataset.k;
  if (k) openMovie(k);
});

/* ================= Plex ================= */
// Everything here talks straight from this phone to plex.tv and your own server.
// No relay, no AI, nothing to pay for.
const PRODUCT = 'Flick Pick';
const PLEX_TV = 'https://plex.tv/api/v2';

async function fetchJson(url, { method = 'GET', timeout = 15000 } = {}) {
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), timeout);
  try {
    const res = await fetch(url, { method, headers: { Accept: 'application/json' }, signal: ctl.signal });
    if (res.status === 401) throw Object.assign(new Error('Plex said no (signed out?)'), { auth: true });
    if (!res.ok) throw new Error(`Plex answered ${res.status}`);
    return await res.json();
  } finally {
    clearTimeout(timer);
  }
}

// plex.tv account calls. Plex's ids go in the query, so the browser sends a simple request.
function plexTv(path, { method = 'GET', token = plex.userToken, params = {} } = {}) {
  const q = new URLSearchParams({
    'X-Plex-Product': PRODUCT,
    'X-Plex-Client-Identifier': plex.clientId,
    'X-Plex-Device-Name': 'Flick Pick',
    ...params,
  });
  if (token) q.set('X-Plex-Token', token);
  return fetchJson(`${PLEX_TV}/${path}?${q}`, { method });
}

/* --- The relay --- */
// Plex servers only let Plex's own website (and localhost) read from them in a browser.
// So when the app runs from GitHub Pages, calls to your server go through a tiny free
// Cloudflare Worker (relay/worker.js) that passes them along. On localhost we talk direct.
const RELAY_URL = 'https://movie-spinner-relay.dinnerspinner.workers.dev';
const useRelay = !['localhost', '127.0.0.1'].includes(location.hostname);
const via = (url) => (useRelay ? `${RELAY_URL}/pms?u=${encodeURIComponent(url)}` : url);

/* --- Finding a way to reach the server --- */
// Plex lists several addresses for a server (home network, internet, Plex relay).
// We try them all at once and keep the first that answers.
// Through the relay only internet addresses work (it can't see inside your home network).
const pageIsHttps = location.protocol === 'https:';
function usableConns(server) {
  return server.conns.filter((c) => (useRelay
    ? !c.local && /^https:\/\/[^/]+\.plex\.direct(:\d+)?$/.test(c.uri)
    : !pageIsHttps || c.uri.startsWith('https:')))
    .sort((a, b) => (a.relay - b.relay) || (b.local - a.local));
}
async function probe(uri, id, timeout) {
  const j = await fetchJson(via(`${uri}/identity`), { timeout });
  const got = j.MediaContainer && j.MediaContainer.machineIdentifier;
  if (id && got && got !== id) throw new Error('different server');
  return { uri, id: got };
}
// Ask plex.tv for the server's current addresses (they change, e.g. when Relay or Remote Access is turned on).
async function freshConns(server) {
  try {
    const res = await plexTv('resources', { params: { includeHttps: 1, includeRelay: 1 } });
    const r = res.find((x) => x.clientIdentifier === server.id);
    if (r) server.conns = (r.connections || []).map((c) => ({ uri: c.uri, local: c.local ? 1 : 0, relay: c.relay ? 1 : 0 }));
  } catch (e) { /* keep the saved list */ }
}
async function findConnection(server) {
  if (server.uri) {
    try { return (await probe(server.uri, server.id, 4000)).uri; } catch (e) { /* try the rest */ }
  }
  if (plex.userToken) await freshConns(server);
  const conns = usableConns(server);
  if (!conns.length) throw new Error(useRelay ? NOT_REACHABLE : 'No address for this server');
  try {
    return (await Promise.any(conns.map((c) => probe(c.uri, server.id, 12000)))).uri;
  } catch (e) {
    throw new Error(useRelay ? NOT_REACHABLE : 'Can’t reach your Plex server right now');
  }
}
const NOT_REACHABLE = 'Can’t reach your Plex server from outside your home. In Plex settings, turn on Remote Access, or under Network turn on “Enable Relay”';
let connChecked = false; // found a working address this session
async function serverUri() {
  if (connChecked && plex.server.uri) return plex.server.uri;
  plex.server.uri = await findConnection(plex.server);
  connChecked = true;
  savePlex();
  return plex.server.uri;
}

// A call to your Plex server. If the saved address stops answering (say, you left home), find another.
async function pms(path, params = {}) {
  const q = new URLSearchParams({ ...params, 'X-Plex-Token': plex.server.token }).toString();
  try {
    return await fetchJson(via(`${await serverUri()}${path}?${q}`), { timeout: 30000 });
  } catch (e) {
    if (e.auth || !connChecked) throw e;
    connChecked = false;
    return fetchJson(via(`${await serverUri()}${path}?${q}`), { timeout: 30000 });
  }
}

/* --- Reading the movies --- */
// Plex gives scores out of 10 with an image saying where they came from.
function rtScores(x) {
  const isRt = (img) => String(img || '').startsWith('rottentomatoes');
  const pct = (v) => Math.round(Number(v) * 10) || 0;
  let rt = isRt(x.ratingImage) ? pct(x.rating) : 0;
  let ra = isRt(x.audienceRatingImage) ? pct(x.audienceRating) : 0;
  for (const r of x.Rating || []) { // newer servers also list them like this
    if (!isRt(r.image)) continue;
    if (r.type === 'critic' && !rt) rt = pct(r.value);
    if (r.type === 'audience' && !ra) ra = pct(r.value);
  }
  return { rt, ra };
}
// The movie's real title logo, a see-through image newer Plex servers keep for each movie.
// '' when the server lists its images and there's no logo; null when it doesn't list them (then just try).
function logoPath(x) {
  if (!Array.isArray(x.Image)) return null;
  const im = x.Image.find((i) => i.type === 'clearLogo');
  return (im && im.url) || '';
}
function toMovie(x, section) {
  return {
    k: String(x.ratingKey),
    gu: x.guid || '',
    t: x.title || 'Untitled',
    st: x.titleSort || '',
    y: x.year || 0,
    d: x.duration ? Math.round(x.duration / 60000) : 0,
    r: x.contentRating || '',
    g: (x.Genre || []).map((g) => g.tag),
    dr: (x.Director || []).map((p) => p.tag),
    c: (x.Role || []).slice(0, 5).map((p) => p.tag),
    w: x.viewCount > 0 ? 1 : 0,
    a: x.addedAt || 0,
    ar: Number(x.audienceRating || x.rating) || 0,
    ...rtScores(x),
    s: x.summary || '',
    tl: x.tagline || '',
    th: x.thumb || '',
    bg: x.art || '', // the backdrop, for the stills on the back of the box
    lg: logoPath(x),
    sec: section,
  };
}

let refreshing = false;
let syncError = '';
async function refreshLibrary({ manual = false } = {}) {
  if (!isConnected() || refreshing) return;
  refreshing = true;
  renderLibStatus();
  renderPlexOn();
  try {
    const before = new Set(lib.movies.map((m) => m.k));
    const movies = [];
    for (const key of plex.sections) {
      const j = await pms(`/library/sections/${key}/all`, { type: 1, includeGuids: 0 });
      for (const x of (j.MediaContainer && j.MediaContainer.Metadata) || []) movies.push(toMovie(x, key));
    }
    const added = before.size ? movies.filter((m) => !before.has(m.k)) : [];
    try { lib.hol = await loadHolidayCollections(plex.sections); } catch (e) { /* keep the last ones */ }
    holidaySets = null;
    lib.movies = movies;
    lib.at = Date.now();
    saveLib();
    syncError = '';
    // Forget "off the wheel" picks for movies that left the library.
    const keys = new Set(movies.map((m) => m.k));
    state.offWheel = state.offWheel.filter((k) => keys.has(k));
    save();
    if (added.length === 1) toast(`New in Plex: ${added[0].t}`);
    else if (added.length > 1) toast(`${added.length} new movies from Plex`);
    else if (manual) toast(`${movies.length} movies, all up to date`);
    if (!spinning) wheelSample = null;
  } catch (e) {
    syncError = e.message === 'Failed to fetch' ? 'Can’t reach Plex' : e.message;
    if (manual) toast(syncError);
  } finally {
    refreshing = false;
    refreshViews();
  }
}

function refreshViews() {
  renderLibStatus();
  renderPlexBtn();
  renderPlexOn();
  const tab = ($$('.tabbar button').find((b) => b.getAttribute('aria-selected') === 'true') || {}).dataset;
  if (tab && tab.tab === 'library') renderMovieList();
  if (tab && tab.tab === 'vault') renderVault();
  if (!spinning) renderSpin();
}

// Stay current: on open, when you come back to the app, and every few minutes while it's open.
const REFRESH_EVERY_MS = 5 * 60 * 1000;
const REFRESH_ON_RETURN_MS = 60 * 1000;
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState !== 'visible') return;
  if (pendingPin) checkPin();
  if (Date.now() - lib.at > REFRESH_ON_RETURN_MS) refreshLibrary();
});
setInterval(() => {
  if (document.visibilityState === 'visible') refreshLibrary();
}, REFRESH_EVERY_MS);

/* --- Sign in with Plex (PIN flow: you approve this app on Plex's own sign-in page) --- */
let pendingPin = null; // { id, code, at }
let pinPoll = 0;

async function preparePin() {
  const btn = $('#plexSignInBtn');
  btn.disabled = true;
  $('#plexSignInStatus').textContent = '';
  try {
    const pin = await plexTv('pins', { method: 'POST', token: '', params: { strong: 'true' } });
    pendingPin = { id: pin.id, code: pin.code, at: Date.now() };
    btn.disabled = false;
  } catch (e) {
    $('#plexSignInStatus').textContent = 'Couldn’t reach plex.tv. Check your connection and try again.';
  }
}
function authUrl(pin) {
  const q = new URLSearchParams({
    clientID: plex.clientId,
    code: pin.code,
    'context[device][product]': PRODUCT,
    forwardUrl: new URL('auth-done.html', location.href).href,
  });
  return `https://app.plex.tv/auth#?${q}`;
}
$('#plexSignInBtn').addEventListener('click', () => {
  if (!pendingPin) return;
  // Opened right in the tap, so the phone doesn't block it as a pop-up.
  window.open(authUrl(pendingPin), '_blank');
  $('#plexSignInStatus').textContent = 'Approve Flick Pick on the Plex page, then come back here.';
  clearInterval(pinPoll);
  pinPoll = setInterval(checkPin, 2000);
});
async function checkPin() {
  if (!pendingPin) { clearInterval(pinPoll); return; }
  if (Date.now() - pendingPin.at > 14 * 60 * 1000) { // Plex PINs expire
    clearInterval(pinPoll);
    pendingPin = null;
    if ($('#plexDialog').open && !plex.userToken) preparePin();
    return;
  }
  try {
    const pin = await plexTv(`pins/${pendingPin.id}`, { token: '' });
    if (!pin.authToken) return;
    clearInterval(pinPoll);
    pendingPin = null;
    plex.userToken = pin.authToken;
    savePlex();
    if (!$('#plexDialog').open) $('#plexDialog').showModal();
    showServerPicker();
  } catch (e) { /* keep waiting */ }
}

/* --- Choosing a server and its movie libraries --- */
let servers = [];       // from plex.tv
let pick = { server: null, sections: [], sectionList: [] };

async function showServerPicker() {
  renderPlexStep('pick');
  $('#plexServers').innerHTML = '<p class="footnote center">Finding your servers…</p>';
  $('#plexSections').innerHTML = '';
  $('#plexPickSave').disabled = true;
  $('#plexPickStatus').textContent = '';
  try {
    const res = await plexTv('resources', { params: { includeHttps: 1, includeRelay: 1 } });
    servers = res.filter((r) => (r.provides || '').split(',').includes('server')).map((r) => ({
      id: r.clientIdentifier,
      name: r.name,
      owned: !!r.owned,
      token: r.accessToken || plex.userToken,
      conns: (r.connections || []).map((c) => ({ uri: c.uri, local: c.local ? 1 : 0, relay: c.relay ? 1 : 0 })),
      online: r.presence !== false,
    }));
  } catch (e) {
    $('#plexServers').innerHTML = `<p class="footnote center">${e.auth ? 'Your Plex sign-in expired. Sign out and back in.' : 'Couldn’t reach plex.tv. Try again in a moment.'}</p>`;
    return;
  }
  if (!servers.length) {
    $('#plexServers').innerHTML = '<p class="footnote center">No Plex servers on this account.</p>';
    return;
  }
  servers.sort((a, b) => b.owned - a.owned);
  const current = plex.server && servers.find((s) => s.id === plex.server.id);
  renderServers();
  choosePickServer((current || servers[0]).id);
}
function renderServers() {
  $('#plexServers').innerHTML = servers.map((s) => `<button type="button" class="choice ${pick.server && pick.server.id === s.id ? 'on' : ''}" data-server="${esc(s.id)}">
    <input type="radio" tabindex="-1" ${pick.server && pick.server.id === s.id ? 'checked' : ''}>
    <span>${esc(s.name)}<small>${s.owned ? 'Your server' : 'Shared with you'}${s.online ? '' : ' · offline'}</small></span></button>`).join('');
}
$('#plexServers').addEventListener('click', (e) => {
  const b = e.target.closest('[data-server]');
  if (b) choosePickServer(b.dataset.server);
});

async function choosePickServer(id) {
  const s = servers.find((x) => x.id === id);
  pick = { server: { ...s, uri: '' }, sections: [], sectionList: [] };
  renderServers();
  $('#plexSections').innerHTML = '<p class="footnote center">Connecting to the server…</p>';
  $('#plexPickSave').disabled = true;
  $('#plexPickStatus').textContent = '';
  try {
    pick.server.uri = await findConnection(pick.server);
    const q = new URLSearchParams({ 'X-Plex-Token': pick.server.token });
    const j = await fetchJson(via(`${pick.server.uri}/library/sections?${q}`));
    if (pick.server.id !== id) return; // tapped another server meanwhile
    pick.sectionList = ((j.MediaContainer && j.MediaContainer.Directory) || [])
      .filter((d) => d.type === 'movie').map((d) => ({ key: String(d.key), title: d.title }));
    const keep = plex.server && plex.server.id === id ? plex.sections : [];
    pick.sections = pick.sectionList.map((d) => d.key).filter((k) => !keep.length || keep.includes(k));
    renderSections();
  } catch (e) {
    if (pick.server.id !== id) return;
    $('#plexSections').innerHTML = `<p class="footnote center">${esc(e.message === 'Failed to fetch' ? 'Can’t reach this server' : e.message)}.
</p>
      <button type="button" class="secondary" data-retry="${esc(id)}">Try again</button>`;
  }
}
function renderSections() {
  if (!pick.sectionList.length) {
    $('#plexSections').innerHTML = '<p class="footnote center">This server has no movie libraries.</p>';
    $('#plexPickSave').disabled = true;
    return;
  }
  $('#plexSections').innerHTML = pick.sectionList.map((d) => {
    const on = pick.sections.includes(d.key);
    return `<button type="button" class="choice ${on ? 'on' : ''}" data-section="${esc(d.key)}">
      <input type="checkbox" tabindex="-1" ${on ? 'checked' : ''}><span>${esc(d.title)}</span></button>`;
  }).join('');
  $('#plexPickSave').disabled = !pick.sections.length;
}
$('#plexSections').addEventListener('click', (e) => {
  const r = e.target.closest('[data-retry]');
  if (r) { choosePickServer(r.dataset.retry); return; }
  const b = e.target.closest('[data-section]');
  if (!b) return;
  const k = b.dataset.section;
  pick.sections = pick.sections.includes(k) ? pick.sections.filter((x) => x !== k) : [...pick.sections, k];
  renderSections();
});
$('#plexPickSave').addEventListener('click', async () => {
  const changedServer = !plex.server || plex.server.id !== pick.server.id;
  const { id, name, token, conns, uri } = pick.server;
  plex.server = { id, name, token, conns, uri };
  plex.sections = pick.sections.slice();
  savePlex();
  connChecked = true;
  if (changedServer) { lib.movies = []; lib.at = 0; saveLib(); }
  renderPlexStep('on');
  refreshViews();
  await refreshLibrary();
  if (!syncError) toast(`${lib.movies.length} movies loaded from Plex 🎬`);
});

/* --- Or connect by address and token --- */
$('#plexManualForm').addEventListener('submit', async (e) => {
  e.preventDefault();
  const status = $('#plexSignInStatus');
  let url = $('#plexManualUrl').value.trim().replace(/\/+$/, '');
  const token = $('#plexManualToken').value.trim();
  if (!url || !token) { status.textContent = 'Enter both the address and the token.'; return; }
  if (!/^https?:\/\//i.test(url)) url = `${pageIsHttps ? 'https' : 'http'}://${url}`;
  if (pageIsHttps && url.startsWith('http:')) { status.textContent = 'The address needs to start with https://'; return; }
  if (useRelay && !/\.plex\.direct(:\d+)?$/.test(new URL(url).host)) { status.textContent = 'Use the server’s https://….plex.direct:port address (from Plex).'; return; }
  status.textContent = 'Connecting…';
  try {
    const { id } = await probe(url, '', 8000);
    servers = [{ id, name: new URL(url).hostname, owned: true, token, conns: [{ uri: url, local: 1, relay: 0 }], online: true }];
    status.textContent = '';
    renderPlexStep('pick');
    choosePickServer(id);
  } catch (err) {
    status.textContent = 'Couldn’t reach a Plex server at that address.';
  }
});

/* --- The Plex sheet --- */
function renderPlexStep(step) {
  $('#plexSignIn').hidden = step !== 'signin';
  $('#plexPick').hidden = step !== 'pick';
  $('#plexOn').hidden = step !== 'on';
  $('#plexAccount').hidden = step === 'signin' || !(plex.userToken || plex.server);
  if (!$('#plexAccount').hidden) showAccountName();
}
// Which Plex account this phone is signed in as, so a wrong sign-in is easy to spot.
let accountName = '';
async function showAccountName() {
  const el = $('#plexAccountName');
  el.textContent = accountName ? `Signed in as ${accountName}` : '';
  if (accountName || !plex.userToken) return;
  try {
    const u = await plexTv('user');
    accountName = u.username || u.title || u.email || '';
    if (accountName) el.textContent = `Signed in as ${accountName}`;
  } catch (e) { /* the name is just a nicety */ }
}
function renderPlexOn() {
  if (!plex.server) return;
  $('#plexOnServer').textContent = plex.server.name;
  $('#plexOnInfo').textContent = refreshing ? 'Updating from Plex…'
    : `${lib.movies.length} movies · updated ${ago(lib.at)}${syncError ? ` · ⚠️ ${syncError}` : ''}`;
  $('#plexRefresh').disabled = refreshing;
}
function renderPlexBtn() {
  $('#plexBtn').classList.toggle('on', isConnected());
  $('#plexBtn').textContent = isConnected() ? 'PLEX ●' : 'PLEX ○';
  $('#tvChBtn').hidden = !isConnected();
}

function openPlex() {
  const dlg = $('#plexDialog');
  if (isConnected()) { renderPlexStep('on'); renderPlexOn(); }
  else if (plex.userToken) showServerPicker();
  else {
    renderPlexStep('signin');
    if (!pendingPin || Date.now() - pendingPin.at > 10 * 60 * 1000) preparePin();
  }
  if (!dlg.open) dlg.showModal();
}
$('#plexBtn').addEventListener('click', openPlex);
$('#plexRefresh').addEventListener('click', () => refreshLibrary({ manual: true }));
$('#plexChange').addEventListener('click', () => {
  if (plex.userToken) showServerPicker();
  else { renderPlexStep('signin'); preparePin(); }
});
$('#plexSignOut').addEventListener('click', () => {
  if (!confirm('Sign out of Plex on this phone? The VCR empties until you sign in again.')) return;
  plex.userToken = '';
  accountName = '';
  plex.server = null;
  plex.sections = [];
  savePlex();
  lib.movies = [];
  lib.at = 0;
  saveLib();
  wheelSample = null;
  renderPlexStep('signin');
  preparePin();
  refreshViews();
});

/* ================= TV channels (the Roku guide) ================= */
// A channel is a Plex collection named "Ch 4 Seinfeld" in a TV (or movie) library; the Roku reads the
// number and name from it (tvChannelName in roku/app/components/PlexTask.brs: keep the two patterns alike).
// Renumbering here renames the collection in Plex, so every TV agrees and nothing else is stored.
// Numbers never double up: dragging a row onto another, or typing a number that's taken, swaps the two.
function tvChannelName(title) {
  const mt = /^\s*ch(?:annel)?\.?\s*(\d{1,4})\s*[-:|.]?\s*(.*)$/i.exec(title || '');
  if (!mt) return null;
  const name = mt[2].trim().replace(/^[–—·]\s*/, '');
  return { num: parseInt(mt[1], 10), name };
}
let tvChans = [];   // as Plex has them: { key, section, lib, num, name, title }
let tvEdit = [];    // what the screen says now, same order: { num, name }
let tvChLoading = false;
const tvChErr = (e) => (e.message === 'Failed to fetch' ? 'Can’t reach your Plex server' : e.message);

async function loadTvChannels() {
  tvChLoading = true;
  $('#tvChSave').disabled = true;
  $('#tvChList').innerHTML = '<p class="footnote center">Reading your channels from Plex…</p>';
  $('#tvChStatus').textContent = '';
  try {
    const j = await pms('/library/sections');
    const libs = ((j.MediaContainer && j.MediaContainer.Directory) || []).filter((d) => d.type === 'show' || d.type === 'movie');
    const found = [];
    await Promise.all(libs.map(async (d) => {
      const c = await pms(`/library/sections/${d.key}/collections`);
      for (const x of (c.MediaContainer && c.MediaContainer.Metadata) || []) {
        const nm = tvChannelName(x.title);
        if (nm) found.push({ key: String(x.ratingKey), section: String(d.key), lib: d.title, title: x.title, ...nm });
      }
    }));
    found.sort((x, y) => x.num - y.num || x.name.localeCompare(y.name));
    tvChans = found;
    tvEdit = found.map((c) => ({ num: c.num, name: c.name }));
    tvChLoading = false;
    renderTvChannels();
  } catch (e) {
    $('#tvChList').innerHTML = `<p class="footnote center">${esc(tvChErr(e))}.</p>`;
  } finally {
    tvChLoading = false;
  }
}

// Rows in channel-number order, each with a grip to drag it by.
function renderTvChannels() {
  if (!tvChans.length) {
    $('#tvChList').innerHTML = '<p class="footnote center">No channels yet. See below for how to make one.</p>';
    checkTvChannels();
    return;
  }
  const manyLibs = new Set(tvChans.map((x) => x.lib)).size > 1;
  const order = tvEdit.map((_, i) => i).sort((x, y) => tvEdit[x].num - tvEdit[y].num || tvEdit[x].name.localeCompare(tvEdit[y].name));
  $('#tvChList').innerHTML = order.map((i) => {
    const e = tvEdit[i];
    const c = tvChans[i];
    return `<div class="tvch-row${e.num !== c.num || e.name !== c.name ? ' changed' : ''}" data-i="${i}">
      <span class="tvch-grip" aria-label="Drag to swap">☰</span>
      <input class="tvch-num" type="text" inputmode="numeric" pattern="[0-9]*" maxlength="4" value="${e.num}" aria-label="Channel number" enterkeyhint="done">
      <input class="tvch-name" type="text" value="${esc(e.name)}" placeholder="Channel ${e.num}" aria-label="Channel name" autocomplete="off" enterkeyhint="done">
      ${manyLibs ? `<small>${esc(c.lib)}</small>` : ''}
    </div>`;
  }).join('');
  checkTvChannels();
}

function checkTvChannels() {
  const count = {};
  tvEdit.forEach((e) => { count[e.num] = (count[e.num] || 0) + 1; });
  const clashes = Object.keys(count).filter((n) => count[n] > 1);
  $$('#tvChList .tvch-row').forEach((row) => row.classList.toggle('clash', count[tvEdit[+row.dataset.i].num] > 1));
  const changed = tvEdit.filter((e, i) => e.num !== tvChans[i].num || e.name !== tvChans[i].name).length;
  $('#tvChSave').disabled = tvChLoading || !changed;
  $('#tvChSave').textContent = changed ? `Save ${changed} change${changed > 1 ? 's' : ''}` : 'Save';
  // Only Plex itself can have two on one number (named that way by hand); give one a free number to fix it.
  $('#tvChStatus').textContent = clashes.length
    ? `Two channels on ${clashes.join(', ')} in Plex: give one of them a free number.` : '';
}

// Swap two channels' numbers, and say so.
function swapTvNums(i, j) {
  if (i === j) return;
  [tvEdit[i].num, tvEdit[j].num] = [tvEdit[j].num, tvEdit[i].num];
  renderTvChannels();
  const label = (k) => tvEdit[k].name || `Channel ${tvChans[k].num}`;
  toast(`${label(i)} is on ${tvEdit[i].num}, ${label(j)} on ${tvEdit[j].num}`);
}

// A number typed in: taken by another channel means the two swap; nothing (or 0) puts the old one back.
$('#tvChList').addEventListener('change', (e) => {
  const row = e.target.closest('.tvch-row');
  if (!row) return;
  const i = +row.dataset.i;
  if (e.target.classList.contains('tvch-name')) return;
  const n = parseInt(e.target.value, 10);
  if (!(n >= 1) || n === tvEdit[i].num) { e.target.value = tvEdit[i].num; return; }
  const j = tvEdit.findIndex((x, k) => k !== i && x.num === n);
  if (j >= 0) { swapTvNums(i, j); return; }
  tvEdit[i].num = n;
  renderTvChannels();
});
$('#tvChList').addEventListener('input', (e) => {
  const row = e.target.closest('.tvch-row');
  if (!row) return;
  const i = +row.dataset.i;
  if (e.target.classList.contains('tvch-num')) { e.target.value = e.target.value.replace(/\D/g, ''); return; }
  tvEdit[i].name = e.target.value.trim();
  row.classList.toggle('changed', tvEdit[i].num !== tvChans[i].num || tvEdit[i].name !== tvChans[i].name);
  checkTvChannels();
});
$('#tvChList').addEventListener('keydown', (e) => {
  if (e.key === 'Enter' && e.target.matches('input')) e.target.blur();
});

// Dragging by the grip: the row follows the finger, the row under it lights up, and letting go swaps them.
// (Pointer events, since iPhone Safari doesn't do HTML drag and drop with a finger.)
let tvDrag = null;
$('#tvChList').addEventListener('pointerdown', (e) => {
  const grip = e.target.closest('.tvch-grip');
  if (!grip || tvDrag) return;
  e.preventDefault();
  document.activeElement && document.activeElement.blur && document.activeElement.blur();
  const row = grip.closest('.tvch-row');
  grip.setPointerCapture(e.pointerId);
  tvDrag = { row, grip, id: e.pointerId, y0: e.clientY, y: e.clientY, scroll0: $('#tvChDialog').scrollTop, target: null, raf: 0 };
  row.classList.add('dragging');
  const tick = () => {
    if (!tvDrag) return;
    // near the top or bottom of the sheet: scroll it along
    const dlg = $('#tvChDialog');
    const r = dlg.getBoundingClientRect();
    if (tvDrag.y < r.top + 60) dlg.scrollTop -= 8;
    else if (tvDrag.y > r.bottom - 60) dlg.scrollTop += 8;
    moveTvDrag();
    tvDrag.raf = requestAnimationFrame(tick);
  };
  tvDrag.raf = requestAnimationFrame(tick);
});
function moveTvDrag() {
  const d = tvDrag;
  const dy = d.y - d.y0 + ($('#tvChDialog').scrollTop - d.scroll0);
  d.row.style.transform = `translateY(${dy}px)`;
  let target = null;
  for (const r of $$('#tvChList .tvch-row')) {
    if (r === d.row) continue;
    const b = r.getBoundingClientRect();
    if (d.y >= b.top && d.y <= b.bottom) { target = r; break; }
  }
  if (target !== d.target) {
    if (d.target) d.target.classList.remove('drop-target');
    if (target) target.classList.add('drop-target');
    d.target = target;
  }
}
$('#tvChList').addEventListener('pointermove', (e) => {
  if (!tvDrag || e.pointerId !== tvDrag.id) return;
  tvDrag.y = e.clientY;
});
function endTvDrag(e, drop) {
  if (!tvDrag || e.pointerId !== tvDrag.id) return;
  const d = tvDrag;
  tvDrag = null;
  cancelAnimationFrame(d.raf);
  d.row.classList.remove('dragging');
  d.row.style.transform = '';
  if (d.target) d.target.classList.remove('drop-target');
  if (drop && d.target) swapTvNums(+d.row.dataset.i, +d.target.dataset.i);
}
$('#tvChList').addEventListener('pointerup', (e) => endTvDrag(e, true));
$('#tvChList').addEventListener('pointercancel', (e) => endTvDrag(e, false));

// Rename one collection: PUT …/library/sections/N/all?type=18&id=…&title.value=… (the relay allows only this write)
async function renameCollection(section, key, title) {
  const q = new URLSearchParams({ type: '18', id: key, 'title.value': title, 'title.locked': '1', 'X-Plex-Token': plex.server.token });
  const res = await fetch(via(`${await serverUri()}/library/sections/${section}/all?${q}`), { method: 'PUT' });
  if (res.status === 401) throw new Error('Plex said no (signed out?)');
  if (res.status === 403) throw new Error('Only the server’s owner can rename collections');
  if (!res.ok) throw new Error(`Plex answered ${res.status}`);
}

async function saveTvChannels() {
  const todo = tvEdit.map((e, i) => ({ ...e, c: tvChans[i] })).filter((e) => e.num !== e.c.num || e.name !== e.c.name);
  if (!todo.length) return;
  $('#tvChSave').disabled = true;
  $('#tvChStatus').textContent = 'Saving to Plex…';
  let done = 0;
  try {
    for (const e of todo) {
      await renameCollection(e.c.section, e.c.key, e.name ? `Ch ${e.num} ${e.name}` : `Ch ${e.num}`);
      done++;
    }
    toast(done === 1 ? 'Channel saved in Plex' : `${done} channels saved in Plex`);
  } catch (err) {
    toast(`${done ? `Saved ${done}, then: ` : ''}${tvChErr(err)}`);
  }
  await loadTvChannels();
}

function openTvChannels() {
  if (!isConnected()) return;
  const dlg = $('#tvChDialog');
  if (!dlg.open) dlg.showModal();
  loadTvChannels();
}
$('#tvChBtn').addEventListener('click', openTvChannels);
$('#tvChReload').addEventListener('click', () => { if (!tvChLoading) loadTvChannels(); });
$('#tvChSave').addEventListener('click', saveTvChannels);

/* ================= VCR on-screen display ================= */
// The VCR's display shows the time while it's stopped.
function renderOsdClock() {
  const d = new Date();
  const h = d.getHours();
  $('#vcrClock').textContent = `${h % 12 || 12}:${String(d.getMinutes()).padStart(2, '0')}`;
}
renderOsdClock();
setInterval(renderOsdClock, 15000);

/* ================= Boot ================= */
renderSoundBtn();
renderPlexBtn();
showTab('spin');
if (isConnected()) refreshLibrary();

$('#appVersion').textContent = `Flick Pick · version ${APP_VERSION}`;

if ('serviceWorker' in navigator && (location.protocol === 'https:' || location.hostname === 'localhost')) {
  // When an update takes over, reload once so the new version shows right away.
  const hadController = !!navigator.serviceWorker.controller;
  let reloaded = false;
  navigator.serviceWorker.addEventListener('controllerchange', () => {
    if (!hadController || reloaded) return;
    reloaded = true;
    location.reload();
  });
  navigator.serviceWorker.register('sw.js', { updateViaCache: 'none' })
    .then((reg) => {
      document.addEventListener('visibilitychange', () => {
        if (document.visibilityState === 'visible') reg.update().catch(() => {});
      });
    })
    .catch(() => {});
}
