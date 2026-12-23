' Talks to plex.tv (sign-in, your servers) and to your Plex server (movies, playback reports).
' Plex's JSON keys are case-sensitive here, so they're always read with ["exactName"].

sub init()
    m.top.functionName = "runTask"
end sub

sub runTask()
    p = m.top.params
    kind = m.top.kind
    if kind = "pinNew"
        r = pinNew(p)
    else if kind = "pinCheck"
        r = pinCheck(p)
    else if kind = "servers"
        r = listServers(p)
    else if kind = "connect"
        r = connect(p)
    else if kind = "sections"
        r = sections(p)
    else if kind = "movies"
        r = movies(p)
    else if kind = "details"
        r = details(p)
    else if kind = "setStream"
        r = setStream(p)
    else if kind = "trailer"
        r = trailer(p)
    else if kind = "ping"
        r = ping(p)
    else if kind = "watchlist"
        r = watchlist(p)
    else if kind = "channels"
        r = tvChannels(p)
    else
        r = { ok: false, error: "Unknown request" }
    end if
    r.kind = kind
    m.top.result = r
end sub

' ---------------------------------------------------------------- HTTP

function plexHeaders(p as Object, token as Dynamic) as Object
    name = CreateObject("roDeviceInfo").GetFriendlyName()
    if name = invalid or name = "" then name = "Roku"
    h = {}
    h["Accept"] = "application/json"
    h["X-Plex-Product"] = "Flick Pick"
    h["X-Plex-Version"] = "1.0"
    h["X-Plex-Client-Identifier"] = p.clientId
    h["X-Plex-Platform"] = "Roku"
    h["X-Plex-Device"] = "Roku"
    h["X-Plex-Device-Name"] = name
    if token <> invalid
        if token <> "" then h["X-Plex-Token"] = token
    end if
    return h
end function

function newTransfer(url as String, headers as Object, port as Object) as Object
    ut = CreateObject("roUrlTransfer")
    ut.SetMessagePort(port)
    ut.SetUrl(url)
    ut.RetainBodyOnError(true)
    ut.EnableEncodings(true)
    if LCase(Left(url, 6)) = "https:"
        ut.SetCertificatesFile("common:/certs/ca-bundle.crt")
        ut.InitClientCertificates()
    end if
    for each k in headers
        ut.AddHeader(k, headers[k])
    end for
    return ut
end function

function request(method as String, url as String, headers as Object, timeoutMs as Integer) as Object
    port = CreateObject("roMessagePort")
    ut = newTransfer(url, headers, port)
    if method = "POST" or method = "PUT"
        if method = "PUT" then ut.SetRequest("PUT")
        started = ut.AsyncPostFromString("")
    else
        started = ut.AsyncGetToString()
    end if
    if not started then return { code: -1, body: "", reason: "could not start" }
    while true
        msg = wait(timeoutMs, port)
        if msg = invalid
            ut.AsyncCancel()
            return { code: -1, body: "", reason: "timed out" }
        end if
        if type(msg) = "roUrlEvent"
            if msg.GetInt() = 1 then return { code: msg.GetResponseCode(), body: msg.GetString(), reason: msg.GetFailureReason() }
        end if
    end while
    return { code: -1, body: "", reason: "" }
end function

function failed(res as Object, what as String) as Object
    r = { ok: false, error: what, auth: false }
    if res.code = 401
        r.auth = true
        r.error = "Your Plex sign-in has expired"
    else if res.code > 0
        r.error = what + " (Plex answered " + res.code.ToStr() + ")"
    end if
    return r
end function

' ---------------------------------------------------------------- reading Plex's JSON safely

function isTrue(v as Dynamic) as Boolean
    t = type(v)
    if t = "Boolean" or t = "roBoolean" then return v
    if t = "Integer" or t = "roInteger" then return v <> 0
    return false
end function

function str0(v as Dynamic) as String
    t = type(v)
    if t = "String" or t = "roString" then return v
    if t = "Integer" or t = "roInteger" or t = "LongInteger" or t = "roLongInteger" then return v.ToStr()
    if t = "Float" or t = "roFloat" or t = "Double" or t = "roDouble" then return Str(v).Trim()
    return ""
