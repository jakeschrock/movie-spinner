#!/usr/bin/env python3
"""Builds the Roku app's fonts, pictures and sounds into roku/app.

Everything is made here from code, locally and for free:
  - fonts: free Google Fonts (SIL Open Font License), downloaded once into roku/tools/.cache.
    The VCR symbols (play, stop, eject...) are drawn into a copy of VT323 as pixels on its own grid,
    the studio marks into a copy of Anton, and Lato is cut down to Western European letters.
    The changed copies are renamed, as the license asks.
  - pictures: the VCR, its tray and tape, the VHS logo and cardboard wear, the tomato for Rotten Tomatoes
    scores, the home-screen tile and splash.
  - sounds: the same VCR noises the web app makes with Web Audio, written out as WAV files.

    python3 -m venv roku/.venv
    roku/.venv/bin/pip install fonttools pillow numpy
    roku/.venv/bin/python roku/tools/build_assets.py
"""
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
    names = {1: family, 2: style, 3: f'{ps};rental-roulette', 4: full, 6: ps, 16: family, 17: style}
    for rec in font['name'].names:
        if rec.nameID in names:
            rec.string = names[rec.nameID]


def build_vt323():
    f = TTFont(src('VT323-Regular.ttf'))
    if 'DSIG' in f:
        del f['DSIG']
    add_glyphs(f, {cp: (name, pixel_drawer(rows, y0), 400) for cp, (name, y0, rows) in PIXEL_GLYPHS.items()})
    rename(f, 'Rental Roulette VCR')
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
    rename(f, 'Rental Roulette Spine')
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
        rename(f, 'Rental Roulette Text', style)
        f.save(APP / 'fonts' / out)


def build_fonts():
    (APP / 'fonts').mkdir(parents=True, exist_ok=True)
    build_vt323()
    build_anton()
    build_lato()
    note = ('\n\nRental Roulette changes: {}. The changed font is renamed "{}" as this license asks.\n')
    for lic, what, name in [
        ('VT323-OFL.txt', 'added VCR symbols (play, rewind, stop, eject, dot, ring, star, arrows, pause, options) drawn as pixels', 'Rental Roulette VCR'),
        ('Anton-OFL.txt', 'added a star, a dot and a four-point star', 'Rental Roulette Spine'),
        ('Lato-OFL.txt', 'kept only Western European letters and punctuation', 'Rental Roulette Text'),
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


def vgrad(w, h, stops):
    """A vertical gradient: stops = [(0..1, (r, g, b, a)), ...]"""
    ys = np.linspace(0, 1, h)[:, None]
    pos = [p for p, _ in stops]
    out = np.zeros((h, 1, 4))
    for ch in range(4):
        out[:, :, ch] = np.interp(ys, pos, [c[ch] for _, c in stops])
    return Image.fromarray(np.repeat(out, w, axis=1).astype(np.uint8))


def paste_shape(img, x, y, fill_img, mask):
    img.alpha_composite(Image.composite(fill_img, Image.new('RGBA', fill_img.size), mask), (x, y))


def rounded_mask(w, h, r):
    m = Image.new('L', (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w - 1, h - 1], r, fill=255)
    return m


def glow_text(img, xy, text, fnt, color, glow=4, anchor='la'):
    layer = Image.new('RGBA', img.size)
    ImageDraw.Draw(layer).text(xy, text, font=fnt, fill=color, anchor=anchor)
    img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(glow * S)))
    img.alpha_composite(layer)


