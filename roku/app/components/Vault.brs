' The Vault (see Vault.xml). Each spine is drawn from the movie's own seed: the same sleeve colors and studio
' as its VHS box, and the phone's spine accent color, layouts and store stickers.
' Only the tapes on and near the screen are built (a shelf can hold hundreds), a few dozen at a time.

sub init()
    m.c = rrColors()
    for each id in ["tally", "view", "stack", "empty", "vTitle", "vMeta", "cassette", "cassetteLabel", "slideV", "slideVI", "later", "cover", "coverFade", "coverFadeI"]
        m[id] = m.top.findNode(id)
    end for
    m.fonts = {}
    m.designs = {}
    m.logoTitles = {} ' a logo's id -> its typed title (hidden once the logo is in) and whether it's printed in black
    m.shelves = []
    m.cur = 0
    m.topShelf = 0
    m.sig = ""
    m.pulled = invalid   ' [shelf, index] of the tape that's up off its shelf
    m.now = CreateObject("roDateTime").AsSeconds()
    m.later.observeField("fire", "onLater")
    m.coverFade.observeField("state", "onCoverFade")
    ' the yellow outline around the focused tape
    m.focusFrame = CreateObject("roSGNode", "Group")
    m.focusFrameBars = []
    for i = 0 to 3
        m.focusFrameBars.push(rrRect(m.focusFrame, m.c.accent, 0, 0, 1, 1))
    end for
end sub

' ---------------------------------------------------------------- sizes

function SPINE_W() as Integer
    return 50
end function

function PITCH() as Integer
    return 51
end function

function SHELF_H() as Integer
    return 398
end function

function SPINE_FLOOR() as Integer ' where the tapes stand, from the top of their shelf
    return 364
end function

function ROW_X() as Integer
    return 60
end function

function PULL() as Integer
    return 24
end function

' ---------------------------------------------------------------- the shelves

' Each movie goes on its best-fitting shelf: its main (first) genre, unless that genre is too rare to fill
' a shelf (under 3 tapes); then its next genre that has a real shelf. Anything left is "Other".
' Biggest shelves first, Other last; A–Z along each, ignoring a leading The, A or An.
function shelvesOf(movies as Object) as Object
    main = {}
    main.SetModeCaseSensitive()
    for each mv in movies
        if mv.g.Count() > 0
            g = mv.g[0]
            if main.DoesExist(g) then main[g] = main[g] + 1 else main[g] = 1
        end if
    end for
    byName = {}
    byName.SetModeCaseSensitive()
    names = []
    for each mv in movies
        shelf = "Other"
        for each g in mv.g
            if main.DoesExist(g)
                if main[g] >= 3
                    shelf = g
                    exit for
                end if
            end if
        end for
        if not byName.DoesExist(shelf)
            byName[shelf] = []
            names.push(shelf)
        end if
        byName[shelf].push({ mv: mv, sk: sortTitle(mv) })
    end for
    order = []
    for each name in names
        other = 0
        if name = "Other" then other = 1
        order.push({ name: name, n: byName[name].Count(), other: other })
    end for
    order.SortBy("name", "i")
    order.SortBy("n", "r")
    order.SortBy("other")
    out = []
    for each o in order
        list = byName[o.name]
        list.SortBy("sk", "i")
        tapes = []
        for each it in list
            tapes.push(it.mv)
        end for
        out.push({ name: o.name, list: tapes })
    end for
    return out
end function

function sortTitle(mv as Object) as String
    t = mv.st
    if t = invalid or t = "" then t = mv.t
    t = LCase(t)
    for each lead in ["the ", "a ", "an "]
        if Left(t, Len(lead)) = lead then return Mid(t, Len(lead) + 1)
    end for
    return t
end function

