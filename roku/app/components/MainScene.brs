' Rental Roulette's screen: the spin setup, the VCR, the pick's VHS box, Plex sign-in, and the player.
' Movies come straight from your Plex server on your home network. No AI, nothing to pay for.

sub init()
    m.c = rrColors()
    m.top.backgroundColor = m.c.bg
    m.top.backgroundUri = ""
    m.di = CreateObject("roDeviceInfo")
    m.reg = CreateObject("roRegistrySection", "RentalRoulette")
    m.uptime = CreateObject("roTimespan")

    m.clockText = m.top.findNode("clock")
    m.status = m.top.findNode("status")
    m.setup = m.top.findNode("setup")
    m.rows = m.top.findNode("rows")
    m.countLine = m.top.findNode("countLine")
    m.playBtn = m.top.findNode("playBtn")
    m.vcr = m.top.findNode("vcr")
    m.stageTitle = m.top.findNode("stageTitle")
    m.stageMeta = m.top.findNode("stageMeta")
    m.dim = m.top.findNode("dim")
    m.picked = m.top.findNode("picked")
    m.vhs = m.top.findNode("vhs")
    m.actions = m.top.findNode("actions")
    m.overlay = m.top.findNode("overlay")
    m.panel = m.top.findNode("panel")
    m.signin = m.top.findNode("signin")
    m.signinCode = m.top.findNode("signinCode")
    m.signinStatus = m.top.findNode("signinStatus")
    m.toastBox = m.top.findNode("toast")
    m.toastBg = m.top.findNode("toastBg")
    m.toastText = m.top.findNode("toastText")
    m.seqTimer = m.top.findNode("seqTimer")
    m.clockTimer = m.top.findNode("clockTimer")
    m.refreshTimer = m.top.findNode("refreshTimer")
    m.pinTimer = m.top.findNode("pinTimer")
    m.toastTimer = m.top.findNode("toastTimer")
    m.timelineTimer = m.top.findNode("timelineTimer")
    m.pickedIn = m.top.findNode("pickedIn")
    m.pickedOut = m.top.findNode("pickedOut")
    m.setupIn = m.top.findNode("setupIn")
    rrFrame(m.top.findNode("signinFrame"), m.c.white, 360, 224, 1200, 700, 4)

    ' saved on this Roku
    m.clientId = m.reg.Read("clientId")
    if m.clientId = ""
        m.clientId = "rental-roulette-roku-" + m.di.GetRandomUUID()
        m.reg.Write("clientId", m.clientId)
        m.reg.Flush()
    end if
    m.token = m.reg.Read("token")
    m.server = loadJson("server")
    m.sections = loadJson("sections")
    m.sound = m.reg.Read("sound") <> "off"

    ' this visit
    m.movies = []
    m.loaded = false
    m.loading = false
    m.loadError = ""
    m.filter = { show: "all", genre: "", length: "", decade: "", rt: "" }
    m.rowIds = ["show", "genre", "length", "decade", "rt"]
    m.rowIndex = 0
    m.area = "play"
    m.ui = "setup"
    m.actionIds = ["watch", "again", "turn", "setup"]
    m.actionIndex = 0
    m.pick = invalid
    m.tasks = []
    m.pin = invalid
    m.pinChecking = false
    m.video = invalid
    m.session = ""
    m.pending = ""
    m.overlayIds = []
    m.overlayIndex = 0
    m.overlayKind = ""
    m.serverList = []

    ' the box sits top left; turned over, its back is read over the VCR
    m.vhs.translation = [26.7, 57]
    m.vhs.readPos = [933.3, 33]

    m.seqTimer.observeField("fire", "onSeqTimer")
    m.clockTimer.observeField("fire", "onClock")
    m.refreshTimer.observeField("fire", "onRefresh")
    m.pinTimer.observeField("fire", "onPinTimer")
    m.toastTimer.observeField("fire", "onToastTimer")
    m.timelineTimer.observeField("fire", "onTimeline")
    m.clockTimer.control = "start"
    m.refreshTimer.control = "start"

    m.playBtn.items = [{ label: "▶ PLAY" }]
    m.actions.items = [{ label: "▶ WATCH NOW" }, { label: "◀◀ SPIN AGAIN" }, { label: "READ THE BACK" }, { label: "■ CHANGE SETUP" }]
    onClock()
    setStatus()
    renderSetup()
    renderStage()
    renderFocus()
    m.top.setFocus(true)

    if m.token = ""
        showSignIn()
    else if m.server = invalid
        showSignIn()
        m.signinCode.text = ""
        m.signinStatus.text = "LOOKING FOR YOUR PLEX SERVER…"
        findServers()
    else
        connectServer()
    end if
end sub

' ---------------------------------------------------------------- saved settings

function loadJson(key as String) as Dynamic
    s = m.reg.Read(key)
    if s = "" then return invalid
    return ParseJson(s)
end function

