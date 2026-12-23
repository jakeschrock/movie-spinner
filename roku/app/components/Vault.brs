' The Vault (see Vault.xml). VaultLogic.brs decides which tapes are on which shelf, in what order; this draws
' them and follows the remote. Each spine is drawn from the movie's own seed: the same sleeve colors and studio
' as its VHS box, and the phone's spine accent color, layouts and store stickers.
' Only the tapes on and near the screen are built (a shelf can hold hundreds), a few dozen at a time.

sub init()
    m.ink = "0x080F24FF"
    m.paper = "0xFFF6DDFF"
    m.muted = "0xB7C8EDFF"
    m.yellow = "0xFFDE53FF"
    m.mint = "0x75EDDBFF"
    for each id in ["night", "tally", "mode", "shelvesView", "preview", "badge", "facts", "score", "vTitle", "vStory", "vStory2", "stack", "pulls",
        "wallView", "wallShelf", "wallPlace", "covers", "wallFrame", "wallTitle", "wallMeta",
        "finderView", "findFocus", "findRows", "findClear", "findCount", "findShortest", "findList", "findNone",
        "empty", "foot", "slideV", "slideVI", "later", "cover", "coverFade", "coverFadeI"]
        m[id] = m.top.findNode(id)
    end for
    m.px = rrPixel()
    m.sz = shelfSizes(m.px)
    m.big = pulledSizes(m.px)
    m.low = footSizes(m.px)
    m.fonts = {}
    m.designs = {}
    m.logoTitles = {} ' a logo's id -> its typed title (hidden once the logo is in) and whether it's printed in black
    m.total = 0
    m.full = []      ' every shelf with every tape, before filtering
    m.decades = []
    m.filters = vaultDefaults(m.top.view) ' kept until the app closes; only the view is remembered after
    m.shelves = []   ' what's showing
    m.places = {}    ' shelf name -> the tape it was left on
    m.places.SetModeCaseSensitive()
    m.cur = 0
    m.topShelf = 0
    m.sig = ""
    m.finding = false
    m.footSig = ""
    m.now = CreateObject("roDateTime").AsSeconds()
    m.later.observeField("fire", "onLater")
    m.coverFade.observeField("state", "onCoverFade")

    write(m.top.findNode("heading"), "osd", 73, 156, 57)
    write(m.tally, "vt", 30, 705, 76)
    write(m.mode, "vt", 36, 1024, 76)
    m.empty.font = font("text", 38)
    initShelvesView()
    initWall()
    initFinder()
    onView()
end sub

' A label's font and place, by where its capital letters start (Roku places the top of the line, above them)
sub write(l as Object, kind as String, size as Integer, x as Float, inkY as Float)
    l.font = font(kind, size)
    l.translation = [x, inkY - rrCapTop(kind, size)]
end sub

function wordsAt(parent as Object, text as String, kind as String, size as Integer, color as String, x as Float, inkY as Float) as Object
    l = parent.createChild("Label")
    l.text = text
    l.color = color
    write(l, kind, size, x, inkY)
    return l
end function

' ---------------------------------------------------------------- sizes

' The shelves' measurements. On a TV that draws at 1280 x 720 everything lands on multiples of 1.5, its
' whole pixels, so the spines sit a hair differently from the 1080 design.
' x, y: the first spine in its bay; w, h: a spine; pitch: from one spine to the next; edge: the focus outline;
' shelf: from one shelf to the next; clipX, clipW: the 21 slots
function shelfSizes(px as Float) as Object
    if px > 1 then return { x: 12, y: 87, w: 45, h: 252, k: 1.0, pitch: 51, edge: 9, shelf: 384, clipX: 12, clipW: 1068 }
    return { x: 20, y: 87, w: 46, h: 251, k: 1.0, pitch: 50, edge: 8, shelf: 385, clipX: 18, clipW: 1052 }
end function

