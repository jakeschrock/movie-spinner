' The TV guide and watching its channels (see TvGuide.xml; what's on when is in TvSchedule.brs).
' Watching doesn't tell Plex anything: the episodes don't go on Continue Watching or get marked watched.

sub init()
    m.c = rrColors()
    for each id in ["playerLayer", "guide", "hint", "clock", "picBox", "pic", "picFrame", "iChan", "iTitle", "iEp", "iTime", "iBarBack", "iBar", "iPlot", "gDay", "gTimes", "gRows", "gNow", "gMsg", "watch", "noise", "wMsg", "wChan", "banner", "bNum", "bName", "bTitle", "bEp", "bTime", "bBar", "bCC", "wCC", "tick", "infoTimer", "bannerTimer", "ccTimer", "trackRoll", "trackRollB", "trackFlick", "trackFlickB"]
        m[id] = m.top.findNode(id)
    end for
    m.di = CreateObject("roDeviceInfo")
    rrFrame(m.picFrame, m.c.white, 96, 150, 560, 315, 4)

    m.server = invalid ' { uri, token, clientId }, from MainScene
    m.channels = []
    m.loading = false
    m.loaded = false
    m.loadedAt = 0
    m.loadError = ""
    m.tasks = []
    m.summaries = {} ' episode id -> its story, read from Plex when it's highlighted

    ' the guide
    m.mode = "guide" ' guide, or watch
    m.row = 0        ' the highlighted channel
    m.topRow = 0     ' the first channel on screen
    m.winStart = 0   ' the grid's first half hour (seconds)
    m.focusT = 0     ' the moment the highlight is on: moving up and down keeps to it
    m.focus = invalid
    m.cells = []
    m.rowBgs = {}

    ' watching
    m.watchRow = 0
    m.watchKey = ""
    m.video = invalid
    m.playing = invalid ' { ep, start, stop }
    m.playInfo = invalid
    m.direct = false
    m.session = ""
    m.tuneTask = invalid
    m.reg = CreateObject("roRegistrySection", "RentalRoulette")
    m.cc = (m.reg.Read("tvCC") = "1") ' subtitles on the channels: off until ◀ or ▶ turns them on

    m.hint.text = guideHint()
    m.tick.observeField("fire", "onTick")
    m.infoTimer.observeField("fire", "onInfoTimer")
    m.bannerTimer.observeField("fire", "onBannerTimer")
    m.ccTimer.observeField("fire", "onCcTimer")
end sub

' ---------------------------------------------------------------- sizes

function GX0() as Integer ' where the grid's time starts and ends, across the screen
    return 404
end function

function GX1() as Integer
    return 1824
end function

function WIN() as Integer ' the grid shows 90 minutes
    return 5400
end function

function ROWS() as Integer
    return 6
end function

function PITCH() as Integer ' a channel's row, with the gap under it
    return 76
end function

function AHEAD() as Integer ' how far ahead the guide goes
    return 12 * 3600
end function

' ---------------------------------------------------------------- from MainScene

function open(p as Dynamic) as Dynamic
    setServer(p)
    m.mode = "guide"
    m.guide.visible = true
    m.watch.visible = false
    m.winStart = tvHalfHour(tvNow())
    m.focusT = tvNow()
    ' every time the guide opens, look again for new or changed channels (it shows what it has meanwhile)
    if m.loaded and tvNow() - m.loadedAt > 60 then m.loadedAt = 0
    load(invalid)
    refocus()
    renderAll()
    m.tick.control = "start"
    return invalid
end function

' Read the channels from Plex, unless they were read in the last half hour
function load(p as Dynamic) as Dynamic
    setServer(p)
    if m.server = invalid or m.loading then return invalid
    if m.loaded and tvNow() - m.loadedAt < 1800 then return invalid
    m.loading = true
    m.top.status = "loading"
    m.hint.text = "LOOKING FOR CHANNEL CHANGES IN PLEX…"
    m.channelTask = tvTask("channels", {}, "onChannels")
    return invalid
