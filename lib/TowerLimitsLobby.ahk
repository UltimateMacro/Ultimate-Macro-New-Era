; Lobby side of the tower limit check: reads the player's Re-enforcements skill level in the lobby's skill tree and
; stops the macro before joining if the strategy needs more towers alive at once than base + that level.
; The pure part (peak, base, parsing, message) is in TowerLimits.ahk. This file needs Main.ahk (AdvancedImageSearch,
; getRobloxPos, LogToConsole, OCR, LobbySafeStop) and clicks in the game: it is not unit-tested.
;
; SAFETY: in the skill tree the only click is on the EXIT button found by its template. A click on a hexagon could spend
; the player's coins and RESET SKILLS (bottom-left) wipes the tree. The icon is only hovered. Escape is never sent: in
; Roblox it opens the system menu (CloseRoblox/resetCharacter use it for that). Every click needs Roblox in front and is
; atomic (SkillClick: Critical, hover, re-check, one Click at the coordinates), and the CheckPopups timer, which clicks in the
; middle of the screen, is paused for the whole read. The other timers alive in the lobby only touch the macro's own window
; or run in the match. The OCR only reads with Roblox in front, and a "closed" verdict only counts with Roblox in front.

; The level read is saved in the state file ([State] ReenforcementsLevel / ReenforcementsReadAt, -1 = tried and unknown),
; because the watchdog relaunches the macro after every match: it is reused while it is under 6 hours old.

; Template thresholds. Clicks (SKILLS, EXIT) need a good score; the icon is only hovered but a wrong icon would
; misplace the OCR regions, so it needs one too.
global SKILLS_MIN_SCORE := 0.75
global SKILL_ICON_MIN_SCORE := 0.80
global SKILL_EXIT_MIN_SCORE := 0.85

; Called right before JoinGame. Does nothing unless the strategy needs more towers than the base limit.
TowerLimitCheckBeforeJoin() {
    global MultiplayerEnabled, StateFile, TOWER_LIMIT_BASE_VERIFIED
    if (MultiplayerEnabled)
        return ; the limit scales with the number of players: the solo rule does not apply
    path := ""
    try path := IniRead(StateFile, "State", "Strategy", "")
    if (path = "" || !FileExist(path))
        return
    try {
        text := StratModLoad(path)
        peak := StrategyTowerPeak(text)
        base := TowerLimitBase(StratModParse(text))
    } catch {
        LogToConsole("Could not read the strategy to check the tower limit; going on.")
        return
    }
    if (peak <= base)
        return

    fresh := false
    cacheAge := -1
    level := ReenforcementsLevelFromState()
    if (level = "") {
        level := ReenforcementsReadAndSave(peak, base)
        fresh := true
    } else {
        cacheAge := ReenforcementsCacheAgeFromState()
    }
    decision := level < 0 ? "ok" : TowerLimitDecision(peak, base, level, TOWER_LIMIT_BASE_VERIFIED)
    if ReenforcementsShouldReread(decision, fresh, cacheAge) {
        ; Only a "stop" from a cached level at least 30 min old: the player may have bought levels since. A "warn" never
        ; re-reads (it would open the skill tree before every match). If the new read fails, the cached level stays.
        again := ReenforcementsReadAndSave(peak, base, level)
        if (again >= 0) {
            level := again
            decision := TowerLimitDecision(peak, base, level, TOWER_LIMIT_BASE_VERIFIED)
        }
    }
    if (level < 0) {
        LogToConsole("Could not read the Re-enforcements level; going on.")
        return
    }
    if (decision = "ok")
        return
    message := TowerLimitStopMessage(peak, base, base = TOWER_LIMIT_BASE_LIMITATION, level)
    if (decision = "stop") {
        ; LobbySafeStop adds the final period itself.
        LobbySafeStop(RTrim(message, "."))
        return
    }
    ; The base numbers are not verified in the game yet: only warn and go on, and say so (alone, the message reads as a fact).
    LogToConsole("Warning: " message " The base limit is not confirmed in the game yet, so the macro goes on.")
}

; The saved level (-1..10), or "" if there is none or it is 6 hours old or more.
ReenforcementsLevelFromState() {
    global StateFile
    try {
        return ReenforcementsCachedLevel(IniRead(StateFile, "State", "ReenforcementsLevel", ""),
            IniRead(StateFile, "State", "ReenforcementsReadAt", ""), A_NowUTC)
    } catch {
        return ""
    }
}

