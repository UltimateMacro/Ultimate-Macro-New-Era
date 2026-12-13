; Tower ability catalog, the UseAbility(...) step grammar and how the placement mode of an ability is seen. It sends no input
; and does not depend on Main.ahk, so the macro, the Strategy Lab host and the Lab runner can all include the same file. Only
; AbilityScreenRead looks at the screen.
;
; Step forms (anchored, case-insensitive; Name is a catalog id or alias, with or without quotes):
;   UseAbility(Name)    UseAbility(Name, waitMs)    UseAbility(Name, x, y)    UseAbility(Name, x, y, waitMs)
; x, y are in strategy coordinates (Main.ahk scales them with sX/sY like PursuitPatrol).
;
; Entry fields:
;   id, label, tower, towerAliases  the ability and the tower type that owns it (towerAliases: other names the
;                                   loadout may use for that tower, for example "DJ" for the DJ Booth)
;   aliases                         other names accepted in a step
;   minLevel, path                  tower level needed; path 0 = any, 1 = top, 2 = bottom
;   aim                             "point" (asks for a spot on the map), "none" (no click) or "either" (the wiki does not
;                                   say whether it asks for a click: the point is optional)
;   pressOnce                       a toggle: the key is never pressed twice
;   cooldown                        seconds (sets how long a point ability keeps retrying)
;   keyName, defaultKey             key of [Hotkeys] in the settings file. The abilities that already had a hotkey reuse
;                                   it with its old default; the rest have NO default: the game assigns ability keys on
;                                   its own, so guessing one would fire a different ability.
;   note                            what the wiki says; unverified numbers are marked in the notes
; Left out on purpose: the Gatling Gun FPS (first person breaks the camera of the next steps) and the abilities that
; already have their own step (Hologram, Reposition, Patrol, Helicopter, SWAT Van).

AbilityCatalog() {
    static list := AbilityCatalogBuild()
    return list
}

AbilityCatalogBuild() {
    list := []
    A(id, label, tower, minLevel, path, aim, cooldown, keyName := "", defaultKey := "", pressOnce := false, aliases := [],
        towerAliases := [], note := "") {
        list.Push({ id: id, label: label, tower: tower, towerAliases: towerAliases, aliases: aliases, minLevel: minLevel,
            path: path, aim: aim, pressOnce: pressOnce, cooldown: cooldown, keyName: (keyName != "" ? keyName : "Ability_" id),
            defaultKey: defaultKey, note: note })
    }
    ; ---- they ask for a point on the map ----
    A("Airstrike", "Airstrike", "Military Base", 4, 0, "point", 60, , , , , , "Bombs a point of the path.")
    A("AirDrop", "Air-Drop", "Mercenary Base", 5, 0, "point", 50, , , , , , "Drops its units on a point of the path.")
    A("ShockBarrier", "Shock Barrier", "Mecha Base", 3, 0, "point", 60, , , , , , "Barrier on the path; 30 s cooldown on the bottom path.")
    A("EmergencyOrder", "Emergency Order", "Mecha Base", 6, 2, "point", 90, , , , , , "Drops a C.M.D.R. Mark V.")
    A("AggressiveToxins", "Aggressive Toxins", "Saboteur", 3, 0, "point", 100, , , , , , "The point must be in range.")
    A("Missile", "Missile", "Commando", 3, 0, "point", 20, , , , , , "Limited tower. 20 s per missile at level 3, 10 s at level 4.")
    A("IceTurret", "Ice Turret", "Elementalist", 2, 0, "point", 50, , , , , , "Limited tower. Only in Frost mode.")
    A("Thorns", "Thorns", "Harvester", 0, 0, "point", 40, , , , , , "Limited tower.")
    ; ---- no click ----
    A("CallToArms", "Call to Arms", "Commander", 2, 0, "none", 30, "Chain", "C", , , , "Reuses the Chain key.")
    A("SupportCaravan", "Support Caravan", "Commander", 4, 0, "none", 60, "Caravan", "J", , , , "Reuses the Caravan key.")
    A("DropTheBeat", "Drop the Beat", "DJ Booth", 3, 0, "none", 30, "Beat", "B", , , ["DJ"], "Reuses the Beat key.")
    A("RaiseTheDead", "Raise the Dead", "Necromancer", 0, 0, "none", 5, "RaiseTheDead", "V", , , , "Reuses the Raise the Dead key.")
    A("Ubercharge", "Ubercharge", "Medic", 3, 0, "none", 60, , , , , , "Only works on the towers the Medic shields.")
    A("TimeWarp", "Time Warp", "Time Dilator", 0, 0, "none", 50, , , true, , , "A toggle between fast and slow: never pressed twice.")
    A("Sweeper", "Sweeper", "Pulse Trooper", 4, 0, "none", 60, , , , , , "Two lasers sweep the map.")
    A("ToggleReverse", "Toggle Reverse", "Ace Pilot", 0, 0, "none", 8, , , true, , , "A toggle: never pressed twice.")
    A("FireStarCannon", "Fire Star Cannon", "Star Cannon", 0, 0, "none", 7.5, , , , , , "Limited tower. It does not fire on its own.")
    A("WarCry", "War Cry", "Gladiator", 2, 0, "none", 30, , , , ["Warrior's Call"], , "Limited tower. Used to be called Warrior's Call.")
    A("Swarm", "Bee Swarm Grenade", "Swarmer", 3, 0, "none", 15, , , , ["Bee Swarm Grenade"], , "Limited tower. Called Swarm in the game keys.")
    A("Heatwave", "Heatwave", "Elementalist", 2, 0, "none", 40, , , , , , "Limited tower. Only in Fire mode.")
    A("EquipBombs", "Equip Bombs", "Jester", 0, 0, "none", 0, , , , , , "Limited tower. Applies the chosen bombs now.")
    A("Convoy", "Convoy", "War Machine", 4, 0, "none", 60, , , , , , "Exclusive tower.")
    ; ---- the wiki does not say whether they ask for a click: the point is optional ----
    A("Bounty", "Bounty", "Kingpin", 4, 1, "either", 120, , , , , , "Unconfirmed whether it asks for a click.")
    A("BlissOfFinality", "Bliss of Finality", "Mecha Base", 6, 1, "either", 180, , , , , , "Unconfirmed whether it asks for a click.")
    A("FrostGrenade", "Frost Grenade", "Freezer", 4, 0, "either", 15, , , , , , "Unconfirmed whether it aims on its own.")
    return list
}

