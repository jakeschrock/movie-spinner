"""Generate paired transparent cardboard surfaces for the phone and Roku."""
from pathlib import Path
import shutil
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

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

    tv_skins()


def tv_skins():
    """The wear and the light in one see-through picture per style, already at the sizes the TV's Vault draws
    them: the TV shrinks pictures roughly, which made torn edges look like dashes. 720 is for TVs that draw
    apps at 1280 x 720."""
    tv = ROOT / 'roku' / 'app' / 'images'
    strengths = [0.16, 0.34, 0.45, 0.56, 0.38, 0.58, 0.50, 0.68]  # rrWearStrength in common.brs
    sizes = [('spine', 'shelf', .55, {1080: (46, 251), 720: (30, 168)}),
             ('spine', 'pull', .55, {1080: (70, 381), 720: (46, 254)}),
             ('front', 'cover', 1, {1080: (342, 599), 720: (228, 400)})]

    def load(name, size, strength):
        a = np.asarray(Image.open(tv / name).convert('RGBA')).astype(float) / 255
        a[..., 3] *= strength
        a[..., :3] *= a[..., 3:]  # so see-through pixels don't bleed their color into the edges
        return np.dstack([np.asarray(Image.fromarray(a[..., c].astype('float32')).resize(size, Image.BOX))
                          for c in range(4)])

    for side, name, light, outs in sizes:
        for res, size in outs.items():
            under = load(f'box_{side}_light.png', size, light)
            for i, strength in enumerate(strengths):
                over = load(f'{side}-{i}.png', size, strength)
                a = over + under * (1 - over[..., 3:])
                a[..., :3] /= np.maximum(a[..., 3:], 1e-6)
                Image.fromarray((a.clip(0, 1) * 255).round().astype('uint8')).save(tv / f'{name}-{i}-{res}.png', optimize=True)

    pulled_edges(tv)


def pulled_edges(tv):
    """The tape pulled off the Vault's shelf: its top edge tipped toward you (narrower at the back), the yellow
    outline round that edge, the light on it, and the soft shadow behind the tape. White ones are tinted by the
    app. The sizes are pulledSizes() and the outline's in Vault.brs, in each TV's own pixels."""
    for res, (w, lid, e) in {1080: (70, 18, 8), 720: (46, 12, 6)}.items():
        up, inset = 8, w * .1
        size = (w + 2 * e, lid + e)

        def shape(points, shade=None):
            big = Image.new('L', (size[0] * up, size[1] * up))
            ImageDraw.Draw(big).polygon([(round(x * up), round(y * up)) for x, y in points], fill=255)
            a = np.asarray(big.resize(size, Image.BOX)).astype(float)
            return Image.fromarray((a * (1 if shade is None else shade)).round().astype('uint8'))

        top = [(e, e + lid), (e + inset, e), (e + w - inset, e), (e + w, e + lid)]
        rim = [(0, e + lid), (0, e + lid - 1), (inset, 0), (2 * e + w - inset, 0), (2 * e + w, e + lid - 1), (2 * e + w, e + lid)]
        y = (np.arange(size[1]) + .5 - e)[:, None] / lid
        # brighter toward you, with the seam of the sleeve's flap across it and a worn front edge
        shade = np.clip(.10 + .22 * y, 0, 1) + .35 * (y > 1 - 1.2 / lid) - .1 * (abs(y - .45) < .5 / lid)
        for name, mask in (('rim', shape(rim)), ('lid', shape(top)), ('shine', shape(top, np.clip(shade, 0, 1)))):
            im = Image.new('RGBA', size, 'white')
            im.putalpha(mask)
            im.save(tv / f'pull-{name}-{res}.png', optimize=True)
    # the shadow falls down and to the right; it's soft, so one small picture does for every TV
    soft = Image.new('L', ((70 + 96) // 2, (381 + 96) // 2))
    ImageDraw.Draw(soft).rectangle((21, 21, 21 + 38, 21 + 194), fill=215)
    shadow = Image.new('RGBA', soft.size, 'black')
    shadow.putalpha(soft.filter(ImageFilter.GaussianBlur(8)))
    shadow.save(tv / 'pull-shade.png', optimize=True)


if __name__ == '__main__':
    build()
