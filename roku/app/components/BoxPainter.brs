' Paints the picked movie's VHS box (see BoxPainter.xml). The camera comes from BoxGeometry.brs, which
' roku/tools/build_assets.py writes along with the box's light, grain and shadow pictures.

sub init()
    m.top.functionName = "paint"
end sub

sub paint()
    job = m.top.job
    t = CreateObject("roTimespan")
    fs = CreateObject("roFileSystem")
    for each old in job.drop
        fs.Delete(old)
    end for
    path = "tmp:/rr_box_" + job.k + "_" + job.n.ToStr() + ".png"
    ok = paintBox(job, path)
    m.top.result = { k: job.k, n: job.n, uri: path, ok: ok, ms: t.TotalMilliseconds() }
end sub

function paintBox(job as Object, path as String) as Boolean
    g = boxGeometry()
    reg = CreateObject("roFontRegistry")
    for each f in ["RR-Spine.ttf", "RR-Text.ttf", "RR-Text-Bold.ttf"]
        reg.Register("pkg:/fonts/" + f)
    end for
    m.reg = reg
    m.fonts = {}
    ' roBitmap draws later than it's asked to, so every picture drawn from is kept until the box is saved
    m.keep = []

    poster = fetchBitmap(job.posterUrl, "tmp:/rr_paint_poster.img")
    logo = fetchBitmap(job.logoUrl, "tmp:/rr_paint_logo.img")
    front = paintFront(job, g, poster)
    spine = paintSpine(job, g, logo)

    out = CreateObject("roBitmap", { width: g.size[0], height: g.size[1], AlphaEnable: true })
    out.Clear(0)
    ' the spine runs from the back of the box to the fold; the front from the fold to its far edge
    paintColumns(out, spine, g.d, g, -g.d * g.sin, g.d * g.cos, g.sin, -g.cos)
    paintColumns(out, front, g.w, g, 0, 0, g.cos, g.sin)
    paintTop(out, g, job)
    out.Finish()
    png = out.GetPng(0, 0, g.size[0], g.size[1])
    m.keep = []
    if png = invalid then return false
    return png.WriteFile(path)
end function

' ---------------------------------------------------------------- the faces, flat

' The front, 400 x 700: studio band, the poster in a printed frame, and rating, length and sound under it
function paintFront(job as Object, g as Object, poster as Object) as Object
    sleeve = rgbaOf(job.sleeve, 255)
    ink = rgbaOf(job.ink, 255)
    bm = CreateObject("roBitmap", { width: g.w, height: g.h, AlphaEnable: true })
    bm.Clear(sleeve)
    textAt(bm, job.mark, 16, 24, ink, "spine", 26, "l")
    textAt(bm, job.studio, 50, 24, ink, "bold", 17, "l")
    tinted(bm, "pkg:/images/vhs_logo.png", 322, 11, 62, 26, ink)
    frame(bm, 11, 47, 378, 566, 2, ink)
    bm.DrawRect(14, 50, 372, 560, rgbaOf("#222222", 255))
    if poster <> invalid
        ' fill the frame, cropping what doesn't fit, faded as the box would be
        pw = poster.GetWidth()
        ph = poster.GetHeight()
        sc = 372 / pw
        if 560 / ph > sc then sc = 560 / ph
        cw = 372 / sc
        ch = 560 / sc
        r = CreateObject("roRegion", poster, Int((pw - cw) / 2), Int((ph - ch) / 2), Int(cw), Int(ch))
        r.SetScaleMode(1)
        m.keep.push(r)
        bm.DrawScaledObject(14, 50, 372 / Int(cw), 560 / Int(ch), r, rgbaOf(job.fade, 255))
    else
        size = 54
        while size > 24 and font("spine", size).GetOneLineWidth(job.title, 9999) > 340
            size = size - 2
        end while
        textAt(bm, job.title, 200, 330, rgbaOf("#f2efe6", 255), "spine", size, "c")
    end if
    w = 25 + Len(job.rating) * 13
    frame(bm, 16, 638, w, 36, 2, ink)
    textAt(bm, job.rating, 16 + w / 2, 656, ink, "spine", 22, "c")
    textAt(bm, job.specs, 200, 656, ink, "bold", 14, "c")
    textAt(bm, "HI-FI", 384, 646, ink, "bold", 15, "r")
    textAt(bm, "STEREO", 384, 664, ink, "bold", 11, "r")
    overlay(bm, "pkg:/images/box_front_light.png", g.w, g.h, -1)
    overlay(bm, "pkg:/images/front-" + job.wear + ".png", g.w, g.h, -256 + job.wearAlpha)
    bm.Finish()
    return bm
end function