; Seconds since the saved read, or -1 if there is none.
ReenforcementsCacheAgeFromState() {
    global StateFile
    try {
        return ReenforcementsCacheAge(IniRead(StateFile, "State", "ReenforcementsReadAt", ""), A_NowUTC)
    } catch {
        return -1
    }
}

; Reads the level in the game and saves it. -1 is saved (so an unreadable text is not retried every match) only if the skill
; tree was opened and its text could not be parsed; if nothing was tried in the tree nothing is saved and the next join
; tries again. cachedLevel = the level being re-read: a failed read does not overwrite a good one.
ReenforcementsReadAndSave(peak, base, cachedLevel := "") {
    global StateFile
    level := -1
    attempted := false
    try {
        level := ReadReenforcementsLevel(&attempted)
    } catch as err {
        ; Nothing is known for sure: nothing is saved. If the tree may still be open, joining with it open is worse than stopping.
        level := -1
        attempted := false
        try LogToConsole("Re-enforcements: error while reading the level: " err.Message)
        ReenforcementsStopIfTreeMayBeOpen()
    }
    save := ReenforcementsSaveValue(level, attempted, cachedLevel)
    if (save != "") {
        try {
            IniWrite(save, StateFile, "State", "ReenforcementsLevel")
            IniWrite(A_NowUTC, StateFile, "State", "ReenforcementsReadAt")
        } catch {
            LogToConsole("Re-enforcements: could not save the level to the state file.")
        }
    }
    LogToConsole("Re-enforcements level read: " (level >= 0 ? level : "unknown") " (the strategy has up to " peak " towers at once, base limit " base ").")
    return level
}

; After an exception escaped the read: stops the macro unless the skill tree is known to be closed. Nothing to do if Roblox is
; gone. If the state cannot be told (no window size, Roblox not in front, the search fails) the tree counts as open.
ReenforcementsStopIfTreeMayBeOpen() {
    if !GetRobloxHWND() {
        try LogToConsole("Re-enforcements: Roblox is gone; nothing to close.")
        return
    }
    ; The read's finally has already put the popup timer back: pause it again while the tree may be open (it clicks in the
    ; middle of the screen), and through the stop's reload; it comes back only if the tree is known to be closed.
    popupsWereOn := LobbyPopupsPause()
    open := true
    try {
        getRobloxPos(,, &rw, &rh)
        if (rw > 0 && rh > 0 && RobloxInFront())
            open := SkillTreeVisible(rw, rh)
    }
    if open
        LobbySafeStop("Could not close the Skills window. Close it and start again")
    LobbyPopupsResume(popupsWereOn)
}

; Opens the skill tree from the lobby, reads the Re-enforcements level and closes the tree. Returns 0..10, or -1 if it
; could not be read (nothing found, low scores, OCR without a number, Roblox not in front). Never clicks anything but
; SKILLS and EXIT, and only with Roblox in front. attempted := true only if the tree was opened (so its text was tried).
; The CheckPopups timer is paused from here until the tree is closed, and put back as it was.
ReadReenforcementsLevel(&attempted) {
    global LegacyMode
    attempted := false
    if (LegacyMode) {
        LogToConsole("Re-enforcements: Legacy Mode has no template scale; skipping the skill tree.")
        return -1
    }
    if !GetRobloxHWND()
        return -1
    try ActivateRoblox()
    if !IsRobloxActive() {
        LogToConsole("Re-enforcements: Roblox is not in front; not reading the skill tree.")
        return -1
    }
    getRobloxPos(,, &rw, &rh)
    if (rw <= 0 || rh <= 0)
        return -1

    popupsWereOn := LobbyPopupsPause()
    try {
        return ReadReenforcementsLevelPaused(rw, rh, &attempted)
    } finally {
        LobbyPopupsResume(popupsWereOn)
    }
}

