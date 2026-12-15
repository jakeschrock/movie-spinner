sub init()
    m.back = m.top.findNode("back")
    m.front = m.top.findNode("front")
    restyle()
end sub

sub restyle()
    rrSetFont(m.front, m.top.fontKind, m.top.size)
    rrSetFont(m.back, m.top.fontKind, m.top.size)
    update()
end sub

sub update()
    for each l in [m.back, m.front]
        l.text = m.top.text
        l.width = m.top.width
        l.height = m.top.height
        l.horizAlign = m.top.horizAlign
        l.vertAlign = m.top.vertAlign
        l.wrap = m.top.wrap
        l.maxLines = m.top.maxLines
        l.lineSpacing = m.top.lineSpacing
    end for
    m.front.color = m.top.color
    m.back.color = m.top.shadowColor
    s = m.top.shadow
    m.back.translation = [s, s]
    m.back.visible = s > 0
end sub
