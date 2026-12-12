#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\GameInput.ahk
#Include %A_LineFile%\..\..\..\lib\AbilityCatalog.ahk

; The UseAbility(...) step of the Sandbox replay: what is checked, what is sent and when it gives up. Same rules as the macro
; (lib\AbilityActions.ahk), but every input goes through lib\GameInput.ahk (focus guard first), and the waits and the messages
; of the game are functions of `game`. The mode detector (the looks, the noise and the wait) is the one of
; lib\AbilityCatalog.ahk, shared with the macro. The tests put doubles in all of it.
;
; KNOWN LIMIT, the same as in the macro: the key fires the tower NEAREST TO THE CHARACTER whose ability is ready.
;
; Results are { ok, reason, presses, clicked }. "key_sent_not_verified" comes with ok: the key went out and the game shows
; nothing that proves the ability worked. A lost Roblox is never a result: GameFocusError goes up and ends the run.

; The step as the macro reads it: { entry, hasPoint, x, y, waitMs }, or 0.
ReplayAbilityParse(line) {
    return (AbilityParseStep(line, &spec) = "ok") ? spec : 0
}

; The name that says the type of a tower, as in the macro: the loadout name of its slot, or its id.
ReplayAbilityTowerType(tower, requiredTowers) {
    name := ""
    if (tower.slot >= 1 && tower.slot <= requiredTowers.Length)
        name := Trim(requiredTowers[tower.slot])
    return name != "" ? name : tower.id
}

; "" when a placed tower has the type, the level and the path the ability needs; otherwise the reason.
ReplayAbilityTowerProblem(entry, towers, requiredTowers) {
    placed := false
    levelOk := false
    best := 0
    for , tower in towers {
        if !AbilityTowerMatches(ReplayAbilityTowerType(tower, requiredTowers), entry)
            continue
        placed := true
        best := Max(best, tower.level)
        if (tower.level < entry.minLevel)
            continue
        levelOk := true
        ; Only a bottom purchase is recorded as 2; an upgrade without a path buys the top one, as in the macro.
        path := (tower.path = 2) ? 2 : 1
        if (entry.path = 0 || entry.path = path)
            return ""
    }
    if !placed
        return "ability_tower_not_placed:" entry.tower
    if !levelOk
        return "ability_level_too_low:" entry.tower ":level" best ":needs" entry.minLevel
    return "ability_wrong_path:" entry.tower ":needs_" (entry.path = 1 ? "top" : "bottom")
}

; The key of the macro's settings, read at every use: { key, reason }. Same answer as the macro's AbilityKey; a name that is
; not a keyboard key is refused too, because sending it would do nothing (or click) and the step would still say "key sent".
ReplayAbilityKey(entry, settingsFile) {
    key := entry.defaultKey
    try key := Trim(IniRead(settingsFile, "Hotkeys", entry.keyName, entry.defaultKey))
    if !AbilityKeyValid(key)
        return { key: "", reason: "ability_key_not_set" }
    code := GetKeyVK(key)
    isMouse := (code = 1 || code = 2 || (code >= 4 && code <= 6) || (code >= 0x9C && code <= 0x9F))
    if (code = 0 || isMouse)
        return { key: "", reason: "ability_key_not_usable" }
    return { key: key, reason: "" }
}

; Everything that is decided before anything is sent: { ok, reason, key }. point = client pixels (ignored without a point).
ReplayAbilityCheck(spec, towers, requiredTowers, settingsFile, point, clientW, clientH) {
    problem := ReplayAbilityTowerProblem(spec.entry, towers, requiredTowers)
    if (problem != "")
        return { ok: false, reason: problem, key: "" }
    hotkey := ReplayAbilityKey(spec.entry, settingsFile)
    if (hotkey.key = "")
        return { ok: false, reason: hotkey.reason, key: "" }
    if (clientW < 100 || clientH < 100)
        return { ok: false, reason: "invalid_client_rect", key: "" }
    if (spec.hasPoint && (point.x < 0 || point.y < 0 || point.x >= clientW || point.y >= clientH))
        return { ok: false, reason: "ability_point_outside_client", key: "" }
    return { ok: true, reason: "", key: hotkey.key }
}

