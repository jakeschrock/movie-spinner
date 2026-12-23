# Flick Pick for Roku

The TV version of Flick Pick. Press SPIN on the VCR, it searches through your Plex movies, the tray pops up
with tonight's tape, and **Watch now** plays it right there on the TV from your Plex server.

It's a private app that you install on your own Roku (Roku calls this "sideloading"). Nothing to pay for, no AI:
it talks to Plex for account linking, server discovery and your watchlist, and to your Plex server for your library and playback.

## What it does
- **The intro**: opening the app, the VCR fills the screen, its PLAY key is pressed in with a click (and stays down), and as Jake's tune plays its display shuffles
  letters and numbers that settle one by one on FLICK PICK from the tune's peak (then a glint sweeps slowly over the glass), then it pulls back into the home
  screen. Any key skips it; VCR SOUNDS: OFF keeps it silent.
- **The home screen is the VCR**, large in the middle. Its keys are the menu, printed with what they do, and a
  yellow ring shows where the remote is; the bar under the VCR says what that key does.
  - **SPIN** (the green PLAY key) picks a movie. **LAST PICK** (REW) brings back tonight's last tape.
    **MOVIES** (FF/CUE) lists every movie A–Z (◀ ▶ a page at a time); OK takes that tape out.
  - **VAULT** (EJECT) opens the Vault. **RESET** (STOP) clears the setup back to all movies. **SOUND** (PAUSE)
    turns the VCR sounds on or off. **WATCHLIST** (REC) spins only movies on your Plex watchlist (press again
    for all movies). **TV GUIDE** (the key with the little TV) opens the TV guide. Back on SPIN leaves the app.
  - **Channels 2–13** pick a genre: 2 is any genre, 3–13 your library's biggest genres. The lit channel is
    the genre you're spinning; landing on one shows its genre and how many movies it has.
  - The **SPIN SETUP** flap opens the spin setup over the VCR; the **PLEX** flap opens Options.