def shrink(img):
    return img.resize((img.width // S, img.height // S), Image.LANCZOS)


def sx(v):
    return round(v * S)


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
    elif name == 'power':
        r = s * .32
        d.arc([cx - r, cy - r, cx + r, cy + r], start=-60, end=240, fill=color, width=max(2, round(s * .09)))
        d.line([cx, cy - r * 1.25, cx, cy - r * .1], fill=color, width=max(2, round(s * .09)))


# The VCR is 1100 x 275 on the TV (same proportions as the web app's), drawn in three layers:
# the top plate behind, the tray that pops up, and the front panel in front.
VW, VH = 1100, 275
KEY_X = [(33, 98.3), (108.2, 173.5), (183.4, 287.9), (297.8, 363.1)]
KEY_ROWS = [(54, 85), (98, 129)]
KEY_SYMBOLS = [['power', 'rew', 'play', 'ff'], ['eject', 'stop', 'pause', 'rec']]


def draw_key(img, x0, x1, y0, y1, symbol, lit=False, down=False):
    w, h = sx(x1 - x0), sx(y1 - y0)
    if down:
        face = vgrad(w, h, [(0, hexrgb('#3a3c40')), (1, hexrgb('#2a2c30'))])
    elif lit:
        face = vgrad(w, h, [(0, hexrgb('#6b6e74')), (1, hexrgb('#44464b'))])
    else:
        face = vgrad(w, h, [(0, hexrgb('#5a5c60')), (1, hexrgb('#3a3c40'))])
    d = ImageDraw.Draw(img)
    if not down:
        d.rounded_rectangle([sx(x0), sx(y0) + S, sx(x1), sx(y1) + S], sx(2), fill=(255, 255, 255, 136))
    paste_shape(img, sx(x0), sx(y0), face, rounded_mask(w, h, sx(2)))
    if down:
        d.line([sx(x0) + S, sx(y0) + S, sx(x1) - S, sx(y0) + S], fill=(0, 0, 0, 200), width=S * 2)
    else:
        d.line([sx(x0) + S * 2, sx(y0) + S, sx(x1) - S * 2, sx(y0) + S], fill=hexrgb('#777777'), width=S)
    color = (255, 255, 255, 255) if lit else hexrgb('#dddddd')
    key_symbol(d, symbol, sx((x0 + x1) / 2), sx((y0 + y1) / 2), 15, color)


def vcr_front():
    img = Image.new('RGBA', (sx(VW + 6), sx(VH + 25 + 6)))
    d = ImageDraw.Draw(img)
    # the dark base, with the OSD's hard blue shadow
    d.rectangle([sx(22 + 5), sx(VH + 5), sx(1078 + 5), sx(VH + 25 + 5)], fill=SHADOW + (255,))
    img.alpha_composite(vgrad(sx(1056), sx(25), [(0, hexrgb('#2a2a2a')), (1, hexrgb('#111111'))]), (sx(22), sx(VH)))
    small = font('bold', 12.6)
    cy = sx(VH + 12.5)
    d.text((sx(550) - sx(44), cy), 'SP·LP·SLP SPEED', font=small, fill=hexrgb('#9fd6a0'), anchor='rm')
    d.text((sx(550) + sx(44), cy), '— TRACKING —', font=small, fill=hexrgb('#9fd6a0'), anchor='lm')
    # brushed silver front
    face = vgrad(sx(VW), sx(VH), [(0, hexrgb('#e9eaec')), (.55, hexrgb('#c6c8cb')), (1, hexrgb('#b3b5b8'))])
    mask = Image.new('L', face.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, face.width - 1, face.height + sx(6)], sx(3), fill=255)
    paste_shape(img, 0, 0, face, mask)
    d.line([sx(3), S, sx(VW - 3), S], fill=(255, 255, 255, 255), width=S * 2)
    d.line([0, sx(VH) - S, sx(VW), sx(VH) - S], fill=hexrgb('#8d8f92'), width=S * 2)
    # keys and their tags
    d.text((sx(33), sx(41)), 'POWER', font=font('bold', 11.5), fill=hexrgb('#555555'), anchor='lm')
    d.rectangle([sx(183.4), sx(35), sx(287.9), sx(47.5)], fill=hexrgb('#3fae49'))
    d.text((sx(235.6), sx(41.5)), 'PLAY', font=font('bold', 11), fill=(255, 255, 255, 255), anchor='mm')
    for r, (y0, y1) in enumerate(KEY_ROWS):
        for c, (x0, x1) in enumerate(KEY_X):
            draw_key(img, x0, x1, y0, y1, KEY_SYMBOLS[r][c], lit=(r == 0 and c == 0))
    # brand
    d.text((sx(33), sx(204)), 'RENTAL ROULETTE', font=font('black', 27.5), fill=hexrgb('#333333'), anchor='lt')
    d.text((sx(33), sx(236)), 'Video Cassette Recorder', font=font('regular', 16.5), fill=hexrgb('#444444'), anchor='lt')
    # the display window: dark glass with a soft center
    x0, y0, x1, y1 = 429, 27.5, 1067, 154
    w, h = sx(x1 - x0), sx(y1 - y0)
    yy, xx = np.mgrid[0:h, 0:w]
    dist = np.sqrt(((xx - w * .4) / (w * .75)) ** 2 + ((yy - h * .4) / (h * .75)) ** 2).clip(0, 1)[..., None]
    a, b = np.array(hexrgb('#1d2422')), np.array(hexrgb('#070908'))
    glass = Image.fromarray((a + (b - a) * dist).astype(np.uint8))
    d.rounded_rectangle([sx(x0) - S * 2, sx(y0) - S * 2, sx(x1) + S * 2, sx(y1) + S * 2], sx(5), fill=hexrgb('#8d8f92'))
    paste_shape(img, sx(x0), sx(y0), glass, rounded_mask(w, h, sx(4)))
    glow_text(img, (sx(455.5), sx(98)), 'SP', font('vt', 24), VFD + (255,), glow=3, anchor='mm')
    # channel buttons 2-13, dark until lit
    vt = font('vt', 23)
    for i in range(12):
        bx = 429 + 54 * i
        d.rounded_rectangle([sx(bx), sx(170.5), sx(bx + 44.4), sx(198.5)], S, fill=hexrgb('#23272a'))
        d.text((sx(bx + 22.2), sx(184.5)), str(i + 2), font=vt, fill=hexrgb('#4a524e'), anchor='mm')
    # cassette doors
    d.line([sx(429), sx(214.5), sx(1067), sx(214.5)], fill=hexrgb('#9a9c9f'), width=S)
    d.line([sx(748), sx(214.5), sx(748), sx(253)], fill=hexrgb('#9a9c9f'), width=S)
    return shrink(img)


def vcr_key_down():
    x0, x1 = KEY_X[2]
    y0, y1 = KEY_ROWS[0]
    img = Image.new('RGBA', (sx(x1 - x0 + 2), sx(y1 - y0 + 2)))
    draw_key(img, 0, x1 - x0, 0, y1 - y0, 'play', down=True)
    return shrink(img)


def vcr_top():
    w, h = 1034, 45
    img = Image.new('RGBA', (sx(w), sx(h)))
    plate = vgrad(sx(w), sx(h), [(0, hexrgb('#8a8c8f')), (.7, hexrgb('#c9cacc')), (1, hexrgb('#e2e3e4'))])
    mask = Image.new('L', plate.size, 0)
    ImageDraw.Draw(mask).polygon([(sx(31), 0), (sx(w - 31), 0), (sx(w), sx(h)), (0, sx(h))], fill=255)
    paste_shape(img, 0, 0, plate, mask)
    # the slot the tray rises through
    rx0, ry0, rw, rh = 132, 8, 770, 26
    img.alpha_composite(vgrad(sx(rw), sx(rh), [(0, hexrgb('#7c7e81')), (1, hexrgb('#b9babd'))]), (sx(rx0), sx(ry0)))
    d = ImageDraw.Draw(img)
    d.line([sx(rx0), sx(ry0), sx(rx0 + rw), sx(ry0)], fill=(0, 0, 0, 90), width=S)
    d.line([sx(rx0), sx(ry0), sx(rx0), sx(ry0 + rh)], fill=(0, 0, 0, 90), width=S)
    d.line([sx(rx0), sx(ry0 + rh), sx(rx0 + rw), sx(ry0 + rh)], fill=(255, 255, 255, 102), width=S)
    return shrink(img)


def vcr_tray():
    w, h = 816, 190
    img = Image.new('RGBA', (sx(w), sx(h)))
    d = ImageDraw.Draw(img)
    # the gold cage that holds the tape
    cx0, cy0, cw, ch = 23, 19, 770, 171
    cage = vgrad(sx(cw), sx(ch), [(0, (214, 176, 70, 224)), (1, (150, 112, 20, 217))])
    img.alpha_composite(cage, (sx(cx0), sx(cy0)))
    inner = Image.new('RGBA', (sx(cw), sx(ch)))
    ImageDraw.Draw(inner).rectangle([0, 0, sx(cw) - 1, sx(ch) - 1], outline=(120, 80, 0, 160), width=sx(10))
    img.alpha_composite(inner.filter(ImageFilter.GaussianBlur(sx(6))), (sx(cx0), sx(cy0)))
    for sx0 in (cx0 + 30.8, cx0 + cw - 30.8 - 23.1):
        d.rectangle([sx(sx0), sx(cy0), sx(sx0 + 23.1), sx(cy0 + ch)], fill=(255, 240, 190, 89))
    d.rectangle([sx(cx0), sx(cy0), sx(cx0 + cw), sx(cy0 + ch)], outline=(255, 230, 150, 153), width=S)
    # the tape
    tx0, ty0, tw, th = 46, 46, 724, 97
    sh = Image.new('RGBA', img.size)
    ImageDraw.Draw(sh).rounded_rectangle([sx(tx0), sx(ty0 + 3), sx(tx0 + tw), sx(ty0 + th + 3)], sx(2), fill=(0, 0, 0, 153))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(sx(4))))
    paste_shape(img, sx(tx0), sx(ty0), vgrad(sx(tw), sx(th), [(0, hexrgb('#2b2b2b')), (1, hexrgb('#0e0e0e'))]),
                rounded_mask(sx(tw), sx(th), sx(2)))
    d.line([sx(tx0 + 2), sx(ty0) + S, sx(tx0 + tw - 2), sx(ty0) + S], fill=hexrgb('#444444'), width=S)
    # its paper label (the title is drawn live on the TV)
    lx0, ly0, lw, lh = 89, 58, 652, 73
    paste_shape(img, sx(lx0), sx(ly0), vgrad(sx(lw), sx(lh), [(0, hexrgb('#fbfbf6')), (1, hexrgb('#ecebe2'))]),
                rounded_mask(sx(lw), sx(lh), sx(2)))
    # "STEREO HI-FI" up the side, and the round logo
    word = Image.new('RGBA', (sx(64), sx(32)))
    wd = ImageDraw.Draw(word)
    wd.text((sx(32), sx(8)), 'STEREO', font=font('bold', 12.6), fill=LABEL_INK + (255,), anchor='mm')
    wd.text((sx(32), sx(23)), 'HI-FI', font=font('bold', 12.6), fill=LABEL_INK + (255,), anchor='mm')
    word = word.rotate(90, expand=True)
    img.alpha_composite(word, (sx(650), sx(ly0 + lh / 2 - 32)))
    d.ellipse([sx(684), sx(71.5), sx(730), sx(117.5)], fill=LABEL_INK + (255,))
    d.polygon([(sx(707 + x * .9), sx(94.5 - y * .9)) for x, y in star_points(0, 0, 15, 6, 5)], fill=(255, 255, 255, 255))
    # the lid on top
    lid_sh = Image.new('RGBA', img.size)
    ImageDraw.Draw(lid_sh).rectangle([0, sx(2), sx(w), sx(15.6)], fill=(0, 0, 0, 128))
    img.alpha_composite(lid_sh.filter(ImageFilter.GaussianBlur(sx(2))))
    img.alpha_composite(vgrad(sx(w), sx(13.6), [(0, hexrgb('#f3f3f3')), (1, hexrgb('#9a9a9a'))]), (0, 0))
    return shrink(img)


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