end function

function close(p as Dynamic) as Dynamic
    stopVideo()
    noise(false, "")
    m.tick.control = "stop"
    m.infoTimer.control = "stop"
    m.bannerTimer.control = "stop"
    m.mode = "guide"
    m.watch.visible = false
    m.guide.visible = true
    return invalid
end function

function reset(p as Dynamic) as Dynamic
    close(invalid)
    if m.channelTask <> invalid then m.channelTask.unobserveField("result")
    m.channelTask = invalid
    m.loading = false
    m.server = invalid
    m.channels = []
    m.loaded = false
    m.loadedAt = 0
    m.loadError = ""
    m.summaries = {}
    m.row = 0
    m.topRow = 0
    m.focus = invalid
    m.top.channelCount = -1
    m.top.status = ""
    return invalid
end function

sub setServer(p as Dynamic)
    if p = invalid then return
    m.server = { uri: p.uri, token: p.token, clientId: p.clientId }
end sub

function key(k as Dynamic) as Dynamic
    if m.mode = "watch" then return watchKey(k)
    return guideKey(k)
end function

' ---------------------------------------------------------------- Plex

function tvTask(kind as String, params as Object, callback as String) as Dynamic
    if m.server = invalid then return invalid
    params.clientId = m.server.clientId
    params.uri = m.server.uri
    params.token = m.server.token
    t = CreateObject("roSGNode", "PlexTask")
    t.kind = kind
    t.params = params
    if callback <> "" then t.observeField("result", callback)
    t.control = "RUN"
    keep = [t]
    for each old in m.tasks
        if old.state = "run" or old.state = "init" then keep.push(old)
    end for
    m.tasks = keep
    return t
end function

sub onChannels(e as Object)
    r = e.getData()
    m.loading = false
    m.hint.text = guideHint()
    if not r.ok
        m.loadError = r.error
        m.loadedAt = 0
        m.top.status = "error"
        if m.top.visible and m.mode = "guide" then renderAll()
        return
    end if
    m.loadError = ""
    curKey = ""
    if m.row < m.channels.Count() then curKey = m.channels[m.row].key
    list = r.channels
    if r.failedParts > 0
        for each old in m.channels
            if r.failedSections.DoesExist(old.section) or r.failedChannels.DoesExist(old.key) then list.push(old)
        end for
        m.loadError = "Some channels couldn’t update"
    end if
    ' Resolve number collisions after restoring channels from failed reads.
    list.SortBy("name", "i")
    list.SortBy("num")
    used = {}
    for each ch in list
        while used.DoesExist(ch.num.ToStr())
            ch.num = ch.num + 1
        end while
        used[ch.num.ToStr()] = true
        tvPrepare(ch)
    end for
    m.channels = list
    m.row = 0
    for i = 0 to list.Count() - 1
        if list[i].key = curKey then m.row = i
        if list[i].key = m.watchKey then m.watchRow = i
    end for
    m.loaded = (r.failedParts = 0)
    if m.loaded then m.loadedAt = tvNow() else m.loadedAt = 0
    m.top.channelCount = list.Count()
    if m.loaded then m.top.status = "" else m.top.status = "error"
    if m.top.visible and m.mode = "guide"
        refocus()
        renderAll()
    end if
end sub

' A picture from your Plex server, resized by Plex
function photoUrl(path as String, w as Integer, h as Integer) as String
    if path = "" or m.server = invalid then return ""
    q = "width=" + w.ToStr() + "&height=" + h.ToStr() + "&minSize=1&upscale=1&url=" + rrEscape(path)
    return m.server.uri + "/photo/:/transcode?" + q + "&X-Plex-Token=" + rrEscape(m.server.token)
end function

' ---------------------------------------------------------------- the guide: the remote

function guideHint() as String
    return "▲▼ CHANNELS   ◀▶ TIME   ▶▶ LATER   ◀◀ NOW   OK WATCH   ✱ RELOAD   BACK TO THE VCR"
