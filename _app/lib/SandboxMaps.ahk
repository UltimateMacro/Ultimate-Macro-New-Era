#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\GameInput.ahk

; Loads a map in the Sandbox mode of the game: opens the "Admin GUI" (C key), searches the map by its name, reads the box that
; the game shows over each thumbnail, clicks the one whose name was read and confirmed, waits for the scenery to change and
; closes the panel. Two parts: pure functions over OCR lines [{ text, x, y, w, h }] in client coordinates, and the driver
; SandboxMapsGo. Every input goes through lib\GameInput.ahk (focus guard).
;
; What the thumbnails are called is only known by hovering them, so nothing is clicked on faith:
;   - a name is the map asked for only when it is close enough to it AND closer to it than to any other map of the catalog
;   - a name that OCR may have cut ("Crossroads" out of "Retro Crossroads", it happens) counts only when it is centered over the
;     word "Map" of the box, as the whole name is
;   - a click is sent only inside the search box, a group header or a thumbnail (SandboxMapsClickOk), never near the Global
;     tools on the right (Restart Game, Clear Towers...)
;
; The default reader needs the class OCR of the macro's lib\OCR.ahk. This file does not include it: the host does.

; Ends the run with a code (see SandboxMapsGo).
class SandboxMapsStop extends Error {
    __New(code, message) {
        super.__New(message)
        this.code := code
    }
}

; Replaceable by tests, like the pieces of GameInput: screen text, scenery colors, waits, clock, client rectangle, CoordMode.
class SandboxMaps {
    static ReadLines := SandboxMapsDefaultReadLines      ; (region or 0, factor) => lines; region { x, y, w, h } of the client
    static Sample := SandboxMapsDefaultSample            ; ([{ x, y }]) => [0xRRGGBB]
    static Delay := SandboxMapsDefaultDelay
    static Clock := SandboxMapsDefaultClock
    static ClientRect := SandboxMapsDefaultClientRect
    static MouseMode := SandboxMapsDefaultMouseMode
    static Running := false

    static Reset() {
        SandboxMaps.ReadLines := SandboxMapsDefaultReadLines
        SandboxMaps.Sample := SandboxMapsDefaultSample
        SandboxMaps.Delay := SandboxMapsDefaultDelay
        SandboxMaps.Clock := SandboxMapsDefaultClock
        SandboxMaps.ClientRect := SandboxMapsDefaultClientRect
        SandboxMaps.MouseMode := SandboxMapsDefaultMouseMode
        SandboxMaps.Running := false
    }
}

SandboxMapsDefaultDelay(ms) {
    Sleep(ms)
}

SandboxMapsDefaultClock() {
    return A_TickCount
}

SandboxMapsDefaultMouseMode() {
    return A_CoordModeMouse
}

; [x, y, w, h] of the Roblox client on the screen.
SandboxMapsDefaultClientRect() {
    rect := RobloxCaptureRect()
    if (rect = "")
        throw GameFocusError("roblox_closed", "The Roblox window was closed or minimized; nothing was read.")
    parts := StrSplit(rect, "|")
    return [Integer(parts[1]), Integer(parts[2]), Integer(parts[3]), Integer(parts[4])]
}

; OCR factor of a full read: 1 at 1920 wide, 3 at 1280. The small text of a small client is lost with less.
SandboxMapsReadFactor(clientW, clientH, maxSide) {
    factor := clientW < 1700 ? Min(3, 3840 / clientW) : 1
    return Min(factor, maxSide / Max(clientW, clientH))
}

; The class is looked up by name so that this file loads without lib\OCR.ahk.
SandboxMapsDefaultReadLines(region, factor) {
    rect := SandboxMaps.ClientRect.Call()
    name := "OCR"
    engine := %name%
    if !IsObject(region) {
        region := { x: 0, y: 0, w: rect[3], h: rect[4] }
        factor := SandboxMapsReadFactor(rect[3], rect[4], engine.MaxImageDimension)
    }
    left := rect[1]
    top := rect[2]
    result := engine.FromRect(left + region.x, top + region.y, region.w, region.h, { lang: "en-US", scale: factor, grayscale: true })
    lines := []
    for line in result.Lines {
        if line.Words.Length
            lines.Push({ text: line.Text, x: line.x - left, y: line.y - top, w: line.w, h: line.h })
    }
    return lines
}

SandboxMapsDefaultSample(points) {
    static token := Gdip_Startup()
    rect := SandboxMaps.ClientRect.Call()
    bitmap := Gdip_BitmapFromScreen(rect[1] "|" rect[2] "|" rect[3] "|" rect[4])
    if (bitmap <= 0)
        throw Error("The Roblox window could not be captured.")
    colors := []
    for point in points
        colors.Push(Gdip_GetPixel(bitmap, point.x, point.y) & 0xFFFFFF)
    Gdip_DisposeImage(bitmap)
    return colors
}

; --- names ---

; Only letters and digits, lower case, with the two pairs that OCR joins written one way.
SandboxMapsKey(text) {
    static known := Map()
    if known.Has(text)
        return known[text]
    ; the same labels are compared with every line of every read
    if (known.Count > 2000)
        known.Clear()
    key := RegExReplace(StrLower(text), "[^a-z0-9]+")
    return known[text] := StrReplace(StrReplace(key, "rn", "m"), "vv", "w")
}

; Letters that the OCR of the game font swaps ("CreenScreen", "Fatting"): a swap costs less than a different letter.
SandboxMapsLookAlike(a, b) {
    static families := ["cg", "o0q", "il1jt", "s5", "b8", "z2", "uv"]
    for family in families {
        if (InStr(family, a, true) && InStr(family, b, true))
            return true
    }
    return false
}

; Edit distance between two keys. Over `limit` it stops and returns something bigger than the limit.
SandboxMapsDistance(a, b, limit := 99) {
    if (a == b)
        return 0
    lengthB := StrLen(b)
    if (Abs(StrLen(a) - lengthB) > limit)
        return limit + 1
    letters := StrSplit(b)
    previous := []
    loop lengthB + 1
        previous.Push(A_Index - 1)
    loop parse a {
        letter := A_LoopField
        row := [A_Index]
        lowest := A_Index
        for j, other in letters {
            swap := letter == other ? 0 : (SandboxMapsLookAlike(letter, other) ? 0.3 : 1)
            cell := Min(previous[j] + swap, previous[j + 1] + 1, row[j] + 1)
            row.Push(cell)
            if (cell < lowest)
                lowest := cell
        }
        if (lowest > limit)
            return limit + 1
        previous := row
    }
    return previous[lengthB + 1]
}

