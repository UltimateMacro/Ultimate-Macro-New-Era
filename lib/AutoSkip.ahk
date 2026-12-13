#Requires AutoHotkey v2.0
; Pure logic of submacros\auto_skip.ahk: decides whether to press Skip and computes the search region.
; It sends no input and touches no windows; the script passes it the state already read.

; Reason why it must NOT search/press yet, or "" if the gate is open.
; Priority: main macro, Roblox inactive, cooldown after the last click.
AutoSkipGate(robloxActive, mainRunning, msSinceClick, cooldownMs := 1000) {
    if (mainRunning)
        return "paused-main"
    if (!robloxActive)
        return "no-roblox"
    if (msSinceClick < cooldownMs)
        return "cooldown"
    return ""
}

; "click" only if the gate is open and the search succeeded with score >= threshold.
AutoSkipDecide(res, threshold, robloxActive, mainRunning, msSinceClick, cooldownMs := 1000) {
    reason := AutoSkipGate(robloxActive, mainRunning, msSinceClick, cooldownMs)
    if (reason != "")
        return reason
    if (IsObject(res) && HasProp(res, "status") && HasProp(res, "score")
        && res.status = "success" && IsNumber(res.score) && res.score >= threshold && AutoSkipHasPoint(res))
        return "click"
    return "no-match"
}

; true if the search result carries numeric x and y coordinates (without them there is nowhere to press).
AutoSkipHasPoint(res) {
    return IsObject(res) && HasProp(res, "x") && HasProp(res, "y") && IsNumber(res.x) && IsNumber(res.y)
}

; Upper central strip of the client where the button appears. w = 0 if the client is not usable.
AutoSkipRegion(clientW, clientH) {
    if (!IsNumber(clientW) || !IsNumber(clientH) || clientW < 200 || clientH < 200)
        return {x: 0, y: 0, w: 0, h: 0}
    return {x: Round(clientW * 0.25), y: 0, w: Round(clientW * 0.5), h: Round(clientH * 0.35)}
}

; Scale range around height/1009, clamped to 0.45-1.80.
AutoSkipScaleRange(clientH) {
    base := clientH / 1009.0
    return {min: Max(0.45, Round(base - 0.15, 2)), max: Min(1.80, Round(base + 0.15, 2))}
}

AutoSkipStatusText(reason) {
    switch reason {
        case "paused-main":
            return "Paused: main macro is running"
        case "no-roblox":
            return "Waiting for Roblox"
        case "click":
            return "Skipped"
        default:
            return "Searching..."
    }
}

; true if the main macro is running a strategy (state.ini [State] Running=1).
; If state.ini exists but cannot be read, returns true (do not press); if it does not exist, false.
AutoSkipMainRunning(stateFile) {
    if !FileExist(stateFile)
        return false
    ; IniRead with a default value never throws: reading the file is checked separately.
    try
        FileRead(stateFile)
    catch
        return true
    ; A missing or unreadable value (file locked mid-read) counts as "running": do not press.
    try
        return IniRead(stateFile, "State", "Running", "?") != "0"
    catch
        return true
}