end function

function guideKey(k as String) as String
    if k = "back" then return "close"
    if k = "options" ' ✱: look for new or changed channels now
        if not m.loading
            m.loadedAt = 0
            load(invalid)
            if m.channels.Count() = 0 then renderAll()
        end if
        return ""
    end if
    n = m.channels.Count()
    if n = 0
        if (k = "OK" or k = "play") and not m.loading
            m.loadedAt = 0
            load(invalid)
            renderAll()
        end if
        return ""
    end if
    if k = "up" or k = "down"
        r = m.row - 1
        if k = "down" then r = m.row + 1
        if r < 0 or r >= n then return ""
        oldTop = m.topRow
        m.row = r
        refocus()
        if m.topRow <> oldTop then renderAll() else renderFocus()
    else if k = "right"
        moveRight()
    else if k = "left"
        moveLeft()
    else if k = "fastforward"
        later()
    else if k = "rewind" or k = "replay"
        backToNow()
    else if k = "OK" or k = "play"
        tune(m.row)
    end if
    return ""
end function

' Highlight what's on the highlighted channel at the highlight's moment (never earlier than now), and keep
' that channel on screen
sub refocus()
    m.focus = invalid
    n = m.channels.Count()
    if n = 0 then return
    if m.row >= n then m.row = n - 1
    t = m.focusT
    now = tvNow()
    if t < now then t = now
    if t < m.winStart then t = m.winStart
    m.focus = tvProgramAt(m.channels[m.row], t)
    if m.row < m.topRow then m.topRow = m.row
    if m.row >= m.topRow + ROWS() then m.topRow = m.row - ROWS() + 1
    most = n - ROWS()
    if most < 0 then most = 0
    if m.topRow > most then m.topRow = most
end sub

' The next program along; the grid moves on half an hour at a time to show it
sub moveRight()
    if m.focus = invalid then return
    nxt = tvProgramAt(m.channels[m.row], m.focus.stop)
    if nxt = invalid then return
    if nxt.start > tvNow() + AHEAD() then return
    m.focus = nxt
    m.focusT = nxt.start
    moved = false
    while nxt.start > m.winStart + WIN() - 600
        m.winStart = m.winStart + 1800
        moved = true
    end while
    if moved then renderAll() else renderFocus()
end sub

' The program before, back as far as what's on now
sub moveLeft()
    if m.focus = invalid then return
    now = tvNow()
    if m.focus.start <= now then return
    prev = tvProgramAt(m.channels[m.row], m.focus.start - 1)
    if prev = invalid then return
    m.focus = prev
    m.focusT = prev.start
    if m.focusT < now then m.focusT = now
    first = tvHalfHour(now)
    moved = false
    while prev.start < m.winStart and m.winStart > first
        m.winStart = m.winStart - 1800
        moved = true
    end while
    if moved then renderAll() else renderFocus()
end sub

' ▶▶: the next 90 minutes
sub later()
    if m.winStart + WIN() > tvHalfHour(tvNow()) + AHEAD() then return
    m.winStart = m.winStart + WIN()
    m.focusT = m.winStart
    refocus()
    renderAll()
end sub

' ◀◀: back to what's on now
sub backToNow()
    m.winStart = tvHalfHour(tvNow())
    m.focusT = tvNow()
    refocus()
    renderAll()
end sub

' The clock moves the guide along with it, and every half hour the channels are read again from Plex
' (to pick up changes to the collections)
sub onTick()
    m.clock.text = rrClock(true)
    if m.mode = "watch"
        updateBannerTime()
        return
    end if
    now = tvNow()
    first = tvHalfHour(now)
    if m.winStart < first then m.winStart = first
    if m.focus <> invalid
        if m.focus.stop <= now
            m.focusT = now
            refocus()
        end if
    end if
    renderAll()
    if now - m.loadedAt >= 1800 then load(invalid)
end sub

