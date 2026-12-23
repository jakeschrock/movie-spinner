' Helpers shared by every Flick Pick component.

' The app's colors (the web app's blue-screen OSD look)
function rrColors() as Object
    return {
        bg: "0x1A2BB4FF"
        card: "0x2234C2FF"
        white: "0xFFFFFFFF"
        muted: "0xC9D0FFFF"
        accent: "0xFFE14DFF"
        gold: "0xFFB347FF"
        shadow: "0x0A1260FF"
        vfd: "0x5CFFD0FF"
        vfdDim: "0x5CFFD059"
    }
end function

' Fonts bundled in the app (see roku/tools/build_assets.py):
'   vt = the VCR pixel font (VT323 plus the VCR symbols), osd = VHS/VCR OSD (the "FLICK PICK" title),
'   spine = Anton (printed titles),
'   text / bold / italic / black = Lato, for the box's printing and the tape label.
function rrFont(kind as String, size as Integer) as Object
    files = {
        vt: "RR-VCR.ttf"
        osd: "RR-OSD.ttf"
        spine: "RR-Spine.ttf"
        text: "RR-Text.ttf"
        bold: "RR-Text-Bold.ttf"
        italic: "RR-Text-Italic.ttf"
        black: "RR-Text-Black.ttf"
    }
    file = files[kind]
    if file = invalid then file = "RR-VCR.ttf"
    f = CreateObject("roSGNode", "Font")
    f.uri = "pkg:/fonts/" + file
    f.size = size
    return f
end function

' Where the letters sit in a line of each font, as parts of the font size (from the font files;
' Roku puts the baseline at the font's ascent): line = height of a line, capMid = middle of the
' capital letters from the top of the line, capH = capital height, space = width of a space.
function rrFontMetrics(kind as String) as Object
    if kind = "vt" then return { line: 1.0, capMid: 0.52, capH: 0.56, space: 0.4 }
    if kind = "osd" then return { line: 2.8125, capMid: 0.875, capH: 0.875, space: 0.75 }
    if kind = "spine" then return { line: 1.505, capMid: 0.747, capH: 0.859, space: 0.234 }
    return { line: 1.2, capMid: 0.627, capH: 0.72, space: 0.25 }
end function

' One of this TV's pixels, in the app's 1920 x 1080 measure: some TVs draw apps at 1280 x 720, where a
' line thinner than 1.5, or an edge between two pixels, comes out broken or doubled
function rrPixel() as Float
    if CreateObject("roDeviceInfo").GetDisplaySize().h <= 720 then return 1.5
    return 1.0
end function

' The nearest whole pixel
function rrSnap(v as Float, px as Float) as Float
    return Int(v / px + 0.5) * px
end function

' A rectangle on whole pixels, never thinner than one
function rrCrisp(parent as Object, px as Float, color as String, x as Float, y as Float, w as Float, h as Float) as Object
    x0 = rrSnap(x, px)
    y0 = rrSnap(y, px)
    w = rrSnap(x + w, px) - x0
    h = rrSnap(y + h, px) - y0
    if w < px then w = px
    if h < px then h = px
    return rrRect(parent, color, x0, y0, w, h)
end function

' How far below the top of its label a line's capital letters start
function rrCapTop(kind as String, size as Integer) as Float
    fm = rrFontMetrics(kind)
    return size * (fm.capMid - fm.capH / 2)
end function

sub rrSetFont(label as Object, kind as String, size as Integer)
    label.font = rrFont(kind, size)
end sub

function rrRect(parent as Object, color as String, x as Float, y as Float, w as Float, h as Float) as Object
    r = parent.createChild("Rectangle")
    r.color = color
    r.translation = [x, y]
    r.width = w
    r.height = h
    return r
end function

' A rectangle outline (four thin bars), in its own group
function rrFrame(parent as Object, color as String, x as Float, y as Float, w as Float, h as Float, t as Float) as Object
    g = parent.createChild("Group")
    g.translation = [x, y]
    rrRect(g, color, 0, 0, w, t)
    rrRect(g, color, 0, h - t, w, t)
    rrRect(g, color, 0, 0, t, h)
    rrRect(g, color, w - t, 0, t, h)
    return g
end function

' True only for a real true (Plex leaves some flags out, and comparing nothing to true is an error)
function rrIsTrue(v as Dynamic) as Boolean
    t = type(v)
    if t = "Boolean" or t = "roBoolean" then return v
    return false
end function

