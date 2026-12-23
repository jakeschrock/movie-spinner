#!/usr/bin/env python3
"""Builds the Roku app's fonts, pictures and sounds into roku/app.

Everything is made here from code, locally and for free:
  - fonts: free Google Fonts (SIL Open Font License), downloaded once into roku/tools/.cache.
    The VCR symbols (play, stop, eject...) are drawn into a copy of VT323 as pixels on its own grid,
    the studio marks into a copy of Anton, and Lato is cut down to Western European letters.
    The changed copies are renamed, as the license asks. The title's font, VHS/VCR OSD (CC BY-SA), is kept in
    the project's fonts/ folder and copied in unchanged as RR-OSD.ttf, with its credits.
  - pictures: the VCR, its tray and tape, the VHS logo, the light, grain, wear and shadow of the box's
    cardboard, the tape's tracking noise, the tomato for Rotten Tomatoes scores, the home-screen tile and splash (the intro's first frame); and the camera the TV
    paints the VHS box with (app/components/BoxGeometry.brs).
  - sounds: the VCR noises the web app makes with Web Audio, written out as WAV files, except the tray's:
    those, and the tape starting to play, are real recordings (Pixabay), kept in the project's sounds/ folder
    with their credits and fitted to the VCR's animation.

    python3 -m venv roku/.venv
    roku/.venv/bin/pip install fonttools pillow numpy
    roku/.venv/bin/python roku/tools/build_assets.py
"""
import sleeves
import functools
import math
import random
import urllib.request
import wave
from pathlib import Path

import numpy as np
from fontTools import subset
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROKU = Path(__file__).resolve().parents[1]
APP = ROKU / 'app'
CACHE = ROKU / 'tools' / '.cache'
GF = 'https://raw.githubusercontent.com/google/fonts/main/'
SOURCES = {
    'VT323-Regular.ttf': 'ofl/vt323/VT323-Regular.ttf',
    'VT323-OFL.txt': 'ofl/vt323/OFL.txt',
    'Anton-Regular.ttf': 'ofl/anton/Anton-Regular.ttf',
    'Anton-OFL.txt': 'ofl/anton/OFL.txt',
    'Lato-Regular.ttf': 'ofl/lato/Lato-Regular.ttf',
    'Lato-Bold.ttf': 'ofl/lato/Lato-Bold.ttf',
    'Lato-Italic.ttf': 'ofl/lato/Lato-Italic.ttf',
    'Lato-Black.ttf': 'ofl/lato/Lato-Black.ttf',
    'Lato-BlackItalic.ttf': 'ofl/lato/Lato-BlackItalic.ttf',
    'Lato-OFL.txt': 'ofl/lato/OFL.txt',
}

BLUE = (0x1A, 0x2B, 0xB4)
SHADOW = (0x0A, 0x12, 0x60)
VFD = (0x5C, 0xFF, 0xD0)
LABEL_INK = (0x48, 0x48, 0xC8)


def src(name):
    """A source font or license from Google Fonts, downloaded the first time."""
    p = CACHE / name
    if not p.exists():
        CACHE.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(GF + SOURCES[name], timeout=60) as r:
            p.write_bytes(r.read())
    return p


# ---------------------------------------------------------------- fonts

def rect_pen(pen, x1, y1, x2, y2):
    # clockwise, as TrueType wants for an outer contour
    pen.moveTo((x1, y1))
    pen.lineTo((x1, y2))
    pen.lineTo((x2, y2))
    pen.lineTo((x2, y1))
    pen.closePath()


def poly_pen(pen, pts):
    # pts must go clockwise (y up)
    pen.moveTo(pts[0])
    for p in pts[1:]:
        pen.lineTo(p)
    pen.closePath()


# VT323 is drawn on 40-unit pixels: 10 pixels per letter, capitals 14 pixels tall.
PX = 40
PIXEL_GLYPHS = {
    0x25B6: ('rr_play', 80, [  # ▶
        'X.....', 'XX....', 'XXX...', 'XXXX..', 'XXXXX.', 'XXXXXX',
        'XXXXX.', 'XXXX..', 'XXX...', 'XX....', 'X.....']),
    0x25C0: ('rr_rewind', 80, [  # ◀
        '.....X', '....XX', '...XXX', '..XXXX', '.XXXXX', 'XXXXXX',
        '.XXXXX', '..XXXX', '...XXX', '....XX', '.....X']),
    0x25A0: ('rr_stop', 120, ['XXXXXXXX'] * 8),  # ■
    0x23CF: ('rr_eject', 80, [  # ⏏
        '...XX...', '..XXXX..', '.XXXXXX.', 'XXXXXXXX', 'XXXXXXXX',
        '........', '........', 'XXXXXXXX', 'XXXXXXXX']),
    0x25CF: ('rr_dot', 120, [  # ●
        '..XXXX..', '.XXXXXX.', 'XXXXXXXX', 'XXXXXXXX',
        'XXXXXXXX', 'XXXXXXXX', '.XXXXXX.', '..XXXX..']),
    0x25CB: ('rr_ring', 120, [  # ○
        '..XXXX..', '.X....X.', 'X......X', 'X......X',
        'X......X', 'X......X', '.X....X.', '..XXXX..']),
    0x2605: ('rr_star', 80, [  # ★
        '....X....', '....X....', '...XXX...', 'XXXXXXXXX', '.XXXXXXX.',
        '..XXXXX..', '..XXXXX..', '.XX...XX.', '.X.....X.']),
    0x25B2: ('rr_up', 120, [  # ▲
        '...XX...', '...XX...', '..XXXX..', '..XXXX..',
        '.XXXXXX.', '.XXXXXX.', 'XXXXXXXX']),
    0x25BC: ('rr_down', 120, [  # ▼
        'XXXXXXXX', '.XXXXXX.', '.XXXXXX.', '..XXXX..',
        '..XXXX..', '...XX...', '...XX...']),
    0x2016: ('rr_pause', 80, ['XX..XX'] * 11),  # ‖ (after ▶, the remote's play/pause key)
    0x2731: ('rr_options', 80, [  # ✱ (the remote's options key)
        '....X....', '.X..X..X.', '..X.X.X..', '...XXX...', 'XXXXXXXXX',
        '...XXX...', '..X.X.X..', '.X..X..X.', '....X....']),
}


def pixel_drawer(rows, y0):
    w = max(len(r) for r in rows)
    h = len(rows)
    x0 = (400 - w * PX) // 2

    def draw(pen):
        for r, row in enumerate(rows):
            top = y0 + (h - r) * PX
            c = 0
            while c < len(row):
                if row[c] != 'X':
                    c += 1
                    continue
                start = c
                while c < len(row) and row[c] == 'X':
                    c += 1
                rect_pen(pen, x0 + start * PX, top - PX, x0 + c * PX, top)
    return draw


def add_glyphs(font, glyphs):
    """glyphs: {codepoint: (name, draw(pen), advance)}"""
    glyf, hmtx = font['glyf'], font['hmtx']
    for cp, (name, draw, adv) in glyphs.items():
        pen = TTGlyphPen(None)
        draw(pen)
        g = pen.glyph()
        g.recalcBounds(glyf)
        glyf[name] = g  # also appends it to the glyph order
        hmtx[name] = (adv, g.xMin)
        for t in font['cmap'].tables:
            if t.isUnicode():
                t.cmap[cp] = name


def rename(font, family, style='Regular'):
    full = family if style == 'Regular' else f'{family} {style}'
    ps = f"{family.replace(' ', '')}-{style.replace(' ', '')}"
    names = {1: family, 2: style, 3: f'{ps};flick-pick', 4: full, 6: ps, 16: family, 17: style}
    for rec in font['name'].names:
        if rec.nameID in names:
            rec.string = names[rec.nameID]


def build_vt323():
    f = TTFont(src('VT323-Regular.ttf'))
    if 'DSIG' in f:
        del f['DSIG']
    add_glyphs(f, {cp: (name, pixel_drawer(rows, y0), 400) for cp, (name, y0, rows) in PIXEL_GLYPHS.items()})
    rename(f, 'Flick Pick VCR')
    f.save(APP / 'fonts' / 'RR-VCR.ttf')


def star_points(cx, cy, r_out, r_in, n, start=90):
    pts = []
    for i in range(n * 2):
        ang = math.radians(start - i * 180 / n)  # going clockwise
        r = r_out if i % 2 == 0 else r_in
        pts.append((round(cx + r * math.cos(ang)), round(cy + r * math.sin(ang))))
    return pts


def build_anton():
    f = TTFont(src('Anton-Regular.ttf'))
    if 'DSIG' in f:
        del f['DSIG']
    # sized like Anton's own black square (■): 1500 units tall, 1652 wide
    cx, cy, adv = 826, 750, 1652
    circle = [(round(cx + 750 * math.cos(math.radians(90 - i * 5))), round(cy + 750 * math.sin(math.radians(90 - i * 5))))
              for i in range(72)]
    add_glyphs(f, {
        0x2605: ('rr_star', lambda pen: poly_pen(pen, star_points(cx, cy - 40, 820, 330, 5)), adv),  # ★
        0x25CF: ('rr_dot', lambda pen: poly_pen(pen, circle), adv),  # ●
        0x2726: ('rr_spark', lambda pen: poly_pen(pen, star_points(cx, cy, 800, 210, 4)), adv),  # ✦
    })
    rename(f, 'Flick Pick Spine')
    f.save(APP / 'fonts' / 'RR-Spine.ttf')


