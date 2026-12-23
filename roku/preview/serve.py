#!/usr/bin/env python3
"""Flick Pick's Roku app in a browser tab: a pretend TV to try changes on before they go on a real one.

Zips up roku/app exactly as it is now, runs it in the free brs-engine simulator (index.html), and stands in
for Plex with made-up movies and channels. It never contacts Plex, your server or a TV, and only this Mac can
open it. Run it from anywhere:  roku/.venv/bin/python roku/preview/serve.py   then open http://localhost:8793
"""
import colorsys
import http.server
import io
import json
import random
import re
import shutil
import subprocess
import threading
import time
import urllib.parse
import zipfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

PORT = 8793
HERE = Path(__file__).resolve().parent
APP = HERE.parent / "app"
ENGINE = Path.home() / "Library/Application Support/Flick Pick/preview/node_modules"
CACHE = Path.home() / "Library/Caches/Flick Pick/preview"
CLIP = CACHE / "clip-v1.mp4"
ENGINE_FILES = {
    "/brs.api.js": ENGINE / "brs-engine/lib/brs.api.js",
    "/brs.worker.js": ENGINE / "brs-engine/lib/brs.worker.js",
    "/brs-sg.js": ENGINE / "brs-scenegraph/lib/brs-sg.js",
    "/assets/common.zip": ENGINE / "brs-scenegraph/assets/common.zip",
}
MACHINE = "preview-server"

# ---------------------------------------------------------------- made-up library

TITLES = (
    "Afterlight|Beacon|Blue Shift|Cold Orbit|Dark Matter|Deep Space|Echo Seven|Exodus|Gravity Well|Ice Moon|"
    "Last Contact|Lifeline|Lunar Sea|Mars Rising|Midnight Signal|Nightfall|Orbit Zero|Outpost|Parallax|"
    "Red Horizon|Solar Wind|Starbound|The Visitor|Time Loop|Voyager|Wild Skies|Zenith|After Hours|Black Ice|"
    "Breakaway|City Limits|Dead Heat|Exit 9|Fast Lane|Firestorm|Free Fall|Heat Wave|High Wire|Impact|Jetstream|"
    "Knockout|Last Run|Motor City|No Mercy|On the Run|Overdrive|Thunder|Velocity"
).split("|")
GENRES = ["Science Fiction", "Action", "Comedy", "Drama", "Horror", "Thriller", "Family", "Western", "Romance", "Animation"]
PEOPLE = "Dana Whitlock|Marcus Vale|June Okafor|Theo Lindqvist|Rosa Delgado|Sam Porter|Iris Chen|Walt Brandt".split("|")
SHOWS = {"Corner Booth": "Comedy", "Harbor Precinct": "Drama", "Saturday Robots": "Animation", "Porch Light": "Comedy"}


def make_library():
    r = random.Random(7)
    now = int(time.time())
    out = []
    names = list(TITLES)
    for tail in ("II", "III", "Returns", "Forever", "at Midnight", "and the Long Road Home"):
        names += [f"{t} {tail}" for t in r.sample(TITLES, 44)]
    names += ["Christmas at Pine Lake", "The Last Christmas Train", "Halloween on Elm Hill", "Pumpkin Night: A Halloween Story"]
    for i, title in enumerate(names):
        mins = r.randint(82, 158)
        genre = r.choices(GENRES, weights=[9, 8, 7, 6, 4, 3, 2, 2, 1, 1])[0]  # long shelves and short ones
        out.append({
            "ratingKey": str(1000 + i), "type": "movie", "title": title, "guid": f"plex://movie/{0xabc000 + i:x}",
            "year": r.choice([1979, 1984, 1987, 1991, 1994, 1999, 2004, 2011, 2016, 2023]),
            "duration": mins * 60000, "contentRating": r.choice(["PG", "PG-13", "R"]),
            "Genre": [{"tag": genre}, {"tag": r.choice(GENRES)}],
            "Director": [{"tag": r.choice(PEOPLE)}], "Role": [{"tag": p} for p in r.sample(PEOPLE, 3)],
            "viewCount": int(r.random() < 0.4),
            "viewOffset": 25 * 60000 if i % 11 == 0 else 0,
            "addedAt": now - (r.randint(1, 12) if i % 13 == 0 else r.randint(40, 900)) * 86400,
            "rating": r.randint(30, 98) / 10, "ratingImage": "rottentomatoes://image.rating.ripe",
            "audienceRating": r.randint(40, 97) / 10, "audienceRatingImage": "rottentomatoes://image.rating.upright",
            "summary": f"A made-up movie for trying out the TV app. In {title}, a stranger arrives in a quiet town with one "
                       "suitcase and a secret, and by the end of the long weekend nobody on Main Street is quite the same.",
            "tagline": "Some nights don’t end.",
            "thumb": f"/art/poster/{i}", "art": f"/art/still/{i}",
            # every third movie has no logo, so the app's typed title shows too
            "Image": [] if i % 3 == 0 else [{"type": "clearLogo", "url": f"/art/logo/{i}"}],
            "primaryExtraKey": "" if i % 4 == 0 else f"/library/metadata/9{1000 + i}",
        })
    return out


