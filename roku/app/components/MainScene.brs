' Flick Pick's screen: the spin setup, the VCR, the pick's VHS box, Plex sign-in, and the player.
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
    m.hint = m.top.findNode("hint")
    m.setupDim = m.top.findNode("setupDim")
    m.capTitle = m.top.findNode("capTitle")
    m.capHint = m.top.findNode("capHint")
    m.vault = m.top.findNode("vault")
    m.tv = m.top.findNode("tv")
    m.vcr = m.top.findNode("vcr")
    m.stage = m.top.findNode("stage")
    m.stageMeta = m.top.findNode("stageMeta")
    m.info = m.top.findNode("info")
    m.infoTitle = m.top.findNode("infoTitle")
    m.infoMeta = m.top.findNode("infoMeta")
    m.infoEnds = m.top.findNode("infoEnds")
    m.infoPlot = m.top.findNode("infoPlot")
    m.pickHint = m.top.findNode("pickHint")
    m.dim = m.top.findNode("dim")
    m.picked = m.top.findNode("picked")
    m.vhs = m.top.findNode("vhs")
    m.actions = m.top.findNode("actions")
    m.blackout = m.top.findNode("blackout")
    m.playOsd = m.top.findNode("playOsd")
    m.blueScreen = m.top.findNode("blueScreen")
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
    m.blackTimer = m.top.findNode("blackTimer")
    m.pickedIn = m.top.findNode("pickedIn")
    m.pickedOut = m.top.findNode("pickedOut")
    m.setupIn = m.top.findNode("setupIn")
    m.infoIn = m.top.findNode("infoIn")
    m.infoOut = m.top.findNode("infoOut")
    m.stageIn = m.top.findNode("stageIn")
    m.stageOut = m.top.findNode("stageOut")
    m.vcrAside = m.top.findNode("vcrAside")
    m.vcrHome = m.top.findNode("vcrHome")
    m.toBlack = m.top.findNode("toBlack")
    m.fromBlack = m.top.findNode("fromBlack")
    m.fromBlackFade = m.top.findNode("fromBlackFade")
    m.pickedInMove = m.top.findNode("pickedInMove")
    m.pickedOutMove = m.top.findNode("pickedOutMove")
    m.infoOutFade = m.top.findNode("infoOutFade")
    m.stageInFade = m.top.findNode("stageInFade")
    m.stageOutFade = m.top.findNode("stageOutFade")
    m.infoInFade = m.top.findNode("infoInFade")
    m.vcrAsideMove = m.top.findNode("vcrAsideMove")
    m.vcrAsideScale = m.top.findNode("vcrAsideScale")
    m.vcrHomeMove = m.top.findNode("vcrHomeMove")
    m.vcrHomeScale = m.top.findNode("vcrHomeScale")
    m.tracking = m.top.findNode("tracking")
    m.trackRoll = m.top.findNode("trackRoll")
    m.trackRollB = m.top.findNode("trackRollB")
    m.trackFlick = m.top.findNode("trackFlick")
    m.trackFlickB = m.top.findNode("trackFlickB")
    rrFrame(m.top.findNode("signinFrame"), m.c.white, 360, 224, 1200, 700, 4)

    ' saved on this Roku
    m.clientId = m.reg.Read("clientId")
    if m.clientId = ""
        m.clientId = "flick-pick-roku-" + m.di.GetRandomUUID()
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
    m.filter = { show: "all", genre: "", holiday: "", length: "", decade: "", rt: "" }
    savedShow = m.reg.Read("show") ' this TV remembers Show
    if savedShow = "unwatched" or savedShow = "watchlist" then m.filter.show = savedShow
    m.rowIds = ["show", "genre", "holiday", "length", "decade", "rt"]
    m.rowIndex = 0
    m.area = "keys" ' keys: on the VCR's front; rows: in the spin setup behind its flap
    m.keyIndex = KEY_SPIN()
    m.lastLeft = 3 ' the key the remote left the keys from, to go back to
    m.lastChan = 0
    m.chanGenres = [""]
    ' your Plex watchlist, as Plex ids and "title|year"
    m.watch = { ids: {}, titles: {}, at: 0, loading: false, error: "" }
    m.ui = "setup"
    m.actionIds = ["watch", "trailer", "again", "setup"]
    m.actionIndex = 0
    m.pick = invalid
    m.picks = [] ' tonight's tapes, oldest first
    m.pickPos = -1
    m.pickInfo = invalid ' the pick's file, sound tracks and subtitles, from Plex
    m.aside = false ' the VCR has stepped aside for the pick
    m.fromVault = false ' the pick was taken off the Vault's shelves
    m.tasks = []
    m.pin = invalid
    m.pinChecking = false
    m.video = invalid
    m.session = ""
    m.pending = ""
    m.load = invalid
    m.restarting = false
    m.playingTrailer = false
    m.picture = false ' the movie's picture has come, and the black has lifted off it
    m.overlayIds = []
    m.overlayLabels = []
    m.overlayIndex = 0
    m.overlayTop = -1
    m.overlayKind = ""
    m.serverList = []

    ' the box sits at full size on the left; turned over, its back is read on the right
    m.vhs.frontScale = 1.0
    m.vhs.translation = [168, 176]
    m.vhs.readPos = [952, -86]

    m.seqTimer.observeField("fire", "onSeqTimer")
    m.clockTimer.observeField("fire", "onClock")
    m.refreshTimer.observeField("fire", "onRefresh")
    m.pinTimer.observeField("fire", "onPinTimer")
    m.toastTimer.observeField("fire", "onToastTimer")
    m.timelineTimer.observeField("fire", "onTimeline")
    m.blackTimer.observeField("fire", "onBlackTimer")
    if m.reg.Read("vaultView") = "wall" then m.vault.view = "wall" ' this TV remembers the Vault's view
    m.vault.observeField("view", "onVaultView")
    m.vault.observeField("faded", "onVaultFaded")
    m.tv.observeField("channelCount", "onTvCount")
    m.clockTimer.control = "start"
    m.refreshTimer.control = "start"

    setupIntro()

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
    ' keep the pick and tonight's tapes pointing at the fresh copies of themselves
    byKey = {}
    for each mv in m.movies
        byKey[mv.k] = mv
    end for
    for i = 0 to m.picks.Count() - 1
        if byKey.DoesExist(m.picks[i].k) then m.picks[i] = byKey[m.picks[i].k]
    end for
    if m.pick <> invalid
        if byKey.DoesExist(m.pick.k) then m.pick = byKey[m.pick.k]
        if m.ui = "picked" then renderInfo()
    end if
    if added.Count() = 1
        toast("NEW IN PLEX: " + UCase(added[0]))
    else if added.Count() > 1
        toast(added.Count().ToStr() + " NEW MOVIES FROM PLEX")
    end if
    if m.filter.show = "watchlist" then loadWatchlist(false)
    m.tv.callFunc("load", tvServer())
    validateFilters()
    setStatus()
    renderSetup()
    if m.vault.visible then sendVault()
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
    if m.ui <> "setup" and m.ui <> "picked" and m.ui <> "vault" then return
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
        m.tv.callFunc("reset", invalid)
        m.sections = invalid
        m.movies = []
        m.loaded = false
        m.pick = invalid
        m.picks = []
        m.pickPos = -1
        m.pickInfo = invalid
    end if
    m.loadError = ""
    saveSettings()
    m.pinTimer.control = "stop"
    m.signin.visible = false
    resetToSetup()
    renderSetup()
    renderStage()
    renderFocus()
    connectServer()
end sub

sub signOut()
    m.tv.callFunc("reset", invalid)
    m.token = ""
    m.server = invalid
    m.sections = invalid
    m.movies = []
    m.loaded = false
    m.loading = false
    m.loadError = ""
    m.pick = invalid
    m.picks = []
    m.pickPos = -1
    m.pickInfo = invalid
    m.watch = { ids: {}, titles: {}, at: 0, loading: false, error: "" }
    saveSettings()
    resetToSetup()
    setStatus()
    renderSetup()
    renderStage()
    showSignIn()
end sub

' Straight back to the setup, no animation (after signing in or switching servers)
sub resetToSetup()
    m.picked.visible = false
    m.info.visible = false
    m.info.opacity = 0
    m.dim.visible = false
    m.stage.opacity = 1
    m.vcrAside.control = "stop"
    m.vcrHome.control = "stop"
    m.vcr.translation = [162, 420]
    m.vcr.scale = [1.45, 1.45]
    m.aside = false
    m.vcr.trayUp = false
    m.vault.visible = false
    m.tv.visible = false
    m.fromVault = false
    m.ui = "setup"
    m.area = "keys"
    m.keyIndex = KEY_SPIN()
end sub

' ---------------------------------------------------------------- the spin setup (plain rules, no AI)

function modePool() as Object
    out = []
    show = m.filter.show
    for each mv in m.movies
        if show = "all"
            out.push(mv)
        else if show = "watchlist"
            if onWatchlist(mv) then out.push(mv)
        else if not mv.w
            out.push(mv)
        end if
    end for
    return out
end function

function decadeOf(mv as Object) as String
    if mv.y <= 0 then return ""
    return ((mv.y \ 10) * 10).ToStr()
end function

' Spotted as a Christmas movie when Plex loaded it (see PlexTask's isChristmas)
function isXmas(mv as Object) as Boolean
    return flagOn(mv.xm)
end function

' The same for Halloween
function isHalloween(mv as Object) as Boolean
    return flagOn(mv.hw)
end function

' A field that may be missing: only a real true counts
function flagOn(v as Dynamic) as Boolean
    if type(v) <> "roBoolean" and type(v) <> "Boolean" then return false
    return v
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
    if f.holiday = "xmas"
        if not isXmas(mv) then return false
    else if f.holiday = "halloween"
        if not isHalloween(mv) then return false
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
    return m.filter.genre <> "" or m.filter.holiday <> "" or m.filter.length <> "" or m.filter.decade <> "" or m.filter.rt <> ""