- **Spin setup**: Show (All movies / Haven't seen / Watchlist), Genre, Holiday (Christmas or Halloween), Length, Decade and Rotten Tomatoes score.
  Each choice says how many movies it has ("HORROR · 42"), and only choices that some movie has are offered,
  same as the phone. OK on a row opens all its choices in a list. Each TV remembers its Show choice.
  The watchlist comes from your plex.tv account (Plex's Discover service), matched to your library like the phone.
- **SPIN**: the VCR searches through titles on its green display, slows down, and pops up the pick's tape.
  Its VHS box slides in at full size, with the title, details, when it would end ("ENDS AROUND 9:02 PM") and
  the story beside it, and the VCR steps aside with the tape still in its tray. The box is a real 3D sleeve in
  perspective, painted on the TV while the VCR searches: the poster in a printed frame, and the movie's own
  title logo from Plex on the spine (typed when Plex has none). Each movie gets the same sleeve colors as on
  the phone.
- **Watch now**: the box and its details step off, the VCR comes back to the middle and takes the tape down
  into its slot, and its display says PLAY with the title while the tape starts. The TV cuts to the VCR's blue
  screen with PLAY in the corner, then to black with bands of tape tracking noise rolling up it, until the
  movie's picture comes and the black lifts off it. Stopping, it's the blue screen with STOP, and everything
  slides back. If you
  stopped partway before, it asks whether to resume (with when each would end). It tells Plex how far you got,
  so Plex can resume it later and mark it watched when you finish.
- **Watch the trailer** plays the movie's trailer from Plex: a trailer file you keep beside the movie, or one
  of Plex's online trailers (they come through your server; Plex Pass). Plex doesn't count it as watching the
  movie. A movie Plex has no trailer for says so on the button.
- **▶ (Right)** turns the box over to read the story, cast, specs and scores.
  Each title has the same back-cover design on both devices, drawn from classic rental,
  cinematic, early VHS and collector’s editions.
- **Spin again** won't give you a tape you've already had out tonight (while there are others).
  **◀** brings back the tape before (round to the newest after the first). **Back to the VCR** (or the
  remote's Back) returns to the VCR's keys. While a tape is out, the VCR's display shows its title.
- **✱ (Options)**: subtitles and sound track for the pick, reload movies, VCR sounds on/off, switch Plex server,
  sign out. While a movie plays, ✱ pauses it and offers subtitles and sound track; choosing one saves it in
  Plex (Plex's own apps use the same choice) and picks up where you were.
- **The Vault** (the VAULT key): your whole library as tapes on video-store shelves, one shelf per
  genre, A–Z along each, like the phone's Vault tab. A movie goes on its first genre that has at least 3 tapes;
  the rest are on "Other". Each spine has the same sleeve colors and studio as the movie's VHS box, its title
  logo from Plex (typed when Plex has none, or when the logo is too wide to read on a spine), a poster
  thumbnail and at most one store sticker. The focused tape tips out from its slot toward you: its foot stays put at
  the same size while its top swings out to twice as wide, and it stands back up when you move on. Roku can't tilt a
  picture in depth, so the spine is shown in 17 slices, each a little wider than the one below. Its box, year, length, rating, genre, score, seen mark and the start of its story show on the left. NEW ARRIVAL marks movies added in the last
  two weeks. Staff Pick marks older watchlist titles. Seen tapes are a little faded. **OK** takes the tape out: the VCR rewinds it (be kind!) and it
  pops up as the pick, with Watch now and the rest; **Back to the Vault** returns to the same spot.
  - **✱ Find & Filter** (from either view) narrows the shelves by seen or watchlist, shelf, runtime and decade,
    sorts them, and switches between **Shelves** and **Cover wall**, the same tapes as front covers. OK applies,
    Back cancels. Filters last until the app closes and don't touch the spin setup; the TV remembers the view.
- The movie list reloads every 5 minutes while you're choosing, so new movies show up.

## TV guide: your own channels
Live-TV channels made from your Plex shows, with a cable-box style guide. They don't need Tunarr, a tuner or
Plex's Live TV: each episode plays through Plex the same way a movie does, so a channel starts as quickly as
any episode would.

- **Make a channel** in Plex: make a **collection** named `Ch` + a number + a name, like **Ch 4 Seinfeld** or
  **Ch 1 Comedy Mix** (also fine: "Channel 12 - Law & Order"), in your TV library, and put the shows for that
  channel in it (whole shows, seasons or single episodes; a collection in a movie library makes a movie
  channel). To change a channel's number or name later, use **TV CH** in the phone app instead of renaming it
  in Plex by hand. Every episode of every show in it is on the channel. Collections named any other way are left
  alone. To keep them out of the way in Plex, set each one's Collection Mode to "Hide collection".
- **What's on** is shuffled per channel and worked out from the clock, so every TV agrees on what's on now,
  and nothing is stored anywhere. When a channel has played everything once, it reshuffles and goes round
  again. Adding or removing a show changes that channel's whole schedule.
- The app reads channels after loading movies, when opening a guide over 60 seconds old, and every half
  hour while browsing. A failed read keeps affected channels at their last complete version for this session.
  New incomplete channels stay out of the guide until they load. The open guide retries on its next
  15-second tick. ✱ in the guide reads the channels now.
- **The guide**: the highlighted program's picture, details and story on top; below, a row per channel and
  90 minutes across, with a gold mark at the time now. ▲ ▼ change channel, ◀ ▶ move through time (as far
  as 12 hours ahead), ▶▶ jumps 90 minutes later, ◀◀ back to now, OK (or ▶‖) watches that channel, Back
  returns to the VCR.
- **Watching**: the channel starts where its program is right now, with the VCR's tracking noise while it
  tunes in, the channel number in the TV's green in the corner and the program's banner along the bottom.
  ▲ ▼ change channel (round from the last to the first), OK shows what's on, ▶‖ pauses, Back returns to the
  guide on that channel. When a program ends, the next one starts. There's no skipping, as on real TV.
  **◀ or ▶ turns subtitles on or off** (CC ON / CC OFF shows in the corner, and the banner says which) for
  every channel; the TV remembers it, and they start off. (Not ✱: a Roku TV keeps that for its own
  picture settings while a video plays, and the app never hears it.) It overrides each file's own default by saving the choice in Plex for that
  episode, the same as choosing subtitles in Plex's apps. Off is also quicker to tune in: burning subtitles
  into the picture makes Plex convert the video.
- Watching a channel sends no playback progress or watched marks to Plex. Subtitle choices are saved as described above.

### Remote
| Key | On the VCR | In the spin setup | With a pick |
| --- | --- | --- | --- |
| ▲ ▼ ◀ ▶ | Move between the VCR's keys, channels and flaps | ▲ ▼ rows, ◀ ▶ change the choice | ▲ ▼ buttons; ▶ reads the back, ◀ the tape before |
| OK | Press the key | All the row's choices | Press the button |
| ▶‖ | Spin | Spin | Watch now |
| ◀◀ | Last pick | | Spin again |
| ▶▶ | Movies A–Z | | Watch the trailer |
| Back | Back to SPIN, then exit | Closes the flap | Back to the VCR |
| ✱ | Options | Options | Options |

In the Vault: ▲ ▼ move between shelves, ◀ ▶ along one, ◀◀ ▶▶ jump 10 tapes, OK (or ▶‖) takes the tape out,
✱ opens Find & Filter, Back returns to the VCR, on VAULT. (Options is ✱ everywhere else.)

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
  `BoxPainter.brs` paints the pick's VHS box in perspective while the VCR searches, `Vault.brs` draws the Vault's three screens
  (`VaultLogic.brs` does the shelving, filtering and sorting, `VaultSleeve.brs` the flat covers),
  `TvGuide.brs` is the TV guide and its player, `TvSchedule.brs` works out what's on each channel when).
  Only the tapes on and near the screen are built, a few dozen at a time.
- Check it: `cd roku && npm install && npm run lint` (BrighterScript, a free linter).
- **Try it on the Mac first**: `roku/.venv/bin/python roku/preview/serve.py`, then open http://localhost:8793 (in the Claude
  app, ask to start `roku-preview`). It runs this folder's app, unedited, in the free brs-engine simulator with a clickable
  remote, made-up movies and channels, and a test card for every video. It never contacts Plex or a TV. After a change, press
  "Restart with latest code". It can't show: real TV speed or picture memory, how sharp edges look on the bedroom TV (720p mode
  uses that TV's layout, but is still drawn at 1080p), resuming or joining a channel partway (the simulator always plays from
  the start), or whether a real file plays. Check those on the bedroom TV.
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
- **Pictures**: the Vault's midnight background, the VCR (its shadow, top plate, tray and tape, front panel, and the glass over its display),
  the VHS logo, the light, grain and wear on the box's cardboard and its shadow, the home-screen tile and the
  splash (the intro's first frame: the VCR up close with its display dark). It also writes `app/components/BoxGeometry.brs`: the camera the TV paints the VHS box with.
  Brushed metal, plastic and paper get their texture from seeded noise, so every build draws them the same.
  The iPhone app uses the same VCR pictures: after rebuilding them, copy `app/images/vcr_*.png` to the
  web app's `img/vcr/` and bump its version (`CACHE` in `sw.js`, `APP_VERSION` in `app.js`).
  Exception: leave the phone's `vcr_front.png` as it is. The TV uses a TV GUIDE key and the phone uses the TV tab.
- **Sounds**: the same VCR noises as the web app, saved as WAV files.
  `app/sounds/title.wav`, the intro's tune (at volume 75): Jake made it
  (`sounds/FlickPickIntro.mp3` in the project folder), converted with
  `ffmpeg -ss 0.03 -i sounds/FlickPickIntro.mp3 -ac 2 -ar 44100 -c:a pcm_s16le -map_metadata -1 -fflags +bitexact roku/app/sounds/title.wav`.
  `app/sounds/clicky.wav`, PLAY's click in the intro, is Jake's too (`sounds/Clicky.mp3`), made the same way
  but with `-ss 0.09`. The builder doesn't touch either.
- **Fonts**: VT323 with the VCR symbols added as pixels, Anton for spines, and Lato for the box's printing.
  They're free Google Fonts (SIL Open Font License); their licenses are in `app/fonts`. The "FLICK PICK" title
  is VHS/VCR OSD by sokXX (CC BY-SA 3.0), kept in the project's `fonts/` folder and copied in unchanged as
  `RR-OSD.ttf`; its credits go with it.

    python3 -m venv roku/.venv
    roku/.venv/bin/pip install fonttools pillow numpy
    roku/.venv/bin/python roku/tools/build_assets.py