' The tape in your hand. Its foot stays the size it is on the shelf, and its top is twice as wide, because it
' has tipped that much nearer to you. w, h: the size its spine is drawn, flat, before it's tilted (about what its
' title comes out at). face: how high it stands once tilted. lid: how much of its top edge shows.
' Pictures of these sizes are made by tv_skins() in roku/tools/sleeves.py.
function pulledSizes(px as Float) as Object
    if px > 1 then return { w: 66, h: 369, k: 66 / 45, foot: 45, top: 90, face: 351, lid: 45 }
    return { w: 68, h: 371, k: 68 / 46, foot: 46, top: 92, face: 352, lid: 46 }
end function

' The part below the title is drawn on its own, about the size it comes out at: thin lines drawn big and then
' squeezed that small would break up.
function footSizes(px as Float) as Object
    if px > 1 then return { w: 51, h: 219, k: 51 / 45 }
    return { w: 52, h: 218, k: 52 / 46 }
end function

function BAY_W() as Integer
    return 1086
end function

' ---------------------------------------------------------------- the library

sub onMovies()
    movies = m.top.movies
    if movies = invalid then movies = []
    parts = []
    for each mv in movies
        flags = ""
        if mv.w then flags = "w"
        if mv.staff then flags = flags + "s"
        nums = mv.y.ToStr() + "," + mv.d.ToStr() + "," + mv.rt.ToStr() + "," + mv.a.ToStr()
        parts.push([mv.k, mv.t, mv.st, flags, nums, mv.r, mv.lg, mv.th, rrJoin(mv.g, ","), mv.s].Join(":"))
    end for
    sig = parts.Join("|")
    if sig = m.sig then return
    m.sig = sig
    m.now = CreateObject("roDateTime").AsSeconds()
    m.total = movies.Count()
    m.full = vaultShelves(movies)
    m.decades = vaultDecades(movies)
    vaultFixFilters(m.filters, m.full, m.decades)
    fill(true)
    if m.finding
        vaultFixFilters(m.draft, m.full, m.decades)
        showFinder()
    end if
end sub

' Puts the tapes that pass the filters on the shelves, staying on the same tape. If it's gone: near where it
' was (stay), or the first match.
sub fill(stay as Boolean)
    keepK = ""
    keepShelf = ""
    keepAt = 0
    if m.shelves.Count() > 0
        mv = current()
        if mv <> invalid then keepK = mv.k
        keepShelf = m.shelves[m.cur].name
        keepAt = m.shelves[m.cur].focus
        for each sh in m.shelves
            m.places[sh.name] = sh.list[sh.focus].k
        end for
    end if

    clearShelves()
    m.shelves = []
    m.cur = 0
    m.topShelf = 0
    for each sh in vaultApply(m.full, m.filters).shelves
        shelf = { name: sh.name, list: sh.list, focus: 0, first: 0, built: {}, node: invalid }
        was = m.places[sh.name]
        if was <> invalid
            for i = 0 to sh.list.Count() - 1
                if sh.list[i].k = was
                    shelf.focus = i
                    exit for
                end if
            end for
        end if
        m.shelves.push(shelf)
    end for
    at = vaultFind(m.shelves, keepK)
    if at <> invalid
        m.cur = at[0]
        m.shelves[at[0]].focus = at[1]
    else if stay and keepK <> ""
        for s = 0 to m.shelves.Count() - 1
            if m.shelves[s].name = keepShelf
                m.cur = s
                if keepAt > m.shelves[s].list.Count() - 1 then keepAt = m.shelves[s].list.Count() - 1
                m.shelves[s].focus = keepAt
            end if
        end for
    else if m.shelves.Count() > 0 and keepK <> ""
        m.shelves[0].focus = 0
    end if
    show()
end sub

function showing() as Integer ' how many tapes pass the filters
    n = 0
    for each sh in m.shelves
        n = n + sh.list.Count()
    end for
    return n
end function

function tapesText(n as Integer) as String
    if n = 1 then return "1 TAPE"
    return n.ToStr() + " TAPES"
end function

' ---------------------------------------------------------------- which screen

' The view the TV remembers, or the one Finder just chose
sub onView()
    if m.top.view <> "wall" and m.top.view <> "shelves"
        m.top.view = "shelves"
        return
    end if
    if m.filters.view = m.top.view then return
    m.filters.view = m.top.view
    show()
end sub

' Draws the screen that's up, and lets go of the others' pictures
sub show()
    wall = m.filters.view = "wall"
    any = m.shelves.Count() > 0
    m.finderView.visible = m.finding
    m.shelvesView.visible = any and not wall and not m.finding
    m.wallView.visible = any and wall and not m.finding
    m.empty.visible = not any and not m.finding
    if m.total = 0 then m.empty.text = "NO TAPES ON THE SHELVES YET" else m.empty.text = "No matches. Try a longer runtime or clear filters."
    if vaultFiltered(m.filters) then m.tally.text = showing().ToStr() + " OF " + m.total.ToStr() else m.tally.text = tapesText(m.total)

    if not m.wallView.visible then clearWall()
    if not m.shelvesView.visible then clearShelvesView()
    if not m.finding then clearFinder()
    if m.finding
        m.mode.text = "FIND & FILTER"
        return
    end if
    if wall then m.mode.text = "COVER WALL" else m.mode.text = "SHELVES"
    if not any
        hints = [[1585, "BACK", "Setup"]]
        if m.total > 0 then hints = [[1364, "✱", "Find"], hints[0]]
        drawFoot(hints)
    else if wall
        drawFoot([[96, "◀ ▶", "Browse"], [412, "▲ ▼", "Shelves"], [739, "OK", "Take out"], [1090, "✱", "Find, filter & views"], [1514, "BACK", "Setup"]])
    else
        drawFoot([[96, "◀ ▶", "Browse"], [406, "▲ ▼", "Shelves"], [720, "◀◀ ▶▶", "Jump 10"], [1055, "OK", "Take out"], [1364, "✱", "Find"], [1585, "BACK", "Setup"]])
    end if
    refocus(false)
end sub

' The remote's keys along the bottom: [x, key, what it does, dim]
sub drawFoot(items as Object)
    sig = FormatJson(items)
    if sig = m.footSig then return
    m.footSig = sig
    m.foot.removeChildren(m.foot.getChildren(-1, 0))
    for each it in items
        g = m.foot.createChild("Group")
        w = Len(it[1]) * 20 + 23
        if w < 52 then w = 52
        rrRect(g, m.paper, it[0], 963, w, 48)
        ' the arrows and the star are in the VCR's font
        kind = "vt"
        size = 46
        if Len(it[1]) > 3 then size = 40
        if it[1] = "OK" or it[1] = "BACK"
            kind = "black"
            size = 28
        end if
        l = wordsAt(g, it[1], kind, size, m.ink, it[0], 987 - rrFontMetrics(kind).capH * size / 2)
        l.width = w
        l.horizAlign = "center"
        wordsAt(g, it[2], "bold", 30, m.paper, it[0] + w + 14, 976)
        if it.Count() > 3 then g.opacity = 0.4
    end for
end sub

' ---------------------------------------------------------------- Shelves

sub initShelvesView()
    write(m.badge, "vt", 33, 405, 191)
    m.factLines = []
    for i = 0 to 4
        l = wordsAt(m.facts, "", "bold", 36, m.paper, 405, 267 + i * 65)
        m.factLines.push(l)
    end for
    write(m.vStory, "text", 32, 96, 804)
    write(m.vStory2, "text", 32, 96, 850)
    initPulls()
end sub

' A thick yellow outline just outside a w x h box
sub outline(g as Object, w as Integer, h as Integer, t as Integer)
    rrRect(g, m.yellow, -t, -t, w + 2 * t, t)
    rrRect(g, m.yellow, -t, h, w + 2 * t, t)
    rrRect(g, m.yellow, -t, 0, t, h)
    rrRect(g, m.yellow, w, 0, t, h)
end sub

' A shelf's fixed parts: the dark bay, its sign, how many tapes, and the board; its tapes come later
sub buildShelf(shelf as Object, s as Integer)
    g = m.stack.createChild("Group")
    g.translation = [0, s * m.sz.shelf]
    shelf.node = g
    rrCrisp(g, m.px, "0x060B1BFF", 0, 0, BAY_W(), 353)
    rrCrisp(g, m.px, "0x58668AFF", 0, 340, BAY_W(), 13)
    rrCrisp(g, m.px, "0xABB2C6FF", 0, 340, BAY_W(), 3)

    sign = g.createChild("Group")
    sign.id = "vsign" + s.ToStr()
    count = g.createChild("Group")
    count.id = "vcount" + s.ToStr()
    shelf.signBg = rrRect(sign, "0x394E84FF", 0, 0, 215, 48)
    name = UCase(shelf.name)
    size = 34
    if Len(name) * 0.4 * size > 201 then size = Int(201 / (Len(name) * 0.4))
    if size < 18 then size = 18
    shelf.signText = wordsAt(sign, name, "vt", size, m.paper, 7, 24 - 0.28 * size)
    shelf.signText.width = 201
    shelf.signText.horizAlign = "center"
    shelf.countText = wordsAt(count, "", "vt", 28, m.muted, 668, 16)
    shelf.countText.width = 400
    shelf.countText.horizAlign = "right"
    ' they step aside when the tape in your hand would cover them
    shelf.asides = [sign, count]
    shelf.asideAt = [0, 0]
    shelf.aside = g.createChild("Animation")
    shelf.aside.setFields({ duration: 0.18, easeFunction: "outCubic" })
    shelf.asideI = []
    for each node in shelf.asides
        si = shelf.aside.createChild("Vector2DFieldInterpolator")
        si.setFields({ key: [0.0, 1.0], keyValue: [[0, 0], [0, 0]], fieldToInterp: node.id + ".translation" })
        shelf.asideI.push(si)
    end for

    ' the tapes, scrolled sideways and cut off just outside the 21 slots
    shelf.first = vaultFirstSlot(shelf.focus, shelf.list.Count())
    window = g.createChild("Group")
    window.clippingRect = [m.sz.clipX, 0, m.sz.clipW, 354]
    shelf.tapes = window.createChild("Group")
    shelf.tapes.id = "vrow" + s.ToStr()
    shelf.tapes.translation = [-shelf.first * m.sz.pitch, 0]
    shelf.slide = g.createChild("Animation")
    shelf.slide.setFields({ duration: 0.18, easeFunction: "outCubic" })
    shelf.slideI = shelf.slide.createChild("Vector2DFieldInterpolator")
    shelf.slideI.setFields({ key: [0.0, 1.0], keyValue: [[0, 0], [0, 0]], fieldToInterp: shelf.tapes.id + ".translation" })
end sub

' Which shelf shows at the top: the focused one, or the one above it when it's the last
function topFor(cur as Integer) as Integer
    t = cur
    last = m.shelves.Count() - 2
    if last < 0 then last = 0
    if t > last then t = last
    return t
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
            if shelf.node = invalid then buildShelf(shelf, s)
            lo = shelf.first - 3
            hi = shelf.first + VAULT_SLOTS() + 2
            for i = lo to hi
                if i >= 0 and i < shelf.list.Count()
                    if not shelf.built.DoesExist(i.ToStr()) then shelf.built[i.ToStr()] = buildTape(shelf, s, i)
                end if
            end for
            ' far off to either side
            for each k in shelf.built.Keys()
                i = k.ToInt()
                if i < lo - 12 or i > hi + 12 then dropTape(shelf, s, k)
            end for
        else if shelf.built.Count() > 0
            for each k in shelf.built.Keys()
                dropTape(shelf, s, k)
            end for
        end if
    end for
end sub

sub dropTape(shelf as Object, s as Integer, k as String)
    node = shelf.built[k]
    shelf.built.Delete(k)
    m.logoTitles.Delete("lg" + node.id)
    node.getParent().removeChild(node)
end sub

' Everything off the shelves, with its pictures
sub clearShelves()
    m.slideV.control = "stop"
    m.later.control = "stop"
    putBack(m.pull[0])
    putBack(m.pull[1])
    m.logoTitles = {}
    for each sh in m.shelves
        if sh.node <> invalid
            sh.slide.control = "stop"
            sh.aside.control = "stop"
        end if
        sh.node = invalid
        sh.built = {}
    end for
    m.stack.removeChildren(m.stack.getChildren(-1, 0))
end sub

sub clearShelvesView()
    clearShelves()
    m.preview.tape = {}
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
        layout: layout, spare: rr() ' (a draw kept so the ones after it match)
        barRot: rr() * 12 - 6
        dotColor: rrColor(dots[Int(rr() * 4)])
        wear: rrSleeveStyle(h)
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

' A tape on the shelf: its spine, over a hard shadow
function buildTape(shelf as Object, s as Integer, i as Integer) as Object
    mv = shelf.list[i]
    t = shelf.tapes.createChild("Group")
    t.id = "vt" + s.ToStr() + "_" + i.ToStr()
    t.translation = tapeAt(i)
    rrCrisp(t, m.px, "0x040818FF", 5, 8, m.sz.w, m.sz.h)
    drawSpine(t, mv, "shelf", spineArt(mv))
    return t
end function

' Where the title starts and ends on the 50 x 273 design, between the mark and the foot
function spineRoom(mv as Object, d as Object) as Object
    top = 60
    if d.layout = "rule" then top = 64
    if d.layout = "stripes" then top = 66
    bottom = 273 - 72
    if mv.th <> "" and m.top.serverUri <> "" then bottom = bottom - 40
    return { top: top, bottom: bottom, span: spotY(bottom) - spotY(top) }
end function

' Its poster strip and title logo from Plex, at the size spines are being drawn ("" for none)
function spineArt(mv as Object) as Object
    out = { poster: "", logo: "" }
    if m.top.serverUri = "" then return out
    if mv.th <> "" then out.poster = photoUrl(mv.th, spot(47) - spot(3), spotY(204) - spotY(167), "minSize=1&")
    if mv.lg <> "" then out.logo = photoUrl(mv.lg, spineRoom(mv, design(mv)).span - 2 * spot(5), spot(44) - spot(6), "format=png&")
    return out
end function

' A spine: a matte cardboard sleeve, seen edge-on. It's designed at 50 x 273; spot() and spotY() bring each
' measurement to this TV's size, and every printed line lands on whole pixels.
' part: only what's in its "top" (down to the title) or its "foot"; both, if it isn't given.
' Returns where its pictures go, for sharpen().
function drawSpine(t as Object, mv as Object, skinName as String, uris as Object, part = "" as String) as Object
    d = design(mv)
    W = 50
    H = 273
    rrRect(t, d.sleeve, 0, 0, m.sz.w, m.sz.h)

    ' the studio's mark at the top, and the layout's printing around the title
    at = spineRoom(mv, d)
    top = at.top
    bottom = at.bottom
    art = invalid
    if uris.poster <> "" and part <> "top"
        art = t.createChild("Group")
        art.translation = [spot(3), spotY(H - 106)]
        p = art.createChild("Poster")
        p.setFields({ width: spot(W - 3) - spot(3), height: spotY(H - 69) - spotY(H - 106), loadDisplayMode: "scaleToZoom" })
        p.uri = uris.poster
    end if
    if d.layout = "band"
        if part <> "foot"
            printed(t, d.accent, 0, 0, W, 52)
            spineLabel(t, d.mark, "spine", 28, d.bandInk, 0, 4, W, 44)
        end if
    else
        if part <> "foot" then spineLabel(t, d.mark, "spine", 28, d.ink, 0, 4, W, 44)
        if d.layout = "rule"
            for each y in [50, 56, bottom - 2, bottom + 3]
                printed(t, d.accent, 0, y, W, 3)
            end for
        else if d.layout = "stripes"
            for each y in [49, 54, 59, bottom - 7, bottom - 2, bottom + 3]
                printed(t, d.accent, 0, y, W, 2)
            end for
        else if d.layout = "frame"
            printedFrame(t, d.accent, d.sleeve, 4, top - 3, W - 8, bottom - top + 6, 2)
        end if
    end if

    ' the title (or its logo from Plex), reading up the spine
    tg = invalid
    title = invalid
    if part <> "foot"
        tg = t.createChild("Group")
        tg.translation = [0, spotY(bottom)]
        tg.rotation = 1.5708
        title = spineTitle(tg, mv.t, d, at.span)
        if uris.logo <> "" then spineLogo(tg, "lg" + t.id, uris.logo, at.span, d, [title])
    end if

    ' the foot: rating, VHS, catalog number
    if part <> "top"
        rating = spineRating(mv.r)
        rw = Len(rating) * 9 + 10
        if rw > W - 4 then rw = W - 4
        printedFrame(t, d.ink, d.sleeve, (W - rw) / 2, H - 67, rw, 21, 1)
        spineLabel(t, rating, "bold", 14, d.ink, 0, H - 67 + 2 * (m.px - 1), W, 21)
        v = t.createChild("Poster")
        v.setFields({ uri: "pkg:/images/vhs_logo.png", translation: [spot(5), spotY(H - 42)], width: spot(W - 5) - spot(5), height: spotY(H - 25) - spotY(H - 42), blendColor: d.ink })
        cat = spineLabel(t, d.catNo, "text", 12, d.ink, 0, H - 23, W, 15)
        cat.opacity = 0.8
    end if

    ' shelf light and the cardboard's wear, sized for this TV
    res = "1080"
    if m.px > 1 then res = "720"
    skin = t.createChild("Poster")
    skin.setFields({ uri: "pkg:/images/" + skinName + "-" + d.wear.ToStr() + "-" + res + ".png", width: m.sz.w, height: m.sz.h })

    ' One label per spine. Watchlist and arrival labels take precedence.
    sticker = rrSticker(rrKeyHash(mv.k), isNew(mv), mv.staff)
    where = "top"
    if sticker = "barcode" or sticker = "number" or sticker = "residue" then where = "foot"
    if sticker <> "" and (part = "" or part = where) then stick(t, sticker, mv, d)
    if mv.w
        rrRect(t, "0x00000029", 0, 0, m.sz.w, m.sz.h)
    end if
    return { art: art, tg: tg, title: title, span: at.span }
end function

' A title logo, which takes the place of what's under it once it's in
sub spineLogo(tg as Object, id as String, uri as String, span as Float, d as Object, under as Object)
    p = tg.createChild("Poster")
    p.setFields({ translation: [spot(5), spot(6)], width: span - 2 * spot(5), height: spot(44) - spot(6), loadDisplayMode: "scaleToFit", opacity: 0 })
    ' logos are made for dark backgrounds, so on a light sleeve they're printed in black, as on the phone
    p.id = id
    if d.light then p.blendColor = "0x000000FF"
    m.logoTitles[id] = { on: tg.getParent().id, under: under, ink: d.light, at: p.translation, w: p.width, h: p.height }
    p.observeField("loadStatus", "onLogo")
    p.uri = uri
end sub

' From the 50 x 273 design to this TV's spine, on a whole pixel: across, and down
function spot(x as Float) as Float
    return rrSnap(x * m.sz.w / 50, m.px)
end function

function spotY(y as Float) as Float
    return rrSnap(y * m.sz.h / 273, m.px)
end function

sub printed(parent as Object, color as String, x as Float, y as Float, w as Float, h as Float)
    kx = m.sz.w / 50
    ky = m.sz.h / 273
    ' a rule keeps the same thickness wherever it falls
    rrRect(parent, color, spot(x), spotY(y), rrAtLeast(rrSnap(w * kx, m.px), m.px), rrAtLeast(rrSnap(h * ky, m.px), m.px))
end sub

function rrAtLeast(v as Float, least as Float) as Float
    if v < least then return least
    return v
end function

' An outline with the sleeve showing inside it, the same thickness on all four sides
sub printedFrame(parent as Object, color as String, inside as String, x as Float, y as Float, w as Float, h as Float, line as Float)
    x0 = spot(x)
    y0 = spotY(y)
    w = spot(x + w) - x0
    h = spotY(y + h) - y0
    line = rrAtLeast(rrSnap(line, m.px), m.px)
    rrRect(parent, color, x0, y0, w, h)
    rrRect(parent, inside, x0 + line, y0 + line, w - 2 * line, h - 2 * line)
end sub

function spineLabel(parent as Object, text as String, kind as String, size as Integer, color as String, x as Float, y as Float, w as Float, h as Float) as Object
    k = m.sz.w / 50
    ky = m.sz.h / 273
    l = parent.createChild("Label")
    l.setFields({ font: font(kind, Int(size * k + 0.5)), text: text, color: color, translation: [x * k, y * ky], width: w * k, height: h * ky, horizAlign: "center", vertAlign: "center" })
    return l
end function

' The typed title. A little too long, it's squeezed; much too long, it goes on two lines of smaller letters
' (letters squeezed to half their width can't be read on a TV).
function spineTitle(tg as Object, text as String, d as Object, span as Float) as Object
    if d.upper then text = UCase(text)
    pad = 5 * m.sz.k
    room = span - 2 * pad
    size = Int(d.size * 0.92 * m.sz.k)
    l = tg.createChild("Label")
    l.setFields({ font: font(d.font, size), text: text, color: d.ink })
    tw = l.localBoundingRect().width
    if tw * 0.8 <= room
        sc = 1.0
        if tw > room and m.sz.k > 1
            ' in your hand there's room for real, smaller letters, sharper than squeezed ones
            l.font = font(d.font, Int(size * room / tw))
            tw = l.localBoundingRect().width
        end if
        if tw > room then sc = room / tw
        l.setFields({ width: tw + 2, height: m.sz.w, vertAlign: "center", scale: [sc, 1], translation: [pad + (room - tw * sc) / 2, 0] })
        return l
    end if
    tg.removeChild(l)
    g = tg.createChild("Group")
    fm = rrFontMetrics(d.font)
    lines = twoLines(text)
    labels = []
    widest = 1.0
    for each words in lines
        l = g.createChild("Label")
        l.setFields({ font: font(d.font, size), text: words, color: d.ink })
        labels.push(l)
        if l.localBoundingRect().width > widest then widest = l.localBoundingRect().width
    end for
    small = Int(size * room / widest)
    most = Int(0.34 * m.sz.w / fm.capH)
    if small > most then small = most
    if small < 12 then small = 12
    for i = 0 to labels.Count() - 1
        l = labels[i]
        l.font = font(d.font, small)
        tw = l.localBoundingRect().width
        if tw > room
            l.width = room
            tw = room
        end if
        middle = m.sz.w / 2 + (i - (labels.Count() - 1) / 2) * 0.46 * m.sz.w
        l.translation = [rrSnap(pad + (room - tw) / 2, m.px), rrSnap(middle - fm.capMid * small, m.px)]
    end for
    return g
