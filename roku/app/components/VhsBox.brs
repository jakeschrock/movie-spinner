' The picked movie's VHS sleeve. Each movie gets its own sleeve colors, studio and wear, the same
' every time; the sleeve colors follow the web app's choice, so a movie looks the same on the phone.

sub init()
    for each id in ["frontSide", "backSide", "boxArt", "boxShadow", "painted", "plain", "artIn", "paintWait",
        "backBg", "backFrame", "backTag", "backTitle", "backLogo", "photo", "photoMat", "insetPhoto", "still", "backSum", "backCredits",
        "billingRule", "ratingBox", "backScores", "backVhs", "backSpecs", "finePrint", "barcode", "toBack", "toFront",
        "squashFront", "unsquashFront", "growBack", "shrinkBack", "moveBackOut", "moveBackIn",
        "backShadowPic", "backLightPic", "backWearPic"]
        m[id] = m.top.findNode(id)
    end for

    g = boxGeometry()
    m.size = g.size
    p = g.shadowPad
    m.boxShadow.setFields({ translation: [-p, -p], width: g.size[0] + 2 * p, height: g.size[1] + 2 * p })
    m.painted.setFields({ width: g.size[0], height: g.size[1] })
    m.frontSide.scaleRotateCenter = [g.size[0] / 2, g.size[1] / 2]
    ' the fallback sits where the box's front would be
    fold = g.dist * (0 - g.camX) / g.dist + g.ox
    far = g.dist * (g.w * g.cos - g.camX) / (g.w * g.sin + g.dist) + g.ox
    m.plain.setFields({ translation: [fold, g.eye + g.oy], width: far - fold, height: g.h })

    rrSetFont(m.backTag, "italic", 27)
    rrSetFont(m.backSum, "text", 24)
    rrSetFont(m.backCredits, "spine", 26)
    rrSetFont(m.backSpecs, "text", 18)
    rrSetFont(m.finePrint, "text", 12)

    m.painted.observeField("loadStatus", "onPaintedStatus")
    m.paintWait.observeField("fire", "onPaintWait")
    m.still.observeField("loadStatus", "onStillStatus")
    m.insetPhoto.observeField("loadStatus", "layoutBack")
    m.backLogo.observeField("loadStatus", "onLogoStatus")
    m.toFront.observeField("state", "onToFrontState")
    m.silent = false
    m.edition = "classic"
    m.stillOk = false
    m.stillFailed = false
    m.logoOk = false
    m.body = "0xEBE7DCFF"
    m.light = false
    m.seed = 1
    m.boxes = {}     ' movie -> its painted box, for the evening
    m.boxOrder = []
    m.painters = {}  ' movie -> the painter at work on it
    m.jobs = 0
    onFrontScale()
end sub

' Where the back starts from: centered on the box
function backStart() as Object
    return [m.size[0] / 2 - 300, m.size[1] / 2 - 450]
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
    unloadBack()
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
        loadBack()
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
    if m.toFront.state = "stopped" and m.top.side = "front"
        m.backSide.visible = false
        unloadBack()
    end if
end sub

' The back's pictures (cardboard light and wear, its shadow, the still from the film) take about 10 MB of the
' TV's picture memory, so they're loaded only while the box is turned over
sub loadBack()
    m.stillFailed = false
    m.backShadowPic.uri = "pkg:/images/box_shadow_back.png"
    m.backLightPic.uri = "pkg:/images/box_back_light.png"
    m.backWearPic.uri = "pkg:/images/wear_back.png"
    if m.edition = "classic" and m.top.stillUri <> "" then m.insetPhoto.uri = m.top.posterUri
    if m.top.stillUri <> "" then m.still.uri = m.top.stillUri else m.still.uri = m.top.posterUri
    layoutBack()
end sub

sub unloadBack()
    m.backShadowPic.uri = ""
    m.backLightPic.uri = ""
    m.backWearPic.uri = ""
    m.insetPhoto.uri = ""
    m.still.uri = ""
    m.stillOk = false
    layoutBack()