SandboxMapsIs(text, wanted, slack := 1) {
    return SandboxMapsDistance(SandboxMapsKey(text), SandboxMapsKey(wanted), slack) <= slack
}

SandboxMapsIsOne(text, list) {
    for wanted in list {
        if SandboxMapsIs(text, wanted)
            return true
    }
    return false
}

; true when some piece of the text looks like `wanted`.
SandboxMapsHas(text, wanted, slack := 1) {
    key := SandboxMapsKey(text)
    needle := SandboxMapsKey(wanted)
    size := StrLen(needle)
    loop Max(1, StrLen(key) - size + 1) {
        if (SandboxMapsDistance(SubStr(key, A_Index, size), needle, slack) <= slack)
            return true
    }
    return false
}

; [{ name, aliases }] of data\maps.ini.
SandboxMapsLoadCatalog(path := "") {
    if (path = "") {
        SplitPath(A_LineFile, , &dir)
        path := dir "\..\data\maps.ini"
    }
    catalog := []
    if !FileExist(path)
        return catalog
    for section in StrSplit(IniRead(path), "`n", "`r") {
        name := Trim(IniRead(path, section, "display", section))
        catalog.Push({ name: name, aliases: StrSplit(IniRead(path, section, "aliases", name), "|") })
    }
    return catalog
}

; The catalog as [{ name, keys }]. It takes names or objects with name and, if there are any, aliases.
SandboxMapsIndex(catalog) {
    index := []
    for item in catalog {
        name := IsObject(item) ? item.name : item
        texts := [name]
        if (IsObject(item) && item.HasOwnProp("aliases"))
            texts.Push(item.aliases*)
        keys := []
        seen := Map()
        for text in texts {
            key := SandboxMapsKey(text)
            if (key = "" || seen.Has(key))
                continue
            seen[key] := true
            keys.Push(key)
        }
        index.Push({ name: name, keys: keys })
    }
    return index
}

; The entry of a map by its name or an alias, or 0.
SandboxMapsFind(name, index) {
    wanted := SandboxMapsKey(name)
    for entry in index {
        for key in entry.keys {
            if (key == wanted)
                return entry
        }
    }
    return 0
}

; true when the name read is that map: at most one edit in five letters away from it, and at least one whole edit closer to it
; than to any other map.
SandboxMapsMatch(read, entry, index) {
    key := SandboxMapsKey(read)
    if (key = "")
        return false
    best := 99
    for wanted in entry.keys {
        ; the OCR drops and swaps letters, it does not add whole ones: a longer name ("Sacred Mountains II" for "Sacred Mountains") is another map
        if (StrLen(key) > StrLen(wanted))
            continue
        allowed := StrLen(wanted) * 0.2
        distance := SandboxMapsDistance(key, wanted, allowed)
        if (distance <= allowed && distance < best)
            best := distance
    }
    if (best = 99)
        return false
    for other in index {
        if (other == entry)
            continue
        for rival in other.keys {
            if (SandboxMapsDistance(key, rival, best + 1) < best + 1)
                return false
        }
    }
    return true
}

; The other maps that have this one's name inside their own ("Retro Crossroads", "Badlands II"): a cut name would pass for them.
SandboxMapsLongers(entry, index) {
    found := []
    for other in index {
        if (!(other == entry) && SandboxMapsHolds(other, entry))
            found.Push(other)
    }
    return found
}

SandboxMapsHolds(other, entry) {
    for rival in other.keys {
        for key in entry.keys {
            if InStr(rival, key)
                return true
        }
    }
    return false
}

SandboxMapsHasLonger(entry, index) {
    return SandboxMapsLongers(entry, index).Length > 0
}

; true when every longer map was read firmly on a thumbnail other than `cell`: each map is once in the results, so that thumbnail
; cannot be a longer map with something cut off.
SandboxMapsRuledOut(job, cell) {
    for other in SandboxMapsLongers(job.entry, job.index) {
        if (!job.longs.Has(other.name) || job.longs[other.name] = cell)
            return false
    }
    return true
}

SandboxMapsCellKey(headerY, cell) {
    return headerY ":" cell.row ":" cell.col
}

; --- the panel ---

SandboxMapsTabs() {
    return ["Towers", "Enemies", "Units", "Consumables", "Maps", "Gamemodes", "Modifiers"]
}

SandboxMapsGroups() {
    return ["Easy", "Normal", "Hard", "Insane", "Special"]
}

; The tools on the right of the panel, which must never be clicked.
SandboxMapsTools() {
    return ["Cancel Timer", "Desired Wave", "Infinite Cash", "Infinite Towers", "Invincible", "Clear Enemies", "Clear Towers"
        , "Clear Units", "Music Enabled", "Consumable Cooldowns", "Restart Game", "Skills Enabled", "Timescale"]
}

SandboxMapsCenter(line) {
    return { x: line.x + line.w / 2, y: line.y + line.h / 2 }
}

SandboxMapsInside(rect, x, y) {
    return x >= rect.l && x <= rect.r && y >= rect.t && y <= rect.b
}

; Where everything is, from the center of the title "Admin GUI" and the line "Search for Maps". The numbers are pixels of the
; panel at scale 1 (client of 1920x1008) measured from the title; the scale is the distance between those two texts, not the
; size of the window. 0 when they do not have the shape of the panel.
SandboxMapsLayout(title, search) {
    point := SandboxMapsCenter(search)
    scale := (point.y - title.y) / 136
    if (scale < 0.4 || scale > 2.5)
        return 0
    across := (title.x - (search.x + search.w)) / 277
    if (Abs(across / scale - 1) > 0.08)
        return 0
    rect(l, t, r, b) => { l: title.x + l * scale, t: title.y + t * scale, r: title.x + r * scale, b: title.y + b * scale }
    return { scale: scale, x: title.x, y: title.y, searchY: point.y
        , panel: rect(-473, -29, 474, 660), search: rect(-449, 113, 450, 156), list: rect(-437, 160, 432, 638)
        , tools: rect(480, 30, 856, 660) }
}

