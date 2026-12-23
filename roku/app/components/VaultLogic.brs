' The Vault's shelves, filters and sorting: plain functions with no screen in them, so they can be tested on
' the Mac (tools/regression.test.cjs). Vault.brs draws what they return.

' Each movie goes on its best-fitting shelf: its main (first) genre, unless that genre is too rare to fill
' a shelf (under 3 tapes); then its next genre that has a real shelf. Anything left is "Other".
' Biggest shelves first, Other last; A–Z along each, ignoring a leading The, A or An.
' This is worked out once from the whole library, so filtering never moves a tape to another shelf.
' Returns [{ name, list: [{ mv, sk }] }]
function vaultShelves(movies as Object) as Object
    main = {}
    main.SetModeCaseSensitive()
    for each mv in movies
        if mv.g.Count() > 0
            g = mv.g[0]
            if main.DoesExist(g) then main[g] = main[g] + 1 else main[g] = 1
        end if
    end for
    byName = {}
    byName.SetModeCaseSensitive()
    names = []
    for each mv in movies
        shelf = "Other"
        for each g in mv.g
            if main.DoesExist(g)
                if main[g] >= 3
                    shelf = g
                    exit for
                end if
            end if
        end for
        if not byName.DoesExist(shelf)
            byName[shelf] = []
            names.push(shelf)
        end if
        ' the movie's key settles ties (Chr(1) sorts before anything in a title)
        byName[shelf].push({ mv: mv, sk: vaultSortTitle(mv) + Chr(1) + mv.k })
    end for
    order = []
    for each name in names
        other = "0"
        if name = "Other" then other = "1"
        order.push({ name: name, sk: other + (1000000 - byName[name].Count()).ToStr() + LCase(name) })
    end for
    order.SortBy("sk", "i")
    out = []
    for each o in order
        list = byName[o.name]
        list.SortBy("sk", "i")
        out.push({ name: o.name, list: list })
    end for
    return out
end function

function vaultSortTitle(mv as Object) as String
    t = mv.st
    if t = invalid or t = "" then t = mv.t
    t = LCase(t)
    for each lead in ["the ", "a ", "an "]
        if Left(t, Len(lead)) = lead then return Mid(t, Len(lead) + 1)
    end for
    return t
end function

' ---------------------------------------------------------------- filters

' show: all, unseen, seen, watchlist. shelf: "" is all of them. runtime: most minutes, 0 is any.
' decade: 1990 and so on, 0 is any. sort: title, short, added. view: shelves, wall.
function vaultDefaults(view as String) as Object
    return { show: "all", shelf: "", runtime: 0, decade: 0, sort: "title", view: view }
end function

function vaultCopy(f as Object) as Object
    return { show: f.show, shelf: f.shelf, runtime: f.runtime, decade: f.decade, sort: f.sort, view: f.view }
end function

function vaultFiltered(f as Object) as Boolean
    return f.show <> "all" or f.shelf <> "" or f.runtime > 0 or f.decade > 0
end function

' True when both would put the same tapes on the shelves in the same order
function vaultSameTapes(a as Object, b as Object) as Boolean
    return a.show = b.show and a.shelf = b.shelf and a.runtime = b.runtime and a.decade = b.decade and a.sort = b.sort
end function

function vaultDecadeOf(mv as Object) as Integer
    if mv.y <= 0 then return 0
    return (mv.y \ 10) * 10
end function

' The decades the library has, newest first
function vaultDecades(movies as Object) as Object
    seen = {}
    list = []
    for each mv in movies
        d = vaultDecadeOf(mv)
        if d > 0
            if not seen.DoesExist(d.ToStr())
                seen[d.ToStr()] = true
                list.push({ d: d })
            end if
        end if
    end for
    list.SortBy("d", "r")
    out = []
    for each it in list
        out.push(it.d)
    end for
    return out
end function

' A choice the library no longer has goes back to all of them
sub vaultFixFilters(f as Object, full as Object, decades as Object)
    if f.shelf <> ""
        found = false
        for each sh in full
            if sh.name = f.shelf then found = true
        end for
        if not found then f.shelf = ""
    end if
    if f.decade > 0
        found = false
        for each d in decades
            if d = f.decade then found = true
        end for
        if not found then f.decade = 0
    end if
end sub

' Whether a tape gets through (its shelf is checked in vaultApply). A movie with no known runtime or year
' fails those filters.
function vaultMatches(mv as Object, f as Object) as Boolean
    if f.show = "unseen" and mv.w then return false
    if f.show = "seen" and not mv.w then return false
    if f.show = "watchlist" and not mv.staff then return false
    if f.runtime > 0
        if mv.d <= 0 or mv.d > f.runtime then return false
    end if
    if f.decade > 0
        if vaultDecadeOf(mv) <> f.decade then return false
    end if
    return true
end function

