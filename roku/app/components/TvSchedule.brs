' What's on each TV channel at any moment, worked out from the clock alone: every TV shows the same thing,
' and nothing is kept on a server.
' A channel plays its episodes in a shuffled order, then shuffles them again and goes round once more (each
' round is a "cycle"). A cycle's order comes from the channel's name and the cycle's number, so it is the same
' everywhere. Adding or removing an episode changes the channel's length, and so its whole schedule.
' A channel here is { name, eps: [{ k, d (seconds), … }], total (seconds), cycles: {} } (tvPrepare fills in the last two).

' When every channel's first cycle began: 2026-01-01 00:00 UTC
function tvEpoch() as Integer
    return 17672256 * 100 ' (as a product it's a whole number to every BrightScript, never a decimal)
end function

function tvNow() as Integer
    return CreateObject("roDateTime").AsSeconds()
end function

sub tvPrepare(ch as Object)
    total = 0
    for each e in ch.eps
        total = total + e.d
    end for
    ch.total = total
    ch.cycles = {}
end sub

' A channel's order for one cycle: positions into eps, and when each starts (seconds into the cycle; one more
' at the end, the cycle's length). The last two cycles asked for are kept.
function tvCycle(ch as Object, cyc as Integer) as Object
    id = cyc.ToStr()
    if ch.cycles.DoesExist(id) then return ch.cycles[id]
    n = ch.eps.Count()
    order = CreateObject("roArray", n, false)
    for i = 0 to n - 1
        order.push(i)
    end for
    ' Fisher-Yates with Park-Miller random numbers, seeded by the name and the cycle
    x = (rrKeyHash(LCase(ch.name)) + cyc * 7919&) mod 2147483646& + 1&
    for i = n - 1 to 1 step -1
        x = (x * 48271&) mod 2147483647&
        j = rrLongMod(x, i + 1)
        t = order[i]
        order[i] = order[j]
        order[j] = t
    end for
    starts = CreateObject("roArray", n + 1, false)
    acc = 0
    for i = 0 to n - 1
        starts.push(acc)
        acc = acc + ch.eps[order[i]].d
    end for
    starts.push(acc)
    if ch.cycles.Count() >= 2 then ch.cycles = {}
    c = { order: order, starts: starts }
    ch.cycles[id] = c
    return c
end function

' What's on at a moment (seconds, as roDateTime's AsSeconds): { ep, start, stop } in the same seconds,
' or invalid when the channel has nothing to play
function tvProgramAt(ch as Object, t as Integer) as Dynamic
    if ch.total <= 0 then return invalid
    rel = t - tvEpoch()
    cyc = rel \ ch.total
    if rel < 0 and cyc * ch.total > rel then cyc = cyc - 1
    off = rel - cyc * ch.total
    c = tvCycle(ch, cyc)
    lo = 0
    hi = ch.eps.Count() - 1
    while lo < hi
        mid = (lo + hi + 1) \ 2
        if c.starts[mid] <= off then lo = mid else hi = mid - 1
    end while
    base = tvEpoch() + cyc * ch.total
    return { ep: ch.eps[c.order[lo]], start: base + c.starts[lo], stop: base + c.starts[lo + 1] }
end function

' Everything on between two moments, in order (the first may have started before, the last may end after)
function tvProgramsBetween(ch as Object, fromT as Integer, toT as Integer) as Object
    out = []
    t = fromT
    while t < toT and out.Count() < 200
        p = tvProgramAt(ch, t)
        if p = invalid then exit while
        out.push(p)
        t = p.stop
    end while
    return out
end function

' The clock time of a moment: "7:30 PM" (or "7:30")
function tvClock(secs as Integer, withAmPm as Boolean) as String
    d = CreateObject("roDateTime")
    d.FromSeconds(secs)
    d.ToLocalTime()
    h = d.GetHours()
    hh = h mod 12
    if hh = 0 then hh = 12
    s = hh.ToStr() + ":" + Right("0" + d.GetMinutes().ToStr(), 2)
    if withAmPm
        if h < 12 then s = s + " AM" else s = s + " PM"
    end if
    return s
end function

' "7:30–7:52 PM" (the AM/PM once, unless it changes in between)
function tvSpan(a as Integer, b as Integer) as String
    ta = tvClock(a, true)
    tb = tvClock(b, true)
    if Right(ta, 2) = Right(tb, 2) then ta = tvClock(a, false)
    return ta + "–" + tb
end function

' The start of the half hour a moment is in, on the local clock (time zones are whole or half hours)
function tvHalfHour(t as Integer) as Integer
    d = CreateObject("roDateTime")
    d.FromSeconds(t)
    d.ToLocalTime()
    into = (d.GetMinutes() mod 30) * 60 + d.GetSeconds()
    return t - into
end function

' "TUE DEC 15"
function tvDay(t as Integer) as String
    d = CreateObject("roDateTime")
    d.FromSeconds(t)
    d.ToLocalTime()
    months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
    return UCase(Left(d.GetWeekday(), 3)) + " " + months[d.GetMonth() - 1] + " " + d.GetDayOfMonth().ToStr()
end function

' The line under a program's title: "S4 · E9 · THE OPERA", or a movie's year and rating
function tvEpisodeLine(e as Object) as String
    parts = []
    if e.s <> ""
        if e.se > 0 then parts.push("S" + e.se.ToStr())
        if e.ep > 0 then parts.push("E" + e.ep.ToStr())
        if e.t <> "" then parts.push(UCase(e.t))
    else
        if e.y > 0 then parts.push(e.y.ToStr())
        if e.r <> "" then parts.push(UCase(e.r))
        parts.push("MOVIE")
    end if
    return rrJoin(parts, " · ")
end function

' A program's big title: the show's name, or the movie's
function tvTitle(e as Object) as String
    if e.s <> "" then return e.s
    return e.t
end function