' ---------------------------------------------------------------- the guide: drawing

function xOf(t as Integer) as Float
    return GX0() + (t - m.winStart) * (GX1() - GX0()) / WIN()
end function

sub clearGroup(g as Object)
    g.removeChildrenIndex(g.getChildCount(), 0)
end sub

sub renderAll()
    m.clock.text = rrClock(true)
    renderGrid()
    renderFocus()
end sub

sub renderGrid()
    clearGroup(m.gTimes)
    clearGroup(m.gRows)
    clearGroup(m.gNow)
    m.cells = []
    m.rowBgs = {}
    nl = Chr(10)

    n = m.channels.Count()
    msg = ""
    if n = 0
        if m.loading or (not m.loaded and m.loadError = "")
            msg = "TUNING IN YOUR CHANNELS…"
        else if m.loadError <> ""
            msg = "NO SIGNAL: " + UCase(m.loadError) + nl + nl + "OK TRIES AGAIN"
        else
            msg = "NO CHANNELS YET" + nl + nl + "IN PLEX, MAKE A COLLECTION NAMED LIKE “CH 4 SEINFELD”" + nl + "AND PUT THE SHOWS FOR THAT CHANNEL IN IT." + nl + nl + "OK LOOKS AGAIN"
        end if
    end if
    m.gMsg.text = msg
    m.gMsg.visible = msg <> ""

    ' the day, and each half hour with a tick before it
    m.gDay.text = tvDay(m.winStart)
    for i = 0 to 2
        t = m.winStart + i * 1800
        x = xOf(t)
        rrRect(m.gTimes, m.c.muted, x, 10, 3, 30)
        l = m.gTimes.createChild("ShadowText")
        l.setFields({ translation: [x + 14, 0], height: 50, vertAlign: "center", size: 36, text: tvClock(t, true) })
    end for
    if n = 0 then return

    last = m.topRow + ROWS() - 1
    if last > n - 1 then last = n - 1
    now = tvNow()
    winEnd = m.winStart + WIN()
    for i = m.topRow to last
        ch = m.channels[i]
        row = m.gRows.createChild("Group")
        row.translation = [0, (i - m.topRow) * PITCH()]
        m.rowBgs[i.ToStr()] = rrRect(row, m.c.shadow, 96, 0, 300, 70)
        num = row.createChild("ShadowText")
        num.setFields({ translation: [100, 0], width: 88, height: 70, vertAlign: "center", horizAlign: "center", size: 52, color: m.c.accent, text: ch.num.ToStr() })
        nm = row.createChild("ShadowText")
        nm.setFields({ translation: [192, 0], width: 196, height: 70, vertAlign: "center", size: 30, wrap: true, maxLines: 2, text: UCase(ch.name) })

        progs = tvProgramsBetween(ch, m.winStart, winEnd)
        if progs.Count() = 0 then addCell(row, i, invalid, GX0(), GX1(), "NOTHING ON THIS CHANNEL")
        for each p in progs
            x0 = xOf(p.start)
            if x0 < GX0() then x0 = GX0()
            x1 = xOf(p.stop)
            if x1 > GX1() then x1 = GX1()
            if x1 - x0 >= 10
                ' a channel of one show names its episodes; a mix names the shows
                label = ""
                if ch.oneShow then label = p.ep.t
                if label = "" then label = tvTitle(p.ep)
                label = UCase(label)
                if p.start < m.winStart then label = "◀ " + label
                addCell(row, i, p, x0, x1, label)
            end if
        end for
    end for

    ' now: a gold notch in the time bar, and a faint line down the grid
    if now >= m.winStart and now < winEnd
        shown = last - m.topRow + 1
        x = xOf(now)
        rrRect(m.gNow, m.c.gold, x - 3, 0, 6, 50)
        bar = rrRect(m.gNow, m.c.gold, x - 1, 50, 3, 8 + shown * PITCH() - 6)
        bar.opacity = 0.5
    end if