sub saveSettings()
    m.reg.Write("token", m.token)
    if m.server <> invalid then m.reg.Write("server", FormatJson(m.server)) else m.reg.Delete("server")
    if m.sections <> invalid then m.reg.Write("sections", FormatJson(m.sections)) else m.reg.Delete("sections")
    if m.sound then m.reg.Write("sound", "on") else m.reg.Write("sound", "off")
    m.reg.Flush()
end sub

' ---------------------------------------------------------------- Plex

function plexTask(kind as String, params as Object, callback as String) as Object
    params.clientId = m.clientId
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

function serverParams(extra as Object) as Object
    p = { uri: m.server.uri, token: m.server.token }
    p.Append(extra)
    return p
end function

' Find a working address for the server, then read the movies
sub connectServer()
    if m.server = invalid then return
    m.loading = true
    setStatus()
    renderSetup()
    plexTask("connect", { server: m.server, token: m.server.token }, "onConnected")
end sub

sub onConnected(e as Object)
    r = e.getData()
    if m.server = invalid then return
    if not r.ok
        plexFailed(r)
        return
    end if
    m.server.uri = r.uri
    saveSettings()
    if m.sections = invalid
        plexTask("sections", serverParams({}), "onSections")
    else if m.sections.Count() = 0
        plexTask("sections", serverParams({}), "onSections")
    else
        loadMovies()
    end if
end sub

sub onSections(e as Object)
    r = e.getData()
    if m.server = invalid then return
    if not r.ok
        plexFailed(r)
        return
    end if
    if r.sections.Count() = 0
        m.loading = false
        m.loadError = "This Plex server has no movie libraries"
        setStatus()
        renderSetup()
        return
    end if
    m.sections = r.sections
    saveSettings()
    loadMovies()
end sub

sub loadMovies()
    if m.server = invalid or m.sections = invalid then return
    m.loading = true
    setStatus()
    plexTask("movies", serverParams({ sections: m.sections }), "onMovies")
end sub

sub onMovies(e as Object)
    r = e.getData()
    if m.server = invalid then return
    if not r.ok
        plexFailed(r)
        return
    end if
    before = {}
    for each mv in m.movies
        before[mv.k] = true
    end for
    added = []
    if m.loaded
        for each mv in r.movies
            if not before.DoesExist(mv.k) then added.push(mv.t)
        end for
    end if
    m.movies = r.movies
    m.loaded = true
    m.loading = false
    m.loadError = ""
    ' keep the pick pointing at the fresh copy of itself
    if m.pick <> invalid
        for each mv in m.movies
            if mv.k = m.pick.k then m.pick = mv
        end for
    end if
    if added.Count() = 1
        toast("NEW IN PLEX: " + UCase(added[0]))
    else if added.Count() > 1
        toast(added.Count().ToStr() + " NEW MOVIES FROM PLEX")
    end if
    validateFilters()
    setStatus()
    renderSetup()
end sub

sub plexFailed(r as Object)
    m.loading = false
    if rrIsTrue(r.auth)
        signOut()
        m.signinStatus.text = "YOUR PLEX SIGN-IN EXPIRED. LINK IT AGAIN."
        return
    end if
    m.loadError = r.error
    setStatus()
    renderSetup()
end sub

' Stay current: every few minutes, while you're choosing
sub onRefresh()
    if m.server = invalid or m.loading then return
    if m.ui <> "setup" and m.ui <> "picked" then return
    if m.loaded and m.loadError = "" then loadMovies() else connectServer()
end sub

' ---------------------------------------------------------------- linking your Plex account (plex.tv/link)

sub showSignIn()
    m.ui = "signin"
    m.signin.visible = true
    m.signinCode.text = "····"
    m.signinStatus.text = "ASKING PLEX FOR A CODE…"
    m.pin = invalid
    m.pinTimer.control = "stop"
    if m.token = "" then plexTask("pinNew", {}, "onPinNew")
end sub

sub onPinNew(e as Object)
    r = e.getData()
    if m.ui <> "signin" then return
    if r.ok
        if r.id <> ""
            m.pin = { id: r.id, code: r.code, at: m.uptime.TotalSeconds() }
            m.signinCode.text = spaced(UCase(r.code))
            m.signinStatus.text = "WAITING FOR YOU TO ENTER THE CODE…"
            m.pinChecking = false
            m.pinTimer.control = "start"
            return
        end if
    end if
    msg = "COULDN’T GET A CODE FROM PLEX"
    if r.error <> invalid then msg = UCase(r.error)
    m.signinStatus.text = msg + ". PRESS OK TO TRY AGAIN."
end sub

function spaced(s as String) as String
    out = ""
    for i = 1 to Len(s)
        if i > 1 then out = out + " "
        out = out + Mid(s, i, 1)
    end for
    return out
end function

