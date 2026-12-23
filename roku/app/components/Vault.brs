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
    for each id in ["night", "tally", "mode", "shelvesView", "preview", "badge", "facts", "score", "vTitle", "vStory", "vStory2", "stack",
        "wallView", "wallShelf", "wallPlace", "covers", "wallFrame", "wallTitle", "wallMeta",
        "finderView", "findFocus", "findRows", "findClear", "findCount", "findShortest", "findList", "findNone",
        "empty", "foot", "slideV", "slideVI", "later", "cover", "coverFade", "coverFadeI"]
        m[id] = m.top.findNode(id)
    end for
    m.px = rrPixel()
    m.sz = shelfSizes(m.px)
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
    m.pulled = invalid ' [shelf, index] of the tape that's up off its shelf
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
    if px > 1 then return { x: 12, y: 87, w: 45, h: 252, pitch: 51, edge: 9, shelf: 384, clipX: 12, clipW: 1068 }
    return { x: 20, y: 87, w: 46, h: 251, pitch: 50, edge: 8, shelf: 385, clipX: 18, clipW: 1052 }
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
    ' the yellow outline around the focused tape
    m.focusFrame = CreateObject("roSGNode", "Group")
    outline(m.focusFrame, m.sz.w, m.sz.h, m.sz.edge)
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

    shelf.signBg = rrRect(g, "0x394E84FF", 0, 0, 215, 48)
    name = UCase(shelf.name)
    size = 34
    if Len(name) * 0.4 * size > 201 then size = Int(201 / (Len(name) * 0.4))
    if size < 18 then size = 18
    shelf.signText = wordsAt(g, name, "vt", size, m.paper, 7, 24 - 0.28 * size)
    shelf.signText.width = 201
    shelf.signText.horizAlign = "center"
    shelf.countText = wordsAt(g, "", "vt", 28, m.muted, 668, 16)
    shelf.countText.width = 400
    shelf.countText.horizAlign = "right"

    ' the tapes, scrolled sideways and cut off just outside the 21 slots; the focused one stands in the lift,
    ' over the others, where its outline has room at either end
    shelf.first = vaultFirstSlot(shelf.focus, shelf.list.Count())
    window = g.createChild("Group")
    window.clippingRect = [m.sz.clipX, 0, m.sz.clipW, 354]
    shelf.tapes = window.createChild("Group")
    shelf.tapes.id = "vrow" + s.ToStr()
    front = g.createChild("Group")
    front.id = "vfront" + s.ToStr()
    shelf.lift = front.createChild("Group")
    shelf.lift.id = "vlift" + s.ToStr()
    shelf.rows = [shelf.tapes, front]
    shelf.slide = g.createChild("Animation")
    shelf.slide.setFields({ duration: 0.18, easeFunction: "outCubic" })
    shelf.slideI = []
    for each row in shelf.rows
        row.translation = [-shelf.first * m.sz.pitch, 0]
        si = shelf.slide.createChild("Vector2DFieldInterpolator")
        si.setFields({ key: [0.0, 1.0], keyValue: [[0, 0], [0, 0]], fieldToInterp: row.id + ".translation" })
        shelf.slideI.push(si)
    end for
    shelf.rise = g.createChild("Animation")
    shelf.rise.setFields({ duration: 0.12, easeFunction: "outCubic" })
    riseI = shelf.rise.createChild("Vector2DFieldInterpolator")
    riseI.setFields({ key: [0.0, 1.0], keyValue: [[0, 0], [0, -27]], fieldToInterp: shelf.lift.id + ".translation" })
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
    if m.pulled <> invalid
        if m.pulled[0] = s and m.pulled[1].ToStr() = k then m.pulled = invalid
    end if
    node.getParent().removeChild(node)
end sub