sub onMovies()
    movies = m.top.movies
    if movies = invalid then movies = []
    parts = []
    for each mv in movies
        flags = ""
        if mv.w then flags = "w"
        if mv.staff then flags = flags + "s"
        flags = flags + ":" + mv.lg + ":" + mv.th
        parts.push(mv.k + ":" + mv.t + ":" + flags + ":" + rrJoin(mv.g, ","))
    end for
    sig = parts.Join("|")
    if sig = m.sig then return
    m.sig = sig
    m.now = CreateObject("roDateTime").AsSeconds()

    ' keep the focus on the same tape
    keepK = ""
    if m.shelves.Count() > 0
        mv = current()
        if mv <> invalid then keepK = mv.k
    end if

    stopAnims()
    m.pulled = invalid
    m.stack.removeChildren(m.stack.getChildren(-1, 0))
    m.logoTitles = {}
    m.shelves = []
    m.cur = 0
    m.topShelf = 0
    n = movies.Count()
    m.empty.visible = n = 0
    if n = 1 then m.tally.text = "1 TAPE" else m.tally.text = n.ToStr() + " TAPES"

    s = 0
    for each sh in shelvesOf(movies)
        xs = []
        x = 0
        for each mv in sh.list
            d = design(mv)
            if d.lean then x = x + 8
            xs.push(x)
            x = x + PITCH()
        end for
        shelf = { name: sh.name, list: sh.list, xs: xs, width: x, focus: 0, off: 0, built: {} }
        buildShelf(shelf, s)
        m.shelves.push(shelf)
        if keepK <> ""
            for i = 0 to sh.list.Count() - 1
                if sh.list[i].k = keepK
                    m.cur = s
                    shelf.focus = i
                end if
            end for
        end if
        s = s + 1
    end for
    if m.shelves.Count() = 0
        m.cassette.visible = false
        m.vTitle.text = ""
        m.vMeta.text = ""
        return
    end if
    for each sh in m.shelves
        sh.off = scrollFor(sh, sh.off)
        sh.row.translation = [ROW_X() - sh.off, 0]
    end for
    m.topShelf = topFor(m.cur)
    m.stack.translation = [0, -m.topShelf * SHELF_H()]
    refocus(false)
end sub

' A shelf's fixed parts: its sign, the dark back of the bay, and the shelf board; its tapes come later
sub buildShelf(shelf as Object, s as Integer)
    g = m.stack.createChild("Group")
    g.translation = [0, s * SHELF_H()]
    shelf.node = g

    ' the back of the bay, lit from above, darker where the shelf above shades it
    bayTop = 50
    rrRect(g, "0x111A5CFF", 0, bayTop, 1920, SPINE_FLOOR() - bayTop)
    for i = 0 to 4
        low = rrRect(g, "0x000000FF", 0, SPINE_FLOOR() - 60 + i * 12, 1920, 12)
        low.opacity = 0.04 + i * 0.04
    end for
    shade = [0.6, 0.45, 0.32, 0.22, 0.14, 0.08]
    for i = 0 to shade.Count() - 1
        r = rrRect(g, "0x000000FF", 0, bayTop + i * 3, 1920, 3)
        r.opacity = shade[i]
    end for

    ' the genre's sign, and how many tapes are on it
    name = UCase(shelf.name)
    w = Len(name) * 15 + 30
    shelf.signBg = rrRect(g, "0x111111FF", ROW_X(), 0, w, 44)
    rrFrame(g, m.c.accent, ROW_X(), 0, w, 44, 3)
    shelf.signText = g.createChild("ShadowText")
    shelf.signText.setFields({ text: name, size: 36, shadow: 0, color: m.c.accent, width: w, height: 44, horizAlign: "center", vertAlign: "center", translation: [ROW_X(), 1] })
    shelf.countText = g.createChild("ShadowText")
    shelf.countText.setFields({ size: 32, color: m.c.muted, height: 44, vertAlign: "center", translation: [ROW_X() + w + 20, 1] })

    ' the tapes, scrolled sideways
    shelf.row = g.createChild("Group")
    shelf.row.id = "vrow" + s.ToStr()
    shelf.row.translation = [ROW_X(), 0]
    shelf.slide = g.createChild("Animation")
    shelf.slide.setFields({ duration: 0.18, easeFunction: "outCubic" })
    shelf.slideI = shelf.slide.createChild("Vector2DFieldInterpolator")
    shelf.slideI.setFields({ key: [0.0, 1.0], keyValue: [[0, 0], [0, 0]], fieldToInterp: shelf.row.id + ".translation" })

    ' the shelf board: a sliver of its top, then its laminate front edge with a label channel
    fy = SPINE_FLOOR()
    rrRect(g, "0x241C19FF", 0, fy, 1920, 5)
    rrRect(g, "0x958A87FF", 0, fy + 5, 1920, 19)
    rrRect(g, "0xE8DFCCFF", 0, fy + 5, 1920, 1)
    rrRect(g, "0x665E66FF", 0, fy + 17, 1920, 7)
    under = rrRect(g, "0x000000FF", 0, fy + 24, 1920, 8)
    under.opacity = 0.45
    chan = name + " · A–Z"
    cw = Len(chan) * 8 + 18
    rrRect(g, "0xF4F1E6FF", ROW_X(), fy + 9, cw, 13)
    l = g.createChild("Label")
    l.setFields({ font: font("bold", 11), text: chan, color: "0x333333FF", width: cw, height: 13, horizAlign: "center", vertAlign: "center", translation: [ROW_X(), fy + 9] })
    rrRect(g, "0xFFDE3BFF", 1920 - ROW_X() - 70, fy + 9, 70, 13)
    l = g.createChild("Label")
    l.setFields({ font: font("bold", 11), text: "3 DAY", color: "0x333333FF", width: 70, height: 13, horizAlign: "center", vertAlign: "center", translation: [1920 - ROW_X() - 70, fy + 9] })