end sub

' One program's block on its channel's row (6 pixels short, for the gap to the next)
sub addCell(row as Object, i as Integer, p as Dynamic, x0 as Float, x1 as Float, label as String)
    r = rrRect(row, m.c.card, x0, 0, x1 - x0 - 6, 70)
    l = invalid
    if x1 - x0 > 56
        l = row.createChild("ShadowText")
        l.setFields({ translation: [x0 + 14, 0], width: x1 - x0 - 34, height: 70, vertAlign: "center", size: 36, text: label })
    end if
    start = 0
    if p <> invalid then start = p.start
    m.cells.push({ row: i, start: start, rect: r, label: l })
end sub

' The highlight: the program in yellow, its channel lit, and its details at the top
sub renderFocus()
    for each c in m.cells
        lit = false
        if m.focus <> invalid then lit = (c.row = m.row and c.start = m.focus.start)
        if lit then c.rect.color = m.c.accent else c.rect.color = m.c.card
        if c.label <> invalid
            if lit
                c.label.color = m.c.shadow
                c.label.shadow = 0
            else
                c.label.color = m.c.white
                c.label.shadow = 3
            end if
        end if
    end for
    for each id in m.rowBgs
        if id = m.row.ToStr() then m.rowBgs[id].color = m.c.card else m.rowBgs[id].color = m.c.shadow
    end for
    renderInfo()
end sub

' "40 MIN", "2 HR 10 MIN"
function inText(secs as Integer) as String
    mins = Int(secs / 60 + 0.5)
    if mins < 60 then return mins.ToStr() + " MIN"
    s = (mins \ 60).ToStr() + " HR"
    if mins mod 60 > 0 then s = s + " " + (mins mod 60).ToStr() + " MIN"
    return s
end function

sub renderInfo()
    p = m.focus
    show = p <> invalid
    for each node in [m.picBox, m.iChan, m.iTitle, m.iEp, m.iTime, m.iPlot, m.iBar, m.iBarBack]
        node.visible = show
    end for
    if not show then return
    ch = m.channels[m.row]
    e = p.ep
    now = tvNow()
    m.iChan.text = "CH " + ch.num.ToStr() + " · " + UCase(ch.name)
    m.iTitle.text = UCase(tvTitle(e))
    m.iEp.text = tvEpisodeLine(e)
    t = tvSpan(p.start, p.stop) + " · " + inText(p.stop - p.start)
    onNow = p.start <= now and now < p.stop
    if onNow
        t = t + " · ON NOW, " + inText(p.stop - now) + " LEFT"
        m.iBar.width = 420 * (now - p.start) / (p.stop - p.start)
    else
        t = t + " · STARTS IN " + inText(p.start - now)
    end if
    m.iTime.text = t
    m.iBar.visible = onNow
    m.iBarBack.visible = onNow
    m.pic.uri = photoUrl(e.th, 560, 315)
    story = m.summaries[e.k]
    if story = invalid
        m.iPlot.text = ""
        m.infoTimer.control = "stop"
        m.infoTimer.control = "start"
    else
        m.iPlot.text = story
    end if
end sub

' The highlight has stayed put a moment: read its story from Plex
sub onInfoTimer()
    if m.focus = invalid or m.mode <> "guide" then return
    k = m.focus.ep.k
    if m.summaries.DoesExist(k) then return
    tvTask("details", { key: k }, "onSummary")
end sub

sub onSummary(e as Object)
    r = e.getData()
    k = r.key
    if k = invalid then return
    story = ""
    if r.ok then story = r.summary
    m.summaries[k] = story
    if m.mode = "guide" and m.focus <> invalid
        if m.focus.ep.k = k then m.iPlot.text = story
    end if
end sub

' ---------------------------------------------------------------- watching

