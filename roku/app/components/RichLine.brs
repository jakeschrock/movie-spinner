sub rebuild()
    m.top.removeChildren(m.top.getChildren(-1, 0))
    txt = m.top.text
    if txt = "" then return
    size = m.top.size
    fm = rrFontMetrics(m.top.fontKind)
    gap = size * fm.space
    top = 0.0
    if m.top.height > 0 then top = (m.top.height - size * fm.line) / 2

    ' Text and {icons}, in order
    parts = []
    rest = txt
    while true
        a = Instr(1, rest, "{")
        if a = 0 then exit while
        b = Instr(a, rest, "}")
        if b = 0 then exit while
        parts.push({ text: Left(rest, a - 1) })
        parts.push({ icon: Mid(rest, a + 1, b - a - 1) })
        rest = Mid(rest, b + 1)
    end while
    parts.push({ text: rest })

    placed = []
    x = 0.0
    spaceNext = false
    for each part in parts
        if part.icon <> invalid
            if spaceNext and placed.Count() > 0 then x = x + gap
            ih = Int(size * fm.capH * 1.35 + 0.5)
            iy = top + size * (fm.capMid + 0.02) - ih / 2
            placed.push({ icon: addIcon(part.icon, ih, iy), w: ih, x: x })
            x = x + ih
            spaceNext = false
        else
            piece = part.text
            word = piece.Trim()
            if word = ""
                if piece <> "" then spaceNext = true
            else
                if Left(piece, 1) = " " then spaceNext = true
                if spaceNext and placed.Count() > 0 then x = x + gap
                l = addText(word)
                placed.push({ label: l, w: l.w, x: x })
                x = x + l.w
                spaceNext = (Right(piece, 1) = " ")
            end if
        end if
    end for

    ' A line wider than its room loses the end of its last words (Label adds the …)
    w = m.top.width
    if w > 0 and x > w and placed.Count() > 0
        last = placed[placed.Count() - 1]
        if last.label <> invalid
            room = w - last.x
            if room > size
                for each l in [last.label.back, last.label.front]
                    l.width = room
                end for
                x = w
            end if
        end if
    end if

    shift = 0.0
    if w > 0
        if m.top.horizAlign = "center" then shift = (w - x) / 2
        if m.top.horizAlign = "right" then shift = w - x
        if shift < 0 then shift = 0
    end if
    for each it in placed
        if it.label <> invalid
            it.label.front.translation = [it.x + shift, top]
            it.label.back.translation = [it.x + shift + m.top.shadow, top + m.top.shadow]
        else
            it.icon.front.translation = [it.x + shift, it.icon.y]
            it.icon.back.translation = [it.x + shift + m.top.shadow, it.icon.y + m.top.shadow]
        end if
    end for
end sub

' A word, with its shadow behind it; returns the two labels and the width of the word
function addText(word as String) as Object
    s = m.top.shadow
    back = m.top.createChild("Label")
    front = m.top.createChild("Label")
    for each l in [back, front]
        rrSetFont(l, m.top.fontKind, m.top.size)
        l.text = word
    end for
    back.color = m.top.shadowColor
    back.visible = s > 0
    front.color = m.top.color
    w = front.boundingRect().width
    if w <= 0 then w = Len(word) * m.top.size * rrFontMetrics(m.top.fontKind).space
    return { back: back, front: front, w: w }
end function

function addIcon(name as String, ih as Integer, y as Float) as Object
    back = m.top.createChild("Poster")
    front = m.top.createChild("Poster")
    back.uri = "pkg:/images/icon_" + name + "_shape.png"
    back.blendColor = m.top.shadowColor
    back.visible = m.top.shadow > 0
    front.uri = "pkg:/images/icon_" + name + ".png"
    for each p in [back, front]
        p.loadDisplayMode = "scaleToFit"
        p.loadWidth = ih
        p.loadHeight = ih
        p.width = ih
        p.height = ih
    end for
    return { back: back, front: front, y: y }
end function
