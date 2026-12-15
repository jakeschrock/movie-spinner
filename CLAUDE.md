# Flick Pick (formerly Rental Roulette)

iPhone PWA (plain HTML/CSS/JS, no build step), a Cloudflare Worker relay in `relay/`, and a Roku app in `roku/`. See README.md and roku/README.md.

## Set up on a new Mac

Only needed on a Mac where you'll work on the relay or the Roku app. The web app itself needs nothing installed.

| What | Which Mac | How to set it up | How to check it's there |
|---|---|---|---|
| Relay packages (`relay/node_modules`, includes Wrangler) | Whichever Mac works on the relay | `cd ~/Projects/"Movie Spinner"/relay && npm install` (needs Node/npm) | `relay/node_modules/.bin/wrangler` exists |
| Wrangler sign-in to Cloudflare (for `npx wrangler deploy`) | Same | `npx wrangler login` from `relay/` (Jake approves in the browser) | `npx wrangler whoami` shows the account |
| Roku linter (`roku/node_modules`, BrighterScript) | Whichever Mac works on the Roku app | `cd ~/Projects/"Movie Spinner"/roku && npm install` | `roku/node_modules/.bin/bsc` exists |
| Roku asset-builder Python env (`roku/.venv`) | Same, only if rebuilding fonts/pictures/sounds | `cd ~/Projects/"Movie Spinner" && /usr/bin/python3 -m venv roku/.venv && roku/.venv/bin/pip install fonttools pillow numpy` | `roku/.venv/bin/python -c "import fontTools, PIL, numpy"` works |
| TV list for sideloading (`roku/.roku-dev`) | Same | It syncs through Synology; if missing, add one line per TV: name, IP, developer password (see roku/README.md). Jake supplies the passwords | `roku/.roku-dev` exists |
| Pillow (only for `tools/make_icons.py`) | Only if regenerating icons | `/usr/bin/python3 -m pip install --user Pillow` | `/usr/bin/python3 -c "import PIL"` works |

`node_modules`, `.venv`, `.wrangler`, `out` and `.cache` are excluded from Synology sync, so each Mac installs its own.