' Tune in a channel (by its row; past either end, round to the other)
sub tune(row as Integer)
    n = m.channels.Count()
    if n = 0 then return
    m.watchRow = (row + n) mod n
    ch = m.channels[m.watchRow]
    m.watchKey = ch.key
    m.mode = "watch"
    m.guide.visible = false
    m.watch.visible = true
    m.infoTimer.control = "stop"
    stopVideo()
    noise(true, "")
    s = ch.num.ToStr()
    if Len(s) < 2 then s = "0" + s
    m.wChan.text = "CH " + s
    startProgram(tvNow())
end sub

' Play what's on the channel at moment t (now, or when what just finished was due to end)
sub startProgram(t as Integer)
    m.playing = tvProgramAt(m.channels[m.watchRow], t)
    m.playInfo = invalid
    if m.playing = invalid
        noise(true, "NOTHING ON THIS CHANNEL")
        showBanner()
        return
    end if
    showBanner()
    m.tuneTask = tvTask("details", { key: m.playing.ep.k }, "onTuneDetails")
end sub

sub onTuneDetails(e as Object)
    r = e.getData()
    if m.mode <> "watch" or m.playing = invalid or m.tuneTask = invalid then return
    if not e.getRoSGNode().isSameNode(m.tuneTask) then return ' an answer for a channel since changed
    if not r.ok
        noise(true, "NO SIGNAL" + Chr(10) + UCase(r.error))
        return
    end if
    m.playInfo = r
    want = subtitleWanted(r)
    if want <> ""
        m.tuneTask = tvTask("setStream", { partId: r.partId, which: "subtitle", id: want }, "onTuneStream")
        return
    end if
    playNow()
end sub

' Subtitles follow the CC switch (◀ or ▶ while watching), not each file's own default. The choice is saved in
' Plex for that episode, as Plex's own apps do, and Plex then sends the picture with or without them.
' "" = it's already right.
function subtitleWanted(i as Object) as String
    if i.partId = "" then return ""
    if not m.cc
        if i.subtitles then return "0"
        return ""
    end if
    if i.subtitles or i.subs.Count() = 0 then return ""
    for each t in i.subs ' English, and not just the forced or commentary ones, if there is one
        n = LCase(t.name)
        if Left(n, 7) = "english" and Instr(1, n, "forced") = 0 and Instr(1, n, "commentary") = 0 then return t.id
    end for
    for each t in i.subs
        if Left(LCase(t.name), 7) = "english" then return t.id
    end for
    return i.subs[0].id
end function

sub onTuneStream(e as Object)
    r = e.getData()
    if m.mode <> "watch" or m.playInfo = invalid or m.tuneTask = invalid then return
    if not e.getRoSGNode().isSameNode(m.tuneTask) then return
    if r.ok then m.playInfo.subtitles = (r.id <> "0") ' if Plex wouldn't change it, it plays as it was
    playNow()
end sub

sub playNow()
    m.direct = canDirectPlay(m.playInfo)
    openVideo()
end sub

' ◀ or ▶ while watching: subtitles on or off, for every channel, remembered on this TV. What's on starts
' again from where it is now, with or without them. (Not ✱: Roku TVs keep it for their own picture settings
' while a video plays, so the app never hears it; ✱ still works on Roku players.)
sub toggleCC()
    m.cc = not m.cc
    v = "0"
    if m.cc then v = "1"
    m.reg.Write("tvCC", v)
    m.reg.Flush()
    note = "CC OFF"
    if m.cc then note = "CC ON"
    i = m.playInfo
    restart = (i <> invalid and m.playing <> invalid)
    if restart
        if m.cc and i.subs.Count() = 0
            note = "CC ON · NONE ON THIS SHOW"
            restart = false
        else if not m.cc and not i.subtitles
            restart = false
        end if
    end if
    m.wCC.text = note
    m.wCC.visible = true
    m.ccTimer.control = "stop"
    m.ccTimer.control = "start"
    if restart
        stopVideo()
        noise(true, "")
        startProgram(tvNow()) ' this shows the banner, with the new setting
    else
        showBanner()
    end if
end sub