; What the OCR of the client says about the panel:
;   open       the panel is on the screen (its title, or three of its labels when the title was not read)
;   title      center of "Admin GUI", or 0
;   tab        the tab the content belongs to ("Maps"...), read in the empty search box; "" when it is not there to read
;   layout     the one given, or a new one when the tab is Maps; 0 when the shape is not the expected one
;   groups     [{ name, x, y }] top to bottom; x, y is the center of the text of the header
SandboxMapsReadPanel(lines, layout := 0) {
    panel := { open: false, title: 0, tab: "", layout: layout, groups: [] }
    labels := 0
    tools := []
    for line in lines {
        if (!IsObject(panel.title) && SandboxMapsIs(line.text, "Admin GUI", 1.5)) {
            panel.title := SandboxMapsCenter(line)
        } else if SandboxMapsIsOne(line.text, SandboxMapsTools()) {
            tools.Push(SandboxMapsCenter(line))
            labels += 1
        } else if SandboxMapsIsOne(line.text, SandboxMapsTabs()) {
            labels += 1
        }
    }
    panel.open := IsObject(panel.title) || labels >= 3
    if !IsObject(panel.title)
        return panel

    search := 0
    closest := 2.5
    for line in lines {
        if (line.y <= panel.title.y)
            continue
        for tab in SandboxMapsTabs() {
            ; the icon of the box is sometimes read as a letter in front, hence the slack
            distance := SandboxMapsDistance(SandboxMapsKey(line.text), SandboxMapsKey("Search for " tab), closest)
            if (distance < closest) {
                closest := distance
                panel.tab := tab
                search := line
            }
        }
    }
    if (!IsObject(layout) && panel.tab = "Maps")
        panel.layout := SandboxMapsLayout(panel.title, search)
    if !IsObject(panel.layout)
        return panel
    panel.groups := SandboxMapsReadGroups(lines, panel.layout)
    ; a tool of the right side inside the panel means that the geometry is wrong: nothing can be clicked with it
    for point in tools {
        if SandboxMapsInside(panel.layout.panel, point.x, point.y) {
            panel.layout := 0
            panel.groups := []
            break
        }
    }
    return panel
}

SandboxMapsReadGroups(lines, layout) {
    groups := []
    for line in lines {
        point := SandboxMapsCenter(line)
        if (!SandboxMapsInside(layout.list, point.x, point.y) || !SandboxMapsInHeaderColumn(line, layout))
            continue
        name := SandboxMapsGroupName(line.text)
        if (name = "" || IsObject(SandboxMapsFindGroup(groups, name)))
            continue
        at := groups.Length + 1
        while (at > 1 && groups[at - 1].y > point.y)
            at -= 1
        groups.InsertAt(at, { name: name, x: point.x, y: point.y })
    }
    return groups
}

; The headers of the groups are in their own column, at the left of the list.
SandboxMapsInHeaderColumn(line, layout) {
    fromTitle := (line.x - layout.x) / layout.scale
    return fromTitle >= -430 && fromTitle <= -290
}

; The arrow of the header is sometimes read as a letter in front.
SandboxMapsGroupName(text) {
    text := RegExReplace(Trim(text), "^\S{1,2}\s+(?=\S+$)")
    for name in SandboxMapsGroups() {
        if SandboxMapsIs(text, name)
            return name
    }
    return ""
}

SandboxMapsFindGroup(groups, name) {
    for group in groups {
        if (group.name = name)
            return group
    }
    return 0
}

; The thumbnails that fit in the list under a header, row by row: [{ col, row, x, y }], the center of each one.
SandboxMapsCells(layout, headerY) {
    cells := []
    loop 4 {
        row := A_Index
        y := headerY + (97.5 + 146.7 * (row - 1)) * layout.scale
        if (y + 44 * layout.scale > layout.list.b)
            break
        loop 6
            cells.Push({ col: A_Index, row: row, x: layout.x + (-371.5 + 146.7 * (A_Index - 1)) * layout.scale, y: y })
    }
    return cells
}

; Where to put the mouse on a thumbnail. Low on purpose: the box opens above the mouse and from there it does not cover the header
; of the group, whose text spoils the name.
SandboxMapsSpots(layout, cell) {
    s := layout.scale
    return [{ x: Round(cell.x - 20 * s), y: Round(cell.y + 38 * s) }, { x: Round(cell.x - 40 * s), y: Round(cell.y + 28 * s) }]
}

; A rectangle { l, t, r, b } as the region { x, y, w, h } to read, cut to the client ([w, h]).
SandboxMapsRegion(rect, size) {
    left := Max(0, Round(rect.l))
    top := Max(0, Round(rect.t))
    return { x: left, y: top, w: Min(size[1], Round(rect.r)) - left, h: Min(size[2], Round(rect.b)) - top }
}

; The part of the client where the box of a thumbnail can be with the mouse at (x, y).
SandboxMapsTipRegion(layout, x, y, size) {
    s := layout.scale
    ; nothing above the list is a box: there the search box is, and what is written in it is the name that was asked for
    return SandboxMapsRegion({ l: x - 10 * s, t: Max(y - 170 * s, layout.list.t), r: x + 340 * s, b: y + 8 * s }, size)
}

; The box of a thumbnail with the mouse at (x, y): { present, name, whole, locked }. `whole` says that the name is centered in the
; box, over the word "Map", so nothing of it is missing. index (optional) picks the name among lines of noise.
SandboxMapsReadTip(lines, layout, x, y, headerY, index := 0) {
    s := layout.scale
    tip := { present: false, name: "", whole: false, locked: false }
    above := []
    heads := []
    mapLine := 0
    for line in lines {
        point := SandboxMapsCenter(line)
        up := (y - point.y) / s
        ; the tools of the right side and the header of the group are not the box; nor is anything above the list (the search box)
        if (line.x > layout.panel.r || line.x < x - 30 * s || line.x > x + 230 * s || up < 8 || up > 170 || point.y < layout.list.t)
            continue
        if (Abs(point.y - headerY) < 14 * s && SandboxMapsGroupName(line.text) != "")
            continue
        ; the header of any group, wherever it is (a group that did not unfold has its header under the mouse); a map called like
        ; a group is kept below, when its name is centered over the word "Map"
        if (SandboxMapsInHeaderColumn(line, layout) && SandboxMapsGroupName(line.text) != "") {
            heads.Push({ text: Trim(line.text), x: point.x, y: point.y, w: line.w })
            continue
        }
        if (up > 55 && SandboxMapsIs(line.text, "Map", 0.3)) {
            mapLine := point
        } else if (up > 78) {
            above.Push({ text: Trim(line.text), x: point.x, y: point.y, w: line.w })
        } else {
            tip.present := true
            if (SandboxMapsHas(line.text, "beat this") || SandboxMapsHas(line.text, "gamemode to", 2))
                tip.locked := true
        }
    }
    if IsObject(mapLine) {
        tip.present := true
        for head in heads {
            gap := (mapLine.y - head.y) / s
            if (gap >= 10 && gap <= 30 && Abs(mapLine.x - head.x) <= 3.5 * s + 0.5)
                above.Push(head)
        }
    }
    chosen := 0
    for line in above {
        ; the shortest map has three letters: less is the OCR reading a drawing
        if (StrLen(SandboxMapsKey(line.text)) < 3)
            continue
        if IsObject(mapLine) {
            gap := (mapLine.y - line.y) / s
            if (gap < 10 || gap > 30)
                continue
        }
        if (!IsObject(chosen) || (IsObject(index) && !SandboxMapsKnown(chosen.text, index) && SandboxMapsKnown(line.text, index)))
            chosen := line
    }
    if !IsObject(chosen)
        return tip
    tip.present := true
    tip.name := chosen.text
    ; without the word "Map", the middle of the box: it starts 8.5 to the right of the mouse and is 153 wide, or 206 with the text
    ; of a locked map, unless a longer name stretches it
    if IsObject(mapLine)
        middle := mapLine.x
    else if (chosen.w <= 120 * s)
        middle := x + (8.5 + (tip.locked ? 103 : 76.5)) * s
    else
        return tip
    tip.whole := Abs(middle - chosen.x) <= 3.5 * s + 0.5
    return tip
}