end sub

' Which shelf shows at the top: the focused one, or the one above it when it's the last
function topFor(cur as Integer) as Integer
    t = cur
    last = m.shelves.Count() - 2
    if last < 0 then last = 0
    if t > last then t = last
    return t
end function

' How far a shelf is scrolled so its focused tape is on screen, a few tapes from either edge
function scrollFor(shelf as Object, off as Integer) as Integer
    if shelf.list.Count() = 0 then return 0
    viewW = 1920 - 2 * ROW_X()
    margin = 4 * PITCH()
    x = shelf.xs[shelf.focus]
    if x - off < margin then off = x - margin
    if x + SPINE_W() - off > viewW - margin then off = x + SPINE_W() - viewW + margin
    most = shelf.width - viewW
    if off > most then off = most
    if off < 0 then off = 0
    return off
end function

' Build the tapes on and near the screen for the two shelves showing, and (a moment later, so moving
' isn't held up) for the ones next to them; drop the ones far away
sub buildNear(showingOnly as Boolean)
    for s = 0 to m.shelves.Count() - 1
        shelf = m.shelves[s]
        near = s >= m.topShelf - 1 and s <= m.topShelf + 2
        if near and (s < m.topShelf or s > m.topShelf + 1) and showingOnly
            ' the neighbors wait for the timer
        else if near
            first = Int(shelf.off / PITCH())
            lo = first - 6
            hi = first + 42
            for i = lo to hi
                if i >= 0 and i < shelf.list.Count()
                    if not shelf.built.DoesExist(i.ToStr()) then shelf.built[i.ToStr()] = buildTape(shelf, s, i)
                end if
            end for
            ' far off to either side
            drop = []
            for each k in shelf.built
                i = k.ToInt()
                if i < lo - 12 or i > hi + 12 then drop.push(k)
            end for
            for each k in drop
                dropTape(shelf, s, k)
            end for
        else if shelf.built.Count() > 0
            keys = []
            for each k in shelf.built
                keys.push(k)
            end for
            for each k in keys
                dropTape(shelf, s, k)
            end for
        end if
    end for
end sub

sub dropTape(shelf as Object, s as Integer, k as String)
    node = shelf.built[k]
    shelf.built.Delete(k)
    m.logoTitles.Delete("lg" + node.id)
    if m.pulled <> invalid
        if m.pulled[0] = s and m.pulled[1].ToStr() = k then m.pulled = invalid
    end if
    shelf.row.removeChild(node)