sub onCcTimer()
    m.wCC.visible = false
end sub

' Start the player where the program is now (the TV's clock says how far in)
sub openVideo()
    stopVideo()
    p = m.playing
    offset = tvNow() - p.start
    if offset < 0 then offset = 0
    if offset > p.stop - p.start - 3 ' it's over already: on to what's next
        startProgram(p.stop)
        return
    end if
    c = CreateObject("roSGNode", "ContentNode")
    c.title = tvTitle(p.ep)
    if m.direct
        c.url = directUrl(m.playInfo)
        if m.playInfo.container = "mkv" then c.streamFormat = "mkv" else c.streamFormat = "mp4"
    else
        c.url = transcodeUrl(p.ep.k)
        c.streamFormat = "hls"
    end if
    if offset > 0 then c.PlayStart = offset
    v = m.playerLayer.createChild("Video")
    v.width = 1920
    v.height = 1080
    v.enableUI = false ' no seek bar or spinner: it's live TV, and the tape noise shows it tuning in
    v.observeField("state", "onVideoState")
    v.content = c
    v.control = "play"
    m.video = v
end sub

sub stopVideo()
    if m.video <> invalid
        m.video.unobserveField("state")
        m.video.control = "stop"
        m.playerLayer.removeChild(m.video)
        m.video = invalid
    end if
    if not m.direct and m.session <> ""
        tvTask("ping", { url: m.server.uri + "/video/:/transcode/universal/stop?session=" + m.session }, "")
        m.session = ""
    end if
end sub

sub onVideoState(e as Object)
    st = e.getData()
    if m.video = invalid then return
    if st = "playing"
        noise(false, "")
        updateBannerTime()
        if m.banner.visible
            m.bannerTimer.control = "stop"
            m.bannerTimer.control = "start"
        end if
    else if st = "paused"
        showBanner()
    else if st = "finished"
        done = m.playing
        stopVideo()
        noise(true, "")
        t = tvNow()
        if done.stop > t then t = done.stop
        startProgram(t)
    else if st = "error"
        msg = m.video.errorMsg
        if m.direct
            ' this TV couldn't play the file as it is: Plex converts it, from where the program is now
            m.direct = false
            openVideo()
        else
            stopVideo()
            noise(true, "NO SIGNAL" + Chr(10) + UCase(msg))
        end if
    end if
end sub

function watchKey(k as String) as String
    if k = "back"
        ' back to the guide, on this channel
        stopVideo()
        noise(false, "")
        m.bannerTimer.control = "stop"
        m.ccTimer.control = "stop"
        m.wCC.visible = false
        m.mode = "guide"
        m.watch.visible = false
        m.guide.visible = true
        m.row = m.watchRow
        m.winStart = tvHalfHour(tvNow())
        m.focusT = tvNow()
        refocus()
        renderAll()
        return ""
    end if
    if k = "up"
        tune(m.watchRow + 1) ' channel up: the next number
    else if k = "down"
        tune(m.watchRow - 1)
    else if k = "left" or k = "right" or k = "options"
        toggleCC()
    else if k = "play"
        if m.video <> invalid
            if m.video.state = "paused"
                m.video.control = "resume"
            else if m.video.state = "playing"
                m.video.control = "pause"
            end if
        end if
    else
        showBanner() ' OK and the rest: what's on
    end if
    return ""
end function

' The tape noise, rolling up black, with a word in the middle (NO SIGNAL…) or none while it tunes in
sub noise(on as Boolean, msg as String)
    m.noise.visible = on
    m.wMsg.text = msg
    ctl = "stop"
    if on then ctl = "start"
    for each a in [m.trackRoll, m.trackRollB, m.trackFlick, m.trackFlickB]
        a.control = ctl
    end for
end sub