SandboxMapsKnown(text, index) {
    for entry in index {
        if SandboxMapsMatch(text, entry, index)
            return true
    }
    return false
}

; The only places a click may go. kind: "search" (the search box), "group" (a header) or "cell" (a thumbnail).
SandboxMapsClickOk(layout, kind, x, y, clientW, clientH) {
    if (x < 0 || y < 0 || x >= clientW || y >= clientH)
        return false
    if SandboxMapsInside(layout.tools, x, y)
        return false
    if (kind = "search")
        return SandboxMapsInside(layout.search, x, y)
    if (kind = "group" || kind = "cell")
        return SandboxMapsInside(layout.list, x, y)
    return false
}

; --- the scenery ---

; Points of the client where only the map is seen: outside the panel, its tools and the interface of the match.
SandboxMapsSceneryPoints(layout, clientW, clientH) {
    margin := 12 * layout.scale
    busy := [{ l: 0.30, t: 0, r: 0.72, b: 0.11 }, { l: 0, t: 0, r: 0.13, b: 0.07 }, { l: 0.84, t: 0, r: 1, b: 0.19 }
        , { l: 0.30, t: 0.90, r: 0.68, b: 1 }, { l: 0, t: 0.89, r: 0.15, b: 1 }, { l: 0.84, t: 0.95, r: 1, b: 1 }]
    covered := []
    for rect in [layout.panel, layout.tools]
        covered.Push({ l: rect.l - margin, t: rect.t - margin, r: rect.r + margin, b: rect.b + margin })
    for rect in busy
        covered.Push({ l: rect.l * clientW, t: rect.t * clientH, r: rect.r * clientW, b: rect.b * clientH })
    points := []
    loop 14 {
        y := Round((A_Index - 0.5) * clientH / 14)
        loop 24 {
            x := Round((A_Index - 0.5) * clientW / 24)
            free := true
            for rect in covered {
                if SandboxMapsInside(rect, x, y) {
                    free := false
                    break
                }
            }
            if free
                points.Push({ x: x, y: y })
        }
    }
    return points
}

; Part (0 to 1) of the points whose color is another one.
SandboxMapsChanged(before, after) {
    changed := 0
    for i, color in before {
        other := after[i]
        for shift in [16, 8, 0] {
            if (Abs(((color >> shift) & 0xFF) - ((other >> shift) & 0xFF)) > 30) {
                changed += 1
                break
            }
        }
    }
    return before.Length ? changed / before.Length : 0
}

; --- the driver ---

; Times in ms. The panel takes about 0.4 s to open, the box of a thumbnail about 0.1 s and a map 1 or 2 s.
SandboxMapsLimits() {
    static limits := { total: 90000, step: 50, keyDown: 60, gap: 250, appear: 1000
        , open: 3000, openTries: 2, close: 2000, closeTries: 3, sureTries: 4
        , settle: 6000, grace: 2000
        , typeTries: 2, typed: 1500
        , hoverFirst: 1800, hover: 1000, groupTries: 2
        , change: 8000, load: 15000, calm: 3 }
    return limits
}