end function

' A store sticker, a little crooked (straight at 720, where a tilted edge turns into steps)
sub stick(t as Object, sticker as String, mv as Object, d as Object)
    g = t.createChild("Group")
    low = sticker = "barcode" or sticker = "number" or sticker = "residue"
    if low then g.translation = [spot(3), spotY(247)] else g.translation = [spot(3), spotY(7)]
    if m.px = 1 then g.setFields({ rotation: d.barRot * 0.01745, scaleRotateCenter: [20 * m.sz.k, 16 * m.sz.k] })
    if sticker = "barcode"
        printed(g, "0xFBFAF5FF", 0, 0, 44, 22)
        x = rrSnap(3, m.px)
        ' at 720 the number would be a smudge, so the bars take its place
        tall = spotY(11)
        if m.px > 1 then tall = spotY(16)
        for each bw in [1, 2, 1, 3, 1, 1, 2, 1, 3, 1, 2, 1, 1]
            bar = rrSnap(bw * m.px * m.sz.k, m.px)
            if x + bar <= spot(42) then rrRect(g, "0x111111FF", x, rrSnap(3, m.px), bar, tall)
            x = x + bar + rrSnap(2 * m.px * m.sz.k, m.px)
        end for
        if m.px = 1 then spineLabel(g, d.catNo, "bold", 9, "0x201915FF", 0, 13, 44, 9)
    else if sticker = "number"
        printed(g, "0xEAD4A4FF", 1, 0, 42, 22)
        spineLabel(g, (100 + rrLongMod(rrKeyHash(mv.k), 900)).ToStr(), "italic", 16, "0x302418FF", 0, 0, 44, 22)
    else if sticker = "residue"
        printed(g, "0xE4C7A59A", 0, 3, 21, 9)
        printed(g, "0xEDDABB88", 3, 1, 11, 14)
    else if sticker = "repair"
        printed(g, "0xFCEAC545", 6, -6, 31, 21)
        printed(g, "0xFFFFFF88", 7, 13, 30, 1)
    else if sticker = "dot"
        spineLabel(g, "●", "spine", 19, d.dotColor, 24, 20, 18, 22)
    else if sticker = "staff"
        printed(g, "0xFFE796FF", 0, 0, 44, 37)
        spineLabel(g, "Staff", "italic", 15, "0x992C18FF", 0, 1, 44, 17)
        spineLabel(g, "Pick!", "italic", 15, "0x992C18FF", 0, 17, 44, 18)
    else if sticker = "new"
        printed(g, "0xFF7127FF", 0, 0, 44, 37)
        spineLabel(g, "NEW", "black", 15, "0x111111FF", 0, 2, 44, 18)
        spineLabel(g, "ARRIVAL", "black", 10, "0x111111FF", 0, 19, 44, 15)
    end if