end function

' The choices for one row, as [value, label, how many movies have it (-1: don't say)]:
' only ones some movie has, so none leads nowhere. The counts are within Show (all, or haven't seen).
function rowOptions(id as String) as Object
    if id = "show"
        all = -1
        unseen = -1
        if m.loaded
            all = m.movies.Count()
            unseen = 0
            for each mv in m.movies
                if not mv.w then unseen = unseen + 1
            end for
        end if
        listed = -1
        if m.loaded and m.watch.at > 0
            listed = 0
            for each mv in m.movies
                if onWatchlist(mv) then listed = listed + 1
            end for
        end if
        return [["all", "ALL MOVIES", all], ["unwatched", "HAVEN’T SEEN", unseen], ["watchlist", "WATCHLIST", listed]]
    end if
    pool = modePool()
    opts = [["", "ANY", -1]]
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
            opts.push([it.name, UCase(it.name), it.n])
        end for
    else if id = "holiday"
        xm = 0
        hw = 0
        for each mv in pool
            if isXmas(mv) then xm = xm + 1
            if isHalloween(mv) then hw = hw + 1
        end for
        if xm > 0 then opts.push(["xmas", "CHRISTMAS", xm])
        if hw > 0 then opts.push(["halloween", "HALLOWEEN", hw])
    else if id = "length"
        labels = { "90": "≤ 1½ H", "120": "≤ 2 H", "150": "≤ 2½ H" }
        for each n in [90, 120, 150]
            c = 0
            for each mv in pool
                if mv.d > 0 and mv.d <= n then c = c + 1
            end for
            if c > 0 then opts.push([n.ToStr(), labels[n.ToStr()], c])
        end for
    else if id = "decade"
        counts = {}
        list = []
        for each mv in pool
            dd = decadeOf(mv)
            if dd <> ""
                if counts.DoesExist(dd)
                    counts[dd] = counts[dd] + 1
                else
                    counts[dd] = 1
                    list.push(dd)
                end if
            end if
        end for
        list.Sort("r")
        for each dd in list
            opts.push([dd, dd + "s", counts[dd]])
        end for
    else if id = "rt"
        for each n in [60, 75, 90]
            c = 0
            for each mv in pool
                if mv.rt >= n then c = c + 1
            end for
            if c > 0 then opts.push([n.ToStr(), n.ToStr() + "%+", c])
        end for
    end if
    return opts
end function

' "HORROR · 42"
function optionText(o as Object) as String
    if o[2] >= 0 then return o[1] + " · " + o[2].ToStr()
    return o[1]
end function

function optionLabel(id as String) as String
    cur = m.filter[id]
    for each o in rowOptions(id)
        if o[0] = cur then return optionText(o)
    end for
    return "ANY"
end function

sub setRow(id as String, value as String)
    m.filter[id] = value
    if id = "show"
        if value = "watchlist" then loadWatchlist(false)
        validateFilters()
        m.reg.Write("show", value)
        m.reg.Flush()
    end if
    renderSetup()
end sub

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
    setRow(id, opts[idx][0])
end sub

' OK on a row: all its choices in a list, with how many movies each has
sub openRowList(id as String)
    opts = rowOptions(id)
    if opts.Count() <= 1 then return
    labels = []
    ids = []
    focus = 0
    for i = 0 to opts.Count() - 1
        labels.push(optionText(opts[i]))
        ids.push("opt" + i.ToStr())
        if opts[i][0] = m.filter[id] then focus = i
    end for
    titles = { genre: "— GENRE —", holiday: "— HOLIDAY —", length: "— LENGTH —", decade: "— DECADE —", rt: "— ROTTEN TOMATOES SCORE —" }
    m.listRow = id
    m.listOpts = opts
    openOverlay("row", titles[id], labels, ids, focus)
end sub

' A choice that no longer has any movies (say, after switching to Haven't seen) goes back to Any
sub validateFilters()
    for each id in ["genre", "holiday", "length", "decade", "rt"]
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
    titles = { show: "SHOW", genre: "GENRE", holiday: "HOLIDAY", length: "LENGTH", decade: "DECADE", rt: "{tomato} SCORE" }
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
    else if m.filter.show = "watchlist" and m.watch.loading and all = 0
        t = "LOADING YOUR PLEX WATCHLIST…"
    else if m.filter.show = "watchlist" and m.watch.error <> "" and all = 0
        t = "CAN’T LOAD YOUR WATCHLIST: " + UCase(m.watch.error) + "."
    else if all = 0
        if m.filter.show = "unwatched"
            t = "YOU’VE SEEN EVERYTHING! SWITCH SHOW TO ALL MOVIES."
        else if m.filter.show = "watchlist"
            t = "NONE OF YOUR WATCHLIST IS IN YOUR LIBRARY."
        else
            t = "NO MOVIES IN YOUR PLEX LIBRARY YET."
        end if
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
    if m.ui = "busy" or m.ui = "loading" then return
    if m.vcr.trayUp then m.vcr.mode = "EJECT ⏏" else m.vcr.mode = "STOP ■"
    updateChannels()
    ch = -1
    for i = 0 to m.chanGenres.Count() - 1
        if m.chanGenres[i] = m.filter.genre then ch = i
    end for
    m.vcr.chan = ch
    if ch >= 0 then m.vcr.count = chanName(ch) else m.vcr.count = "CH--"
    ' a tape out of the VCR: its title, until the next spin
    if m.vcr.trayUp and m.pick <> invalid
        m.vcr.wide = true
        m.vcr.big = m.pick.t
        return
    end if
    m.vcr.wide = false
    n = filtered().Count()
    if n = 1
        m.vcr.big = "1 MOVIE"
    else if n > 1
        m.vcr.big = n.ToStr() + " MOVIES"
    else if m.server = invalid
        m.vcr.big = "LINK PLEX"
    else if not m.loaded or (m.filter.show = "watchlist" and m.watch.loading)
        if m.loadError <> "" and not m.loading then m.vcr.big = "NO SIGNAL" else m.vcr.big = "LOADING…"
    else
        m.vcr.big = "NO MATCH"
    end if
end sub

' The bar under the VCR on the home screen: what the key the remote is on does
sub renderStage()
    renderCaption()
end sub

' ---------------------------------------------------------------- the pick, beside its box

function canResume(mv as Object) as Boolean
    return mv.vo > 60000 and (mv.dur = 0 or mv.vo < mv.dur * 0.95)
end function

function lengthMs(mv as Object) as Integer
    if mv.dur > 0 then return mv.dur
    return mv.d * 60000
end function

' "ENDS AROUND 9:02 PM", from now; resuming, from where you stopped
function endsText(mv as Object) as String
    total = lengthMs(mv)
    if total <= 0 then return ""
    if canResume(mv)
        return "RESUME AT " + rrTimecode(mv.vo) + " · ENDS AROUND " + rrClockIn(Int((total - mv.vo) / 1000), true)
    end if
    return "ENDS AROUND " + rrClockIn(Int(total / 1000), true)
end function

' How many lines a text takes, wrapped at a whole word, with this many letters to a line
' (the VCR font gives every letter the same width)
function wrapLines(t as String, perLine as Integer) as Integer
    lines = 1
    cur = 0
    for each w in t.Tokenize(" ")
        n = Len(w)
        if cur = 0
            cur = n
        else if cur + 1 + n <= perLine
            cur = cur + 1 + n
        else
            lines = lines + 1
            cur = n
        end if
        while cur > perLine
            lines = lines + 1
            cur = cur - perLine
        end while
    end for
    return lines
end function

' Title, details, when it ends, the story, and the remote's shortcuts
sub renderInfo()
    mv = m.pick
    if mv = invalid then return
    width = 1164
    t = UCase(mv.t)
    size = 84
    lines = wrapLines(t, Int(width / (size * 0.4)))
    if lines > 2
        size = 64
        lines = wrapLines(t, Int(width / (size * 0.4)))
        if lines > 2 then lines = 2
    end if
    m.infoTitle.size = size
    m.infoTitle.text = t
    y = lines * size + 14

    parts = []
    if mv.y > 0 then parts.push(mv.y.ToStr())
    if mv.d > 0 then parts.push(UCase(rrRuntime(mv.d)))
    if mv.r <> "" then parts.push(UCase(mv.r))
    if mv.rt > 0 then parts.push("{tomato} " + mv.rt.ToStr() + "%")
    genres = []
    for each g in mv.g
        if genres.Count() < 2 then genres.push(UCase(g))
    end for
    parts.push(rrJoin(genres, ", "))
    if mv.w then parts.push("SEEN IT")
    m.infoMeta.text = rrJoin(parts, " · ")
    m.infoMeta.translation = [0, y]
    y = y + 54

    m.infoEnds.text = endsText(mv)
    m.infoEnds.translation = [0, y]
    if m.infoEnds.text <> "" then y = y + 54
    y = y + 14

    ' the story fills the room down to the buttons
    lineH = 42
    room = 424 - 28 - y
    plotLines = Int(room / lineH)
    if mv.s <> "" and plotLines > 0
        m.infoPlot.text = mv.s
        m.infoPlot.maxLines = plotLines
        m.infoPlot.translation = [0, y]
        m.infoPlot.visible = true
    else
        m.infoPlot.visible = false
    end if

    trailerLabel = "WATCH THE TRAILER"
    if mv.tr = "" then trailerLabel = "NO TRAILER IN PLEX"
    backLabel = "■ BACK TO THE VCR"
    if m.fromVault then backLabel = "■ BACK TO THE VAULT"
    m.actions.items = [{ label: "▶ WATCH NOW" }, { label: trailerLabel }, { label: "◀◀ SPIN AGAIN" }, { label: backLabel }]

    keys = ["▶‖ WATCH"]
    if mv.tr <> "" then keys.push("▶▶ TRAILER")
    keys.append(["◀◀ SPIN AGAIN", "▶ TURN OVER"])
    if m.picks.Count() > 1 then keys.push("◀ LAST TAPE")
    if m.fromVault then keys.push("BACK  VAULT") else keys.push("BACK  VCR")
    keys.push("✱ OPTIONS")
    m.pickHint.text = rrJoin(keys, "  ")