; Loads the map `mapName` (its name in the catalog or an alias). Blocks until it ends; nothing is thrown.
;   opts  { catalog     names or [{ name, aliases }]; data\maps.ini when it is not given
;           cancelled   () => true to stop; it is asked in every wait
;           search      what to write in the search box instead of the name
;           timeoutMs   for the whole run (90000), not counting the closing of the panel }
; Returns { ok, code, reason, map, loaded, panelClosed, seen, elapsedMs }. `loaded`: the map was clicked and the scenery changed.
; `seen`: the names read on the thumbnails. Codes:
;   loaded             ok: the map is loaded and the panel closed
;   unknown_map        the name is not in the catalog. Nothing was sent
;   busy               another run is going on. Nothing was sent
;   coord_mode         CoordMode of the mouse is not Client. Nothing was sent
;   panel_not_opened   C did not open the Admin GUI
;   panel_unknown      it does not have the expected shape or does not stay still
;   panel_changed      it moved, or Roblox was resized, half way
;   wrong_tab          the content is another tab's: the user has to open Maps once
;   list_empty         no groups: the user has to choose a gamemode in Gamemodes
;   search_failed      the search box does not take the text
;   no_results         nothing in the list has that name
;   not_found          there are results, but none was read as this map
;   locked             the map is there and it is locked
;   no_change          the map was clicked and the scenery is the same (it may be the one already loaded)
;   panel_not_closed   the map is loaded but the panel did not close
;   focus_lost, roblox_closed, cancelled, timeout, ocr_failed, unsafe_click, error
SandboxMapsGo(mapName, opts := 0) {
    result := { ok: false, code: "", reason: "", map: String(mapName), loaded: false, panelClosed: true, seen: [], elapsedMs: 0 }
    if SandboxMaps.Running {
        result.code := "busy"
        result.reason := "Another map is being loaded. Wait for it to end."
        return result
    }
    option(name, fallback) => IsObject(opts) && opts.HasOwnProp(name) ? opts.%name% : fallback
    started := SandboxMaps.Clock.Call()
    job := { cancelled: option("cancelled", 0), deadline: started + option("timeoutMs", SandboxMapsLimits().total), closing: false
        , recovered: 0, size: 0, layout: 0, typing: false, touched: false, opened: false, pressedAt: 0
        , index: 0, entry: 0, query: "", seen: result.seen, unsure: false, loaded: false, longs: Map() }
    SandboxMaps.Running := true
    try {
        try {
            SandboxMapsPrepare(job, mapName, option("catalog", 0), option("search", ""))
            ; the caller's last step before the panel (the tour closes the chat of the game): after the refusals above, which say
            ; that nothing was sent
            if option("ready", 0)
                option("ready", 0).Call()
            result.map := job.entry.name
            SandboxMapsOpen(job)
            SandboxMapsSearch(job)
            SandboxMapsLoad(job, SandboxMapsLocate(job))
            result.ok := true
            result.code := "loaded"
            result.reason := job.entry.name " is loaded."
        } catch SandboxMapsStop as stop {
            result.code := stop.code
            result.reason := stop.Message
        } catch GameFocusError as lost {
            result.code := lost.reason = "roblox_closed" ? "roblox_closed" : "focus_lost"
            result.reason := lost.Message
        } catch as err {
            result.code := "error"
            result.reason := "The map could not be loaded: " err.Message " (SandboxMaps, line " err.Line ")"
        }
        result.loaded := job.loaded
        result.panelClosed := SandboxMapsFinish(job)
        if !result.panelClosed {
            if result.ok {
                result.ok := false
                result.code := "panel_not_closed"
            }
            result.reason .= " The Admin GUI may still be open: close it with the C key."
        }
    } finally {
        GameReleaseAll()
        SandboxMaps.Running := false
    }
    result.elapsedMs := SandboxMaps.Clock.Call() - started
    GameInput.Note("SANDBOX_MAPS " result.map ": " result.code " in " result.elapsedMs " ms")
    return result
}

; Everything that can be refused before the first input.
SandboxMapsPrepare(job, mapName, catalog, search) {
    job.index := SandboxMapsIndex(IsObject(catalog) ? catalog : SandboxMapsLoadCatalog())
    job.entry := SandboxMapsFind(mapName, job.index)
    if !IsObject(job.entry)
        throw SandboxMapsStop("unknown_map", "'" mapName "' is not in the map catalog, so nothing was sent.")
    job.query := Trim(RegExReplace(search != "" ? search : job.entry.name, "[\x00-\x1F]"))
    if (SandboxMaps.MouseMode.Call() != "Client")
        throw SandboxMapsStop("coord_mode", "CoordMode of the mouse must be Client to use the Admin GUI; nothing was sent.")
    SandboxMapsCheck(job)
    ; only here may Roblox be brought to the front: later it would mean that something got in the way
    GameInput.Guard()
    job.recovered := GameInput.RecoveredCount
    job.size := GameInput.ClientSize.Call()
}

; Throws when the run has to end. The closing of the panel goes on regardless.
SandboxMapsCheck(job) {
    if job.closing
        return
    if (job.cancelled && job.cancelled.Call())
        throw SandboxMapsStop("cancelled", "Cancelled before the map was loaded.")
    if (SandboxMaps.Clock.Call() > job.deadline)
        throw SandboxMapsStop("timeout", "Loading the map took too long and was stopped. Try again.")
}

SandboxMapsPause(job, ms) {
    while (ms > 0) {
        SandboxMapsCheck(job)
        chunk := Min(ms, SandboxMapsLimits().step)
        SandboxMaps.Delay.Call(chunk)
        ms -= chunk
    }
    SandboxMapsCheck(job)
}

; Before every input and every look at the screen: Roblox in front the whole time (otherwise what is read is another window)
; and with the size it had.
SandboxMapsReady(job) {
    SandboxMapsCheck(job)
    GameInput.Guard()
    if job.closing
        return
    if (GameInput.RecoveredCount != job.recovered)
        throw SandboxMapsStop("focus_lost", "Another window took the focus from Roblox while the map was being loaded. Leave Roblox in front and try again.")
    size := GameInput.ClientSize.Call()
    if (size[1] != job.size[1] || size[2] != job.size[2])
        throw SandboxMapsStop("panel_changed", "Roblox changed size while the map was being loaded. Try again.")
}

SandboxMapsLines(job, region := 0, factor := 1) {
    SandboxMapsReady(job)
    try {
        return SandboxMaps.ReadLines.Call(region, factor)
    } catch GameFocusError as lost {
        throw lost
    } catch as err {
        throw SandboxMapsStop("ocr_failed", "The text of the screen could not be read (Windows needs the English text recognition): " err.Message)
    }
}

; Once it is known where the panel is, only the panel is read, enlarged, and before it the column of the headers alone and bigger:
; a header that one read misses is in the other. The whole panel goes last: without its title nothing counts.
SandboxMapsPanelNow(job) {
    if !IsObject(job.layout)
        return SandboxMapsReadPanel(SandboxMapsLines(job))
    s := job.layout.scale
    list := job.layout.list
    column := { l: job.layout.x - 345 * s, t: list.t, r: job.layout.x - 190 * s, b: list.b }
    lines := SandboxMapsLines(job, SandboxMapsRegion(column, job.size), 3 / s)
    lines.Push(SandboxMapsLines(job, SandboxMapsRegion(job.layout.panel, job.size), 2 / s)*)
    return SandboxMapsReadPanel(lines, job.layout)
}

SandboxMapsPress(job, key) {
    SandboxMapsReady(job)
    job.touched := true
    GameHold(key)
    try {
        SandboxMaps.Delay.Call(SandboxMapsLimits().keyDown)
    } finally {
        GameRelease(key)
    }
}

; The only function that clicks. With the mouse already there, `seen` has to find on the screen what is going to be clicked: the
; user may have closed the panel a moment ago, and the click would reach the match.
SandboxMapsClickAt(job, kind, x, y, seen) {
    x := Round(x)
    y := Round(y)
    SandboxMapsReady(job)
    if !SandboxMapsClickOk(job.layout, kind, x, y, job.size[1], job.size[2])
        throw SandboxMapsStop("unsafe_click", "A click at (" x "," y ") would fall outside the list of maps, so it was not sent.")
    GameMove(x, y)
    sure := false
    loop SandboxMapsLimits().sureTries {
        SandboxMapsPause(job, 100)
        if (sure := seen.Call())
            break
    }
    if !sure
        throw SandboxMapsStop("panel_changed", "The Admin GUI changed while the map was being loaded, so it was not clicked. Try again without touching the mouse or the keyboard.")
    SandboxMapsReady(job)
    GameClick(x, y)
    ; a click anywhere else takes the cursor out of the search box
    job.typing := kind = "search"
}