def make_shows():
    r = random.Random(3)
    out = {}
    for s, name in enumerate(SHOWS):
        eps = []
        for i in range(24):
            key = str(20000 + s * 100 + i)
            eps.append({
                "ratingKey": key, "type": "episode", "grandparentTitle": name, "title": f"Episode {i + 1}",
                "parentIndex": 1 + i // 12, "index": 1 + i % 12, "year": 1994, "contentRating": "TV-PG",
                "duration": r.randint(21, 47) * 60000, "thumb": f"/art/still/{s * 40 + i}",
                "summary": f"A made-up episode of {name}.",
            })
        out[str(20000 + s * 100 + 99)] = {"title": name, "eps": eps}
    return out


MOVIES = make_library()
SHOW_LIST = make_shows()
_show_keys = list(SHOW_LIST)
CHANNELS = {
    "31001": ("Ch 2 Comedy Mix", [_show_keys[0], _show_keys[3]]),
    "31002": ("Ch 4 Harbor Precinct", [_show_keys[1]]),
    "31003": ("Ch 7 Saturday Robots", [_show_keys[2]]),
}
BY_KEY = {m["ratingKey"]: m for m in MOVIES}
for _s in SHOW_LIST.values():
    BY_KEY.update({e["ratingKey"]: e for e in _s["eps"]})
CHOSEN = {}  # soundtrack and subtitles picked this run: "audio"/"subtitle" -> stream id


def details(item):
    subs = CHOSEN.get("subtitle", "0")
    audio = CHOSEN.get("audio", "11")
    return dict(item, Media=[{
        "container": "mp4", "videoCodec": "h264", "audioCodec": "aac", "videoProfile": "high", "bitrate": 500,
        "Part": [{"id": 1, "key": "/clip.mp4", "container": "mp4", "Stream": [
            {"id": 10, "streamType": 1, "codec": "h264"},
            {"id": 11, "streamType": 2, "codec": "aac", "displayTitle": "English (AAC Stereo)", "selected": audio == "11"},
            {"id": 12, "streamType": 2, "codec": "aac", "displayTitle": "Spanish (AAC Stereo)", "selected": audio == "12"},
            {"id": 13, "streamType": 3, "codec": "srt", "displayTitle": "English (SRT)", "selected": subs == "13"},
        ]}],
    }])


def box(field, items):
    return {"MediaContainer": {"size": len(items), "totalSize": len(items), field: items}}


def plex(method, path, q):
    """What Plex would answer, or None for a 404."""
    if path == "/api/v2/pins":
        return {"id": 424242, "code": "DEMO"}
    if path.startswith("/api/v2/pins/"):
        return {"id": 424242, "code": "DEMO", "authToken": "preview"}
    if path == "/api/v2/resources":
        return [{"name": "Preview Library", "provides": "server", "clientIdentifier": MACHINE, "owned": True, "accessToken": "preview",
                 "connections": [{"uri": f"http://localhost:{PORT}", "address": "localhost", "port": PORT,
                                  "local": True, "relay": False, "IPv6": False}]}]
    if path == "/library/sections/watchlist/all":
        return box("Metadata", MOVIES[5::9])
    if path == "/identity":
        return {"MediaContainer": {"size": 0, "machineIdentifier": MACHINE}}
    if path == "/library/sections":
        return box("Directory", [{"key": "1", "type": "movie", "title": "Movies"}, {"key": "2", "type": "show", "title": "TV"}])
    if path == "/library/sections/1/all":
        return box("Metadata", MOVIES)
    if path == "/library/sections/2/collections":
        return box("Metadata", [{"ratingKey": k, "title": v[0]} for k, v in CHANNELS.items()])
    if path == "/library/sections/1/collections":
        return box("Metadata", [])
    m = re.fullmatch(r"/library/collections/(\d+)/children", path)
    if m and m[1] in CHANNELS:
        return box("Metadata", [{"ratingKey": k, "type": "show", "title": SHOW_LIST[k]["title"]} for k in CHANNELS[m[1]][1]])
    m = re.fullmatch(r"/library/metadata/(\d+)/allLeaves", path)
    if m and m[1] in SHOW_LIST:
        return box("Metadata", SHOW_LIST[m[1]]["eps"])
    m = re.fullmatch(r"/library/metadata/(\d+)", path)
    if m:
        item = BY_KEY.get(m[1]) or (BY_KEY.get(m[1][1:]) if m[1][0] == "9" else None)
        return box("Metadata", [details(item)]) if item else None
    if path.startswith("/library/parts/") and method == "PUT":
        for which in ("audio", "subtitle"):
            if which + "StreamID" in q:
                CHOSEN[which] = q[which + "StreamID"]
        return {}
    if path in ("/:/timeline", "/:/scrobble", "/video/:/transcode/universal/stop"):
        return {}
    return None