' "1h 52m", "58m"
function rrRuntime(mins as Integer) as String
    if mins <= 0 then return ""
    if mins < 60 then return mins.ToStr() + "m"
    return (mins \ 60).ToStr() + "h " + Right("0" + (mins mod 60).ToStr(), 2) + "m"
end function

' "1:02:33" from milliseconds
function rrTimecode(ms as Dynamic) as String
    s = Int(ms / 1000)
    h = s \ 3600
    mi = (s mod 3600) \ 60
    sec = s mod 60
    out = Right("0" + mi.ToStr(), 2) + ":" + Right("0" + sec.ToStr(), 2)
    if h > 0 then out = h.ToStr() + ":" + out
    return out
end function

function rrClock(withAmPm as Boolean) as String
    return rrClockIn(0, withAmPm)
end function

' The time on the clock this many seconds from now: "9:02 PM"
function rrClockIn(secs as Integer, withAmPm as Boolean) as String
    d = CreateObject("roDateTime")
    if secs <> 0 then d.FromSeconds(d.AsSeconds() + secs)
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

' Percent-encodes text for a web address (as UTF-8)
function rrEscape(s as String) as String
    ba = CreateObject("roByteArray")
    ba.FromAsciiString(s)
    safe = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~"
    hexDigits = "0123456789ABCDEF"
    out = ""
    for i = 0 to ba.Count() - 1
        b = ba[i]
        if b < 128 and Instr(1, safe, Chr(b)) > 0
            out = out + Chr(b)
        else
            out = out + "%" + Mid(hexDigits, (b \ 16) + 1, 1) + Mid(hexDigits, (b mod 16) + 1, 1)
        end if
    end for
    return out
end function

function rrHex2(n as Integer) as String
    hexDigits = "0123456789ABCDEF"
    if n < 0 then n = 0
    if n > 255 then n = 255
    return Mid(hexDigits, (n \ 16) + 1, 1) + Mid(hexDigits, (n mod 16) + 1, 1)
end function

' "#1d2c63" -> "0x1D2C63FF"
function rrColor(hexColor as String) as String
    return "0x" + UCase(Mid(hexColor, 2, 6)) + "FF"
end function

function rrJoin(parts as Object, sep as String) as String
    out = ""
    for each p in parts
        if p <> invalid
            if p <> ""
                if out <> "" then out = out + sep
                out = out + p
            end if
        end if
    end for
    return out
end function

' The web app's hash of a movie's id (32-bit), so its sleeve colors match the phone (VhsBox, Vault)
function rrKeyHash(k as String) as Dynamic
    h = 7&
    for i = 1 to Len(k)
        h = (h * 31& + Asc(Mid(k, i, 1))) mod 4294967296&
    end for
    return h
end function

' Match sleeveStyle in app.js. Long integers keep the second product exact.
function rrSleeveStyle(h as Dynamic) as Integer
    seed = ((rrLongMod(h, 65521) + 1) * 7919&) mod 65537&
    roll = rrLongMod((seed * (seed + 47&)) mod 65537&, 100)
    if roll < 45 then return 0
    if roll < 68 then return 1
    if roll < 80 then return 4
    if roll < 90 then return 2
    if roll < 95 then return 6
    if roll < 97 then return 5
    if roll < 99 then return 3
    return 7
end function

function rrLongMod(h as Dynamic, n as Integer) as Integer
    return (h mod n).ToStr().ToInt()
end function

function rrWearStrength(style as Integer) as Float
    strengths = [0.16, 0.34, 0.45, 0.56, 0.38, 0.58, 0.50, 0.68]
    return strengths[style]
end function

' Same print run and store markings as the phone, including for sequential Plex ids.
function rrPrintRoll(h as Dynamic, factor as Integer) as Integer
    seed = ((rrLongMod(h, 65521) + 1) * factor) mod 65537&
    return rrLongMod((seed * (seed + 47&)) mod 65537&, 100)
end function

function rrEdition(h as Dynamic) as String
    roll = rrPrintRoll(h, 3571)
    if roll < 40 then return "classic"
    if roll < 70 then return "cinema"
    if roll < 90 then return "early"
    return "collector"
end function

function rrSticker(h as Dynamic, fresh as Boolean, staff as Boolean) as String
    if fresh then return "new"
    if staff then return "staff"
    roll = rrPrintRoll(h, 11003)
    if roll < 8 then return "dot"
    if roll < 13 then return "barcode"
    if roll < 16 then return "number"
    if roll < 18 then return "residue"
    if roll < 20 then return "repair"
    return ""
end function