; The middle of the row: the game draws its own cursor, which would cover the text at the left.
SandboxMapsClickSearch(job) {
    SandboxMapsClickAt(job, "search", job.layout.x, job.layout.searchY, SandboxMapsSeesSearch.Bind(job))
}

; The empty search box of Maps, with the panel where it was measured.
SandboxMapsSeesSearch(job) {
    panel := SandboxMapsPanelNow(job)
    slack := 8 * job.layout.scale
    return panel.tab = "Maps" && Abs(panel.title.x - job.layout.x) <= slack && Abs(panel.title.y - job.layout.y) <= slack
}

SandboxMapsClickGroup(job, group) {
    SandboxMapsClickAt(job, "group", job.layout.x, group.y, SandboxMapsSeesGroup.Bind(job, group))
}

SandboxMapsSeesGroup(job, group) {
    now := SandboxMapsFindGroup(SandboxMapsPanelNow(job).groups, group.name)
    return IsObject(now) && Abs(now.y - group.y) <= 8 * job.layout.scale
}

; Reads until `wanted` tells twice in a row that the panel is (or is not) there, or the time is over.
SandboxMapsWaitOpen(job, wanted, maxMs) {
    started := SandboxMaps.Clock.Call()
    hits := 0
    loop Ceil(maxMs / 100) + 1 {
        hits := SandboxMapsPanelNow(job).open = wanted ? hits + 1 : 0
        if (hits = 2)
            return true
        if (SandboxMaps.Clock.Call() - started >= maxMs)
            return false
        SandboxMapsPause(job, 100)
    }
    return false
}

; Two reads in a row with everything in the same place, so no animation is going on. `good` says what the caller needs to see: if
; the panel is still and does not have it, it gets some more time (`grace`). Returns the last still panel, or 0.
SandboxMapsSettle(job, good) {
    limits := SandboxMapsLimits()
    started := SandboxMaps.Clock.Call()
    previous := 0
    still := 0
    stillSince := 0
    loop Ceil(limits.settle / limits.gap) + 1 {
        panel := SandboxMapsPanelNow(job)
        if (IsObject(job.layout) && IsObject(panel.title) && (Abs(panel.title.x - job.layout.x) > 3 || Abs(panel.title.y - job.layout.y) > 3))
            throw SandboxMapsStop("panel_changed", "The Admin GUI moved while the map was being loaded. Try again.")
        now := SandboxMaps.Clock.Call()
        if (IsObject(previous) && SandboxMapsSamePanel(previous, panel)) {
            if good.Call(panel)
                return panel
            if !IsObject(still)
                stillSince := now
            still := panel
            if (now - stillSince >= limits.grace)
                return still
        } else {
            still := 0
        }
        if (now - started >= limits.settle)
            break
        previous := panel
        SandboxMapsPause(job, limits.gap)
    }
    return still
}

SandboxMapsSamePanel(a, b) {
    if (!IsObject(a.title) || !IsObject(b.title) || a.tab != b.tab || a.groups.Length != b.groups.Length)
        return false
    if (IsObject(a.layout) != IsObject(b.layout) || (IsObject(a.layout) && Abs(a.layout.scale - b.layout.scale) > 0.012))
        return false
    if (Abs(a.title.x - b.title.x) > 1.5 || Abs(a.title.y - b.title.y) > 1.5)
        return false
    for i, group in a.groups {
        if (group.name != b.groups[i].name || Abs(group.x - b.groups[i].x) > 1.5 || Abs(group.y - b.groups[i].y) > 1.5)
            return false
    }
    return true
}

; Leaves the panel open, still, in Maps, with the search empty and the groups folded.
SandboxMapsOpen(job) {
    limits := SandboxMapsLimits()
    ; a panel that was already open may have a search or an unfolded group: closing and opening it clears both
    if SandboxMapsPanelNow(job).open {
        job.touched := true
        if !SandboxMapsClose(job)
            throw SandboxMapsStop("panel_not_closed", "The Admin GUI was open and did not close with the C key. Close it and try again.")
    }
    opened := false
    loop limits.openTries {
        SandboxMapsPress(job, "c")
        job.pressedAt := SandboxMaps.Clock.Call()
        if (opened := SandboxMapsWaitOpen(job, true, limits.open))
            break
    }
    job.opened := opened
    if !opened
        throw SandboxMapsStop("panel_not_opened", "The Admin GUI did not open with the C key. Join a Sandbox match, close the chat and any menu, and try again.")
    panel := SandboxMapsSettle(job, (p) => IsObject(p.layout) && p.groups.Length)
    if !IsObject(panel)
        throw SandboxMapsStop("panel_unknown", "The Admin GUI did not stay still, so nothing was clicked. Try again.")
    if (panel.tab != "Maps")
        throw SandboxMapsStop("wrong_tab", "The Admin GUI is open in " (panel.tab = "" ? "another tab" : panel.tab) ". Press C, open the Maps tab once and try again: the game remembers it.")
    if !IsObject(panel.layout)
        throw SandboxMapsStop("panel_unknown", "The Admin GUI does not have the expected shape, so nothing was clicked.")
    if !panel.groups.Length
        throw SandboxMapsStop("list_empty", "The list of maps is empty. Press C, choose a gamemode in the Gamemodes tab and try again.")
    job.layout := panel.layout
}

; Writes the name. The first letter goes alone: until the text of the empty box disappears nobody knows that the cursor is in it,
; and the rest of the letters would reach the game as keys.
SandboxMapsSearch(job) {
    limits := SandboxMapsLimits()
    typed := false
    loop limits.typeTries {
        SandboxMapsClickSearch(job)
        SandboxMapsPause(job, 200)
        SandboxMapsType(job, SubStr(job.query, 1, 1))
        if (typed := SandboxMapsWaitTyped(job))
            break
    }
    if !typed
        throw SandboxMapsStop("search_failed", "The search box of the Admin GUI did not take the text. Try again without touching the mouse or the keyboard.")
    ; one letter at a time, each with its own look at the focus: if another window takes it, it does not get the rest of the name
    loop parse SubStr(job.query, 2)
        SandboxMapsType(job, A_LoopField)
    SandboxMapsPause(job, 400)
}