end sub

sub renderFocus()
    m.rows.focus = m.rowIndex
    m.rows.active = (m.ui = "setup" and m.area = "rows")
    panel = (m.ui = "setup" and m.area = "rows")
    m.setup.visible = panel
    m.setupDim.visible = panel
    if m.ui = "setup" and m.area = "keys" then m.vcr.focusRect = keyRect(m.keyIndex) else m.vcr.focusRect = []
    if m.ui = "setup"
        if m.area = "keys" and keyId(m.keyIndex) = "ch"
            c = m.keyIndex - 8
            m.vcr.chan = c ' tuning in: the channel lights, and the display says what's on it
            m.vcr.wide = false
            m.vcr.count = chanName(c)
            g = chanGenre(c)
            if g = invalid
                m.vcr.big = "NO SIGNAL"
            else if g = ""
                m.vcr.big = "ANY GENRE"
            else
                m.vcr.big = g
            end if
        else
            drawVcr()
        end if
        renderCaption()
    end if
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
    if m.pick <> invalid and (m.ui = "picked" or m.ui = "reading") then m.infoEnds.text = endsText(m.pick)
end sub

' ---------------------------------------------------------------- the remote

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if m.introOn
        skipIntro()
        return true
    end if
    if m.overlay.visible then return overlayKey(key)
    if m.ui = "player" then return playerKey(key)
    if m.ui = "tv" then return tvKey(key)
    if m.ui = "loading"
        if key = "back" then abortLoad("")
        return true
    end if
    if m.ui = "signin" then return signinKey(key)
    if m.ui = "busy" then return true
    if m.ui = "vault" then return vaultKey(key) ' ✱ there is Find & Filter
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
    if key = "play"
        startSpin()
        return true
    end if
    if m.area = "rows"
        last = m.rowIds.Count() - 1
        if key = "up"
            if m.rowIndex > 0 then m.rowIndex = m.rowIndex - 1
        else if key = "down"
            if m.rowIndex < last then m.rowIndex = m.rowIndex + 1
        else if key = "left"
            changeRow(-1)
        else if key = "right"
            changeRow(1)
        else if key = "OK"
            if m.rowIds[m.rowIndex] = "show" then changeRow(1) else openRowList(m.rowIds[m.rowIndex])
        else if key = "back"
            m.area = "keys"
            m.keyIndex = KEY_SETUP()
        end if
        renderFocus()
        return true
    end if
    if key = "OK"
        pressKey()
    else if key = "up" or key = "down" or key = "left" or key = "right"
        moveKey(key)
    else if key = "rewind" or key = "replay"
        lastPick()
    else if key = "fastforward"
        openMovieList()
    else if key = "back"
        if m.keyIndex = KEY_SPIN()
            m.top.exitApp = true
        else
            m.keyIndex = KEY_SPIN()
            renderFocus()
        end if
    end if
    return true
end function

' ---------------------------------------------------------------- the VCR's front: the home screen's menu
' Its keys by number: 0-3 the top row (TV GUIDE, LAST PICK, SPIN, MOVIES), 4-7 the bottom row (VAULT, RESET, SOUND,
' WATCHLIST), 8-19 channels 2-13, 20 the SPIN SETUP flap, 21 the PLEX flap.

function KEY_SPIN() as Integer
    return 2
end function

function KEY_VAULT() as Integer
    return 4
end function

function KEY_SETUP() as Integer
    return 20
end function

function keyId(i as Integer) as String
    ids = ["guide", "last", "spin", "movies", "vault", "reset", "sound", "watchlist"]
    if i < 8 then return ids[i]
    if i < 20 then return "ch"
    if i = 20 then return "setup"
    return "plex"
end function

' Where the ring goes round a key, in the VCR's own pixels (its keys, tags and printing are drawn in
' roku/tools/build_assets.py: KEY_X, KEY_ROWS, CHAN_Y and the flaps)
function keyRect(i as Integer) as Object
    xs = [33, 108.2, 183.4, 297.8]
    ws = [65.3, 65.3, 104.5, 65.3]
    if i < 4 then return [xs[i] - 7, 29, ws[i] + 14, 62]
    if i < 8 then return [xs[i - 4] - 7, 93, ws[i - 4] + 14, 64]
    if i < 20 then return [429 + 54 * (i - 8) - 5, 165, 54.4, 38]
    if i = 20 then return [427, 208, 321, 54]
    return [748, 208, 321, 54]
end function

' The remote's arrows go where they look like they'd go on the front
sub moveKey(key as String)
    i = m.keyIndex
    n = i
    if i < 8
        col = i mod 4
        if key = "left" and col > 0
            n = i - 1
        else if key = "right"
            if col < 3
                n = i + 1
            else
                m.lastLeft = i
                n = 8 + m.lastChan
            end if
        else if key = "up" and i >= 4
            n = i - 4
        else if key = "down" and i < 4
            n = i + 4
        end if
    else if i < 20
        c = i - 8
        if key = "left"
            if c > 0 then n = i - 1 else n = m.lastLeft
        else if key = "right" and c < 11
            n = i + 1
        else if key = "down"
            if c < 6 then n = 20 else n = 21
        end if
    else
        if key = "left"
            if i = 21 then n = 20 else n = 7
        else if key = "right" and i = 20
            n = 21
        else if key = "up"
            n = 8 + m.lastChan
        end if
    end if
    if n >= 8 and n < 20 then m.lastChan = n - 8
    if n <> i
        m.keyIndex = n
        renderFocus()
    end if
end sub

sub pressKey()
    id = keyId(m.keyIndex)
    if id = "spin"
        startSpin()
    else if id = "guide"
        openGuide()
    else if id = "last"
        lastPick()
    else if id = "movies"
        openMovieList()
    else if id = "vault"
        openVault()
    else if id = "reset"
        sfx("Key")
        m.filter = { show: "all", genre: "", holiday: "", length: "", decade: "", rt: "" }
        m.reg.Write("show", "all")
        m.reg.Flush()
        renderSetup()
        toast("SETUP CLEARED · ALL MOVIES")
    else if id = "sound"
        m.sound = not m.sound
        saveSettings()
        sfx("Key")
        renderFocus()
    else if id = "watchlist"
        sfx("Key")
        if m.filter.show = "watchlist" then setRow("show", "all") else setRow("show", "watchlist")
    else if id = "ch"
        g = chanGenre(m.keyIndex - 8)
        if g = invalid
            toast("NOTHING ON THIS CHANNEL")
        else
            sfx("Key")
            setRow("genre", g)
        end if
    else if id = "setup"
        sfx("Key")
        m.area = "rows"
        m.rowIndex = 0
        renderFocus()
    else if id = "plex"
        openOptions()
    end if
end sub

' Channel 2 is every genre; 3-13 are your library's biggest genres, in order (they stay put whatever Show is)
sub updateChannels()
    counts = {}
    counts.SetModeCaseSensitive()
    for each mv in m.movies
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
    out = [""]
    for each it in list
        if out.Count() < 12 then out.push(it.name)
    end for
    m.chanGenres = out
end sub

function chanGenre(c as Integer) as Dynamic
    if c >= 0 and c < m.chanGenres.Count() then return m.chanGenres[c]
    return invalid
end function

function chanName(c as Integer) as String
    return "CH" + Right("0" + (c + 2).ToStr(), 2)
end function

' How many movies a genre has, within Show
function genreCount(g as String) as Integer
    n = 0
    for each mv in modePool()
        if g = "" or hasGenre(mv, g) then n = n + 1
    end for
    return n
end function

sub renderCaption()
    if m.ui <> "setup" then return
    id = keyId(m.keyIndex)
    if m.area = "rows" then id = "setup"
    t = ""
    d = ""
    hint = "OK PRESS"
    if id = "spin"
        t = "▶ SPIN"
        d = m.countLine.text
        hint = "OK OR ▶‖ SPIN"
    else if id = "guide"
        t = "TV GUIDE"
        n = m.tv.channelCount
        if m.server = invalid
            d = "LINK PLEX FIRST"
        else if n > 0
            d = n.ToStr() + " CHANNELS, ON NOW"
            if n = 1 then d = "1 CHANNEL, ON NOW"
        else if n = 0
            d = "NO CHANNELS YET: SEE HOW TO MAKE ONE"
        else
            d = "YOUR PLEX CHANNELS, ON NOW"
        end if
    else if id = "last"
        t = "◀◀ LAST PICK"
        if m.picks.Count() > 0 then d = "BRING BACK TONIGHT’S LAST TAPE" else d = "NO TAPES OUT YET TONIGHT"
    else if id = "movies"
        t = "▶▶ MOVIES"
        d = "EVERY MOVIE, A TO Z: PICK ONE YOURSELF"
    else if id = "vault"
        t = "⏏ VAULT"
        d = "YOUR LIBRARY ON VIDEO-STORE SHELVES"
    else if id = "reset"
        t = "■ RESET"
        if filtersOn() or m.filter.show <> "all" then d = "CLEAR THE SETUP BACK TO ALL MOVIES" else d = "THE SETUP IS CLEAR: ALL MOVIES"
    else if id = "sound"
        t = "‖ SOUND"
        if m.sound then d = "VCR SOUNDS ARE ON · OK TURNS THEM OFF" else d = "VCR SOUNDS ARE OFF · OK TURNS THEM ON"
    else if id = "watchlist"
        t = "● WATCHLIST"
        if m.filter.show <> "watchlist"
            d = "SPIN ONLY MOVIES ON YOUR PLEX WATCHLIST"
        else if m.watch.loading
            d = "ON · LOADING YOUR PLEX WATCHLIST…"
        else if m.watch.error <> ""
            d = "ON · CAN’T LOAD IT: " + UCase(m.watch.error)
        else
            d = "ON · " + modePool().Count().ToStr() + " WATCHLIST MOVIES · OK TURNS IT OFF"
        end if
    else if id = "ch"
        c = m.keyIndex - 8
        t = chanName(c)
        g = chanGenre(c)
        if g = invalid
            d = "NOTHING ON THIS CHANNEL"
        else
            if g = "" then name = "ANY GENRE" else name = UCase(g)
            d = name + " · " + genreCount(g).ToStr() + " MOVIES"
            if m.filter.genre = g then d = d + " · ON"
        end if
    else if id = "setup"
        t = "SPIN SETUP"
        d = "SHOW · GENRE · LENGTH · DECADE · SCORE"
    else if id = "plex"
        t = "PLEX"
        d = "RELOAD · SWITCH SERVER · SIGN OUT"
    end if
    m.capTitle.text = t
    m.stageMeta.text = d
    m.capHint.text = hint
end sub

' REW on the home screen: tonight's last tape back out of the VCR
sub lastPick()
    n = m.picks.Count()
    if n = 0
        toast("NO TAPES OUT YET TONIGHT · PRESS SPIN")
        return
    end if
    m.pickPos = n - 1
    m.fromVault = false
    m.ui = "busy"
    renderFocus()
    sfx("Key")
    if m.vcr.trayUp
        m.vcr.trayUp = false
        m.vcr.mode = "LOAD"
        sfx("Load")
        after(0.5, "swapIn")
    else
        after(0.1, "swapIn")
    end if
end sub

' FF/CUE: every movie A to Z in a list; OK takes the tape out
sub openMovieList()
    if m.movies.Count() = 0
        openVault() ' says why there's nothing
        return
    end if
    sorted = []
    for each mv in m.movies
        key = mv.st
        if key = "" then key = mv.t
        sorted.push({ s: LCase(key), mv: mv })
    end for
    sorted.SortBy("s", "i")
    labels = []
    ids = []
    for each it in sorted
        mv = it.mv
        t = UCase(mv.t)
        if Len(t) > 30 then t = Left(t, 29) + "…"
        if mv.y > 0 then t = t + " · " + mv.y.ToStr()
        labels.push(t)
        ids.push("mov:" + mv.k)
    end for
    sfx("Key")
    openOverlay("movies", "— MOVIES A–Z —", labels, ids, 0)
end sub

' ---------------------------------------------------------------- your Plex watchlist (on Plex's Discover service)

