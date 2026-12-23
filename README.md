# Flick Pick

Flick Pick is an iPhone web app and a Roku app. Press PLAY on a retro VCR to pick a movie from Plex,
browse VHS tapes in the Vault or watch channels made from your collections.
The phone app uses plain HTML/CSS/JS with no build step or separate account.

## Features
- **The intro**, as on the TV: opening the app, the VCR fills the screen. Tap and its PLAY key goes in with
  Jake's click (and stays down), then Jake's tune plays while its display shuffles letters and numbers that
  settle one by one on FLICK PICK, a glint sweeps over the glass, and the VCR pulls back into its place on the
  Spin tab. It waits for that tap because iPhones only play sound after one; with the app's sound off
  (MUTE) it starts by itself, silently. Tapping again skips it. The sounds are `sounds/Clicky.mp3` and
  `sounds/FlickPickIntro.mp3`, the same recordings the Roku's are made from.
- **Spin tab**: press PLAY (or tap the VCR). It searches through your movies on its green display, slows
  down, and the tray pops up with the pick's tape, with tape-motor and eject sounds made in the browser.
  Choose All movies, Haven't seen or Watchlist. Filter by genre, holiday (Christmas or Halloween),
  length, decade and Rotten Tomatoes score. Drag the box to see its back cover. Each title keeps one of four printed designs across phone and Roku. Tap it for the poster, year,
  runtime and plot, with **Spin again**, **Find similar** and **Add to watchlist**.
- **Movies tab**: your whole Plex movie list with posters, search, and sort (A–Z, Newest, Year, Unwatched).
  Movies added in the last 14 days get a **New** tag. Tap a movie to read about it, open it in Plex,
  or switch off **On the wheel** to leave it out of spins.
- **Vault tab**: swipe through shelves by genre. Tap a tape to pull it out, then choose Plex or Info.
  Spines show poster art when available. New Arrival marks movies added in the last two weeks,
  and Staff Pick marks older watchlist titles. The phone saves title logos for future visits.
- **TV tab**: the Roku's TV guide channels (below), watched on the phone. The same guide as on the TV:
  the highlighted program's picture and details on top, then a row per channel that scrolls sideways through
  the next 12 hours, with a gold line at now. Tap a program to see it; tap the channel number, **▶ Watch**, or
  a program that's on now (twice) to watch. What's on comes from the clock with the same maths as the Roku
  (`TvSchedule.brs`, copied into `app.js`; keep them in step), so the phone and every TV show the same thing.
  Watching: tap for the banner and buttons (Guide, CH ▼, CH ▲, pause, full screen), or swipe up or down to
  change channel. Leaving the app stops the picture. When you return, it tunes in live automatically
  unless you paused first. In that case press Play to tune in live.
  The picture comes straight from your Plex server as HLS (Plex converts it; iPhones play HLS by themselves),
  not through the relay: on your home network, over **Tailscale** (put the server's Tailscale address,
  100.x.y.z, under "Away from home"; it's turned into the server's own `*.plex.direct` name so the https
  page can use it; not needed if Tailscale already reaches your home network), over Remote Access, or, last,
  Plex's slow relay. The tab says which one it's using. **Picture**: Auto (Best at home, 720p elsewhere),
  Best, 720p or Low. Watching a channel sends no playback progress or watched marks to Plex.

## On the TV (Roku)
`roku/` is a Roku app version: the same VCR and VHS box on the TV, and **Watch now** plays the pick from your
Plex server. You install it on your own Roku in developer mode. See [roku/README.md](roku/README.md).

## Plex connection (PLEX button)
**Sign in with Plex** opens Plex's own sign-in page; approve Flick Pick and come back. Then choose your
server and which movie libraries to spin. The phone can add movies to your Plex watchlist and rename
channel collections when you save changes in TV CH.

## TV channels (TV CH button)
The Roku's TV guide channels are Plex collections named like **Ch 4 Seinfeld** (see roku/README.md). The
**TV CH** button (next to PLEX and SOUND, once you're connected) lists them with a number box and a name box
for each. Change any of them and tap **Save**: the app renames each changed collection in Plex to
`Ch <number> <name>`. Drag a row by its ☰ onto another to swap their numbers, or type a number
another channel already uses. The editor flags duplicate numbers assigned in Plex.
Renaming needs the server owner's account.

Both devices refresh the guide on opening if the last read is over a minute old and every half hour
while browsing. A failed read keeps the last complete copy of each affected channel if available.
New incomplete channels wait for a successful read. The guide retries on its next update while open
(every 20 seconds on the phone and 15 seconds on Roku). Use Reload or ✱ to check immediately.

## Relay (`relay/`)
The hosted phone app uses a Cloudflare Worker for Plex library requests because of browser access restrictions.
The Worker at https://movie-spinner-relay.dinnerspinner.workers.dev checks the allowed origins
in `relay/worker.js` and forwards requests to HTTPS `*.plex.direct` addresses. It allows reads for
server identity, libraries, movies, similar movies, collections, artwork and guide data. Its only write
renames a collection (`PUT /library/sections/N/all` with type 18, collection ID, title, title lock and token).
Sign-in and watchlist requests go directly to Plex. Video streams bypass this Worker.

Because the relay is on the internet, your server needs **Remote Access** on, or **Enable Relay** on
(Plex settings → Network; it's on by default). When the app runs on `localhost` it skips the relay.

    cd relay && npm install     # first time only
    npx wrangler dev            # run locally
    npx wrangler deploy         # publish changes

**Staying up to date**: the movie list reloads from Plex when the app opens, when you switch back to it
(if it's been over a minute), every 5 minutes while it's open, and when you tap ↻ Refresh. New movies show up
with a toast ("New in Plex: …"), and watched status follows Plex. The last list is saved on the phone, so the
wheel still works when Plex can't be reached.

Fallback: **Connect by address instead** takes a server address (a reachable HTTPS `*.plex.direct`
address for the hosted app) and an
[X-Plex-Token](https://support.plex.tv/articles/204059436-finding-an-authentication-token-x-plex-token/).

"Off the wheel" picks, sound and sort order are saved on the phone (localStorage).

## Try it on your Mac
    python3 -m http.server 8932
Then open http://localhost:8932

## Put it on your iPhone
Serve it over HTTPS. If changing hosts, update `ALLOWED_ORIGINS` in the relay and redeploy it.
On the iPhone, open the URL in **Safari**, tap **Share → Add to Home Screen**.

## Tests
Follow the offline test setup in [CLAUDE.md](CLAUDE.md), then run `node --test tools/regression.test.cjs`
from the project folder. The tests run both schedule implementations locally using simulated Plex data.

## Updating
After changing files, bump `CACHE` in `sw.js` and `APP_VERSION` in `app.js` together.
Icons are generated by `python3 tools/make_icons.py` (needs Pillow).
