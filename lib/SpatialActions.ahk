; Spatial actions of the macro: PursuitPatrol, EnforcerReposition and ActivateEnforcerVan.
; Port of the Strategy Lab macro (1.3.5) into this macro, without its handler registry, without recording and without
; camera pitch recovery. EnforcerReposition follows the Sandbox runner flow (it does not open the target's panel before the
; ability; it confirms the mode by a visual change or by the icon; 5 destination candidates; verification with the widened cone);
; PursuitPatrol keeps the key and panel flow that was already proven in the macro. Depends on lib\SpatialActionContract.ahk
; (state machine), on the Main.ahk functions (waitForTowerUI, AdvancedImageSearch, ReadMessage, getRobloxPos,
; ScaleX/ScaleY, LogToConsole, UpdateTowerIndicator) and on lib\Roblox.ahk (IsRobloxActive, ActivateRoblox).
;
; Rules of this lib:
;  - At the start of each action, IsRobloxActive() || ActivateRoblox(). Before EVERY input (click, move, key) and on
;    every wait iteration SpatialGuard() is consulted: if the strategy stopped or a reload is in progress (RestartLock)
;    SpatialAbort is thrown; if Roblox lost focus, recovering it is attempted once (ActivateRoblox waits <= 1 s) and, if that
;    fails, it aborts too. IsRestarting is NOT checked: in Main.ahk it stays true for the whole game after the Restart button.
;  - Each action has a total deadline (SpatialRunBegin) watched by SpatialCheck, and no wait is infinite.
;  - On abort, or on ANY exception, with the strategy running and a mode possibly open: focus is recovered
;    and, if that works, the cancel key is sent (SpatialLeaveMode). With the strategy stopped or a reload: nothing.
;  - canUseAbility, canBeUpgraded and needtocheckTowerUI are Main.ahk globals: they are declared global where they are assigned and
;    restored in a finally. While only waiting for the ability to be ready, canUseAbility := true (like CloneTower and
;    BrawlerReposition) and it goes back to false before the next input, revalidating the panel state.
;  - An input is never sent outside the Roblox client.
;  - Inputs go only through SpatialClick / SpatialMove / SpatialKey (and SpatialLeaveMode); SpatialIO.Emit replaces them
;    in tests.

class SpatialAbort extends Error {
}

class SpatialIO {
    ; Input substitute (tests): (type, a, b) => ..., with type "click", "move" or "key".
    static Emit := 0
    ; Multiplier for all deadlines and pauses (tests reduce it).
    static TimeScale := 1
    ; A_TickCount limit of the current action (0 = no limit).
    static Deadline := 0
    ; Times the guard found another window in front and recovered Roblox: what was read from the screen between two different values
    ; may not be the game.
    static RecoveredCount := 0
}

; ---------------------------------------------------------------------------------------------------------------
; Guard, deadlines and inputs
; ---------------------------------------------------------------------------------------------------------------

; true only if the strategy is still running, no reload is in progress and Roblox has focus (or focus can be recovered).
SpatialGuard() {
    global RunningStrategy, RestartLock
    if (!RunningStrategy || RestartLock)
        return false
    if !IsRobloxActive() {
        if !ActivateRoblox()
            return false
        SpatialIO.RecoveredCount += 1
    }
    ; ActivateRoblox waits up to 1 s: another thread may have stopped the strategy or started a reload during the wait.
    return (RunningStrategy && !RestartLock) ? true : false
}

SpatialCheck() {
    if (SpatialIO.Deadline && A_TickCount > SpatialIO.Deadline)
        throw SpatialAbort("action time limit reached")
    if !SpatialGuard()
        throw SpatialAbort("strategy stopped, reload in progress or Roblox is not focused")
    ; The guard may have taken a while (recovering focus waits up to 1 s): the total deadline also applies after the wait.
    if (SpatialIO.Deadline && A_TickCount > SpatialIO.Deadline)
        throw SpatialAbort("action time limit reached")
}

; Start of each action: strategy running, no reload and Roblox focused (recovering focus is attempted once).
SpatialStart(label) {
    global RunningStrategy, RestartLock
    if (!RunningStrategy || RestartLock) {
        LogToConsole(label " skipped: the strategy is stopped or a reload is in progress.")
        return false
    }
    if !(IsRobloxActive() || ActivateRoblox()) {
        LogToConsole(label " skipped: Roblox is not focused and could not be focused; no input was sent.")
        return false
    }
    ; Recovering focus waits up to 1 s: the flags are checked again in case another thread stopped the strategy.
    if (!RunningStrategy || RestartLock) {
        LogToConsole(label " skipped: the strategy was stopped or a reload started while focusing Roblox.")
        return false
    }
    return true
}

; Total deadline of the action: SpatialCheck throws SpatialAbort when it is exceeded.
SpatialRunBegin(ms) {
    SpatialIO.Deadline := A_TickCount + Max(1, Round(ms * SpatialIO.TimeScale))
}

SpatialRunEnd() {
    SpatialIO.Deadline := 0
}

SpatialDeadline(ms, floorMs := 0) {
    return A_TickCount + Max(1, Round(Max(floorMs, ms) * SpatialIO.TimeScale))
}

; Pause with guard: an A_TickCount deadline (not a count of slices) and one guard check per slice <= 100 ms.
SpatialPause(ms) {
    SpatialCheck()
    end := A_TickCount + Round(Max(0, ms) * SpatialIO.TimeScale)
    slice := Max(1, Round(100 * SpatialIO.TimeScale))
    while (A_TickCount < end) {
        Sleep(Max(1, Min(slice, end - A_TickCount)))
        SpatialCheck()
    }
}

; Roblox client. getRobloxPos returns no value: validity is judged by w/h > 0.
SpatialClientSize(&w, &h) {
    w := 0
    h := 0
    try getRobloxPos(, , &w, &h)
    return (IsInteger(w) && IsInteger(h) && w > 0 && h > 0)
}

; true if the point falls inside the Roblox client (client coordinates: CoordMode Client).
SpatialInClient(x, y) {
    if !(IsNumber(x) && IsNumber(y))
        return false
    if !SpatialClientSize(&w, &h)
        return false
    return (x >= 0 && y >= 0 && x < w && y < h)
}

; Step coordinates: integers inside the client. sX/sY return empty if there is no Roblox window.
SpatialValidPoint(x, y) {
    return (IsInteger(x) && IsInteger(y) && x >= 0 && y >= 0 && SpatialInClient(x, y))
}

SpatialEmitClick(x, y) {
    if SpatialIO.Emit
        return SpatialIO.Emit.Call("click", x, y)
    Click(x, y)
}

SpatialEmitMove(x, y, speed := "") {
    if SpatialIO.Emit
        return SpatialIO.Emit.Call("move", x, y)
    if (speed != "")
        MouseMove(x, y, speed)
    else
        MouseMove(x, y)
}

SpatialEmitKey(name) {
    if SpatialIO.Emit
        return SpatialIO.Emit.Call("key", name)
    SendEvent("{" name "}")
}

; Every click carries its point (the one just moved to) and is validated against the client: it never clicks "wherever the cursor is",
; because the user may have moved it during the pause or the guard may have changed focus.
SpatialClick(x, y) {
    SpatialCheck()
    if !SpatialInClient(x, y)
        throw SpatialAbort("click without a valid point or outside the Roblox client (" x ", " y ")")
    SpatialEmitClick(x, y)
}

SpatialMove(x, y, speed := "") {
    SpatialCheck()
    if !SpatialInClient(x, y)
        throw SpatialAbort("move outside the Roblox client (" x ", " y ")")
    SpatialEmitMove(x, y, speed)
}

SpatialKey(name) {
    SpatialCheck()
    SpatialEmitKey(name)
}