function normTitle(t as String) as String
    return CreateObject("roRegex", "[^a-z0-9]", "").ReplaceAll(LCase(t), "")
end function

function plexIdOf(guid as String) as String
    r = CreateObject("roRegex", "^plex://movie/([0-9a-f]+)", "i").Match(guid)
    if r.Count() > 1 then return LCase(r[1])
    return ""
end function

function onWatchlist(mv as Object) as Boolean
    if mv.gu <> invalid
        id = plexIdOf(mv.gu)
        if id <> "" and m.watch.ids.DoesExist(id) then return true
    end if
    return m.watch.titles.DoesExist(normTitle(mv.t) + "|" + mv.y.ToStr())
end function

' At most every 5 minutes unless forced
sub loadWatchlist(force as Boolean)
    if m.watch.loading or m.token = "" then return
    if not force and m.watch.at > 0 and m.uptime.TotalSeconds() - m.watch.at < 300 then return
    m.watch.loading = true
    m.watch.error = ""
    plexTask("watchlist", { token: m.token }, "onWatchlistLoaded")
end sub

sub onWatchlistLoaded(e as Object)
    r = e.getData()
    m.watch.loading = false
    if r.ok
        ids = {}
        for each id in r.ids
            ids[id] = true
        end for
        titles = {}
        for each t in r.titles
            titles[t] = true
        end for
        m.watch.ids = ids
        m.watch.titles = titles
        m.watch.at = m.uptime.TotalSeconds()
        if m.watch.at < 1 then m.watch.at = 1
        if m.ui = "vault" and m.server <> invalid then sendVault()
    else
        m.watch.error = r.error
    end if
    if m.filter.show = "watchlist" then validateFilters()
    if m.ui = "setup" or m.ui = "picked" then renderSetup()
end sub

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
    else if key = "fastforward"
        doAction("trailer")
        return true
    else if key = "right"
        doAction("turn")
        return true
    else if key = "left"
        showEarlierTape()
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
    else if key = "options"
        if m.playingTrailer then return true
        openPlayerOptions()
        return true
    end if
    return false
end function

sub doAction(id as String)
    if id = "watch"
        watchPick()
    else if id = "trailer"
        watchTrailer()
    else if id = "again"
        startSpin()
    else if id = "turn"
        m.ui = "reading"
        m.dim.visible = true
        m.vhs.side = "back"
        renderFocus()
    else if id = "setup"
        if m.fromVault then backToVault() else backToSetup()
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
    m.area = "keys"
    slidePickedOut()
    fadeInfoOut()
    after(0.3, "hidePicked")
    if m.aside then moveVcr(true)
    renderStage()
    fadeStage(true)
    renderSetup()
end sub

' ---------------------------------------------------------------- the intro

' The display's letters settle one by one, left to right, between these times (seconds into the tune):
' from its peak, so FLICK PICK is up while it rings out
function INTRO_SETTLE_FROM() as Float
    return 2.0
end function

function INTRO_SETTLE_TO() as Float
    return 3.4
end function

sub setupIntro()
    m.intro = m.top.findNode("intro")
    m.introBg = m.top.findNode("introBg")
    m.introVcr = m.top.findNode("introVcr")
    m.introSfx = m.top.findNode("sfxIntro")
    m.introDelay = m.top.findNode("introDelay")
    m.introTick = m.top.findNode("introTick")
    m.introHold = m.top.findNode("introHold")
    m.introPress = m.top.findNode("introPress")
    m.introPress.observeField("fire", "onIntroPress")
    m.introZoom = m.top.findNode("introZoom")
    m.introFade = m.top.findNode("introFade")
    m.introDelay.observeField("fire", "onIntroDelay")
    m.introTick.observeField("fire", "onIntroTick")
    m.introHold.observeField("fire", "onIntroHold")
    m.introZoom.observeField("state", "onIntroAnim")
    m.introFade.observeField("state", "onIntroAnim")
    m.introClock = CreateObject("roTimespan")
    m.introPolls = 0
    m.introStarted = false
    ' the display starts dark, as on the splash picture
    m.introVcr.mode = ""
    m.introVcr.count = ""
    m.introVcr.chan = -1
    m.introVcr.wide = true
    m.introVcr.big = ""
    m.intro.visible = true
    m.vcr.visible = false
    m.introOn = true
end sub

' The screen is up: a moment for its first frame to show, then the tune and the letters start together
sub onIntroGo()
    if m.introOn then m.introDelay.control = "start"
end sub

sub onIntroDelay()
    if not m.introOn then return
    ' wait (up to 1.5 s more) for the click and the tune to load, so they play on time
    st = m.introSfx.loadStatus
    kst = m.top.findNode("sfxClicky").loadStatus
    loading = (st <> "ready" and st <> "failed") or (kst <> "ready" and kst <> "failed")
    if m.sound and loading and m.introPolls < 15
        m.introPolls = m.introPolls + 1
        m.introDelay.duration = 0.1
        m.introDelay.control = "start"
        return
    end if
    if m.introStarted then return
    m.introStarted = true
    ' first PLAY is pressed: it goes down with Jake's click (a click, then the clunk of it latching)
    ' and stays down until the VCR is back on the home screen
    m.introVcr.keyDown = true
    sfx("Clicky")
    m.introPress.control = "start"
end sub

sub onIntroPress()
    if not m.introOn then return
    ' then, just after the clunk, the tune, and the display starts shuffling
    if m.sound then m.introSfx.control = "play"
    m.introClock.Mark()
    m.introTick.control = "start"
    onIntroTick()
end sub

sub onIntroTick()
    final = "FLICK PICK"
    n = Len(final)
    letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
    t = m.introClock.TotalMilliseconds() / 1000.0
    s = ""
    for i = 0 to n - 1
        lockAt = INTRO_SETTLE_FROM() + (INTRO_SETTLE_TO() - INTRO_SETTLE_FROM()) * i / (n - 1)
        if t >= lockAt then s = s + Mid(final, i + 1, 1) else s = s + Mid(letters, Rnd(Len(letters)), 1)
    end for
    m.introVcr.big = s
    if t >= INTRO_SETTLE_TO()
        m.introTick.control = "stop"
        m.introVcr.big = final
        m.top.findNode("introShineAnim").control = "start" ' FLICK PICK is whole: a glint sweeps slowly over it
        m.introHold.control = "start"
    end if
end sub

' FLICK PICK holds a moment, then the VCR pulls back into its place on the home screen
' (or, while linking Plex, the intro just fades)
sub onIntroHold()
    if not m.introOn then return
    if m.signin.visible then m.introFade.control = "start" else m.introZoom.control = "start"
end sub

sub onIntroAnim(e as Object)
    if e.getData() = "stopped" then endIntro()
end sub

sub skipIntro()
    m.introSfx.control = "stop"
    endIntro()