end sub

' A picture from Plex, shrunk by the server to exactly the pixels it covers on this TV
function photoUrl(path as String, w as Float, h as Float, how as String) as String
    q = "width=" + Int(w / m.px + 0.5).ToStr() + "&height=" + Int(h / m.px + 0.5).ToStr() + "&" + how
    return m.top.serverUri + "/photo/:/transcode?" + q + "url=" + rrEscape(path) + "&X-Plex-Token=" + rrEscape(m.top.token)
end function

function tapeAt(i as Integer) as Object
    return [m.sz.x + i * m.sz.pitch, m.sz.y]
end function

sub onLogo(e as Object)
    p = e.getRoSGNode()
    st = p.loadStatus
    if st = "ready"
        if p.bitmapWidth < 20 or p.bitmapHeight < 5 ' a tiny or blank picture doesn't count
            p.visible = false
            return
        end if
        lt = m.logoTitles[p.id]
        if lt = invalid then return
        ' a very wide logo would be a sliver on a spine: the typed title, on two lines, is easier to read
        if p.bitmapWidth > 6 * p.bitmapHeight
            p.visible = false
            return
        end if
        ' its exact size, in the middle of the space
        fit = lt.w / p.bitmapWidth
        if lt.h / p.bitmapHeight < fit then fit = lt.h / p.bitmapHeight
        w = rrSnap(p.bitmapWidth * fit, m.px)
        h = rrSnap(p.bitmapHeight * fit, m.px)
        p.setFields({ width: w, height: h, translation: [rrSnap(lt.at[0] + (lt.w - w) / 2, m.px), rrSnap(lt.at[1] + (lt.h - h) / 2, m.px)] })
        if lt.ink then p.opacity = 0.86 else p.opacity = 1
        for each u in lt.under
            u.visible = false
        end for
        for each pl in m.pull
            if pl.spine.id = lt.on then copyAgain(pl, pl.title)
        end for
    else if st = "failed"
        p.visible = false
    end if
end sub

' ---------------------------------------------------------------- focus

' After a move: the title and details change at once, and whatever is still sliding goes on from where it is.
' The pictures wait until the remote settles (onLater).
sub refocus(animate as Boolean)
    if m.shelves.Count() = 0 or m.finding then return
    if m.filters.view = "wall" then moveWall(animate) else moveShelves(animate)
    m.later.control = "stop"
    m.later.control = "start"
end sub

sub onLater()
    if m.finding
        finderArt()
    else if m.wallView.visible
        for each c in m.wall
            askArt(c.node, c.mv, 342)
        end for
    else if m.shelvesView.visible
        askArt(m.preview, current(), 275)
        sharpen(m.pull[m.held])
        buildNear(false)
    end if
end sub

' A flat sleeve gets its movie now and its poster later
sub dress(sleeve as Object, mv as Dynamic)
    if mv = invalid
        sleeve.tape = {}
        return
    end if
    d = design(mv)
    sleeve.tape = { k: mv.k, t: mv.t, sleeve: d.sleeve, ink: d.ink, accent: d.accent, catNo: d.catNo, wear: d.wear }
end sub

sub askArt(sleeve as Object, mv as Dynamic, w as Integer)
    if mv = invalid then return
    if mv.th = "" or m.top.serverUri = ""
        sleeve.artUri = ""
        return
    end if
    sleeve.artUri = photoUrl(mv.th, w, w * 1.5, "minSize=1&")
end sub