' Everything off the shelves, with its pictures
sub clearShelves()
    m.slideV.control = "stop"
    m.later.control = "stop"
    if m.focusFrame.getParent() <> invalid then m.focusFrame.getParent().removeChild(m.focusFrame)
    m.pulled = invalid
    m.logoTitles = {}
    for each sh in m.shelves
        if sh.node <> invalid
            sh.slide.control = "stop"
            sh.rise.control = "stop"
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

' A tape: a matte cardboard sleeve, seen spine-on. It's designed on a 50 x 273 spine; at() brings each
' measurement to this TV's size, and every printed line lands on whole pixels.
function buildTape(shelf as Object, s as Integer, i as Integer) as Object
    mv = shelf.list[i]
    d = design(mv)
    W = 50
    H = 273
    t = shelf.tapes.createChild("Group")
    t.id = "vt" + s.ToStr() + "_" + i.ToStr()
    t.translation = tapeAt(i)
    rrCrisp(t, m.px, "0x040818FF", 5, 8, m.sz.w, m.sz.h)
    rrRect(t, d.sleeve, 0, 0, m.sz.w, m.sz.h)

    ' the studio's mark at the top, and the layout's printing around the title
    top = 60
    bottom = H - 72
    if mv.th <> "" and m.top.serverUri <> ""
        bottom = bottom - 40
        art = t.createChild("Poster")
        art.setFields({ translation: [spot(3), spotY(H - 106)], width: spot(W - 3) - spot(3), height: spotY(H - 69) - spotY(H - 106), loadDisplayMode: "scaleToZoom" })
        art.uri = photoUrl(mv.th, art.width, art.height, "minSize=1&")
    end if
    if d.layout = "band"
        printed(t, d.accent, 0, 0, W, 52)
        spineLabel(t, d.mark, "spine", 28, d.bandInk, 0, 4, W, 44)
    else
        spineLabel(t, d.mark, "spine", 28, d.ink, 0, 4, W, 44)
        if d.layout = "rule"
            for each y in [50, 56, bottom - 2, bottom + 3]
                printed(t, d.accent, 0, y, W, 3)
            end for
            top = 64
        else if d.layout = "stripes"
            for each y in [49, 54, 59, bottom - 7, bottom - 2, bottom + 3]
                printed(t, d.accent, 0, y, W, 2)
            end for
            top = 66
        else if d.layout = "frame"
            printedFrame(t, d.accent, d.sleeve, 4, top - 3, W - 8, bottom - top + 6, 2)
        end if
    end if

    ' the title (or its logo from Plex), reading up the spine
    tg = t.createChild("Group")
    tg.translation = [0, spotY(bottom)]
    tg.rotation = 1.5708
    span = spotY(bottom) - spotY(top)
    title = spineTitle(tg, mv.t, d, span)
    if mv.lg <> "" and m.top.serverUri <> ""
        p = tg.createChild("Poster")
        p.setFields({ translation: [spot(5), spot(6)], width: span - 2 * spot(5), height: spot(W - 6) - spot(6), loadDisplayMode: "scaleToFit", opacity: 0 })
        ' logos are made for dark backgrounds, so on a light sleeve they're printed in black, as on the phone
        p.id = "lg" + t.id
        if d.light then p.blendColor = "0x000000FF"
        m.logoTitles[p.id] = { title: title, ink: d.light }
        p.observeField("loadStatus", "onLogo")
        p.uri = photoUrl(mv.lg, p.width, p.height, "format=png&")
    end if

    ' the foot: rating, VHS, catalog number
    rating = spineRating(mv.r)
    rw = Len(rating) * 9 + 10
    if rw > W - 4 then rw = W - 4
    printedFrame(t, d.ink, d.sleeve, (W - rw) / 2, H - 67, rw, 21, 1)
    spineLabel(t, rating, "bold", 14, d.ink, 0, H - 67 + 2 * (m.px - 1), W, 21)
    v = t.createChild("Poster")
    v.setFields({ uri: "pkg:/images/vhs_logo.png", translation: [spot(5), spotY(H - 42)], width: spot(W - 5) - spot(5), height: spotY(H - 25) - spotY(H - 42), blendColor: d.ink })
    cat = spineLabel(t, d.catNo, "text", 12, d.ink, 0, H - 23, W, 15)
    cat.opacity = 0.8

    ' shelf light and the cardboard's wear, sized for this TV
    res = "1080"
    if m.px > 1 then res = "720"
    skin = t.createChild("Poster")
    skin.setFields({ uri: "pkg:/images/shelf-" + d.wear.ToStr() + "-" + res + ".png", width: m.sz.w, height: m.sz.h })

    ' One label per spine. Watchlist and arrival labels take precedence.
    sticker = rrSticker(rrKeyHash(mv.k), isNew(mv), mv.staff)
    if sticker <> "" then stick(t, sticker, mv, d)
    if mv.w
        seen = rrRect(t, "0x000000FF", 0, 0, m.sz.w, m.sz.h)
        seen.opacity = 0.16
    end if
    return t