end sub

sub onLater()
    buildNear(false)
end sub

' ---------------------------------------------------------------- one tape

' The web app's hash of the movie's id, then a small seeded random stream from it
function design(mv as Object) as Object
    d = m.designs[mv.k]
    if d <> invalid then return d
    h = rrKeyHash(mv.k)
    sleeves = [
        ["#111111", "#f2efe6"], ["#111111", "#e8c547"], ["#111111", "#d8332b"],
        ["#ece7d8", "#b3121b"], ["#ece7d8", "#1c1c1c"], ["#1d2c63", "#f2efe6"],
        ["#7a1114", "#f4e3a8"], ["#b9babc", "#151515"], ["#16402c", "#f2efe6"]
    ]
    marks = ["★", "◆", "▲", "●", "✦", "■"]
    accents = ["#c8102e", "#e8b923", "#b3121b", "#e8c547", "#f1d38a", "#1c1c1c", "#d9c27a", "#3fa9f5", "#0d3b8c", "#ff6f3c", "#3b2414"]
    pair = sleeves[rrLongMod(h, 9)]
    ' the studio is the VHS box's first draw (see VhsBox.brs), so the spine matches the box
    seed = rrLongMod(h, 65521) + 1
    seed = (seed * 75 + 74) mod 65537
    mark = marks[Int(seed / 65537 * 6)]
    ' the rest from a second stream
    m.rs = rrLongMod(h \ 13, 65521) + 1
    a = pair[0]
    b = accents[rrLongMod(h \ 32, 11)]
    if LCase(b) = LCase(a) then b = pair[1]
    kinds = [["spine", 32, true], ["black", 27, true], ["bold", 28, false], ["italic", 30, false]]
    kind = kinds[Int(rr() * 4)]
    layouts = ["band", "band", "rule", "stripes", "frame"]
    layout = layouts[Int(rr() * 5)]
    dots = ["#ffd528", "#ffc11b", "#ff851d", "#e73620"]
    d = {
        sleeve: rrColor(a), ink: rrColor(pair[1]), accent: rrColor(b), light: not isDark(a)
        bandInk: "0x111111FF", mark: mark, font: kind[0], size: kind[1], upper: kind[2]
        layout: layout, h: 278 + Int(rr() * 10)
        barRot: rr() * 12 - 6
        dotColor: rrColor(dots[Int(rr() * 4)])
        wear: rrSleeveStyle(h)
        lean: rrLongMod(h, 11) = 3
        catNo: (10000 + rrLongMod(h, 89999)).ToStr()
    }
    if isDark(b) then d.bandInk = "0xF2EFE6FF"
    m.designs[mv.k] = d
    return d
end function

function rr() as Float
    m.rs = (m.rs * 75 + 74) mod 65537
    return m.rs / 65537
end function

function isDark(hexColor as String) as Boolean
    return Val(Mid(hexColor, 2, 2), 16) + Val(Mid(hexColor, 4, 2), 16) + Val(Mid(hexColor, 6, 2), 16) < 300
end function

function font(kind as String, size as Integer) as Object
    k = kind + size.ToStr()
    f = m.fonts[k]
    if f = invalid
        f = rrFont(kind, size)
        m.fonts[k] = f
    end if
    return f
end function

function spineRating(r as String) as String
    parts = r.Split("/")
    x = parts[parts.Count() - 1].Trim()
    lx = LCase(x)
    if x = "" or Instr(1, lx, "not rated") > 0 or Instr(1, lx, "unrated") > 0 then return "NR"
    return UCase(Left(x, 6))
end function

function isNew(mv as Object) as Boolean
    return mv.a > 0 and m.now - mv.a < 14 * 86400
end function

function spineLabel(parent as Object, text as String, kind as String, size as Integer, color as String, x as Float, y as Float, w as Float, h as Float) as Object
    l = parent.createChild("Label")
    l.setFields({ font: font(kind, size), text: text, color: color, translation: [x, y], width: w, height: h, horizAlign: "center", vertAlign: "center" })
    return l