; Runs a step that passed ReplayAbilityCheck. `game` is an object of functions:
;   Wait(ms), Now()     time
;   Activate()          brings Roblox to the front or throws GameFocusError
;   Prepare()           leaves no mode and no tower panel open; false when the panel does not close
;   Clear(scope)        waits for an old message (a refusal or "stunned") to go away; false when it stays. scope: "" every message,
;                       "stunned" only that one, "no_pixels" every message except what the red-pixel detector sees
;   Delta(a, b)         how many samples of two looks (AbilityLook) differ
;   Stunned()           the game says the tower is stunned
;   Rejection(scope)    the message on the screen (a refusal or "stunned"), or ""; scope "" or "no_pixels" as in Clear
;   Log(text)
ReplayAbilityRun(spec, key, cancelKey, point, game) {
    if (spec.waitMs > 0)
        game.Wait.Call(spec.waitMs)
    game.Activate.Call()
    st := { presses: 0, clicked: false, modeOpen: false, noPixels: false }
    if !game.Prepare.Call()
        return ReplayAbilityResult(st, false, "ability_stack_not_available")
    try {
        result := spec.hasPoint ? ReplayAbilityAim(spec.entry, key, cancelKey, point, game, st)
            : ReplayAbilityPress(spec.entry, key, game, st)
    } catch as err {
        ; Roblox is not there to receive the cancel key: nothing else goes out.
        if (st.modeOpen && !(err is GameFocusError))
            try ReplayAbilityLeaveMode(cancelKey, st)
        throw err
    }
    if st.modeOpen
        ReplayAbilityLeaveMode(cancelKey, st)
    return result
}

ReplayAbilityResult(st, ok, reason) {
    return { ok: ok, reason: reason, presses: st.presses, clicked: st.clicked }
}

ReplayAbilityLeaveMode(cancelKey, st) {
    GameSendEvent("{" cancelKey "}")
    st.modeOpen := false
}

; No click: one press. Only "stunned" is tried again, and never with a toggle (a second press would switch it back). Only that
; message is read afterwards, so it is the only one waited for: a red object of the map must not hold the press back.
ReplayAbilityPress(entry, key, game, st) {
    maxPresses := entry.pressOnce ? 1 : 3
    while (st.presses < maxPresses) {
        if !game.Clear.Call("stunned")
            return ReplayAbilityResult(st, false, "rejection_not_cleared")
        ; An "either" ability may ask for a point after all: the caller leaves that mode.
        st.modeOpen := (entry.aim = "either")
        GameSendEvent("{" key "}")
        st.presses += 1
        game.Wait.Call(350)
        if !game.Stunned.Call()
            return ReplayAbilityResult(st, true, "key_sent_not_verified")
        game.Log.Call("stunned press=" st.presses "/" maxPresses)
        if (st.presses < maxPresses)
            game.Wait.Call(1500)
    }
    return ReplayAbilityResult(st, false, "ability_stunned")
}

; With a point: cursor there, key, wait to see the placement mode, ONE click. While the mode does not show (cooldown, no money,
; stunned) it leaves the mode and tries again, spaced, until min(cooldown + 10 s, 115 s). A try that could not measure the
; scene does not press the key, but it counts.
; The caller closed the panel for the first try; after each pause it is closed again, because anything may have opened since.
ReplayAbilityAim(entry, key, cancelKey, point, game, st) {
    isEither := (entry.aim = "either")
    maxTries := entry.pressOnce ? 1 : (isEither ? 3 : 40)
    deadline := game.Now.Call() + AbilityRetryWindowMs(entry)
    reason := "ability_mode_not_entered"
    tries := 0
    while (tries < maxTries && game.Now.Call() < deadline) {
        tries += 1
        if (tries > 1 && !game.Prepare.Call())
            return ReplayAbilityResult(st, false, "ability_stack_not_available")
        if !ReplayAbilityPathClear(game, st) {
            ; A real message that stays costs this try, not the step: it may be gone for the next one.
            reason := "rejection_not_cleared"
            if (game.Now.Call() + 2500 >= deadline)
                break
            if (tries < maxTries)
                game.Wait.Call(2500)
            continue
        }
        mode := ReplayAbilityTry(key, point, game, st)
        if mode.ok {
            GameClick()
            st.clicked := true
            rejection := ReplayAbilityRejectionAfterClick(game, st)
            if (rejection != "")
                return ReplayAbilityResult(st, false, rejection)
            st.modeOpen := false
            return ReplayAbilityResult(st, true, "")
        }
        notSeen := (mode.reason = "mode_transition_not_observed")
        reason := notSeen ? "ability_mode_not_entered" : mode.reason
        if st.modeOpen {    ; the key was pressed
            ReplayAbilityLeaveMode(cancelKey, st)
            if (isEither && notSeen)
                return ReplayAbilityResult(st, true, "key_sent_not_verified")
            if (isEither && reason != "ability_stunned")
                return ReplayAbilityResult(st, false, reason)
        }
        if (game.Now.Call() + 2500 >= deadline)
            break
        if (tries < maxTries)
            game.Wait.Call(2500)
    }
    return ReplayAbilityResult(st, false, reason)
}

