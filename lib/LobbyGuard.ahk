; Waits with an absolute deadline for the lobby and a persisted recovery budget.
; No dependencies on Main.ahk. Clock and sleep are injectable for tests.

; opts: targets [{name, find}] (find() -> match or 0), timeoutMs, pollMs (100),
;       cancelled () -> bool, retry {afterMs, everyMs, max, action}, now, sleep.
; The deadline is measured from entry and nothing resets it.
LobbyWait(opts) {
    now := opts.HasProp("now") ? opts.now : () => A_TickCount
    nap := opts.HasProp("sleep") ? opts.sleep : Sleep
    cancelled := opts.HasProp("cancelled") ? opts.cancelled : () => false
    pollMs := opts.HasProp("pollMs") ? opts.pollMs : 100
    retry := opts.HasProp("retry") ? opts.retry : 0
    start := now()
    retries := 0
    nextRetry := retry ? retry.afterMs : 0
    Loop {
        elapsed := now() - start
        if cancelled()
            return {status: "cancelled", name: "", match: 0, elapsedMs: elapsed, retries: retries}
        for target in opts.targets {
            hit := (target.find)()
            if !hit
                continue
            ; F2 between the detection and the click must not end in a click.
            elapsed := now() - start
            if cancelled()
                return {status: "cancelled", name: "", match: 0, elapsedMs: elapsed, retries: retries}
            return {status: "found", name: target.name, match: hit, elapsedMs: elapsed, retries: retries}
        }
        elapsed := now() - start
        if (elapsed >= opts.timeoutMs)
            return {status: "timeout", name: "", match: 0, elapsedMs: elapsed, retries: retries}
        if (retry && retries < retry.max && elapsed >= nextRetry) {
            ; F2 right before the retry must not end in a click.
            if cancelled()
                return {status: "cancelled", name: "", match: 0, elapsedMs: elapsed, retries: retries}
            (retry.action)()
            retries += 1
            nextRetry := (now() - start) + retry.everyMs
        }
        nap(Min(pollMs, opts.timeoutMs - elapsed))
    }
}

; Counts consecutive lobby failures in [State]. "retry" while the count < maxFails;
; "stop" on reaching maxFails or if it cannot be written. Invalid count or expired window = new count.
; The window (7200 s) exceeds the phase limits (join 1500, selectmap 1200) so that three stalls
; detected only by the watchdog add up; the count is reset anyway on entering a match.
LobbyFailRegister(stateFile, nowUtc := A_NowUTC, maxFails := 3, windowSec := 7200) {
    count := 1
    first := nowUtc
    try {
        savedCount := IniRead(stateFile, "State", "LobbyFailCount", "")
        savedFirst := IniRead(stateFile, "State", "LobbyFailFirst", "")
        if (RegExMatch(savedCount, "^[1-9]\d{0,5}$") && RegExMatch(savedFirst, "^\d{14}$")) {
            age := DateDiff(nowUtc, savedFirst, "Seconds")
            if (age >= 0 && age <= windowSec) {
                count := Integer(savedCount) + 1
                first := savedFirst
            }
        }
    }
    try {
        IniWrite(count, stateFile, "State", "LobbyFailCount")
        IniWrite(first, stateFile, "State", "LobbyFailFirst")
    } catch
        return "stop"
    return count >= maxFails ? "stop" : "retry"
}

; Never throws.
LobbyFailReset(stateFile) {
    try IniDelete(stateFile, "State", "LobbyFailCount")
    try IniDelete(stateFile, "State", "LobbyFailFirst")
}

; Phase heartbeat: Main records which stretch of the flow it is in and the watchdog reads it.
; PhaseAt is written before Phase: a reader that reads Phase first never sees a new phase with an old time.
; Never throws.
PhaseSet(stateFile, phase, nowUtc := A_NowUTC) {
    try {
        IniWrite(nowUtc, stateFile, "State", "PhaseAt")
        IniWrite(phase, stateFile, "State", "Phase")
    }
}

; Never throws.
PhaseClear(stateFile) {
    try IniDelete(stateFile, "State", "Phase")
    try IniDelete(stateFile, "State", "PhaseAt")
}

; Pure. limits: Map phase -> seconds. true only if the phase has a limit, phaseAt is a valid timestamp
; and more than the limit has already passed. Empty or unknown phase, invalid or future timestamp: false.
PhaseIsStuck(phase, phaseAt, nowUtc, limits) {
    if (phase = "" || !limits.Has(phase) || !RegExMatch(phaseAt, "^\d{14}$"))
        return false
    try age := DateDiff(nowUtc, phaseAt, "Seconds")
    catch
        return false
    return age > limits[phase]
}

; Pure. true only if the phase is "launch", phaseAt is valid and the limit has not expired yet: the deadline for
; opening Roblox belongs to Main and the watchdog must not restart. If Main hangs, the limit expires.
PhaseDefersToMain(phase, phaseAt, nowUtc, limits) {
    if (phase != "launch" || !limits.Has(phase) || !RegExMatch(phaseAt, "^\d{14}$"))
        return false
    try age := DateDiff(nowUtc, phaseAt, "Seconds")
    catch
        return false
    return age >= 0 && age <= limits[phase]
}

; Pre-match phases and their limit in seconds. Each limit exceeds 2x the sum of Main.ahk's own deadlines
; in the worst legitimate case, so the watchdog never fires before Main.
; "match" has no limit: the match is not watched.
PhaseLobbyLimits() {
    return Map(
        ; RunRoblox: window 60 s + Play button 60 s + activate/maximize/search ~15 s = ~135 s
        "launch", 360,
        ; EquipTowers (or ApplySavedLoadout ~40 s): menu 3x~10 s + bar 4 s + Sniper ~10 s + towers ~45 s = ~100 s,
        ; plus the Re-enforcements skill read before JoinGame (TowerLimitCheckBeforeJoin): chat/SKILLS ~3 s + icon wait ~8 s +
        ; OCR ~6 s + EXIT/close ~8 s = ~30 s worst case, so ~130 s and the 300 s limit still exceeds 2x
        "equip", 300,
        ; JoinGame: rewards ~150 s + Play 80 s + CreateParty 5 min + guests ~340 s + mode 45 s + difficulty 45 s + type 40 s = ~710 s
        "join", 1500,
        ; WaitForLobbyLoad: 6 s + Ready button 60 s + CloseRoblox ~20 s + modifiers ~15 s = ~100 s
        "lobbyload", 300,
        ; SelectMap: Hardcore 6 passes x ~25 s + ~25 s = ~175 s; normal 3 votes x ~170 s = ~520 s
        "selectmap", 1200,
        ; waitReady 90 s + CheckTheMapF/Simplicity ~60 s + movement/camera/timescale ~20 s + ClickReady 15 clicks ~35 s = ~205 s
        "ready", 600)
}
