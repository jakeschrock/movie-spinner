# Flick Pick for Roku

The TV version of Flick Pick. Press PLAY on the VCR, it searches through your Plex movies, the tray pops up
with tonight's tape, and **Watch now** plays it right there on the TV from your Plex server.

It's a private app that you install on your own Roku (Roku calls this "sideloading"). Nothing to pay for, no AI:
it talks only to plex.tv (to link your account) and to your Plex server on your home network.

## What it does
- **Spin setup** (left side): Show (All movies / Haven't seen), Genre, Length, Decade and Rotten Tomatoes score.
  Each choice says how many movies it has ("HORROR · 42"), and only choices that some movie has are offered,
  same as the phone. OK on a row opens all its choices in a list. Each TV remembers its Show choice.
- **PLAY**: the VCR searches through titles on its green display, slows down, and pops up the pick's tape.
  Its VHS box slides in at full size, with the title, details, when it would end ("ENDS AROUND 9:02 PM") and
  the story beside it, and the VCR steps aside with the tape still in its tray. The box is a real 3D sleeve in
  perspective, painted on the TV while the VCR searches: the poster in a printed frame, and the movie's own
  title logo from Plex on the spine (typed when Plex has none). Each movie gets the same sleeve colors as on
  the phone.
- **Watch now**: the tape goes in, the VCR says PLAY, the screen fades to black and the movie starts. If you
  stopped partway before, it asks whether to resume (with when each would end). It tells Plex how far you got,
  so Plex can resume it later and mark it watched when you finish.
- **Watch the trailer** plays the movie's trailer from Plex: a trailer file you keep beside the movie, or one
  of Plex's online trailers (they come through your server; Plex Pass). Plex doesn't count it as watching the
  movie. A movie Plex has no trailer for says so on the button.
- **▶ (Right)** turns the box over to read the back: tagline, story, cast, specs and scores.
- **Spin again** won't give you a tape you've already had out tonight (while there are others).
  **◀** brings back the tape before (round to the newest after the first). **Change setup** does what it says.
- **✱ (Options)**: subtitles and sound track for the pick, reload movies, VCR sounds on/off, switch Plex server,
  sign out. While a movie plays, ✱ pauses it and offers subtitles and sound track; choosing one saves it in
  Plex (Plex's own apps use the same choice) and picks up where you were.
- **The Vault** (the button under PLAY): your whole library as tapes on video-store shelves, one shelf per
  genre, A–Z along each, like the phone's Vault tab. A movie goes on its first genre that has at least 3 tapes;
  the rest are on "Other". Each spine has the same sleeve colors and studio as the movie's VHS box, its title
  logo from Plex (typed when Plex has none), and the store's stickers (NEW RELEASE on movies added in the last
  two weeks). Seen tapes are a little faded. **OK** takes the tape out: the VCR rewinds it (be kind!) and it
  pops up as the pick, with Watch now and the rest; **Back to the Vault** returns to the same spot.
- The movie list reloads every 5 minutes while you're choosing, so new movies show up.

### Remote
| Key | On the setup | With a pick |
| --- | --- | --- |
| ▲ ▼ | Move between rows and PLAY | Move between buttons |
| ◀ ▶ | Change the row's choice | ▶ reads the back, ◀ the tape before |
| OK | All the row's choices / press PLAY | Press the button |
| ▶‖ | Spin | Watch now |
| ◀◀ | | Spin again |
| ▶▶ | | Watch the trailer |
| Back | Back to PLAY, then exit | Back to the setup |
| ✱ | Options | Options |

In the Vault: ▲ ▼ move between shelves, ◀ ▶ along one, ◀◀ ▶▶ jump 10 tapes, OK (or ▶‖) takes the tape out,
Back returns to the setup.

While a movie plays, the remote works as usual (pause, skip), ✱ offers subtitles and sound track, and Back
stops it. While the tape loads, Back calls it off.

## Playing
The TV plays your file straight from the server when it can (MKV or MP4 with H.264, HEVC, VP9 or AV1 video,
and AAC, AC3, EAC3, MP3, FLAC or Opus sound). Otherwise Plex converts it on the fly, and so does a movie with
subtitles on (picked here or in Plex): they're burned into the picture. If the TV can't play a file as is, the app
switches to Plex's conversion and picks up where it stopped.

## Install it (once)
1. **Turn on developer mode** on the TV. With the Roku remote press:
   **Home ×3, Up ×2, Right, Left, Right, Left, Right**.
   On the Developer Settings screen, choose to enable the installer, agree to Roku's terms, and **choose a
   password** (you'll need it below). The TV restarts. If it asks you to enroll first, sign up for free at
   developer.roku.com with the Roku account this TV uses, then try again.
2. On the Mac, add a line for the TV to `roku/.roku-dev` (it stays off git): a short name, the TV's address
   (shown on the Developer Settings screen) and that password.

       living-room  192.168.1.178  its-password
       bedroom      192.168.1.202  its-password

3. Run `roku/tools/sideload.sh bedroom` (the TV's name). "Flick Pick" opens on the TV and stays on the
   home screen.
4. **Link Plex**: the app shows a 4-letter code. On your phone go to **plex.tv/link** and enter it.

Do all four for each TV. The free developer sign-up is per Roku account, so a second TV on the same account
doesn't ask again. A Roku holds one app installed this way at a time, and turning developer mode off removes it.

## Change it
- The code is BrightScript in `app/` (`components/MainScene.brs` is the screen, `PlexTask.brs` talks to Plex,
  `BoxPainter.brs` paints the pick's VHS box in perspective while the VCR searches, `Vault.brs` draws the shelves).
  Only the tapes on and near the screen are built, a few dozen at a time.
- Check it: `cd roku && npm install && npm run lint` (BrighterScript, a free linter).
- Install the change: `roku/tools/sideload.sh` puts it on every TV in `.roku-dev`. Bump `build_version` in
  `app/manifest` too. Installing opens the app, so a TV that's in another app (say, playing Netflix) is skipped;
  install there later with `roku/tools/sideload.sh bedroom`.
- See it: `roku/tools/screenshot.sh [tv-name]` saves what a TV shows (the first TV if you don't name one).
  The app's log is on the TV's port 8085 (`nc <your Roku’s address> 8085`).
- Installing over a running copy leaves that copy's pictures in the TV's picture memory (about 25 MB each
  time; even removing the app doesn't free it). After several installs the TV runs short and the screen goes
  black. Restart the TV (Settings → System → Power → System restart) before judging how something looks or
  performs. `r2d2_bitmaps` on the TV's port 8080 shows what's loaded. Removing the app also erases its Plex
  sign-in.

### Pictures, sounds and fonts
They're made by `tools/build_assets.py`, with no image or sound files to download:
- **Pictures**: the VCR (its shadow, top plate, tray and tape, front panel, and the glass over its display),
  the VHS logo, the light, grain and wear on the box's cardboard and its shadow, the home-screen tile and the
  splash. It also writes `app/components/BoxGeometry.brs`: the camera the TV paints the VHS box with.
  Brushed metal, plastic and paper get their texture from seeded noise, so every build draws them the same.
  The iPhone app uses the same VCR pictures: after rebuilding them, copy `app/images/vcr_*.png` to the
  web app's `img/vcr/` and bump its version (`CACHE` in `sw.js`, `APP_VERSION` in `app.js`).
- **Sounds**: the same VCR noises as the web app, saved as WAV files.
- **Fonts**: VT323 with the VCR symbols added as pixels, Anton for spines, and Lato for the box's printing.
  They're free Google Fonts (SIL Open Font License); their licenses are in `app/fonts`.

    python3 -m venv roku/.venv
    roku/.venv/bin/pip install fonttools pillow numpy
    roku/.venv/bin/python roku/tools/build_assets.py
