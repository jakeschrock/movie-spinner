' The picked movie's VHS sleeve. Each movie gets its own sleeve colors, studio and wear, the same
' every time; the sleeve colors follow the web app's choice, so a movie looks the same on the phone.

sub init()
    m.frontSide = m.top.findNode("frontSide")
    m.backSide = m.top.findNode("backSide")
    m.spineBg = m.top.findNode("spineBg")
    m.spineMark = m.top.findNode("spineMark")
    m.spineStudio = m.top.findNode("spineStudio")
    m.spineTitle = m.top.findNode("spineTitle")
    m.spineVhs = m.top.findNode("spineVhs")
    m.catNo = m.top.findNode("catNo")
    m.noArt = m.top.findNode("noArt")
    m.poster = m.top.findNode("poster")
    m.band = m.top.findNode("band")
    m.bandMark = m.top.findNode("bandMark")
    m.bandStudio = m.top.findNode("bandStudio")
    m.bandVhs = m.top.findNode("bandVhs")
    m.wear = m.top.findNode("wear")
    m.backBg = m.top.findNode("backBg")
    m.backTag = m.top.findNode("backTag")
    m.backTitle = m.top.findNode("backTitle")
    m.still = m.top.findNode("still")
    m.backSum = m.top.findNode("backSum")
    m.backCredits = m.top.findNode("backCredits")
    m.backSpecs = m.top.findNode("backSpecs")
    m.ratingBox = m.top.findNode("ratingBox")
    m.backScores = m.top.findNode("backScores")
    m.barcode = m.top.findNode("barcode")
    m.toBack = m.top.findNode("toBack")
    m.toFront = m.top.findNode("toFront")
    m.squashFront = m.top.findNode("squashFront")
    m.unsquashFront = m.top.findNode("unsquashFront")
    m.growBack = m.top.findNode("growBack")
    m.shrinkBack = m.top.findNode("shrinkBack")
    m.moveBackOut = m.top.findNode("moveBackOut")
    m.moveBackIn = m.top.findNode("moveBackIn")

    rrSetFont(m.spineMark, "spine", 38)
    rrSetFont(m.spineStudio, "bold", 12)
    rrSetFont(m.catNo, "bold", 14)
    rrSetFont(m.noArt, "spine", 56)
    rrSetFont(m.bandMark, "spine", 38)
    rrSetFont(m.bandStudio, "bold", 19)
    rrSetFont(m.backTag, "italic", 24)
    rrSetFont(m.backSum, "text", 25)
    rrSetFont(m.backCredits, "bold", 19)
    rrSetFont(m.backSpecs, "text", 19)
    rrSetFont(m.backScores, "bold", 21)

    m.poster.observeField("loadStatus", "onPosterStatus")
    m.still.observeField("loadStatus", "onStillStatus")
    m.toFront.observeField("state", "onToFrontState")
    m.silent = false
    m.stillOk = false
    m.titleH = 96
    m.body = "0xEBE7DCFF"
    m.ink = "0xF2EFE6FF"
    m.seed = 1
    onFrontScale()
end sub

' Where the back starts from: centered on the front
function backStart() as Object
    return [-55, -100]
end function

sub onFrontScale()
    fs = m.top.frontScale
    m.frontSide.scale = [fs, fs]
    m.squashFront.keyValue = [[fs, fs], [0.0, fs]]
    m.unsquashFront.keyValue = [[0.0, fs], [fs, fs]]
end sub

sub showFrontNow()
    m.toBack.control = "stop"
    m.toFront.control = "stop"
    m.backSide.visible = false
    fs = m.top.frontScale
    m.frontSide.scale = [fs, fs]
    if m.top.side <> "front"
        m.silent = true
        m.top.side = "front"
        m.silent = false
    end if
end sub

' Turn the box over (to be read) or back to its front
sub onSide()
    if m.silent then return
    start = backStart()
    target = m.top.readPos
    if m.top.side = "back"
        m.toFront.control = "stop"
        m.backSide.scale = [0.0, 0.72]
        m.backSide.translation = start
        m.backSide.visible = true
        m.growBack.keyValue = [[0.0, 0.72], [1.0, 1.0]]
        m.moveBackOut.keyValue = [start, [target[0], target[1]]]
        m.toBack.control = "start"
    else
        if not m.backSide.visible
            showFrontNow()
            return
        end if
        m.toBack.control = "stop"
        m.frontSide.scale = [0.0, m.top.frontScale]
        here = m.backSide.translation
        m.moveBackIn.keyValue = [[here[0], here[1]], start]
        m.shrinkBack.keyValue = [m.backSide.scale, [0.0, 0.72]]
        m.toFront.control = "start"
    end if