end sub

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
    h = rrKeyHash(mv.k)
    pair = sleeves[rrLongMod(h, 9)]
    m.seed = rrLongMod(h, 65521) + 1
    studio = studios[Int(rnd01() * 6)]
    lum = Val(Mid(pair[0], 2, 2), 16) + Val(Mid(pair[0], 4, 2), 16) + Val(Mid(pair[0], 6, 2), 16)
    m.light = lum > 380
    catNo = (10000 + rrLongMod(h, 89999)).ToStr()

    ' the front is painted as a picture (see BoxPainter)
    style = rrSleeveStyle(h)
    fades = [0, 0.02, 0.05, 0.08, 0.12, 0.09, 0.18, 0.24]
    fade = fades[style]
    m.backWearPic.opacity = 0.55 * rrWearStrength(style)
    specs = ["COLOR"]
    if mv.d > 0 then specs.push(UCase(rrRuntime(mv.d)))
    rating = mv.r
    if rating = "" then rating = "NR"
    showBox({
        k: mv.k, sleeve: pair[0], ink: pair[1], light: m.light, mark: studio[0], studio: studio[1]
        title: UCase(mv.t), spineTitle: UCase(mv.t), rating: rating, specs: rrJoin(specs, "  ·  "), catNo: catNo
        fade: "#" + rrHex2(255 - Int(40 * fade)) + rrHex2(255 - Int(70 * fade)) + rrHex2(255 - Int(120 * fade))
        wear: style.ToStr(), wearAlpha: Int(255 * rrWearStrength(style)), posterUrl: m.top.posterUri, logoUrl: m.top.logoUri
    })

    ' The edition is fixed per movie. Keep the front and spine colours independent.
    m.edition = rrEdition(h)
    m.light = m.edition = "early"
    m.body = "0xFFF5DFFF"
    ink = "0xFF5549FF"
    m.backBg.color = "0x111D3BFF"
    m.backFrame.removeChildren(m.backFrame.getChildren(-1, 0))
    if m.edition = "early"
        m.body = "0x141F35FF"
        ink = "0x142852FF"
        m.backBg.color = "0xF3E7CEFF"
        for each stripeY in [18, 751]
            rrRect(m.backFrame, "0xE57626FF", 36, stripeY, 528, 5)
            rrRect(m.backFrame, ink, 36, stripeY + 6, 528, 5)
        end for
    else if m.edition = "collector"
        m.backBg.color = "0x062720FF"
        ink = "0xECC576FF"
        rrFrame(m.backFrame, ink, 13, 13, 574, 874, 3)
        rrFrame(m.backFrame, ink, 20, 20, 560, 860, 1)
    else if m.edition = "cinema"
        m.backBg.color = "0x0D0C0BFF"
    end if
    m.photoMat.color = m.body
    if m.edition = "collector" then m.photoMat.color = ink
    m.backTag.text = mv.tl
    m.backTag.color = m.body
    m.backTitle.text = UCase(mv.t)
    m.backTitle.color = ink
    if Len(mv.t) <= 16 then rrSetFont(m.backTitle, "spine", 62) else rrSetFont(m.backTitle, "spine", 46)
    if Len(mv.t) > 34 then rrSetFont(m.backTitle, "spine", 34)
    if m.edition = "collector" and Len(mv.t) <= 16 then rrSetFont(m.backTitle, "italic", 48)
    if mv.s <> "" then m.backSum.text = mv.s else m.backSum.text = "No description on this tape."
    m.backSum.color = m.body
    credits = []
    if mv.dr <> invalid and mv.dr.Count() > 0
        who = mv.dr[0]
        if mv.dr.Count() > 1 then who = who + " & " + mv.dr[1]
        credits.push("DIRECTED BY " + UCase(who))
    end if
    if mv.c <> invalid and mv.c.Count() > 0 then credits.push("STARRING " + UCase(rrJoin(mv.c, "  ")))
    m.backCredits.text = rrJoin(credits, "     ")
    m.backCredits.color = m.body
    m.billingRule.color = ink
    yr = ""
    if mv.y > 0 then yr = mv.y.ToStr()
    mins = ""
    if mv.d > 0 then mins = mv.d.ToStr() + " min"
    m.backSpecs.text = rrJoin([yr, mins, "Color", "Hi-Fi Stereo"], "  ·  ")
    m.backSpecs.color = m.body
    m.finePrint.text = "Cat. No. " + catNo + ". Licensed for home use only. Any copying, public performance or broadcast of this videocassette is prohibited."
    m.finePrint.color = m.body
    m.finePrint.opacity = 0.75
    m.backVhs.blendColor = m.body
    scores = []
    if mv.rt > 0 then scores.push("{tomato} " + mv.rt.ToStr() + "%")
    if mv.ra > 0 then scores.push("AUDIENCE " + mv.ra.ToStr() + "%")
    m.backScores.text = rrJoin(scores, "  ·  ")
    m.backScores.color = m.body
    w = drawRating(m.ratingBox, mv.r, m.body, 44, 26)
    m.backScores.translation = [40 + w + 18, 774]
    drawBarcode(catNo)
    onLogoStatus()