end function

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
    room = span - 10
    size = Int(d.size * 0.92)
    l = tg.createChild("Label")
    l.setFields({ font: font(d.font, size), text: text, color: d.ink })
    tw = l.localBoundingRect().width
    if tw * 0.8 <= room
        sc = 1.0
        if tw > room then sc = room / tw
        l.setFields({ width: tw + 2, height: m.sz.w, vertAlign: "center", scale: [sc, 1], translation: [5 + (room - tw * sc) / 2, 0] })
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
        l.translation = [rrSnap(5 + (room - tw) / 2, m.px), rrSnap(middle - fm.capMid * small, m.px)]
    end for
    return g
end function

' A store sticker, a little crooked (straight at 720, where a tilted edge turns into steps)
sub stick(t as Object, sticker as String, mv as Object, d as Object)
    g = t.createChild("Group")
    low = sticker = "barcode" or sticker = "number" or sticker = "residue"
    if low then g.translation = [spot(3), spotY(247)] else g.translation = [spot(3), spotY(7)]
    if m.px = 1 then g.setFields({ rotation: d.barRot * 0.01745, scaleRotateCenter: [20, 16] })
    if sticker = "barcode"
        printed(g, "0xFBFAF5FF", 0, 0, 44, 22)
        x = rrSnap(3, m.px)
        ' at 720 the number would be a smudge, so the bars take its place
        tall = spotY(11)
        if m.px > 1 then tall = spotY(16)
        for each bw in [1, 2, 1, 3, 1, 1, 2, 1, 3, 1, 2, 1, 1]
            bar = bw * m.px
            if x + bar <= spot(42) then rrRect(g, "0x111111FF", x, rrSnap(3, m.px), bar, tall)
            x = x + bar + 2 * m.px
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
        if lt.ink then p.opacity = 0.86 else p.opacity = 1
        lt.title.visible = false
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
        for i = 0 to 1
            if animate then shelf.slideI[i].keyValue = [shelf.rows[i].translation, target] else shelf.rows[i].translation = target
        end for
        if animate then shelf.slide.control = "start"
    end if
    shelf.first = first
    buildNear(true)

    ' the focused tape comes up off the shelf; the one before goes back
    if m.pulled <> invalid
        ps = m.shelves[m.pulled[0]]
        ps.rise.control = "stop"
        ps.lift.translation = [0, 0]
        old = ps.built[m.pulled[1].ToStr()]
        if old <> invalid then ps.tapes.appendChild(old)
    end if
    m.pulled = [m.cur, shelf.focus]
    shelf.lift.appendChild(shelf.built[shelf.focus.ToStr()])
    m.focusFrame.translation = tapeAt(shelf.focus)
    if m.focusFrame.getParent() <> invalid then m.focusFrame.getParent().removeChild(m.focusFrame)
    shelf.lift.appendChild(m.focusFrame)
    if animate
        shelf.rise.control = "start"
    else
        shelf.lift.translation = [0, -27]
    end if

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
