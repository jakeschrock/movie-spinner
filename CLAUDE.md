# Flick Pick (formerly Rental Roulette)

iPhone PWA (plain HTML/CSS/JS, no build step), a Cloudflare Worker relay in `relay/`, and a Roku app in `roku/`. See README.md and roku/README.md.

## Set up on a new Mac

Only needed on a Mac where you'll work on the relay or the Roku app. The web app itself needs nothing installed.

| What | Which Mac | How to set it up | How to check it's there |
|---|---|---|---|
| Relay packages (`relay/node_modules`, includes Wrangler) | Whichever Mac works on the relay | `cd ~/Projects/"Flick Pick"/relay && npm install` (needs Node/npm) | `relay/node_modules/.bin/wrangler` exists |
| Wrangler sign-in to Cloudflare (for `npx wrangler deploy`) | Same | `npx wrangler login` from `relay/` (Jake approves in the browser: he signs in to Cloudflare with "Sign in with GitHub"; the login gives up after ~2 minutes, so tell him to click Allow promptly) | `npx wrangler whoami` shows the account |
| Roku linter (`roku/node_modules`, BrighterScript) | Whichever Mac works on the Roku app | `cd ~/Projects/"Flick Pick"/roku && npm install` (needs Node: `brew install node` if `npm` is missing) | `roku/node_modules/.bin/bsc` exists |
| BrightScript interpreter for the offline tests | Whichever Mac runs the tests | With Node/npm installed, run `npm install --prefix "$HOME/Library/Application Support/Flick Pick/tests" --ignore-scripts --no-audit --no-fund --save-exact brs@0.45.0` | From the project folder, `node --test tools/regression.test.cjs` |
| Roku asset-builder Python env (`roku/.venv`) | Same, only if rebuilding fonts/pictures/sounds | `cd ~/Projects/"Flick Pick" && /usr/bin/python3 -m venv roku/.venv && roku/.venv/bin/pip install fonttools pillow numpy` | `roku/.venv/bin/python -c "import fontTools, PIL, numpy"` works |
| Roku preview (runs the TV app in a browser tab; `.claude/launch.json` calls it `roku-preview`) | Whichever Mac works on the Roku app | Needs `roku/.venv` (row above) and `ffmpeg` (`brew install ffmpeg`, for the test movie). Then `npm install --prefix "$HOME/Library/Application Support/Flick Pick/preview" --ignore-scripts --no-audit --no-fund --save-exact brs-engine@2.7.3 brs-scenegraph@0.7.3` | `roku/.venv/bin/python roku/preview/serve.py` opens at http://localhost:8793 |
| TV list for sideloading (`roku/.roku-dev`) | Same | It syncs through Synology; if missing, add one line per TV: name, IP, developer password (see roku/README.md). Jake supplies the passwords | `roku/.roku-dev` exists |
| Pillow (only for `tools/make_icons.py`) | Only if regenerating icons | `/usr/bin/python3 -m pip install --user Pillow` | `/usr/bin/python3 -c "import PIL"` works |

`node_modules`, `.venv`, `.wrangler`, `out` and `.cache` are excluded from Synology sync, so each Mac installs its own.

## Trying Roku changes

Before putting a Roku change on a TV, start `roku-preview` in the browser pane, press "Turn on the TV", and let Jake try it there. What it can't show is listed in roku/README.md under "Change it".