' What's left on the shelves: { shelves: [{ name, list: [movies] }], count, shortest }.
' Sorted along each shelf; shelves with nothing left are dropped. shortest: 0 when no runtime is known.
function vaultApply(full as Object, f as Object) as Object
    shelves = []
    count = 0
    shortest = 0
    for each sh in full
        if f.shelf = "" or f.shelf = sh.name
            kept = []
            for each it in sh.list
                mv = it.mv
                if vaultMatches(mv, f)
                    if f.sort = "title"
                        kept.push(it)
                    else
                        kept.push({ mv: mv, sk: vaultSortKey(it, f.sort) })
                    end if
                    if mv.d > 0
                        if shortest = 0 or mv.d < shortest then shortest = mv.d
                    end if
                end if
            end for
            if kept.Count() > 0
                if f.sort <> "title" then kept.SortBy("sk", "i")
                list = []
                for each it in kept
                    list.push(it.mv)
                end for
                count = count + list.Count()
                shelves.push({ name: sh.name, list: list })
            end if
        end if
    end for
    return { shelves: shelves, count: count, shortest: shortest }
end function

' Shortest first with unknown runtimes last, or newest arrivals first; then by title
function vaultSortKey(it as Object, sort as String) as String
    n = 0
    if sort = "short"
        n = it.mv.d
        if n <= 0 then n = 2147483647
    else if sort = "added"
        n = 2147483647 - it.mv.a
    end if
    return Right("0000000000" + n.ToStr(), 10) + it.sk
end function

' The first few tapes in shelf order, for Finder's preview
function vaultFirst(shelves as Object, most as Integer) as Object
    out = []
    for each sh in shelves
        for each mv in sh.list
            if out.Count() >= most then return out
            out.push(mv)
        end for
    end for
    return out
end function

' Where a movie is: [shelf, index], or invalid
function vaultFind(shelves as Object, k as String) as Dynamic
    if k = "" then return invalid
    for s = 0 to shelves.Count() - 1
        list = shelves[s].list
        for i = 0 to list.Count() - 1
            if list[i].k = k then return [s, i]
        end for
    end for
    return invalid
end function

' ---------------------------------------------------------------- Finder's rows

function vaultRows() as Object
    return [
        { id: "show", label: "Show" }, { id: "shelf", label: "Shelf" }, { id: "runtime", label: "Runtime" }
        { id: "decade", label: "Decade" }, { id: "sort", label: "Sort by" }, { id: "view", label: "View" }
    ]
end function

' A row's choices, in order: [{ v, label }]
function vaultChoices(id as String, full as Object, decades as Object) as Object
    if id = "show" then return [{ v: "all", label: "All" }, { v: "unseen", label: "Unseen" }, { v: "seen", label: "Seen" }, { v: "watchlist", label: "Watchlist" }]
    if id = "runtime" then return [{ v: 0, label: "Any" }, { v: 90, label: "90 minutes or less" }, { v: 120, label: "2 hours or less" }, { v: 150, label: "2½ hours or less" }]
    if id = "sort" then return [{ v: "title", label: "Title A–Z" }, { v: "short", label: "Shortest" }, { v: "added", label: "Recently added" }]
    if id = "view" then return [{ v: "shelves", label: "Shelves" }, { v: "wall", label: "Cover wall" }]
    out = []
    if id = "shelf"
        out.push({ v: "", label: "All" })
        for each sh in full
            out.push({ v: sh.name, label: sh.name })
        end for
    else if id = "decade"
        out.push({ v: 0, label: "Any" })
        for each d in decades
            out.push({ v: d, label: d.ToStr() + "s" })
        end for
    end if
    return out
end function

function vaultChoiceIndex(choices as Object, value as Dynamic) as Integer
    for i = 0 to choices.Count() - 1
        if choices[i].v = value then return i
    end for
    return 0
end function

' Left and right go round a row's choices
sub vaultCycle(f as Object, id as String, dir as Integer, full as Object, decades as Object)
    choices = vaultChoices(id, full, decades)
    n = choices.Count()
    i = (vaultChoiceIndex(choices, f[id]) + dir + n) mod n
    f[id] = choices[i].v
end sub

' A long title on two lines, split between words where the longer line is shortest
function twoLines(text as String) as Object
    words = text.Split(" ")
    best = [text]
    shortest = Len(text)
    for cut = 1 to words.Count() - 1
        first = ""
        second = ""
        for i = 0 to words.Count() - 1
            if i < cut then first = first + " " + words[i] else second = second + " " + words[i]
        end for
        longest = Len(first) - 1
        if Len(second) - 1 > longest then longest = Len(second) - 1
        if longest < shortest
            shortest = longest
            best = [Mid(first, 2), Mid(second, 2)]
        end if
    end for
    return best
end function

' ---------------------------------------------------------------- where things sit

function VAULT_SLOTS() as Integer ' spines showing on a shelf
    return 21
end function

' The first spine showing: the focused one stays in the tenth slot, except near either end of the shelf
function vaultFirstSlot(focus as Integer, n as Integer) as Integer
    first = focus - 9
    if first > n - VAULT_SLOTS() then first = n - VAULT_SLOTS()
    if first < 0 then first = 0
    return first
end function