# ---------------------------------------------------------------- pictures

def font(size, name="RR-Spine"):
    return ImageFont.truetype(str(APP / f"fonts/{name}.ttf"), max(8, int(size)))


def wrapped(title, f, width):
    lines = []
    for word in title.upper().split():
        if lines and f.getlength(lines[-1] + " " + word) <= width:
            lines[-1] += " " + word
        else:
            lines.append(word)
    return lines


def picture(path, w, h):
    m = re.fullmatch(r"/art/(poster|still|logo)/(\d+)", path)
    if not m:
        return None
    kind, n = m[1], int(m[2])
    title = MOVIES[n % len(MOVIES)]["title"]
    r = random.Random(n)
    hue = r.random()

    def rgb(shift, s, v):
        return tuple(int(c * 255) for c in colorsys.hsv_to_rgb((hue + shift) % 1, s, v))

    if kind == "logo":
        f = font(200)
        b = f.getbbox(title.upper())
        im = Image.new("RGBA", (b[2] - b[0] + 8, b[3] - b[1] + 8))
        ImageDraw.Draw(im).text((4 - b[0], 4 - b[1]), title.upper(), fill=(255, 255, 255, 255), font=f)
        im.thumbnail((w, h), Image.LANCZOS)
        return im
    im = Image.linear_gradient("L").resize((w, h))
    im = Image.composite(Image.new("RGB", (w, h), rgb(0.08, 0.75, 0.2)), Image.new("RGB", (w, h), rgb(0, 0.6, 0.85)), im)
    d = ImageDraw.Draw(im)
    cx, cy, rad = w * r.uniform(0.3, 0.7), h * r.uniform(0.25, 0.45), min(w, h) * r.uniform(0.18, 0.32)
    d.ellipse((cx - rad, cy - rad, cx + rad, cy + rad), fill=rgb(0.5, 0.45, 0.95))
    base = h * 0.62
    pts = [(0, h)] + [(w * i / 8, base + r.uniform(-0.1, 0.08) * h) for i in range(9)] + [(w, h)]
    d.polygon(pts, fill=rgb(0.08, 0.7, 0.12))
    if kind == "poster" and w >= 60:
        size = w / 5.2
        f = font(size)
        lines = wrapped(title, f, w * 0.88)
        while any(f.getlength(t) > w * 0.9 for t in lines) and size > 8:
            size *= 0.9
            f = font(size)
            lines = wrapped(title, f, w * 0.88)
        y = h * 0.95 - len(lines) * size * 1.2
        for t in lines:
            d.text(((w - f.getlength(t)) / 2, y), t, fill="white", font=f)
            y += size * 1.2
    return im


# ---------------------------------------------------------------- the app and its test movie

def app_files():
    return [p for p in sorted(APP.rglob("*")) if p.is_file() and p.name != ".DS_Store"]


def app_zip():
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=1) as z:
        for p in app_files():
            z.write(p, p.relative_to(APP).as_posix())
    return out.getvalue()


def app_info():
    build = re.search(r"^build_version=(\S+)", (APP / "manifest").read_text(), re.M)
    return {"build": build[1] if build else "?", "changed": max(p.stat().st_mtime for p in app_files())}


