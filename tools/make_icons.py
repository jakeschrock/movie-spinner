"""Generate the app icons: a VHS tape on the VCR's blue screen, with a "PLAY" readout.

Matches the app's look (blue on-screen display, pixel font, cream tape label with the star).
Run: /usr/bin/python3 tools/make_icons.py   (needs Pillow)
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "icons"
FONTS = ROOT / "roku" / "app" / "fonts"

BLUE = "#1A2BB4"
BLUE_TOP = (36, 54, 206)
BLUE_BOTTOM = (20, 33, 150)
SHADOW = (10, 18, 96)
LABEL = "#F3EDDF"
INK = "#3F47C6"  # the tape label's blue
TAPE = (24, 24, 28)

S = 1024  # design size; everything below is in these units


def font(name: str, size: float) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONTS / name), int(size))


def star(cx: float, cy: float, r: float) -> list:
    import math
    pts = []
    for i in range(10):
        rr = r if i % 2 == 0 else r * 0.42
        a = math.radians(-90 + i * 36)
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts


def draw_icon(size: int) -> Image.Image:
    k = size * 4 / S  # supersample for smooth edges
    u = lambda v: v * k  # noqa: E731
    W = int(S * k)

    # Blue screen, a touch lighter at the top, with faint scanlines
    img = Image.new("RGB", (W, W), BLUE)
    px = ImageDraw.Draw(img)
    for y in range(W):
        t = y / W
        c = tuple(int(BLUE_TOP[i] + (BLUE_BOTTOM[i] - BLUE_TOP[i]) * t) for i in range(3))
        if int(y / u(6)) % 2:
            c = tuple(max(0, v - 7) for v in c)
        px.line([(0, y), (W, y)], fill=c)

    # The tape: front view, centered a little low
    x0, x1 = u(104), u(920)
    y0, y1 = u(372), u(820)

    # Soft shadow under it
    sh = Image.new("L", (W, W), 0)
    ImageDraw.Draw(sh).rounded_rectangle([x0 + u(14), y0 + u(26), x1 + u(14), y1 + u(26)], radius=u(16), fill=170)
    sh = sh.filter(ImageFilter.GaussianBlur(u(22)))
    img.paste(Image.new("RGB", (W, W), SHADOW), (0, 0), sh)

    d = ImageDraw.Draw(img)
    d.rounded_rectangle([x0, y0, x1, y1], radius=u(16), fill=TAPE)
    # top edge highlight and a molded lip along the bottom
    d.rounded_rectangle([x0 + u(6), y0 + u(6), x1 - u(6), y0 + u(16)], radius=u(6), fill=(52, 52, 60))
    d.rectangle([x0 + u(200), y1 - u(58), x1 - u(200), y1 - u(22)], fill=(34, 34, 40))
    for sx in (x0 + u(40), x1 - u(64)):
        d.ellipse([sx, y1 - u(62), sx + u(24), y1 - u(38)], fill=(14, 14, 16))

    # Cream label across the top, like the app's tape
    lx0, lx1, ly0, ly1 = x0 + u(44), x1 - u(44), y0 + u(40), y0 + u(196)
    d.rounded_rectangle([lx0, ly0, lx1, ly1], radius=u(10), fill=LABEL)
    d.line([lx0 + u(16), ly0 + u(16), lx1 - u(16), ly0 + u(16)], fill=INK, width=int(u(5)))
    d.line([lx0 + u(16), ly1 - u(16), lx1 - u(16), ly1 - u(16)], fill=INK, width=int(u(5)))
    f = font("RR-Text-Black.ttf", u(104))
    d.text((lx0 + u(30), (ly0 + ly1) / 2), "Tonight", font=f, fill=INK, anchor="lm")
    bx, by, br = lx1 - u(70), (ly0 + ly1) / 2, u(48)
    d.ellipse([bx - br, by - br, bx + br, by + br], fill=INK)
    d.polygon(star(bx, by, br * 0.66), fill=LABEL)

    # Smoked window with the two reels (more tape wound on the left), trimmed to the window
    wx0, wx1, wy0, wy1 = x0 + u(70), x1 - u(70), y0 + u(226), y0 + u(352)
    win = Image.new("RGB", (W, W), (10, 10, 12))
    wd = ImageDraw.Draw(win)
    cy = (wy0 + wy1) / 2
    for cx, wound in ((wx0 + u(150), u(118)), (wx1 - u(150), u(74))):
        wd.ellipse([cx - wound, cy - wound, cx + wound, cy + wound], fill=(58, 40, 30))
        hr = u(34)
        wd.ellipse([cx - hr, cy - hr, cx + hr, cy + hr], fill=(236, 236, 240))
        wd.ellipse([cx - u(14), cy - u(14), cx + u(14), cy + u(14)], fill=(30, 30, 34))
        for dx, dy in ((0, -1), (1, 0), (0, 1), (-1, 0)):
            px_, py_ = cx + dx * u(22), cy + dy * u(22)
            wd.rectangle([px_ - u(5), py_ - u(5), px_ + u(5), py_ + u(5)], fill=(30, 30, 34))
    wd.line([wx0 + u(150), cy + u(118) - u(4), wx1 - u(150), cy + u(74) - u(4)], fill=(58, 40, 30), width=int(u(6)))
    mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(mask).rounded_rectangle([wx0, wy0, wx1, wy1], radius=u(18), fill=255)
    img.paste(win, (0, 0), mask)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([wx0, wy0, wx1, wy1], radius=u(18), outline=(70, 70, 80), width=int(u(4)))
    # a glint on the window glass
    d.line([wx0 + u(30), wy0 + u(14), wx0 + u(110), wy0 + u(14)], fill=(90, 90, 104), width=int(u(4)))

    # On-screen "PLAY ▶" readout in the pixel font, with the app's hard drop shadow
    f = font("RR-VCR.ttf", u(170))
    text = "PLAY"
    tw = d.textlength(text, font=f)
    tri = u(96)
    gap = u(34)
    total = tw + gap + tri * 0.9
    tx = (W - total) / 2
    ty = u(222)
    off = u(10)
    for (ox, oy, col) in ((off, off, SHADOW), (0, 0, (255, 255, 255))):
        d.text((tx + ox, ty + oy), text, font=f, fill=col, anchor="lm")
        ax = tx + tw + gap + ox
        d.polygon([(ax, ty - tri / 2 + oy), (ax + tri * 0.9, ty + oy), (ax, ty + tri / 2 + oy)], fill=col)

    return img.resize((size, size), Image.LANCZOS)


def main() -> None:
    OUT.mkdir(exist_ok=True)
    for name, size in [("icon-192.png", 192), ("icon-512.png", 512), ("apple-touch-icon.png", 180)]:
        draw_icon(size).save(OUT / name)
        print("wrote", OUT / name)


if __name__ == "__main__":
    main()