sub moveShelves(animate as Boolean)
    shelf = m.shelves[m.cur]

    ' up and down: the stack scrolls a shelf at a time
    newTop = topFor(m.cur)
    scrolled = newTop <> m.topShelf
    target = [738, 177 - newTop * m.sz.shelf]
    if newTop <> m.topShelf and animate
        m.slideV.control = "stop"
        m.slideVI.keyValue = [m.stack.translation, target]
        m.slideV.control = "start"
    else if not animate
        m.slideV.control = "stop"
        m.stack.translation = target
    end if
    m.topShelf = newTop

    ' sideways: the row scrolls to keep the focused tape in the tenth slot
    first = vaultFirstSlot(shelf.focus, shelf.list.Count())
    if shelf.node <> invalid and first <> shelf.first
        target = [-first * m.sz.pitch, 0]
        shelf.slide.control = "stop"
        if animate
            shelf.slideI.keyValue = [shelf.tapes.translation, target]
            shelf.slide.control = "start"
        else
            shelf.tapes.translation = target
        end if
    end if
    shelf.first = first
    buildNear(true)

    ' the tape before goes back in its slot, and the focused one comes out
    was = m.pull[m.held]
    putBack(m.pull[1 - m.held])
    if animate and not scrolled then slideBack(was) else putBack(was)
    m.held = 1 - m.held
    pullOut(m.pull[m.held], shelf, animate)
    stepAside(shelf, animate)

    ' the signs: the focused shelf's is lit, and says where you are along it
    for s = 0 to m.shelves.Count() - 1
        sh = m.shelves[s]
        if sh.node <> invalid
            n = sh.list.Count()
            if s = m.cur
                sh.signBg.color = m.yellow
                sh.signText.color = m.ink
                sh.countText.text = (sh.focus + 1).ToStr() + " / " + n.ToStr()
            else
                sh.signBg.color = "0x394E84FF"
                sh.signText.color = m.paper
                sh.countText.text = tapesText(n)
            end if
        end if
    end for
    showDetails(shelf.list[shelf.focus])
end sub

' ---------------------------------------------------------------- the tape in your hand
' The focused tape is pulled off the shelf and leaned toward you: drawn again half as big again, wider at the
' top than the foot, its top edge in view, with a soft shadow behind. There are two of these, so one can slide
' back in while the next comes out. They're over the shelves, not in them, so nothing cuts them off. At rest
' they're never scaled, so the lettering is as sharp as the TV can make it.

' The focused tape tips out from standing upright in its slot, as if a finger pulled its top toward you: its foot
' stays put and stays the same size, while the nearer a part is to its top, the closer it comes and the bigger
' it gets. The TV can't tilt a picture in depth, so the spine is drawn flat once, out of sight, and shown in
' slices, each a little wider than the one below. There are two of these, so one can stand back up while the
' next tips out. They're over the shelves, not in them, so nothing cuts them off.
'   node:   the middle of its foot on the shelf, which slides along with the row
'   spine:  the flat drawing, out of sight; copies says which slices have a copy of each of its parts
'   bars:   the yellow outline while its sides swing out; frame is the same outline, smoother, at rest
'   moves:  every field that changes as it tips, with its values from upright (first) to tilted (last)
sub initPulls()
    m.pull = []
    m.held = 0
    m.pullCount = 0
    res = "1080"
    if m.px > 1 then res = "720"
    b = m.big
    e = m.sz.edge

    ' where the slices are cut, from foot (0) to top (1): between the number, VHS, rating and poster, then finely
    ' along the title and the mark
    m.cuts = [0, 0.0913, 0.161, 0.2534, 0.39]
    for i = 1 to 9
        m.cuts.push(0.39 + 0.39 * i / 9)
    end for
    m.cuts.append([0.82, 0.856, 0.892, 0.928, 0.964, 1])
    slices = m.cuts.Count() - 1
    steps = []
    for i = 0 to 5
        steps.push(tilted(i / 5))
    end for

    for i = 0 to 1
        n = i.ToStr()
        g = m.pulls.createChild("Group")
        g.id = "pull" + n
        g.visible = false
        pl = { node: g, moves: [], slices: [], copies: {}, shelf: invalid, tape: "", going: false, spots: invalid, title: invalid, mv: invalid }

        pl.shade = g.createChild("Poster")
        pl.shade.setFields({ id: "pullShade" + n, uri: "pkg:/images/pull-shade.png", translation: [-b.top / 2 - 40, -b.face - 40], width: b.top + 120, height: b.face + 110, scaleRotateCenter: [b.top / 2 + 40, b.face + 40] })
        lid = g.createChild("Group")
        lid.id = "pullLid" + n
        for each part in ["rim", "lid", "shine"]
            p = lid.createChild("Poster")
            p.setFields({ translation: [-b.top / 2 - e, -b.lid - e], width: b.top + 2 * e, height: b.lid + e })
            p.uri = "pkg:/images/pull-" + part + "-" + res + ".png"
            if part = "rim" then p.blendColor = m.yellow
            if part = "lid" then pl.lidTop = p
        end for
        pl.spine = g.createChild("Group")
        pl.spine.translation = [0, -4000]
        pl.base = g.createChild("Group")
        pl.base.translation = [200, -4000]

        ' a slice's own corner is the middle of its lower edge; it shows a line more below, so no gaps open up
        for j = 0 to slices - 1
            slice = g.createChild("Group")
            slice.id = "pull" + n + "Slice" + j.ToStr()
            f = flat(j)
            high = (m.cuts[j + 1] - m.cuts[j]) * f.h
            slice.clippingRect = [-f.w / 2, -high, f.w, high + m.px]
            sheet = slice.createChild("Group")
            sheet.translation = [-f.w / 2, -f.h * (1 - m.cuts[j])]
            over = sheet
            if j < 4 ' a long title can reach down here
                over = slice.createChild("Group")
                over.translation = sheet.translation
                over.scale = [f.w / b.w, f.h / b.h]
            end if
            pl.slices.push({ sheet: sheet, over: over, low: j < 4, from: m.cuts[j] - m.px / f.h, to: m.cuts[j + 1] })
            sizes = []
            places = []
            for each st in steps
                sizes.push(st.sizes[j])
                places.push(st.places[j])
            end for
            moves(pl, slice, "scale", sizes)
            moves(pl, slice, "translation", places)
        end for

        pl.bars = g.createChild("Group")
        rrRect(pl.bars, m.yellow, -b.foot / 2 - e, 0, b.foot + 2 * e, e)
        parts = [[lid, "translation", "lidAt"], [lid, "scale", "lidSize"], [pl.shade, "opacity", "shade"], [pl.shade, "scale", "shadeSize"]]
        for each side in [["left", -b.foot / 2 - e, 0], ["right", b.foot / 2 + e, -e]]
            bar = pl.bars.createChild("Group")
            bar.id = "pullBar" + side[0] + n
            bar.translation = [side[1], e]
            p = bar.createChild("Poster")
            p.setFields({ translation: [side[2] - m.px, -b.face - e], width: e + 2 * m.px, height: b.face + e, blendColor: m.yellow })
            p.uri = "pkg:/images/pull-side-" + res + ".png"
            parts.push([bar, "rotation", side[0]])
            parts.push([bar, "scale", "barSize"])
        end for
        for each part in parts
            values = []
            for each st in steps
                values.push(st[part[2]])
            end for
            moves(pl, part[0], part[1], values)
        end for
        pl.frame = g.createChild("Poster")
        pl.frame.setFields({ translation: [-b.top / 2 - e, -b.face], width: b.top + 2 * e, height: b.face + e, blendColor: m.yellow })
        pl.frame.uri = "pkg:/images/pull-frame-" + res + ".png"

        pl.anim = m.pulls.createChild("Animation")
        pl.anim.easeFunction = "inOutQuad"
        for each mo in pl.moves
            kind = "Vector2DFieldInterpolator"
            if mo.field = "opacity" or mo.field = "rotation" then kind = "FloatFieldInterpolator"
            mo.i = pl.anim.createChild(kind)
            mo.i.setFields({ key: [0.0, 0.2, 0.4, 0.6, 0.8, 1.0], fieldToInterp: mo.node.id + "." + mo.field })
        end for
        pl.anim.observeField("state", "onPullState")
        pl.ride = m.pulls.createChild("Animation")
        pl.ride.easeFunction = "outCubic" ' as the shelves slide
        pl.rideI = pl.ride.createChild("Vector2DFieldInterpolator")
        pl.rideI.setFields({ key: [0.0, 1.0], fieldToInterp: g.id + ".translation" })
        m.pull.push(pl)
    end for
end sub

' The size a slice's part of the spine is drawn: the four lowest are the foot's
function flat(j as Integer) as Object
    if j < 4 then return m.low
    return m.big
end function

sub moves(pl as Object, node as Object, field as String, values as Object)
    pl.moves.push({ node: node, field: field, values: values })
end sub