end sub

' The rating, boxed; returns how wide the box is
function drawRating(holder as Object, rating as String, color as String, h as Integer, size as Integer) as Integer
    holder.removeChildren(holder.getChildren(-1, 0))
    if rating = "" then rating = "NR"
    w = Int(h * 0.7) + Len(rating) * Int(size * 0.6)
    rrFrame(holder, color, 0, 0, w, h, 2)
    l = holder.createChild("Label")
    rrSetFont(l, "spine", size)
    l.setFields({ text: rating, color: color, width: w, height: h, horizAlign: "center", vertAlign: "center" })
    return w
end function

' A barcode made from the movie's own numbers
sub drawBarcode(catNo as String)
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
    num.setFields({ text: catNo + "  0 " + Right("00000" + (Int(rnd01() * 99999)).ToStr(), 5), color: "0x111111FF", width: 134, horizAlign: "center", translation: [0, 39] })
end sub

sub layoutBack()
    ' Keep a slot for each photo until the network request finishes.
    photoH = 0
    photoW = 520
    if (m.top.stillUri <> "" or m.top.posterUri <> "") and not m.stillFailed
        photoH = 180
        if m.edition = "cinema"
            photoH = 218
            photoW = 600
        else if m.edition = "early"
            photoH = 125
        else if m.edition = "collector"
            photoH = 148
        end if
        if Len(m.backSum.text) > 330 then photoH = Int(photoH * 0.7)
    end if
    m.photo.visible = m.stillOk and photoH > 0
    y = 34
    if m.edition = "cinema" and photoH > 0
        m.photo.translation = [0, 0]
        y = photoH + 5
    end if
    m.backTitle.translation = [40, y]
    m.backLogo.translation = [60, y]
    if m.logoOk
        y = y + 114
    else if Len(m.backTitle.text) <= 16
        y = y + 96
    else
        y = y + 142
    end if
    m.backTag.visible = m.backTag.text <> ""
    if m.backTag.visible
        m.backTag.translation = [40, y]
        y = y + 40
        if Len(m.backTag.text) > 40 then y = y + 34
    end if
    if photoH > 0
        if m.edition <> "cinema"
            m.photo.translation = [40, y]
            y = y + photoH + 14
        end if
        m.photoMat.setFields({ width: photoW, height: photoH })
        m.insetPhoto.visible = m.edition = "classic" and m.insetPhoto.uri <> "" and m.insetPhoto.loadStatus = "ready"
        x = 4
        if m.insetPhoto.visible
            m.insetPhoto.setFields({ translation: [4, 4], width: 254, height: photoH - 8 })
            x = 262
        end if
        m.still.setFields({ translation: [x, 4], width: photoW - x - 4, height: photoH - 8 })
    end if
    m.backSum.translation = [40, y]
    room = 664 - y
    if room < 34 then room = 34
    m.backSum.height = room
    m.backSum.maxLines = Int(room / 32)