; Leaves placement/ability mode. Used on abort or on any exception and never throws: with the strategy
; stopped or a reload in progress it sends nothing; if Roblox lost focus it tries to recover it and only sends the key if that works.
; It deliberately skips SpatialCheck: the action deadline is already spent and the mode still has to be closed.
SpatialLeaveMode() {
    global CancelPlacementKey, RunningStrategy, RestartLock
    try {
        if (!RunningStrategy || RestartLock)
            return
        if !(IsRobloxActive() || ActivateRoblox())
            return
        ; Recovering focus waits up to 1 s: if the strategy stopped meanwhile, nothing is sent.
        if (!RunningStrategy || RestartLock)
            return
        SpatialEmitKey(CancelPlacementKey)
    }
}

SpatialLogInfo(event, text, detail := "") {
    try MacroLogWrite("[spatial] " event ": " text (detail != "" ? " | " detail : ""))
}

SpatialLogWarn(event, text, detail := "") {
    try MacroLogWrite("[spatial] WARN " event ": " text (detail != "" ? " | " detail : ""))
}

; true if the step looks like one of these three commands but does not match its exact form (ExecuteStep already tried all three).
SpatialMalformedStep(text) {
    return RegExMatch(text, "i)^(?:PursuitPatrol|EnforcerReposition|ActivateEnforcerVan)\b") ? true : false
}

; ---------------------------------------------------------------------------------------------------------------
; Tower state
; ---------------------------------------------------------------------------------------------------------------

; Strips the single or double quotes around an id, as the Strategy Lab and the runner do.
SpatialUnquoteId(value) {
    id := Trim(String(value))
    if (StrLen(id) >= 2) {
        first := SubStr(id, 1, 1)
        if ((first = Chr(34) || first = Chr(39)) && SubStr(id, -1) = first)
            id := SubStr(id, 2, StrLen(id) - 2)
    }
    return Trim(id)
}

; Towers key for a step id: unquoted; if LoadStrategyFile stored the tower WITH quotes, that one.
SpatialTowerKey(value) {
    global Towers
    id := SpatialUnquoteId(value)
    if !IsObject(Towers) || Towers.Has(id)
        return id
    for quoted in [Chr(34) id Chr(34), Chr(39) id Chr(39)] {
        if Towers.Has(quoted)
            return quoted
    }
    return id
}

; LoadStrategyFile creates each tower at (0, 0) with slot 0 before SpawnTower places it: slot >= 1 = placed.
SpatialPlaced(tower) {
    try return (IsObject(tower) && tower.HasProp("slot") && IsInteger(tower.slot) && Integer(tower.slot) >= 1)
    catch
        return false
}

SpatialNormalizeTower(value) {
    value := RegExReplace(Trim(value), "i)\d+$")
    return StrLower(RegExReplace(value, "[^A-Za-z0-9]"))
}

RuntimeTowerType(towerID) {
    global Towers, requiredTowers

    if IsObject(Towers) && Towers.Has(towerID) {
        try {
            slot := Integer(Towers[towerID].slot)
            slotTowers := StrSplit(requiredTowers, ",")
            if (slot >= 1 && slot <= slotTowers.Length) {
                towerName := Trim(slotTowers[slot])
                if RegExMatch(towerName, "i)^Evolved\s*Enforcer$")
                    return "Enforcer"
                return towerName
            }
        }
    }

    if RegExMatch(towerID, "i)^EvolvedEnforcer\d*$")
        return "Enforcer"
    if RegExMatch(towerID, "i)^Enforcer\d*$")
        return "Enforcer"
    if RegExMatch(towerID, "i)^Brawler\d*$")
        return "Brawler"
    return RegExReplace(towerID, "\d+$", "")
}

IsEnforcerRuntimeTower(towerID) {
    return RegExMatch(RuntimeTowerType(towerID), "i)^Enforcer$")
}

; Path the macro bought on the tower (1 = top, 2 = bottom), 0 if unknown. Towers[id].path is not maintained at
; runtime, which is why this lib keeps its own field.
SpatialTowerPath(tower) {
    return tower.HasOwnProp("spatialPath") ? tower.spatialPath : 0
}

; Called from UpgradeTower right after adding a level. Repeats the criterion UpgradeTower uses to pick the key:
; the bottom path is only bought with path = 2, pathLevel <> 0 and level > pathLevel; everything else is bought on top.
; A tower that is already on the bottom path does not go back to the top one.
SpatialTrackUpgrade(towerID, path, pathLevel) {
    global Towers
    if !IsObject(Towers) || !Towers.Has(towerID)
        return
    tower := Towers[towerID]
    bottom := (path = 2 && pathLevel != 0 && tower.level > pathLevel)
    if (bottom || !(tower.HasOwnProp("spatialPath") && tower.spatialPath = 2))
        tower.spatialPath := bottom ? 2 : 1
}

; Placed Enforcer, level >= 5, on the requested path (1 = Reposition, 2 = SWAT Van).
SpatialEnforcerProvider(towerID, path) {
    global Towers
    if !IsObject(Towers) || !Towers.Has(towerID) || !IsEnforcerRuntimeTower(towerID)
        return false
    tower := Towers[towerID]
    return (SpatialPlaced(tower) && tower.level >= 5 && SpatialTowerPath(tower) = path)
}

; ---------------------------------------------------------------------------------------------------------------
; Visual evidence
; ---------------------------------------------------------------------------------------------------------------

; Destination candidates of a Reposition, like the runner: the requested point and four candidates at +/-5 px. No pitch
; recovery. Points that fall outside the client are dropped.
BuildPlacementTargets(baseX, baseY) {
    rx := Max(2, ScaleX(5))
    ry := Max(2, ScaleY(5))
    targets := []
    for point in [[baseX, baseY], [baseX, baseY - ry], [baseX, baseY + ry], [baseX + rx, baseY], [baseX - rx, baseY]] {
        px := Round(point[1])
        py := Round(point[2])
        if SpatialInClient(px, py)
            targets.Push([px, py])
    }
    return targets
}

; Step of the selection offsets (8 px at 1920x1009).
SpatialSelectionStep(&sx, &sy) {
    sx := 8
    sy := 8
    if SpatialClientSize(&w, &h) {
        sx := Max(3, Round(8 * (w / 1920.0)))
        sy := Max(3, Round(8 * (h / 1009.0)))
    }
}

BuildRuntimeTrackedTowerSelectionTargets(baseX, baseY) {
    ; A tracked coordinate is the ground point. Give likely perspective offsets
    ; enough time to open the panel before widening the search. The third tuple
    ; value is the bounded passive wait after the click. Selection offsets never
    ; mutate authoritative strategy coordinates. Points outside the client are dropped.
    SpatialSelectionStep(&sx, &sy)

    offsets := [
        [0, 0, 560], [0, -4, 560], [0, -6, 560], [0, -2, 500], [0, -8, 500],
        [-1, -4, 420], [1, -4, 420], [-1, -6, 420], [1, -6, 420], [0, -10, 420],
        [0, -1, 340], [0, -3, 340], [0, -5, 340], [0, -7, 340],
        [-2, -5, 320], [2, -5, 320], [-1, 0, 300], [1, 0, 300], [0, 1, 300]
    ]

    targets := []
    for offset in offsets {
        px := Round(baseX + (offset[1] * sx))
        py := Round(baseY + (offset[2] * sy))
        if SpatialInClient(px, py)
            targets.Push([px, py, offset[3]])
    }
    return targets
}

; Destination verification of a Reposition: the moved tower may end up with its 3D model well above and beside
; the accepted ground point (seen in a match: ~30 px sideways and ~70 px up), so the cone is widened as in the runner.
BuildRuntimeMovedTowerVerificationTargets(baseX, baseY) {
    targets := BuildRuntimeTrackedTowerSelectionTargets(baseX, baseY)
    SpatialSelectionStep(&sx, &sy)
    extra := [
        [3, -8, 520], [4, -8, 520], [-3, -8, 460], [-4, -8, 460],
        [3, -10, 500], [4, -10, 500], [-3, -10, 440], [-4, -10, 440],
        [2, -12, 460], [3, -12, 460], [4, -12, 460],
        [0, -12, 440], [0, -14, 420], [2, -14, 420], [4, -14, 420]
    ]
    for offset in extra {
        px := Round(baseX + (offset[1] * sx))
        py := Round(baseY + (offset[2] * sy))
        if SpatialInClient(px, py)
            targets.Push([px, py, offset[3]])
    }
    return targets
}

