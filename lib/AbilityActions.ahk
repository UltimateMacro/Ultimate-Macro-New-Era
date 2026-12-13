; UseAbility: the step that fires a tower ability by its hotkey. Catalog and grammar: lib\AbilityCatalog.ahk. Built on the
; guard, deadline and input wrappers of lib\SpatialActions.ahk (SpatialStart, SpatialRunBegin, SpatialKey, SpatialMove,
; SpatialClick, SpatialPause, SpatialLeaveMode): every input goes through them and no wait is unbounded.
;
; KNOWN LIMIT: the hotkey fires the tower NEAREST TO THE CHARACTER whose ability is ready, not a specific one. That is why
; the step carries no tower id: two towers of the same kind compete, and the one closer to the character answers.
;
; There is no visual proof that a no-click ability worked, so the log says "key sent", never "activated".

; Does a placed tower of the right type, level and path exist? Returns "" when yes, else the reason (for the log).
AbilityTowerProblem(entry) {
    global Towers
    placed := 0
    best := 0
    levelOk := 0
    if IsObject(Towers) {
        for towerID, tower in Towers {
            if !SpatialPlaced(tower)
                continue
            if !AbilityTowerMatches(RuntimeTowerType(towerID), entry)
                continue
            placed += 1
            best := Max(best, tower.level)
            if (tower.level < entry.minLevel)
                continue
            levelOk += 1
            if (entry.path = 0 || SpatialTowerPath(tower) = entry.path)
                return ""
        }
    }
    if (placed = 0)
        return "there is no placed " entry.tower " in this run"
    if (levelOk = 0)
        return "no " entry.tower " has the level this ability needs (highest is level " best ", it needs level " entry.minLevel ")"
    return "no " entry.tower " of level " entry.minLevel " or higher is on the " (entry.path = 1 ? "top" : "bottom") " path"
}

; A message of the game that is already on the screen would be read as the answer to the next press: waits for it to go away.
; scope: which messages count (see RuntimeSpatialRejectionReasonIn). false (logged) when one stays: the caller does not press.
AbilityOldMessageGone(entry, scope := "") {
    if WaitForRuntimeSpatialRejectionClear(5500, scope)
        return true
    LogToConsole(entry.label ": an earlier message of the game is still on the screen and would be taken as the answer; the key was not pressed.")
    return false
}

; The same wait for a step with a point. The red-pixel detector cannot tell a red banner from a red object of the map: when
; the wait ends and that detector is the ONLY thing that still reports a message (no image, no text, no stunned), the red is the
; scene, because a message of the game does not last that long. It is said once and the rest of the step is judged without
; that detector. Anything else that stays is a real message: false (logged), and the caller counts a failed try.
AbilityPointPathClear(entry, st) {
    if st.noPixels
        return AbilityOldMessageGone(entry, "no_pixels")
    if WaitForRuntimeSpatialRejectionClear()
        return true
    if (RuntimeSpatialRejectionReasonIn("") = "")
        return true
    if (RuntimeSpatialRejectionReasonIn("no_pixels") = "") {
        st.noPixels := true
        LogToConsole(entry.label ": something reddish stays on the screen and no message is readable, so it is taken as part of the map; the red-pixel detector is ignored for the rest of this step.")
        return true
    }
    LogToConsole(entry.label ": an earlier message of the game is still on the screen and would be taken as the answer; the key was not pressed.")
    return false
}

; One press of an ability that takes no click. The game may say the tower is stunned: that is retried up to 3 presses,
; except for a toggle, which is never pressed twice (a second press would switch it back). Only the stunned message is read
; afterwards, so it is the only one waited for before the press.
AbilityPressFlow(entry, key, st) {
    maxPresses := entry.pressOnce ? 1 : 3
    loop maxPresses {
        if !AbilityOldMessageGone(entry, "stunned")
            return false
        ; An "either" ability may ask for a point after all: the caller leaves that mode.
        st.modeOpen := (entry.aim = "either")
        SpatialKey(key)
        SpatialPause(350)
        if !IsAbilityStunnedMessage() {
            LogToConsole(entry.label ": key sent (" key "). The game gives no confirmation that it worked.")
            return true
        }
        if (A_Index >= maxPresses) {
            if entry.pressOnce
                LogToConsole(entry.label ": key sent but the game reports the tower is stunned; a toggle is not repeated.")
            else
                LogToConsole(entry.label ": the game still reports the tower as stunned after " maxPresses " presses; giving up.")
            return false
        }
        LogToConsole(entry.label ": the game reports the tower as stunned; pressing again (" A_Index "/" maxPresses ").")
        SpatialPause(1500)
    }
    return false
}

; The rejection of a click comes from the server, so it is looked for during a moment and not just once. "" when there is none.
AbilityRejectionAfterClick(st) {
    loop 5 {
        SpatialPause(A_Index = 1 ? 350 : 150)
        reason := RuntimeSpatialRejectionReasonIn(st.noPixels ? "no_pixels" : "")
        if (reason != "")
            return reason
    }
    return ""
}