end sub

sub onToFrontState()
    if m.toFront.state = "stopped" and m.top.side = "front" then m.backSide.visible = false
end sub

' The web app's hash of the movie's id (32-bit), so the sleeve colors match the phone
function keyHash(k as String) as Dynamic
    h = 7&
    for i = 1 to Len(k)
        h = (h * 31& + Asc(Mid(k, i, 1))) mod 4294967296&
    end for
    return h
end function

function longMod(h as Dynamic, n as Integer) as Integer
    return (h mod n).ToStr().ToInt()
end function

' Small seeded random numbers, so a movie's box looks the same every time
function rnd01() as Float
    m.seed = (m.seed * 75 + 74) mod 65537
    return m.seed / 65537
end function

sub fill()
    mv = m.top.movie
    if mv = invalid then return
    if mv.k = invalid then return
    showFrontNow()

    ' [sleeve, ink] seen on real sleeves (the same list as app.js)
    sleeves = [
        ["#111111", "#f2efe6"], ["#111111", "#e8c547"], ["#111111", "#d8332b"],
        ["#ece7d8", "#b3121b"], ["#ece7d8", "#1c1c1c"], ["#1d2c63", "#f2efe6"],
        ["#7a1114", "#f4e3a8"], ["#b9babc", "#151515"], ["#16402c", "#f2efe6"]
    ]
    studios = [
        ["★", "HOME VIDEO"], ["◆", "VIDEO CLASSICS"], ["▲", "FEATURE FILMS"],
        ["●", "HOME THEATRE"], ["✦", "MOVIE VAULT"], ["■", "PICTURES ON TAPE"]
    ]
    h = keyHash(mv.k)
    pair = sleeves[longMod(h, 9)]
    sleeve = rrColor(pair[0])
    ink = rrColor(pair[1])
    m.seed = longMod(h, 65521) + 1
    studio = studios[Int(rnd01() * 6)]
    m.ink = ink

    ' the spine
    m.spineBg.color = sleeve
    m.spineMark.text = studio[0]
    m.spineMark.color = ink
    m.spineStudio.text = studio[1]
    m.spineStudio.color = ink
    t = UCase(mv.t)
    n = Len(t)
    if n < 1 then n = 1
    size = Int(430 / (n * 0.42))
    if size > 44 then size = 44
    if size < 22 then size = 22
    rrSetFont(m.spineTitle, "spine", size)
    m.spineTitle.text = t
    m.spineTitle.color = ink
    m.spineVhs.blendColor = ink
    m.catNo.text = (10000 + longMod(h, 89999)).ToStr()
    m.catNo.color = ink

    ' the front: the poster over the studio band
    m.band.color = sleeve
    m.bandMark.text = studio[0]
    m.bandMark.color = ink
    m.bandStudio.text = studio[1]
    m.bandStudio.color = ink
    m.bandVhs.blendColor = ink
    m.noArt.text = ""
    wearLevels = [0.10, 0.10, 0.20]
    m.wear.opacity = wearLevels[Int(rnd01() * 3)]
    ' most boxes are a little faded; a few sat in a sunny window
    fade = (rnd01() ^ 1.5) * 0.6
    m.poster.blendColor = "0x" + rrHex2(255 - Int(40 * fade)) + rrHex2(255 - Int(70 * fade)) + rrHex2(255 - Int(120 * fade)) + "FF"

    ' the back: same sleeve, body text in plain dark or off-white so it reads easily
    lum = Val(Mid(pair[0], 2, 2), 16) + Val(Mid(pair[0], 4, 2), 16) + Val(Mid(pair[0], 6, 2), 16)
    if lum > 380 then m.body = "0x1C1A17FF" else m.body = "0xEBE7DCFF"
    m.backBg.color = sleeve
    m.backTag.text = mv.tl
    m.backTag.color = ink
    m.backTitle.text = mv.t
    m.backTitle.color = ink
    if Len(mv.t) <= 16
        rrSetFont(m.backTitle, "spine", 62)
        m.titleH = 96
    else
        rrSetFont(m.backTitle, "spine", 46)
        m.titleH = 144
    end if
    if mv.s <> "" then m.backSum.text = mv.s else m.backSum.text = "No description on this tape."
    m.backSum.color = m.body
    credits = []
    if mv.dr <> invalid and mv.dr.Count() > 0
        who = mv.dr[0]
        if mv.dr.Count() > 1 then who = who + " & " + mv.dr[1]
        credits.push("Directed by " + who)
    end if
    if mv.c <> invalid and mv.c.Count() > 0 then credits.push("Starring " + rrJoin(mv.c, ", "))
    m.backCredits.text = rrJoin(credits, "  ·  ")
    m.backCredits.color = m.body
    yr = ""
    if mv.y > 0 then yr = mv.y.ToStr()
    mins = ""
    if mv.d > 0 then mins = mv.d.ToStr() + " min"
    m.backSpecs.text = rrJoin([yr, mins, "Color", "Hi-Fi Stereo"], "  ·  ")
    m.backSpecs.color = m.body
    scores = []
    if mv.rt > 0 then scores.push("RT " + mv.rt.ToStr() + "%")
    if mv.ra > 0 then scores.push("AUDIENCE " + mv.ra.ToStr() + "%")
    m.backScores.text = rrJoin(scores, "  ·  ")
    m.backScores.color = m.body
    drawRating(mv.r)
    drawBarcode()
    layoutBack()