sub onPinTimer()
    if m.pin = invalid or m.ui <> "signin"
        m.pinTimer.control = "stop"
        return
    end if
    if m.uptime.TotalSeconds() - m.pin.at > 14 * 60 ' codes expire: get a fresh one
        showSignIn()
        return
    end if
    if m.pinChecking then return
    m.pinChecking = true
    plexTask("pinCheck", { id: m.pin.id }, "onPinCheck")
end sub

sub onPinCheck(e as Object)
    m.pinChecking = false
    r = e.getData()
    if m.ui <> "signin" or m.pin = invalid then return
    if r.ok
        if r.token <> ""
            m.pinTimer.control = "stop"
            m.pin = invalid
            m.token = r.token
            saveSettings()
            m.signinStatus.text = "LINKED! LOOKING FOR YOUR PLEX SERVER…"
            findServers()
        end if
    else if rrIsTrue(r.expired)
        showSignIn()
    end if
end sub

function signinKey(key as String) as Boolean
    if key = "back"
        m.top.exitApp = true
    else if key = "OK"
        if m.token <> ""
            m.signinStatus.text = "LOOKING FOR YOUR PLEX SERVER…"
            findServers()
        else if m.pin = invalid
            showSignIn()
        end if
    end if
    return true
end function

sub findServers()
    plexTask("servers", { token: m.token }, "onServers")
end sub

sub onServers(e as Object)
    r = e.getData()
    if not r.ok
        if rrIsTrue(r.auth)
            signOut()
            return
        end if
        if m.ui = "signin" then m.signinStatus.text = UCase(r.error) + ". PRESS OK TO TRY AGAIN." else toast(UCase(r.error))
        return
    end if
    ' your own servers first
    list = []
    for each s in r.servers
        if s.owned then list.push(s)
    end for
    for each s in r.servers
        if not s.owned then list.push(s)
    end for
    if list.Count() = 0
        m.signinStatus.text = "THERE’S NO PLEX SERVER ON THIS ACCOUNT."
        return
    end if
    m.serverList = list
    if list.Count() = 1
        chooseServer(list[0])
        return
    end if
    labels = []
    ids = []
    for i = 0 to list.Count() - 1
        label = UCase(list[i].name)
        if not list[i].owned then label = label + " (SHARED)"
        labels.push(label)
        ids.push("srv" + i.ToStr())
    end for
    openOverlay("servers", "— CHOOSE YOUR PLEX SERVER —", labels, ids)
end sub

sub chooseServer(s as Object)
    changed = true
    if m.server <> invalid
        if m.server.id = s.id then changed = false
    end if
    m.server = { id: s.id, name: s.name, token: s.token, conns: s.conns, uri: "" }
    if changed
        m.sections = invalid
        m.movies = []
        m.loaded = false
        m.pick = invalid
    end if
    m.loadError = ""
    saveSettings()
    m.pinTimer.control = "stop"
    m.signin.visible = false
    m.picked.visible = false
    m.setup.visible = true
    m.setup.opacity = 1
    m.vcr.trayUp = false
    m.ui = "setup"
    m.area = "play"
    renderSetup()
    renderStage()
    renderFocus()
    connectServer()
end sub

sub signOut()
    m.token = ""
    m.server = invalid
    m.sections = invalid
    m.movies = []
    m.loaded = false
    m.loading = false
    m.loadError = ""
    m.pick = invalid
    saveSettings()
    m.picked.visible = false
    m.dim.visible = false
    m.setup.visible = true
    m.setup.opacity = 1
    m.vcr.trayUp = false
    setStatus()
    renderSetup()
    renderStage()
    showSignIn()
end sub

' ---------------------------------------------------------------- the spin setup (plain rules, no AI)

function modePool() as Object
    out = []
    for each mv in m.movies
        if m.filter.show = "all" or not mv.w then out.push(mv)
    end for
    return out
end function

function decadeOf(mv as Object) as String
    if mv.y <= 0 then return ""
    return ((mv.y \ 10) * 10).ToStr()
end function

function hasGenre(mv as Object, g as String) as Boolean
    for each x in mv.g
        if x = g then return true
    end for
    return false
end function

function passes(mv as Object) as Boolean
    f = m.filter
    if f.genre <> ""
        if not hasGenre(mv, f.genre) then return false
    end if
    if f.length <> ""
        if mv.d = 0 or mv.d > Val(f.length) then return false
    end if
    if f.decade <> ""
        if decadeOf(mv) <> f.decade then return false
    end if
    if f.rt <> ""
        if mv.rt < Val(f.rt) then return false
    end if
    return true
end function

function filtered() as Object
    out = []
    for each mv in modePool()
        if passes(mv) then out.push(mv)
    end for
    return out
end function

function filtersOn() as Boolean
    return m.filter.genre <> "" or m.filter.length <> "" or m.filter.decade <> "" or m.filter.rt <> ""
end function