; Why a try did not end in a click, for the log.
AbilityReasonText(reason) {
    static texts := Map("mode_transition_not_observed", "cooldown, not enough money or stunned?", "ability_stunned", "the tower is stunned",
        "too_much_movement", "too much movement around the point", "cursor_moved", "the cursor was moved away from the point",
        "focus_recovered", "Roblox lost the focus and got it back", "screen_not_read", "the screen could not be read",
        "message_not_gone", "a message of the game stayed on the screen")
    return texts.Has(reason) ? texts[reason] : reason
}

; One try of a point ability: cursor on the point, noise of the scene, key, wait for the placement mode around the point.
; Returns { ok, reason, delta }. st.modeOpen tells whether the key was pressed. ok only when the mode was seen, Roblox kept the
; focus since the first look and the cursor is still on the point: only then may the caller click. A look that is worth nothing
; (AbilityLookError) ends the try.
AbilityPointTry(entry, key, x, y, st, attempt) {
    SpatialMove(x, y, 0)
    SpatialPause(220)
    recovered := SpatialIO.RecoveredCount
    inFront := () => (SpatialCheck(), SpatialIO.RecoveredCount = recovered)
    look := () => AbilityLook(x, y, inFront)
    try {
        noise := AbilityNoise(look, RepositionEvidenceDelta, SpatialPause)
        threshold := AbilityModeThreshold(noise)
        if !AbilityModeReadable(threshold) {
            LogToConsole(entry.label ": try " attempt ", too much movement around the point (noise " noise ", threshold " threshold " of "
                AbilityModeSampleCount() " samples); the key was not pressed.")
            return { ok: false, reason: "too_much_movement", delta: 0 }
        }
        modeBefore := look.Call()
        st.modeOpen := true
        SpatialKey(key)
        deadline := SpatialDeadline(1600, 400)
        mode := AbilityWaitMode(modeBefore, threshold, look, RepositionEvidenceDelta,
            () => RuntimeSpatialRejectionReasonIn(st.noPixels ? "no_pixels" : ""), SpatialPause, () => A_TickCount < deadline)
    } catch AbilityLookError as err {
        LogToConsole(entry.label ": try " attempt ", " AbilityReasonText(err.reason) "; "
            (st.modeOpen ? "the point was not clicked." : "the key was not pressed."))
        return { ok: false, reason: err.reason, delta: 0 }
    }
    if !inFront.Call() {
        mode := { ok: false, reason: "focus_recovered", delta: mode.delta }
    } else if (mode.ok || mode.reason = "mode_transition_not_observed") {
        ; The mode follows the cursor: away from the point, neither seeing it nor missing it means anything.
        MouseGetPos(&cursorX, &cursorY)
        if !AbilityCursorOnPoint(cursorX, cursorY, x, y)
            mode := { ok: false, reason: "cursor_moved", delta: mode.delta }
    }
    LogToConsole(entry.label ": try " attempt ", noise " noise ", threshold " threshold ", delta " mode.delta
        (mode.ok ? ", mode seen." : ", " mode.reason "."))
    return mode
}