' The spine, 110 x 700: studio, the title (its logo when Plex has one), VHS and the catalog number
function paintSpine(job as Object, g as Object, logo as Object) as Object
    sleeve = rgbaOf(job.sleeve, 255)
    ink = rgbaOf(job.ink, 255)
    bm = CreateObject("roBitmap", { width: g.d, height: g.h, AlphaEnable: true })
    bm.Clear(sleeve)
    mid = g.d / 2
    textAt(bm, job.mark, mid, 34, ink, "spine", 40, "c")
    words = job.studio.Split(" ")
    first = words[0]
    words.Shift()
    textAt(bm, first, mid, 76, ink, "bold", 14, "c")
    textAt(bm, words.Join(" "), mid, 93, ink, "bold", 14, "c")

    ' the title along the spine, reading down
    tb = CreateObject("roBitmap", { width: 464, height: 84, AlphaEnable: true })
    tb.Clear(0)
    if logo <> invalid
        lw = logo.GetWidth()
        lh = logo.GetHeight()
        sc = 440 / lw
        if 76 / lh < sc then sc = 76 / lh
        r = CreateObject("roRegion", logo, 0, 0, lw, lh)
        r.SetScaleMode(1)
        m.keep.push(r)
        ' logos are made for dark backgrounds, so on a light sleeve they're printed in black, as on the phone
        tint = -1
        if job.light then tint = &hDB
        tb.DrawScaledObject(Int((464 - lw * sc) / 2), Int((84 - lh * sc) / 2), sc, sc, r, tint)
    else
        size = 52
        while size > 22 and font("spine", size).GetOneLineWidth(job.spineTitle, 9999) > 456
            size = size - 2
        end while
        textAt(tb, job.spineTitle, 232, 42, ink, "spine", size, "c")
    end if
    tb.Finish()
    m.keep.push(tb)
    bm.DrawRotatedObject(97, 118, 270, tb)

    tinted(bm, "pkg:/images/vhs_logo.png", 17, 600, 76, 32, ink)
    textAt(bm, job.catNo, mid, 660, ink, "bold", 15, "c")
    overlay(bm, "pkg:/images/box_spine_light.png", g.d, g.h, -1)
    overlay(bm, "pkg:/images/spine-" + job.wear + ".png", g.d, g.h, -256 + job.wearAlpha)
    bm.Finish()
    return bm
end function

' ---------------------------------------------------------------- into perspective

' A point of the box (X along the front, Y down from the top, Z back from the front) in the picture
function project(g as Object, X as Float, Y as Float, Z as Float) as Object
    xr = X * g.cos - Z * g.sin
    zr = X * g.sin + Z * g.cos
    return [g.dist * (xr - g.camX) / (zr + g.dist) + g.ox, g.dist * (Y + g.eye) / (zr + g.dist) + g.oy]
end function

' An upright face, fw wide, whose u-th column stands at turned (x0r + u ex, z0r + u ez): each column of the
' picture shows one column of the face, shorter the farther away it is. The face is first squeezed smoothly
' to about the width it's painted at, so no column is skipped.
sub paintColumns(out as Object, face as Object, fw as Integer, g as Object, x0r as Float, z0r as Float, ex as Float, ez as Float)
    xa = g.dist * (x0r - g.camX) / (z0r + g.dist) + g.ox
    xb = g.dist * (x0r + fw * ex - g.camX) / (z0r + fw * ez + g.dist) + g.ox
    lo = xa
    hi = xb
    if xb < xa
        lo = xb
        hi = xa
    end if
    wp = Int(hi - lo + 0.5)
    if wp < 1 then wp = 1
    pre = CreateObject("roBitmap", { width: wp, height: g.h, AlphaEnable: true })
    src = CreateObject("roRegion", face, 0, 0, fw, g.h)
    src.SetScaleMode(1)
    pre.DrawScaledObject(0, 0, wp / fw, 1.0, src)
    pre.Finish()
    m.keep.push(src)
    m.keep.push(pre)
    for x = Int(lo) to Int(hi + 0.999) - 1
        q = (x + 0.5 - g.ox) / g.dist
        u = (q * (z0r + g.dist) - (x0r - g.camX)) / (ex - q * ez)
        if u >= 0 and u < fw
            zr = z0r + u * ez
            yt = g.dist * g.eye / (zr + g.dist) + g.oy
            yb = g.dist * (g.h + g.eye) / (zr + g.dist) + g.oy
            col = CreateObject("roRegion", pre, Int(u * wp / fw), 0, 1, g.h)
            m.keep.push(col)
            out.DrawScaledObject(x, Int(yt + 0.5), 1.0, (Int(yb + 0.5) - Int(yt + 0.5)) / g.h, col)
        end if
    end for
end sub