; Letters and digits only, lowercase: "Air-Drop", "air drop" and "AirDrop" are the same name.
AbilityNormalize(text) {
    return StrLower(RegExReplace(String(text), "[^A-Za-z0-9]"))
}

AbilityUnquote(text) {
    text := Trim(String(text))
    if (StrLen(text) >= 2) {
        first := SubStr(text, 1, 1)
        if ((first = Chr(34) || first = Chr(39)) && SubStr(text, -1) = first)
            text := Trim(SubStr(text, 2, StrLen(text) - 2))
    }
    return text
}

; The catalog entry for an id or an alias (quotes, case, spaces and hyphens do not matter), or 0.
AbilityFind(name) {
    bare := AbilityUnquote(name)
    ; An unbalanced quote ("Airstrike) is a typo, not a name; an apostrophe inside a name (Warrior's Call) is fine.
    if RegExMatch(bare, "^[`"']|[`"']$")
        return 0
    wanted := AbilityNormalize(bare)
    if (wanted = "")
        return 0
    for entry in AbilityCatalog() {
        if (AbilityNormalize(entry.id) = wanted)
            return entry
        for alias in entry.aliases {
            if (AbilityNormalize(alias) = wanted)
                return entry
        }
    }
    return 0
}

; A hotkey of [Hotkeys] is usable when it is one token without spaces or braces (it goes inside {...} for SendEvent).
AbilityKeyValid(key) {
    return RegExMatch(String(key), "^[^\s{}]+$") ? true : false
}

; The key of an ability, read from the settings file at every use so a change applies without restarting. "" when it is
; not configured or is not valid (the abilities without a default key stay "" until the user sets one).
AbilityKey(entry) {
    global SettingsFile
    key := entry.defaultKey
    if IsSet(SettingsFile)
        try key := Trim(IniRead(SettingsFile, "Hotkeys", entry.keyName, entry.defaultKey))
    return AbilityKeyValid(key) ? key : ""
}

; The tower name without the variant prefixes the loadout may carry ("Evolved Kingpin", "Golden Commander", "G Commander"),
; lowercase, letters and digits only, no trailing number ("Kingpin2" is the id of a placed tower). A name that merely starts
; with G (Gladiator, Gatling Gun) is not a prefix: "G " needs a space after it.
AbilityTowerBase(name) {
    name := Trim(String(name))
    name := RegExReplace(name, "i)^(?:Evolved|Golden)\s*", "")
    name := RegExReplace(name, "i)^G\s+", "")
    return RegExReplace(AbilityNormalize(name), "\d+$")
}

; true when a loadout or placed-tower name is the tower that owns the ability.
AbilityTowerMatches(name, entry) {
    base := AbilityTowerBase(name)
    if (base = "")
        return false
    if (base = AbilityTowerBase(entry.tower))
        return true
    for alias in entry.towerAliases {
        if (base = AbilityTowerBase(alias))
            return true
    }
    return false
}

; ---- how the placement mode is seen: one rule for the macro (lib\AbilityActions.ahk) and the replay (ReplayAbility.ahk) ----

; Where a look reads the screen, as [dx, dy] in client pixels from the point of the step, row by row. They are the samples of
; CaptureSpatialCursorEvidence (lib\SpatialActions.ahk), which reads them around the mouse.
AbilityModeOffsets() {
    static list := AbilityModeOffsetsBuild()
    return list
}

AbilityModeOffsetsBuild() {
    list := []
    for dy in [-89, -42, 0, 42, 89] {
        for dx in [-135, -90, -45, 0, 45, 90, 135]
            list.Push([dx, dy])
    }
    return list
}

AbilityModeSampleCount() {
    return AbilityModeOffsets().Length
}

; A look that is worth nothing: the try ends there, without pressing the key or without clicking. reason: "focus_recovered"
; (another window was in front) or "screen_not_read" (the screen could not be copied).
class AbilityLookError extends Error {
    __New(reason) {
        super.__New(reason)
        this.reason := reason
    }
}

class AbilityScreen {
    ; Replaceable, so that the tests need no window. Read(x, y) gives the samples, or "" when they could not be read.
    static Read := AbilityScreenRead
}

; The samples around the point of the step, wherever the mouse is. inFront() says whether Roblox is the window in front and has
; been since the try began: it is asked before and after, because a look at another window is not the game.
AbilityLook(x, y, inFront) {
    if !inFront.Call()
        throw AbilityLookError("focus_recovered")
    seen := AbilityScreen.Read.Call(x, y)
    if !inFront.Call()
        throw AbilityLookError("focus_recovered")
    if (seen = "")
        throw AbilityLookError("screen_not_read")
    return seen
}

; { x, y } on the screen of a client point of the window (by default the one in front, like the Client mode of PixelGetColor,
; MouseMove and Click), or 0 when there is none or it is minimized.
AbilityToScreen(x, y, hwnd := 0) {
    if !hwnd
        hwnd := DllCall("GetForegroundWindow", "Ptr")
    if (!hwnd || DllCall("IsIconic", "Ptr", hwnd))
        return 0
    point := Buffer(8)
    NumPut("Int", Round(x), "Int", Round(y), point)
    if !DllCall("ClientToScreen", "Ptr", hwnd, "Ptr", point)
        return 0
    return { x: NumGet(point, 0, "Int"), y: NumGet(point, 4, "Int") }
}

; The samples of AbilityModeOffsets as "color|color|...", the form that RepositionEvidenceDelta compares, or "". The area is
; copied once: PixelGetColor waits for a refresh of the monitor at every pixel, which made a look take from 200 to 600 ms.
AbilityScreenRead(x, y, hwnd := 0) {
    at := AbilityToScreen(x, y, hwnd)
    if !at
        return ""
    offsets := AbilityModeOffsets()
    left := offsets[1][1]
    top := offsets[1][2]
    width := offsets[offsets.Length][1] - left + 1
    height := offsets[offsets.Length][2] - top + 1
    info := Buffer(40, 0)    ; BITMAPINFOHEADER: 32 bits, first row on top
    NumPut("UInt", 40, "Int", width, "Int", -height, "UShort", 1, "UShort", 32, info)
    screen := memory := bitmap := previous := bits := 0
    try {
        if !(screen := DllCall("GetDC", "Ptr", 0, "Ptr"))
            return ""
        if !(memory := DllCall("CreateCompatibleDC", "Ptr", screen, "Ptr"))
            return ""
        bitmap := DllCall("CreateDIBSection", "Ptr", screen, "Ptr", info, "UInt", 0, "Ptr*", &bits, "Ptr", 0, "UInt", 0, "Ptr")
        if (!bitmap || !bits)
            return ""
        if !(previous := DllCall("SelectObject", "Ptr", memory, "Ptr", bitmap, "Ptr"))
            return ""
        if !DllCall("BitBlt", "Ptr", memory, "Int", 0, "Int", 0, "Int", width, "Int", height, "Ptr", screen,
            "Int", at.x + left, "Int", at.y + top, "UInt", 0x00CC0020)
            return ""
        DllCall("GdiFlush")
        seen := ""
        for offset in offsets
            seen .= (NumGet(bits, ((offset[2] - top) * width + offset[1] - left) * 4, "UInt") & 0xF8F8F8) "|"
        return seen
    } finally {
        if previous
            DllCall("SelectObject", "Ptr", memory, "Ptr", previous)
        if bitmap
            DllCall("DeleteObject", "Ptr", bitmap)
        if memory
            DllCall("DeleteDC", "Ptr", memory)
        if screen
            DllCall("ReleaseDC", "Ptr", 0, "Ptr", screen)
    }
}

; How much the scene changes by itself (enemies on the path) in about 800 ms: the biggest change of any look against the
; first one or the one before. look() reads the screen, delta(a, b) counts the samples that differ, pause(ms) waits.
AbilityNoise(look, delta, pause) {
    first := look.Call()
    previous := first
    noise := 0
    loop 8 {
        pause.Call(100)
        now := look.Call()
        noise := Max(noise, delta.Call(first, now), delta.Call(previous, now))
        previous := now
    }
    return noise
}

; Minimum number of changed samples that counts as "the placement mode appeared", from the noise of the scene.
AbilityModeThreshold(noise) {
    return Max(5, noise * 1.5 + 3)
}

; false when the scene moves so much that not even a change of every sample would reach the threshold: the mode could not be
; seen, so the key is not pressed.
AbilityModeReadable(threshold) {
    return threshold <= AbilityModeSampleCount()
}

; Looks in a row over the threshold that it takes: a projectile or an explosion lasts one.
AbilityModeLooks() {
    return 2
}

; Waits for the mode after the key: `threshold` changed samples against `before` in AbilityModeLooks() looks in a row. Returns
; { ok, reason, delta }. rejection() is the message of the game, or ""; timeLeft() says whether the wait goes on. A mode that
; is half way when the time ends is decided with one more look. It always takes AbilityModeLooks() looks, even when the time
; is over before the first one (the PC stalled right after the key): fewer looks could never see a mode.
AbilityWaitMode(before, threshold, look, delta, rejection, pause, timeLeft) {
    best := 0
    inRow := 0
    looks := 0
    while (timeLeft.Call() || inRow > 0 || looks < AbilityModeLooks()) {
        message := rejection.Call()
        if (message != "")
            return { ok: false, reason: message, delta: best }
        changed := delta.Call(before, look.Call())
        looks += 1
        best := Max(best, changed)
        inRow := (changed >= threshold) ? inRow + 1 : 0
        if (inRow >= AbilityModeLooks())
            return { ok: true, reason: "", delta: changed }
        pause.Call(100)
    }
    return { ok: false, reason: "mode_transition_not_observed", delta: best }
}

; true while the cursor is still where the step put it (3 px of margin).
AbilityCursorOnPoint(cursorX, cursorY, x, y) {
    return Abs(cursorX - x) <= 3 && Abs(cursorY - y) <= 3
}

; How long a point ability keeps retrying while it is on cooldown, in ms: min(cooldown + 10 s, 115 s). The longest cooldown
; of a point ability is 100 s. The cooldown is game time: with a live Timescale step (>= 0) the window is shortened by
; TimescaleGameMs (lib\Timescale.ahk, called by name because this file includes nothing and the Lab hosts have no step).
AbilityRetryWindowMs(entry, step := -1) {
    ms := Round(Min(entry.cooldown + 10, 115) * 1000)
    if (step = -1)
        return ms
    try return %"TimescaleGameMs"%(ms, step)
    return ms
}

; true when the text starts with UseAbility as a word but is not a valid step; the whole line is then dropped.
AbilityMalformedStep(text) {
    return RegExMatch(text, "i)^UseAbility\b") ? true : false
}

; "ok" with spec = { entry, hasPoint, x, y, waitMs }, "malformed" (starts with UseAbility but is not valid: unknown name,
; a point that is missing or that is too many, a wrong argument) or "no" (not an ability step). Anchored at both ends.
AbilityParseStep(step, &spec) {
    spec := 0
    if !RegExMatch(step, "i)^UseAbility\s*\(\s*([^,()]+?)((?:\s*,\s*\d{1,9}){0,3})\s*\)$", &m)
        return AbilityMalformedStep(step) ? "malformed" : "no"
    entry := AbilityFind(m[1])
    if !entry
        return "malformed"
    nums := []
    for part in StrSplit(m[2], ",") {
        if (Trim(part) != "")
            nums.Push(Integer(Trim(part)))
    }
    hasPoint := false
    px := 0
    py := 0
    waitMs := 0
    if (nums.Length = 1) {
        waitMs := nums[1]
    } else if (nums.Length >= 2) {
        hasPoint := true
        px := nums[1]
        py := nums[2]
        if (nums.Length = 3)
            waitMs := nums[3]
    }
    if (entry.aim = "point" && !hasPoint)
        return "malformed"
    if (entry.aim = "none" && hasPoint)
        return "malformed"
    if (px > 20000 || py > 20000 || waitMs > 600000)
        return "malformed"
    spec := { entry: entry, hasPoint: hasPoint, x: px, y: py, waitMs: waitMs }
    return "ok"
}
