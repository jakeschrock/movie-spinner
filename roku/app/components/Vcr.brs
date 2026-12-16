sub init()
    m.vfdMode = m.top.findNode("vfdMode")
    m.vfdCount = m.top.findNode("vfdCount")
    m.vfdBig = m.top.findNode("vfdBig")
    m.vfdClock = m.top.findNode("vfdClock")
    m.recLight = m.top.findNode("recLight")
    m.recBlink = m.top.findNode("recBlink")
    m.playDown = m.top.findNode("playDown")
    m.chanLit = m.top.findNode("chanLit")
    m.chanLitText = m.top.findNode("chanLitText")
    m.tapeTitle = m.top.findNode("tapeTitle")
    m.trayUpAnim = m.top.findNode("trayUpAnim")
    m.trayDownAnim = m.top.findNode("trayDownAnim")
    m.thunkAnim = m.top.findNode("thunkAnim")
    m.ring = m.top.findNode("ring")
    rrSetFont(m.vfdMode, "vt", 30)
    rrSetFont(m.vfdCount, "vt", 30)
    rrSetFont(m.vfdBig, "vt", 64)
    m.bigSize = 64
    rrSetFont(m.vfdClock, "vt", 64)
    rrSetFont(m.chanLitText, "vt", 25)
    onDisplay()
    onChan()
end sub

sub onDisplay()
    m.vfdMode.text = m.top.mode
    m.vfdCount.text = m.top.count
    ' 64 fits 21 letters across the wide display, 48 fits 29, 40 fits 35 (the font gives every letter 0.4 of its size)
    size = 64
    if m.top.wide and not m.top.running
        n = Len(m.top.big)
        if n > 21 then size = 48
        if n > 29 then size = 40
    end if
    if size <> m.bigSize
        m.bigSize = size
        rrSetFont(m.vfdBig, "vt", size)
    end if
    m.vfdBig.text = UCase(m.top.big)
    m.vfdClock.text = m.top.clock
end sub

' Channel buttons 2-13 under the display; one is lit
sub onChan()
    c = m.top.chan
    m.chanLit.visible = c >= 0 and c < 12
    if c >= 0
        m.chanLit.translation = [429 + 54 * c, 170]
        m.chanLitText.text = (c + 2).ToStr()
    end if
end sub

sub onRec()
    if m.top.rec
        m.recBlink.control = "start"
    else
        m.recBlink.control = "stop"
        m.recLight.opacity = 0.25
    end if
end sub

' While it searches, or shows a tape's title, the clock gives its room to the titles
sub onRunning()
    wide = m.top.running or m.top.wide
    m.vfdClock.visible = not wide
    if wide then m.vfdBig.width = 560 else m.vfdBig.width = 390
    onDisplay()
end sub

sub onKey()
    m.playDown.visible = m.top.keyDown
end sub

' The tape's paper label: the title fills it, and long titles take two lines
sub onTapeTitle()
    t = m.top.tapeTitle
    n = Len(t)
    if n < 1 then n = 1
    size = Int(520 / (n * 0.55))
    if size > 46 then size = 46
    lines = 1
    if size < 28
        lines = 2
        size = Int(1000 / (n * 0.55))
        if size > 34 then size = 34
        if size < 18 then size = 18
    end if
    rrSetFont(m.tapeTitle, "black", size)
    m.tapeTitle.wrap = lines > 1
    m.tapeTitle.maxLines = lines
    m.tapeTitle.lineSpacing = 0
    m.tapeTitle.text = t
end sub

sub onTray()
    if m.top.trayUp
        m.trayDownAnim.control = "stop"
        m.trayUpAnim.control = "start"
    else
        m.trayUpAnim.control = "stop"
        m.trayDownAnim.control = "start"
    end if
end sub

sub onThunk()
    m.thunkAnim.control = "start"
end sub

' The yellow ring round the key the remote is on, with a dark edge so it shows on the silver
sub onFocusRect()
    m.ring.removeChildren(m.ring.getChildren(-1, 0))
    r = m.top.focusRect
    if r = invalid then return
    if r.Count() < 4 then return
    rrFrame(m.ring, "0x0A126099", r[0] - 2, r[1] - 2, r[2] + 4, r[3] + 4, 8)
    rrFrame(m.ring, "0xFFE14DFF", r[0], r[1], r[2], r[3], 4)
end sub