; The wait for an old message before a try with a point. The red-pixel detector cannot tell a red banner from a red object of the
; map: when the wait ends and that detector is the ONLY thing that still reports a message, the red is the scene (a message of the
; game does not last that long). It is logged once and the rest of the step is judged without that detector. Anything else that
; stays is a real message: false.
ReplayAbilityPathClear(game, st) {
    if st.noPixels
        return game.Clear.Call("no_pixels")
    if game.Clear.Call("")
        return true
    if (game.Rejection.Call("") = "")
        return true
    if (game.Rejection.Call("no_pixels") != "")
        return false
    st.noPixels := true
    game.Log.Call("something reddish stays on the screen and no message is readable: taken as part of the map; the red-pixel detector is ignored for the rest of this step")
    return true
}

; One try: { ok, reason, delta }. ok only when the mode was seen, Roblox kept the focus since the first look and the cursor is
; still on the point. The cursor goes first and every press has its own baseline: moving it, or a wave walking by since the last
; try, is not the mode. st.modeOpen says whether the key was pressed. A look that is worth nothing (AbilityLookError) ends the try.
ReplayAbilityTry(key, point, game, st) {
    GameMove(point.x, point.y, 0)
    game.Wait.Call(220)
    recovered := GameInput.RecoveredCount
    inFront := () => (GameInput.Guard(), GameInput.RecoveredCount = recovered)
    look := () => AbilityLook(point.x, point.y, inFront)
    try {
        noise := AbilityNoise(look, game.Delta, game.Wait)
        threshold := AbilityModeThreshold(noise)
        if !AbilityModeReadable(threshold) {
            game.Log.Call("too much movement around the point noise=" noise " threshold=" threshold " samples=" AbilityModeSampleCount()
                "; the key was not pressed")
            return { ok: false, reason: "ability_too_much_movement", delta: 0 }
        }
        before := look.Call()
        st.modeOpen := true
        GameSendEvent("{" key "}")
        st.presses += 1
        deadline := game.Now.Call() + 1600
        mode := AbilityWaitMode(before, threshold, look, game.Delta, () => game.Rejection.Call(st.noPixels ? "no_pixels" : ""), game.Wait,
            () => game.Now.Call() < deadline)
    } catch AbilityLookError as err {
        game.Log.Call("press=" st.presses " look=" err.reason "; " (st.modeOpen ? "the point was not clicked" : "the key was not pressed"))
        return { ok: false, reason: err.reason, delta: 0 }
    }
    note := ""
    if !inFront.Call() {
        ; Another window was in front since the first look: what was seen is not the game, so it is not clicked.
        mode := { ok: false, reason: "focus_recovered", delta: mode.delta }
    } else if (mode.ok || mode.reason = "mode_transition_not_observed") {
        ; The mode follows the cursor: away from the point, neither seeing it nor missing it means anything.
        MouseGetPos(&cursorX, &cursorY)
        if !AbilityCursorOnPoint(cursorX, cursorY, point.x, point.y) {
            mode := { ok: false, reason: "ability_mode_not_entered", delta: mode.delta }
            note := " (the cursor left the point)"
        }
    }
    game.Log.Call("press=" st.presses " noise=" noise " threshold=" threshold " delta=" mode.delta " mode=" (mode.ok ? "seen" : mode.reason) note)
    return mode
}

; The message comes back from the server, so it is looked for during a moment and not just once.
ReplayAbilityRejectionAfterClick(game, st) {
    loop 5 {
        game.Wait.Call(A_Index = 1 ? 350 : 150)
        rejection := game.Rejection.Call(st.noPixels ? "no_pixels" : "")
        if (rejection != "")
            return rejection
    }
    return ""
}
