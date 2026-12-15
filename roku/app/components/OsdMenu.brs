sub init()
    m.c = rrColors()
    m.rows = []
end sub

sub rebuild()
    m.top.removeChildren(m.top.getChildren(-1, 0))
    m.rows = []
    items = m.top.items
    if items = invalid then return
    w = m.top.width
    h = m.top.rowHeight
    y = 0
    for each it in items
        g = m.top.createChild("Group")
        g.translation = [0, y]
        row = { group: g }
        if m.top.style = "rows"
            row.hl = rrRect(g, m.c.white, 0, 0, w, h - 8)
            row.title = g.createChild("RichLine")
            row.title.setFields({ size: m.top.size, height: h - 8, translation: [16, 0], text: it.title })
            vs = m.top.valueSize
            if vs <= 0 then vs = m.top.size
            row.value = g.createChild("ShadowText")
            row.value.setFields({ size: vs, width: w - m.top.titleWidth - 8, height: h - 8, vertAlign: "center", translation: [m.top.titleWidth, 0] })
        else
            row.shade = rrRect(g, m.c.shadow, 6, 6, w, h)
            row.fill = rrRect(g, m.c.accent, 0, 0, w, h)
            row.frame = rrFrame(g, m.c.white, 0, 0, w, h, 3)
            row.label = g.createChild("ShadowText")
            row.label.setFields({ size: m.top.size, width: w, height: h, horizAlign: "center", vertAlign: "center", text: it.label })
        end if
        m.rows.push(row)
        y = y + h + m.top.gap
    end for
    restyle()
end sub

sub restyle()
    items = m.top.items
    if items = invalid then return
    for i = 0 to m.rows.Count() - 1
        row = m.rows[i]
        it = items[i]
        lit = m.top.active and i = m.top.focus
        if m.top.style = "rows"
            row.hl.visible = lit
            if lit
                row.title.setFields({ color: m.c.bg, shadow: 0 })
                row.value.setFields({ color: m.c.bg, shadow: 0, text: "◀ " + it.value + " ▶" })
            else
                row.title.setFields({ color: m.c.white, shadow: 3 })
                row.value.setFields({ color: m.c.muted, shadow: 3, text: it.value })
            end if
        else
            row.shade.visible = lit
            row.fill.visible = lit
            row.frame.visible = not lit
            if lit
                row.label.setFields({ color: m.c.bg, shadow: 0 })
            else
                row.label.setFields({ color: m.c.white, shadow: 3 })
            end if
        end if
    end for
end sub