; Literal text: no character of it is a key or a modifier.
SandboxMapsType(job, text) {
    SandboxMapsReady(job)
    GameSendEvent("{Text}" text)
}

SandboxMapsWaitTyped(job) {
    limits := SandboxMapsLimits()
    started := SandboxMaps.Clock.Call()
    hits := 0
    loop Ceil(limits.typed / 100) + 1 {
        panel := SandboxMapsPanelNow(job)
        hits := (IsObject(panel.title) && panel.tab = "") ? hits + 1 : 0
        if (hits = 2)
            return true
        if (SandboxMaps.Clock.Call() - started >= limits.typed)
            return false
        SandboxMapsPause(job, 100)
    }
    return false
}

; Unfolds each group with results and reads its thumbnails until the map is found. Returns { x, y, headerY }: the mouse is there,
; with the name on the screen.
SandboxMapsLocate(job) {
    limits := SandboxMapsLimits()
    panel := SandboxMapsSettle(job, (p) => p.groups.Length)
    if !IsObject(panel)
        throw SandboxMapsStop("panel_unknown", "The results of the search did not stay still. Try again.")
    if (panel.tab != "")
        throw SandboxMapsStop("search_failed", "The search box of the Admin GUI did not keep the text. Try again.")
    if !panel.groups.Length {
        ; "no results" is only true if the box holds what was asked for: with something else written, the search never happened
        if (SandboxMapsBoxSays(job) = "other")
            throw SandboxMapsStop("search_failed", "The search box of the Admin GUI holds another text than '" job.query "'. Try again without touching the mouse or the keyboard.")
        throw SandboxMapsStop("no_results", "The search for '" job.query "' has no results in this gamemode.")
    }
    names := []
    for group in panel.groups
        names.Push(group.name)
    for name in names {
        loop limits.groupTries {
            group := SandboxMapsFindGroup(panel.groups, name)
            if !IsObject(group)
                break
            SandboxMapsClickGroup(job, group)
            SandboxMapsPause(job, 300)
            walk := SandboxMapsWalk(job, group.y)
            if IsObject(walk.spot)
                return { x: walk.spot.x, y: walk.spot.y, headerY: group.y, cell: walk.spot.cell }
            if walk.read {
                ; folded again: the next group is back where it was
                SandboxMapsClickGroup(job, group)
                SandboxMapsPause(job, 300)
            }
            panel := SandboxMapsSettle(job, SandboxMapsHasGroup.Bind(name))
            if !IsObject(panel)
                throw SandboxMapsStop("panel_unknown", "The results of the search did not stay still. Try again.")
            if walk.read
                break
        }
    }
    found := ""
    for text in job.seen
        found .= (A_Index > 1 ? ", " : "") text
    throw SandboxMapsStop("not_found", job.entry.name " was not found among the results of '" job.query "' (" (found = "" ? "no name could be read" : "read: " found) ")."
        . (job.unsure ? " One of them could not be read whole, so it was not clicked." : ""))
}

; What the search box holds, from the lines read in it: "same" it looks like `query`, "other" it is some other text, "" nothing legible.
SandboxMapsReadBox(lines, layout, query) {
    text := ""
    for line in lines {
        point := SandboxMapsCenter(line)
        if SandboxMapsInside(layout.search, point.x, point.y)
            text .= (text = "" ? "" : " ") line.text
    }
    if (StrLen(SandboxMapsKey(text)) < 2)
        return ""
    return SandboxMapsHas(text, query, Max(1, StrLen(SandboxMapsKey(query)) * 0.2)) ? "same" : "other"
}

; The text of the search box does not come out in the read of the whole client: it needs a read of its own, enlarged (in the frames
; of the game 4 read it three times out of three and 2 two out of three). Only the path of "no results" pays for it.
SandboxMapsBoxSays(job) {
    s := job.layout.scale
    region := SandboxMapsRegion(job.layout.search, job.size)
    says := ""
    for factor in [4, 2] {
        says := SandboxMapsReadBox(SandboxMapsLines(job, region, factor / s), job.layout, job.query)
        if (says != "")
            break
    }
    return says
}

SandboxMapsHasGroup(name, panel) {
    return IsObject(SandboxMapsFindGroup(panel.groups, name))
}

; The thumbnails under a header, until the map or the first gap. { spot, read }: where the map is (or 0) and how many had a box.
SandboxMapsWalk(job, headerY) {
    limits := SandboxMapsLimits()
    read := 0
    doubtful := []
    for cell in SandboxMapsCells(job.layout, headerY) {
        tip := SandboxMapsHover(job, cell, headerY, A_Index = 1 ? limits.hoverFirst : limits.hover)
        if !tip.present
            break
        read += 1
        if (tip.name != "")
            job.seen.Push(tip.name)
        if tip.match
            return SandboxMapsFound(job, tip, read)
        if tip.cut
            doubtful.Push(cell)
    }
    ; the longer map may have come after the cut one: look once more at those that its being read now rules out
    for cell in doubtful {
        if !SandboxMapsRuledOut(job, SandboxMapsCellKey(headerY, cell))
            continue
        tip := SandboxMapsHover(job, cell, headerY, limits.hover)
        if tip.match
            return SandboxMapsFound(job, tip, read)
    }
    return { spot: 0, read: read }
}

SandboxMapsFound(job, tip, read) {
    if tip.locked
        SandboxMapsLockedStop(job)
    return { spot: { x: tip.x, y: tip.y, cell: tip.cell }, read: read }
}

; The enlargements that take turns in the reads of a box.
SandboxMapsFactors() {
    return [3, 2, 4]
}