end sub

sub endIntro()
    if not m.introOn then return
    m.introOn = false
    m.introVcr.keyDown = false
    for each n in [m.introDelay, m.introPress, m.introTick, m.introHold]
        n.control = "stop"
    end for
    m.introZoom.control = "stop"
    m.introFade.control = "stop"
    m.top.findNode("introShineAnim").control = "stop"
    m.intro.visible = false
    m.vcr.visible = true
end sub

' ---------------------------------------------------------------- the VCR picks a movie

sub sfx(name as String)
    if not m.sound then return
    n = m.top.findNode("sfx" + name)
    if n = invalid then return
    n.control = "stop"
    n.control = "play"
end sub

sub sfxStop(name as String)
    n = m.top.findNode("sfx" + name)
    if n <> invalid then n.control = "stop"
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
    else if name = "swapIn"
        swapIn()
    else if name = "swapShow"
        swapShow()
    else if name = "playLoad"
        playLoad()
    else if name = "playRun"
        playRun()
    else if name = "blueScreen"
        blueScreen()
    else if name = "blueOff"
        blueOff()
    else if name = "loadFaded"
        loadFaded()
    else if name = "vaultLoad"
        vaultLoad()
    else if name = "vaultTick"
        vaultTick()
    else if name = "vaultEject"
        vaultEject()
    else if name = "vaultShow"
        vaultShow()
    else if name = "hidePicked"
        if m.ui = "setup" or m.ui = "vault"
            m.picked.visible = false
            m.info.visible = false
        end if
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
        else if m.filter.show = "watchlist" and m.watch.loading
            toast("STILL LOADING YOUR WATCHLIST…")
        else if m.filter.show = "watchlist" and m.watch.error <> ""
            toast("CAN’T LOAD YOUR WATCHLIST · TRYING AGAIN")
            loadWatchlist(true)
        else if m.filter.show = "watchlist" and modePool().Count() = 0
            toast("NONE OF YOUR WATCHLIST IS IN YOUR LIBRARY")
        else
            toast("NO MOVIES MATCH THAT SETUP")
        end if
        return
    end if
    m.ui = "busy"
    m.fromVault = false
    m.spinPool = pool
    renderFocus()
    ' with a tape out, the tray closing is the only sound; otherwise the key clicks
    if not m.vcr.trayUp then sfx("Key")
    m.vcr.keyDown = true
    delay = 0.12
    if m.picked.visible
        m.vhs.side = "front"
        m.dim.visible = false
        slidePickedOut()
        fadeInfoOut()
        delay = 0.35
    end if
    if m.aside
        moveVcr(true)
        delay = 0.5
    end if
    if m.vcr.trayUp
        m.vcr.trayUp = false
        m.vcr.mode = "LOAD"
        sfx("Load")
        delay = 0.55
    end if
    m.capTitle.text = "▶ SPIN"
    m.stageMeta.text = "SEARCHING THE SHELVES…"
    m.capHint.text = ""
    if m.stage.opacity < 1 then fadeStage(true)
    after(delay, "spinBegin")
end sub

sub spinBegin()
    m.picked.visible = false
    m.info.visible = false
    pool = m.spinPool
    ' not a tape you've already had out tonight, while there are others
    had = {}
    for each mv in m.picks
        had[mv.k] = true
    end for
    cands = []
    for each mv in pool
        if not had.DoesExist(mv.k) then cands.push(mv)
    end for
    if cands.Count() = 0 and m.pick <> invalid
        for each mv in pool
            if mv.k <> m.pick.k then cands.push(mv)
        end for
    end if
    if cands.Count() = 0 then cands = pool
    m.winner = cands[Rnd(cands.Count()) - 1]
    loadBox(m.winner) ' its poster loads while the VCR searches
    m.vcr.mode = "SEARCH ▶▶"
    m.vcr.rec = true
    m.vcr.running = true
    sfx("Search")
    m.spinStep = 0
    m.spinCounter = Rnd(3000)
    spinTick()
end sub

' Its pictures first: setting the movie starts painting its box with them
sub loadBox(mv as Object)
    m.vhs.posterUri = photoUrl(mv.th, 372, 560)
    m.vhs.stillUri = photoUrl(mv.bg, 1052, 472)
    m.vhs.logoUri = logoUrl(mv)
    m.vhs.movie = mv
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
    m.vcr.wide = true ' the winner's title stays on the display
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
    m.picks.push(m.winner)
    if m.picks.Count() > 20 then m.picks.Shift()
    m.pickPos = m.picks.Count() - 1
    presentPick()
end sub

' The box slides in at full size, its details fade in beside it, and the VCR steps aside
sub presentPick()
    m.setup.visible = false
    m.picked.translation = [-680, 0]
    m.picked.visible = true
    m.pickedInMove.keyValue = [[-680, 0], [0, 0]]
    m.pickedIn.control = "start"
    renderInfo()
    m.info.opacity = 0
    m.info.visible = true
    m.infoInFade.keyValue = [0.0, 1.0]
    m.infoIn.control = "start"
    if m.stage.opacity > 0 then fadeStage(false)
    if not m.aside then moveVcr(false)
    m.actionIndex = 0
    m.ui = "picked"
    renderFocus()
    drawVcr()
    if pickInfo() = invalid then plexTask("details", serverParams({ key: m.pick.k }), "onPickInfo")
end sub

' ◀ on the pick: the tape before this one tonight (from the first, round to the newest)
sub showEarlierTape()
    n = m.picks.Count()
    if n < 2
        toast("NO EARLIER TAPES YET · ◀◀ SPINS AGAIN")
        return
    end if
    m.pickPos = m.pickPos - 1
    if m.pickPos < 0 then m.pickPos = n - 1
    m.ui = "busy"
    renderFocus()
    slidePickedOut()
    fadeInfoOut()
    m.vcr.trayUp = false
    m.vcr.mode = "LOAD"
    sfx("Load")
    after(0.5, "swapIn")
end sub

sub swapIn()
    m.winner = m.picks[m.pickPos]
    loadBox(m.winner)
    m.vcr.tapeTitle = m.winner.t
    m.vcr.trayUp = true
    m.vcr.thunk = true
    sfx("Eject")
    after(0.45, "swapShow")
end sub

sub swapShow()
    m.pick = m.winner
    presentPick()
    toast("TAPE " + (m.pickPos + 1).ToStr() + " OF " + m.picks.Count().ToStr() + " TONIGHT")
end sub

' The box slides off to the left, from wherever it is
sub slidePickedOut()
    m.pickedIn.control = "stop"
    m.pickedOutMove.keyValue = [m.picked.translation, [-680, 0]]
    m.pickedOut.control = "start"
end sub

sub fadeInfoOut()
    m.infoIn.control = "stop"
    m.infoOutFade.keyValue = [m.info.opacity, 0.0]
    m.infoOut.control = "start"
end sub

' The bar under the VCR fades in or out, from however it is
sub fadeStage(show as Boolean)
    m.stageIn.control = "stop"
    m.stageOut.control = "stop"
    if show
        m.stageInFade.keyValue = [m.stage.opacity, 1.0]
        m.stageIn.control = "start"
    else
        m.stageOutFade.keyValue = [m.stage.opacity, 0.0]
        m.stageOut.control = "start"
    end if
end sub

' The VCR comes forward to the middle (home) or steps aside to the bottom right, from wherever it is
sub moveVcr(home as Boolean)
    m.vcrHome.control = "stop"
    m.vcrAside.control = "stop"
    if home
        m.vcrHomeMove.keyValue = [m.vcr.translation, [162, 420]]
        m.vcrHomeScale.keyValue = [m.vcr.scale, [1.45, 1.45]]
        m.vcrHome.control = "start"
    else
        m.vcrAsideMove.keyValue = [m.vcr.translation, [1138, 728]]
        m.vcrAsideScale.keyValue = [m.vcr.scale, [0.62, 0.62]]
        m.vcrAside.control = "start"
    end if
    m.aside = not home
end sub

' A picture from your Plex server, resized by Plex
function photoUrl(path as String, w as Integer, h as Integer) as String
    if path = "" or m.server = invalid then return ""
    q = "width=" + w.ToStr() + "&height=" + h.ToStr() + "&minSize=1&upscale=1&url=" + rrEscape(path)
    return m.server.uri + "/photo/:/transcode?" + q + "&X-Plex-Token=" + rrEscape(m.server.token)
end function

' The movie's title logo from Plex, kept see-through, fitted inside w x h
function logoUrl(mv as Object) as String
    if mv.lg = invalid or mv.lg = "" or m.server = invalid then return ""
    q = "width=960&height=208&format=png&url=" + rrEscape(mv.lg)
    return m.server.uri + "/photo/:/transcode?" + q + "&X-Plex-Token=" + rrEscape(m.server.token)
end function

' ---------------------------------------------------------------- the TV guide: your Plex channels (TvGuide.xml)

' What the guide needs to reach Plex
function tvServer() as Dynamic
    if m.server = invalid then return invalid
    return { uri: m.server.uri, token: m.server.token, clientId: m.clientId }
end function

sub openGuide()
    if m.server = invalid
        showSignIn()
        return
    end if
    if m.server.uri = ""
        toast("STILL LOOKING FOR YOUR PLEX SERVER…")
        return
    end if
    sfx("Key")
    m.tv.visible = true
    m.tv.callFunc("open", tvServer())
    m.ui = "tv"
    renderFocus()
end sub

' The channels have been read: the TV GUIDE key's caption says how many
sub onTvCount()
    if m.ui = "setup" then renderCaption()
end sub

function tvKey(key as String) as Boolean
    if m.tv.callFunc("key", key) = "close" then closeGuide()
    return true
end function