def vcr_composite(title):
    """The whole VCR with the tape up, for the home-screen tile and the splash."""
    img = Image.new('RGBA', (VW + 10, VH + 220))
    oy = 190  # room above for the tray
    img.alpha_composite(vcr_top(), (33, oy - 39))
    tray = vcr_tray()
    tray_layer = Image.new('RGBA', img.size)
    tray_layer.alpha_composite(tray, (142, oy - 173))
    td = ImageDraw.Draw(tray_layer)
    td.text((142 + 122, oy - 173 + 58 + 36.5), title, font=ImageFont.truetype(str(src('Lato-Black.ttf')), 40),
            fill=LABEL_INK + (255,), anchor='lm')
    tray_layer = tray_layer.crop((0, 0, img.width, oy + 17)).copy()
    img.alpha_composite(tray_layer, (0, 0))
    front = vcr_front()
    img.alpha_composite(front, (0, oy))
    d = ImageDraw.Draw(img)
    vt = ImageFont.truetype(str(src('VT323-Regular.ttf')), 28)
    d.text((490, oy + 44), 'EJECT', font=vt, fill=VFD + (255,))
    glow = Image.new('RGBA', img.size)
    ImageDraw.Draw(glow).text((490, oy + 72), 'TONIGHT', font=ImageFont.truetype(str(src('VT323-Regular.ttf')), 62), fill=VFD + (255,))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(3)))
    img.alpha_composite(glow)
    lit = 429 + 54 * 1
    d.rounded_rectangle([lit, oy + 170.5, lit + 44.4, oy + 198.5], 1, fill=hexrgb('#23272a'))
    d.text((lit + 22.2, oy + 184.5), '3', font=ImageFont.truetype(str(src('VT323-Regular.ttf')), 23), fill=VFD + (255,), anchor='mm')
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
    osd_title(img, (w / 2, 62), 'RENTAL', 86)
    osd_title(img, (w / 2, 136), 'ROULETTE', 86)
    vcr = vcr_composite('Tonight')
    vcr = vcr.resize((470, round(vcr.height * 470 / vcr.width)), Image.LANCZOS)
    img.alpha_composite(vcr, ((w - vcr.width) // 2, h - vcr.height - 8))
    return img


def splash():
    w, h = 1920, 1080
    img = Image.new('RGBA', (w, h), BLUE + (255,))
    osd_title(img, (w / 2, 250), 'RENTAL ROULETTE', 170, shadow=8)
    vcr = vcr_composite('Tonight')
    img.alpha_composite(vcr, ((w - vcr.width) // 2, 400))
    return img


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


def build_pictures():
    out = APP / 'images'
    out.mkdir(parents=True, exist_ok=True)
    t_img, t_shape = tomato()
    t_img.save(out / 'icon_tomato.png', optimize=True)
    t_shape.save(out / 'icon_tomato_shape.png', optimize=True)
    vcr_front().save(out / 'vcr_front.png', optimize=True)
    vcr_top().save(out / 'vcr_top.png', optimize=True)
    vcr_tray().save(out / 'vcr_tray.png', optimize=True)
    vcr_key_down().save(out / 'vcr_key_down.png', optimize=True)
    vhs_logo().save(out / 'vhs_logo.png', optimize=True)
    wear(420, 700, 7).save(out / 'wear_front.png', optimize=True)
    wear(600, 900, 11).save(out / 'wear_back.png', optimize=True)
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


def eject_sound():
    b = blank(.55)
    click(b, 0, .2, 3000)
    click(b, .05, .08, 1200)
    thud(b, .12, .4)
    click(b, .2, .06, 2000)
    click(b, .27, .04, 2600)
    return b


def load_sound():
    b = blank(.7)
    click(b, 0, .1, 1500)
    thud(b, .38, .25, 120, 60)
    click(b, .4, .12, 2200)
    return b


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


def build_sounds():
    out = APP / 'sounds'
    out.mkdir(parents=True, exist_ok=True)
    sounds = {'key': key_sound(), 'eject': eject_sound(), 'load': load_sound(), 'search': search_sound()}
    gain = .9 / max(np.abs(s).max() for s in sounds.values())  # one gain for all, so they keep their balance
    for name, s in sounds.items():
        save_wav(out / f'{name}.wav', s, gain)


if __name__ == '__main__':
    build_fonts()
    build_pictures()
    build_sounds()
    for p in sorted(APP.rglob('*')):
        if p.is_file() and p.parent.name in ('fonts', 'images', 'sounds'):
            print(f'{p.relative_to(ROKU)}  {p.stat().st_size // 1024} KB')