' The top of the box, facing up into the light: filled a column at a time, with its near edges lit
sub paintTop(out as Object, g as Object, job as Object)
    c = [project(g, 0, 0, g.d), project(g, g.w, 0, g.d), project(g, g.w, 0, 0), project(g, 0, 0, 0)]
    fill = rgbaOf(lighter(job.sleeve, 0.16), 255)
    edge = rgbaOf(lighter(job.sleeve, 0.4), 255)
    lo = c[0][0]
    hi = c[0][0]
    for each p in c
        if p[0] < lo then lo = p[0]
        if p[0] > hi then hi = p[0]
    end for
    for x = Int(lo) to Int(hi + 0.999) - 1
        xc = x + 0.5
        ys = []
        for i = 0 to 3
            a = c[i]
            b = c[(i + 1) mod 4]
            if (xc >= a[0] and xc <= b[0]) or (xc >= b[0] and xc <= a[0])
                if b[0] <> a[0] then ys.push(a[1] + (xc - a[0]) / (b[0] - a[0]) * (b[1] - a[1]))
            end if
        end for
        if ys.Count() >= 2
            ys.Sort()
            y0 = Int(ys[0] + 0.5)
            y1 = Int(ys[ys.Count() - 1] + 0.5)
            if y1 > y0
                out.DrawRect(x, y0, 1, y1 - y0, fill)
                out.DrawRect(x, y1 - 1, 1, 1, edge)
            end if
        end if
    end for
end sub

' ---------------------------------------------------------------- small helpers

function font(kind as String, size as Integer) as Object
    key = kind + size.ToStr()
    f = m.fonts[key]
    if f = invalid
        if kind = "spine"
            f = m.reg.GetFont("Flick Pick Spine", size, false, false)
        else
            f = m.reg.GetFont("Flick Pick Text", size, kind = "bold", false)
        end if
        m.fonts[key] = f
    end if
    return f
end function

' Text placed by the middle of its capital letters (as rrFontMetrics), left, centered or right of x
sub textAt(bm as Object, text as String, x as Float, cy as Float, color as Integer, kind as String, size as Integer, align as String)
    if text = "" then return
    f = font(kind, size)
    capMid = 0.627
    if kind = "spine" then capMid = 0.747
    w = f.GetOneLineWidth(text, 9999)
    if align = "c" then x = x - w / 2
    if align = "r" then x = x - w
    bm.DrawText(text, Int(x + 0.5), Int(cy - capMid * size + 0.5), color, f)
end sub

sub frame(bm as Object, x as Integer, y as Integer, w as Integer, h as Integer, t as Integer, color as Integer)
    bm.DrawRect(x, y, w, t, color)
    bm.DrawRect(x, y + h - t, w, t, color)
    bm.DrawRect(x, y, t, h, color)
    bm.DrawRect(x + w - t, y, t, h, color)
end sub

' A white picture printed in a color
sub tinted(bm as Object, uri as String, x as Integer, y as Integer, w as Integer, h as Integer, color as Integer)
    src = CreateObject("roBitmap", uri)
    if src = invalid then return
    r = CreateObject("roRegion", src, 0, 0, src.GetWidth(), src.GetHeight())
    r.SetScaleMode(1)
    m.keep.push(src)
    m.keep.push(r)
    bm.DrawScaledObject(x, y, w / src.GetWidth(), h / src.GetHeight(), r, color)
end sub

' A see-through picture laid over the whole face; tint's alpha sets how strongly
sub overlay(bm as Object, uri as String, w as Integer, h as Integer, tint as Integer)
    src = CreateObject("roBitmap", uri)
    if src = invalid then return
    r = CreateObject("roRegion", src, 0, 0, src.GetWidth(), src.GetHeight())
    r.SetScaleMode(1)
    m.keep.push(src)
    m.keep.push(r)
    bm.DrawScaledObject(0, 0, w / src.GetWidth(), h / src.GetHeight(), r, tint)
end sub

function fetchBitmap(url as Dynamic, path as String) as Object
    if url = invalid or url = "" then return invalid
    port = CreateObject("roMessagePort")
    ut = CreateObject("roUrlTransfer")
    ut.SetMessagePort(port)
    ut.SetUrl(url)
    if LCase(Left(url, 6)) = "https:"
        ut.SetCertificatesFile("common:/certs/ca-bundle.crt")
        ut.InitClientCertificates()
    end if
    if not ut.AsyncGetToFile(path) then return invalid
    msg = wait(15000, port)
    if type(msg) <> "roUrlEvent"
        ut.AsyncCancel()
        return invalid
    end if
    if msg.GetResponseCode() <> 200 then return invalid
    bm = CreateObject("roBitmap", path)
    CreateObject("roFileSystem").Delete(path)
    return bm
end function

' "#rrggbb" and an alpha as the 0xRRGGBBAA number roBitmap draws with
function rgbaOf(hexColor as String, a as Integer) as Integer
    c = Val(Mid(hexColor, 2, 6), 16) * 256& + a
    if c >= 2147483648& then c = c - 4294967296&
    return c.ToStr().ToInt()
end function

function lighter(hexColor as String, k as Float) as String
    out = "#"
    for i = 0 to 2
        v = Val(Mid(hexColor, 2 + i * 2, 2), 16)
        v = Int(v + (255 - v) * k)
        out = out + Right("0" + LCase(StrI(v, 16)), 2)
    end for
    return out
end function