' The choices for one row, as [value, label]: only ones some movie has, so none leads nowhere
function rowOptions(id as String) as Object
    if id = "show" then return [["all", "ALL MOVIES"], ["unwatched", "HAVEN’T SEEN"]]
    pool = modePool()
    opts = [["", "ANY"]]
    if id = "genre"
        counts = {}
        counts.SetModeCaseSensitive()
        for each mv in pool
            for each g in mv.g
                if counts.DoesExist(g) then counts[g] = counts[g] + 1 else counts[g] = 1
            end for
        end for
        list = []
        for each g in counts
            list.push({ name: g, n: counts[g] })
        end for
        list.SortBy("name", "i")
        list.SortBy("n", "r")
        for each it in list
            opts.push([it.name, UCase(it.name)])
        end for
    else if id = "length"
        labels = { "90": "≤ 1½ H", "120": "≤ 2 H", "150": "≤ 2½ H" }
        for each n in [90, 120, 150]
            for each mv in pool
                if mv.d > 0 and mv.d <= n
                    opts.push([n.ToStr(), labels[n.ToStr()]])
                    exit for
                end if
            end for
        end for
    else if id = "decade"
        seen = {}
        list = []
        for each mv in pool
            dd = decadeOf(mv)
            if dd <> ""
                if not seen.DoesExist(dd)
                    seen[dd] = true
                    list.push(dd)
                end if
            end if
        end for
        list.Sort("r")
        for each dd in list
            opts.push([dd, dd + "s"])
        end for
    else if id = "rt"
        for each n in [60, 75, 90]
            for each mv in pool
                if mv.rt >= n
                    opts.push([n.ToStr(), n.ToStr() + "%+"])
                    exit for
                end if
            end for
        end for
    end if
    return opts
end function

function optionLabel(id as String) as String
    cur = m.filter[id]
    for each o in rowOptions(id)
        if o[0] = cur then return o[1]
    end for
    return "ANY"
end function

sub changeRow(dir as Integer)
    id = m.rowIds[m.rowIndex]
    opts = rowOptions(id)
    if opts.Count() = 0 then return
    cur = m.filter[id]
    idx = 0
    for i = 0 to opts.Count() - 1
        if opts[i][0] = cur then idx = i
    end for
    idx = (idx + dir + opts.Count()) mod opts.Count()
    m.filter[id] = opts[idx][0]
    if id = "show" then validateFilters()
    renderSetup()
end sub

' A choice that no longer has any movies (say, after switching to Haven't seen) goes back to Any
sub validateFilters()
    for each id in ["genre", "length", "decade", "rt"]
        cur = m.filter[id]
        if cur <> ""
            found = false
            for each o in rowOptions(id)
                if o[0] = cur then found = true
            end for
            if not found then m.filter[id] = ""
        end if
    end for
end sub

sub renderSetup()
    titles = { show: "SHOW", genre: "GENRE", length: "LENGTH", decade: "DECADE", rt: "{tomato} SCORE" }
    items = []
    for each id in m.rowIds
        items.push({ title: titles[id], value: optionLabel(id) })
    end for
    m.rows.items = items
    renderCount()
    drawVcr()
    renderFocus()
end sub

sub renderCount()
    all = modePool().Count()
    if m.server = invalid
        t = "LINK YOUR PLEX ACCOUNT TO LOAD YOUR MOVIES."
    else if not m.loaded
        if m.loadError <> "" and not m.loading
            t = UCase(m.loadError) + ". PRESS ▶ TO TRY AGAIN."
        else
            t = "LOADING YOUR MOVIES FROM PLEX…"
        end if
    else if all = 0
        if m.filter.show = "unwatched" then t = "YOU’VE SEEN EVERYTHING! SWITCH SHOW TO ALL MOVIES." else t = "NO MOVIES IN YOUR PLEX LIBRARY YET."
    else if filtersOn()
        n = filtered().Count()
        t = n.ToStr() + " OF " + all.ToStr() + " MOVIES MATCH"
    else
        t = all.ToStr() + " MOVIES TO PICK FROM"
    end if
    m.countLine.text = t
end sub

' The VCR's display at rest: how many movies are in the pool
sub drawVcr()
    if m.ui = "busy" then return
    if m.vcr.trayUp then m.vcr.mode = "EJECT ⏏" else m.vcr.mode = "STOP ■"
    ch = 0
    if m.filter.show <> "all" then ch = 1
    m.vcr.count = "CH0" + (ch + 1).ToStr()
    m.vcr.chan = ch
    n = filtered().Count()
    if n = 1
        m.vcr.big = "1 MOVIE"
    else if n > 1
        m.vcr.big = n.ToStr() + " MOVIES"
    else if m.server = invalid
        m.vcr.big = "LINK PLEX"
    else if not m.loaded
        if m.loadError <> "" and not m.loading then m.vcr.big = "NO SIGNAL" else m.vcr.big = "LOADING…"
    else
        m.vcr.big = "NO MATCH"
    end if
end sub