def make_clip():
    """Two hours of a moving test card with a running clock, to stand in for every movie and episode."""
    ffmpeg = shutil.which("ffmpeg") or shutil.which("ffmpeg", path="/opt/homebrew/bin:/usr/local/bin")
    if CLIP.exists():
        return
    if not ffmpeg:
        print("ffmpeg isn't installed, so movies won't play in the preview (brew install ffmpeg)", flush=True)
        return
    CACHE.mkdir(parents=True, exist_ok=True)
    tmp = CACHE / "making.mp4"
    done = subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-f", "lavfi", "-i", "testsrc=size=640x360:rate=2:duration=7200",
                           "-f", "lavfi", "-i", "anullsrc=r=44100:cl=stereo", "-shortest", "-c:v", "libx264", "-preset", "ultrafast",
                           "-pix_fmt", "yuv420p", "-g", "20", "-c:a", "aac", "-b:a", "32k", "-movflags", "+faststart", str(tmp)])
    if done.returncode == 0:
        tmp.rename(CLIP)
        print("Test movie ready", flush=True)


# ---------------------------------------------------------------- the web server

class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def reply(self, code, body=b"", kind="application/json", extra=None):
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        # the simulator needs an isolated page; nothing is cached, so it's always the newest code
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cache-Control", "no-store")
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        if self.command != "HEAD":
            try:
                self.wfile.write(body)
            except (BrokenPipeError, ConnectionResetError):
                pass

    def clip(self):
        if not CLIP.exists():
            return self.reply(404)
        size = CLIP.stat().st_size
        m = re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
        start = int(m[1]) if m else 0
        if start >= size:
            return self.reply(416, extra={"Content-Range": f"bytes */{size}"})
        end = min(int(m[2]) if m and m[2] else size - 1, start + 4_000_000 if m else size - 1, size - 1)
        with CLIP.open("rb") as f:
            f.seek(start)
            body = f.read(end - start + 1)
        extra = {"Accept-Ranges": "bytes"}
        if m:
            extra["Content-Range"] = f"bytes {start}-{end}/{size}"
        self.reply(206 if m else 200, body, "video/mp4", extra)

    def handle_any(self):
        length = int(self.headers.get("Content-Length") or 0)
        if length:
            self.rfile.read(length)
        # only this Mac, by this name: another website can't reach in through a borrowed address
        if self.headers.get("Host") not in (f"localhost:{PORT}", f"127.0.0.1:{PORT}"):
            return self.reply(403)
        target = self.path
        if target.startswith("/proxy/"):  # an address on the internet: answered here, never sent on
            real = urllib.parse.urlsplit(target[len("/proxy/"):])
            if not (real.hostname or "").endswith("plex.tv"):
                return self.reply(404)
            path, query = real.path, real.query
        else:
            path, query = urllib.parse.urlsplit(target)[2:4]
        q = {k: v[0] for k, v in urllib.parse.parse_qs(query).items()}
        if path == "/":
            return self.reply(200, (HERE / "index.html").read_bytes(), "text/html; charset=utf-8")
        if path == "/app.zip":
            return self.reply(200, app_zip(), "application/zip")
        if path == "/app.json":
            return self.reply(200, json.dumps(app_info()).encode())
        if path in ENGINE_FILES:
            f = ENGINE_FILES[path]
            if not f.exists():
                return self.reply(404)
            return self.reply(200, f.read_bytes(), "text/javascript" if f.suffix == ".js" else "application/zip")
        if path == "/clip.mp4":
            return self.clip()
        if path == "/photo/:/transcode":
            im = picture(q.get("url", ""), min(int(q.get("width", 300)), 2000), min(int(q.get("height", 450)), 2000))
            if not im:
                return self.reply(404)
            out = io.BytesIO()
            png = im.mode == "RGBA"
            im.save(out, "PNG" if png else "JPEG", quality=88)
            return self.reply(200, out.getvalue(), "image/png" if png else "image/jpeg")
        answer = plex(self.command, path, q)
        if answer is None:
            print("no answer for", self.command, path, flush=True)
            return self.reply(404)
        self.reply(201 if self.command == "POST" else 200, json.dumps(answer).encode())

    do_GET = do_HEAD = do_POST = do_PUT = handle_any

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    missing = [str(f) for f in ENGINE_FILES.values() if not f.exists()]
    if missing:
        raise SystemExit("The simulator isn't installed on this Mac. See \"Set up on a new Mac\" in CLAUDE.md.\nMissing: " + "\n".join(missing))
    threading.Thread(target=make_clip, daemon=True).start()
    print(f"Flick Pick TV preview: http://localhost:{PORT}", flush=True)
    http.server.ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