' How everything is at one point of the tilt, 0 (upright) to 1 (about 40 degrees), as it would look with your
' eyes a little above its foot. near says how much bigger its top looks than its foot: twice, by the end.
function tilted(t as Float) as Object
    b = m.big
    high = m.sz.h * Cos(0.7 * t)
    near = 0.5 * Sin(0.7 * t) / Sin(0.7)
    eye = 2 * m.sz.h * Cos(0.7) - b.face
    ups = []
    for each u in m.cuts
        up = (high * u - eye) / (1 - near * u) + eye
        if t = 1 then up = rrSnap(up, m.px)
        ups.push(up)
    end for
    out = { sizes: [], places: [], shade: t }
    last = m.cuts.Count() - 1
    for j = 0 to last - 1
        ' as wide as its upper edge should be and a little more: what sticks out is under the outline
        wide = b.foot / (1 - near * m.cuts[j + 1]) + 4 * m.px
        f = flat(j)
        out.sizes.push([wide / f.w, (ups[j + 1] - ups[j]) / ((m.cuts[j + 1] - m.cuts[j]) * f.h)])
        out.places.push([0, -ups[j]])
    end for
    top = b.foot / (1 - near)
    edge = 2 * m.sz.edge
    swing = Atn((top - b.foot) / 2 / ups[last])
    out.left = swing
    out.right = -swing
    out.barSize = [1, (ups[last] / Cos(swing) + m.sz.edge) / (b.face + m.sz.edge)]
    out.shadeSize = [top / b.top, ups[last] / b.face]
    out.lidAt = [0, -ups[last]]
    out.lidSize = [(top + edge) / (b.top + edge), 0.1 + 1.8 * near]
    return out
end function

' One of the values along the way, for a tape that's turned back before it's all the way out
function along(values as Object, t as Float) as Dynamic
    i = Int(t * 5)
    if i > 4 then i = 4
    f = t * 5 - i
    a = values[i]
    b = values[i + 1]
    if type(a) = "roArray" then return [a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]
    return a + (b - a) * f
end function

' The same node again, built from scratch: the TV's own clone() forgets where things go, how they're turned and
' how words are lined up (though it says it didn't).
function copyOf(node as Object) as Object
    kind = node.subtype()
    twin = CreateObject("roSGNode", kind)
    if kind = "Rectangle"
        twin.setFields({ translation: node.translation, width: node.width, height: node.height, color: node.color, opacity: node.opacity })
        return twin
    end if
    twin.setFields({ rotation: node.rotation, scale: node.scale, scaleRotateCenter: node.scaleRotateCenter, translation: node.translation, opacity: node.opacity, visible: node.visible })
    if kind = "Poster"
        twin.setFields({ width: node.width, height: node.height, loadDisplayMode: node.loadDisplayMode, blendColor: node.blendColor })
        twin.uri = node.uri
    else if kind = "Label"
        twin.setFields({ font: node.font, text: node.text, color: node.color, width: node.width, height: node.height, horizAlign: node.horizAlign, vertAlign: node.vertAlign })
    end if
    for each child in node.getChildren(-1, 0)
        twin.appendChild(copyOf(child))
    end for
    return twin
end function

' Copies of the flat drawing's parts, in the slices they reach
sub copyParts(pl as Object)
    pl.copies = {}
    for each low in [true, false]
        from = pl.spine
        high = m.big.h
        if low
            from = pl.base
            high = m.low.h
        end if
        parts = from.getChildren(-1, 0)
        for i = 0 to parts.Count() - 1
            part = parts[i]
            part.id = "part" + i.ToStr()
            if low then part.id = "low" + part.id
            isTitle = not low and part.isSameNode(pl.title)
            if isTitle
                y1 = part.translation[1]
                y0 = y1 - pl.spots.span
            else
                r = part.boundingRect()
                y0 = r.y
                y1 = r.y + r.height
            end if
            copies = []
            for each slice in pl.slices
                if (slice.low = low or isTitle) and 1 - y1 / high < slice.to and 1 - y0 / high > slice.from
                    sheet = slice.sheet
                    if isTitle then sheet = slice.over
                    copies.push({ sheet: sheet, at: sheet.getChildCount() })
                    sheet.appendChild(copyOf(part))
                end if
            end for
            pl.copies[part.id] = copies
        end for
    end for
end sub

' One part has changed: its pictures are in
sub copyAgain(pl as Object, part as Object)
    if part = invalid or not pl.copies.DoesExist(part.id) then return
    for each c in pl.copies[part.id]
        c.sheet.replaceChild(copyOf(part), c.at)
    end for
end sub

' Tilted toward you and still, with the smoother outline
sub settle(pl as Object)
    pl.frame.visible = true
    pl.bars.visible = false
end sub

' The row (or the stack of shelves) is sliding: the tape keeps its place on it
sub rideAlong(pl as Object, start as Object, home as Object)
    pl.ride.control = "stop"
    pl.node.translation = home
    if start[0] = home[0] and start[1] = home[1] then return
    pl.node.translation = start
    pl.rideI.keyValue = [start, home]
    pl.ride.duration = 0.18
    if start[1] <> home[1] then pl.ride.duration = 0.22
    pl.ride.control = "start"
end sub

' Where a tape's slot is on the screen: now, or once everything has stopped sliding
function slotAt(shelf as Object, i as Integer, settled as Boolean) as Object
    s = 0
    for n = 0 to m.shelves.Count() - 1
        if m.shelves[n].name = shelf.name then s = n
    end for
    stack = m.stack.translation
    row = shelf.tapes.translation[0]
    if settled
        stack = [738, 177 - m.topShelf * m.sz.shelf]
        row = -shelf.first * m.sz.pitch
    end if
    at = tapeAt(i)
    return [stack[0] + row + at[0], stack[1] + s * m.sz.shelf + at[1]]
end function

' The middle of a tape's foot, from the corner of its slot
function footOf(at as Object) as Object
    return [at[0] + m.sz.w / 2, at[1] + m.sz.h]
end function

