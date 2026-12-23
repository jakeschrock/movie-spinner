// Run with node --test tools/regression.test.cjs. No network, account or TV needed.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const vm = require('node:vm');
const { execFileSync } = require('node:child_process');

const read = (name) => fs.readFileSync(path.join(__dirname, '..', name), 'utf8');
const app = read('app.js');
const roku = (name) => read('roku/app/components/' + name + '.brs');
function between(source, start, end) {
  const i = source.indexOf(start);
  const j = source.indexOf(end, i + start.length);
  assert.ok(i >= 0 && j > i, 'Missing source between ' + start + ' and ' + end);
  return source.slice(i, j);
}
function runBrs(code) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'flick-test-'));
  const brs = path.join(os.homedir(), 'Library/Application Support/Flick Pick/tests/node_modules/.bin/brs');
  try {
    fs.writeFileSync(path.join(dir, 'check.brs'), code);
    const out = execFileSync(brs, ['check.brs'], { cwd: dir, encoding: 'utf8' });
    return JSON.parse(out);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

const schedule = between(app, 'const TV_EPOCH', '/* --- Words');
test('phone and Roku agree across episode and shuffle boundaries', () => {
  const ch = { name: 'Comedy Mix', eps: [1357, 1261, 6123, 1500, 2321].map((d, i) => ({ d, k: String(i) })) };
  const times = [1767225600, 1780000000, 1799999999];
  const actual = runBrs(roku('common') + '\n' + roku('TvSchedule') + `
sub main()
    ch = ParseJson("${JSON.stringify(ch).replaceAll('"', '""')}")
    tvPrepare(ch)
    out = []
    for each t in [${times}]
        for each p in tvProgramsBetween(ch, t, t + 43200)
            out.push([p.ep.k, p.start, p.stop])
        end for
    end for
    print FormatJson(out)
end sub`);
  const expected = vm.runInNewContext(schedule + `
    tvPrepare(ch);
    times.flatMap(t => tvProgramsBetween(ch, t, t + 43200)).map(p => [p.ep.k, p.start, p.stop])`, { ch, times });
  assert.deepEqual(actual, JSON.parse(JSON.stringify(expected)));
});

test('phone preserves complete channels, drops new partial ones and retries', async () => {
  const tv = { channels: [], at: 0 };
  let fail = false;
  const pms = async (url) => {
    if (url === '/library/sections') return { MediaContainer: { Directory: [1, 2].map(key => ({ key, type: 'show' })) } };
    const key = Number(url.split('/')[3]);
    if (fail && [2, 31, 5].includes(key)) throw Error('offline');
    let Metadata;
    if (url.endsWith('/collections')) {
      Metadata = (key === 1 ? [3, 4, 5] : [6]).map(n => ({ ratingKey: n, title: 'Ch ' + n + ' Test' }));
    } else if (url.endsWith('/children')) {
      Metadata = [0, 1].map(i => ({ type: 'show', ratingKey: key * 10 + i }));
    } else {
      Metadata = [{ type: 'episode', ratingKey: key, duration: fail ? 60000 : 120000 }];
    }
    return { MediaContainer: { Metadata } };
  };
  const refresh = vm.runInNewContext(schedule + between(app, 'function tvRokuName', 'async function refreshTvGuide')
    + 'readTvGuide', { tv, plex: { server: { id: 'local' } }, pms, saveTv() {} });
  const lineup = () => Array.from(tv.channels, ch => [ch.num, ch.eps.length, ch.eps[0]?.d]);
  fail = true;
  await refresh();
  assert.deepEqual(lineup(), [[4, 2, 60]]);
  assert.equal(tv.at, 0);
  fail = false;
  await refresh();
  assert.ok(tv.at > 0);
  fail = true;
  await refresh();
  assert.deepEqual(lineup(), [[3, 2, 120], [4, 2, 60], [5, 2, 120], [6, 2, 120]]);
  assert.equal(tv.at, 0);
});

test('pause, background, return and press play retunes only when unloaded', () => {
  let visibility, click, tunes = 0, plays = 0;
  const document = { addEventListener: (_, f) => { visibility = f; } };
  const video = {
    src: 'test', paused: false, pause() { this.paused = true; }, load() {},
    removeAttribute(k) { delete this[k]; }, getAttribute(k) { return this[k]; },
  };
  vm.runInNewContext(between(app, 'function tvStopVideo()', '// The VCR\'s tracking')
    + between(app, "$('#tvPause').addEventListener", "$('#tvFull').addEventListener")
    + between(app, '// Leaving the app stops', "window.addEventListener('pagehide'"), {
    document, $: () => ({ addEventListener: (_, f) => { click = () => f({ stopPropagation() {} }); } }),
    tvVideo: video, tvTuneId: 0, tvWatching: true, tvUserPaused: false, tvNowS: () => 123,
    tvStopSession() {}, renderTvBanner() {}, tvShowUi() {},
    tvPlay() { plays++; video.paused = false; }, tvStart(t) { assert.equal(t, 123); tunes++; },
  });
  click(); click();
  assert.equal(plays, 1);
  click();
  document.visibilityState = 'hidden'; visibility();
  document.visibilityState = 'visible'; visibility();
  assert.equal(tunes, 0);
  click();
  assert.equal(tunes, 1);
  assert.equal(plays, 1);
});

test('similar movies are read-only and only successful responses are remembered', async () => {
  let requests = 0;
  const worker = vm.runInNewContext(read('relay/worker.js').replace('export default', 'const worker =') + '\nworker', {
    URL, Response, AbortSignal, fetch: async () => {
      requests++;
      if (requests === 1) throw Error('offline');
      return Response.json({ MediaContainer: { Metadata: [{ ratingKey: '2' }] } });
    },
  });
  const ask = (url, method) => worker.fetch(new Request('https://relay.test/pms?u=' +
    encodeURIComponent('https://test.plex.direct' + url), { method, headers: { Origin: 'http://localhost:8932' } }));
  assert.equal((await ask('/library/metadata/1/similar', 'PUT')).status, 403);
  const similar = vm.runInNewContext(between(app, 'const plexSimilarCache', '// Score every other movie') + 'plexSimilar', {
    plex: { server: { id: 'test' } },
    pms: async url => {
      const response = await ask(url, 'GET');
      if (!response.ok) throw Error('offline');
      return response.json();
    },
  });
  assert.equal((await similar('1')).length, 0);
  assert.equal((await similar('1'))[0], '2');
  assert.equal((await similar('1'))[0], '2');
  assert.equal(requests, 2);
});

test('a late library refresh cannot repopulate a signed-out or changed library', async () => {
  for (const change of ['signout', 'server', 'sections']) {
    const plex = { server: { id: 'a' }, sections: ['1'] };
    const lib = { movies: [] };
    const noop = () => {};
    const refresh = vm.runInNewContext(between(app, 'let refreshing', 'function refreshViews') + 'refreshLibrary', {
      plex, lib, isConnected: () => true, renderLibStatus: noop, renderPlexOn: noop, refreshViews: noop,
      pms: async () => ({ MediaContainer: { Metadata: [{ ratingKey: 1 }] } }), toMovie: x => x,
      loadHolidayCollections: async () => ({}), holidaySets: null, saveLib: noop,
    });
    const pending = refresh();
    if (change === 'signout') plex.server = null;
    if (change === 'server') plex.server = { id: 'b' };
    if (change === 'sections') plex.sections = ['2'];
    await pending;
    assert.equal(lib.movies.length, 0, change);
  }
});

test('activation leaves other apps and saved logos alone', async () => {
  const events = {}, deleted = [];
  const current = vm.runInNewContext(read('sw.js') + '\nCACHE', {
    self: { addEventListener: (name, fn) => { events[name] = fn; }, clients: { claim() {} } },
    caches: {
      keys: async () => [current, 'movie-spinner-v1', 'movie-spinner-v9999', 'dinner-spinner-v48', 'rental-roulette-logos', 'other'],
      delete: k => deleted.push(k),
    },
  });
  let done;
  events.activate({ waitUntil: promise => { done = promise; } });
  await done;
  assert.deepEqual(deleted, ['movie-spinner-v1']);
});

test('Roku keeps only complete channels when a library, show or collection fails', () => {
  const task = roku('PlexTask'), guide = roku('TvGuide');
  const result = runBrs(between(task, 'function str0', 'function pinNew')
    + between(task, 'function tvChannelName', 'function isChristmas')
    + between(guide, 'sub onChannels', 'function photoUrl') + `
function plexHeaders(p, token)
    return {}
end function
function request(method, url, h, timeout)
    if url = "/library/sections"
        return {code:200, body:FormatJson({MediaContainer:{Directory:[{key:"1",type:"show"},{key:"2",type:"show"}]}})}
    else if url = "/library/sections/1/collections"
        list = [{ratingKey:"3",title:"Ch 3 Mix"},{ratingKey:"4",title:"Ch 4 Good"},{ratingKey:"5",title:"Ch 5 Other"}]
    else if url = "/library/collections/3/children"
        list = [{type:"episode",ratingKey:"7",duration:60000},{type:"show",ratingKey:"8"}]
    else if url = "/library/collections/4/children"
        list = [{type:"episode",ratingKey:"9",duration:60000}]
    else
        return {code:503}
    end if
    return {code:200, body:FormatJson({MediaContainer:{Metadata:list}})}
end function
function getResult()
    return m.result
end function
function guideHint()
    return ""
end function
function tvNow()
    return 1800000000
end function
sub tvPrepare(ch)
end sub
sub main()
    m.hint = {}
    m.top = {visible:false}
    m.row = 0
    m.watchKey = ""
    m.channels = []
    r = tvChannels({uri:"",token:""})
    event = {result:r,getData:getResult}
    onChannels(event)
    first = m.channels.Count()
    m.channels = []
    for each num in [3,4,5,6,7]
        section = "1"
        if num = 6 then section = "2"
        m.channels.push({num:num, key:num.ToStr(), section:section, name:"Saved", eps:[{k:"old"}]})
    end for
    onChannels({result:tvChannels({uri:"",token:""}),getData:getResult})
    rows = []
    for each ch in m.channels
        rows.push([ch.num, ch.eps[0].k])
    end for
    print FormatJson([first, rows, m.loadedAt])
end sub`);
  assert.deepEqual(result, [1, [[3, 'old'], [4, '9'], [5, 'old'], [6, 'old']], 0]);
});

test('phone and Roku agree on editions, wear and store stickers', () => {
  const ids = [...Array.from({ length: 120 }, (_, i) => String(i)), '112355', '7632432'];
  const actual = runBrs(roku('common') + `
sub main()
    out = []
    for each k in ${JSON.stringify(ids)}
        h = rrKeyHash(k)
        out.push([rrEdition(h), rrSleeveStyle(h), rrSticker(h, false, false), rrSticker(h, false, true), rrSticker(h, true, true)])
    end for
    print FormatJson(out)
end sub`);
  const expected = vm.runInNewContext(between(app, 'function sleeveHash', 'function fillVhsBox') + `
    ids.map(k => {
      const h = sleeveHash(k);
      return [sleeveEdition(h), sleeveStyle(h), storeSticker(h, false, false), storeSticker(h, false, true), storeSticker(h, true, true)];
    })`, { ids });
  assert.deepEqual(actual, JSON.parse(JSON.stringify(expected)));
  assert.equal(new Set(actual.map(row => row[0])).size, 4);
  assert.ok(actual.every(row => row[3] === 'staff' && row[4] === 'new'));
});

// ---- The Roku's Vault

const vaultLibrary = `
function tape(k, t, g, d, extra = {})
    mv = { k: k, t: t, st: "", y: 1994, d: d, r: "PG", g: g, w: false, a: 100, rt: 0, lg: "", th: "", s: "", staff: false }
    for each f in extra
        mv[f] = extra[f]
    end for
    return mv
end function
function library()
    return [
        tape("1", "The Beacon", ["Drama"], 90, { a: 300 }), tape("2", "Alien Sky", ["Drama"], 91, { w: true })
        tape("3", "Cruise", ["Drama"], 120), tape("4", "A Dust", ["Drama", "Comedy"], 0, { staff: true, a: 2000000000 })
        tape("5", "Echo", ["Comedy"], 121, { y: 2003 }), tape("6", "Fog", ["Comedy", "Drama"], 150, { w: true }), tape("7", "Gale", ["Comedy"], 151)
        tape("8", "Haze", ["Musical", "Comedy"], 60, { y: 0 }), tape("10", "Ivy", ["War"], 88), tape("9", "Ivy", ["War"], 88)
    ]
end function
function filters(changes)
    f = vaultDefaults("shelves")
    for each c in changes
        f[c] = changes[c]
    end for
    return f
end function
`;

test('Vault filters keep every tape on its own shelf and respect their limits', () => {
  const r = runBrs(roku('common') + roku('VaultLogic') + vaultLibrary + `
function shelfList(changes)
    r = vaultApply(vaultShelves(library()), filters(changes))
    out = []
    for each sh in r.shelves
        ks = []
        for each mv in sh.list
            ks.push(mv.k)
        end for
        out.push(sh.name + ":" + ks.Join(","))
    end for
    return [out.Join(" "), r.count, r.shortest]
end function
sub main()
    full = vaultShelves(library())
    stale = filters({ shelf: "Western", decade: 1950 })
    vaultFixFilters(stale, full, vaultDecades(library()))
    f = filters({})
    for i = 1 to 4
        vaultCycle(f, "runtime", 1, full, [])
    end for
    round = f.runtime
    vaultCycle(f, "runtime", -1, full, [])
    print FormatJson({
        all: shelfList({}), r90: shelfList({ runtime: 90 }), r120: shelfList({ runtime: 120 }), r150: shelfList({ runtime: 150 })
        seen: shelfList({ show: "seen" }), unseen: shelfList({ show: "unseen" }), watch: shelfList({ show: "watchlist" })
        shelf: shelfList({ shelf: "Comedy" }), decade: shelfList({ decade: 2000 }), none: shelfList({ shelf: "Other", show: "seen" })
        short: shelfList({ sort: "short" }), added: shelfList({ sort: "added" }), decades: vaultDecades(library())
        stale: [stale.shelf, stale.decade], cycle: [round, f.runtime]
    })
end sub`);
  // biggest shelf first, Other last, ignoring The and A; equal titles go by key
  assert.deepEqual(r.all, ['Comedy:5,6,7,8 Drama:2,1,3,4 Other:10,9', 10, 60]);
  // the limits are inclusive, and an unknown runtime or year never passes one
  assert.deepEqual(r.r90, ['Comedy:8 Drama:1 Other:10,9', 4, 60]);
  assert.deepEqual(r.r120, ['Comedy:8 Drama:2,1,3 Other:10,9', 6, 60]);
  assert.deepEqual(r.r150, ['Comedy:5,6,8 Drama:2,1,3 Other:10,9', 8, 60]);
  assert.deepEqual(r.decade, ['Comedy:5', 1, 121]);
  assert.deepEqual(r.decades, [2000, 1990]);
  assert.deepEqual(r.seen, ['Comedy:6 Drama:2', 2, 91]);
  assert.deepEqual(r.unseen, ['Comedy:5,7,8 Drama:1,3,4 Other:10,9', 8, 60]);
  assert.deepEqual(r.watch, ['Drama:4', 1, 0]);
  assert.deepEqual(r.shelf, ['Comedy:5,6,7,8', 4, 60]);
  assert.deepEqual(r.none, ['', 0, 0]);
  // unknown runtimes last; newest first, then by title
  assert.equal(r.short[0], 'Comedy:8,5,6,7 Drama:1,2,3,4 Other:10,9');
  assert.equal(r.added[0], 'Comedy:5,6,7,8 Drama:4,1,2,3 Other:10,9');
  assert.deepEqual(r.stale, ['', 0]);
  assert.deepEqual(r.cycle, [0, 150]);
});

test('Vault slots stay in reach at both ends of a shelf', () => {
  const r = runBrs(roku('VaultLogic') + `
sub main()
    out = []
    for each n in [1, 2, 21, 22, 320]
        for i = 0 to n - 1
            first = vaultFirstSlot(i, n)
            out.push([n, i, first])
        end for
    end for
    print FormatJson(out)
end sub`);
  for (const [n, i, first] of r) {
    assert.ok(first >= 0 && i - first >= 0 && i - first < 21, `${i} of ${n}`);
    assert.ok(first <= Math.max(0, n - 21), `gap after the last of ${n}`);
    if (i >= 9 && i < n - 11) assert.equal(i - first, 9);
  }
});

test('Find & Filter applies, cancels and clears without losing the tape', () => {
  const vault = roku('Vault');
  const r = runBrs(roku('common') + roku('VaultLogic') + vaultLibrary
    + between(vault, 'sub fill(', 'function showing(')
    + between(vault, 'sub openFinder(', 'sub clearFinder(')
    + between(vault, 'sub finderKey(', "' ---------------------------------------------------------------- MainScene's calls")
    + vault.slice(vault.indexOf('function current(')) + `
sub clearShelves()
end sub
sub show()
end sub
sub showFindRow()
end sub
sub refocus(animate)
end sub
sub showFinder()
    m.findCountN = vaultApply(m.full, m.draft).count
end sub
sub press(keys)
    for each k in keys
        r = key(k)
        if r <> "" then m.said.push(r)
    end for
end sub
sub note(name)
    mv = current()
    k = ""
    if mv <> invalid then k = mv.k
    n = 0
    for each sh in m.shelves
        n = n + sh.list.Count()
    end for
    m.log[name] = [k, n, m.finding, m.top.view]
end sub
sub setLibrary(movies)
    m.total = movies.Count()
    m.full = vaultShelves(movies)
    m.decades = vaultDecades(movies)
    fill(true)
end sub
sub main()
    m.log = {}
    m.said = []
    m.top = { view: "shelves" }
    m.filters = vaultDefaults("shelves")
    m.shelves = []
    m.places = {}
    m.places.SetModeCaseSensitive()
    m.cur = 0
    m.finding = false
    m.findRowNodes = vaultRows()
    setLibrary(library())
    press(["down", "right", "right"])          ' Cruise, on Drama
    note("start")
    press(["options", "right", "back"])        ' Unseen, then cancelled
    note("cancelled")
    press(["options", "right", "OK"])          ' Unseen: Cruise stays
    note("unseen")
    press(["options", "right", "OK"])          ' Seen: Cruise is gone, so the first match
    note("seen")
    press(["options", "down", "down", "right", "OK", "play"]) ' and 90 minutes: no matches, so OK does nothing
    note("nothing")
    press(["down", "down", "down", "down", "OK"]) ' Clear all, Finder still open
    note("clearing")
    press(["up", "right", "OK"])               ' Cover wall
    note("wall")
    press(["down", "fastforward"])
    note("last")
    keep = library()
    keep.Shift()
    setLibrary(keep)                           ' another tape has gone
    note("refreshed")
    press(["OK", "back"])
    m.log.said = m.said
    print FormatJson(m.log)
end sub`);
  assert.deepEqual(r.start, ['3', 10, false, 'shelves']);
  assert.deepEqual(r.cancelled, r.start);
  assert.deepEqual(r.unseen, ['3', 8, false, 'shelves']);
  assert.deepEqual(r.seen, ['6', 2, false, 'shelves']);
  assert.deepEqual(r.nothing, ['6', 2, true, 'shelves']);
  assert.deepEqual(r.clearing, ['6', 2, true, 'shelves']);
  assert.deepEqual(r.wall, ['6', 10, false, 'wall']);
  assert.deepEqual(r.last, ['4', 10, false, 'wall']);
  assert.deepEqual(r.refreshed, ['4', 9, false, 'wall']);
  assert.deepEqual(r.said, ['take', 'close']);
});

test('the star key opens Finder only in the Vault', () => {
  const names = ['skipIntro', 'overlayKey', 'playerKey', 'tvKey', 'abortLoad', 'signinKey', 'openOptions', 'setupKey', 'pickedKey', 'readingKey', 'vaultKey'];
  const r = runBrs(between(roku('MainScene'), 'function onKeyEvent(', 'function setupKey(')
    + names.map(n => `
function ${n}(k = "")
    m.went = "${n}"
    return true
end function`).join('') + `
sub main()
    m.introOn = false
    out = []
    for each ui in ["setup", "picked", "vault", "player", "tv", "busy", "overlay"]
        m.went = ""
        m.ui = ui
        m.overlay = { visible: ui = "overlay" }
        if ui = "overlay" then m.ui = "vault"
        onKeyEvent("options", true)
        out.push(m.went)
    end for
    print FormatJson(out)
end sub`);
  assert.deepEqual(r, ['openOptions', 'openOptions', 'vaultKey', 'playerKey', 'tvKey', '', 'overlayKey']);
});

test('long spine titles split evenly between words', () => {
  const r = runBrs(roku('VaultLogic') + `
sub main()
    print FormatJson([twoLines("DEAD POETS SOCIETY"), twoLines("ZODIAC"), twoLines("THE BLUE SHIFT FOREVER")])
end sub`);
  assert.deepEqual(r, [['DEAD POETS', 'SOCIETY'], ['ZODIAC'], ['THE BLUE', 'SHIFT FOREVER']]);
});
