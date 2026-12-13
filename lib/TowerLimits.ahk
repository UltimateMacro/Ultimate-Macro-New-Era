; Pure logic for the total tower limit (no dependencies on Main.ahk, no input, no files).
; Towers alive at once per player = base + Re-enforcements level (the lobby skill, 0..10, solo: +1 per level).
; Clone towers made by abilities are not counted, so only SpawnTower steps matter here.

; Limits: from the user's game knowledge, 2026-12-10, to verify in game; keep in step with the strategy editor's limit constants, when it is installed.
global TOWER_LIMIT_BASE := 40                ; base total of towers alive at once
global TOWER_LIMIT_BASE_LIMITATION := 20     ; the "Limitation" modifier halves only the base
global TOWER_LIMIT_MAX_REENFORCEMENTS := 10  ; maximum level of the Re-enforcements skill
; The base numbers are not confirmed in the game yet: while false, a shortfall only warns (it does not stop the macro).
global TOWER_LIMIT_BASE_VERIFIED := false

; Most towers alive at once over the steps of a .strat text, the way the macro runs them: only the lines after [Steps]
; (a later [Settings] ends them, like LoadStrategyFile), each cut at the first ";" (ExecuteStep strips "\s*;.*$", with no
; regard for strings). Each SpawnTower(x, y, slot, id) places one real tower, even if its id is already tracked (the game gets
; a second tower; the macro's Towers map overwrites the entry, so it tracks one). SellTower(id) sells the tracked one: it frees
; one place only if the id is tracked, then untracks it; a second SellTower of that id fails in the macro ("not found for
; selling") and frees nothing until the id is spawned again. Lines it does not understand are ignored. Ids are case-sensitive,
; like the Towers map.
StrategyTowerPeak(text) {
    tracked := Map() ; ids the macro's Towers map holds right now (one entry per id, however many towers the game has)
    total := 0
    peak := 0
    inSteps := false
    for raw in StrSplit(text, "`n") {
        line := Trim(raw, " `t`r" Chr(0xFEFF) Chr(0xEF) Chr(0xBB) Chr(0xBF))
        if (line ~= "i)^\[Settings\]")
            inSteps := false
        if (line ~= "i)^\[Steps\]")
            inSteps := true
        if (!inSteps || line = "")
            continue
        step := Trim(RegExReplace(line, "\s*;.*$", ""))
        if (step = "")
            continue
        if RegExMatch(step, "i)SpawnTower\s*\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d)\s*,\s*(.*?)\s*\)", &m) {
            id := Trim(m[4])
            tracked[id] := true
            total += 1
            peak := Max(peak, total)
        } else if RegExMatch(step, "i)SellTower\s*\(\s*([^)]+?)\s*\)", &m) {
            id := Trim(m[1])
            if tracked.Has(id) {
                tracked.Delete(id)
                total -= 1
            }
        }
    }
    return peak
}

; True if one modifier name means Limitation. Strategies write 3-letter codes ("Lim") and the game types that text into
; the modifier search, so a name counts when, lowercased and trimmed, it has at least 3 letters and "limitation" starts with it.
IsLimitationModifier(name) {
    n := StrLower(Trim(name))
    return StrLen(n) >= 3 && SubStr("limitation", 1, StrLen(n)) = n
}

; Base limit: 20 if "Limitation" (or its code, e.g. "Lim") is among the modifiers (a list as StratModParse returns it, or
; the text "A, B"), else 40.
TowerLimitBase(modifiers) {
    names := []
    if IsObject(modifiers) {
        for name in modifiers
            names.Push(name)
    } else {
        for name in StrSplit(modifiers, ",")
            names.Push(name)
    }
    for name in names {
        if IsLimitationModifier(name)
            return TOWER_LIMIT_BASE_LIMITATION
    }
    return TOWER_LIMIT_BASE
}

; Re-enforcements level from the OCR of the label region right above the icon; -1 if it says nothing usable. Clamped to 0..10.
; Two forms, both only trusted from that region:
;   1. a "[N/10]" label (the denominator must be 10: other skills have other maximums)
;   2. the "MAX [10]" label: MAX means maxed, so only N = 10 counts (another skill's MAX [20], or a "MAX [5]" that
;      cannot be this skill's, is skipped), and the number must end the token ("MAX [1O]" with a letter O is not 1)
ReenforcementsFromLabel(text) {
    if RegExMatch(text, "(?<!\d)(\d{1,2})\s*/\s*10(?!\d)", &m)
        return ReenforcementsClamp(m[1])
    pos := 1
    while (pos := RegExMatch(text, "i)\bMAX\s*[\[\(\{]?\s*(\d{1,3})(?![A-Za-z0-9])", &m, pos)) {
        if (Integer(m[1]) = TOWER_LIMIT_MAX_REENFORCEMENTS)
            return TOWER_LIMIT_MAX_REENFORCEMENTS
        pos += m.Len[0]
    }
    return -1
}

; Re-enforcements level from the OCR of the tooltip region: only "Increases the tower placement limit by N." is trusted
; (the region also shows the neighbouring skills' labels, which are not this skill's). Tolerates "Iimit by", "limitby",
; "by7"; the number must end the token ("by 1O" with a letter O is not 1). -1 if there is none. Clamped to 0..10.
ReenforcementsFromTooltip(text) {
    if RegExMatch(text, "i)mit\s*by\s*(\d{1,3})(?![A-Za-z0-9])", &m) || RegExMatch(text, "i)\bby\s*(\d{1,3})(?![A-Za-z0-9])", &m)
        return ReenforcementsClamp(m[1])
    return -1
}

ReenforcementsClamp(n) {
    return Max(0, Min(TOWER_LIMIT_MAX_REENFORCEMENTS, Integer(n)))
}

; The level saved in the state file, if it can still be used: returns -1..10, or "" if there is none, it is malformed, or
; it was read 6 hours or more ago (readAt/nowUtc are A_NowUTC style timestamps, YYYYMMDDHH24MISS). A future readAt is invalid.
ReenforcementsCachedLevel(levelText, readAt, nowUtc, maxAgeHours := 6) {
    if !(levelText ~= "^-?\d{1,3}$")
        return ""
    level := Integer(levelText)
    if (level < -1 || level > TOWER_LIMIT_MAX_REENFORCEMENTS)
        return ""
    if !(readAt ~= "^\d{14}$") || !(nowUtc ~= "^\d{14}$")
        return ""
    try {
        age := DateDiff(nowUtc, readAt, "Seconds")
    } catch {
        return ""
    }
    if (age < 0 || age >= maxAgeHours * 3600)
        return ""
    return level
}

; Seconds between the saved read and now (A_NowUTC style timestamps); -1 if either is malformed or the read is in the future.
ReenforcementsCacheAge(readAt, nowUtc) {
    if !(readAt ~= "^\d{14}$") || !(nowUtc ~= "^\d{14}$")
        return -1
    try {
        age := DateDiff(nowUtc, readAt, "Seconds")
    } catch {
        return -1
    }
    return age < 0 ? -1 : age
}

; Whether to read the level in the game again before acting on a cached decision. Only a "stop" is worth it (the player may have
; bought levels since), only if the level was not just read, and only if the cached read is at least minAgeSeconds old (30 min):
; a "warn" never triggers a read, so a macro that only warns does not open the skill tree before every match. An unknown age
; (-1) counts as old.
ReenforcementsShouldReread(decision, fresh, cacheAgeSeconds, minAgeSeconds := 1800) {
    if (decision != "stop" || fresh)
        return false
    return cacheAgeSeconds < 0 || cacheAgeSeconds >= minAgeSeconds
}

; What to write to the state file after a read ("" = write nothing). A level 0..10 is saved. -1 (unknown) is saved only if the
; skill tree was opened and its text could not be parsed (attempted): if nothing was tried (Roblox not in front, SKILLS not
; found, Legacy Mode) the next join must try again, and a failed read must not wipe a good cached level (cachedLevel >= 0).
ReenforcementsSaveValue(level, attempted, cachedLevel := "") {
    if (level >= 0)
        return level
    if (attempted && !(IsInteger(cachedLevel) && cachedLevel >= 0))
        return -1
    return ""
}

; A client-area rectangle trimmed to the window (0,0,rw,rh): an edge that falls outside shrinks w/h by that amount instead of
; moving the rectangle. Values are rounded first. w or h is 0 if nothing is left.
ClampRectToWindow(x, y, w, h, rw, rh) {
    x := Round(x), y := Round(y), w := Round(w), h := Round(h)
    left := Max(0, x), top := Max(0, y)
    right := Min(rw, x + w), bottom := Min(rh, y + h)
    return {x: left, y: top, w: Max(0, right - left), h: Max(0, bottom - top)}
}

; Least Re-enforcements level that covers the strategy: max(0, peak - base).
ReenforcementsNeeded(peak, base) {
    return Max(0, peak - base)
}

; True if base + level does not cover the peak.
TowerLimitShortfall(peak, base, level) {
    return base + level < peak
}

; What to do when the strategy peaks at `peak` towers: "ok" (base + level covers it), "stop" (it does not, and the base
; numbers are verified) or "warn" (it does not, but the numbers are not verified yet: only log). The level must be known (>= 0).
TowerLimitDecision(peak, base, level, verified) {
    if !TowerLimitShortfall(peak, base, level)
        return "ok"
    return verified ? "stop" : "warn"
}

; Text of the stop when the player's Re-enforcements level is too low.
TowerLimitStopMessage(peak, base, limitation, level) {
    kind := limitation ? "with Limitation" : "base"
    msg := "This strategy has up to " peak " towers at once. Your limit is " base " (" kind ") + Re-enforcements " level
    msg .= " = " (base + level) ". It needs Re-enforcements " ReenforcementsNeeded(peak, base) "."
    return msg
}