sub pullOut(pl as Object, shelf as Object, animate as Boolean)
    mv = shelf.list[shelf.focus]
    pl.shelf = shelf
    pl.tape = shelf.focus.ToStr()
    pl.mv = mv
    m.pullCount = m.pullCount + 1
    pl.spine.id = "pullSpine" + m.pullCount.ToStr()

    ' drawn at the big size, with the shelf's small pictures (they're loaded already) until the remote settles
    uris = spineArt(mv)
    keep = m.sz
    m.sz = m.low
    art = drawSpine(pl.base, mv, "pull", uris, "foot").art
    m.sz = m.big
    pl.spots = drawSpine(pl.spine, mv, "pull", uris, "top")
    pl.spots.art = art
    m.sz = keep
    pl.title = pl.spots.tg
    copyParts(pl)
    pl.lidTop.blendColor = design(mv).sleeve
    shelf.built[pl.tape].visible = false

    home = slotAt(shelf, shelf.focus, true)
    pl.going = false
    pl.node.visible = true
    m.pulls.appendChild(pl.node) ' in front of the one going back
    if not animate
        rideAlong(pl, footOf(home), footOf(home))
        for each mo in pl.moves
            mo.node.setField(mo.field, mo.values[5])
        end for
        settle(pl)
        return
    end if

    ' it starts upright in its slot, wherever that is as the shelves slide
    start = slotAt(shelf, shelf.focus, false)
    if Abs(start[0] - home[0]) > 2 * m.sz.pitch then start[0] = home[0]
    if start[1] < 177 then start[1] = home[1]
    rideAlong(pl, footOf(start), footOf(home))

    for each mo in pl.moves
        mo.node.setField(mo.field, mo.values[0])
        mo.i.keyValue = mo.values
    end for
    pl.bars.visible = true
    pl.frame.visible = false
    pl.anim.duration = 0.5
    pl.anim.control = "start"
end sub

' The tape before stands back up in its slot, if that's still in sight
sub slideBack(pl as Object)
    if pl.shelf = invalid then return
    i = pl.tape.ToInt()
    slot = i - pl.shelf.first
    if slot < 0 or slot >= VAULT_SLOTS() or not pl.shelf.built.DoesExist(pl.tape)
        putBack(pl)
        return
    end if
    pl.anim.control = "stop"
    pl.bars.visible = true
    pl.frame.visible = false
    rideAlong(pl, footOf(slotAt(pl.shelf, i, false)), footOf(slotAt(pl.shelf, i, true)))
    t = pl.shade.opacity ' how far out it had come
    for each mo in pl.moves
        back = []
        for k = 5 to 0 step -1
            back.push(along(mo.values, t * k / 5))
        end for
        mo.i.keyValue = back
    end for
    pl.anim.duration = 0.3
    pl.going = true
    pl.anim.control = "start"
end sub

sub onPullState()
    for each pl in m.pull
        if pl.shelf <> invalid and pl.anim.state = "stopped"
            if pl.going then putBack(pl) else settle(pl)
        end if
    end for
end sub

' At once: the tape is on the shelf again, and this one lets go of its pictures
sub putBack(pl as Object)
    if pl.shelf = invalid then return
    pl.going = false
    pl.anim.control = "stop"
    pl.ride.control = "stop"
    tape = pl.shelf.built[pl.tape]
    if tape <> invalid then tape.visible = true
    pl.shelf = invalid
    pl.spots = invalid
    pl.node.visible = false
    m.logoTitles.Delete("lg" + pl.spine.id)
    m.logoTitles.Delete("big" + pl.spine.id)
    pl.title = invalid
    pl.copies = {}
    pl.spine.removeChildren(pl.spine.getChildren(-1, 0))
    pl.base.removeChildren(pl.base.getChildren(-1, 0))
    for each slice in pl.slices
        slice.sheet.removeChildren(slice.sheet.getChildren(-1, 0))
        if slice.low then slice.over.removeChildren(slice.over.getChildren(-1, 0))
    end for
end sub

' The remote has settled: its pictures again, at the size they're now shown, over the small ones
sub sharpen(pl as Object)
    if pl.shelf = invalid or pl.spots = invalid then return
    spots = pl.spots
    pl.spots = invalid ' once is enough
    keep = m.sz
    m.sz = m.low
    uris = spineArt(pl.mv)
    if spots.art <> invalid
        p = spots.art.createChild("Poster")
        p.setFields({ width: spot(47) - spot(3), height: spotY(204) - spotY(167), loadDisplayMode: "scaleToZoom" })
        p.uri = uris.poster
        copyAgain(pl, spots.art)
    end if
    m.sz = m.big
    uris = spineArt(pl.mv)
    if uris.logo <> ""
        d = design(pl.mv)
        under = [spots.title]
        small = spots.tg.findNode("lg" + pl.spine.id)
        if small <> invalid then under.push(small)
        spineLogo(spots.tg, "big" + pl.spine.id, uris.logo, spineRoom(pl.mv, d).span, d, under)
    end if
    m.sz = keep
end sub

' The tape in your hand stands taller than its shelf, so it can cover the shelf's sign (at the left) or its
' count (at the right). They move out of its way, and back after.
sub stepAside(shelf as Object, animate as Boolean)
    slot = shelf.focus - shelf.first
    for s = 0 to m.shelves.Count() - 1
        sh = m.shelves[s]
        if sh.node <> invalid
            want = [0, 0]
            if s = m.cur and slot <= 4 then want[0] = 312
            if s = m.cur and slot >= 17 then want[1] = -243
            if want[0] <> sh.asideAt[0] or want[1] <> sh.asideAt[1]
                sh.asideAt = want
                sh.aside.control = "stop"
                for i = 0 to 1
                    sh.asideI[i].keyValue = [sh.asides[i].translation, [want[i], 0]]
                    if not animate then sh.asides[i].translation = [want[i], 0]
                end for
                if animate then sh.aside.control = "start"
            end if
        end if
    end for
end sub

' The left side: the box, the facts Plex knows, the title and the start of the story
sub showDetails(mv as Object)
    dress(m.preview, mv)
    m.badge.text = ""
    if isNew(mv)
        m.badge.text = "NEW ARRIVAL"
    else if mv.staff
        m.badge.text = "STAFF PICK"
    end if

    rows = []
    year = ""
    if mv.y > 0 then year = mv.y.ToStr()
    if year <> "" or mv.rt > 0 then rows.push(year)
    if mv.d > 0 then rows.push(rrRuntime(mv.d))
    if mv.r <> "" then rows.push(mv.r)
    if mv.g.Count() > 0 then rows.push(mv.g[0])
    if mv.w then rows.push("Seen") else rows.push("Unseen")
    for i = 0 to 4
        l = m.factLines[i]
        l.width = 0
        l.text = ""
        l.color = m.paper
        if i < rows.Count() then l.text = rows[i]
        if i = rows.Count() - 1 then l.color = m.mint
        if l.localBoundingRect().width > 310 then l.width = 310
    end for
    ' the tomato score, beside the year
    m.score.visible = mv.rt > 0
    if mv.rt > 0
        m.score.text = "{tomato} " + mv.rt.ToStr() + "%"
        x = 405
        if year <> "" then x = x + m.factLines[0].localBoundingRect().width + 28
        m.score.translation = [x, m.factLines[0].translation[1]]
    end if

    fitTitle(m.vTitle, UCase(mv.t), 66, 42, 96, 763, 590)
    story = mv.s
    if story = "" then story = "No description on this tape."
    rest = fillLine(m.vStory, story.Trim().Split(" "), 585, false)
    fillLine(m.vStory2, rest, 585, true)
end sub

' Puts as many whole words on a line as fit, and returns the ones left over; the last line ends in … if
' there are any
function fillLine(l as Object, words as Object, room as Integer, last as Boolean) as Object
    n = words.Count()
    l.text = rrJoin(words, " ")
    w = l.localBoundingRect().width
    if w <= room then return []
    ' a first guess from the average letter, then a word at a time
    letters = Len(l.text) * room / w
    n = 0
    used = 0
    for each word in words
        used = used + Len(word) + 1
        if used > letters + 1 then exit for
        n = n + 1
    end for
    if n < 1 then n = 1
    while n < words.Count() and lineFits(l, words, n + 1, room, last)
        n = n + 1
    end while
    while n > 1 and not lineFits(l, words, n, room, last)
        n = n - 1
    end while
    lineFits(l, words, n, room, last)
    rest = []
    for i = n to words.Count() - 1
        rest.push(words[i])
    end for
    return rest
end function

function lineFits(l as Object, words as Object, n as Integer, room as Integer, last as Boolean) as Boolean
    text = ""
    for i = 0 to n - 1
        text = text + " " + words[i]
    end for
    if last and n < words.Count()
        if Instr(1, ",;:.-", Right(text, 1)) > 0 then text = Left(text, Len(text) - 1)
        text = text + "…"
    end if
    l.text = Mid(text, 2)
    return l.localBoundingRect().width <= room
end function

' A title on its baseline: smaller letters if it's too long, then cut short with an ellipsis
sub fitTitle(l as Object, text as String, size as Integer, smallest as Integer, x as Integer, baseline as Integer, room as Integer)
    l.width = 0
    l.font = font("spine", size)
    l.text = text
    w = l.localBoundingRect().width
    if w > room
        size = Int(size * room / w)
        if size < smallest then size = smallest
        l.font = font("spine", size)
        if l.localBoundingRect().width > room then l.width = room
    end if
    l.translation = [x, baseline - rrCapTop("spine", size) - rrFontMetrics("spine").capH * size]
end sub

' ---------------------------------------------------------------- Cover wall

' Seven sleeves take turns: the five on show and one waiting past each edge, so its poster is in by the time
' it slides on. Tape number i is always on sleeve i mod 7, so one tap moves six of them and redresses one.
sub initWall()
    write(m.wallShelf, "vt", 44, 96, 181)
    write(m.wallPlace, "vt", 38, 1224, 187)
    write(m.wallMeta, "bold", 30, 1191, 822)
    ' where the sleeves stand: past the left edge, two, the focused one, two, past the right edge
    m.wallH = 599
    m.wallY = 248
    m.wallXs = [-310, 96, 436, 789, 1193, 1533, 1930]
    if m.px > 1
        m.wallH = 600
        m.wallXs = [-309, 96, 435, 789, 1194, 1533, 1929]
        m.wallY = 249
    end if
    m.wall = []
    m.wallShown = invalid ' the shelf and the index in the middle
    m.wallSlide = m.top.createChild("Animation")
    m.wallSlide.setFields({ duration: 0.18, easeFunction: "outCubic" })
    for i = 0 to 6
        node = m.covers.createChild("VaultSleeve")
        node.id = "wall" + i.ToStr()
        node.w = 342
        node.h = m.wallH
        c = { node: node, mv: invalid }
        for each f in ["translation", "scale"]
            c[f] = m.wallSlide.createChild("Vector2DFieldInterpolator")
            c[f].setFields({ key: [0.0, 1.0], keyValue: [[0, 0], [0, 0]], fieldToInterp: node.id + "." + f })
        end for
        m.wall.push(c)
    end for
    outline(m.wallFrame, 342, m.wallH, m.sz.edge)
    m.wallFrame.translation = [789, m.wallY]
end sub

sub clearWall()
    m.wallSlide.control = "stop"
    m.wallShown = invalid
    for each c in m.wall
        c.node.tape = {}
        c.mv = invalid
    end for
end sub

sub moveWall(animate as Boolean)
    shelf = m.shelves[m.cur]
    n = shelf.list.Count()
    ' slide for one tap; a jump or another shelf just appears
    if m.wallShown = invalid
        animate = false
    else if m.wallShown[0] <> m.cur or Abs(m.wallShown[1] - shelf.focus) <> 1
        animate = false
    end if
    if animate then dir = shelf.focus - m.wallShown[1] else dir = 0
    m.wallShown = [m.cur, shelf.focus]

    m.wallSlide.control = "stop"
    small = 291 / 342
    for off = -3 to 3
        i = shelf.focus + off
        c = m.wall[(i + 7) mod 7]
        c.mv = invalid
        if i >= 0 and i < n then c.mv = shelf.list[i]
        dress(c.node, c.mv)
        target = [m.wallXs[off + 3], m.wallY + 36]
        size = [small, small]
        if off = 0
            target = [789, m.wallY]
            size = [1.0, 1.0]
        end if
        from = c.node.translation
        fromSize = c.node.scale
        ' the one coming round from the far side jumps there out of sight
        if not animate or off = dir * 3
            from = target
            fromSize = size
        end if
        c.node.translation = from
        c.node.scale = fromSize
        c.translation.keyValue = [from, target]
        c.scale.keyValue = [fromSize, size]
    end for
    if animate then m.wallSlide.control = "start"

    mv = shelf.list[shelf.focus]
    m.wallShelf.text = UCase(shelf.name)
    m.wallPlace.text = (shelf.focus + 1).ToStr() + " / " + n.ToStr()
    fitTitle(m.wallTitle, UCase(mv.t), 45, 30, 96, 849, 630)
    parts = []
    if mv.y > 0 then parts.push(mv.y.ToStr())
    if mv.d > 0 then parts.push(rrRuntime(mv.d))
    if mv.r <> "" then parts.push(mv.r)
    if mv.w then parts.push("SEEN") else parts.push("UNSEEN")
    ' spread out as far as there's room for
    m.wallMeta.width = 0
    for each gap in ["     ", "    ", "   ", "  "]
        m.wallMeta.text = rrJoin(parts, gap + "/" + gap)
        if m.wallMeta.localBoundingRect().width <= 633 then exit for
    end for
    m.wallMeta.width = 633
end sub

' ---------------------------------------------------------------- Find & Filter

sub initFinder()
    write(m.top.findNode("findHead"), "vt", 47, 132, 216)
    write(m.findClear, "bold", 32, 134, 823)
    write(m.findCount, "vt", 47, 830, 203)
    write(m.findShortest, "vt", 32, 1224, 210)
    write(m.findNone, "text", 34, 832, 300)
    m.draft = invalid
    m.findRow = 0
    m.findCountN = 0
    m.findRowNodes = []
    y = 293
    for each it in vaultRows()
        name = wordsAt(m.findRows, it.label, "bold", 34, m.muted, 134, y + 2)
        value = wordsAt(m.findRows, "", "black", 35, m.paper, 327, y + 2)
        value.width = 400
        value.horizAlign = "right"
        m.findRowNodes.push({ id: it.id, name: name, value: value })
        y = y + 82
    end for
    m.finds = []
    for i = 0 to 5
        y = 282 + i * 104
        g = m.findList.createChild("Group")
        sleeve = g.createChild("VaultSleeve")
        sleeve.w = 51
        sleeve.h = 89
        sleeve.translation = [832, y]
        title = wordsAt(g, "", "spine", 41, m.paper, 921, y + 25)
        time = wordsAt(g, "", "bold", 33, m.mint, 1618, y + 31)
        time.width = 200
        time.horizAlign = "right"
        rrRect(g, "0x3D507AFF", 921, y + 94, 897, 1)
        m.finds.push({ node: g, sleeve: sleeve, title: title, time: time, mv: invalid })
    end for
end sub

sub openFinder()
    m.draft = vaultCopy(m.filters)
    m.findRow = 0
    m.finding = true
    show()
    showFinder()
end sub

sub clearFinder()
    for each f in m.finds
        f.sleeve.tape = {}
        f.mv = invalid
    end for
end sub

' The rows, how many tapes match, and the first few of them
sub showFinder()
    r = vaultApply(m.full, m.draft)
    m.findCountN = r.count
    if r.count = 1 then m.findCount.text = "1 MATCH" else m.findCount.text = r.count.ToStr() + " MATCHES"
    m.findShortest.text = ""
    if r.shortest > 0 then m.findShortest.text = "SHORTEST   " + rrRuntime(r.shortest)
    m.findNone.visible = r.count = 0
    list = vaultFirst(r.shelves, 6)
    for i = 0 to 5
        f = m.finds[i]
        f.mv = invalid
        if i < list.Count() then f.mv = list[i]
        f.node.visible = f.mv <> invalid
        dress(f.sleeve, f.mv)
        if f.mv <> invalid
            f.title.width = 0
            f.title.text = UCase(f.mv.t)
            if f.title.localBoundingRect().width > 740 then f.title.width = 740
            f.time.text = rrRuntime(f.mv.d)
        end if
    end for
    m.later.control = "stop"
    m.later.control = "start"
    showFindRow()
end sub

sub finderArt()
    for each f in m.finds
        askArt(f.sleeve, f.mv, 51)
    end for
end sub

sub showFindRow()
    for i = 0 to m.findRowNodes.Count() - 1
        r = m.findRowNodes[i]
        choices = vaultChoices(r.id, m.full, m.decades)
        text = choices[vaultChoiceIndex(choices, m.draft[r.id])].label
        if i = m.findRow
            r.name.color = m.ink
            r.value.color = m.ink
            r.value.text = "<  " + text + "  >"
        else
            r.name.color = m.muted
            r.value.color = m.paper
            r.value.text = text
        end if
    end for
    last = m.findRowNodes.Count() ' Clear all filters
    m.findFocus.translation = [114, 271 + m.findRow * 82]
    if m.findRow = last
        m.findFocus.translation = [114, 799]
        m.findClear.color = m.ink
        drawFoot([[96, "▲ ▼", "Move"], [830, "OK", "Clear all filters"], [1290, "BACK", "Cancel"]])
        return
    end if
    m.findClear.color = m.mint
    ok = [830, "OK", "Browse " + LCase(tapesText(m.findCountN))]
    if m.findCountN = 0 then ok = [830, "OK", "Nothing to browse", "dim"]
    drawFoot([[96, "▲ ▼", "Move"], [445, "◀ ▶", "Change"], ok, [1290, "BACK", "Cancel"]])
end sub

sub finderKey(k as String)
    last = m.findRowNodes.Count()
    if k = "back"
        closeFinder()
    else if k = "up"
        if m.findRow > 0 then m.findRow = m.findRow - 1
        showFindRow()
    else if k = "down"
        if m.findRow < last then m.findRow = m.findRow + 1
        showFindRow()
    else if k = "left" or k = "right"
        if m.findRow = last then return
        dir = 1
        if k = "left" then dir = -1
        id = m.findRowNodes[m.findRow].id
        vaultCycle(m.draft, id, dir, m.full, m.decades)
        if id = "view" then showFindRow() else showFinder()
    else if k = "OK"
        if m.findRow = last
            m.draft = vaultDefaults(m.draft.view)
            showFinder()
        else if m.findCountN > 0
            applyFinder()
        end if
    end if
end sub

' Back: the draft is thrown away
sub closeFinder()
    m.finding = false
    m.draft = invalid
    show()
end sub

sub applyFinder()
    same = vaultSameTapes(m.filters, m.draft)
    m.filters = m.draft
    m.finding = false
    m.draft = invalid
    m.top.view = m.filters.view ' MainScene saves it
    if same then show() else fill(false)
end sub

' ---------------------------------------------------------------- MainScene's calls

' "in": the Vault appears from under the cover; "out": the cover comes down, then faded says "out"
sub onFade()
    m.coverFade.control = "stop"
    if m.top.fade = "in"
        m.night.uri = "pkg:/images/vault_night.jpg"
        m.finding = false
        m.draft = invalid
        show()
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
        ' let go of every picture before the full-size box is painted
        m.later.control = "stop"
        clearShelvesView()
        clearWall()
        clearFinder()
        m.night.uri = ""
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
    if m.finding
        finderKey(k)
        return ""
    end if
    if k = "back" then return "close"
    if k = "options"
        if m.total > 0 then openFinder()
        return ""
    end if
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