LATIN = (list(range(0x20, 0x7F)) + list(range(0xA0, 0x180))
         + [0x2013, 0x2014, 0x2018, 0x2019, 0x201A, 0x201C, 0x201D, 0x201E, 0x2022, 0x2026, 0x2032, 0x2033,
            0x20AC, 0x2122, 0x2212, 0x25CF])


def build_lato():
    for style, out in [('Regular', 'RR-Text.ttf'), ('Bold', 'RR-Text-Bold.ttf'), ('Italic', 'RR-Text-Italic.ttf'),
                       ('Black', 'RR-Text-Black.ttf')]:
        f = TTFont(src(f'Lato-{style}.ttf'))
        opts = subset.Options()
        opts.layout_features = ['kern', 'liga', 'calt']
        opts.name_IDs = ['*']
        opts.name_languages = ['*']
        opts.drop_tables += ['DSIG']
        s = subset.Subsetter(opts)
        s.populate(unicodes=LATIN)
        s.subset(f)
        rename(f, 'Flick Pick Text', style)
        f.save(APP / 'fonts' / out)


def build_osd():
    """The "FLICK PICK" title's font, copied unchanged from the project's fonts/ folder with its credits."""
    fonts = ROKU.parent / 'fonts'
    (APP / 'fonts' / 'RR-OSD.ttf').write_bytes((fonts / 'vhs-vcr-osd.ttf').read_bytes())
    (APP / 'fonts' / 'VHS-VCR-OSD-CREDITS.txt').write_bytes((fonts / 'vhs-vcr-osd-CREDITS.txt').read_bytes())


def build_fonts():
    (APP / 'fonts').mkdir(parents=True, exist_ok=True)
    build_vt323()
    build_osd()
    build_anton()
    build_lato()
    note = ('\n\nFlick Pick changes: {}. The changed font is renamed "{}" as this license asks.\n')
    for lic, what, name in [
        ('VT323-OFL.txt', 'added VCR symbols (play, rewind, stop, eject, dot, ring, star, arrows, pause, options) drawn as pixels', 'Flick Pick VCR'),
        ('Anton-OFL.txt', 'added a star, a dot and a four-point star', 'Flick Pick Spine'),
        ('Lato-OFL.txt', 'kept only Western European letters and punctuation', 'Flick Pick Text'),
    ]:
        text = src(lic).read_text(encoding='utf-8-sig')
        (APP / 'fonts' / lic).write_text(text + note.format(what, name), encoding='utf-8')


# ---------------------------------------------------------------- pictures

S = 2  # draw at twice the size, then shrink, for smooth edges


def font(name, size):
    files = {
        'vt': src('VT323-Regular.ttf'), 'black': src('Lato-Black.ttf'), 'bold': src('Lato-Bold.ttf'),
        'regular': src('Lato-Regular.ttf'), 'blackitalic': src('Lato-BlackItalic.ttf'),
    }
    return ImageFont.truetype(str(files[name]), round(size * S))