CaptureRepositionPointEvidence(x, y, radius := 24) {
    evidence := ""
    ratios := [-0.75, -0.35, 0, 0.35, 0.75]
    for yr in ratios {
        for xr in ratios {
            try {
                color := PixelGetColor(Round(x + radius * xr), Round(y + radius * yr), "RGB")
                evidence .= (color & 0xF8F8F8) "|"
            } catch Error {
                evidence .= "x|"
            }
        }
    }
    return evidence
}

CaptureSpatialCursorEvidence(radiusX := 150, radiusY := 105) {
    MouseGetPos(&mouseX, &mouseY)
    evidence := ""
    xRatios := [-0.9, -0.6, -0.3, 0, 0.3, 0.6, 0.9]
    yRatios := [-0.85, -0.4, 0, 0.4, 0.85]
    for yr in yRatios {
        for xr in xRatios {
            try {
                color := PixelGetColor(Round(mouseX + radiusX * xr), Round(mouseY + radiusY * yr), "RGB")
                evidence .= (color & 0xF8F8F8) "|"
            } catch Error {
                evidence .= "x|"
            }
        }
    }
    return evidence
}

RepositionEvidenceDelta(beforeEvidence, afterEvidence) {
    beforeParts := StrSplit(beforeEvidence, "|")
    afterParts := StrSplit(afterEvidence, "|")
    limit := Min(beforeParts.Length, afterParts.Length)
    changed := 0
    loop limit {
        if (beforeParts[A_Index] != afterParts[A_Index])
            changed++
    }
    return changed
}

; Tower panel: false when there is no panel in two consecutive samples.
WaitForTowerUIClosed(timeout := 500) {
    deadline := SpatialDeadline(timeout)
    clearSamples := 0
    while (A_TickCount < deadline) {
        SpatialCheck()
        if waitForTowerUI(, , 60) {
            clearSamples := 0
        } else {
            clearSamples++
            if (clearSamples >= 2)
                return true
        }
        SpatialPause(50)
    }
    return (clearSamples > 0)
}

