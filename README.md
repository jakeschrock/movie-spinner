# Flick Pick

An iPhone-friendly PWA: press PLAY on a retro VCR to pick a movie from your Plex library, and plan movie nights.
Plain HTML/CSS/JS with no build step, no accounts of its own, and nothing to pay for. A sibling of Dinner Spinner (formerly called Movie Spinner).

## Features
- **The intro**, as on the TV: opening the app, the VCR fills the screen. Tap and its PLAY key goes in with
  Jake's click (and stays down), then Jake's tune plays while its display shuffles letters and numbers that
  settle one by one on FLICK PICK, a glint sweeps over the glass, and the VCR pulls back into its place on the
  Spin tab. It waits for that tap because iPhones only play sound after one; with the app's sound off
  (MUTE) it starts by itself, silently. Tapping again skips it. The sounds are `sounds/Clicky.mp3` and
  `sounds/FlickPickIntro.mp3`, the same recordings the Roku's are made from.
- **Spin tab**: press PLAY (or tap the VCR). It searches through your movies on its green display, slows
  down, and the tray pops up with the pick's tape, with tape-motor and eject sounds made in the browser.
  "Haven't seen" picks only movies you haven't watched in Plex; "All movies" picks from everything. Filter
  chips narrow it by genre, length, decade and Rotten Tomatoes score. The result shows the poster, year,
  runtime and plot, with **Spin again**, **Find similar** and **Add to watchlist**.
- **Movie Nights tab**: the next 7 nights. Tap one to pick a movie (search), 🎲 Surprise me, or clear it.
- **Movies tab**: your whole Plex movie list with posters, search, and sort (A–Z, Newest, Year, Unwatched).
  Movies added in the last 14 days get a **New** tag. Tap a movie to read about it, open it in Plex, plan it,
  or switch off **On the wheel** to leave it out of spins.

- **TV tab**: the Roku's TV guide channels (below), watched on the phone. The same guide as on the TV:
  the highlighted program's picture and details on top, then a row per channel that scrolls sideways through
  the next 12 hours, with a gold line at now. Tap a program to see it; tap the channel number, **▶ Watch**, or
  a program that's on now (twice) to watch. What's on comes from the clock with the same maths as the Roku
  (`TvSchedule.brs`, copied into `app.js`; keep them in step), so the phone and every TV show the same thing.
  Watching: tap for the banner and buttons (Guide, CH ▼, CH ▲, pause, full screen), or swipe up or down to
  change channel. No skipping. Leaving the app stops the picture; coming back tunes in to what's on now.
  The picture comes straight from your Plex server as HLS (Plex converts it; iPhones play HLS by themselves),
  not through the relay: on your home network, over **Tailscale** (put the server's Tailscale address,
  100.x.y.z, under "Away from home"; it's turned into the server's own `*.plex.direct` name so the https
  page can use it; not needed if Tailscale already reaches your home network), over Remote Access, or, last,
  Plex's slow relay. The tab says which one it's using. **Picture**: Auto (Best at home, 720p elsewhere),
  Best, 720p or Low. Like the Roku, watching tells Plex nothing (no Continue Watching, nothing marked watched).

## On the TV (Roku)
`roku/` is a Roku app version: the same VCR and VHS box on the TV, and **Watch now** plays the pick from your
Plex server. You install it on your own Roku in developer mode. See [roku/README.md](roku/README.md).

## Plex connection (🔌 button)
**Sign in with Plex** opens Plex's own sign-in page; approve Flick Pick and come back. Then choose your
server and which movie libraries to spin. The app only reads your library, with one exception: renumbering
or renaming a TV channel (below) renames that collection in Plex.

## TV channels (TV CH button)
The Roku's TV guide channels are Plex collections named like **Ch 4 Seinfeld** (see roku/README.md). The
**TV CH** button (next to PLEX and SOUND, once you're connected) lists them with a number box and a name box
for each. Change any of them and tap **Save**: the app renames each changed collection in Plex to
`Ch <number> <name>`, and the TVs pick it up the next time the guide opens. Numbers never double up: drag a
row by its ☰ onto another to swap the two, and typing a number another channel has swaps them too. (Two
collections named onto one number by hand in Plex are flagged.) Renaming needs the server owner's account.

## Relay (`relay/`)
Plex servers only let Plex's own website (and `localhost`) read from them in a browser, so the live app
can't talk to your server directly. Calls to your server go through a tiny Cloudflare Worker on the free plan,
https://movie-spinner-relay.dinnerspinner.workers.dev, which passes them along. It only answers the app's own
address (`ALLOWED_ORIGINS` in `relay/worker.js`), only for Plex `*.plex.direct` servers, and only for the
read-only paths the app uses (movie list, library list, collections, posters, and for the TV tab a
channel's shows, their episodes and one program's details), plus one write: renaming a
collection (`PUT /library/sections/N/all?type=18`, nothing else in the query). Nothing is stored. Sign-in (plex.tv) goes direct.

Because the relay is on the internet, your server needs **Remote Access** on, or **Enable Relay** on
(Plex settings → Network; it's on by default). When the app runs on `localhost` it skips the relay.

    cd relay && npm install     # first time only
    npx wrangler dev            # run locally
    npx wrangler deploy         # publish changes

**Staying up to date**: the movie list reloads from Plex when the app opens, when you switch back to it
(if it's been over a minute), every 5 minutes while it's open, and when you tap ↻ Refresh. New movies show up
with a toast ("New in Plex: …"), and watched status follows Plex. The last list is saved on the phone, so the
wheel still works when Plex can't be reached.

Fallback: **Connect by address instead** takes a server address and an
[X-Plex-Token](https://support.plex.tv/articles/204059436-finding-an-authentication-token-x-plex-token/).

Plans, "off the wheel" picks, sound and sort order are saved on the phone (localStorage).

## Try it on your Mac
    python3 -m http.server 8932
Then open http://localhost:8932

## Put it on your iPhone
It has to be served over HTTPS. Any free static host works (GitHub Pages, like Dinner Spinner, or Netlify Drop).
On the iPhone, open the URL in **Safari**, tap **Share → Add to Home Screen**.

## Updating
After changing files, bump `CACHE` in `sw.js` and `APP_VERSION` in `app.js` together.
Icons are generated by `python3 tools/make_icons.py` (needs Pillow).