end function

' A tape: a matte cardboard sleeve, seen spine-on
function buildTape(shelf as Object, s as Integer, i as Integer) as Object
    mv = shelf.list[i]
    d = design(mv)
    W = SPINE_W()
    H = d.h
    t = shelf.row.createChild("Group")
    t.id = "vt" + s.ToStr() + "_" + i.ToStr()
    t.translation = tapePos(shelf, i, false)
    if d.lean
        t.scaleRotateCenter = [0, H]
        t.rotation = 0.0559 ' leaning on its neighbor
    end if
    rrRect(t, d.sleeve, 0, 0, W, H)

    ' the studio's mark at the top, and the layout's printing around the title
    top = 60
    bottom = H - 72
    hasPhoto = mv.th <> "" and m.top.serverUri <> ""
    if hasPhoto
        bottom = bottom - 40
        art = t.createChild("Poster")
        art.setFields({ translation: [3, H - 106], width: W - 6, height: 37, loadWidth: 48, loadHeight: 40, loadDisplayMode: "scaleToZoom" })
        art.uri = m.top.serverUri + "/photo/:/transcode?width=48&height=40&minSize=1&url=" + rrEscape(mv.th) + "&X-Plex-Token=" + rrEscape(m.top.token)
    end if
    if d.layout = "band"
        rrRect(t, d.accent, 0, 0, W, 52)
        spineLabel(t, d.mark, "spine", 28, d.bandInk, 0, 4, W, 44)
    else
        spineLabel(t, d.mark, "spine", 28, d.ink, 0, 4, W, 44)
        if d.layout = "rule"
            for each y in [50, 56, bottom - 2, bottom + 3]
                rrRect(t, d.accent, 0, y, W, 3)
            end for
            top = 64
        else if d.layout = "stripes"
            for each y in [49, 54, 59, bottom - 7, bottom - 2, bottom + 3]
                rrRect(t, d.accent, 0, y, W, 3)
            end for
            top = 66
        else if d.layout = "frame"
            rrRect(t, d.accent, 4, top - 3, W - 8, bottom - top + 6)
            rrRect(t, d.sleeve, 6, top - 1, W - 12, bottom - top + 2)
        end if
    end if

    ' the title (or its logo from Plex), reading up the spine
    span = bottom - top
    tg = t.createChild("Group")
    tg.translation = [1, bottom]
    tg.rotation = 1.5708
    text = mv.t
    if d.upper then text = UCase(text)
    room = span - 12
    size = d.size
    l = tg.createChild("Label")
    l.setFields({ font: font(d.font, size), text: text, color: d.ink })
    tw = l.localBoundingRect().width
    sc = 1.0
    if tw > room
        sc = room / tw
        ' squeezed too far: smaller letters instead
        if sc < 0.6
            size2 = Int(size * sc / 0.6)
            if size2 < 16 then size2 = 16
            tw = tw * size2 / size
            size = size2
            l.font = font(d.font, size)
            sc = room / tw
            if sc > 1 then sc = 1
        end if
    end if
    l.setFields({ width: tw + 2, height: W - 2, vertAlign: "center", horizAlign: "left", scale: [sc, 1], translation: [6 + (room - tw * sc) / 2, 0] })
    if mv.lg <> "" and m.top.serverUri <> ""
        p = tg.createChild("Poster")
        p.setFields({ translation: [5, 5], width: span - 10, height: W - 12, loadDisplayMode: "scaleToFit", loadWidth: 128, loadHeight: 40, opacity: 0 })
        ' logos are made for dark backgrounds, so on a light sleeve they're printed in black, as on the phone
        p.id = "lg" + t.id
        if d.light then p.blendColor = "0x000000FF"
        m.logoTitles[p.id] = { title: l, ink: d.light }
        p.observeField("loadStatus", "onLogo")
        p.uri = logoUrl(mv)
    end if

    ' the foot: rating, VHS, catalog number
    rating = spineRating(mv.r)
    rw = Len(rating) * 9 + 10
    if rw > W - 4 then rw = W - 4
    rrRect(t, d.ink, (W - rw) / 2, H - 66, rw, 20)
    rrRect(t, d.sleeve, (W - rw) / 2 + 1, H - 65, rw - 2, 18)
    spineLabel(t, rating, "bold", 14, d.ink, 0, H - 66, W, 20)
    v = t.createChild("Poster")
    v.setFields({ uri: "pkg:/images/vhs_logo.png", translation: [5, H - 42], width: W - 10, height: 17, blendColor: d.ink })
    cat = spineLabel(t, d.catNo, "text", 11, d.ink, 0, H - 22, W, 14)
    cat.opacity = 0.8

    ' shelf light and the card's shading
    sh = t.createChild("Poster")
    sh.setFields({ uri: "pkg:/images/box_spine_light.png", width: W, height: H, loadWidth: 50, loadHeight: 288, opacity: 0.55 })
    surface = t.createChild("Poster")
    surface.setFields({ uri: "pkg:/images/spine-" + d.wear.ToStr() + ".png", width: W, height: H, loadWidth: 50, loadHeight: 288, opacity: rrWearStrength(d.wear) })

    ' One label per spine. Watchlist and arrival labels take precedence.
    sticker = rrSticker(rrKeyHash(mv.k), isNew(mv), mv.staff)
    if sticker <> ""
        labelGroup = t.createChild("Group")
        labelGroup.setFields({ translation: [3, 7], rotation: d.barRot * 0.01745, scaleRotateCenter: [22, 17] })
        if sticker = "barcode" or sticker = "number" or sticker = "residue" then labelGroup.translation = [3, H - 26]
        if sticker = "barcode"
            rrRect(labelGroup, "0xFBFAF5FF", 0, 0, 44, 22)
            x = 3
            for each bw in [1, 2, 1, 3, 1, 1, 2, 1, 3, 1, 2, 1, 1]
                if x + bw <= 42 then rrRect(labelGroup, "0x111111FF", x, 3, bw, 11)
                x = x + bw + 2
            end for
            spineLabel(labelGroup, d.catNo, "bold", 8, "0x201915FF", 0, 13, 44, 9)
        else if sticker = "number"
            rrRect(labelGroup, "0xEAD4A4FF", 1, 0, 42, 22)
            spineLabel(labelGroup, (100 + rrLongMod(rrKeyHash(mv.k), 900)).ToStr(), "italic", 16, "0x302418FF", 0, 0, 44, 22)
        else if sticker = "residue"
            rrRect(labelGroup, "0xE4C7A59A", 0, 3, 21, 9)
            rrRect(labelGroup, "0xEDDABB88", 3, 1, 11, 14)
        else if sticker = "repair"
            rrRect(labelGroup, "0xFCEAC545", 6, -6, 31, 21)
            rrRect(labelGroup, "0xFFFFFF88", 7, 13, 30, 1)
        else if sticker = "dot"
            spineLabel(labelGroup, "●", "spine", 19, d.dotColor, 24, 20, 18, 22)
        else if sticker = "staff"
            rrRect(labelGroup, "0xFFE796FF", 0, 0, 44, 37)
            spineLabel(labelGroup, "Staff", "italic", 15, "0x992C18FF", 0, 1, 44, 17)
            spineLabel(labelGroup, "Pick!", "italic", 15, "0x992C18FF", 0, 17, 44, 18)
        else if sticker = "new"
            rrRect(labelGroup, "0xFF7127FF", 0, 0, 44, 37)
            spineLabel(labelGroup, "NEW", "black", 14, "0x111111FF", 0, 2, 44, 17)
            spineLabel(labelGroup, "ARRIVAL", "black", 10, "0x111111FF", 0, 18, 44, 15)
        end if
    end if
    if mv.w
        seen = rrRect(t, "0x000000FF", 0, 0, W, H)
        seen.opacity = 0.16
    end if
    if m.pulled <> invalid
        if m.pulled[0] = s and m.pulled[1] = i
            t.translation = tapePos(shelf, i, true)
            t.appendChild(m.focusFrame)
        end if
    end if
    return t