' The channel's number in the corner and what's on along the bottom, for a few seconds (and while paused)
sub showBanner()
    if m.watchRow >= m.channels.Count() then return
    ch = m.channels[m.watchRow]
    m.bNum.text = ch.num.ToStr()
    cc = "OFF"
    if m.cc then cc = "ON"
    m.bCC.text = "◀ ▶ SUBTITLES " + cc
    m.bName.text = UCase(ch.name)
    p = m.playing
    if p = invalid
        m.bTitle.text = "NOTHING ON"
        m.bEp.text = ""
        m.bTime.text = ""
        m.bBar.width = 0
    else
        m.bTitle.text = UCase(tvTitle(p.ep))
        m.bEp.text = tvEpisodeLine(p.ep)
        updateBannerTime()
    end if
    m.banner.visible = true
    m.wChan.visible = true
    m.bannerTimer.control = "stop"
    if m.video <> invalid
        if m.video.state = "playing" then m.bannerTimer.control = "start"
    end if
end sub

sub updateBannerTime()
    p = m.playing
    if p = invalid then return
    now = tvNow()
    t = tvSpan(p.start, p.stop)
    if now < p.stop then t = t + " · " + inText(p.stop - now) + " LEFT"
    if m.video <> invalid
        if m.video.state = "paused" then t = "‖ PAUSED · " + t
    end if
    m.bTime.text = t
    frac = (now - p.start) / (p.stop - p.start)
    if frac < 0 then frac = 0
    if frac > 1 then frac = 1
    m.bBar.width = 420 * frac
end sub

sub onBannerTimer()
    if m.video <> invalid
        if m.video.state = "paused" then return
    end if
    m.banner.visible = false
    m.wChan.visible = false
end sub

' ---------------------------------------------------------------- playing a file (as MainScene does for movies)

' Play the file as it is when this TV can; otherwise Plex converts it on the fly
function canDirectPlay(i as Object) as Boolean
    if i.partKey = "" or i.subtitles then return false
    if i.container <> "mkv" and i.container <> "mp4" and i.container <> "mov" and i.container <> "m4v" then return false
    videoCodecs = { h264: "mpeg4 avc", hevc: "hevc", vp9: "vp9", av1: "av1", mpeg2video: "mpeg2" }
    audioCodecs = { aac: "aac", ac3: "ac3", eac3: "eac3", mp3: "mp3", flac: "flac", opus: "opus", alac: "alac" }
    vc = videoCodecs[i.videoCodec]
    ac = audioCodecs[i.audioCodec]
    if vc = invalid or ac = invalid then return false
    v = m.di.CanDecodeVideo({ Codec: vc })
    a = m.di.CanDecodeAudio({ Codec: ac })
    return rrIsTrue(v.result) and rrIsTrue(a.result)
end function

function directUrl(i as Object) as String
    q = "X-Plex-Token=" + rrEscape(m.server.token) + "&X-Plex-Client-Identifier=" + rrEscape(m.server.clientId) + "&X-Plex-Product=Flick%20Pick"
    return m.server.uri + i.partKey + "?" + q
end function

' Plex's own streaming: copies the picture when it can and converts the rest
function transcodeUrl(k as String) as String
    m.session = m.di.GetRandomUUID()
    q = "path=" + rrEscape("/library/metadata/" + k)
    q = q + "&mediaIndex=0&partIndex=0&protocol=hls&fastSeek=1&directPlay=0&directStream=1&directStreamAudio=1"
    q = q + "&videoQuality=100&maxVideoBitrate=20000&videoResolution=1920x1080&subtitleSize=100&audioBoost=100"
    q = q + "&subtitles=burn&location=lan&session=" + m.session + "&X-Plex-Session-Identifier=" + m.session
    q = q + "&X-Plex-Product=Flick%20Pick&X-Plex-Version=1.0&X-Plex-Platform=Chrome&X-Plex-Device=Roku"
    q = q + "&X-Plex-Client-Identifier=" + rrEscape(m.server.clientId) + "&X-Plex-Token=" + rrEscape(m.server.token)
    return m.server.uri + "/video/:/transcode/universal/start.m3u8?" + q
end function