; The read itself, with the popup timer already paused. Once SKILLS is clicked, the close step runs whatever happens.
ReadReenforcementsLevelPaused(rw, rh, &attempted) {
    global SKILLS_MIN_SCORE
    ; a. If the tree is already open (icon or EXIT visible), do not click anything (closeChat included: a click inside the
    ; open tree is not allowed). Else close the chat and find the SKILLS button of the lobby (left side, between 30% and 70% of
    ; the height: RESET SKILLS is in the bottom-left corner, outside it) and click it.
    if !SkillTreeVisible(rw, rh) {
        LobbyCloseChat()
        Sleep(400)
        skills := AdvancedImageSearch("Resources\skills.png", 0, Round(rh * 0.3), Round(rw * 0.25), Round(rh * 0.4), 0.5, 1.6, 0.05)
        if !(skills.status = "success" && skills.score >= SKILLS_MIN_SCORE) {
            LogToConsole("Re-enforcements: SKILLS button not found (score " SkillScoreText(skills) ").")
            return -1
        }
        if !SkillClick(skills.x, skills.y) {
            LogToConsole("Re-enforcements: Roblox is not in front; not clicking SKILLS.")
            return -1
        }
    }

    ; From here the tree may be open: close it whatever happens (an exception included).
    level := -1
    needClose := true
    readDone := false
    try {
        level := ReadLevelInSkillTree(rw, rh, &needClose, &attempted)
        readDone := true
    } finally {
        if needClose {
            ; Saved before the close: if EXIT is not recognised CloseSkillTree stops the macro and never comes back here,
            ; so what was read was lost and every Start opened the tree, read it and stopped again. Not after an
            ; exception: then nothing is known for sure.
            if readDone
                ReenforcementsSaveRead(level, attempted)
            CloseSkillTree(rw, rh)
        }
    }
    return level
}

; Writes what a read found to the state file, by the same rule as ReenforcementsReadAndSave. The level already saved counts as
; the cached one, so an unreadable text does not replace a good level.
ReenforcementsSaveRead(level, attempted) {
    global StateFile
    save := ReenforcementsSaveValue(level, attempted, ReenforcementsLevelFromState())
    if (save = "")
        return
    try {
        IniWrite(save, StateFile, "State", "ReenforcementsLevel")
        IniWrite(A_NowUTC, StateFile, "State", "ReenforcementsReadAt")
    }
}

; A click on the screen that nothing can interrupt: Critical keeps the timers from moving the mouse between the check that
; Roblox is in front and the click. x, y are client coordinates (like the rest of the macro). True if the click was sent.
SkillClick(x, y) {
    wasCritical := A_IsCritical
    Critical("On")
    try {
        if !IsRobloxActive()
            return false
        ; Hover first, as closeChat and EquipTowers do: a Roblox button may not take a click the pointer did not rest on.
        MouseMove(Round(x), Round(y), 2)
        Sleep(100)
        if !IsRobloxActive()
            return false
        ; At the coordinates: a bare Click() lands wherever the physical mouse moved during the 100 ms (Critical does not stop it).
        Click(Round(x), Round(y))
        return true
    } finally {
        Critical(wasCritical)
    }
}

; closeChat() as KeepChatClosed does it (Critical, only with Roblox in front), but without its once-a-second limit. Only
; called when the skill tree is not open. A pixel that cannot be read must not stop the read.
LobbyCloseChat() {
    wasCritical := A_IsCritical
    Critical("On")
    try {
        if IsRobloxActive()
            closeChat()
    } catch {
    } finally {
        Critical(wasCritical)
    }
}

; Pauses the CheckPopups timer (it clicks Claim / cancel / not now in the middle of the screen, where the tree is). The timer is
; always turned off (CheckPopupsOn is only a flag kept by Main.ahk and may be stale); returns whether the flag said it was on,
; to hand to LobbyPopupsResume, so only what was on is put back.
LobbyPopupsPause() {
    global CheckPopupsOn
    wasOn := CheckPopupsOn ? true : false
    try SetTimer(CheckPopups, 0)
    return wasOn
}

LobbyPopupsResume(wasOn) {
    global CheckPopupsPeriod
    if wasOn
        SetTimer(CheckPopups, CheckPopupsPeriod)
}

; True if the lobby's Play button is visible (same template and region as JoinGame).
LobbyPlayVisible(rw, rh) {
    res := AdvancedImageSearch("Resources\Play.png", Round(rw * 0.25), Round(rh * 0.66), Round(rw * 0.75), Round(rh * 0.34))
    return res.status = "success" && res.score > 0.65
}