end sub

' The flat poster is only for when painting the box fails or runs long, so it loads only then
sub onPoster()
    m.plain.uri = ""
end sub

' ---------------------------------------------------------------- the painted front

' Shows the movie's painted box, or has it painted (while the VCR searches) and shows it when it's done
sub showBox(job as Object)
    m.boxArt.opacity = 0
    m.plain.visible = false
    m.plain.uri = ""
    m.wantK = job.k
    uri = m.boxes[job.k]
    if uri <> invalid
        showPainted(uri)
        return
    end if
    m.paintWait.control = "stop"
    m.paintWait.control = "start"
    if m.painters[job.k] <> invalid then return
    ' keep the evening's last few; older pictures make room
    job.drop = []
    while m.boxOrder.Count() >= 8
        old = m.boxOrder.Shift()
        job.drop.push(m.boxes[old])
        m.boxes.Delete(old)
    end while
    m.jobs = m.jobs + 1
    job.n = m.jobs
    t = CreateObject("roSGNode", "BoxPainter")
    t.job = job
    t.observeField("result", "onPainted")
    m.painters[job.k] = t
    t.control = "run"
end sub

sub onPainted(msg as Object)
    r = msg.getData()
    m.painters.Delete(r.k)
    if not r.ok
        print "VhsBox: couldn't paint the box for "; r.k
        if r.k = m.wantK then onPaintWait()
        return
    end if
    print "VhsBox: painted "; r.k; " in "; r.ms; " ms"
    m.boxes[r.k] = r.uri
    m.boxOrder.push(r.k)
    if r.k = m.wantK then showPainted(r.uri)
end sub

sub showPainted(uri as String)
    m.paintWait.control = "stop"
    m.plain.visible = false
    m.plain.uri = ""
    if m.painted.uri = uri and m.painted.loadStatus = "ready"
        m.boxArt.opacity = 1
    else
        m.painted.uri = uri
    end if
end sub

sub onPaintedStatus()
    want = m.boxes[m.wantK]
    if want = invalid or m.painted.loadStatus <> "ready" then return
    if want = m.painted.uri then m.artIn.control = "start"
end sub

' Painting is taking too long (or failed): show the poster flat for now
sub onPaintWait()
    if m.boxArt.opacity > 0 then return
    m.plain.uri = m.top.posterUri
    m.plain.visible = true
end sub

sub onStill()
    m.stillOk = false
    m.stillFailed = false
    m.still.uri = ""
    if m.backSide.visible then m.still.uri = m.top.stillUri
    layoutBack()
end sub

sub onStillStatus()
    if m.still.uri = "" then return
    st = m.still.loadStatus
    m.stillOk = st = "ready"
    if st = "failed" and m.still.uri <> m.top.posterUri and m.top.posterUri <> ""
        m.insetPhoto.uri = ""
        m.still.uri = m.top.posterUri
        return
    end if
    m.stillFailed = st = "failed"
    layoutBack()
end sub

' The movie's real title logo heads the back when Plex has one; until it's in (or if there's none), the title is
' typed. Logos are made for dark backgrounds, so on a light sleeve it's printed in black, as on the phone.
sub onLogo()
    m.backLogo.uri = m.top.logoUri
    onLogoStatus()
end sub

sub onLogoStatus()
    on = m.top.logoUri <> "" and m.backLogo.loadStatus = "ready"
    if m.edition = "early" or m.edition = "collector" then on = false
    m.logoOk = on
    if m.light
        m.backLogo.blendColor = "0x000000FF"
        m.backLogo.opacity = 0.86
    else
        m.backLogo.blendColor = "0xFFFFFFFF"
        m.backLogo.opacity = 1.0
    end if
    m.backLogo.visible = on
    m.backTitle.visible = not on
    layoutBack()
end sub