end sub

sub drawRating(rating as String)
    m.ratingBox.removeChildren(m.ratingBox.getChildren(-1, 0))
    if rating = "" then rating = "NR"
    w = 30 + Len(rating) * 16
    rrFrame(m.ratingBox, m.body, 0, 0, w, 44, 3)
    l = m.ratingBox.createChild("Label")
    rrSetFont(l, "spine", 26)
    l.setFields({ text: rating, color: m.body, width: w, height: 44, horizAlign: "center", vertAlign: "center" })
    m.backScores.translation = [36 + w + 18, 846]
end sub

' A barcode made from the movie's own numbers
sub drawBarcode()
    m.barcode.removeChildren(m.barcode.getChildren(-1, 0))
    rrRect(m.barcode, "0xF7F5EEFF", 0, 0, 134, 54)
    x = 8.0
    while x < 124
        w = 1.5 + Int(rnd01() * 3) * 1.4
        if x + w > 126 then w = 126 - x
        rrRect(m.barcode, "0x111111FF", x, 6, w, 34)
        x = x + w + 1.5 + Int(rnd01() * 2) * 1.6
    end while
    num = m.barcode.createChild("Label")
    rrSetFont(num, "text", 12)
    num.setFields({ text: m.catNo.text + "  0 " + Right("00000" + (Int(rnd01() * 99999)).ToStr(), 5), color: "0x111111FF", width: 134, horizAlign: "center", translation: [0, 39] })
end sub

' Stack the back: tagline, title, a still from the film (when Plex has one), then the story fills the rest
sub layoutBack()
    y = 28
    if m.backTag.text <> ""
        m.backTag.visible = true
        y = 62
    else
        m.backTag.visible = false
    end if
    m.backTitle.translation = [36, y]
    y = y + m.titleH
    if m.stillOk and m.top.stillUri <> ""
        m.still.visible = true
        m.still.translation = [36, y]
        y = y + 250
    else
        m.still.visible = false
    end if
    m.backSum.translation = [36, y]
    room = 744 - y
    if room < 40 then room = 40
    m.backSum.height = room
    m.backSum.maxLines = Int(room / 34)
end sub

sub onPoster()
    m.poster.uri = m.top.posterUri
    if m.top.posterUri = "" then showNoArt()
end sub

sub onPosterStatus()
    if m.poster.loadStatus = "failed" then showNoArt()
end sub

sub showNoArt()
    mv = m.top.movie
    if mv <> invalid then m.noArt.text = UCase(mv.t)
end sub

sub onStill()
    m.stillOk = false
    m.still.uri = m.top.stillUri
    layoutBack()
end sub

sub onStillStatus()
    m.stillOk = m.still.loadStatus = "ready"
    layoutBack()
end sub