end function

function tapePos(shelf as Object, i as Integer, up as Boolean) as Object
    d = design(shelf.list[i])
    x = shelf.xs[i]
    if d.lean then x = x + 4
    y = SPINE_FLOOR() - d.h
    if up then y = y - PULL()
    return [x, y]
end function

sub onLogo(e as Object)
    p = e.getRoSGNode()
    st = p.loadStatus
    if st = "ready"
        if p.bitmapWidth < 40 or p.bitmapHeight < 10 ' a tiny or blank picture doesn't count
            p.visible = false
            return
        end if
        lt = m.logoTitles[p.id]
        if lt = invalid then return
        if lt.ink then p.opacity = 0.86 else p.opacity = 1
        lt.title.visible = false
    else if st = "failed"
        p.visible = false
    end if
end sub

' The movie's title logo from Plex, see-through, small enough for a spine
function logoUrl(mv as Object) as String
    q = "width=128&height=40&format=png&url=" + rrEscape(mv.lg)
    return m.top.serverUri + "/photo/:/transcode?" + q + "&X-Plex-Token=" + rrEscape(m.top.token)
end function

' ---------------------------------------------------------------- focus

sub stopAnims()
    m.slideV.control = "stop"
    for each sh in m.shelves
        sh.slide.control = "stop"
    end for