' Back to the VCR, on the TV GUIDE key
sub closeGuide()
    m.tv.callFunc("close", invalid)
    m.tv.visible = false
    m.ui = "setup"
    m.area = "keys"
    m.keyIndex = 0
    m.stage.opacity = 1
    renderStage()
    renderSetup()
    renderFocus()
end sub

' ---------------------------------------------------------------- the Vault: the library on video-store shelves

sub openVault()
    if m.movies.Count() = 0
        if m.server = invalid
            showSignIn()
        else if not m.loaded
            toast("STILL LOADING YOUR MOVIES…")
        else
            toast("NO MOVIES IN YOUR PLEX LIBRARY YET")
        end if
        return
    end if
    sendVault()
    showVault()
end sub

sub showVault()
    loadWatchlist(false)
    m.vault.visible = true
    m.vault.fade = "in"
    m.ui = "vault"
    renderFocus()
end sub

' The Vault gets the short fields it needs (it rebuilds its shelves only when they've changed)
sub sendVault()
    list = []
    for each mv in m.movies
        list.push({ k: mv.k, t: mv.t, st: mv.st, y: mv.y, d: mv.d, r: mv.r, g: mv.g, w: mv.w, a: mv.a, rt: mv.rt, lg: mv.lg, th: mv.th, s: Left(mv.s, 240), staff: onWatchlist(mv) })
    end for
    m.vault.serverUri = m.server.uri
    m.vault.token = m.server.token
    m.vault.movies = list
end sub

function movieByKey(k as String) as Dynamic
    for each mv in m.movies
        if mv.k = k then return mv
    end for
    return invalid
end function

function vaultKey(key as String) as Boolean
    r = m.vault.callFunc("key", key)
    if r = "close"
        closeVault()
    else if r = "take"
        cur = m.vault.callFunc("current", invalid)
        if cur <> invalid
            mv = movieByKey(cur.k)
            if mv <> invalid then takeFromVault(mv)
        end if
    end if
    return true
end function

' Back to the setup, on the Vault button
sub closeVault()
    m.ui = "setup"
    m.area = "keys"
    m.keyIndex = KEY_VAULT()
    m.picked.visible = false
    m.info.visible = false
    m.stage.opacity = 1
    renderStage()
    m.vault.fade = "out"
    renderSetup()
end sub

sub onVaultFaded()
    if m.vault.faded = "out" and m.ui <> "vault" then m.vault.visible = false
end sub

sub onVaultView()
    m.reg.Write("vaultView", m.vault.view)
    m.reg.Flush()
end sub

' OK on a tape: it goes in the VCR, which rewinds it (be kind!) while its box is painted, and pops it up
' as the pick
' (also from the Movies A-Z list, with fromVault false: Back then returns to the home screen)
sub takeFromVault(mv as Object, fromVault = true as Boolean)
    m.ui = "busy"
    m.fromVault = fromVault
    m.winner = mv
    renderFocus()
    loadBox(mv)
    sfx("Key")
    m.vcr.keyDown = true
    m.stage.opacity = 1
    m.capTitle.text = "◀◀ REWIND"
    m.stageMeta.text = "BE KIND, REWIND…"
    m.capHint.text = ""
    if fromVault then m.vault.fade = "out"
    after(0.3, "vaultLoad")
end sub

sub vaultLoad()
    m.vcr.tapeTitle = m.winner.t
    m.vcr.trayUp = false
    m.vcr.mode = "LOAD"
    m.vcr.wide = true
    m.vcr.big = m.winner.t
    sfx("Load")
    m.rewindStep = 0
    m.rewindFrom = 1500 + Rnd(3500)
    after(0.55, "vaultTick")
end sub

' The counter runs back to 0000, quickly at first, then easing in
sub vaultTick()
    steps = 18
    i = m.rewindStep
    if i = 0
        m.vcr.mode = "REWIND ◀◀"
        m.vcr.running = true
    end if
    if i >= steps
        m.vcr.count = "0000"
        m.vcr.running = false
        m.vcr.keyDown = false
        m.vcr.mode = "EJECT ⏏"
        after(0.22, "vaultEject")
        return
    end if
    rest = 1 - (i + 1) / steps
    m.vcr.count = Right("0000" + Int(m.rewindFrom * rest * rest).ToStr(), 4)
    m.vcr.chan = (steps - i) mod 12
    m.rewindStep = i + 1
    after(0.09, "vaultTick")
end sub

sub vaultEject()
    m.vcr.trayUp = true
    m.vcr.thunk = true
    sfx("Eject")
    after(0.45, "vaultShow")
end sub

sub vaultShow()
    m.pick = m.winner
    last = invalid
    if m.picks.Count() > 0 then last = m.picks[m.picks.Count() - 1]
    if last = invalid
        m.picks.push(m.winner)
    else if last.k <> m.winner.k
        m.picks.push(m.winner)
    end if
    if m.picks.Count() > 20 then m.picks.Shift()
    m.pickPos = m.picks.Count() - 1
    presentPick()
end sub

' From the pick back to the Vault's shelves, on the same tape
sub backToVault()
    m.ui = "vault"
    m.vhs.side = "front"
    m.dim.visible = false
    slidePickedOut()
    fadeInfoOut()
    after(0.3, "hidePicked")
    if m.aside then moveVcr(true)
    drawVcr()
    if m.server <> invalid then sendVault() ' the tape may have been watched
    showVault()
end sub

' ---------------------------------------------------------------- pop-up lists

' A list of buttons; more than 8 scroll, with ▲ ▼ showing there's more
sub openOverlay(kind as String, title as String, labels as Object, ids as Object, focus = 0 as Integer)
    m.overlayKind = kind
    m.overlayIds = ids
    m.overlayLabels = labels
    n = labels.Count()
    if focus < 0 or focus >= n then focus = 0
    m.overlayIndex = focus
    m.overlayTop = -1
    m.panel.removeChildren(m.panel.getChildren(-1, 0))
    vis = n
    if vis > 8 then vis = 8
    m.overlayVis = vis
    w = 1000
    h = 160 + vis * 92
    x = (1920 - w) / 2
    y = (1080 - h) / 2
    rrRect(m.panel, m.c.shadow, x + 12, y + 12, w, h)
    rrRect(m.panel, m.c.card, x, y, w, h)
    rrFrame(m.panel, m.c.white, x, y, w, h, 4)
    t = m.panel.createChild("ShadowText")
    t.setFields({ text: title, size: 54, color: m.c.gold, width: w, horizAlign: "center", translation: [x, y + 34] })
    m.overlayUp = m.panel.createChild("ShadowText")
    m.overlayUp.setFields({ text: "▲", size: 46, color: m.c.gold, translation: [x + w - 70, y + 38] })
    m.overlayDown = m.panel.createChild("ShadowText")
    m.overlayDown.setFields({ text: "▼", size: 46, color: m.c.gold, translation: [x + w - 70, y + h - 56] })
    menu = m.panel.createChild("OsdMenu")
    menu.setFields({ style: "buttons", width: w - 140, rowHeight: 72, gap: 20, size: 46, translation: [x + 70, y + 120] })
    menu.active = true
    m.overlayMenu = menu
    renderOverlayList()
    m.overlay.visible = true
    m.top.setFocus(true) ' the remote talks to the list, even over a paused movie
end sub

sub renderOverlayList()
    n = m.overlayLabels.Count()
    vis = m.overlayVis
    top = m.overlayTop
    if top < 0 then top = 0
    if m.overlayIndex < top then top = m.overlayIndex
    if m.overlayIndex >= top + vis then top = m.overlayIndex - vis + 1
    if top <> m.overlayTop
        m.overlayTop = top
        items = []
        for i = top to top + vis - 1
            items.push({ label: m.overlayLabels[i] })
        end for
        m.overlayMenu.items = items
    end if
    m.overlayMenu.focus = m.overlayIndex - top
    m.overlayUp.visible = top > 0
    m.overlayDown.visible = top + vis < n
end sub

' resume: while a movie plays, it carries on once the list closes
sub closeOverlay(resume = true as Boolean)
    m.overlay.visible = false
    m.panel.removeChildren(m.panel.getChildren(-1, 0))
    if m.ui = "player" and m.video <> invalid
        if resume then m.video.control = "resume"
        m.video.setFocus(true)
    end if
end sub

function overlayKey(key as String) as Boolean
    last = m.overlayIds.Count() - 1
    if key = "up"
        if m.overlayIndex > 0 then m.overlayIndex = m.overlayIndex - 1
    else if key = "down"
        if m.overlayIndex < last then m.overlayIndex = m.overlayIndex + 1
    else if key = "left" or key = "rewind" ' a page at a time, through a long list
        m.overlayIndex = m.overlayIndex - m.overlayVis
        if m.overlayIndex < 0 then m.overlayIndex = 0
    else if key = "right" or key = "fastforward"
        m.overlayIndex = m.overlayIndex + m.overlayVis
        if m.overlayIndex > last then m.overlayIndex = last
    else if key = "OK"
        chooseOverlay(m.overlayIds[m.overlayIndex])
        return true
    else if key = "back"
        if m.overlayKind <> "servers" or m.server <> invalid then closeOverlay()
        return true
    end if
    renderOverlayList()
    return true
end function

sub chooseOverlay(id as String)
    if Left(id, 3) = "srv"
        closeOverlay()
        chooseServer(m.serverList[Mid(id, 4).ToInt()])
        return
    end if
    if Left(id, 4) = "mov:"
        closeOverlay()
        mv = movieByKey(Mid(id, 5))
        if mv <> invalid then takeFromVault(mv, false)
        return
    end if
    if Left(id, 3) = "opt"
        closeOverlay()
        setRow(m.listRow, m.listOpts[Mid(id, 4).ToInt()][0])
        return
    end if
    if id = "subs" or id = "audio"
        closeOverlay(false)
        openTrackList(id)
        return
    end if
    if Left(id, 4) = "sub:"
        closeOverlay(false)
        chooseTrack("subtitle", Mid(id, 5))
        return
    end if
    if Left(id, 4) = "aud:"
        closeOverlay(false)
        chooseTrack("audio", Mid(id, 5))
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
        openOptions("sound")
    else if id = "server"
        toast("LOOKING FOR YOUR PLEX SERVERS…")
        findServers()
    else if id = "signout"
        signOut()
    end if
