'use strict';

const APP_VERSION = 12; // keep in step with CACHE in sw.js

/* ================= Helpers ================= */
const $ = (sel, el = document) => el.querySelector(sel);
const $$ = (sel, el = document) => [...el.querySelectorAll(sel)];
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => (
  { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]
));
const TAU = Math.PI * 2;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const dayKey = (d) =>
  `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;

function nextDays(n = 7) {
  const out = [];
  const d = new Date();
  d.setHours(12, 0, 0, 0);
  for (let i = 0; i < n; i++) {
    out.push(new Date(d));
    d.setDate(d.getDate() + 1);
  }
  return out;
}
const dayLabel = (d, i) => (i === 0 ? 'Tonight' : i === 1 ? 'Tomorrow' : d.toLocaleDateString(undefined, { weekday: 'long' }));
function dayTitle(key) {
  const i = nextDays(7).findIndex((d) => dayKey(d) === key);
  const d = new Date(`${key}T12:00:00`);
  return i >= 0 ? dayLabel(d, i) : d.toLocaleDateString(undefined, { weekday: 'long', month: 'short', day: 'numeric' });
}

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
// Your own settings and plans (on this phone only).
const STORE_KEY = 'movieSpinner.v1';
function defaults() {
  return {
    sound: true,
    wheelMode: 'all',       // 'all' | 'unwatched'
    sort: 'az',             // Movies tab order: 'az' | 'new' | 'year' | 'unwatched'
    plan: {},               // { 'YYYY-MM-DD': { k: ratingKey, t: title } }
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

// Drop plans for nights that have passed.
(function prunePlan() {
  const today = dayKey(new Date());
  for (const k of Object.keys(state.plan)) if (k < today) delete state.plan[k];
  save();
})();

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
  if (tab === 'spin') { renderSpin(); resizeWheel(); }
  if (tab === 'week') renderWeek();
  if (tab === 'library') renderMovieList();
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
function tickSound() {
  if (!state.sound || !audioCtx) return;
  const t = audioCtx.currentTime;
  const o = audioCtx.createOscillator();
  const g = audioCtx.createGain();
  o.type = 'triangle';
  o.frequency.value = 1400;
  g.gain.setValueAtTime(0.08, t);
  g.gain.exponentialRampToValueAtTime(0.0001, t + 0.035);
  o.connect(g).connect(audioCtx.destination);
  o.start(t);
  o.stop(t + 0.04);
}
function dingSound() {
  if (!state.sound || !audioCtx) return;
  const t = audioCtx.currentTime;
  [880, 1320].forEach((f, i) => {
    const o = audioCtx.createOscillator();
    const g = audioCtx.createGain();
    o.type = 'sine';
    o.frequency.value = f;
    g.gain.setValueAtTime(0.0001, t + i * 0.09);
    g.gain.exponentialRampToValueAtTime(0.15, t + i * 0.09 + 0.01);
    g.gain.exponentialRampToValueAtTime(0.0001, t + i * 0.09 + 0.5);
    o.connect(g).connect(audioCtx.destination);
    o.start(t + i * 0.09);
    o.stop(t + i * 0.09 + 0.55);
  });
}
function renderSoundBtn() { $('#soundBtn').textContent = state.sound ? 'SOUND ON' : 'MUTE'; }
$('#soundBtn').addEventListener('click', () => {
  state.sound = !state.sound;
  save();
  renderSoundBtn();
  unlockAudio();
});

/* ================= Wheel filters (plain rules, no AI) ================= */
const spinFilter = { genre: '', length: '', decade: '', rt: '' }; // not saved: each visit starts with everything
const LENGTHS = { 90: '≤ 1½ h', 120: '≤ 2 h', 150: '≤ 2½ h' };
const RT_MINS = { 60: '🍅 60%+', 75: '🍅 75%+', 90: '🍅 90%+' };
const decadeOf = (m) => (m.y ? `${Math.floor(m.y / 10) * 10}` : '');

// Every movie the current mode allows (before the chips).
const modeMovies = () => lib.movies.filter((m) => !state.offWheel.includes(m.k)
  && (state.wheelMode === 'all' || !m.w));

function passes(m, f = spinFilter) {
  return (!f.genre || m.g.includes(f.genre))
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
    : !all ? (state.wheelMode === 'unwatched' ? 'You’ve seen everything! Switch to All movies.' : 'Every movie is off the wheel.')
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

/* ================= Wheel ================= */
// VCR on-screen look: blues with a yellow slice now and then.
const COLORS = [
  { bg: '#3448D8', fg: '#FFFFFF' },
  { bg: '#1F30B8', fg: '#FFFFFF' },
  { bg: '#4A5EE6', fg: '#FFFFFF' },
  { bg: '#FFE14D', fg: '#1A2BB4' },
  { bg: '#2638C6', fg: '#FFFFFF' },
  { bg: '#3F53DF', fg: '#FFFFFF' },
];
const WHEEL_FONT = 'VT323, "Courier New", monospace';
// Every matching movie gets a slice, in random order. With hundreds the slices are too thin
// for names, so names only appear once filters narrow it down; the hint shows the movie
// under the pointer while it spins.
let wheelSample = null; // the movies on the wheel right now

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
  lastIndex = -1;
  renderSpinFilters();
  drawWheel();
}

const canvas = $('#wheel');
const ctx = canvas.getContext('2d');
let rotation = 0;     // radians
let velocity = 0;     // radians per ms
let spinning = false;
let dragging = false;
let rafId = 0;
let lastAngle = 0;
let samples = [];
let dragTravel = 0;
let lastIndex = -1;
let lastTick = 0;

const FRICTION = 0.9984;     // velocity multiplier per ms
const STOP_SPEED = 0.00012;  // rad/ms
const MIN_FLICK = 0.003;     // below this a release doesn't spin

function resizeWheel() {
  const size = canvas.clientWidth;
  if (!size) return;
  const dpr = window.devicePixelRatio || 1;
  canvas.width = Math.round(size * dpr);
  canvas.height = Math.round(size * dpr);
  drawWheel();
}

function colorFor(i, n) {
  let c = i % COLORS.length;
  if (n > 1 && i === n - 1 && c === 0) c = 1; // last slice shouldn't match the first
  return COLORS[c];
}

function fitText(text, maxWidth) {
  if (ctx.measureText(text).width <= maxWidth) return text;
  let t = text;
  while (t.length > 1 && ctx.measureText(t + '…').width > maxWidth) t = t.slice(0, -1);
  return t + '…';
}

function emptyWheelText() {
  if (!isConnected()) return 'Connect Plex first';
  if (!lib.movies.length) return 'Loading movies…';
  return 'No movies match';
}

function drawWheel() {
  const items = wheelItems();
  const n = items.length;
  const w = canvas.width;
  const r = w / 2;
  const dpr = window.devicePixelRatio || 1;
  if (w < 40 * dpr) return; // not laid out yet (tab hidden)
  ctx.clearRect(0, 0, w, w);

  if (n === 0) {
    ctx.fillStyle = '#2234C2';
    ctx.beginPath();
    ctx.arc(r, r, r, 0, TAU);
    ctx.fill();
    ctx.strokeStyle = '#FFFFFF';
    ctx.lineWidth = 3 * dpr;
    ctx.stroke();
    ctx.fillStyle = '#FFFFFF';
    ctx.font = `${24 * dpr}px ${WHEEL_FONT}`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(emptyWheelText().toUpperCase(), r, r);
    return;
  }

  const arc = TAU / n;
  const fontPx = labelPx(n);
  const labels = fontPx >= 10 * dpr;

  ctx.save();
  ctx.translate(r, r);
  ctx.rotate(rotation);
  for (let i = 0; i < n; i++) {
    const { bg, fg } = colorFor(i, n);
    ctx.beginPath();
    ctx.moveTo(0, 0);
    ctx.arc(0, 0, r, i * arc, (i + 1) * arc);
    ctx.closePath();
    ctx.fillStyle = bg;
    ctx.fill();
    if (n > 1 && labels) {
      ctx.strokeStyle = '#FFFFFF';
      ctx.lineWidth = 1.5 * dpr;
      ctx.stroke();
    }
    if (!labels) continue;
    ctx.save();
    ctx.rotate(i * arc + arc / 2);
    ctx.fillStyle = fg;
    ctx.font = `${Math.round(fontPx * 1.25)}px ${WHEEL_FONT}`;
    ctx.textAlign = 'right';
    ctx.textBaseline = 'middle';
    ctx.fillText(fitText(items[i].name.toUpperCase(), r * 0.66), r - 14 * dpr, 0);
    ctx.restore();
  }
  ctx.restore();

  // Rim
  ctx.beginPath();
  ctx.arc(r, r, r - 2 * dpr, 0, TAU);
  ctx.strokeStyle = '#FFFFFF';
  ctx.lineWidth = 4 * dpr;
  ctx.stroke();

  // Hub
  ctx.beginPath();
  ctx.arc(r, r, r * 0.13, 0, TAU);
  ctx.fillStyle = '#1A2BB4';
  ctx.fill();
  ctx.strokeStyle = '#FFFFFF';
  ctx.lineWidth = 3 * dpr;
  ctx.stroke();
  ctx.beginPath();
  ctx.arc(r, r, r * 0.05, 0, TAU);
  ctx.fillStyle = '#FFE14D';
  ctx.fill();
}

// Which slice is under the pointer (top of the wheel)?
// Name size for n slices; names need the slice about as tall as the text where it sits.
function labelPx(n) {
  const dpr = window.devicePixelRatio || 1;
  return Math.min(20 * dpr, (220 / n + 6) * dpr, (TAU / n) * ((canvas.width || 340 * dpr) / 2) * 0.6); // before layout, guess a phone-size wheel
}
const wheelLabels = () => labelPx(wheelItems().length) >= 10 * (window.devicePixelRatio || 1);

function indexUnderPointer(n) {
  const arc = TAU / n;
  const a = (((-Math.PI / 2 - rotation) % TAU) + TAU) % TAU;
  return Math.min(n - 1, Math.floor(a / arc));
}

function checkTick() {
  const n = wheelItems().length;
  if (!n) return;
  const idx = indexUnderPointer(n);
  if (idx !== lastIndex) {
    if (lastIndex !== -1 && spinning && !wheelLabels()) {
      $('#wheelHint').textContent = wheelItems()[idx].name;
    }
    const now = performance.now();
    if (lastIndex !== -1 && now - lastTick > 45) { // at most ~20 ticks a second
      lastTick = now;
      tickSound();
      const p = $('#pointer');
      p.classList.remove('flick');
      void p.offsetWidth; // restart animation
      p.classList.add('flick');
    }
    lastIndex = idx;
  }
}

function angleAt(e) {
  const rect = canvas.getBoundingClientRect();
  return Math.atan2(e.clientY - (rect.top + rect.height / 2), e.clientX - (rect.left + rect.width / 2));
}

function startSpin(v) {
  velocity = v;
  spinning = true;
  $('#wheelHint').textContent = 'Spinning…';
  setOsdMode('FF ▶▶');
  let last = performance.now();
  cancelAnimationFrame(rafId);
  const step = (now) => {
    const dt = Math.min(now - last, 50);
    last = now;
    rotation += velocity * dt;
    const f = Math.abs(velocity) < 0.004 ? FRICTION - 0.0006 : FRICTION; // settle naturally
    velocity *= Math.pow(f, dt);
    drawWheel();
    checkTick();
    if (Math.abs(velocity) < STOP_SPEED) {
      spinning = false;
      setOsdMode('PLAY ▶');
      finishSpin();
      return;
    }
    rafId = requestAnimationFrame(step);
  };
  rafId = requestAnimationFrame(step);
}

function finishSpin() {
  rotation %= TAU;
  const items = wheelItems();
  if (!items.length) return;
  const winner = items[indexUnderPointer(items.length)];
  $('#wheelHint').textContent = 'Swipe the wheel to spin it';
  dingSound();
  if (navigator.vibrate) navigator.vibrate(40);
  showResult(winner.id);
}

canvas.addEventListener('pointerdown', (e) => {
  if (!wheelItems().length) return;
  unlockAudio();
  cancelAnimationFrame(rafId);
  spinning = false;
  setOsdMode('PLAY ▶');
  dragging = true;
  canvas.setPointerCapture(e.pointerId);
  lastAngle = angleAt(e);
  dragTravel = 0;
  samples = [{ t: performance.now(), rot: rotation }];
});

canvas.addEventListener('pointermove', (e) => {
  if (!dragging) return;
  const a = angleAt(e);
  let d = a - lastAngle;
  if (d > Math.PI) d -= TAU;
  if (d < -Math.PI) d += TAU;
  rotation += d;
  dragTravel += Math.abs(d);
  lastAngle = a;
  const now = performance.now();
  samples.push({ t: now, rot: rotation });
  while (samples.length > 2 && now - samples[0].t > 100) samples.shift();
  drawWheel();
  checkTick();
});

function endDrag() {
  if (!dragging) return;
  dragging = false;
  const now = performance.now();
  const first = samples[0];
  const last = samples[samples.length - 1];
  const dt = Math.max(last.t - first.t, 1);
  let v = (last.rot - first.rot) / dt;
  if (now - last.t > 80) v = 0; // finger paused before lifting: no flick

  if (Math.abs(v) < MIN_FLICK) {
    $('#wheelHint').textContent = dragTravel < 0.05 ? 'Swipe the wheel to spin it' : 'Give it a harder flick!';
    return;
  }
  const speed = Math.min(Math.max(Math.abs(v), 0.018), 0.06) * (0.9 + Math.random() * 0.2);
  startSpin(Math.sign(v) * speed);
}
canvas.addEventListener('pointerup', endDrag);
canvas.addEventListener('pointercancel', endDrag);

$('#spinBtn').addEventListener('click', () => {
  if (!wheelItems().length) {
    if (!isConnected()) openPlex();
    else toast(lib.movies.length ? 'No movies match those filters' : 'Still loading your movies…');
    return;
  }
  if (spinning) return;
  unlockAudio();
  startSpin(0.035 + Math.random() * 0.02);
});

if ('ResizeObserver' in window) new ResizeObserver(resizeWheel).observe(canvas);
window.addEventListener('resize', resizeWheel);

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

// Swap the result buttons for the coming nights, showing what each already has.
function showResultDays() {
  $('.result-label').textContent = 'Plan it for…';
  $('#resultActions').innerHTML = nextDays(7).map((d, i) => {
    const k = dayKey(d);
    const now = state.plan[k];
    return `<button class="day-choice" data-day="${k}">
      <span>${dayLabel(d, i)} <small>${d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' })}</small></span>
      <small class="day-now">${now ? `Replaces ${esc(now.t)}` : 'Open'}</small>
    </button>`;
  }).join('') + '<button data-res="back">‹ Back</button>';
}

function planMovie(key, m) {
  state.plan[key] = { k: m.k, t: m.t };
  save();
  renderWeek();
}

$('#resultActions').addEventListener('click', (e) => {
  const dlg = $('#resultDialog');
  const m = movieByKey(dlg.dataset.k);
  const day = e.target.closest('[data-day]');
  if (day && m) {
    dlg.close();
    planMovie(day.dataset.day, m);
    toast(`Planned for ${dayTitle(day.dataset.day)}`);
    return;
  }
  const b = e.target.closest('[data-res]');
  if (!b) return;
  if (b.dataset.res === 'days') { showResultDays(); return; }
  if (b.dataset.res === 'similar') { if (m) showSimilar(m); return; }
  if (b.dataset.res === 'watchlist') { if (m) addToWatchlist(m, b); return; }
  if (b.dataset.res === 'back') { $('.result-label').textContent = 'Tonight it’s…'; resultButtons(m); return; }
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

async function addToWatchlist(m, btn) {
  if (!watchlistToken()) { toast('Sign in to Plex first'); return; }
  btn.disabled = true;
  try {
    const id = await discoverId(m);
    if (!id) { toast('Plex couldn’t find this movie to add'); return; }
    await discoverFetch('/actions/addToWatchlist', { ratingKey: id }, 'PUT');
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
  if (row) showResult(row.dataset.k);
});

/* ================= Posters ================= */
// Plex resizes the poster for us; the image comes straight from your server.
function posterUrl(m, width = 92) {
  const uri = plex.server && plex.server.uri;
  if (!m.th || !uri) return '';
  const q = new URLSearchParams({
    width, height: Math.round(width * 1.5), minSize: 1, upscale: 1, url: m.th, 'X-Plex-Token': plex.server.token,
  });
  return via(`${uri}/photo/:/transcode?${q}`);
}
const thumbHtml = (m, w = 92) => {
  const src = m && posterUrl(m, w);
  return src ? `<img class="thumb" src="${esc(src)}" alt="" loading="lazy" onerror="this.replaceWith(Object.assign(document.createElement('span'),{className:'thumb-none',textContent:'🎬'}))">`
    : '<span class="thumb-none">🎬</span>';
};

/* ================= Movie nights ================= */
function renderWeek() {
  const today = dayKey(new Date());
  $('#weekList').innerHTML = nextDays(7).map((d, i) => {
    const k = dayKey(d);
    const p = state.plan[k];
    const m = p && movieByKey(p.k);
    return `<li><button class="day ${k === today ? 'today' : ''}" data-day="${k}">
      <span class="day-name">${dayLabel(d, i)}<small>${d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' })}</small></span>
      ${p ? `<span class="day-movie"><span>${esc(p.t)}</span>${thumbHtml(m)}</span>`
    : '<span class="day-movie muted"><span>Pick a movie</span></span>'}
    </button></li>`;
  }).join('');
}
$('#weekList').addEventListener('click', (e) => {
  const b = e.target.closest('[data-day]');
  if (b) openPicker(b.dataset.day);
});

const PICK_LIMIT = 60;
function openPicker(key) {
  const dlg = $('#pickDialog');
  dlg.dataset.key = key;
  $('#pickTitle').textContent = dayTitle(key);
  $('#pickFilter').value = '';
  renderPicker();
  if (!dlg.open) dlg.showModal();
  if (document.activeElement && document.activeElement.id === 'pickFilter') document.activeElement.blur();
}
function renderPicker() {
  const key = $('#pickDialog').dataset.key;
  const p = state.plan[key];
  const m = p && movieByKey(p.k);
  $('#pickCurrent').innerHTML = !p ? '' : `<div class="pick-current">${thumbHtml(m, 120)}
    <div class="movie-text"><strong>${esc(p.t)}</strong><small>${m ? esc(metaLine(m)) : 'No longer in your Plex library'}</small>
    ${m ? `<a href="${plexWebUrl(m)}" target="_blank" rel="noopener" class="link-btn">▶ Open in Plex</a>` : ''}</div></div>`;
  $('#pickClear').hidden = !p;
  const words = fold($('#pickFilter').value).split(/\s+/).filter(Boolean);
  const list = lib.movies.filter((x) => words.every((w) => fold(x.t).includes(w)))
    .sort((a, b) => (a.w - b.w) || byTitle(a, b)); // unwatched first
  $('#pickList').innerHTML = !lib.movies.length ? '<li class="empty">Connect Plex to see your movies.</li>'
    : !list.length ? '<li class="empty">No movie matches that.</li>'
      : list.slice(0, PICK_LIMIT).map((x) => `<li>${movieRowHtml(x)}</li>`).join('')
        + (list.length > PICK_LIMIT ? `<li class="empty">…and ${list.length - PICK_LIMIT} more. Type to narrow it down.</li>` : '');
}
$('#pickFilter').addEventListener('input', renderPicker);
$('#pickList').addEventListener('click', (e) => {
  const row = e.target.closest('[data-k]');
  const m = row && movieByKey(row.dataset.k);
  if (!m) return;
  const key = $('#pickDialog').dataset.key;
  planMovie(key, m);
  $('#pickDialog').close();
  toast(`${m.t} · ${dayTitle(key)}`);
});
$('#pickRandom').addEventListener('click', () => {
  // Surprise: same rules as the wheel (mode, off-wheel), ignoring the chips.
  const pool = modeMovies();
  if (!pool.length) { toast('No movies to pick from'); return; }
  planMovie($('#pickDialog').dataset.key, pool[Math.floor(Math.random() * pool.length)]);
  renderPicker();
});
$('#pickClear').addEventListener('click', () => {
  delete state.plan[$('#pickDialog').dataset.key];
  save();
  renderWeek();
  $('#pickDialog').close();
});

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
      <button type="button" id="moviePlan">📅 Plan a movie night</button>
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
$('#movieBody').addEventListener('click', (e) => {
  if (e.target.id !== 'moviePlan') return;
  const k = $('#movieDialog').dataset.k;
  $('#movieDialog').close();
  // Reuse the spin result popup's night picker.
  showResult(k);
  showResultDays();
});

/* ================= Plex ================= */
// Everything here talks straight from this phone to plex.tv and your own server.
// No relay, no AI, nothing to pay for.
const PRODUCT = 'Movie Spinner';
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
    'X-Plex-Device-Name': 'Movie Spinner',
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
    th: x.thumb || '',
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
  if (tab && tab.tab === 'week') renderWeek();
  if (!spinning) renderSpin();
  if ($('#pickDialog').open) renderPicker();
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
  $('#plexSignInStatus').textContent = 'Approve Movie Spinner on the Plex page, then come back here.';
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
  if (!confirm('Sign out of Plex on this phone? Your movie nights stay, but the wheel empties until you sign in again.')) return;
  plex.userToken = '';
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

/* ================= VCR on-screen display ================= */
// The top line reads like a VCR: PLAY normally, FF while the wheel spins, plus the time.
function setOsdMode(text) { $('#osdMode').textContent = text; }
function renderOsdClock() {
  const d = new Date();
  const h = d.getHours();
  const mon = d.toLocaleDateString('en-US', { month: 'short' }).toUpperCase();
  $('#osdClock').textContent = `${h < 12 ? 'AM' : 'PM'} ${h % 12 || 12}:${String(d.getMinutes()).padStart(2, '0')} ${mon}.${d.getDate()}`;
}
renderOsdClock();
setInterval(renderOsdClock, 15000);
// The wheel is drawn on a canvas, so redraw once the pixel font has loaded.
if (document.fonts) document.fonts.load(`20px ${WHEEL_FONT}`).then(drawWheel).catch(() => {});

/* ================= Boot ================= */
renderSoundBtn();
renderPlexBtn();
showTab('spin');
renderWeek();
if (isConnected()) refreshLibrary();

$('#appVersion').textContent = `Movie Spinner · version ${APP_VERSION}`;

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