; Points where a click closes the tower panel (the macro's neutral ground and two free zones in the upper part).
SpatialPanelClosePoints() {
    global unfocusX, unfocusY
    points := []
    if SpatialInClient(ScaleX(unfocusX), ScaleY(unfocusY))
        points.Push([ScaleX(unfocusX), ScaleY(unfocusY)])
    if SpatialClientSize(&w, &h) {
        points.Push([Round(w * 0.60), Round(h * 0.18)])
        points.Push([Round(w * 0.82), Round(h * 0.22)])
    }
    return points
}

; Closes the tower panel BEFORE an ability: cancels any mode with the cancel key and, if the panel remains,
; clicks a neutral point. Only for when no ability or destination mode is open.
CloseTowerPanelForAbility(label := "Ability") {
    global CancelPlacementKey, LastOpenedTowerID, needtocheckTowerUI

    SpatialKey(CancelPlacementKey)
    SpatialPause(30)
    if WaitForTowerUIClosed(120) {
        LastOpenedTowerID := ""
        needtocheckTowerUI := true
        return true
    }

    for point in SpatialPanelClosePoints() {
        SpatialMove(point[1], point[2], 0)
        SpatialClick(point[1], point[2])
        SpatialPause(90)
        if WaitForTowerUIClosed(650) {
            LastOpenedTowerID := ""
            needtocheckTowerUI := true
            SpatialLogInfo("ability_panel_closed", label " closed the tower panel before ability activation",
                "x=" point[1] "; y=" point[2])
            return true
        }
    }
    SpatialLogWarn("ability_panel_stuck", label " could not close the tower panel before ability activation")
    return false
}

; Closes the tower panel ONLY if it is visible and WITHOUT the cancel key: it is the only safe option with the ability or
; destination mode open (the cancel key would leave the mode; with the mode open the panel is normally not even visible, and then
; nothing is done). It is the runner's SLE_CloseTowerPanelIfOpen.
SpatialClosePanelIfOpen(label := "Ability") {
    global LastOpenedTowerID, needtocheckTowerUI

    if !waitForTowerUI(, , 70)
        return true
    for point in SpatialPanelClosePoints() {
        SpatialMove(point[1], point[2], 0)
        SpatialClick(point[1], point[2])
        SpatialPause(90)
        if WaitForTowerUIClosed(650) {
            LastOpenedTowerID := ""
            needtocheckTowerUI := true
            SpatialLogInfo("ability_panel_closed", label " closed the visible tower panel without the cancel key",
                "x=" point[1] "; y=" point[2])
            return true
        }
    }
    SpatialLogWarn("ability_panel_stuck", label " could not close the visible tower panel")
    return false
}

; Neutral state before an icon ability (like the runner's SLE_PrepareGlobalAbilityStack): cancel key, panel
; closed and the cursor parked outside the icon stack. Only used with no mode open.
SpatialPrepareAbilityStack(label := "Ability") {
    global CancelPlacementKey

    SpatialKey(CancelPlacementKey)
    SpatialPause(60)
    if !SpatialClosePanelIfOpen(label)
        return false
    if !SpatialClientSize(&w, &h)
        throw SpatialAbort("Roblox window not found")
    SpatialMove(Round(w * 0.42), Round(h * 0.34), 0)
    SpatialPause(120)
    return true
}

; Looks for the tower panel around a ground point. wide = widened cone (destination verification of a Reposition).
; cancelFirst = close first with the cancel key (only with no mode open); without it, the panel is only closed if visible.
; owner = tower id: if the panel is left open, LastOpenedTowerID becomes that id.
FindRuntimeTowerPanelHit(x, y, timeoutMs := 2200, closeAfter := false, label := "Spatial panel probe", wide := false,
    cancelFirst := true, owner := "") {
    global LastOpenedTowerID

    closed := cancelFirst ? CloseTowerPanelForAbility(label " precondition") : SpatialClosePanelIfOpen(label " precondition")
    if !closed
        return { found: false, x: Round(x), y: Round(y) }

    deadline := SpatialDeadline(timeoutMs, 450)
    targets := wide ? BuildRuntimeMovedTowerVerificationTargets(x, y) : BuildRuntimeTrackedTowerSelectionTargets(x, y)
    for point in targets {
        SpatialCheck()
        if (A_TickCount >= deadline)
            break
        SpatialMove(point[1], point[2], 0)
        SpatialClick(point[1], point[2])
        remaining := Max(0, Round((deadline - A_TickCount) / SpatialIO.TimeScale))
        perTargetTimeout := Min(point[3], Max(140, remaining))
        if waitForTowerUI(, , perTargetTimeout) {
            hit := { found: true, x: point[1], y: point[2] }
            if closeAfter {
                if cancelFirst
                    CloseTowerPanelForAbility(label " cleanup")
                else
                    SpatialClosePanelIfOpen(label " cleanup")
            } else {
                LastOpenedTowerID := owner
            }
            return hit
        }
        SpatialPause(35)
    }
    return { found: false, x: Round(x), y: Round(y) }
}

; LastOpenedTowerID consistent with what is visible: the owner's id if its panel is still open; empty if there is no panel or it is unknown.
; Never throws and never sends inputs.
SpatialSyncPanelState(owner := "") {
    global LastOpenedTowerID, RunningStrategy, RestartLock
    try {
        if (!RunningStrategy || RestartLock || owner = "" || !IsRobloxActive()) {
            LastOpenedTowerID := ""
            return
        }
        LastOpenedTowerID := waitForTowerUI(, , 80) ? owner : ""
    } catch {
        LastOpenedTowerID := ""
    }
}

; ---- rejection messages ----

IsAbilityStunnedMessage() {
    if !SpatialClientSize(&w, &h)
        return false

    try {
        x1 := Round(w * 0.2)
        y1 := Round(h * 0.18)
        x2 := Round(w * 0.7)
        y2 := Round(h * 0.3)
        if FileExist(A_WorkingDir "/Resources/stunned.png")
            && ImageSearch(&fx, &fy, x1, y1, x2, y2, "*Trans000000 *50 " A_WorkingDir "/Resources/stunned.png")
            return true
        return ReadMessage(["error", "cannot", "activated", "while", "stunned"])
    } catch Error {
        return false
    }
}

IsTargetTowerMoveRejected() {
    if !SpatialClientSize(&w, &h)
        return false

    try {
        x1 := Round(w * 0.2)
        y1 := Round(h * 0.18)
        x2 := Round(w * 0.7)
        y2 := Round(h * 0.3)
        if FileExist(A_WorkingDir "/Resources/cannot_be_moved_there.png")
            && ImageSearch(&fx, &fy, x1, y1, x2, y2, "*Trans000000 *50 " A_WorkingDir "/Resources/cannot_be_moved_there.png")
            return true
        return ReadMessage(, "(?:cannot|can.?t|cant).*(?:move|reposition).*(?:tower|there|this)")
    } catch Error {
        return false
    }
}

; skipPixels: judge by the images and the text only. A UseAbility step passes it once it knows that something reddish
; is part of the scene (see AbilityOldMessageGone); every other caller keeps the default.
IsPlacementExplicitlyRejected(skipPixels := false) {
    if !SpatialClientSize(&w, &h)
        return false

    x1 := Round(w * 0.2)
    y1 := Round(h * 0.18)
    x2 := Round(w * 0.7)
    y2 := Round(h * 0.3)
    try {
        blockedByImage := false
        for fileName in ["cannot_place_here.png", "cannot_place_here_v2.png", "cannot_place_here_v3.png"] {
            imagePath := A_WorkingDir "/Resources/" fileName
            if !FileExist(imagePath)
                continue
            if ImageSearch(&fx, &fy, x1, y1, x2, y2, "*Trans000000 *55 " imagePath) {
                blockedByImage := true
                break
            }
        }
        if blockedByImage || (!skipPixels && PlacementRejectionRedBannerVisible())
            return true

        return ReadMessage(,
            "(?:cannot|can.?t|cant)\s+(?:place|put)(?:\s+(?:the|this|a|an|unit|tower))?\s+(?:here|there)"
            . "|(?:this|that)\s+(?:spot|space|area)\s+(?:is\s+)?(?:blocked|invalid)"
            . "|(?:no|not\s+enough)\s+(?:space|room)")
    } catch Error {
        return false
    }
}

PlacementRejectionRedBannerVisible() {
    ; Native PixelSearch keeps explicit rejection detection cheap enough for
    ; tight spatial state-machine polling. Requiring red hits in separated left
    ; and right portions of the upper-center message band preserves the old
    ; wide-banner guard without thousands of PixelGetColor calls.
    if !SpatialClientSize(&w, &h)
        return false

    top := Round(h * 0.24)
    bottom := Round(h * 0.34)
    leftA := Round(w * 0.40)
    rightA := Round(w * 0.50)
    leftB := Round(w * 0.52)
    rightB := Round(w * 0.62)
    targetRed := 0xD30A10
    variation := 70

    try {
        if !PixelSearch(&lx, &ly, leftA, top, rightA, bottom, targetRed, variation)
            return false
        return PixelSearch(&rx, &ry, leftB, top, rightB, bottom, targetRed, variation)
    } catch Error {
        return false
    }
}

RuntimeSpatialRejectionReason() {
    return RuntimeSpatialRejectionReasonIn("")
}

; scope "" is every message; "stunned" only the stunned one; "no_pixels" every message except what the red-pixel detector sees.
RuntimeSpatialRejectionReasonIn(scope) {
    if (scope = "stunned")
        return IsAbilityStunnedMessage() ? "ability_stunned" : ""
    if IsTargetTowerMoveRejected()
        return "cannot_be_moved_there"
    if IsPlacementExplicitlyRejected(scope = "no_pixels")
        return "cannot_place_here"
    if IsAbilityStunnedMessage()
        return "ability_stunned"
    return ""
}

WaitForRuntimeSpatialRejectionClear(timeoutMs := 5500, scope := "") {
    deadline := SpatialDeadline(timeoutMs, 500)
    while (A_TickCount < deadline) {
        SpatialCheck()
        if (RuntimeSpatialRejectionReasonIn(scope) = "")
            return true
        SpatialPause(120)
    }
    return false
}

LogRuntimeSpatialPhase(action, detail := "") {
    LogToConsole("[" action.label "] " action.phase (detail != "" ? " - " detail : ""))
}

; ---------------------------------------------------------------------------------------------------------------
; Ability icons
; ---------------------------------------------------------------------------------------------------------------

; Looks for an ability's "ready" icon in the left-hand stack of the screen.
;  profile "runner" (Enforcer and SWAT Van): the same region, scales and threshold as the Sandbox runner (SLE_FindReadyAbilityIcon):
;    x 0 to 13 % of the width, y 20 to 82 % of the height, scales 0.62-1.45 and a "success" result with score >= 0.68.
;  profile "legacy" (PursuitPatrol): the macro's original search, the one already proven in a match.
FindReadyEnforcerAbilityIcon(fileName, profile := "runner") {
    none := { found: false, x: 0, y: 0, w: 0, h: 0, score: 0 }
    if !SpatialClientSize(&w, &h)
        return none
    imagePath := "Resources/" fileName
    if !FileExist(A_WorkingDir "/" imagePath)
        return none
    try {
        if (profile = "legacy") {
            res := AdvancedImageSearch(imagePath, 0, Round(h * 0.28), Round(w * 0.24), Round(h * 0.50), 0.65, 1.35)
            minScore := 0.72
            needSuccess := false
        } else {
            top := Round(h * 0.20)
            res := AdvancedImageSearch(imagePath, 0, top, Round(w * 0.13), Max(1, Round(h * 0.82) - top), 0.62, 1.45, 0.05)
            minScore := 0.68
            needSuccess := true
        }
        if IsObject(res) && res.HasProp("score") && res.score >= minScore
            && (!needSuccess || (res.HasProp("status") && res.status = "success")) {
            rw := (res.HasProp("w") && res.w > 0) ? res.w : ScaleX(60)
            rh := (res.HasProp("h") && res.h > 0) ? res.h : ScaleY(80)
            ; AdvImageSearch returns the match center. Legacy ImageSearch returns
            ; the top-left and has no w/h contract, so normalize that one case.
            clickX := res.HasProp("w") ? res.x : Round(res.x + rw / 2)
            clickY := res.HasProp("h") ? res.y : Round(res.y + rh / 2)
            backend := res.HasProp("backend") ? res.backend : "unknown"
            scale := res.HasProp("scale") ? res.scale : 1
            SpatialLogInfo("ability_icon_vision", "Ability icon found",
                "template=" fileName "; backend=" backend "; score=" res.score "; x=" clickX "; y=" clickY
                "; scale=" scale)
            return { found: true, x: clickX, y: clickY, w: rw, h: rh, score: res.score, backend: backend, scale: scale }
        }
    } catch Error as err {
        SpatialLogWarn("ability_icon_search_failed", "Could not search ability icon",
            "file=" fileName "; error=" err.Message)
    }
    return none
}

SpatialProbeIcon(box, fileName, profile) {
    box.hit := FindReadyEnforcerAbilityIcon(fileName, profile)
    return box.hit.found
}

; PASSIVE wait for something to be ready (isReady.Call() returns true). It only waits: meanwhile the macro's abilities
; (UseAbilities) stay free, as in CloneTower and BrawlerReposition, and as soon as it appears they are blocked again, before
; any input. Returns { ok, waited }: waited = true if UseAbilities may have touched the panels during the wait and the state
; must be revalidated before continuing.
SpatialWaitReady(isReady, timeoutMs, pollMs := 250) {
    global canUseAbility
    deadline := SpatialDeadline(timeoutMs, 1000)
    released := false
    while (A_TickCount < deadline) {
        SpatialCheck()
        if isReady.Call() {
            canUseAbility := false
            return { ok: true, waited: released }
        }
        if !released {
            canUseAbility := true
            released := true
        }
        SpatialPause(pollMs)
    }
    canUseAbility := false
    return { ok: false, waited: released }
}

; Waits for the icon to be ready and returns it. If it had to wait (UseAbilities may have opened or closed panels), it calls
; revalidate (returns true if the state is correct again) and searches again before accepting the icon.
SpatialAwaitReadyIcon(fileName, timeoutMs, label, profile, revalidate) {
    deadline := SpatialDeadline(timeoutMs, 1000)
    notFound := { found: false, x: 0, y: 0, w: 0, h: 0, score: 0 }
    box := { hit: notFound }
    probe := SpatialProbeIcon.Bind(box, fileName, profile)
    while (A_TickCount < deadline) {
        SpatialCheck()
        remaining := Max(0, Round((deadline - A_TickCount) / SpatialIO.TimeScale))
        waited := SpatialWaitReady(probe, remaining, 350)
        if !waited.ok
            break
        if !waited.waited
            return box.hit
        if !revalidate.Call()
            return notFound
        again := FindReadyEnforcerAbilityIcon(fileName, profile)
        if again.found
            return again
    }
    SpatialLogWarn("ability_icon_timeout", label " ready icon was not found before timeout",
        "file=" fileName "; timeout_ms=" timeoutMs)
    return notFound
}

WaitForEnforcerAbilityIconToChange(fileName, timeoutMs := 1800) {
    deadline := SpatialDeadline(timeoutMs, 300)
    while (A_TickCount < deadline) {
        SpatialCheck()
        if !FindReadyEnforcerAbilityIcon(fileName).found
            return true
        SpatialPause(120)
    }
    return false
}

FindReadyPursuitPatrolIcon() {
    return FindReadyEnforcerAbilityIcon("pursuit_patrol_ready.png", "legacy")
}

; Returns { ok, waited } (see SpatialWaitReady).
WaitForPursuitPatrolReady(timeoutMs := 25000) {
    return SpatialWaitReady(() => FindReadyPursuitPatrolIcon().found, timeoutMs, 250)
}

; ---------------------------------------------------------------------------------------------------------------
; Evidence waits
; ---------------------------------------------------------------------------------------------------------------

WaitForRuntimeSpatialModeTransition(beforeEvidence, timeoutMs := 1100, minimumDelta := 5) {
    deadline := SpatialDeadline(timeoutMs, 400)
    while (A_TickCount < deadline) {
        SpatialCheck()
        rejection := RuntimeSpatialRejectionReason()
        if (rejection != "")
            return { ok: false, reason: rejection, panelOpened: false, delta: 0 }
        if waitForTowerUI(, , 70)
            return { ok: false, reason: "ability_mode_not_entered", panelOpened: true, delta: 0 }
        delta := RepositionEvidenceDelta(beforeEvidence, CaptureSpatialCursorEvidence())
        if (delta >= minimumDelta)
            return { ok: true, reason: "", panelOpened: false, delta: delta }
        SpatialPause(100)
    }
    return { ok: false, reason: "mode_transition_not_observed", panelOpened: false, delta: 0 }
}

WaitForRuntimeLocationModeTransition(beforeEvidence, timeoutMs := 1400, minimumDelta := 5) {
    ; Pursuit Patrol keeps the normal tower panel visible while its map-location
    ; placement overlay is active. Detect the overlay by cursor/area change and
    ; treat panel visibility as neutral rather than as ordinary-panel failure.
    deadline := SpatialDeadline(timeoutMs, 400)
    bestDelta := 0
    while (A_TickCount < deadline) {
        SpatialCheck()
        rejection := RuntimeSpatialRejectionReason()
        if (rejection != "")
            return { ok: false, reason: rejection, panelOpened: waitForTowerUI(, , 70), delta: bestDelta }
        delta := RepositionEvidenceDelta(beforeEvidence, CaptureSpatialCursorEvidence())
        bestDelta := Max(bestDelta, delta)
        if (delta >= minimumDelta)
            return { ok: true, reason: "", panelOpened: waitForTowerUI(, , 70), delta: delta }
        SpatialPause(100)
    }
    return { ok: false, reason: "mode_transition_not_observed", panelOpened: waitForTowerUI(, , 70), delta: bestDelta }
}

WaitForRuntimePursuitPatrolEvidence(destX, destY, destinationBefore, timeoutMs := 3600) {
    deadline := SpatialDeadline(timeoutMs, 1200)
    bestDelta := 0
    readyChanged := false
    consecutive := 0
    while (A_TickCount < deadline) {
        SpatialCheck()
        rejection := RuntimeSpatialRejectionReason()
        if (rejection != "")
            return { ok: false, rejection: rejection, destinationDelta: bestDelta, readyChanged: readyChanged }
        if !FindReadyPursuitPatrolIcon().found
            readyChanged := true
        delta := RepositionEvidenceDelta(destinationBefore, CaptureRepositionPointEvidence(destX, destY, 60))
        bestDelta := Max(bestDelta, delta)
        if (readyChanged && delta >= 5) {
            consecutive++
            if (consecutive >= 2)
                return { ok: true, rejection: "", destinationDelta: delta, readyChanged: true }
        } else {
            consecutive := 0
        }
        SpatialPause(150)
    }
    return { ok: false, rejection: "", destinationDelta: bestDelta, readyChanged: readyChanged }
}

WaitForRuntimeRepositionEvidence(oldX, oldY, destX, destY, oldBefore, destBefore, timeoutMs := 4200) {
    deadline := SpatialDeadline(timeoutMs, 900)
    consecutive := 0
    bestOldDelta := 0
    bestDestinationDelta := 0
    while (A_TickCount < deadline) {
        SpatialCheck()
        rejection := RuntimeSpatialRejectionReason()
        if (rejection != "")
            return { ok: false, rejection: rejection, panelOpened: false, originDelta: bestOldDelta,
                destinationDelta: bestDestinationDelta }
        if waitForTowerUI(, , 70)
            return { ok: false, rejection: "", panelOpened: true, originDelta: bestOldDelta,
                destinationDelta: bestDestinationDelta }

        oldDelta := RepositionEvidenceDelta(oldBefore, CaptureRepositionPointEvidence(oldX, oldY))
        destinationDelta := RepositionEvidenceDelta(destBefore, CaptureRepositionPointEvidence(destX, destY))
        bestOldDelta := Max(bestOldDelta, oldDelta)
        bestDestinationDelta := Max(bestDestinationDelta, destinationDelta)
        if (oldDelta >= 5 && destinationDelta >= 5) {
            consecutive++
            if (consecutive >= 2)
                return { ok: true, rejection: "", panelOpened: false, originDelta: oldDelta,
                    destinationDelta: destinationDelta }
        } else {
            consecutive := 0
        }
        SpatialPause(150)
    }
    return { ok: false, rejection: "", panelOpened: false, originDelta: bestOldDelta,
        destinationDelta: bestDestinationDelta }
}

; Picks the helicopter's target with the "Select Tower" mode ALREADY open: tries bounded selection candidates around
; the ground point and accepts the first one that changes the screen (the runner's SLE_SelectTrackedAbilityTarget). If the
; normal tower panel opens, the click did not enter the mode: failure. It never opens the target's panel before the ability.
SpatialSelectTrackedTarget(targetId, baseX, baseY, action, timeoutMs := 5200) {
    deadline := SpatialDeadline(timeoutMs, 1000)
    SpatialActionSelectTarget(action, "tracked_target=" targetId)
    LogRuntimeSpatialPhase(action, "target=" targetId)

    for point in BuildRuntimeTrackedTowerSelectionTargets(baseX, baseY) {
        SpatialCheck()
        remaining := deadline - A_TickCount
        if (remaining <= 0)
            break
        SpatialMove(point[1], point[2], 0)
        SpatialPause(120)
        baseline := CaptureSpatialCursorEvidence()
        SpatialClick(point[1], point[2])
        transition := WaitForRuntimeSpatialModeTransition(baseline,
            Min(900, Max(420, Round(remaining / SpatialIO.TimeScale))))
        if transition.ok {
            SpatialActionConfirmTarget(action, true, false, false,
                "tracked_target_hit=" point[1] "," point[2] "; ui_delta=" transition.delta)
            SpatialLogInfo("ability_target_confirmed", "Target accepted", "id=" targetId "; hit=" point[1] "," point[2]
                "; ui_delta=" transition.delta)
            return { ok: true, x: point[1], y: point[2], reason: "" }
        }
        if transition.panelOpened {
            SpatialActionConfirmTarget(action, false, true, false, "ordinary_tower_panel_opened")
            return { ok: false, x: point[1], y: point[2], reason: "ordinary_tower_panel_opened" }
        }
        if (transition.reason != "" && transition.reason != "mode_transition_not_observed"
            && transition.reason != "ability_mode_not_entered") {
            SpatialActionConfirmTarget(action, false, false, true, transition.reason)
            return { ok: false, x: point[1], y: point[2], reason: transition.reason }
        }
        SpatialPause(40)
    }

    SpatialActionConfirmTarget(action, false, false, false, "tracked_target_not_confirmed")
    return { ok: false, x: Round(baseX), y: Round(baseY), reason: "tracked_target_not_confirmed" }
}

; Tries the destination candidates one by one (the requested point and +/-5 px). No pitch recovery. It NEVER closes the panel with
; the cancel key: that would leave the destination mode just opened; the panel is only closed if visible (SpatialClosePanelIfOpen).
; On success returns { ok, x, y (accepted ground), hitX, hitY (click point that really opens the moved tower's panel) }.
TryRepositionDestination(towerID, oldX, oldY, baseX, baseY, oldBefore, label, action) {
    targets := BuildPlacementTargets(baseX, baseY)
    if (targets.Length = 0) {
        SpatialActionFail(action, "destination_outside_client")
        return { ok: false, x: baseX, y: baseY, hitX: baseX, hitY: baseY, reason: "destination_outside_client" }
    }

    for target in targets {
        px := target[1]
        py := target[2]

        if !WaitForRuntimeSpatialRejectionClear() {
            SpatialActionFail(action, "rejection_not_cleared")
            LogToConsole(label " failed: the previous rejection message did not clear.")
            return { ok: false, x: baseX, y: baseY, hitX: baseX, hitY: baseY, reason: "rejection_not_cleared" }
        }
        if !SpatialClosePanelIfOpen(label " destination attempt") {
            SpatialActionFail(action, "tower_panel_stuck")
            return { ok: false, x: baseX, y: baseY, hitX: baseX, hitY: baseY, reason: "tower_panel_stuck" }
        }

        destinationBefore := CaptureRepositionPointEvidence(px, py)
        attempt := SpatialActionBeginAttempt(action, px, py)
        LogToConsole("[" label "] Trying destination " px ", " py " (attempt " attempt.index ")")
        SpatialLogInfo("spatial_attempt_start", label " destination attempt",
            "tower=" towerID "; attempt=" attempt.index "; x=" px "; y=" py)
        SpatialMove(px, py)
        SpatialPause(300)
        SpatialActionSelectDestination(action, attempt, "candidate=" px "," py)
        LogRuntimeSpatialPhase(action, "attempt=" attempt.index)
        SpatialClick(px, py)
        SpatialActionWaitForSettle(action, "post_destination_settle")
        LogRuntimeSpatialPhase(action, "attempt=" attempt.index)
        SpatialPause(750)
        if !SpatialClientSize(&clientW, &clientH)
            throw SpatialAbort("Roblox window not found")
        SpatialMove(Round(clientW * 0.18), Round(clientH * 0.36), 0)
        evidence := WaitForRuntimeRepositionEvidence(oldX, oldY, px, py, oldBefore, destinationBefore)

        if (evidence.rejection != "") {
            SpatialActionRejectAttempt(action, attempt, evidence.rejection)
            LogToConsole("[" label "] Destination rejected: " evidence.rejection)
            SpatialLogWarn("spatial_attempt_rejected", label " destination rejected",
                "tower=" towerID "; attempt=" attempt.index "; x=" px "; y=" py "; reason=" evidence.rejection)
        } else if evidence.panelOpened {
            SpatialActionRejectAttempt(action, attempt, "ordinary_tower_panel_opened")
            SpatialActionFail(action, "ability_mode_not_entered")
            return { ok: false, x: px, y: py, hitX: px, hitY: py, reason: "ability_mode_not_entered" }
        } else if evidence.ok {
            ; The mode has already ended (the tower moved): verify with the widened cone and WITHOUT the cancel key.
            destinationHit := FindRuntimeTowerPanelHit(px, py, 5200, true, label " destination verify", true, false)
            destinationPanel := destinationHit.found
            originHit := FindRuntimeTowerPanelHit(oldX, oldY, 900, true, label " origin verify", false, false)
            originPanel := originHit.found
            verified := SpatialActionVerifyAttempt(action, attempt, {
                destinationAccepted: true,
                originRegionChanged: evidence.originDelta >= 5,
                destinationRegionChanged: evidence.destinationDelta >= 5,
                destinationPanelConfirmed: destinationPanel,
                originPanelConfirmed: originPanel,
                explicitRejection: false
            })
            SpatialLogInfo("spatial_positive_verify", label " positive movement verification",
                "tower=" towerID "; old_delta=" evidence.originDelta "; destination_delta="
                evidence.destinationDelta "; destination_panel=" destinationPanel "; destination_hit="
                destinationHit.x "," destinationHit.y "; origin_panel=" originPanel "; confirmed=" verified)
            if verified
                return { ok: true, x: px, y: py, hitX: destinationHit.x, hitY: destinationHit.y, reason: "" }
            SpatialActionFail(action, "destination_not_confirmed")
            return { ok: false, x: px, y: py, hitX: px, hitY: py, reason: "destination_not_confirmed" }
        } else {
            SpatialActionVerifyAttempt(action, attempt, {
                destinationAccepted: false,
                originRegionChanged: evidence.originDelta >= 5,
                destinationRegionChanged: evidence.destinationDelta >= 5,
                destinationPanelConfirmed: false,
                originPanelConfirmed: false,
                explicitRejection: false
            })
            SpatialActionFail(action, "destination_not_confirmed")
            LogToConsole("[" label "] Target did not move; refusing false success.")
            return { ok: false, x: px, y: py, hitX: px, hitY: py, reason: "destination_not_confirmed" }
        }
    }

    SpatialActionFail(action, "destination_rejected")
    LogToConsole(label " reposition failed after bounded placement recovery.")
    return { ok: false, x: baseX, y: baseY, hitX: baseX, hitY: baseY, reason: "destination_rejected" }
}

SpatialPatrolKey() {
    global SettingsFile
    key := Trim(IniRead(SettingsFile, "Hotkeys", "PursuitPatrol", "U"))
    return RegExMatch(key, "^[^\s{}]+$") ? key : ""
}

; ---------------------------------------------------------------------------------------------------------------
; The three actions
; ---------------------------------------------------------------------------------------------------------------

; Total deadlines per action: Patrol 60 s; Reposition 150 s; Van = its wait + 110 s.

PursuitPatrol(towerId, x, y) {
    global Towers, canUseAbility, canBeUpgraded, needtocheckTowerUI

    towerId := SpatialTowerKey(towerId)
    if !SpatialClientSize(&clientW, &clientH) {
        LogToConsole("Pursuit Patrol failed: the Roblox window was not found or has no client area (minimized?); the destination was scaled against it, so nothing was sent.")
        return false
    }
    if !SpatialValidPoint(x, y) {
        LogToConsole("Pursuit Patrol failed: the destination coordinates are not valid or fall outside the Roblox window.")
        return false
    }
    if !IsObject(Towers) || !Towers.Has(towerId) {
        LogToConsole("Pursuit Patrol failed: tower " towerId " was not found.")
        return false
    }
    if !SpatialPlaced(Towers[towerId]) {
        LogToConsole("Pursuit Patrol failed: tower " towerId " has not been placed yet.")
        return false
    }
    if (SpatialNormalizeTower(RuntimeTowerType(towerId)) != SpatialNormalizeTower("Pursuit")) {
        LogToConsole("Pursuit Patrol requires a Pursuit tower.")
        return false
    }
    patrolKey := SpatialPatrolKey()
    if (patrolKey = "") {
        LogToConsole("Pursuit Patrol failed: the Pursuit Patrol key in Settings is not valid.")
        return false
    }
    if !SpatialStart("Pursuit Patrol")
        return false

    modeOpen := false
    panelConfirmed := false      ; true only while the open panel is, confirmed, the source tower's
    SpatialRunBegin(60000)
    canUseAbility := false
    canBeUpgraded := false
    try {
        sourceX := Towers[towerId].x
        sourceY := Towers[towerId].y
        sourceHit := FindRuntimeTowerPanelHit(sourceX, sourceY, 3200, false, "Pursuit Patrol source", false, true, towerId)
        if !sourceHit.found {
            LogToConsole("Pursuit Patrol failed: source tower panel was not confirmed.")
            return false
        }
        ; During the passive wait the macro's abilities stay free and may open or close panels: until revalidated,
        ; the open panel is not attributed to this tower (panelConfirmed stays false).
        ready := WaitForPursuitPatrolReady(25000)
        if !ready.ok {
            LogToConsole("Pursuit Patrol failed: Patrol stayed on cooldown or its ready icon was not found.")
            return false
        }
        if ready.waited {
            ; UseAbilities may have opened or closed panels during the passive wait: the source panel is confirmed again.
            sourceHit := FindRuntimeTowerPanelHit(sourceX, sourceY, 3200, false, "Pursuit Patrol source revalidation",
                false, true, towerId)
            if !sourceHit.found {
                LogToConsole("Pursuit Patrol failed: source tower panel was lost while waiting for the ready icon.")
                return false
            }
            if !FindReadyPursuitPatrolIcon().found {
                LogToConsole("Pursuit Patrol failed: the ready icon was lost after revalidating the source panel.")
                return false
            }
        }
        panelConfirmed := true

        action := SpatialActionBegin("select-location", "Pursuit Patrol", towerId, towerId)
        SpatialMove(x, y, 0)
        SpatialPause(220)
        ; Keep cursor pixels in the baseline so a cursor move alone can never
        ; satisfy the destination-change success requirement.
        destinationBefore := CaptureRepositionPointEvidence(x, y, 60)
        modeBefore := CaptureSpatialCursorEvidence()
        SpatialActionPrepare(action, "source_selected_and_patrol_ready")
        LogRuntimeSpatialPhase(action, "source=" towerId "; destination=" x "," y)

        modeOpen := true
        SpatialKey(patrolKey)
        SpatialActionActivate(action, "patrol_key_sent")
        LogRuntimeSpatialPhase(action, "key=" patrolKey)
        mode := WaitForRuntimeLocationModeTransition(modeBefore, 1600)
        if !SpatialActionConfirmAbilityMode(action, mode.ok, false, "location_ui_delta=" mode.delta) {
            LogToConsole("Pursuit Patrol failed: location placement mode was not observed.")
            return false
        }
        LogRuntimeSpatialPhase(action, "ui delta=" mode.delta "; panel_visible=" mode.panelOpened)

        SpatialActionSelectTarget(action, "source_preselected=" towerId)
        SpatialActionConfirmTarget(action, true, false, false, "pursuit_source_selection_accepted")
        SpatialActionEnterDestinationMode(action, "patrol_location_mode_observed")
        LogRuntimeSpatialPhase(action)

        attempt := SpatialActionBeginAttempt(action, x, y)
        SpatialMove(x, y, 0)
        SpatialPause(250)
        SpatialActionSelectDestination(action, attempt, "patrol_destination=" x "," y)
        LogRuntimeSpatialPhase(action, "attempt=" attempt.index)
        SpatialClick(x, y)
        SpatialActionWaitForSettle(action, "waiting_for_patrol_arrival_and_cooldown")
        LogRuntimeSpatialPhase(action, "attempt=" attempt.index)
        SpatialPause(300)

        evidence := WaitForRuntimePursuitPatrolEvidence(x, y, destinationBefore, 3600)
        if (evidence.rejection != "") {
            SpatialActionRejectAttempt(action, attempt, evidence.rejection)
            SpatialActionFail(action, evidence.rejection)
            LogToConsole("Pursuit Patrol failed: " evidence.rejection ".")
            return false
        }
        ; Without evidence.ok (two consecutive samples with a change at the destination and the icon on cooldown) it is not confirmed: the
        ; historical maximum delta plus the icon change are not enough.
        if !evidence.ok {
            SpatialActionFail(action, "destination_not_confirmed")
            LogToConsole("Pursuit Patrol failed: destination/cooldown evidence was not confirmed (not sustained over two samples).")
            return false
        }
        verified := SpatialActionVerifyAttempt(action, attempt, {
            destinationAccepted: evidence.readyChanged,
            destinationRegionChanged: evidence.destinationDelta >= 5,
            abilityStateChanged: evidence.readyChanged,
            explicitRejection: false
        })
        SpatialLogInfo("pursuit_patrol_positive_verify", "Pursuit Patrol positive verification",
            "source=" towerId "; destination=" x "," y "; destination_delta=" evidence.destinationDelta
            "; cooldown_transition=" evidence.readyChanged "; confirmed=" verified)
        if !verified {
            SpatialActionFail(action, "destination_not_confirmed")
            LogToConsole("Pursuit Patrol failed: destination/cooldown evidence was not confirmed.")
            return false
        }

        modeOpen := false
        LogToConsole("Successfully moved Pursuit patrol area for " towerId " to " x ", " y ".")
        return true
    } catch SpatialAbort as stop {
        LogToConsole("Pursuit Patrol stopped: " stop.Message ".")
        return false
    } catch Error as err {
        LogToConsole("Pursuit Patrol failed with an unexpected error: " err.Message " (" err.What ")")
        return false
    } finally {
        if (modeOpen)
            SpatialLeaveMode()
        SpatialSyncPanelState(panelConfirmed ? towerId : "")
        SpatialRunEnd()
        canUseAbility := true
        canBeUpgraded := true
        needtocheckTowerUI := true
    }
}

EnforcerReposition(sourceID, targetID, x, y) {
    global Towers, LastOpenedTowerID
    global canUseAbility, canBeUpgraded, needtocheckTowerUI

    sourceID := SpatialTowerKey(sourceID)
    targetID := SpatialTowerKey(targetID)
    if !SpatialClientSize(&clientW, &clientH) {
        LogToConsole("Enforcer Reposition failed: the Roblox window was not found or has no client area (minimized?); the destination was scaled against it, so nothing was sent.")
        return false
    }
    if !SpatialValidPoint(x, y) {
        LogToConsole("Enforcer Reposition failed: the destination coordinates are not valid or fall outside the Roblox window.")
        return false
    }
    if !IsObject(Towers) || !Towers.Has(sourceID) || !Towers.Has(targetID) {
        LogToConsole("Enforcer Reposition failed: source or target tower is missing.")
        return false
    }
    if !SpatialPlaced(Towers[targetID]) {
        LogToConsole("Enforcer Reposition failed: target tower " targetID " has not been placed yet.")
        return false
    }
    if !SpatialEnforcerProvider(sourceID, 1) {
        LogToConsole("Enforcer Reposition requires a placed top-path Enforcer at level 5 or higher.")
        return false
    }
    if !SpatialStart("Enforcer Reposition")
        return false

    modeOpen := false
    SpatialRunBegin(150000)
    canUseAbility := false
    canBeUpgraded := false
    try {
        target := Towers[targetID]
        oldX := target.x
        oldY := target.y
        action := SpatialActionBegin("move-target", "Enforcer", sourceID, targetID)
        oldBefore := CaptureRepositionPointEvidence(oldX, oldY)

        ; The game marks the valid targets when the helicopter card is pressed: the target's panel is not opened beforehand.
        if !SpatialPrepareAbilityStack("Enforcer Reposition") {
            LogToConsole("Enforcer Reposition failed: the tower panel could not be closed before the ability.")
            return false
        }
        SpatialActionPrepare(action, "provider_target_registered_global_icon_flow")
        LogRuntimeSpatialPhase(action, "source=" sourceID "; target=" targetID)

        readyHit := SpatialAwaitReadyIcon("helicopter_reposition.png", 95000, "Enforcer Reposition", "runner",
            SpatialPrepareAbilityStack.Bind("Enforcer Reposition revalidation"))
        if !readyHit.found {
            LogToConsole("Enforcer Reposition failed: ready ability icon was not found.")
            return false
        }
        SpatialMove(readyHit.x, readyHit.y, 0)
        SpatialPause(100)
        modeBefore := CaptureSpatialCursorEvidence()
        modeOpen := true
        SpatialClick(readyHit.x, readyHit.y)
        SpatialPause(260)
        SpatialLogInfo("ability_icon_clicked", "Enforcer Reposition icon clicked", "file=helicopter_reposition.png")
        SpatialActionActivate(action, "ready_icon_clicked")
        LogRuntimeSpatialPhase(action)
        mode := WaitForRuntimeSpatialModeTransition(modeBefore, 1800)
        ; Reasons from WaitForRuntimeSpatialModeTransition: explicit rejection (cannot_be_moved_there, cannot_place_here,
        ; ability_stunned), or the non-explicit ability_mode_not_entered / mode_transition_not_observed. With an
        ; explicit rejection the icon change does not count as mode activated: it stops with its reason.
        if (!mode.ok && mode.reason != "" && mode.reason != "ability_mode_not_entered"
            && mode.reason != "mode_transition_not_observed") {
            SpatialActionFail(action, mode.reason)
            LogToConsole("Enforcer Reposition failed: the ability was rejected (" mode.reason ").")
            return false
        }
        iconChanged := WaitForEnforcerAbilityIconToChange("helicopter_reposition.png", 900)
        if !SpatialActionConfirmAbilityMode(action, mode.ok || iconChanged, mode.panelOpened,
            "target_mode_delta=" mode.delta "; ready_icon_state_changed=" iconChanged) {
            LogToConsole("Enforcer Reposition failed: ability mode was not entered.")
            return false
        }
        LogRuntimeSpatialPhase(action, "ui delta=" mode.delta "; ready_icon_state_changed=" iconChanged)

        targetResult := SpatialSelectTrackedTarget(targetID, oldX, oldY, action)
        if !targetResult.ok {
            LogToConsole("Enforcer Reposition failed: " targetResult.reason ".")
            return false
        }
        SpatialActionEnterDestinationMode(action, "target_selection_accepted")
        LogRuntimeSpatialPhase(action, "targetHit=" targetResult.x "," targetResult.y)

        result := TryRepositionDestination(targetID, oldX, oldY, x, y, oldBefore, "Enforcer", action)
        if !result.ok
            return false
        if !SpatialActionCanCommitCoordinates(action) {
            LogToConsole("Enforcer Reposition failed: positive movement contract was not satisfied.")
            return false
        }
        SpatialActionMarkCoordinatesCommitted(action)
        modeOpen := false
        ; The tower is reselected (UpgradeTower only varies +/-4 px) through the point that really opened its panel; the accepted
        ; ground is kept in groundX/groundY.
        target.x := result.hitX
        target.y := result.hitY
        target.groundX := result.x
        target.groundY := result.y
        UpdateTowerIndicator(targetID)
        SpatialLogInfo("enforcer_reposition_success", "Enforcer moved the requested tower",
            "source=" sourceID "; target=" targetID "; ground=" result.x "," result.y "; click=" result.hitX "," result.hitY)
        LogToConsole("Successfully repositioned " targetID " with " sourceID " to " result.x ", " result.y
            " (click point " result.hitX ", " result.hitY ").")
        return true
    } catch SpatialAbort as stop {
        LogToConsole("Enforcer Reposition stopped: " stop.Message ".")
        return false
    } catch Error as err {
        LogToConsole("Enforcer Reposition failed with an unexpected error: " err.Message " (" err.What ")")
        return false
    } finally {
        if (modeOpen)
            SpatialLeaveMode()
        LastOpenedTowerID := ""
        SpatialRunEnd()
        canUseAbility := true
        canBeUpgraded := true
        needtocheckTowerUI := true
    }
}

ActivateEnforcerVan(wait := 0) {
    global Towers, LastOpenedTowerID
    global canUseAbility, canBeUpgraded, needtocheckTowerUI

    waitMs := IsNumber(wait) ? Max(0, Integer(wait)) : 0

    sourceTowerID := ""
    if IsObject(Towers) {
        for towerID, tower in Towers {
            if SpatialEnforcerProvider(towerID, 2) {
                sourceTowerID := towerID
                break
            }
        }
    }
    if (sourceTowerID = "") {
        LogToConsole("SWAT Van skipped: no placed bottom-path Enforcer level 5+ is available.")
        return false
    }
    if !SpatialClientSize(&clientW, &clientH) {
        LogToConsole("SWAT Van failed: the Roblox window was not found.")
        return false
    }
    if !SpatialStart("SWAT Van")
        return false

    ; The wait of the step follows the same rule as a .strat Sleep: 1000 ms or more is game time, shorter is real time.
    realWaitMs := TimescaleStrategySleepMs(waitMs, TimescaleLiveStep())
    SpatialRunBegin(realWaitMs + 110000)
    try {
        ; The requested wait is passive, with abilities free (like CloneTower's wait).
        if (realWaitMs > 0)
            SpatialPause(realWaitMs)

        canUseAbility := false
        canBeUpgraded := false
        if !CloseTowerPanelForAbility("SWAT Van")
            return false
        loop 2 {
            hit := SpatialAwaitReadyIcon("swat_van_icon.png", 95000, "SWAT Van", "runner",
                CloseTowerPanelForAbility.Bind("SWAT Van revalidation"))
            if !hit.found {
                LogToConsole("SWAT Van failed: ready ability icon was not found.")
                return false
            }
            SpatialClick(hit.x, hit.y)
            SpatialPause(300)
            SpatialLogInfo("ability_icon_clicked", "SWAT Van icon clicked", "file=swat_van_icon.png")
            if WaitForEnforcerAbilityIconToChange("swat_van_icon.png", 2200) {
                SpatialLogInfo("enforcer_van_icon_activated", "SWAT Van ready icon changed after click",
                    "source=" sourceTowerID "; wait_ms=" waitMs "; attempt=" A_Index)
                LogToConsole("Activated Enforcer SWAT Van")
                return true
            }
            SpatialLogWarn("enforcer_van_icon_unchanged", "SWAT Van icon stayed ready after click",
                "source=" sourceTowerID "; attempt=" A_Index)
            CloseTowerPanelForAbility("SWAT Van retry")
            SpatialPause(180)
        }
        LogToConsole("SWAT Van activation was not confirmed; the ready ability icon stayed visible.")
        return false
    } catch SpatialAbort as stop {
        LogToConsole("SWAT Van stopped: " stop.Message ".")
        return false
    } catch Error as err {
        LogToConsole("SWAT Van failed with an unexpected error: " err.Message " (" err.What ")")
        return false
    } finally {
        LastOpenedTowerID := ""
        SpatialRunEnd()
        canUseAbility := true
        canBeUpgraded := true
        needtocheckTowerUI := true
    }
}