end sub

sub openOptions(focusId = "" as String)
    labels = []
    ids = []
    if m.ui = "picked" then addTrackItems(labels, ids)
    soundLabel = "VCR SOUNDS: ON"
    if not m.sound then soundLabel = "VCR SOUNDS: OFF"
    for each it in [["reload", "RELOAD MOVIES FROM PLEX"], ["sound", soundLabel], ["server", "SWITCH PLEX SERVER"], ["signout", "SIGN OUT OF PLEX"], ["close", "CLOSE"]]
        ids.push(it[0])
        labels.push(it[1])
    end for
    focus = 0
    for i = 0 to ids.Count() - 1
        if ids[i] = focusId then focus = i
    end for
    openOverlay("options", "— OPTIONS —", labels, ids, focus)
end sub

' ---------------------------------------------------------------- subtitles and sound tracks

' What Plex says about the pick's file, if it has said yet
function pickInfo() as Dynamic
    if m.pick = invalid or m.pickInfo = invalid then return invalid
    if m.pickInfo.key <> m.pick.k then return invalid
    return m.pickInfo
end function

sub onPickInfo(e as Object)
    r = e.getData()
    if not r.ok or m.pick = invalid then return
    if r.key = m.pick.k then m.pickInfo = r
end sub

function chosenTrack(list as Object, none as String) as String
    for each t in list
        if t.sel then return UCase(t.name)
    end for
    return none
end function

sub addTrackItems(labels as Object, ids as Object)
    info = pickInfo()
    if info = invalid then return
    if info.subs.Count() > 0
        labels.push("SUBTITLES: " + chosenTrack(info.subs, "OFF"))
        ids.push("subs")
    end if
    if info.audio.Count() > 1
        labels.push("SOUND TRACK: " + chosenTrack(info.audio, "?"))
        ids.push("audio")
    end if
end sub

' ✱ while watching: subtitles and sound track (the movie waits while you choose)
sub openPlayerOptions()
    labels = []
    ids = []
    addTrackItems(labels, ids)
    if labels.Count() = 0
        toast("NO SUBTITLES OR OTHER SOUND TRACKS ON THIS TAPE")
        return
    end if
    labels.push("▶ KEEP WATCHING")
    ids.push("keep")
    m.video.control = "pause"
    m.top.setFocus(true)
    openOverlay("options", "— SUBTITLES & SOUND —", labels, ids)
end sub

sub openTrackList(which as String)
    info = pickInfo()
    if info = invalid then return
    labels = []
    ids = []
    focus = 0
    if which = "subs"
        labels.push("OFF")
        ids.push("sub:0")
        list = info.subs
        prefix = "sub:"
        title = "— SUBTITLES —"
    else
        list = info.audio
        prefix = "aud:"
        title = "— SOUND TRACK —"
    end if
    for each t in list
        if t.sel then focus = labels.Count()
        labels.push(UCase(t.name))
        ids.push(prefix + t.id)
    end for
    for i = 0 to labels.Count() - 1
        if i = focus then labels[i] = "● " + labels[i]
    end for
    openOverlay("tracks", title, labels, ids, focus)
end sub

' Save the choice in Plex (so Plex's own apps share it), then, while watching, pick up with it
sub chooseTrack(which as String, id as String)
    info = pickInfo()
    if info = invalid or info.partId = "" then return
    if which = "subtitle" then list = info.subs else list = info.audio
    same = false
    for each t in list
        if t.sel and t.id = id then same = true
    end for
    if which = "subtitle" and id = "0" and not info.subtitles then same = true
    if same
        if m.ui = "player" and m.video <> invalid then m.video.control = "resume"
        return
    end if
    plexTask("setStream", serverParams({ partId: info.partId, which: which, id: id }), "onTrackSet")
end sub

sub onTrackSet(e as Object)
    r = e.getData()
    info = pickInfo()
    playing = (m.ui = "player" and m.video <> invalid)
    if not r.ok or info = invalid
        if not r.ok then toast(UCase(r.error))
        if playing then m.video.control = "resume"
        return
    end if
    if r.which = "subtitle" then list = info.subs else list = info.audio
    name = "OFF"
    for each t in list
        t.sel = (t.id = r.id)
        if t.sel then name = UCase(t.name)
    end for
    if r.which = "subtitle"
        info.subtitles = r.id <> "0"
        toast("SUBTITLES: " + name)
    else
        toast("SOUND TRACK: " + name)
    end if
    if playing then restartPlayback()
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
    m.pickHint.visible = false ' the toast sits where the shortcuts are
    m.hint.visible = false
    m.toastTimer.control = "stop"
    m.toastTimer.control = "start"
end sub

sub onToastTimer()
    m.toastBox.visible = false
    m.pickHint.visible = true
    m.hint.visible = true
end sub

' ---------------------------------------------------------------- watching

sub watchPick()
    mv = m.pick
    if mv = invalid then return
    if canResume(mv)
        total = lengthMs(mv)
        restEnds = ""
        fullEnds = ""
        if total > 0
            restEnds = " · ENDS " + rrClockIn(Int((total - mv.vo) / 1000), true)
            fullEnds = " · ENDS " + rrClockIn(Int(total / 1000), true)
        end if
        openOverlay("resume", "— PICK UP WHERE YOU LEFT OFF? —", ["▶ RESUME AT " + rrTimecode(mv.vo) + restEnds, "▶ FROM THE BEGINNING" + fullEnds], ["resume", "start"])
    else
        startPlayback(0)
    end if
end sub

' The tape goes in: the box and its details step off, the VCR comes forward and takes the tape, its PLAY
' goes down and the heads run up, then the TV cuts to the VCR's blue screen with PLAY, then to black with the
' tape's tracking noise rolling up it while Plex gets the movie ready, and that lifts off the picture once it
' comes (Back calls it off).
' Restarting with other subtitles, the screen is already black.
sub startPlayback(offsetMs as Integer)
    if m.pick = invalid or m.server = invalid then return
    m.playOffset = offsetMs
    m.load = { faded: false, info: invalid, trailer: false }
    m.playOsd.text = "PLAY ▶"
    m.picture = false
    m.ui = "loading"
    renderFocus()
    if m.restarting
        m.restarting = false
        m.blackTimer.control = "stop"
        m.fromBlack.control = "stop"
        m.blueScreen.visible = false
        m.blackout.opacity = 1
        m.blackout.visible = true
        trackingNoise(true)
        m.load.faded = true
    else
        sfx("Key")
        m.vcr.keyDown = true
        m.vhs.side = "front"
        m.dim.visible = false
        slidePickedOut()
        fadeInfoOut()
        moveVcr(true)
        m.capTitle.text = "▶ PLAY"
        m.stageMeta.text = "THE TAPE GOES IN…"
        m.capHint.text = "BACK STOPS"
        fadeStage(true)
        after(0.45, "playLoad")
    end if
    plexTask("details", serverParams({ key: m.pick.k }), "onDetails")
end sub

' In the middle again, the VCR takes the tape down into its slot...
sub playLoad()
    if m.ui <> "loading" then return
    m.vcr.trayUp = false
    m.vcr.mode = "LOAD"
    sfx("Load")
    after(0.45, "playRun")
end sub

' ...it lands, and the display says PLAY with the movie's title while the heads run up
sub playRun()
    if m.ui <> "loading" then return
    sfx("Play")
    m.vcr.thunk = true
    m.vcr.mode = "PLAY ▶"
    m.vcr.wide = true
    m.vcr.big = m.pick.t
    m.vcr.count = "0000"
    after(0.6, "blueScreen")
end sub

' The tape's tracking noise, rolling up the black
sub trackingNoise(on as Boolean)
    m.tracking.visible = on
    if on
        m.trackRoll.control = "start"
        m.trackRollB.control = "start"
        m.trackFlick.control = "start"
        m.trackFlickB.control = "start"
    else
        m.trackRoll.control = "stop"
        m.trackRollB.control = "stop"
        m.trackFlick.control = "stop"
        m.trackFlickB.control = "stop"
    end if
end sub

' The picture has come: the black and its noise lift off the movie
sub showPicture()
    if m.picture then return
    m.picture = true
    sfxStop("Play") ' the movie's own sound takes over
    if not m.blackout.visible then return
    m.toBlack.control = "stop"
    m.fromBlackFade.keyValue = [m.blackout.opacity, 0.0]
    m.fromBlack.control = "start"
    m.blackTimer.control = "stop"
    m.blackTimer.control = "start"
end sub

' Leaving the movie: the TV cuts to the VCR's blue screen with STOP on it, which lifts off the pick
sub coverWithBlue()
    m.toBlack.control = "stop"
    m.fromBlack.control = "stop"
    m.blackTimer.control = "stop"
    trackingNoise(false)
    m.blueScreen.visible = true
    m.playOsd.text = "STOP ■"
    m.blackout.opacity = 1
    m.blackout.visible = true
end sub