sub renderStage()
    if m.pick <> invalid and m.ui <> "setup" and m.ui <> "signin"
        mv = m.pick
        m.stageTitle.text = UCase(mv.t)
        parts = []
        if mv.y > 0 then parts.push(mv.y.ToStr())
        if mv.d > 0 then parts.push(UCase(rrRuntime(mv.d)))
        if mv.r <> "" then parts.push(mv.r)
        if mv.rt > 0 then parts.push("{tomato} " + mv.rt.ToStr() + "%")
        genres = []
        for each g in mv.g
            if genres.Count() < 2 then genres.push(UCase(g))
        end for
        parts.push(rrJoin(genres, ", "))
        if mv.w then parts.push("SEEN IT")
        m.stageMeta.text = rrJoin(parts, " · ")
    else
        m.stageTitle.text = ""
        m.stageMeta.text = "PRESS ▶ TO PICK A MOVIE"
    end if
end sub

sub renderFocus()
    m.rows.focus = m.rowIndex
    m.rows.active = (m.ui = "setup" and m.area = "rows")
    m.playBtn.focus = 0
    m.playBtn.active = (m.ui = "setup" and m.area = "play")
    m.actions.focus = m.actionIndex
    m.actions.active = (m.ui = "picked")
end sub

sub setStatus()
    if m.server = invalid
        m.status.text = "PLEX ○ NOT LINKED"
        return
    end if
    s = "PLEX ● " + UCase(m.server.name)
    if m.loading
        s = s + " · UPDATING…"
    else if m.loadError <> ""
        s = s + " · NO SIGNAL"
    end if
    m.status.text = s
end sub

sub onClock()
    m.clockText.text = rrClock(true)
    m.vcr.clock = rrClock(false)
end sub

' ---------------------------------------------------------------- the remote

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if m.ui = "player" then return playerKey(key)
    if m.overlay.visible then return overlayKey(key)
    if m.ui = "signin" then return signinKey(key)
    if m.ui = "busy" then return true
    if key = "options"
        openOptions()
        return true
    end if
    if m.ui = "setup" then return setupKey(key)
    if m.ui = "picked" then return pickedKey(key)
    if m.ui = "reading" then return readingKey(key)
    return false
end function

function setupKey(key as String) as Boolean
    last = m.rowIds.Count() - 1
    if key = "play"
        startSpin()
        return true
    end if
    if m.area = "play"
        if key = "OK"
            startSpin()
            return true
        else if key = "up"
            m.area = "rows"
            m.rowIndex = last
        else if key = "back"
            m.top.exitApp = true
            return true
        end if
    else
        if key = "up"
            if m.rowIndex > 0 then m.rowIndex = m.rowIndex - 1
        else if key = "down"
            if m.rowIndex < last then m.rowIndex = m.rowIndex + 1 else m.area = "play"
        else if key = "left"
            changeRow(-1)
        else if key = "right" or key = "OK"
            changeRow(1)
        else if key = "back"
            m.area = "play"
        end if
    end if
    renderFocus()
    return true
end function

function pickedKey(key as String) as Boolean
    if key = "up"
        if m.actionIndex > 0 then m.actionIndex = m.actionIndex - 1
    else if key = "down"
        if m.actionIndex < m.actionIds.Count() - 1 then m.actionIndex = m.actionIndex + 1
    else if key = "OK"
        doAction(m.actionIds[m.actionIndex])
        return true
    else if key = "play"
        doAction("watch")
        return true
    else if key = "rewind" or key = "replay"
        doAction("again")
        return true
    else if key = "right"
        doAction("turn")
        return true
    else if key = "back"
        doAction("setup")
        return true
    end if
    renderFocus()
    return true
end function

function readingKey(key as String) as Boolean
    closeBack()
    if key = "play" then watchPick()
    return true
end function

function playerKey(key as String) as Boolean
    if key = "back"
        closePlayer(false)
        return true
    end if
    return false
end function

sub doAction(id as String)
    if id = "watch"
        watchPick()
    else if id = "again"
        startSpin()
    else if id = "turn"
        m.ui = "reading"
        m.dim.visible = true
        m.vhs.side = "back"
        renderFocus()
    else if id = "setup"
        backToSetup()
    end if
end sub

sub closeBack()
    m.vhs.side = "front"
    m.dim.visible = false
    m.ui = "picked"
    renderFocus()
end sub

' Back to the setup; the tape stays up until the next PLAY, like the web app
sub backToSetup()
    m.ui = "setup"
    m.area = "play"
    m.pickedOut.control = "start"
    after(0.3, "hidePicked")
    m.setup.opacity = 0
    m.setup.visible = true
    m.setupIn.control = "start"
    renderSetup()
    renderStage()
end sub

' ---------------------------------------------------------------- the VCR picks a movie

sub sfx(name as String)
    if not m.sound then return
    n = m.top.findNode("sfx" + name)
    if n = invalid then return
    n.control = "stop"
    n.control = "play"