; Reads the level with the tree open. needClose := false only if the tree turned out not to be open at all. attempted := true
; once the tree is known to be open (the icon or EXIT recognised): from then on an unreadable text is worth remembering.
ReadLevelInSkillTree(rw, rh, &needClose, &attempted) {
    global SKILL_ICON_MIN_SCORE
    ; focusLost: Roblox was not in front at some check (even if it was brought back): what was read then may not be the game's,
    ; so if no level comes out of it nothing is cached.
    focusLost := false
    ; b. The Re-enforcements hexagon icon anywhere in the window (up to ~8 s). EXIT counts as a sign that the tree is open.
    icon := 0
    exitSeen := false
    startTime := A_TickCount
    Loop {
        wasOut := false
        RobloxInFront(&wasOut)
        found := AdvancedImageSearch("Resources\skills_reenforcements.png", 0, 0, rw, rh, 0.5, 1.6, 0.05)
        if (wasOut || !IsRobloxActive())
            focusLost := true
        if (found.status = "success" && found.score >= SKILL_ICON_MIN_SCORE) {
            icon := found
            break
        }
        if (!exitSeen && IsObject(FindSkillExit(rw, rh)))
            exitSeen := true
        if (A_TickCount - startTime > 8000) {
            LogToConsole("Re-enforcements: icon not found in the skill tree (best score " SkillScoreText(found) ").")
            break
        }
        Sleep(400)
    }
    if !IsObject(icon) {
        if (exitSeen || IsObject(FindSkillExit(rw, rh))) {
            ; The tree is open but the icon was not recognised: nothing was read, and it is closed by the caller.
            attempted := !focusLost
            return -1
        }
        needClose := false
        ; Neither the icon nor EXIT: if the lobby is showing (Play visible) the tree did not open and there is nothing to
        ; close. If not, something else is on screen and the macro cannot tell what: stop instead of clicking around.
        if LobbyPlayVisible(rw, rh) {
            LogToConsole("Re-enforcements: the skill tree did not open.")
            return -1
        }
        LobbySafeStop("Could not read the Skills window. Close it if it is open and start again")
        return -1
    }
    attempted := true

    level := -1
    s := (icon.HasProp("scale") && icon.scale > 0) ? icon.scale : rh / 1057
    ix := icon.x, iy := icon.y ; center of the match, client coordinates (the mouse uses the client too)
    LogToConsole("Re-enforcements: icon found (score " Round(icon.score, 2) ", scale " Round(s, 2) ").")

    ; c. The "MAX [10]" label just above the icon (the icon template is 64x80: its top edge is 40 px above the center).
    ; The label forms are only trusted from this region.
    lost := false
    text := SkillTreeOcr(rw, rh, ix - 56 * s, iy - 68 * s, 112 * s, 30 * s, false, &lost)
    if lost
        focusLost := true
    level := ReenforcementsFromLabel(text)
    if (level >= 0)
        LogToConsole("Re-enforcements: label read, level " level ".")

    ; d. No label: hover the icon (never click it) and read the tooltip that appears to its left. Only "limit by N" is
    ; trusted there (the neighbours' labels show in that region too).
    if (level < 0) {
        hoverOut := false
        if RobloxInFront(&hoverOut) {
            if hoverOut
                focusLost := true
            MouseMove(ix, iy, A_DefaultMouseSpeed + 1)
            Sleep(400)
            ; the tooltip spans ~290 px left of the hexagon's left edge (70 px left of the icon's center), ~110 px above to ~150 px below
            tipX := ix - 360 * s, tipY := iy - 110 * s, tipW := 290 * s, tipH := 260 * s
            Loop 2 {
                text := SkillTreeOcr(rw, rh, tipX, tipY, tipW, tipH, A_Index = 2, &lost)
                if lost
                    focusLost := true
                level := ReenforcementsFromTooltip(text)
                if (level >= 0)
                    break
                Sleep(300)
            }
        } else {
            focusLost := true
        }
        LogToConsole(level >= 0 ? "Re-enforcements: tooltip read, level " level "." : "Re-enforcements: neither the label nor the tooltip could be read.")
    }
    if (level < 0 && focusLost) {
        ; Not a verdict about the game's text: nothing is saved, and the next join reads again.
        LogToConsole("Re-enforcements: Roblox was not in front while reading; the result is not saved.")
        attempted := false
    }
    return level
}

