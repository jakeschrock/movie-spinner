' A flat VHS sleeve for browsing (see VaultSleeve.xml). Measured on a 400 x 700 box, like the front textures.

sub init()
    for each id in ["all", "shadow", "body", "brand", "rule", "well", "typed", "art", "paper", "format", "cat", "wear", "light"]
        m[id] = m.top.findNode(id)
    end for
    m.k = ""
    m.art.observeField("loadStatus", "onArtStatus")
    layout()
end sub

sub layout()
    w = m.top.w
    h = m.top.h
    u = h / 700
    m.small = h < 200 ' Finder's thumbnails: too small to print on
    paperH = Int(40 * u + 0.5)
    edge = Int(8 * u + 0.5)
    if edge < 2 then edge = 2
    artW = Int(w - 2 * edge)
    artH = Int(artW * 1.5)
    artY = Int(h - paperH - edge - artH)
    place(m.shadow, 5, 8, w, h)
    place(m.body, 0, 0, w, h)
    place(m.rule, edge, artY - edge, artW, Int(edge / 2 + 0.5))
    place(m.well, edge, artY, artW, artH)
    place(m.art, edge, artY, artW, artH)
    m.art.loadWidth = artW
    m.art.loadHeight = artH
    place(m.typed, edge + 8 * u, artY, artW - 16 * u, artH)
    place(m.paper, 0, h - paperH, w, paperH)
    ' the shared textures are kept small: they're faint, and every sleeve uses the same few
    lw = 200
    lh = 350
    if m.small
        lw = 64
        lh = 112
    end if
    for each p in [m.wear, m.light]
        place(p, 0, 0, w, h)
        p.loadWidth = lw
        p.loadHeight = lh
    end for

    for each l in [m.brand, m.format, m.cat, m.typed]
        l.visible = not m.small
    end for
    if m.small then return
    size = Int(18 * u + 0.5)
    rrSetFont(m.brand, "black", size)
    m.brand.width = w
    m.brand.translation = [0, (artY - edge) / 2 - 0.627 * size]
    size = Int(17 * u + 0.5)
    rrSetFont(m.format, "black", size)
    rrSetFont(m.cat, "black", size)
    y = h - paperH / 2 - 0.627 * size
    m.format.translation = [18 * u, y]
    m.cat.width = w / 2
    m.cat.translation = [w / 2 - 18 * u, y]
    rrSetFont(m.typed, "spine", Int(60 * u))
end sub

sub place(node as Object, x as Float, y as Float, w as Float, h as Float)
    node.setFields({ translation: [x, y], width: w, height: h })
end sub

sub onTape()
    tape = m.top.tape
    k = ""
    if tape <> invalid
        if tape.k <> invalid then k = tape.k
    end if
    ' the poster on show belongs to the tape before
    if k <> m.k
        m.k = k
        m.art.visible = false
        m.art.uri = ""
        m.top.artUri = ""
    end if
    m.all.visible = k <> ""
    if k = ""
        m.wear.uri = ""
        m.light.uri = ""
        return
    end if
    m.body.color = tape.sleeve
    m.rule.color = tape.accent
    m.light.uri = "pkg:/images/box_front_light.png"
    m.wear.uri = "pkg:/images/front-" + tape.wear.ToStr() + ".png"
    m.wear.opacity = rrWearStrength(tape.wear)
    if m.small then return
    m.brand.text = "F L I C K   P I C K    •    V I D E O"
    m.brand.color = tape.ink
    m.typed.text = UCase(tape.t)
    m.cat.text = "FP  " + tape.catNo
end sub

sub onArtUri()
    m.art.visible = false
    m.art.uri = m.top.artUri
    onArtStatus() ' it may be in already
end sub

' Only the poster asked for last may show: a late answer about an earlier one finds another address here
sub onArtStatus()
    if m.art.uri = "" or m.art.uri <> m.top.artUri then return
    m.art.visible = m.art.loadStatus = "ready"
end sub