end function

function num0(v as Dynamic) as Dynamic
    t = type(v)
    if t = "Integer" or t = "roInteger" or t = "LongInteger" or t = "roLongInteger" then return v
    if t = "Float" or t = "roFloat" or t = "Double" or t = "roDouble" then return v
    if t = "String" or t = "roString" then return Val(v)
    return 0
end function

function arr0(v as Dynamic) as Object
    if type(v) = "roArray" then return v
    return []
end function

function container(body as String) as Dynamic
    j = ParseJson(body)
    if j = invalid then return invalid
    if type(j) <> "roAssociativeArray" then return invalid
    return j["MediaContainer"]
end function

' ---------------------------------------------------------------- sign in (plex.tv/link)

function pinNew(p as Object) as Object
    res = request("POST", "https://plex.tv/api/v2/pins", plexHeaders(p, ""), 15000)
    if res.code <> 200 and res.code <> 201 then return failed(res, "Couldn’t reach plex.tv")
    j = ParseJson(res.body)
    if j = invalid then return { ok: false, error: "plex.tv sent something odd" }
    ' the PIN's id can be too big for a plain number here, so take it as written
    id = ""
    re = CreateObject("roRegex", """id""\s*:\s*(\d+)", "")
    mt = re.Match(res.body)
    if mt.Count() > 1 then id = mt[1]
    return { ok: true, id: id, code: str0(j["code"]) }
end function

function pinCheck(p as Object) as Object
    res = request("GET", "https://plex.tv/api/v2/pins/" + p.id, plexHeaders(p, ""), 15000)
    if res.code = 404 then return { ok: false, expired: true, error: "The code expired" }
    if res.code <> 200 then return failed(res, "Couldn’t reach plex.tv")
    j = ParseJson(res.body)
    if j = invalid then return { ok: false, error: "plex.tv sent something odd" }
    return { ok: true, token: str0(j["authToken"]) }
end function

' ---------------------------------------------------------------- your servers

function listServers(p as Object) as Object
    res = request("GET", "https://plex.tv/api/v2/resources?includeHttps=1&includeRelay=1", plexHeaders(p, p.token), 20000)
    if res.code <> 200 then return failed(res, "Couldn’t reach plex.tv")
    j = ParseJson(res.body)
    if type(j) <> "roArray" then return { ok: false, error: "plex.tv sent something odd" }
    out = []
    for each r in j
        if Instr(1, str0(r["provides"]), "server") > 0
            conns = []
            for each c in arr0(r["connections"])
                conns.push({
                    uri: str0(c["uri"])
                    address: str0(c["address"])
                    port: str0(c["port"])
                    local: isTrue(c["local"])
                    relay: isTrue(c["relay"])
                    ipv6: isTrue(c["IPv6"])
                })
            end for
            tok = str0(r["accessToken"])
            if tok = "" then tok = p.token
            out.push({ id: str0(r["clientIdentifier"]), name: str0(r["name"]), owned: isTrue(r["owned"]), token: tok, conns: conns })
        end if
    end for
    return { ok: true, servers: out }
end function

' Find a working address for the server. Plex lists several (home network, internet, Plex's relay);
' try them all at once and prefer the home network: plain http to its local IP works even when the
' router blocks Plex's *.plex.direct names for home addresses.
function connect(p as Object) as Object
    s = p.server
    cands = []
    seen = {}
    for each c in arr0(s.conns)
        if c.local and not c.relay and not c.ipv6 and c.address <> ""
            addCand(cands, seen, "http://" + c.address + ":" + c.port, 1)
        end if
    end for
    for each c in arr0(s.conns)
        rank = 3
        if c.local then rank = 2
        if c.relay then rank = 4
        if c.uri <> "" then addCand(cands, seen, c.uri, rank)
    end for
    if cands.Count() = 0 then return { ok: false, error: "Plex has no address for this server" }

    port = CreateObject("roMessagePort")
    pending = {}
    headers = plexHeaders(p, s.token)
    for each c in cands
        ut = newTransfer(c.uri + "/identity", headers, port)
        if ut.AsyncGetToString() then pending[ut.GetIdentity().ToStr()] = { ut: ut, c: c }
    end for
    best = invalid
    clock = CreateObject("roTimespan")
    while pending.Count() > 0 and clock.TotalMilliseconds() < 12000
        msg = wait(250, port)
        if type(msg) = "roUrlEvent"
            if msg.GetInt() = 1
                key = msg.GetSourceIdentity().ToStr()
                entry = pending[key]
                if entry <> invalid
                    pending.Delete(key)
                    if msg.GetResponseCode() = 200
                        mc = container(msg.GetString())
                        mid = ""
                        if mc <> invalid then mid = str0(mc["machineIdentifier"])
                        if mid = s.id or s.id = ""
                            if best = invalid
                                best = entry.c
                            else if entry.c.rank < best.rank
                                best = entry.c
                            end if
                        end if
                    end if
                end if
            end if
        end if
        if best <> invalid
            if best.rank <= 1 then exit while
            if clock.TotalMilliseconds() > 3000 then exit while ' something works; don't wait on the rest
        end if
    end while
    for each key in pending
        pending[key].ut.AsyncCancel()
    end for
    if best = invalid then return { ok: false, error: "Can’t reach your Plex server. Is it on?" }
    return { ok: true, uri: best.uri, local: best.rank <= 2 }
end function

sub addCand(cands as Object, seen as Object, uri as String, rank as Integer)
    if seen.DoesExist(uri) then return
    seen[uri] = true
    cands.push({ uri: uri, rank: rank })
end sub

function sections(p as Object) as Object
    res = request("GET", p.uri + "/library/sections", plexHeaders(p, p.token), 20000)
    if res.code <> 200 then return failed(res, "Couldn’t read your Plex libraries")
    mc = container(res.body)
    if mc = invalid then return { ok: false, error: "Plex sent something odd" }
    out = []
    for each d in arr0(mc["Directory"])
        if str0(d["type"]) = "movie" then out.push(str0(d["key"]))
    end for
    return { ok: true, sections: out }
end function

' ---------------------------------------------------------------- the movies

function movies(p as Object) as Object
    out = []
    for each key in p.sections
        res = request("GET", p.uri + "/library/sections/" + key + "/all?type=1", plexHeaders(p, p.token), 60000)
        if res.code <> 200 then return failed(res, "Couldn’t read your movies from Plex")
        mc = container(res.body)
        if mc = invalid then return { ok: false, error: "Plex sent something odd" }
        for each x in arr0(mc["Metadata"])
            out.push(toMovie(x))
        end for
    end for
    ' A Plex collection with the holiday in its name (say "Halloween") decides which movies are which,
    ' when you have one (the words in the story are only for a holiday without one)
    hol = holidayCollections(p)
    for each mv in out
        if hol.xm <> invalid then mv.xm = hol.xm.DoesExist(mv.k)
        if hol.hw <> invalid then mv.hw = hol.hw.DoesExist(mv.k)
    end for
    return { ok: true, movies: out }
end function

function isRt(img as Dynamic) as Boolean
    return Left(str0(img), 14) = "rottentomatoes"
end function

function pct(v as Dynamic) as Integer
    return Int(num0(v) * 10 + 0.5)
end function

function tags(list as Dynamic, most as Integer) as Object
    out = []
    for each t in arr0(list)
        if out.Count() < most then out.push(str0(t["tag"]))
    end for
    return out
end function

' The same short fields as the web app: k id, t title, y year, d minutes, r rating, g genres,
' dr directors, c cast, w watched, a added, rt/ra Rotten Tomatoes critics/audience, s summary,
' tl tagline, th poster, bg backdrop, gu Plex's guid (plex://movie/… matches your watchlist), vo where you stopped (ms), dur length (ms), tr its trailer (Plex's
' main extra: a trailer file beside the movie, or one of Plex's online trailers), lg its title logo
function toMovie(x as Object) as Object
    rt = 0
    ra = 0
    ratings = []
    ' "rating" is a number and "Rating" a list; tell them apart by what they hold
    for each key in ["rating", "Rating"]
        v = x[key]
        if type(v) = "roArray"
            ratings = v
        else if v <> invalid
            if isRt(x["ratingImage"]) then rt = pct(v)
        end if
    end for
    if isRt(x["audienceRatingImage"]) then ra = pct(x["audienceRating"])
    for each r in ratings
        if isRt(r["image"])
            if str0(r["type"]) = "critic" and rt = 0 then rt = pct(r["value"])
            if str0(r["type"]) = "audience" and ra = 0 then ra = pct(r["value"])
        end if
    end for
    dur = num0(x["duration"])
    mins = 0
    if dur > 0 then mins = Int(dur / 60000 + 0.5)
    return {
        k: str0(x["ratingKey"])
        gu: str0(x["guid"])
        t: str0(x["title"])
        st: str0(x["titleSort"])
        y: Int(num0(x["year"]))
        d: mins
        r: str0(x["contentRating"])
        g: tags(x["Genre"], 20)
        dr: tags(x["Director"], 2)
        c: tags(x["Role"], 3)
        w: num0(x["viewCount"]) > 0
        a: Int(num0(x["addedAt"]))
        rt: rt
        ra: ra
        s: str0(x["summary"])
        tl: str0(x["tagline"])
        th: str0(x["thumb"])
        bg: str0(x["art"])
        vo: Int(num0(x["viewOffset"]))
        dur: Int(dur)
        tr: str0(x["primaryExtraKey"])
        lg: logoPath(x)
        xm: isChristmas(str0(x["title"]), str0(x["tagline"]) + " " + str0(x["summary"]))
        hw: isHalloween(str0(x["title"]) + " " + str0(x["tagline"]) + " " + str0(x["summary"]))
    }
end function

' The movie's real title logo, a see-through image newer Plex servers keep for each movie (as app.js):
' "" when the server lists the movie's images and there's no logo; when it doesn't list them, just try.
function logoPath(x as Object) as String
    images = x["Image"]
    if type(images) <> "roArray" then return "/library/metadata/" + str0(x["ratingKey"]) + "/clearLogo"
    for each im in images
        if str0(im["type"]) = "clearLogo" then return str0(im["url"])
    end for
    return ""
end function

' ---------------------------------------------------------------- playing

' What the file is, so the app can decide to play it as is or have Plex convert it
function details(p as Object) as Object
    res = request("GET", p.uri + "/library/metadata/" + p.key, plexHeaders(p, p.token), 20000)
    if res.code <> 200 then return failed(res, "Couldn’t read this movie from Plex")
    mc = container(res.body)
    if mc = invalid then return { ok: false, error: "Plex sent something odd" }
    list = arr0(mc["Metadata"])
    if list.Count() = 0 then return { ok: false, error: "Plex didn’t find this movie" }
    md = list[0]
    medias = arr0(md["Media"])
    if medias.Count() = 0 then return { ok: false, error: "This movie has no video file in Plex" }
    media = medias[0]
    parts = arr0(media["Part"])
    if parts.Count() = 0 then return { ok: false, error: "This movie has no video file in Plex" }
    part = parts[0]
    out = {
        ok: true
        key: p.key
        summary: str0(md["summary"])
        duration: Int(num0(md["duration"]))
        viewOffset: Int(num0(md["viewOffset"]))
        container: LCase(str0(part["container"]))
        partKey: str0(part["key"])
        partId: str0(part["id"])
        videoCodec: LCase(str0(media["videoCodec"]))
        audioCodec: LCase(str0(media["audioCodec"]))
        videoProfile: LCase(str0(media["videoProfile"]))
        audioIndex: 0
        subtitles: false
        audio: []
        subs: []
    }
    if out.container = "" then out.container = LCase(str0(media["container"]))
    n = -1
    for each st in arr0(part["Stream"])
        kind = Int(num0(st["streamType"]))
        if kind = 2
            n = n + 1
            if isTrue(st["selected"])
                out.audioCodec = LCase(str0(st["codec"]))
                out.audioIndex = n
            end if
            out.audio.push({ id: str0(st["id"]), name: streamName(st), sel: isTrue(st["selected"]) })
        else if kind = 3
            if isTrue(st["selected"]) then out.subtitles = true
            out.subs.push({ id: str0(st["id"]), name: streamName(st), sel: isTrue(st["selected"]) })
        end if
    end for
    return out
end function

' "English (AC3 5.1)", "English (SRT) · Commentary": the language and format, and the track's own
' title when it's a short name (not a release's file name)
function streamName(st as Object) as String
    name = ""
    for each key in ["displayTitle", "language"]
        if name = "" then name = str0(st[key])
    end for
    if name = "" then name = "Track " + str0(st["index"])
    t = str0(st["title"])
    if t <> "" and Len(t) <= 28 and Instr(1, t, ".") = 0 and Instr(1, LCase(name), LCase(t)) = 0
        name = name + " · " + t
    end if
    return name
end function

' Choose a sound track or subtitles for this movie in Plex (subtitle id 0 = none), the same choice
' Plex's own apps make; playing then follows it
function setStream(p as Object) as Object
    q = "allParts=1&" + p.which + "StreamID=" + p.id
    res = request("PUT", p.uri + "/library/parts/" + p.partId + "?" + q, plexHeaders(p, p.token), 15000)
    if res.code < 200 or res.code >= 300 then return failed(res, "Couldn’t change that in Plex")
    return { ok: true, which: p.which, id: p.id }
end function

' The trailer's video: Plex lists it in a few sizes, all MP4; take the sharpest
function trailer(p as Object) as Object
    res = request("GET", p.uri + p.key, plexHeaders(p, p.token), 20000)
    if res.code <> 200 then return failed(res, "Couldn’t get the trailer from Plex")
    mc = container(res.body)
    if mc = invalid then return { ok: false, error: "Plex sent something odd" }
    list = arr0(mc["Metadata"])
    if list.Count() = 0 then return { ok: false, error: "Plex has no trailer for this one" }
    best = invalid
    bestRate = -1
    for each media in arr0(list[0]["Media"])
        parts = arr0(media["Part"])
        if parts.Count() > 0
            rate = num0(media["bitrate"])
            if str0(parts[0]["key"]) <> "" and rate > bestRate
                best = { partKey: str0(parts[0]["key"]), container: LCase(str0(media["container"])) }
                bestRate = rate
            end if
        end if
    end for
    if best = invalid then return { ok: false, error: "Plex has no trailer for this one" }
    return { ok: true, key: p.key, partKey: best.partKey, container: best.container, duration: Int(num0(list[0]["duration"])) }
end function

' Fire-and-forget calls: playback reports, marking watched, ending a conversion
function ping(p as Object) as Object
    res = request("GET", p.url, plexHeaders(p, p.token), 10000)
    return { ok: res.code >= 200 and res.code < 300 }
end function

' ---------------------------------------------------------------- your watchlist
' It lives on Plex's Discover service, under your plex.tv account (the token from linking), not on your server.
' Returns the movies on it as Plex ids and as "title|year" (lower case, letters and digits only), like app.js.

function watchlist(p as Object) as Object
    ids = []
    titles = []
    nonWord = CreateObject("roRegex", "[^a-z0-9]", "")
    plexId = CreateObject("roRegex", "^plex://movie/([0-9a-f]+)", "i")
    size = 100
    start = 0
    while start < 5000
        url = "https://discover.provider.plex.tv/library/sections/watchlist/all?includeGuids=1"
        url = url + "&X-Plex-Container-Start=" + start.ToStr() + "&X-Plex-Container-Size=" + size.ToStr()
        res = request("GET", url, plexHeaders(p, p.token), 20000)
        if res.code <> 200 then return failed(res, "Couldn’t read your watchlist")
        mc = container(res.body)
        if mc = invalid then return { ok: false, error: "Plex sent something odd" }
        items = arr0(mc["Metadata"])
        for each x in items
            t = str0(x["type"])
            if t = "" or t = "movie"
                g = plexId.Match(str0(x["guid"]))
                if g.Count() > 1
                    ids.push(LCase(g[1]))
                else
                    k = str0(x["ratingKey"])
                    if k <> "" then ids.push(LCase(k))
                end if
                titles.push(nonWord.ReplaceAll(LCase(str0(x["title"])), "") + "|" + Int(num0(x["year"])).ToStr())
            end if
        end for
        total = num0(mc["totalSize"])
        if items.Count() < size or (total > 0 and start + size >= total) then exit while
        start = start + size
    end while
    return { ok: true, ids: ids, titles: titles }
end function

' ---------------------------------------------------------------- TV channels (the TV guide)
' A channel is a Plex collection named like "Ch 4 Seinfeld" (also "Channel 12 - Law & Order", "ch 1: Comedy Mix"),
' in any TV or movie library. It plays every episode of the shows in it (or the movies in it). Collections named
' any other way are left alone.

' "Ch 4 Seinfeld" -> { num: 4, name: "Seinfeld" }; a name that isn't a channel -> invalid
function tvChannelName(title as String) as Dynamic
    re = CreateObject("roRegex", "^\s*ch(?:annel)?\.?\s*(\d{1,4})\s*[-:|.]?\s*(.*)$", "i")
    mt = re.Match(title)
    if mt.Count() < 3 then return invalid
    name = mt[2].Trim()
    for each lead in ["–", "—", "·"] ' a dash or dot the pattern above can't take (they're not plain letters)
        if Left(name, Len(lead)) = lead then name = Mid(name, Len(lead) + 1).Trim()
    end for
    if name = "" then name = "Channel " + mt[1]
    return { num: mt[1].ToInt(), name: name }
end function

' One thing a channel can play, in short fields: k id, d length (whole seconds), s show ("" for a movie),
' t title, se/ep season and episode numbers, y year, th its picture (the episode's still, or the movie's backdrop),
' r rating. Anything under 30 seconds long is left out.
function tvProgram(x as Object) as Dynamic
    d = Int(num0(x["duration"]) / 1000)
    if d < 30 then return invalid
    if str0(x["type"]) = "movie"
        th = str0(x["art"])
        if th = "" then th = str0(x["thumb"])
        return { k: str0(x["ratingKey"]), d: d, s: "", t: str0(x["title"]), se: 0, ep: 0, y: Int(num0(x["year"])), th: th, r: str0(x["contentRating"]) }
    end if
    th = str0(x["thumb"])
    if th = "" then th = str0(x["grandparentArt"])
    return {
        k: str0(x["ratingKey"])
        d: d
        s: str0(x["grandparentTitle"])
        t: str0(x["title"])
        se: Int(num0(x["parentIndex"]))
        ep: Int(num0(x["index"]))
        y: Int(num0(x["year"]))
        th: th
        r: str0(x["contentRating"])
    }
end function

' A missing or truncated list must not replace a complete channel. Plex can omit an empty array.
function tvComplete(mc as Dynamic, field as String) as Boolean
    if mc = invalid then return false
    items = mc[field]
    if items = invalid then return str0(mc["size"]) = "0" and num0(mc["totalSize"]) = 0
    if type(items) <> "roArray" then return false
    return items.Count() >= num0(mc["size"]) and items.Count() >= num0(mc["totalSize"])
end function

' What's in a collection: each show's (or season's) episodes, and any episodes or movies in it directly
function tvCollection(p as Object, h as Object, key as String) as Object
    out = { eps: [], failed: 0 }
    res = request("GET", p.uri + "/library/collections/" + key + "/children", h, 30000)
    mc = invalid
    if res.code = 200 then mc = container(res.body)
    if not tvComplete(mc, "Metadata")
        out.failed = 1
        return out
    end if
    for each x in arr0(mc["Metadata"])
        t = str0(x["type"])
        if t = "show" or t = "season"
            path = "/allLeaves"
            if t = "season" then path = "/children"
            r2 = request("GET", p.uri + "/library/metadata/" + str0(x["ratingKey"]) + path, h, 60000)
            mc2 = invalid
            if r2.code = 200 then mc2 = container(r2.body)
            if not tvComplete(mc2, "Metadata")
                out.failed = out.failed + 1
            else
                for each e in arr0(mc2["Metadata"])
                    pr = tvProgram(e)
                    if pr <> invalid then out.eps.push(pr)
                end for
            end if
        else if t = "episode" or t = "movie"
            pr = tvProgram(x)
            if pr <> invalid then out.eps.push(pr)
        end if
    end for
    return out
end function

' Return complete channels and the keys the guide should keep from its previous read.
' oneShow: everything on it is the same show (the guide then names episodes, not the show, in its grid).
function tvChannels(p as Object) as Object
    h = plexHeaders(p, p.token)
    res = request("GET", p.uri + "/library/sections", h, 20000)
    if res.code <> 200 then return failed(res, "Couldn’t read your Plex libraries")
    mc = container(res.body)
    if not tvComplete(mc, "Directory") then return { ok: false, error: "Plex sent something odd" }
    found = []
    failedSections = {}
    failedChannels = {}
    failedParts = 0
    for each d in arr0(mc["Directory"])
        t = str0(d["type"])
        if t = "show" or t = "movie"
            section = str0(d["key"])
            r2 = request("GET", p.uri + "/library/sections/" + section + "/collections", h, 20000)
            mc2 = invalid
            if r2.code = 200 then mc2 = container(r2.body)
            if tvComplete(mc2, "Metadata")
                for each c in arr0(mc2["Metadata"])
                    nm = tvChannelName(str0(c["title"]))
                    if nm <> invalid then found.push({ key: str0(c["ratingKey"]), section: section, num: nm.num, name: nm.name })
                end for
            else
                failedSections[section] = true
                failedParts = failedParts + 1
            end if
        end if
    end for
    out = []
    for each ch in found
        got = tvCollection(p, h, ch.key)
        if got.failed > 0
            failedParts = failedParts + got.failed
            failedChannels[ch.key] = true
        else
            shows = {}
            for each e in got.eps
                shows[e.s] = true
            end for
            ch.oneShow = shows.Count() = 1 and not shows.DoesExist("")
            ch.eps = got.eps
            out.push(ch)
        end if
    end for
    return { ok: true, channels: out, failedParts: failedParts, failedSections: failedSections, failedChannels: failedChannels }
end function

' Plex has no Christmas genre, so spot them by the words in the title, tagline and summary
' (the same words as the web app)
function isChristmas(title as String, text as String) as Boolean
    if m.xmasRe = invalid
        m.xmasRe = CreateObject("roRegex", "christmas|xmas|santa claus|\bsanta\b|north pole|scrooge|grinch|krampus|nutcracker|polar express|\bnoel\b|yuletide|\bsleigh\b", "i")
    end if
    if title = "Elf" then return true
    return m.xmasRe.IsMatch(title + " " + text)
end function

' The same for Halloween movies
function isHalloween(text as String) as Boolean
    if m.hwRe = invalid then m.hwRe = CreateObject("roRegex", "halloween|trick[- ]or[- ]treat|jack[- ]o[’'-]?[- ]?lantern|all hallows|samhain|hocus pocus|great pumpkin|nightmare before christmas", "i")
    return m.hwRe.IsMatch(text)
end function

' The movies in your holiday collections, as { xm: ids or invalid, hw: ids or invalid } (invalid: no such
' collection, or Plex didn't answer)
function holidayCollections(p as Object) as Object
    out = { xm: invalid, hw: invalid }
    h = plexHeaders(p, p.token)
    xmRe = CreateObject("roRegex", "christmas|xmas", "i")
    hwRe = CreateObject("roRegex", "halloween", "i")
    for each key in p.sections
        res = request("GET", p.uri + "/library/sections/" + key + "/collections", h, 20000)
        mc = invalid
        if res.code = 200 then mc = container(res.body)
        if mc <> invalid
            for each c in arr0(mc["Metadata"])
                title = str0(c["title"])
                which = ""
                if hwRe.IsMatch(title)
                    which = "hw"
                else if xmRe.IsMatch(title)
                    which = "xm"
                end if
                if which <> ""
                    ' Plex filters by the collection's tag number (its index), not its id
                    tagId = str0(c["index"])
                    if tagId = "" then tagId = str0(c["ratingKey"])
                    r2 = request("GET", p.uri + "/library/sections/" + key + "/all?type=1&collection=" + tagId, h, 30000)
                    mc2 = invalid
                    if r2.code = 200 then mc2 = container(r2.body)
                    if mc2 <> invalid
                        if out[which] = invalid then out[which] = {}
                        for each x in arr0(mc2["Metadata"])
                            out[which][str0(x["ratingKey"])] = true
                        end for
                    end if
                end if
            end for
        end if
    end for
    return out
end function