; True if the skill tree looks open: the Re-enforcements icon or the EXIT button is visible.
SkillTreeVisible(rw, rh) {
    return SkillIconVisible(rw, rh) || IsObject(FindSkillExit(rw, rh))
}

SkillIconVisible(rw, rh) {
    global SKILL_ICON_MIN_SCORE
    found := AdvancedImageSearch("Resources\skills_reenforcements.png", 0, 0, rw, rh, 0.5, 1.6, 0.05)
    return found.status = "success" && found.score >= SKILL_ICON_MIN_SCORE
}

; The EXIT button of the skill tree (lower middle of the window, high score): the match, or 0 if it is not visible. best (optional)
; keeps the highest-scoring raw result of the search even when it is rejected, for the logs (a caller that passes the same
; variable on every call gets the best of all of them).
FindSkillExit(rw, rh, &best := 0) {
    global SKILL_EXIT_MIN_SCORE
    exitBtn := AdvancedImageSearch("Resources\skills_exit.png", Round(rw * 0.25), Round(rh * 0.6), Round(rw * 0.5), Round(rh * 0.4), 0.5, 1.6, 0.05)
    newScore := (IsObject(exitBtn) && exitBtn.HasProp("score")) ? exitBtn.score : -1
    oldScore := (IsObject(best) && best.HasProp("score")) ? best.score : -1
    if (!IsObject(best) || newScore > oldScore)
        best := exitBtn
    if (exitBtn.status = "success" && exitBtn.score >= SKILL_EXIT_MIN_SCORE
        && exitBtn.x > rw * 0.25 && exitBtn.x < rw * 0.75 && exitBtn.y > rh * 0.6)
        return exitBtn
    return 0
}

; True if Roblox is in front, bringing it forward once if it is not (ActivateRoblox has its own try and does not throw).
; wasOut (optional) is true if it was NOT in front when asked, even when it came back.
RobloxInFront(&wasOut := false) {
    wasOut := false
    if IsRobloxActive()
        return true
    wasOut := true
    ActivateRoblox()
    return IsRobloxActive()
}

; OCR of a client-area rectangle (clamped to the window). invert = second attempt with the colors inverted. Reads only with
; Roblox in front (it tries to bring it forward once): otherwise returns "". noFocus (optional) is true if Roblox was not in
; front when asked, even when it was brought back and the text was read.
SkillTreeOcr(rw, rh, x, y, w, h, invert := false, &noFocus := false) {
    noFocus := false
    hwnd := GetRobloxHWND()
    if !hwnd {
        noFocus := true
        return ""
    }
    wasOut := false
    front := RobloxInFront(&wasOut)
    if wasOut
        noFocus := true
    if !front
        return ""
    r := ClampRectToWindow(x, y, w, h, rw, rh) ; trims w/h by what falls outside: the rectangle does not slide
    if (r.w < 10 || r.h < 10)
        return ""
    try {
        WinGetClientPos(&screenX, &screenY, , , "ahk_id " hwnd)
        options := invert ? {lang: "en-US", scale: 3, invertcolors: true} : {lang: "en-US", scale: 3, grayscale: true}
        return OCR.FromRect(screenX + r.x, screenY + r.y, r.w, r.h, options).Text
    } catch {
        return ""
    }
}

; Moves the mouse to a safe empty spot (no hexagon, far from RESET SKILLS; it also lets the tooltips fade), looks for the EXIT
; button for up to ~3 s, clicks it (only with Roblox in front, in one atomic click) and confirms that BOTH the icon and EXIT are
; gone, with Roblox in front. The tree can take a while to close, so it waits up to ~3 s after the click; EXIT is clicked a second
; time only if the tree is still open in two checks ~0.5 s apart (a late click would land on the lobby, where the Play button is
; under the old EXIT spot). Never sends Escape.
; If EXIT is never found, the tree stays open or anything throws in here, it stops the macro (a join with the tree open is worse).
CloseSkillTree(rw, rh) {
    closed := false
    try {
        closed := CloseSkillTreeSteps(rw, rh)
    } catch as err {
        try LogToConsole("Re-enforcements: error while closing the skill tree: " err.Message)
    }
    if !closed
        LobbySafeStop("Could not close the Skills window. Close it and start again")
}