; Puts the mouse on a thumbnail and reads its box until two reads agree on whether it is the map. Each read enlarges the text
; differently: what one size reads badly another one reads well.
SandboxMapsHover(job, cell, headerY, maxMs) {
    factors := SandboxMapsFactors()
    key := SandboxMapsCellKey(headerY, cell)
    tip := { present: false, name: "", match: false, cut: false, locked: false, x: 0, y: 0, cell: key }
    for spot in SandboxMapsSpots(job.layout, cell) {
        started := SandboxMaps.Clock.Call()
        yes := 0
        no := 0
        ; the longer map that the last reads said, and how many in a row
        longer := 0
        longRuns := 0
        SandboxMapsReady(job)
        GameMove(spot.x - 4, spot.y)
        loop Ceil(maxMs / 2 / 100) + 1 {
            ; the game only looks at a mouse that moves
            SandboxMapsReady(job)
            GameMove(spot.x + Mod(A_Index, 2), spot.y)
            SandboxMapsPause(job, 100)
            now := SandboxMapsTipNow(job, spot.x, spot.y, headerY, factors[Mod(A_Index - 1, 3) + 1], key)
            tip.present := tip.present || now.present
            if (now.name != "")
                tip.name := now.name
            if (now.verdict = "yes") {
                yes += 1
                no := 0
                tip.locked := tip.locked || now.locked
            } else if (now.verdict = "no") {
                no += 1
                yes := 0
                longRuns := IsObject(now.longer) && longer == now.longer ? longRuns + 1 : (IsObject(now.longer) ? 1 : 0)
                longer := now.longer
            } else if (now.verdict = "cut") {
                ; it may be a longer name with something missing: a "yes" before it does not count any more
                yes := 0
                tip.cut := true
                job.unsure := true
            }
            if (yes = 2) {
                tip.match := true
                tip.x := spot.x
                tip.y := spot.y
                return tip
            }
            if (no = 2) {
                ; two reads in a row of that longer name: this thumbnail is that map, so it is not the one that was asked for
                if (longRuns = 2)
                    job.longs[longer.name] := key
                return tip
            }
            if (SandboxMaps.Clock.Call() - started >= maxMs / 2)
                break
        }
    }
    return tip
}

; The box of the thumbnail at (x, y) with a verdict: "yes" it is the map, "no" it is another one, "cut" it may be a longer name
; with something missing, "" there is no name. `longer`: with "no", the longer map whose name was read (or 0). `cell` is the key of
; the thumbnail.
SandboxMapsTipNow(job, x, y, headerY, factor, cell) {
    region := SandboxMapsTipRegion(job.layout, x, y, job.size)
    tip := SandboxMapsReadTip(SandboxMapsLines(job, region, factor / job.layout.scale), job.layout, x, y, headerY, job.index)
    tip.verdict := ""
    tip.longer := 0
    if (tip.name != "") {
        if !SandboxMapsMatch(tip.name, job.entry, job.index) {
            tip.verdict := "no"
            for other in SandboxMapsLongers(job.entry, job.index) {
                if SandboxMapsMatch(tip.name, other, job.index)
                    tip.longer := other
            }
        } else
            tip.verdict := (tip.whole || SandboxMapsRuledOut(job, cell)) ? "yes" : "cut"
    }
    return tip
}

; The last look before the click: the box still says that it is the map (and if it says locked now, the run ends as locked). Each try enlarges differently, as in the hover.
SandboxMapsSeesMap(job, spot, state) {
    factors := SandboxMapsFactors()
    state.tries += 1
    tip := SandboxMapsTipNow(job, spot.x, spot.y, spot.headerY, factors[Mod(state.tries - 1, factors.Length) + 1], spot.cell)
    if (tip.verdict = "yes" && tip.locked)
        SandboxMapsLockedStop(job)
    return tip.verdict = "yes"
}

SandboxMapsLockedStop(job) {
    throw SandboxMapsStop("locked", job.entry.name " is locked: beat it once on any gamemode to use it in Sandbox.")
}

; Clicks the map and waits for another scenery that stays still: the game shows an empty one for half a second, and the map that
; was already loaded only blinks.
SandboxMapsLoad(job, spot) {
    limits := SandboxMapsLimits()
    points := SandboxMapsSceneryPoints(job.layout, job.size[1], job.size[2])
    if (points.Length < 12)
        throw SandboxMapsStop("panel_unknown", "The Roblox window is too small to see the map behind the Admin GUI. Make it bigger and try again.")
    SandboxMapsReady(job)
    before := SandboxMaps.Sample.Call(points)
    SandboxMapsClickAt(job, "cell", spot.x, spot.y, SandboxMapsSeesMap.Bind(job, spot, { tries: 0 }))
    started := SandboxMaps.Clock.Call()
    previous := before
    other := false
    calm := 0
    loop Ceil(limits.load / limits.gap) + 1 {
        SandboxMapsPause(job, limits.gap)
        SandboxMapsReady(job)
        now := SandboxMaps.Sample.Call(points)
        other := SandboxMapsChanged(before, now) >= 0.35
        calm := other && SandboxMapsChanged(previous, now) <= 0.15 ? calm + 1 : 0
        previous := now
        elapsed := SandboxMaps.Clock.Call() - started
        if (calm >= limits.calm || elapsed >= limits.load || (!other && elapsed >= limits.change))
            break
    }
    ; a map with a lot of movement is never still: in the end it only has to be another one
    if !other
        throw SandboxMapsStop("no_change", job.entry.name " was clicked but the map did not change. It may be the one that was already loaded, or still be locked.")
    job.loaded := true
}

; Closes the panel with C and checks it. With the cursor in the search box C would only write a letter: Enter takes it out first.
SandboxMapsClose(job) {
    limits := SandboxMapsLimits()
    loop limits.closeTries {
        if (job.typing || A_Index > 1) {
            SandboxMapsPress(job, "Enter")
            job.typing := false
            SandboxMapsPause(job, 150)
        }
        job.opened := false
        SandboxMapsPress(job, "c")
        if SandboxMapsWaitOpen(job, false, limits.close)
            return true
    }
    return false
}

; However the run ended: the panel closed if it can be. true when it is (or was never opened).
SandboxMapsFinish(job) {
    if !job.touched
        return true
    job.closing := true
    ; the whole client is read from here on: the panel may not be where it was
    job.layout := 0
    try {
        if !GameInput.WindowExists.Call()
            return true
        ; Roblox could not be brought back: the panel stays as it is, and the user is told
        if !GameInput.IsActive.Call()
            return false
        ; a panel that was asked to open a moment ago may not be on the screen yet
        if !job.opened
            SandboxMapsPause(job, Max(0, SandboxMapsLimits().appear - (SandboxMaps.Clock.Call() - job.pressedAt)))
        if (!SandboxMapsPanelNow(job).open && SandboxMapsWaitOpen(job, false, 300))
            return true
        return SandboxMapsClose(job)
    } catch {
        ; the screen cannot be read any more: one blind try if the panel was open, and no promise about it
        if job.opened {
            try {
                if job.typing
                    SandboxMapsPress(job, "Enter")
                SandboxMapsPress(job, "c")
            }
        }
        return false
    }
}