; An ability that asks for a point (or an "either" one given a point): key, wait to see the placement mode, ONE click.
; While the mode does not appear (cooldown, no money, stunned) it leaves the mode and tries again, spaced, until the window
; min(cooldown + 10 s, 115 s) ends. During the pause between tries the automatic abilities are free; before any input they are
; locked again, the panel is closed again, the cursor goes back to the point and the tower is checked again, because the
; automatic abilities may have opened a panel or moved the cursor. Every try takes a NEW baseline and a new noise reading; one
; with too much movement to see the mode counts as a try but does not press the key.
; st.modeOpen tells the caller to leave the mode if this ends or aborts with it open.
AbilityPointFlow(entry, key, x, y, st) {
    global canUseAbility, canBeUpgraded
    isEither := (entry.aim = "either")
    deadline := SpatialDeadline(AbilityRetryWindowMs(entry, TimescaleLiveStep()))
    maxAttempts := entry.pressOnce ? 1 : (isEither ? 3 : 40)
    attempt := 0
    lastReason := ""
    while (A_TickCount < deadline && attempt < maxAttempts) {
        SpatialCheck()
        attempt += 1
        if (attempt > 1) {
            canUseAbility := false
            canBeUpgraded := false
            problem := AbilityTowerProblem(entry)
            if (problem != "") {
                LogToConsole(entry.label ": stopped retrying, the tower is no longer available (" problem ").")
                return false
            }
            if !CloseTowerPanelForAbility(entry.label) {
                LogToConsole(entry.label ": the tower panel could not be closed before retrying.")
                return false
            }
        }
        if !AbilityPointPathClear(entry, st) {
            ; A real message that stays costs this try, not the step: it may be gone for the next one.
            lastReason := "message_not_gone"
            if (attempt < maxAttempts) {
                canUseAbility := true
                canBeUpgraded := true
                SpatialPause(2500)
            }
            continue
        }
        mode := AbilityPointTry(entry, key, x, y, st, attempt)
        if mode.ok {
            SpatialClick(x, y)
            reason := AbilityRejectionAfterClick(st)
            if (reason != "") {
                ; The mode may still be open after a rejection: the caller leaves it. No second click.
                LogToConsole(entry.label ": the point " x ", " y " was rejected (" reason "); it was not clicked again.")
                return false
            }
            st.modeOpen := false
            LogToConsole(entry.label ": point clicked at " x ", " y ", no rejection shown.")
            return true
        }
        lastReason := mode.reason
        if st.modeOpen {
            ; The key was pressed. The cancel key also covers a mode that went unseen.
            SpatialLeaveMode()
            st.modeOpen := false
            if (isEither && mode.reason = "mode_transition_not_observed") {
                LogToConsole(entry.label ": key sent (" key "); no placement mode appeared, so it is treated as instantaneous and is not repeated.")
                return true
            }
            if (isEither && mode.reason != "ability_stunned") {
                LogToConsole(entry.label ": key sent (" key ") but the point was not clicked (" AbilityReasonText(mode.reason) "); not repeated.")
                return false
            }
        }
        if (attempt < maxAttempts) {
            canUseAbility := true
            canBeUpgraded := true
            SpatialPause(2500)
        }
    }
    LogToConsole(entry.label ": the ability did not enter placement mode after " attempt " tries (" AbilityReasonText(lastReason) "); nothing was clicked.")
    return false
}

UseAbility(entry, hasPoint := false, x := 0, y := 0, waitMs := 0) {
    global canUseAbility, canBeUpgraded, needtocheckTowerUI, LastOpenedTowerID

    if !IsObject(entry) {
        LogToConsole("Ability step skipped: unknown ability.")
        return false
    }
    label := entry.label
    waitMs := IsNumber(waitMs) ? Max(0, Integer(waitMs)) : 0

    ; Checks first: nothing is sent unless a tower can answer, the key is set and the point is inside the window.
    if (entry.aim = "point" && !hasPoint) {
        LogToConsole(label " skipped: this ability needs a point: UseAbility(" entry.id ", x, y).")
        return false
    }
    if (entry.aim = "none" && hasPoint) {
        LogToConsole(label " skipped: this ability does not take a point.")
        return false
    }
    problem := AbilityTowerProblem(entry)
    if (problem != "") {
        LogToConsole(label " skipped: " problem ".")
        return false
    }
    key := AbilityKey(entry)
    if (key = "") {
        LogToConsole(label " skipped: no key is set for it. Fix the ability to a key in the TDS settings, then enter that key under "
            "Ability keys in Strategy Lab (setting " entry.keyName " in [Hotkeys] of the settings file).")
        return false
    }
    if !SpatialClientSize(&clientW, &clientH) {
        LogToConsole(label " failed: the Roblox window was not found or has no client area; nothing was sent.")
        return false
    }
    if (hasPoint && !SpatialValidPoint(x, y)) {
        LogToConsole(label " failed: the point is not valid or falls outside the Roblox window; nothing was sent.")
        return false
    }
    if !SpatialStart(label)
        return false

    st := { modeOpen: false, noPixels: false }
    ; The wait of the step follows the same rule as a .strat Sleep: 1000 ms or more is game time, shorter is real time.
    realWaitMs := TimescaleStrategySleepMs(waitMs, TimescaleLiveStep())
    SpatialRunBegin(realWaitMs + 30000 + (hasPoint ? AbilityRetryWindowMs(entry, TimescaleLiveStep()) : 0))
    try {
        ; The requested wait is passive and leaves the macro's automatic abilities free (like the wait of CloneTower).
        if (realWaitMs > 0)
            SpatialPause(realWaitMs)

        canUseAbility := false
        canBeUpgraded := false
        if !CloseTowerPanelForAbility(label) {
            LogToConsole(label " failed: the tower panel could not be closed.")
            return false
        }
        if hasPoint
            return AbilityPointFlow(entry, key, x, y, st)
        return AbilityPressFlow(entry, key, st)
    } catch SpatialAbort as stop {
        LogToConsole(label " stopped: " stop.Message ".")
        return false
    } catch Error as err {
        LogToConsole(label " failed with an unexpected error: " err.Message " (" err.What ")")
        return false
    } finally {
        if (st.modeOpen)
            SpatialLeaveMode()
        LastOpenedTowerID := ""
        SpatialRunEnd()
        canUseAbility := true
        canBeUpgraded := true
        needtocheckTowerUI := true
    }
}