def hexrgb(h, a=255):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def shrink(img):
    return img.resize((img.width // S, img.height // S), Image.LANCZOS)


def sx(v):
    return round(v * S)


# ---------------------------------------------------------------- realistic drawing
# The VCR, tape and box are drawn in float arrays at S times their size: brushed metal, plastic and paper
# get their texture from seeded noise (so every build draws them the same), and edges get their light
# from a light above and a little to the left.

LIGHT = (-.45, -.9)


def resize_arr(a, w, h):
    if a.ndim == 3:
        return np.dstack([resize_arr(a[..., i], w, h) for i in range(a.shape[2])])
    return np.asarray(Image.fromarray(np.asarray(a, np.float32)).resize((w, h), Image.BILINEAR))


def gblur(a, sigma, edge=False):
    """A Gaussian blur of a float array, (h, w) or (h, w, c); sigma in array pixels."""
    a = np.asarray(a, np.float32)
    if sigma <= 0:
        return a
    h, w = a.shape[:2]
    if sigma > 6:  # big blurs are done smaller
        f = int(sigma // 3)
        return resize_arr(gblur(resize_arr(a, max(2, w // f), max(2, h // f)), sigma / f, edge), w, h)
    r = int(math.ceil(sigma * 3))
    k = np.exp(-.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    mode = 'edge' if edge else 'constant'
    more = [(0, 0)] * (a.ndim - 2)
    p = np.pad(a, [(r, r), (0, 0)] + more, mode=mode)
    a = sum(k[i] * p[i:i + h] for i in range(2 * r + 1))
    p = np.pad(a, [(0, 0), (r, r)] + more, mode=mode)
    return sum(k[i] * p[:, i:i + w] for i in range(2 * r + 1))


def shift(a, dx, dy):
    """Moves an array by whole pixels, filling with 0."""
    out = np.zeros_like(a)
    h, w = a.shape[:2]
    out[max(0, dy):h + min(0, dy), max(0, dx):w + min(0, dx)] = a[max(0, -dy):h - max(0, dy), max(0, -dx):w - max(0, dx)]
    return out


def fnoise(w, h, cw, ch, rng):
    """Smooth noise, about -1..1, with features cw x ch array pixels big."""
    small = rng.standard_normal((max(2, round(h / ch)), max(2, round(w / cw)))).astype(np.float32)
    return np.asarray(Image.fromarray(small).resize((w, h), Image.BICUBIC))


def bevel(mask, sigma):
    """How much each edge of a raised shape faces the light: about +1 lit, -1 in shade, 0 on the flat."""
    g = gblur(mask, sigma)
    gy, gx = np.gradient(g)
    return -(gx * LIGHT[0] + gy * LIGHT[1]) * sigma * 2.5


class Canvas:
    """A picture being drawn at S times its size. Coordinates passed in are at 1x."""

    def __init__(self, w, h):
        self.w, self.h = sx(w), sx(h)
        self.rgb = np.zeros((self.h, self.w, 3), np.float32)
        self.a = np.zeros((self.h, self.w), np.float32)
        self.Y, self.X = np.mgrid[0:self.h, 0:self.w].astype(np.float32) / S  # 1x coordinates of each pixel

    def mask(self, draw):
        m = Image.new('L', (self.w, self.h), 0)
        draw(ImageDraw.Draw(m))
        return np.asarray(m, np.float32) / 255

    def rect(self, x0, y0, x1, y1, r=0):
        box = [sx(x0), sx(y0), sx(x1) - 1, sx(y1) - 1]
        return self.mask(lambda d: d.rounded_rectangle(box, sx(r), fill=255) if r else d.rectangle(box, fill=255))

    def poly(self, pts):
        return self.mask(lambda d: d.polygon([(sx(x), sx(y)) for x, y in pts], fill=255))

    def ellipse(self, x0, y0, x1, y1):
        return self.mask(lambda d: d.ellipse([sx(x0), sx(y0), sx(x1), sx(y1)], fill=255))

    def text_mask(self, xy, text, fnt, anchor='la', track=0):
        """Text as a mask; track adds space between letters (1x pixels)."""
        def draw(d):
            if not track:
                d.text((sx(xy[0]), sx(xy[1])), text, font=fnt, fill=255, anchor=anchor)
                return
            widths = [d.textlength(ch, font=fnt) for ch in text]
            total = sum(widths) + sx(track) * (len(text) - 1)
            x = sx(xy[0]) - (total / 2 if anchor[0] == 'm' else total if anchor[0] == 'r' else 0)
            for ch, cw in zip(text, widths):
                d.text((x, sx(xy[1])), ch, font=fnt, fill=255, anchor='l' + anchor[1])
                x += cw + sx(track)
        return self.mask(draw)

    def paint(self, color, alpha):
        """Lays color (an rgb tuple, hex string or (h, w, 3) array) over the picture where alpha (0..1) says."""
        if isinstance(color, str):
            color = hexrgb(color)[:3]
        alpha = np.clip(np.broadcast_to(np.asarray(alpha, np.float32), self.a.shape), 0, 1)
        color = np.broadcast_to(np.asarray(color, np.float32), self.rgb.shape)
        out = alpha + self.a * (1 - alpha)
        keep = (self.a * (1 - alpha))[..., None]
        self.rgb = (color * alpha[..., None] + self.rgb * keep) / np.where(out > 0, out, 1)[..., None]
        self.a = out

    def light(self, amount, where=1.0):
        """Lightens (amount > 0) or darkens (< 0) by that share, only where the picture is."""
        amount = np.asarray(amount, np.float32) * where
        self.rgb = np.where((amount > 0)[..., None], self.rgb + (255 - self.rgb) * np.clip(amount, 0, 1)[..., None],
                            self.rgb * (1 - np.clip(-amount, 0, 1))[..., None])

    def grad(self, stops, y0=None, y1=None):
        """A vertical gradient of hex colors as an (h, w, 3) array, from 1x row y0 to y1 (default: all)."""
        y0 = 0 if y0 is None else y0
        y1 = self.h / S if y1 is None else y1
        t = np.clip((self.Y[:, :1] - y0) / (y1 - y0), 0, 1)[:, 0]
        cols = [np.interp(t, [p for p, _ in stops], [hexrgb(c)[i] for _, c in stops]) for i in range(3)]
        return np.repeat(np.stack(cols, -1)[:, None, :], self.w, axis=1).astype(np.float32)

    def image(self, full=False):
        arr = np.dstack([np.clip(self.rgb, 0, 255), np.clip(self.a, 0, 1) * 255]).astype(np.uint8)
        img = Image.fromarray(arr)
        return img if full else shrink(img)


def brushed(c, stops, seed, streak=5.0, grain=3.0, y0=None, y1=None):
    """Brushed aluminum: a gradient with fine horizontal streaks."""
    rng = np.random.default_rng(seed)
    n = fnoise(c.w, c.h, c.w / 3, 1, rng) * .6 + fnoise(c.w, c.h, sx(18), 1, rng) * .4
    g = rng.standard_normal((c.h, c.w)).astype(np.float32)
    return c.grad(stops, y0, y1) + (n * streak + g * grain)[..., None]


def plastic(c, stops, seed, grain=4.0, y0=None, y1=None):
    """Matte molded plastic: a gradient with a fine, even grain."""
    rng = np.random.default_rng(seed)
    g = fnoise(c.w, c.h, 1.5, 1.5, rng) * .7 + rng.standard_normal((c.h, c.w)).astype(np.float32) * .5
    return c.grad(stops, y0, y1) + (g * grain)[..., None]


def recess(c, m, depth=1.0, sigma=1.5, where=None):
    """Makes the shape m look sunk into the surface: shade inside its top edge, a lit lip at the bottom."""
    where = c.a if where is None else where
    c.light(-bevel(m, sx(sigma)) * .55 * depth, where)
    inside = gblur(shift(1 - m, 0, sx(1.5 * depth)), sx(sigma)) * m
    c.light(-inside * .7 * depth, where)


def raise_(c, m, strength=.5, sigma=1.0):
    """Light on the top and left edges of a raised shape, shade on the bottom and right."""
    c.light(bevel(m, sx(sigma)) * strength, m)


def soft_shadow(c, m, dx, dy, blur, strength, color=(0, 0, 0)):
    c.paint(color, gblur(shift(m, sx(dx), sx(dy)), sx(blur)) * strength)


def key_symbol(d, name, cx, cy, size, color):
    """The VCR's key symbols, drawn as shapes (no font has them all)."""
    s = size * S
    if name == 'play':
        d.polygon([(cx - s * .35, cy - s * .45), (cx - s * .35, cy + s * .45), (cx + s * .45, cy)], fill=color)
    elif name in ('ff', 'rew'):
        sign = 1 if name == 'ff' else -1
        for off in (-.3, .3):
            bx = cx + off * s
            d.polygon([(bx - sign * s * .3, cy - s * .35), (bx - sign * s * .3, cy + s * .35), (bx + sign * s * .3, cy)], fill=color)
    elif name == 'stop':
        d.rectangle([cx - s * .32, cy - s * .32, cx + s * .32, cy + s * .32], fill=color)
    elif name == 'pause':
        for off in (-.22, .22):
            d.rectangle([cx + off * s - s * .1, cy - s * .35, cx + off * s + s * .1, cy + s * .35], fill=color)
    elif name == 'rec':
        d.ellipse([cx - s * .3, cy - s * .3, cx + s * .3, cy + s * .3], fill=color)
    elif name == 'eject':
        d.polygon([(cx - s * .4, cy + s * .05), (cx + s * .4, cy + s * .05), (cx, cy - s * .4)], fill=color)
        d.rectangle([cx - s * .4, cy + s * .18, cx + s * .4, cy + s * .34], fill=color)
    elif name == 'tv':  # a little TV set with rabbit ears
        w = max(2, round(s * .09))
        d.rounded_rectangle([cx - s * .42, cy - s * .2, cx + s * .42, cy + s * .4], radius=s * .08, outline=color, width=w)
        d.line([cx - s * .22, cy - s * .48, cx, cy - s * .22], fill=color, width=w)
        d.line([cx + s * .22, cy - s * .48, cx, cy - s * .22], fill=color, width=w)
    elif name == 'power':
        r = s * .32
        d.arc([cx - r, cy - r, cx + r, cy + r], start=-60, end=240, fill=color, width=max(2, round(s * .09)))
        d.line([cx, cy - r * 1.25, cx, cy - r * .1], fill=color, width=max(2, round(s * .09)))


# The VCR is 1100 x 275 on the TV (same proportions as the web app's), drawn in layers: its shadow, the top
# plate behind, the tray that rises out of the slot, the front panel, and glass over the live display.
VW, VH = 1100, 275
KEY_X = [(33, 98.3), (108.2, 173.5), (183.4, 287.9), (297.8, 363.1)]
KEY_ROWS = [(54, 85), (98, 129)]
KEY_SYMBOLS = [['tv', 'rew', 'play', 'ff'], ['eject', 'stop', 'pause', 'rec']]
# The keys are the app's menu, so they're printed with what they do (PLAY's green tag says SPIN)
KEY_TAGS = [['TV GUIDE', 'LAST PICK', 'SPIN', 'MOVIES'], ['VAULT', 'RESET', 'SOUND', 'WATCHLIST']]
WINDOW = (429, 27.5, 1067, 154)  # the display; its text is drawn live on the TV
CHAN_Y = 170                     # the channel buttons, 44 x 28, every 54 from x 429
TRAY_PAD = 20                    # room beside the tray picture for its shadow


def band(v, at, half):
    """1 at `at`, falling to 0 `half` away: for thin lines of light and shade."""
    return np.clip(1 - np.abs(v - at) / half, 0, 1)


def groove(c, box, r, where):
    """A line pressed into the metal: shade along it, light just below."""
    def outline(dy):
        b = [sx(box[0]), sx(box[1] + dy), sx(box[2]) - 1, sx(box[3] + dy) - 1]
        return c.mask(lambda d: d.rounded_rectangle(b, sx(r), outline=255, width=S))
    c.light(.45 * outline(.8), where)
    c.light(-.5 * outline(0), where)


def draw_vcr_key(c, x0, x1, y0, y1, symbol, state, seed):
    """A piano key standing out of its slot ('up' or 'lit'), or pushed in ('down')."""
    down = state == 'down'
    if down:
        y0, y1 = y0 + 2, y1 + 1.5
    km = c.rect(x0, y0, x1, y1, 2)
    top = 0 if down else 3.5  # seen a little from above, a key that stands out shows its top
    if not down:
        soft_shadow(c, km, 0, 2.5, 1.6, .8)
    face = {'up': [(0, '#5a5d62'), (.25, '#4a4d52'), (1, '#2c2e32')],
            'lit': [(0, '#74777d'), (.25, '#606369'), (1, '#3e4045')],
            'down': [(0, '#2a2c2f'), (1, '#1f2124')]}[state]
    c.paint(plastic(c, face, seed, 3, y0 + top, y1), km)
    if top:
        tm = c.rect(x0, y0, x1, y0 + top + 1, 2) * km
        hi = '#a6a9ae' if state == 'lit' else '#8c8f94'
        c.paint(plastic(c, [(0, hi), (1, '#6d7075')], seed + 1, 2, y0, y0 + top), tm)
        c.light(-.45 * band(c.Y, y0 + top, .7), km)
    raise_(c, km, .4, .8)
    if down:  # the slot's edge shades the top of a pushed-in key
        c.light(-.75 * gblur(shift(1 - km, 0, sx(2.5)), sx(1.5)) * km, km)
    sym = c.mask(lambda d: key_symbol(d, symbol, sx((x0 + x1) / 2), sx((y0 + top + y1) / 2), 13, 255))
    color = '#e8473c' if symbol == 'rec' else '#ffffff' if state == 'lit' else '#dedfe0'
    c.paint(color, sym * (.75 if down else .92))


@functools.lru_cache(maxsize=None)
def vcr_front(play_down=False, chan_blank=None, full=False):
    """The front panel, with its plinth. play_down presses PLAY in; chan_blank leaves one channel unnumbered;
    full keeps it at S times its size (the TV shows the VCR large on the home screen)."""
    c = Canvas(VW + 6, VH + 31)
    Y, X = c.Y, c.X

    # the plinth under the front, on rubber feet
    for fx in (46, 984):
        foot = c.rect(fx, VH + 18, fx + 70, VH + 29, 3)
        c.paint(plastic(c, [(0, '#1c1c1d'), (1, '#080808')], 3, 2, VH + 18, VH + 29), foot)
    base = c.rect(20, VH - 4, 1080, VH + 24, 3)
    c.paint(plastic(c, [(0, '#323336'), (1, '#18191b')], 5, 4, VH, VH + 24), base)
    raise_(c, base, .35, 1)
    vents = c.mask(lambda d: [d.rounded_rectangle([sx(x), sx(VH + 9), sx(x + 3), sx(VH + 19)], S, fill=255)
                              for x in np.arange(392, 708, 7)])
    c.paint('#050505', vents)
    recess(c, vents, 1, .8, base)

    face = c.rect(0, 0, VW, VH, 3)
    soft_shadow(c, face, 0, 3, 3, .75)  # the front overhangs the plinth
    metal = brushed(c, [(0, '#eef0f2'), (.45, '#d4d6d9'), (1, '#b3b5b8')], 11, y0=0, y1=VH)
    sheen = 9 * np.exp(-((Y - 58) / 42) ** 2) - 12 * ((X - VW / 2) / (VW / 2)) ** 2
    c.paint(metal + sheen[..., None], face)
    raise_(c, face, .5, 1.2)
    c.light(.65 * band(Y, .8, 1), face)    # the top edge catches the light
    c.light(-.2 * band(Y, 3.2, .8), face)  # and turns down into the front

    ink, ink2 = '#3d3f43', '#5c5f63'
    tag = font('bold', 9.5)
    c.paint(ink2, c.text_mask((VW - 33, 14), 'MODEL FP-1985', tag, 'rm', 1.4) * .9)

    # the keys, in their slots
    for r, (y0, y1) in enumerate(KEY_ROWS):
        slot = c.rect(KEY_X[0][0] - 3, y0 - 3, KEY_X[3][1] + 3, y1 + 4, 3)
        c.paint(plastic(c, [(0, '#0c0c0d'), (1, '#1a1b1d')], 7 + r, 2), slot)
        recess(c, slot, 1, 1.2, face)
        for k, (x0, x1) in enumerate(KEY_X):
            state = 'lit' if (r, k) == (0, 0) else 'down' if (play_down and (r, k) == (0, 2)) else 'up'
            draw_vcr_key(c, x0, x1, y0, y1, KEY_SYMBOLS[r][k], state, 100 + r * 10 + k)
    for k, (x0, x1) in enumerate(KEY_X):
        cx = (x0 + x1) / 2
        if k == 2:  # PLAY, on a green tag
            pm = c.rect(x0, 35, x1, 47.5, 1)
            c.paint(plastic(c, [(0, '#46b650'), (1, '#37a041')], 9, 2), pm)
            c.paint('#ffffff', c.text_mask((cx, 41.5), KEY_TAGS[0][2], font('bold', 10.5), 'mm', 1.2) * .95)
        elif k == 0:
            c.paint(ink, c.text_mask((x0, 41.5), KEY_TAGS[0][k], tag, 'lm', 1.2) * .9)
        else:
            c.paint(ink, c.text_mask((cx, 41.5), KEY_TAGS[0][k], tag, 'mm', 1.2) * .9)
        color = '#b33228' if k == 3 else ink
        c.paint(color, c.text_mask((cx, 143), KEY_TAGS[1][k], tag, 'mm', 1.2) * .9)

    # what it can do, and whose it is
    vm = c.rect(33, 161, 77, 178, 2.5) - c.rect(35, 163, 75, 176, 1.5)
    c.paint(ink, vm * .9)
    c.paint(ink, c.text_mask((55, 169.5), 'VHS', font('blackitalic', 11.5), 'mm') * .9)
    c.paint(ink2, c.text_mask((88, 169.5), '4-HEAD  ·  HI-FI STEREO  ·  ON-SCREEN PROGRAM', tag, 'lm', 1.2) * .9)
    c.paint('#232426', c.text_mask((33, 194), 'FLICK PICK', font('black', 27), 'la', 1.5) * .96)
    c.paint(ink, c.text_mask((34, 229), 'Video Cassette Recorder', font('regular', 15.5), 'la', .6) * .92)
    ir = c.rect(352, 196, 404, 226, 3)  # the remote's sensor window
    c.paint(c.grad([(0, '#3a1013'), (1, '#160506')], 196, 226), ir)
    c.light(.22 * np.clip(1 - (Y - 196) / 12, 0, 1), ir)
    recess(c, ir, 1, 1, face)

    # the display: a black bezel sunk into the metal, and the dark glass
    x0, y0, x1, y1 = WINDOW
    bez = c.rect(x0 - 6, y0 - 6, x1 + 6, y1 + 6, 6)
    c.paint(plastic(c, [(0, '#1b1c1e'), (1, '#2b2d30')], 21, 2), bez)
    recess(c, bez, 1.2, 1.6, face)
    win = c.rect(x0, y0, x1, y1, 4)
    w, h = (x1 - x0), (y1 - y0)
    dist = np.sqrt(((X - x0 - w * .4) / (w * .75)) ** 2 + ((Y - y0 - h * .4) / (h * .75)) ** 2).clip(0, 1)[..., None]
    a, b = np.array([30, 40, 38], np.float32), np.array([6, 9, 9], np.float32)
    c.paint(a + (b - a) * dist + fnoise(c.w, c.h, 1, 1, np.random.default_rng(23))[..., None] * 1.5, win)
    recess(c, win, .9, 1, bez)
    ghost = font('vt', 15)  # the display's unlit legends
    c.paint(VFD, c.text_mask((490, 146), 'TIMER    VCR    TV    AUTO    HI-FI    STEREO    REPEAT', ghost, 'lm', 1) * .13)
    c.paint(VFD, c.text_mask((455.5, 46), 'REC', ghost, 'mm') * .16)
    c.paint(VFD, c.text_mask((455.5, 122), 'SLP', font('vt', 24), 'mm') * .11)
    sp = c.text_mask((455.5, 98), 'SP', font('vt', 24), 'mm')
    c.paint(VFD, gblur(sp, sx(3)) * .7)
    c.paint(VFD, sp)

    # channel buttons 2-13, in a strip under the display
    strip = c.rect(x0 - 5, CHAN_Y - 4.5, x1 + 5, CHAN_Y + 33, 3)
    c.paint(plastic(c, [(0, '#0f1011'), (1, '#1b1c1e')], 25, 2), strip)
    recess(c, strip, 1, 1.2, face)
    buttons = c.mask(lambda d: [d.rounded_rectangle([sx(x0 + 54 * i), sx(CHAN_Y), sx(x0 + 54 * i + 44.4) - 1, sx(CHAN_Y + 28) - 1],
                                                    sx(2), fill=255) for i in range(12)])
    soft_shadow(c, buttons, 0, 1.5, 1.2, .7)
    c.paint(plastic(c, [(0, '#3a3e42'), (.2, '#2e3236'), (1, '#1c1e21')], 27, 2.5, CHAN_Y, CHAN_Y + 28), buttons)
    raise_(c, buttons, .45, .8)
    nums = c.mask(lambda d: [d.text((sx(x0 + 54 * i + 22.2), sx(CHAN_Y + 14)), str(i + 2), font=font('vt', 23), fill=255,
                                    anchor='mm') for i in range(12) if i != chan_blank])
    c.paint('#5f6864', nums * .9)

    # two flaps: the spin setup's filters, and Plex
    for fx0, fx1, words in ((x0, 748, 'SPIN SETUP  ·  FILTERS'), (748, x1, 'PLEX  ·  RELOAD LIBRARY')):
        groove(c, (fx0, 212, fx1, 258), 2, face)
        cx = (fx0 + fx1) / 2
        notch = c.ellipse(cx - 20, 206, cx + 20, 220) * (Y >= 212)
        recess(c, notch, .8, 1.2, face)
        c.paint(ink2, c.text_mask((cx, 240), words, tag, 'mm', 1.2) * .85)
    return c.image(full)


def vcr_key_down():
    """PLAY pushed in: the same spot of the front, shown over it."""
    x0, y0 = int(KEY_X[2][0]), KEY_ROWS[0][0]
    return vcr_front(play_down=True).crop((x0, y0, x0 + 106, y0 + 33))


def vcr_chan_lit():
    """A channel button with no number, for the lit channel's number to sit on."""
    return vcr_front(chan_blank=0).crop((int(WINDOW[0]), CHAN_Y, int(WINDOW[0]) + 44, CHAN_Y + 28))


def vcr_glass():
    """The display's glass, over its live text: a soft reflection, and shade under the bezel's top edge."""
    x0, y0, x1, y1 = WINDOW
    c = Canvas(x1 - x0, 128)
    win = c.rect(0, .5, x1 - x0, y1 - 27, 4)
    t = c.X * .3 + c.Y
    refl = np.clip(1 - np.abs(t - 55) / 34, 0, 1) ** 2 * .06 + np.clip(1 - c.Y / 26, 0, 1) ** 2 * .07
    c.paint((255, 255, 255), refl * win)
    c.paint((0, 0, 0), gblur(shift(1 - win, 0, sx(2)), sx(2.5)) * win * .85)
    return c.image()


def vcr_shine():
    """The glint that sweeps once across the display as the intro's letters settle on FLICK PICK: a soft slanted band
    of light, 300 x 128 (the display's height); the TV slides it over the glass, clipped to the window."""
    c = Canvas(300, 128)
    d = (c.X - 150) + (c.Y - 64) * .45
    a = np.exp(-(d / 32) ** 2) * .38 + np.exp(-(d / 8) ** 2) * .28
    c.paint((235, 255, 248), a)
    return c.image()


def vcr_led():
    """The orange REC light, 15 x 15 with its glow around it (31 x 31)."""
    c = Canvas(31, 31)
    m = c.rect(8, 8, 23, 23, 2.5)
    c.paint((255, 122, 26), gblur(m, sx(3.5)) * .75)
    c.paint(c.grad([(0, '#ffb57a'), (1, '#ff6c12')], 8, 23), m)
    c.light(.55 * gblur(c.ellipse(11, 10, 19, 15), sx(1.2)), m)
    return c.image()


def vcr_top():
    """The top of the VCR, seen a little from above, with the cassette lid closed in its slot."""
    w, h = 1034, 45
    c = Canvas(w, h)
    m = c.poly([(31, 0), (w - 31, 0), (w, h), (0, h)])
    c.paint(brushed(c, [(0, '#8b8d90'), (.7, '#c4c6c9'), (1, '#dadbde')], 31, streak=4), m)
    c.light(-.3 * np.clip(1 - c.Y / 7, 0, 1), m)  # the far edge
    c.light(.55 * band(c.Y, h - .8, 1.2), m)       # the near edge catches the light

    def vent_rows(d):
        for y in range(11, 40, 6):
            inset = 31 * (1 - y / h)  # the plate narrows away from us
            th = 1.5 + y / h
            for x0, x1 in ((inset + 22, inset + 96), (w - inset - 96, w - inset - 22)):
                d.rounded_rectangle([sx(x0), sx(y), sx(x1), sx(y + th)], S, fill=255)
    vents = c.mask(vent_rows)
    c.paint('#1c1d1f', vents)
    recess(c, vents, .8, .7, m)

    lid = c.rect(126, 8, 908, 34, 2)
    c.paint('#111213', np.clip(c.rect(123, 5.5, 911, 35.5, 3) - lid, 0, 1) * (c.Y < 33))
    c.paint(brushed(c, [(0, '#a5a7aa'), (.8, '#c9cbce'), (1, '#d8d9dc')], 33, streak=4, y0=8, y1=34), lid)
    c.light(-.4 * np.clip(1 - (c.Y - 8) / 4, 0, 1), lid)  # the lid sits a little lower than the top
    c.light(.4 * band(c.Y, 33, 1), lid)
    return c.image()


def draw_tape(c, x0, y0, tw, th, label):
    """A VHS cassette seen end on: black plastic, the recessed label well, the broken-off record tab."""
    x1, y1 = x0 + tw, y0 + th
    tm = c.rect(x0, y0, x1, y1, 3)
    soft_shadow(c, tm, 0, 3, 3, .75)
    c.paint(plastic(c, [(0, '#2c2c2e'), (.12, '#1e1e20'), (1, '#0e0e0f')], 51, 4.5, y0, y1), tm)
    raise_(c, tm, .4, 1.2)
    c.light(.3 * band(c.Y, y0 + 1, 1) * (c.X > x0 + 3) * (c.X < x1 - 3), tm)

    well = c.rect(x0 + 40, y0 + 9, x1 - 26, y1 - 9, 2)
    c.light(-.3, well)
    recess(c, well, .8, 1, tm)
    seam = c.rect(x0 + 3, y0 + th / 2 - .6, x0 + 40, y0 + th / 2 + .6)
    c.light(-.55 * seam, tm)
    c.light(.15 * shift(seam, 0, S), tm)
    tab = c.rect(x0 + 12, y1 - 28, x0 + 30, y1 - 13, 1)  # rental tapes have it broken off, so nobody tapes over them
    c.paint('#030303', tab * .9)
    recess(c, tab, 1.2, .9, tm)
    ribs = c.mask(lambda d: [d.rectangle([sx(x), sx(y0 + 15), sx(x + 1.3), sx(y1 - 15)], fill=255)
                             for x in np.arange(x1 - 21, x1 - 6, 3.4)])
    recess(c, ribs, .8, .6, tm)

    # the paper label
    lx0, ly0, lx1, ly1 = label
    lm = c.rect(lx0, ly0, lx1, ly1, 1.5)
    soft_shadow(c, lm, 0, .5, .8, .8)
    rng = np.random.default_rng(57)
    fibers = (fnoise(c.w, c.h, sx(5), 1, rng) * 2.5 + fnoise(c.w, c.h, 1, 1, rng) * 3
              + fnoise(c.w, c.h, sx(70), sx(25), rng) * 3)
    paper = c.grad([(0, '#f8f5ee'), (1, '#ebe7dc')], ly0, ly1) + fibers[..., None]
    aged = gblur(1 - lm, sx(3)) * lm
    c.paint(paper - aged[..., None] * np.array([8, 13, 26], np.float32), lm)
    c.light(.5 * band(c.Y, ly0 + .5, .7), lm)
    c.light(-.2 * band(c.Y, ly1 - .5, .7), lm)

    ink = LABEL_INK
    print_ = (.86 + .14 * fnoise(c.w, c.h, 1, 1, rng)) * lm  # ink sits on the paper's grain
    rules = c.rect(lx0 + 8, ly0 + 5, lx1 - 8, ly0 + 6.4) + c.rect(lx0 + 8, ly1 - 6.4, lx1 - 8, ly1 - 5)
    c.paint(ink, rules * print_ * .9)
    word = Image.new('L', (sx(64), sx(32)), 0)
    wd = ImageDraw.Draw(word)
    wd.text((sx(32), sx(8)), 'STEREO', font=font('bold', 12.6), fill=255, anchor='mm')
    wd.text((sx(32), sx(23)), 'HI-FI', font=font('bold', 12.6), fill=255, anchor='mm')
    side = Image.new('L', (c.w, c.h), 0)
    side.paste(word.rotate(90, expand=True), (sx(lx1 - 91), sx((ly0 + ly1) / 2 - 32)))
    c.paint(ink, np.asarray(side, np.float32) / 255 * print_)
    logo = c.ellipse(lx1 - 57, ly0 + 13.5, lx1 - 11, ly0 + 59.5)
    star = c.poly([(lx1 - 34 + x * .9, ly0 + 36.5 - y * .9) for x, y in star_points(0, 0, 15, 6, 5)])
    c.paint(ink, np.clip(logo - star, 0, 1) * print_)


def vcr_tray():
    """The cassette holder that rises out of the top, with the tape in it (its title is drawn live)."""
    w, h = 816, 190
    c = Canvas(w + 2 * TRAY_PAD, h)
    p = TRAY_PAD
    cx0, cy0, cx1, cy1 = p + 23, 19, p + 793, 190

    holder = c.rect(cx0, cy0, cx1, cy1)
    soft_shadow(c, holder, 8, 6, 7, .45)
    c.paint(brushed(c, [(0, '#2a2c2f'), (1, '#3a3c40')], 41, streak=3, grain=2), holder)
    cut = c.mask(lambda d: [d.rounded_rectangle([sx(x), sx(26), sx(x + 90), sx(40)], sx(3), fill=255)
                            for x in (p + 120, p + 360, p + 600)])
    c.paint('#08090a', cut)
    recess(c, cut, 1, 1, holder)
    draw_tape(c, p + 46, 46, 724, 97, (p + 89, 58, p + 741, 131))

    silver = [(0, '#dfe1e4'), (1, '#a4a6a9')]
    for x0, x1 in ((cx0, p + 44), (p + 772, cx1)):  # the holder's sides
        sm = c.rect(x0, cy0, x1, cy1)
        c.paint(brushed(c, silver, 43, y0=cy0, y1=cy1), sm)
        raise_(c, sm, .55, 1)
        for ry in (78, 124):
            rv = c.ellipse((x0 + x1) / 2 - 4, ry - 4, (x0 + x1) / 2 + 4, ry + 4)
            soft_shadow(c, rv, .5, 1, .8, .6)
            c.paint('#c9cbce', rv)
            raise_(c, rv, .8, .9)
    lip = c.rect(cx0, 150, cx1, cy1)  # the holder's front, under the tape
    soft_shadow(c, lip, 0, -1.5, 1.5, .6)
    c.paint(brushed(c, [(0, '#d6d8db'), (1, '#9c9ea1')], 47, y0=150, y1=cy1), lip)
    raise_(c, lip, .5, 1)
    for x in (p + 230, p + 526):
        sl = c.rect(x, 160, x + 60, 166, 3)
        c.paint('#121315', sl)
        recess(c, sl, 1, .8, lip)
    for x0 in (p + 54, p + 739):  # spring clips that hold the tape down
        cm = c.rect(x0, cy0 + 2, x0 + 23, 60, 2)
        soft_shadow(c, cm, 1.5, 2.5, 1.8, .7)
        c.paint(brushed(c, silver, 49, y0=cy0, y1=60), cm)
        raise_(c, cm, .55, .9)

    lid = c.rect(p + 19, 0, p + 797, 14, 2)
    soft_shadow(c, lid, 0, 3, 2.5, .65)
    c.paint(brushed(c, [(0, '#fbfbfb'), (.35, '#d9dadc'), (.7, '#afb1b4'), (1, '#888a8d')], 53, 3, 2, 0, 14), lid)
    raise_(c, lid, .35, .8)
    return c.image()


def vcr_shadow():
    """A soft shadow for the whole VCR, behind it: drawn at [-40, -79], 1200 x 445."""
    c = Canvas(1200, 445)
    ox, oy = 40, 79
    body = (c.poly([(ox + 64, oy - 39), (ox + 1036, oy - 39), (ox + 1067, oy + 6), (ox + 33, oy + 6)])
            + c.rect(ox, oy, ox + VW, oy + VH, 3) + c.rect(ox + 20, oy + VH, ox + 1080, oy + VH + 29, 3))
    c.paint(SHADOW, gblur(shift(np.clip(body, 0, 1), sx(10), sx(14)), sx(13)) * .8)
    return c.image()


def vhs_logo():
    w, h = 86, 36
    img = Image.new('RGBA', (sx(w), sx(h)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([sx(2), sx(2), sx(w - 2), sx(h - 2)], sx(3), outline=(255, 255, 255, 255), width=sx(3.5))
    d.text((sx(w / 2), sx(h / 2 + 1)), 'VHS', font=font('blackitalic', 24), fill=(255, 255, 255, 255), anchor='mm')
    return shrink(img)


def wear(w, h, seed):
    """Handled cardboard: worn corners and edges, a few scuffs. White, see-through; the app sets its strength."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    edge = np.minimum.reduce([xx, yy, w - 1 - xx, h - 1 - yy])
    corner = np.minimum.reduce([np.hypot(xx, yy), np.hypot(w - 1 - xx, yy), np.hypot(xx, h - 1 - yy), np.hypot(w - 1 - xx, h - 1 - yy)])
    grain = rng.random((h, w))
    alpha = np.clip(1 - edge / 6, 0, 1) * (grain > .45) * 200
    alpha += np.clip(1 - corner / 40, 0, 1) ** 1.5 * (grain > .3) * 255
    img = Image.fromarray(np.dstack([np.full((h, w, 3), 255), np.clip(alpha, 0, 255)]).astype(np.uint8))
    d = ImageDraw.Draw(img)
    r = random.Random(seed)
    for _ in range(14):  # light scuffs
        x, y = r.uniform(0, w), r.uniform(0, h)
        ang = r.uniform(0, math.pi)
        ln = r.uniform(10, 60)
        d.line([x, y, x + ln * math.cos(ang), y + ln * math.sin(ang)], fill=(255, 255, 255, r.randint(60, 140)), width=1)
    return img.filter(ImageFilter.GaussianBlur(.6))


def light_layer(amount):
    """A see-through picture that lightens (amount > 0) or darkens (< 0) what's under it."""
    h, w = amount.shape
    rgb = np.where(amount[..., None] > 0, 255, 0) * np.ones((h, w, 3))
    return Image.fromarray(np.dstack([rgb, np.clip(np.abs(amount), 0, 1) * 255]).astype(np.uint8))


# The picked movie's VHS box is painted on the TV (BoxPainter.brs), in two-point perspective as in a product
# photo: the box turned to show its spine, the camera a little above it looking level, so upright edges stay
# upright and the far ones are shorter. The front and spine are laid out flat (front 400 x 700, spine
# 110 x 700) and painted a column at a time. The camera is set here and written to BoxGeometry.brs, so the
# painting and its shadow (drawn here) agree.
BOX_W, BOX_H, BOX_D = 400, 700, 110  # the front's width and height, and the spine's depth, in the box's pixels
BOX_YAW = 30                         # degrees the box is turned to show its spine
BOX_DIST = 3000                      # how far away the camera is: a long lens, so gentle perspective
BOX_EYE = 300                        # how far above the box's top the camera is, so the top shows
BOX_EDGE = 3                         # room around the painting
BOX_SHADOW = 60                      # room around it for the shadow


def box_camera():
    """Projects a point of the box (X along the front, Y down from the top, Z back from the front) to the
    painting's pixels; returns the projection and the painting's size."""
    t = math.radians(BOX_YAW)
    ct, st = math.cos(t), math.sin(t)
    cam_x = (BOX_W * ct - BOX_D * st) / 2

    def raw(X, Y, Z):
        xr, zr = X * ct - Z * st, X * st + Z * ct
        return BOX_DIST * (xr - cam_x) / (zr + BOX_DIST), BOX_DIST * (Y + BOX_EYE) / (zr + BOX_DIST)
    pts = [raw(X, Y, Z) for X in (0, BOX_W) for Y in (0, BOX_H) for Z in (0, BOX_D)]
    ox = BOX_EDGE - min(p[0] for p in pts)
    oy = BOX_EDGE - min(p[1] for p in pts)
    w = math.ceil(max(p[0] for p in pts) + ox + BOX_EDGE)
    h = math.ceil(max(p[1] for p in pts) + oy + BOX_EDGE)

    def proj(X, Y, Z):
        x, y = raw(X, Y, Z)
        return x + ox, y + oy
    return proj, (w, h), (ct, st, cam_x, ox, oy)


def write_box_geometry():
    _, (w, h), (ct, st, cam_x, ox, oy) = box_camera()
    (APP / 'components' / 'BoxGeometry.brs').write_text('\n'.join([
        "' Made by roku/tools/build_assets.py (change BOX_* there and rebuild): the camera BoxPainter paints the",
        "' VHS box with. The box's front is w x h, its spine d deep; size is the painting's.",
        'function boxGeometry() as Object',
        '    return {',
        f'        w: {BOX_W}, h: {BOX_H}, d: {BOX_D}',
        f'        cos: {ct:.6f}, sin: {st:.6f}, dist: {BOX_DIST}, eye: {BOX_EYE}, camX: {cam_x:.3f}',
        f'        ox: {ox:.3f}, oy: {oy:.3f}, size: [{w}, {h}], shadowPad: {BOX_SHADOW}',
        '    }',
        'end function', '']))


def box_shadow_front():
    """A soft shadow for the painted box, drawn BOX_SHADOW to the left of and above it."""
    proj, (w, h), _ = box_camera()
    p = BOX_SHADOW
    c = Canvas(w + 2 * p, h + 2 * p)
    pts = [proj(X, Y, Z) for X, Z in ((0, BOX_D), (BOX_W, BOX_D), (BOX_W, 0), (0, 0)) for Y in (0, BOX_H)]
    cx, cy = sum(q[0] for q in pts) / 8, sum(q[1] for q in pts) / 8
    hull = sorted(pts, key=lambda q: math.atan2(q[1] - cy, q[0] - cx))  # the outline goes round the middle
    m = c.poly([(x + p, y + p) for x, y in hull])
    c.paint(SHADOW, gblur(shift(m, sx(14), sx(18)), sx(15)) * .85)
    return c.image()


def card(w, h, seed, base=0.0, edges=(0, 0, 0, 0)):
    """Light and grain on printed card, flat in a face's own pixels: a soft unevenness, fine paper grain, and
    folds along the edges (left, top, right, bottom: + catches the light, − turns away), a little worn."""
    rng = np.random.default_rng(seed)
    Y, X = np.mgrid[0:h, 0:w].astype(np.float32)
    amt = base + fnoise(w, h, 1, 1, rng) * .02 + fnoise(w, h, 5, 1, rng) * .01 + fnoise(w, h, 110, 70, rng) * .02
    worn = np.clip(fnoise(w, h, 9, 9, rng) * 1.3 + .1, 0, 1) * .3  # the card shows white where folds rub
    for dist, k in zip((X, Y, w - 1 - X, h - 1 - Y), edges):
        if k:
            near = np.clip(1 - dist / 1.8, 0, 1)
            amt += k * near + worn * np.clip(1 - dist / 2.5, 0, 1)
    return amt, X, Y


def box_front_light():
    """Over the sleeve's front: lit from the top left, a broad soft sheen, the folds to the spine and top lit."""
    w, h = BOX_W, BOX_H
    amt, X, Y = card(w, h, 61, edges=(.3, .25, -.25, -.3))
    amt += .05 - .14 * (X / w * .5 + Y / h * .5)
    t = (X / w) * .55 + (Y / h)  # a matte sheen across the card
    amt += .07 * np.exp(-((t - .42) / .16) ** 2)
    return light_layer(amt)


def box_spine_light():
    """Over the spine: turned away from the light, so darker, with its fold to the front lit."""
    w, h = BOX_D, BOX_H
    amt, X, Y = card(w, h, 63, base=-.16, edges=(-.25, .2, .28, -.3))
    amt -= .08 * (1 - X / w) + .06 * Y / h
    return light_layer(amt)


def box_back_light():
    w, h = 600, 900
    amt, X, Y = card(w, h, 65, edges=(.2, .2, -.3, -.3))
    amt += .05 - .14 * (X / w * .4 + Y / h * .6)
    return light_layer(amt)


BOX_SHADOW_PAD = 48


def box_shadow_back():
    """A soft shadow for the 600 x 900 back, drawn at [-48, -48] and 96 bigger."""
    p, w, h = BOX_SHADOW_PAD, 600, 900
    m = np.zeros((h + 2 * p, w + 2 * p), np.float32)
    m[p + 16:p + 16 + h, p + 12:p + 12 + w] = 1
    a = gblur(m, 16) * .8
    rgb = np.ones(m.shape + (3,)) * np.array(SHADOW)
    return Image.fromarray(np.dstack([rgb, a * 255]).astype(np.uint8))


def vcr_composite(title):
    """The whole VCR with the tape up, for the home-screen tile and the splash."""
    ox, oy = 40, 200  # where the front's corner goes: room for the tray above and the shadow around
    img = Image.new('RGBA', (VW + 100, oy + VH + 70))
    img.alpha_composite(vcr_shadow(), (ox - 40, oy - 79))
    img.alpha_composite(vcr_top(), (ox + 33, oy - 39))
    tray = Image.new('RGBA', img.size)
    tx, ty = ox + 142, oy - 173
    tray.alpha_composite(vcr_tray(), (tx - TRAY_PAD, ty))
    ImageDraw.Draw(tray).text((tx + 122, ty + 58 + 36.5), title, font=ImageFont.truetype(str(src('Lato-Black.ttf')), 40),
                              fill=LABEL_INK + (255,), anchor='lm')
    img.alpha_composite(tray.crop((0, 0, img.width, oy - 5)), (0, 0))  # it rises out of the slot
    img.alpha_composite(vcr_front(), (ox, oy))
    vt = str(src('VT323-Regular.ttf'))
    lit = Image.new('RGBA', img.size)
    ld = ImageDraw.Draw(lit)
    ld.text((ox + 490, oy + 44), 'EJECT', font=ImageFont.truetype(vt, 28), fill=VFD + (255,))
    ld.text((ox + 490, oy + 72), 'TONIGHT', font=ImageFont.truetype(vt, 62), fill=VFD + (255,))
    chan = ox + int(WINDOW[0]) + 54
    img.alpha_composite(vcr_chan_lit(), (chan, oy + CHAN_Y))
    ld.text((chan + 22, oy + CHAN_Y + 14), '3', font=ImageFont.truetype(vt, 23), fill=VFD + (255,), anchor='mm')
    img.alpha_composite(lit.filter(ImageFilter.GaussianBlur(3)))
    img.alpha_composite(lit)
    img.alpha_composite(vcr_glass(), (ox + int(WINDOW[0]), oy + 27))
    return img


def osd_title(img, xy, text, size, anchor='mm', shadow=None):
    d = ImageDraw.Draw(img)
    f = ImageFont.truetype(str(src('VT323-Regular.ttf')), size)
    off = shadow if shadow is not None else max(2, size // 20)
    d.text((xy[0] + off, xy[1] + off), text, font=f, fill=SHADOW + (255,), anchor=anchor)
    d.text(xy, text, font=f, fill=(255, 255, 255, 255), anchor=anchor)


def tile():
    w, h = 540, 405
    img = Image.new('RGBA', (w, h), BLUE + (255,))
    osd_title(img, (w / 2, 62), 'FLICK', 86)
    osd_title(img, (w / 2, 136), 'PICK', 86)
    vcr = vcr_composite('Tonight')
    vcr = vcr.resize((470, round(vcr.height * 470 / vcr.width)), Image.LANCZOS)
    img.alpha_composite(vcr, ((w - vcr.width) // 2, h - vcr.height - 8))
    return img


def splash():
    """The intro's first frame: the VCR up close with its display dark, drawn from the same pictures and at the
    same place as the Roku draws the intro (introVcr in MainScene.xml: at [20, 313], 1.7 times its size), so the
    splash turns into the intro without a jump."""
    w, h, k, x0, y0, m = 1920, 1080, 1.7, 20, 313, 400
    img = Image.new('RGBA', (w + 2 * m, h + 2 * m), BLUE + (255,))
    pics = APP / 'images'

    def put(name, x, y, pw, ph, opacity=1.0):
        pic = Image.open(pics / name).convert('RGBA').resize((round(pw * k), round(ph * k)), Image.LANCZOS)
        if opacity < 1:
            pic.putalpha(pic.getchannel('A').point(lambda v: int(v * opacity)))
        img.alpha_composite(pic, (round(m + x0 + x * k), round(m + y0 + y * k)))

    put('vcr_shadow.png', -40, -79, 1200, 445)
    put('vcr_top.png', 33, -39, 1034, 45)
    put('vcr_front.png', 0, 0, 1106, 306)
    put('vcr_led.png', 440, 54, 31, 31, opacity=.25)
    put('vcr_glass.png', 429, 27, 638, 128)
    return img.crop((m, m, m + w, m + h))


def tomato(size=128):
    """The Rotten Tomatoes mark the phone shows as 🍅: a flat red tomato with a green leaf top.
    Returns the picture and its plain white shape (the app tints the shape for the drop shadow)."""
    k = 4
    n = size * k

    def ell(cx, cy, w, h):
        m = Image.new('L', (n, n), 0)
        ImageDraw.Draw(m).ellipse([(cx - w / 2) * n, (cy - h / 2) * n, (cx + w / 2) * n, (cy + h / 2) * n], fill=255)
        return m

    body = ImageChops.lighter(ell(.39, .60, .70, .74), ell(.61, .60, .70, .74))
    lit = ImageChops.lighter(ell(.36, .55, .70, .70), ell(.56, .55, .70, .70))
    img = Image.new('RGBA', (n, n))
    img.paste((0xB8, 0x1F, 0x1C, 255), (0, 0), body)                                # shade, bottom right
    img.paste((0xE8, 0x34, 0x2A, 255), (0, 0), ImageChops.multiply(body, lit))      # the red
    shine = Image.new('L', (n, n), 0)
    ImageDraw.Draw(shine).ellipse([.18 * n, .40 * n, .34 * n, .58 * n], fill=255)
    shine = shine.rotate(-28, center=(.26 * n, .49 * n), resample=Image.BICUBIC)
    img.paste((0xFF, 0x8E, 0x78, 255), (0, 0), ImageChops.multiply(shine, body))
    leaves = Image.new('L', (n, n), 0)
    d = ImageDraw.Draw(leaves)
    d.polygon(star_points(.5 * n, .31 * n, .25 * n, .075 * n, 5, start=-90), fill=255)
    d.rounded_rectangle([.465 * n, .10 * n, .535 * n, .32 * n], .03 * n, fill=255)          # stem
    img.paste((0x3F, 0xA9, 0x3A, 255), (0, 0), leaves)
    img = img.resize((size, size), Image.LANCZOS)
    shape = Image.new('RGBA', (size, size), (255, 255, 255, 0))
    shape.putalpha(img.getchannel('A'))
    return img, shape


# A tape starting: the band of noise that rolls up the screen while the heads find the tracking. A strip of
# FRAMES different frames of it, one under another, that the TV flicks through so it shimmers like real tape.
# Drawn at half the TV's size (the TV doubles it), see-through: a soft haze smeared along each line, white
# dashes of all lengths where the signal drops out, thickest in the middle and ragged at the edges.
TRACK_FRAMES = 6


def tracking_frame(w, h, rng):
    y = (np.arange(h) + .5) / h
    center = .5 + rng.normal(0, .03)
    env = np.exp(-((y - center) / (.2 + rng.normal(0, .015))) ** 2)
    env = np.clip((env - .04) / .96, 0, 1) * (.6 + .4 * rng.random(h))  # ragged, line by line
    # the haze: noise smeared along each line (signal, not pixels)
    haze = rng.random((h, w)).astype(np.float32)
    k = np.exp(-.5 * (np.arange(-9, 10) / 3.5) ** 2)
    k /= k.sum()
    haze = np.apply_along_axis(lambda r: np.convolve(r, k, mode='same'), 1, haze)
    haze = (haze - haze.mean()) * 3 + .5
    lum = np.clip(.35 + .4 * haze, 0, 1)
    alpha = env[:, None] * np.clip(.18 + .35 * haze, 0, 1)
    # dropouts: white dashes, mostly short, a few long, soft at their ends
    for r in range(h):
        n = rng.poisson(1 + 19 * env[r] ** 2)
        for _ in range(n):
            length = int(min(w * .6, 4 + rng.exponential(28 if env[r] < .7 else 70)))
            x0 = rng.integers(-length // 2, w)
            xs = np.arange(max(0, x0), min(w, x0 + length))
            if len(xs) == 0:
                continue
            t = (xs - x0) / max(1, length)
            shape = np.minimum(1, np.minimum(t, 1 - t) * 6)  # soft ends
            v = (.45 + .55 * rng.random()) * shape
            alpha[r, xs] = np.maximum(alpha[r, xs], v * (.55 + .45 * env[r]))
            lum[r, xs] = np.maximum(lum[r, xs], .75 + .25 * v)
    # a touch of blur across lines, so it reads as a picture on a TV and not as pixels
    alpha = (alpha + .35 * (np.roll(alpha, 1, 0) + np.roll(alpha, -1, 0))) / 1.7
    alpha *= np.minimum(1, np.minimum(y, 1 - y)[:, None] * 12)  # nothing at the strip's very edges
    alpha = np.clip(alpha, 0, .85)
    # a little colour fringing, as on a worn tape: a faint blue ghost a few pixels ahead
    rgb = np.dstack([lum * .97, lum * .98, np.clip(.8 * lum + .25 * np.roll(lum, -3, axis=1), 0, 1)])
    return np.dstack([rgb, alpha])


def tracking_band(w=960, h=96, seed=29):
    rng = np.random.default_rng(seed)
    frames = [tracking_frame(w, h, rng) for _ in range(TRACK_FRAMES)]
    rgba = np.concatenate(frames, axis=0) * 255
    return Image.fromarray(rgba.round().astype(np.uint8), 'RGBA')


def vault_night():
    """The Vault's background: midnight blue fading down to near black, with a little grain so it doesn't band.
    Drawn at half size to spare the TV's picture memory."""
    w, h = 960, 540
    top, bottom = np.array(hexrgb('#172e6e')[:3], float), np.array(hexrgb('#080d20')[:3], float)
    t = np.linspace(0, 1, h)[:, None, None]
    a = np.repeat(top + (bottom - top) * t, w, axis=1)
    a += np.random.default_rng(42).normal(0, 1.6, (h, w, 1))
    return Image.fromarray(a.round().clip(0, 255).astype('uint8'))


def build_pictures():
    write_box_geometry()
    out = APP / 'images'
    out.mkdir(parents=True, exist_ok=True)
    t_img, t_shape = tomato()
    t_img.save(out / 'icon_tomato.png', optimize=True)
    t_shape.save(out / 'icon_tomato_shape.png', optimize=True)
    for name, pic in [('vcr_front', vcr_front(full=True)), ('vcr_top', vcr_top()), ('vcr_tray', vcr_tray()),
                      ('vcr_key_down', vcr_key_down()), ('vcr_chan_lit', vcr_chan_lit()), ('vcr_glass', vcr_glass()),
                      ('vcr_led', vcr_led()), ('vcr_shine', vcr_shine()), ('vcr_shadow', vcr_shadow()),
                      ('box_front_light', box_front_light()), ('box_spine_light', box_spine_light()),
                      ('box_back_light', box_back_light()),
                      ('box_shadow_front', box_shadow_front()), ('box_shadow_back', box_shadow_back())]:
        pic.save(out / f'{name}.png', optimize=True)
    vhs_logo().save(out / 'vhs_logo.png', optimize=True)
    tracking_band().save(out / 'tracking_band.png', optimize=True)
    sleeves.build()
    wear(600, 900, 11).save(out / 'wear_back.png', optimize=True)
    vault_night().save(out / 'vault_night.jpg', quality=93)
    t = tile()
    t.save(out / 'icon_focus_fhd.png', optimize=True)
    t.resize((290, 218), Image.LANCZOS).save(out / 'icon_focus_hd.png', optimize=True)
    sp = splash().convert('RGB')
    sp.save(out / 'splash_fhd.jpg', quality=90)
    sp.resize((1280, 720), Image.LANCZOS).save(out / 'splash_hd.jpg', quality=90)


# ---------------------------------------------------------------- sounds
# The same noises app.js makes with Web Audio: filtered clicks, a low thud, and the tape motor.

SR = 22050
rng = np.random.default_rng(323)


def biquad(x, coefs_at, block=128):
    """Runs a biquad filter; coefs_at(i) gives (b0, b1, b2, a1, a2) for the block starting at sample i."""
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for start in range(0, len(x), block):
        b0, b1, b2, a1, a2 = coefs_at(start)
        for i in range(start, min(start + block, len(x))):
            xi = x[i]
            yi = b0 * xi + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2, x1, y2, y1 = x1, xi, y1, yi
            y[i] = yi
    return y


def bandpass(freq, q):
    w0 = 2 * math.pi * freq / SR
    alpha = math.sin(w0) / (2 * q)
    a0 = 1 + alpha
    return (alpha / a0, 0.0, -alpha / a0, -2 * math.cos(w0) / a0, (1 - alpha) / a0)


def lowpass(freq, q=.707):
    w0 = 2 * math.pi * freq / SR
    alpha = math.sin(w0) / (2 * q)
    c = math.cos(w0)
    a0 = 1 + alpha
    return ((1 - c) / 2 / a0, (1 - c) / a0, (1 - c) / 2 / a0, -2 * c / a0, (1 - alpha) / a0)


def exp_ramp(t, v0, v1, dur):
    return v0 * (v1 / v0) ** np.clip(t / dur, 0, 1)


def click(buf, at, vol=.12, freq=2400):
    n = int(.04 * SR)
    noise = rng.uniform(-1, 1, n)
    f = biquad(noise, lambda i: bandpass(freq, 3))
    t = np.arange(n) / SR
    s = int(at * SR)
    buf[s:s + n] += f * exp_ramp(t, vol, .0001, .03)


def thud(buf, at, vol=.35, f0=150, f1=55):
    n = int(.22 * SR)
    t = np.arange(n) / SR
    freq = f0 * (f1 / f0) ** np.clip(t / .16, 0, 1)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    s = int(at * SR)
    buf[s:s + n] += np.sin(phase) * exp_ramp(t, vol, .0001, .2)


def blank(secs):
    return np.zeros(int(secs * SR) + SR // 4)


def key_sound():
    b = blank(.3)
    click(b, 0, .18, 1800)
    thud(b, .01, .12, 220, 120)
    return b


# The tray's noises are real recordings (see RECORDINGS below).


# The VCR searches in 24 steps that slow down: 40 ms + i² × 0.6 ms each (as in app.js and MainScene.brs).
STEPS = 24
STEP_TIMES = np.cumsum([0] + [(40 + i * i * .6) / 1000 for i in range(STEPS)])


def search_sound():
    end = STEP_TIMES[-1]
    total = end + .35
    n = int(total * SR)
    t = np.arange(n) / SR
    # how fast the motor runs: 1 at the start, slowing step by step, eased like setTargetAtTime
    step_rate = np.ones(n)
    for i, st in enumerate(STEP_TIMES[:-1]):
        step_rate[int(st * SR):] = 1 - i / STEPS
    rate = np.empty(n)
    k = 1 - math.exp(-1 / (.05 * SR))
    r = 1.0
    for i in range(n):
        r += (step_rate[i] - r) * k
        rate[i] = r
    # fade in, run, and fade out when it stops
    env = np.minimum(exp_ramp(t, .0001, 1, .15), 1)
    after = t > end
    env[after] = np.exp(-(t[after] - end) / .05)
    # the hum: a sawtooth through a lowpass
    freq = 40 + 40 * rate
    saw = 2 * ((np.cumsum(freq) / SR) % 1) - 1
    hum = biquad(saw, lambda i: lowpass(320)) * .06
    # the whir: noise through a bandpass that drops with the motor
    noise = rng.uniform(-1, 1, n)
    whir = biquad(noise, lambda i: bandpass(500 + 1100 * rate[i], 1.5)) * .07
    b = np.concatenate([(hum + whir) * env, np.zeros(SR // 4)])
    for i, st in enumerate(STEP_TIMES[:-1]):
        click(b, st, .05 + .05 * (i / STEPS), 2600)
    return b


def save_wav(path, samples, gain):
    data = np.clip(samples * gain, -1, 1)
    # trim the silent tail
    loud = np.nonzero(np.abs(data) > 1e-4)[0]
    if len(loud):
        data = data[:loud[-1] + SR // 50]
    pcm = (data * 32767).astype('<i2')
    with wave.open(str(path), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


# The tray's noises, and the tape starting to play, are real recordings, kept in the project's sounds/ folder
# with their credits. Each is moved (offset: later, or with a minus, earlier, cutting its start) so its moment
# lands with the VCR's (Vcr.xml's animations), set to the others' level, and faded out after `until` seconds.
#   eject: the clack comes 237 ms in and the tray hits the top 272 ms after it starts up, so 35 ms late (its
#          settling click at 338 ms then lands near the tray's own settle)
#   load:  the clack comes 120 ms in and the tray lands 450 ms after it starts down, so 330 ms late; the
#          recording is very loud, so it's turned well down
#   play:  1.25 s of silence first, cut off; then the motor spinning up, a beep, and the mechanism's clicks.
#          The app starts it as the tape lands, and stops it when the movie's picture comes.
RECORDINGS = {
    'eject': {'file': 'vhs-tape-ejected-from-vcr', 'offset': .035, 'gain': 1.4, 'until': .435},
    'load': {'file': 'closing-tape-cassette', 'offset': .33, 'gain': .4, 'until': .73},
    'play': {'file': 'tape-start', 'offset': -1.25, 'gain': 1.0, 'until': 2.75},
}


def recording(file, offset, gain, until):
    import subprocess
    import tempfile
    src = ROKU.parent / 'sounds' / f'{file}.mp3'
    with tempfile.TemporaryDirectory() as tmp:
        wav = Path(tmp) / 'out.wav'
        subprocess.run(['afconvert', '-f', 'WAVE', '-d', 'LEI16@44100', str(src), str(wav)], check=True)  # macOS's
        with wave.open(str(wav)) as w:
            sr, ch = w.getframerate(), w.getnchannels()
            x = np.frombuffer(w.readframes(w.getnframes()), '<i2').astype(np.float32).reshape(-1, ch) / 32768
    x = x.mean(axis=1) * gain
    if offset >= 0:
        x = np.concatenate([np.zeros(int(offset * sr), np.float32), x])
    else:
        x = x[int(-offset * sr):].copy()
    fade = int(until * sr)  # it's all over by then; fade the room tone after
    if len(x) > fade:
        x[fade:] *= np.linspace(1, 0, len(x) - fade)
    return np.clip(x, -1, 1), sr


def build_sounds():
    out = APP / 'sounds'
    out.mkdir(parents=True, exist_ok=True)
    sounds = {'key': key_sound(), 'search': search_sound()}
    gain = .9 / .374  # the level they were balanced at
    for name, s in sounds.items():
        save_wav(out / f'{name}.wav', s, gain)
    credits = []
    for name, rec in RECORDINGS.items():
        x, sr = recording(**rec)
        with wave.open(str(out / f'{name}.wav'), 'wb') as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(sr)
            w.writeframes((x * 32767).astype('<i2').tobytes())
        credits.append((ROKU.parent / 'sounds' / f"{rec['file']}-CREDITS.txt").read_text())
    (out / 'CREDITS.txt').write_text('\n\n'.join(c.strip() for c in credits) + '\n')
    (out / 'EJECT-CREDITS.txt').unlink(missing_ok=True)


if __name__ == '__main__':
    build_fonts()
    build_pictures()
    build_sounds()
    for p in sorted(APP.rglob('*')):
        if p.is_file() and p.parent.name in ('fonts', 'images', 'sounds'):
            print(f'{p.relative_to(ROKU)}  {p.stat().st_size // 1024} KB')