end sub

' After a move: the shelves scroll, the focused tape slides up, the one before drops back, and the
' details below follow
sub refocus(animate as Boolean)
    if m.shelves.Count() = 0 then return
    shelf = m.shelves[m.cur]

    ' up and down: the stack scrolls a shelf at a time
    newTop = topFor(m.cur)
    if newTop <> m.topShelf
        m.topShelf = newTop
        target = [0, -newTop * SHELF_H()]
        if animate
            m.slideV.control = "stop"
            m.slideVI.keyValue = [m.stack.translation, target]
            m.slideV.control = "start"
        else
            m.stack.translation = target
        end if
    end if

    ' sideways: the row scrolls to keep the focused tape on screen; another row still sliding lands first
    off = scrollFor(shelf, shelf.off)
    if off <> shelf.off
        shelf.off = off
        target = [ROW_X() - off, 0]
        shelf.slide.control = "stop"
        if animate
            shelf.slideI.keyValue = [shelf.row.translation, target]
            shelf.slide.control = "start"
        else
            shelf.row.translation = target
        end if
    end if

    buildNear(true)
    m.later.control = "stop"
    m.later.control = "start"

    ' the focused tape comes up off the shelf; the one before goes back
    if m.pulled <> invalid
        ps = m.shelves[m.pulled[0]]
        old = ps.built[m.pulled[1].ToStr()]
        if old <> invalid then old.translation = tapePos(ps, m.pulled[1], false)
    end if
    node = shelf.built[shelf.focus.ToStr()]
    if node <> invalid
        node.translation = tapePos(shelf, shelf.focus, true)
        d = design(shelf.list[shelf.focus])
        placeFrame(d.h)
        if m.focusFrame.getParent() <> invalid then m.focusFrame.getParent().removeChild(m.focusFrame)
        node.appendChild(m.focusFrame)
    end if
    m.pulled = [m.cur, shelf.focus]

    ' the signs: the focused shelf's is lit, and says where you are along it
    for s = 0 to m.shelves.Count() - 1
        sh = m.shelves[s]
        n = sh.list.Count()
        if s = m.cur
            sh.signBg.color = m.c.accent
            sh.signText.color = m.c.bg
            sh.countText.text = (sh.focus + 1).ToStr() + " OF " + n.ToStr()
        else
            sh.signBg.color = "0x111111FF"
            sh.signText.color = m.c.accent
            if n = 1 then sh.countText.text = "1 TAPE" else sh.countText.text = n.ToStr() + " TAPES"
        end if
    end for

    showDetails(shelf.list[shelf.focus])
end sub