; The mouse to the safe empty spot, so a hover on EXIT or a hexagon cannot change what the next search sees.
SkillMouseAside(rw, rh) {
    MouseMove(Round(rw * 0.82), Round(rh * 0.45), A_DefaultMouseSpeed + 1)
}

; The close itself: true if the tree is closed. At most two EXIT clicks, written out (no loop): the second only if the first one
; did not close the tree within ~3 s and the tree is still open (EXIT found, Roblox in front) in two checks ~0.5 s apart.
CloseSkillTreeSteps(rw, rh) {
    SkillMouseAside(rw, rh)
    Sleep(200)
    best := 0
    if !SkillExitClick(rw, rh, &best) {
        LogToConsole("Re-enforcements: EXIT button not clicked (score " SkillScoreText(best) ").")
        return false
    }
    SkillMouseAside(rw, rh)
    if SkillTreeClosedWithin(rw, rh, 3000) {
        LogToConsole("Re-enforcements: skill tree closed (EXIT).")
        return true
    }
    stillOpen := SkillExitStillThere(rw, rh)
    if stillOpen {
        Sleep(500)
        stillOpen := SkillExitStillThere(rw, rh)
    }
    if !stillOpen {
        ; Not open in both checks (it may just have closed, or Roblox is not in front): no second click.
        if SkillTreeClosed(rw, rh) {
            LogToConsole("Re-enforcements: skill tree closed (EXIT).")
            return true
        }
        LogToConsole("Re-enforcements: the skill tree could not be confirmed open after EXIT; not clicking EXIT again.")
        return false
    }
    LogToConsole("Re-enforcements: the skill tree is still open 3 s after EXIT; clicking EXIT once more.")
    if !SkillExitClick(rw, rh, &best) {
        if SkillTreeClosed(rw, rh) {
            LogToConsole("Re-enforcements: skill tree closed (EXIT).")
            return true
        }
        LogToConsole("Re-enforcements: EXIT button not clicked again (best score " SkillScoreText(best) ").")
        return false
    }
    SkillMouseAside(rw, rh)
    if SkillTreeClosedWithin(rw, rh, 3000) {
        LogToConsole("Re-enforcements: skill tree closed (EXIT).")
        return true
    }
    LogToConsole("Re-enforcements: the skill tree is still open after EXIT.")
    return false
}

; True if Roblox is in front and EXIT is on screen: the tree is open (the icon is not asked: EXIT is what the next click needs).
SkillExitStillThere(rw, rh) {
    if !RobloxInFront()
        return false
    return IsObject(FindSkillExit(rw, rh)) && IsRobloxActive()
}

; Looks for EXIT for up to ~3 s (bringing Roblox forward before each search) and clicks it once. True if the click was sent.
; best = the best EXIT search result seen, for the logs.
SkillExitClick(rw, rh, &best) {
    startTime := A_TickCount
    Loop {
        RobloxInFront()
        exitBtn := FindSkillExit(rw, rh, &best)
        if IsObject(exitBtn) {
            if SkillClick(exitBtn.x, exitBtn.y)
                return true
            LogToConsole("Re-enforcements: Roblox is not in front; not clicking EXIT.")
        }
        if (A_TickCount - startTime > 3000)
            return false
        Sleep(300)
    }
}

; True once the tree is gone: neither the icon nor EXIT on screen, and Roblox in front when the check started and when it ended
; (a covered or minimized window shows neither, and that is not "closed").
SkillTreeClosed(rw, rh) {
    if !RobloxInFront()
        return false
    gone := !SkillIconVisible(rw, rh) && !IsObject(FindSkillExit(rw, rh))
    return gone && IsRobloxActive()
}

; SkillTreeClosed, checked every ~0.4 s for up to waitMs.
SkillTreeClosedWithin(rw, rh, waitMs) {
    startTime := A_TickCount
    Loop {
        Sleep(400)
        if SkillTreeClosed(rw, rh)
            return true
        if (A_TickCount - startTime > waitMs)
            return false
    }
}

SkillScoreText(res) {
    return (IsObject(res) && res.HasProp("score")) ? Round(res.score, 2) : "none"
}