end sub

' Runs one step of a sequence after a pause (one at a time, on one timer)
sub after(secs as Float, stepName as String)
    m.pending = stepName
    m.seqTimer.control = "stop"
    if secs <= 0.001
        runStep(stepName)
        return
    end if
    m.seqTimer.duration = secs
    m.seqTimer.control = "start"
end sub

sub onSeqTimer()
    runStep(m.pending)
end sub

sub runStep(name as String)
    if name = "spinBegin"
        spinBegin()
    else if name = "spinTick"
        spinTick()
    else if name = "spinEject"
        spinEject()
    else if name = "spinShow"
        spinShow()
    else if name = "hidePicked"
        if m.ui = "setup" then m.picked.visible = false
    end if
end sub

' PLAY: the last tape goes back in, the VCR searches through titles on its display,
' slows down, and the tray pops up with the pick
sub startSpin()
    if m.ui = "busy" then return
    pool = filtered()
    if pool.Count() = 0
        if m.server = invalid
            showSignIn()
        else if not m.loaded
            if m.loadError <> "" and not m.loading
                toast("TRYING PLEX AGAIN…")
                connectServer()
            else
                toast("STILL LOADING YOUR MOVIES…")
            end if
        else
            toast("NO MOVIES MATCH THAT SETUP")
        end if
        return
    end if
    m.ui = "busy"
    m.spinPool = pool
    renderFocus()
    sfx("Key")
    m.vcr.keyDown = true
    delay = 0.12
    if m.picked.visible
        m.vhs.side = "front"
        m.dim.visible = false
        m.pickedOut.control = "start"
        delay = 0.35
    end if
    if m.vcr.trayUp
        m.vcr.trayUp = false
        m.vcr.mode = "LOAD"
        sfx("Load")
        delay = 0.55
    end if
    after(delay, "spinBegin")
end sub

sub spinBegin()
    m.picked.visible = false
    pool = m.spinPool
    m.winner = pool[Rnd(pool.Count()) - 1]
    m.vhs.movie = m.winner ' its poster loads while the VCR searches
    m.vhs.posterUri = photoUrl(m.winner.th, 420, 630)
    m.vhs.stillUri = photoUrl(m.winner.bg, 1056, 460)
    m.vcr.mode = "SEARCH ▶▶"
    m.vcr.rec = true
    m.vcr.running = true
    sfx("Search")
    m.spinStep = 0
    m.spinCounter = Rnd(3000)
    spinTick()
end sub

' 24 steps that slow down: 40 ms + i² × 0.6 ms each (search.wav is made to the same beat)
sub spinTick()
    steps = 24
    i = m.spinStep
    if i >= steps
        spinStop()
        return
    end if
    pool = m.spinPool
    if i = steps - 1 then shown = m.winner else shown = pool[Rnd(pool.Count()) - 1]
    m.vcr.big = shown.t
    m.spinCounter = m.spinCounter + 37 + i * 11
    m.vcr.count = Right("0000" + (m.spinCounter mod 10000).ToStr(), 4)
    m.vcr.chan = i mod 12
    m.spinStep = i + 1
    after((40 + i * i * 0.6) / 1000, "spinTick")
end sub

sub spinStop()
    m.vcr.running = false
    m.vcr.rec = false
    m.vcr.keyDown = false
    m.vcr.tapeTitle = m.winner.t
    m.vcr.mode = "EJECT ⏏"
    after(0.22, "spinEject")
end sub

sub spinEject()
    m.vcr.trayUp = true
    m.vcr.thunk = true
    sfx("Eject")
    after(0.45, "spinShow") ' the tape pops, then its box slides in
end sub

sub spinShow()
    m.pick = m.winner
    m.setup.visible = false
    m.picked.translation = [-680, 0]
    m.picked.visible = true
    m.pickedIn.control = "start"
    m.actionIndex = 0
    m.ui = "picked"
    renderStage()
    renderFocus()
    drawVcr()
end sub

' A picture from your Plex server, resized by Plex
function photoUrl(path as String, w as Integer, h as Integer) as String
    if path = "" or m.server = invalid then return ""
    q = "width=" + w.ToStr() + "&height=" + h.ToStr() + "&minSize=1&upscale=1&url=" + rrEscape(path)
    return m.server.uri + "/photo/:/transcode?" + q + "&X-Plex-Token=" + rrEscape(m.server.token)
end function

' ---------------------------------------------------------------- pop-up lists

