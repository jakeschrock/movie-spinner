"""Generate paired transparent cardboard surfaces for the phone and Roku."""
from pathlib import Path
import shutil
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]


def surface(style, spine):
    w, h = (110 if spine else 400), 700
    rng = np.random.default_rng(217 + style + 20 * spine)
    y, x = np.mgrid[:h, :w]
    art = Image.new('RGBA', (w, h))

    def layer(rgb, strength):
        rgba = np.empty((h, w, 4), dtype=np.uint8)
        rgba[:, :, :3] = rgb
        rgba[:, :, 3] = np.clip(strength * 255, 0, 255)
        art.alpha_composite(Image.fromarray(rgba))

    def noise(size):
        a = rng.normal(size=(h // size + 1, w // size + 1)).astype('f')
        return np.asarray(Image.fromarray(a).resize((w, h), Image.Resampling.BICUBIC))

    # Paper fibres break in clusters along the folds, most often at the ends.
    fibres = noise(1)
    rough = noise(3) + .65 * fibres + noise(11) * .65
    u, v = np.minimum(x, w-1-x), np.minimum(y, h-1-y)
    edge = np.minimum(u, v)
    corner = np.hypot(u, v)
    age = [.12, .48, .53, .55, .62, .83, .92, 1.15][style]
    if style in (4, 6, 7):
        layer((187, 221, 238), (.24 if spine else .34) * (x / w) ** 2)
    layer((255, 243, 213), .23 * np.exp(-((x-3)/2)**2))
    layer((30, 19, 10), .32 * np.exp(-((x-w+3)/2)**2))
    depth = age * (3 + 2.1 * rough + noise(35) * 2 + 14 * np.exp(-corner / 18)) - edge
    layer((133, 88, 50), (depth + 1.4) * .5)
    layer((255, 237, 207), (depth + .4) * .63 - fibres * .16 * (depth > -2))
    if style in (2, 5, 7):
        # Stress fractures run out from a bent corner, with a shadow below the ridge.
        a = x if style == 5 else w-1-x
        b = y if style == 7 else h-1-y
        for length, slope in [(82, .91), (45, 1.3), (32, .7)][:1 if style == 2 else 3]:
            line = b + slope*a - length + noise(18)*1.6 + rough*.48
            layer((45, 23, 9), .46*np.exp(-((line-2)/2)**2))
            layer((255, 241, 211), (.74 + .2*fibres)*np.exp(-(line/1.15)**2))
        if style == 7:
            tear = 47 - b - .94*a + 3*rough + noise(14)*5
            layer((252, 230, 195), tear+4)
            layer((166, 119, 74), tear*.38)
            layer((246, 215, 172), (tear > 2)*(.36 + fibres*.22))
    if style in (1, 3, 6) and not spine:
        # Shallow pressure dimple with opposing highlights.
        a, b = x-60-42*style, y-180-38*style
        radius = np.hypot((a+b*.45)*.78, b)
        ridge = np.exp(-((radius-19)/2.6)**2)
        layer((8, 4, 1), ridge*(-b/44))
        layer((255, 251, 227), ridge*(b/38))
    if style in (3, 7):
        # Yellowed repair wrapped around the lower fold, with trapped air.
        s = y - (490 if style == 3 else 641) + .074*x
        band = (abs(s) < 42) & (x < 108 + rough)
        layer((225, 164, 65), band*(.22 + .04*rough))
        layer((255, 251, 224), band*(.08 + .45*(abs(s)>39) +
              .53*np.exp(-((x-.59*s-27+noise(9)*1.5)/3)**2)))
    if style in (5, 7) and not spine:
        a = x - (282 if style == 5 else 102)
        b = y - 546 + .08*a
        patch = np.maximum(abs(a)-54, abs(b)-27)
        layer((203, 139, 57), (patch < 2)*(.39 + .09*rough))
        layer((247, 225, 191), (patch + rough*3 + noise(18)*7 < -4)*(.89 + .08*fibres))
    return art


def build():
    web = ROOT / 'img' / 'sleeves'
    tv = ROOT / 'roku' / 'app' / 'images'
    web.mkdir(exist_ok=True)
    for i in range(8):
        for side in ('front', 'spine'):
            name = f'{side}-{i}.png'
            surface(i, side == 'spine').save(web / name, optimize=True)
            shutil.copyfile(web / name, tv / name)
    shutil.copyfile(ROOT / 'img' / 'cassette.jpg', tv / 'cassette.jpg')


if __name__ == '__main__':
    build()
