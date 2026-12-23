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