sub openOverlay(kind as String, title as String, labels as Object, ids as Object)
    m.overlayKind = kind
    m.overlayIds = ids
    m.overlayIndex = 0
    m.panel.removeChildren(m.panel.getChildren(-1, 0))
    n = labels.Count()
    w = 1000
    h = 160 + n * 92
    x = (1920 - w) / 2
    y = (1080 - h) / 2
    rrRect(m.panel, m.c.shadow, x + 12, y + 12, w, h)
    rrRect(m.panel, m.c.card, x, y, w, h)
    rrFrame(m.panel, m.c.white, x, y, w, h, 4)
    t = m.panel.createChild("ShadowText")
    t.setFields({ text: title, size: 54, color: m.c.gold, width: w, horizAlign: "center", translation: [x, y + 34] })
    menu = m.panel.createChild("OsdMenu")
    menu.setFields({ style: "buttons", width: w - 140, rowHeight: 72, gap: 20, size: 46, translation: [x + 70, y + 120] })
    items = []
    for each l in labels
        items.push({ label: l })
    end for
    menu.items = items
    menu.focus = 0
    menu.active = true
    m.overlayMenu = menu
    m.overlay.visible = true
end sub

sub closeOverlay()
    m.overlay.visible = false
    m.panel.removeChildren(m.panel.getChildren(-1, 0))
end sub

function overlayKey(key as String) as Boolean
    if key = "up"
        if m.overlayIndex > 0 then m.overlayIndex = m.overlayIndex - 1
    else if key = "down"
        if m.overlayIndex < m.overlayIds.Count() - 1 then m.overlayIndex = m.overlayIndex + 1
    else if key = "OK"
        chooseOverlay(m.overlayIds[m.overlayIndex])
        return true
    else if key = "back"
        if m.overlayKind <> "servers" or m.server <> invalid then closeOverlay()
        return true
    end if
    m.overlayMenu.focus = m.overlayIndex
    return true
end function

sub chooseOverlay(id as String)
    if Left(id, 3) = "srv"
        closeOverlay()
        chooseServer(m.serverList[Mid(id, 4).ToInt()])
        return
    end if
    closeOverlay()
    if id = "resume"
        startPlayback(m.pick.vo)
    else if id = "start"
        startPlayback(0)
    else if id = "reload"
        toast("UPDATING FROM PLEX…")
        connectServer()
    else if id = "sound"
        m.sound = not m.sound
        saveSettings()
        openOptions()
        m.overlayIndex = 1
        m.overlayMenu.focus = 1
    else if id = "server"
        toast("LOOKING FOR YOUR PLEX SERVERS…")
        findServers()
    else if id = "signout"
        signOut()
    end if
end sub

sub openOptions()
    soundLabel = "SOUND: ON"
    if not m.sound then soundLabel = "SOUND: OFF"
    openOverlay("options", "— OPTIONS —", ["RELOAD MOVIES FROM PLEX", soundLabel, "SWITCH PLEX SERVER", "SIGN OUT OF PLEX", "CLOSE"], ["reload", "sound", "server", "signout", "close"])
end sub

sub toast(msg as String)
    w = Len(msg) * 17 + 100
    if w > 1700 then w = 1700
    x = (1920 - w) / 2
    m.toastBg.width = w
    m.toastBg.translation = [x, 0]
    m.toastText.setFields({ text: msg, width: w, translation: [x, 0] })
    m.toastBox.translation = [0, 962]
    m.toastBox.visible = true
    m.toastTimer.control = "stop"
    m.toastTimer.control = "start"
end sub

sub onToastTimer()
    m.toastBox.visible = false
end sub

' ---------------------------------------------------------------- watching

sub watchPick()
    mv = m.pick
    if mv = invalid then return
    if mv.vo > 60000 and (mv.dur = 0 or mv.vo < mv.dur * 0.95)
        openOverlay("resume", "— PICK UP WHERE YOU LEFT OFF? —", ["▶ RESUME AT " + rrTimecode(mv.vo), "▶ FROM THE BEGINNING"], ["resume", "start"])
    else
        startPlayback(0)
    end if
end sub

sub startPlayback(offsetMs as Integer)
    if m.pick = invalid or m.server = invalid then return
    m.ui = "busy"
    renderFocus()
    toast("LOADING THE TAPE…")
    m.playOffset = offsetMs
    plexTask("details", serverParams({ key: m.pick.k }), "onDetails")
end sub

sub onDetails(e as Object)
    r = e.getData()
    if not r.ok
        m.ui = "picked"
        renderFocus()
        toast(UCase(r.error))
        return
    end if
    m.playInfo = r
    m.direct = canDirectPlay(r)
    openPlayer(m.playOffset)
end sub

' Play the file as it is when this TV can; otherwise Plex converts it on the fly
' (and it does whenever you picked subtitles in Plex, burning them into the picture).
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
    q = "X-Plex-Token=" + rrEscape(m.server.token) + "&X-Plex-Client-Identifier=" + rrEscape(m.clientId) + "&X-Plex-Product=Rental%20Roulette"
    return m.server.uri + i.partKey + "?" + q
end function