sub placeFrame(h as Integer)
    W = SPINE_W()
    t = 3
    b = m.focusFrameBars
    b[0].setFields({ translation: [-4, -4], width: W + 8, height: t })
    b[1].setFields({ translation: [-4, h + 4 - t], width: W + 8, height: t })
    b[2].setFields({ translation: [-4, -4], width: t, height: h + 8 })
    b[3].setFields({ translation: [W + 4 - t, -4], width: t, height: h + 8 })
end sub

sub showDetails(mv as Object)
    m.cassette.visible = true
    m.cassetteLabel.text = UCase(mv.t)
    m.cassetteLabel.font = font("italic", 13)
    m.vTitle.text = UCase(mv.t)
    parts = []
    if mv.y > 0 then parts.push(mv.y.ToStr())
    if mv.d > 0 then parts.push(UCase(rrRuntime(mv.d)))
    if mv.r <> "" then parts.push(UCase(mv.r))
    if mv.rt > 0 then parts.push("{tomato} " + mv.rt.ToStr() + "%")
    genres = []
    for each g in mv.g
        if genres.Count() < 2 then genres.push(UCase(g))
    end for
    parts.push(rrJoin(genres, ", "))
    if isNew(mv)
        parts.push("NEW ARRIVAL")
    else if mv.staff
        parts.push("STAFF PICK")
    end if
    if mv.w then parts.push("SEEN IT")
    m.vMeta.text = rrJoin(parts, " · ")
end sub

' ---------------------------------------------------------------- MainScene's calls

' "in": the Vault appears from under the cover; "out": the cover comes down, then faded says "out"
sub onFade()
    m.coverFade.control = "stop"
    if m.top.fade = "in"
        if m.pulled = invalid then refocus(false)
        m.coverFadeI.keyValue = [1.0, 0.0]
    else
        m.coverFadeI.keyValue = [m.cover.opacity, 1.0]
    end if
    m.cover.opacity = m.coverFadeI.keyValue[0]
    m.coverFade.control = "start"
end sub

sub onCoverFade()
    if m.coverFade.state <> "stopped" then return
    if m.top.fade = "out"
        ' Release poster and logo textures before loading the full-size cover.
        m.later.control = "stop"
        if m.focusFrame.getParent() <> invalid then m.focusFrame.getParent().removeChild(m.focusFrame)
        m.pulled = invalid
        m.logoTitles = {}
        for each sh in m.shelves
            sh.row.removeChildren(sh.row.getChildren(-1, 0))
            sh.built = {}
        end for
    end if
    m.top.faded = m.top.fade
end sub

function current(arg = invalid as Dynamic) as Dynamic
    if m.shelves.Count() = 0 then return invalid
    shelf = m.shelves[m.cur]
    if shelf.list.Count() = 0 then return invalid
    return shelf.list[shelf.focus]
end function

' The remote, while the Vault shows: "take" (OK or ▶‖ on a tape), "close" (Back), or "" (handled here)
function key(k as String) as String
    if k = "back" then return "close"
    if m.shelves.Count() = 0 then return ""
    if k = "OK" or k = "play" then return "take"
    shelf = m.shelves[m.cur]
    n = shelf.list.Count()
    if k = "up"
        if m.cur > 0 then m.cur = m.cur - 1 else return ""
    else if k = "down"
        if m.cur < m.shelves.Count() - 1 then m.cur = m.cur + 1 else return ""
    else if k = "left"
        if shelf.focus > 0 then shelf.focus = shelf.focus - 1 else return ""
    else if k = "right"
        if shelf.focus < n - 1 then shelf.focus = shelf.focus + 1 else return ""
    else if k = "rewind" or k = "replay"
        if shelf.focus = 0 then return ""
        shelf.focus = shelf.focus - 10
        if shelf.focus < 0 then shelf.focus = 0
    else if k = "fastforward"
        if shelf.focus = n - 1 then return ""
        shelf.focus = shelf.focus + 10
        if shelf.focus > n - 1 then shelf.focus = n - 1
    else
        return ""
    end if
    refocus(true)
    return ""
end function