' The trailer: the tape stays in the tray; the screen fades to black and the trailer plays.
' Plex doesn't count it as watching the movie.
sub watchTrailer()
    mv = m.pick
    if mv = invalid or m.server = invalid then return
    if mv.tr = ""
        toast("PLEX HAS NO TRAILER FOR THIS ONE")
        return
    end if
    m.load = { faded: false, info: invalid, trailer: true }
    m.ui = "loading"
    renderFocus()
    sfx("Key")
    m.playOsd.text = "TRAILER ▶"
    m.picture = false
    m.blackTimer.control = "stop"
    m.fromBlack.control = "stop"
    m.blueScreen.visible = false
    m.blackout.opacity = 0
    m.blackout.visible = true
    trackingNoise(true)
    m.toBlack.control = "start"
    after(0.75, "loadFaded")
    plexTask("trailer", serverParams({ key: mv.tr }), "onTrailer")
end sub

sub onTrailer(e as Object)
    r = e.getData()
    if m.ui <> "loading" or m.load = invalid then return
    if not rrIsTrue(m.load.trailer) then return
    if not r.ok
        abortLoad(UCase(r.error))
        return
    end if
    m.load.info = r
    maybePlay()
end sub

' The TV cuts to the VCR's blue screen, PLAY in its corner, as the tape starts (its beep comes just after)...
sub blueScreen()
    if m.ui <> "loading" then return
    m.blackTimer.control = "stop"
    m.fromBlack.control = "stop"
    m.toBlack.control = "stop"
    trackingNoise(false)
    m.blueScreen.visible = true
    m.blackout.opacity = 1
    m.blackout.visible = true
    after(0.85, "blueOff")
end sub

' ...then the tape's signal: black, with its tracking noise rolling up it until the picture comes
sub blueOff()
    if m.ui <> "loading" or m.load = invalid then return
    m.blueScreen.visible = false
    trackingNoise(true)
    m.load.faded = true
    maybePlay()
end sub

sub loadFaded()
    if m.ui <> "loading" or m.load = invalid then return
    m.load.faded = true
    maybePlay()
end sub

sub onDetails(e as Object)
    r = e.getData()
    if m.ui <> "loading" or m.load = invalid or m.pick = invalid then return
    if not r.ok
        abortLoad(UCase(r.error))
        return
    end if
    if r.key <> m.pick.k then return
    m.pickInfo = r
    m.load.info = r
    maybePlay()
end sub

sub maybePlay()
    if m.load = invalid then return
    if not m.load.faded or m.load.info = invalid then return
    if rrIsTrue(m.load.trailer)
        info = m.load.info
        m.load = invalid
        openTrailer(info)
        return
    end if
    m.playInfo = m.load.info
    m.load = invalid
    m.direct = canDirectPlay(m.playInfo)
    openPlayer(m.playOffset)
end sub

sub abortLoad(msg as String)
    m.load = invalid
    returnFromTape()
    if msg <> "" then toast(msg)
end sub

' Out of the movie (or it didn't start): the black lifts, the box and its details come back, the VCR steps
' aside again and the tape pops back up in its tray
sub returnFromTape()
    m.seqTimer.control = "stop"
    sfxStop("Play")
    m.toBlack.control = "stop"
    restorePick(m.blackout.visible and m.blackout.opacity > 0.99)
    if m.blackout.visible
        m.fromBlackFade.keyValue = [m.blackout.opacity, 0.0] ' from however dark it got
        m.fromBlack.control = "start"
        m.blackTimer.control = "stop"
        m.blackTimer.control = "start"
    end if
    m.vcr.keyDown = false
    if not m.vcr.trayUp
        m.vcr.trayUp = true
        m.vcr.thunk = true
        sfx("Eject")
    end if
    m.ui = "picked"
    m.top.setFocus(true)
    renderInfo()
    renderFocus()
    drawVcr()
end sub

' Put back at once when it's all under the black; otherwise (Back while the tape went in) it slides back
sub restorePick(instant as Boolean)
    m.pickedOut.control = "stop"
    m.infoOut.control = "stop"
    m.stageIn.control = "stop"
    m.picked.visible = true
    m.info.visible = true
    if instant
        m.pickedIn.control = "stop"
        m.infoIn.control = "stop"
        m.vcrHome.control = "stop"
        m.vcrAside.control = "stop"
        m.picked.translation = [0, 0]
        m.info.opacity = 1
        m.vcr.translation = [1138, 728]
        m.vcr.scale = [0.62, 0.62]
        m.aside = true
        m.stage.opacity = 0
    else
        m.pickedInMove.keyValue = [m.picked.translation, [0, 0]]
        m.pickedIn.control = "start"
        m.infoInFade.keyValue = [m.info.opacity, 1.0]
        m.infoIn.control = "start"
        moveVcr(false)
        if m.stage.opacity > 0
            fadeStage(false)
        end if
    end if
end sub

sub onBlackTimer()
    if m.ui = "loading" or (m.ui = "player" and not m.picture) then return
    m.blackout.visible = false
    m.blueScreen.visible = false
    trackingNoise(false)
end sub

' Play the file as it is when this TV can; otherwise Plex converts it on the fly
' (and it does whenever you picked subtitles, burning them into the picture).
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
    q = "X-Plex-Token=" + rrEscape(m.server.token) + "&X-Plex-Client-Identifier=" + rrEscape(m.clientId) + "&X-Plex-Product=Flick%20Pick"
    return m.server.uri + i.partKey + "?" + q
end function

' Plex's own streaming: copies the picture when it can and converts the rest
function transcodeUrl() as String
    m.session = m.di.GetRandomUUID()
    q = "path=" + rrEscape("/library/metadata/" + m.pick.k)
    q = q + "&mediaIndex=0&partIndex=0&protocol=hls&fastSeek=1&directPlay=0&directStream=1&directStreamAudio=1"
    q = q + "&videoQuality=100&maxVideoBitrate=20000&videoResolution=1920x1080&subtitleSize=100&audioBoost=100"
    q = q + "&subtitles=burn&location=lan&session=" + m.session + "&X-Plex-Session-Identifier=" + m.session
    q = q + "&X-Plex-Product=Flick%20Pick&X-Plex-Version=1.0&X-Plex-Platform=Chrome&X-Plex-Device=Roku"
    q = q + "&X-Plex-Client-Identifier=" + rrEscape(m.clientId) + "&X-Plex-Token=" + rrEscape(m.server.token)
    return m.server.uri + "/video/:/transcode/universal/start.m3u8?" + q
end function

' Where a node sits among the screen's layers
function layerOf(node as Object) as Integer
    kids = m.top.getChildren(-1, 0)
    for i = 0 to kids.Count() - 1
        if kids[i].isSameNode(node) then return i
    end for
    return kids.Count()
end function

sub openTrailer(info as Object)
    closeVideoNode()
    c = CreateObject("roSGNode", "ContentNode")
    c.title = m.pick.t + " (trailer)"
    sep = "?"
    if Instr(1, info.partKey, "?") > 0 then sep = "&"
    c.url = m.server.uri + info.partKey + sep + "X-Plex-Token=" + rrEscape(m.server.token) + "&X-Plex-Client-Identifier=" + rrEscape(m.clientId) + "&X-Plex-Product=Flick%20Pick"
    if info.container = "mkv" then c.streamFormat = "mkv" else c.streamFormat = "mp4"
    m.toastBox.visible = false
    ' under the black, which lifts once the picture comes
    v = CreateObject("roSGNode", "Video")
    m.top.insertChild(v, layerOf(m.blackout))
    v.width = 1920
    v.height = 1080
    v.observeField("state", "onVideoState")
    v.content = c
    v.control = "play"
    v.setFocus(true)
    m.video = v
    m.picture = false
    m.playingTrailer = true
    m.ui = "player"
end sub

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
    ' under the black, which lifts once the picture comes (and under the pop-up lists and messages)
    v = CreateObject("roSGNode", "Video")
    m.top.insertChild(v, layerOf(m.blackout))
    v.width = 1920
    v.height = 1080
    v.observeField("state", "onVideoState")
    v.content = c
    v.control = "play"
    v.setFocus(true)
    m.video = v
    m.picture = false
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

sub stopTranscode()
    if not m.direct and m.session <> ""
        plexTask("ping", serverParams({ url: m.server.uri + "/video/:/transcode/universal/stop?session=" + m.session }), "")
        m.session = ""
    end if
end sub

sub onVideoState(e as Object)
    st = e.getData()
    if m.video = invalid then return
    if st = "playing" then showPicture()
    if m.playingTrailer
        if st = "finished"
            closePlayer(true)
        else if st = "error"
            closePlayer(false)
            toast("COULDN’T PLAY THE TRAILER")
        end if
        return
    end if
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

' Other subtitles or sound: stop, and start again from here with Plex's new choice
sub restartPlayback()
    if m.video = invalid then return
    posMs = Int(m.video.position * 1000)
    m.timelineTimer.control = "stop"
    closeVideoNode()
    sendTimelineAt("stopped", posMs)
    stopTranscode()
    m.restarting = true
    startPlayback(posMs)
end sub

sub closePlayer(finished as Boolean)
    if m.video = invalid then return
    if m.overlay.visible then closeOverlay(false)
    if m.playingTrailer
        ' after the trailer, Watch now is ready
        coverWithBlue()
        closeVideoNode()
        m.playingTrailer = false
        m.actionIndex = 0
        returnFromTape()
        return
    end if
    m.timelineTimer.control = "stop"
    posMs = Int(m.video.position * 1000)
    durMs = m.playInfo.duration
    if finished and durMs > 0 then posMs = durMs
    coverWithBlue()
    closeVideoNode()
    sendTimelineAt("stopped", posMs)
    if durMs > 0 and posMs >= durMs * 0.9
        plexTask("ping", serverParams({ url: m.server.uri + "/:/scrobble?key=" + m.pick.k + "&identifier=com.plexapp.plugins.library" }), "")
        m.pick.w = true
        m.pick.vo = 0
    else if posMs > 60000
        m.pick.vo = posMs
    end if
    stopTranscode()
    returnFromTape()
end sub