' Plex's own streaming: copies the picture when it can and converts the rest
function transcodeUrl() as String
    m.session = m.di.GetRandomUUID()
    q = "path=" + rrEscape("/library/metadata/" + m.pick.k)
    q = q + "&mediaIndex=0&partIndex=0&protocol=hls&fastSeek=1&directPlay=0&directStream=1&directStreamAudio=1"
    q = q + "&videoQuality=100&maxVideoBitrate=20000&videoResolution=1920x1080&subtitleSize=100&audioBoost=100"
    q = q + "&subtitles=burn&location=lan&session=" + m.session + "&X-Plex-Session-Identifier=" + m.session
    q = q + "&X-Plex-Product=Rental%20Roulette&X-Plex-Version=1.0&X-Plex-Platform=Chrome&X-Plex-Device=Roku"
    q = q + "&X-Plex-Client-Identifier=" + rrEscape(m.clientId) + "&X-Plex-Token=" + rrEscape(m.server.token)
    return m.server.uri + "/video/:/transcode/universal/start.m3u8?" + q
end function

sub openPlayer(offsetMs as Integer)
    closeVideoNode()
    c = CreateObject("roSGNode", "ContentNode")
    c.title = m.pick.t
    if m.direct
        c.url = directUrl(m.playInfo)
        if m.playInfo.container = "mkv" then c.streamFormat = "mkv" else c.streamFormat = "mp4"
    else
        c.url = transcodeUrl()
        c.streamFormat = "hls"
    end if
    if offsetMs > 0 then c.PlayStart = Int(offsetMs / 1000)
    m.toastBox.visible = false
    v = m.top.createChild("Video")
    v.width = 1920
    v.height = 1080
    v.observeField("state", "onVideoState")
    v.content = c
    v.control = "play"
    v.setFocus(true)
    m.video = v
    m.ui = "player"
    m.lastPos = offsetMs / 1000
    m.audioPicked = false
    m.timelineTimer.control = "start"
end sub

sub closeVideoNode()
    if m.video = invalid then return
    m.video.unobserveField("state")
    m.video.control = "stop"
    m.top.removeChild(m.video)
    m.video = invalid
end sub

sub onVideoState(e as Object)
    st = e.getData()
    if m.video = invalid then return
    if st = "playing"
        if not m.audioPicked then pickAudioTrack()
        sendTimeline("playing")
    else if st = "paused" or st = "buffering"
        sendTimeline(st)
    else if st = "finished"
        closePlayer(true)
    else if st = "error"
        msg = m.video.errorMsg
        if m.direct
            ' this TV couldn't play the file as it is: have Plex convert it, from where it got to
            m.direct = false
            openPlayer(Int(m.lastPos * 1000))
        else
            closePlayer(false)
            toast("COULDN’T PLAY THIS ONE: " + UCase(msg))
        end if
    end if
end sub

' Playing the file as is, start on the soundtrack you chose in Plex
sub pickAudioTrack()
    m.audioPicked = true
    if not m.direct or m.playInfo.audioIndex <= 0 then return
    tracks = m.video.availableAudioTracks
    if tracks = invalid then return
    if tracks.Count() > m.playInfo.audioIndex then m.video.audioTrack = tracks[m.playInfo.audioIndex].Track
end sub

' Tell Plex where you are, so it can resume later and mark the movie watched
sub onTimeline()
    if m.video = invalid then return
    m.lastPos = m.video.position
    st = m.video.state
    if st = "playing" or st = "paused" or st = "buffering" then sendTimeline(st)
end sub

sub sendTimeline(state as String)
    if m.video = invalid then return
    sendTimelineAt(state, Int(m.video.position * 1000))
end sub

sub sendTimelineAt(state as String, posMs as Integer)
    if m.pick = invalid or m.server = invalid then return
    k = m.pick.k
    q = "ratingKey=" + k + "&key=" + rrEscape("/library/metadata/" + k) + "&state=" + state
    q = q + "&time=" + posMs.ToStr() + "&duration=" + m.playInfo.duration.ToStr()
    plexTask("ping", serverParams({ url: m.server.uri + "/:/timeline?" + q }), "")
end sub

sub closePlayer(finished as Boolean)
    if m.video = invalid then return
    m.timelineTimer.control = "stop"
    posMs = Int(m.video.position * 1000)
    durMs = m.playInfo.duration
    if finished and durMs > 0 then posMs = durMs
    closeVideoNode()
    sendTimelineAt("stopped", posMs)
    if durMs > 0 and posMs >= durMs * 0.9
        plexTask("ping", serverParams({ url: m.server.uri + "/:/scrobble?key=" + m.pick.k + "&identifier=com.plexapp.plugins.library" }), "")
        m.pick.w = true
        m.pick.vo = 0
    else if posMs > 60000
        m.pick.vo = posMs
    end if
    if not m.direct and m.session <> ""
        plexTask("ping", serverParams({ url: m.server.uri + "/video/:/transcode/universal/stop?session=" + m.session }), "")
        m.session = ""
    end if
    m.ui = "picked"
    m.top.setFocus(true)
    renderStage()
    renderFocus()
    drawVcr()
end sub
