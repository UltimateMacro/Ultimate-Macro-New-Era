; "Diagnostics" group of the Setup tab: detection-only tests and "Copy Report". No test sends clicks, keys
; or wheel; only "Test Lobby Detect", "Test Tower UI" and "Copy Report" bring Roblox to the front (so it can be captured)
; and none runs while a strategy is running. F2 cancels them. The pure logic lives in Diagnostics.ahk.

DiagnosticsBuild(gui) {
    global DiagRows := Map(), DiagBusy := false, DiagResetBtn, DiagBroughtFront := false
    controls := []
    AppearanceFont(gui, "s10 Norm c3A86FF", "Segoe UI")
    controls.Push(AppearanceAdd(gui, "Text", "x24 y352 w652 h22 Hidden BackgroundTrans", "Diagnostics"))
    controls.Push(AppearanceAdd(gui, "Progress", "x24 y374 w652 h1 Hidden Background333333", 0))
    specs := [["window", "Test Roblox Window", DiagTestWindow], ["lobby", "Test Lobby Detect", DiagTestLobby],
        ["tower", "Test Tower UI", DiagTestTower], ["report", "Copy Report", DiagCopyReport]]
    for index, spec in specs {
        y := 384 + (index - 1) * 34
        AppearanceFont(gui, "s9 Norm cFFFFFF", "Segoe UI")
        btn := AppearanceDarkButton(gui, "x24 y" y " w170 h28 Hidden", spec[2])
        AppearanceFont(gui, "s9 Norm cAAAAAA", "Segoe UI")
        status := AppearanceAdd(gui, "Text", "x206 y" y " w" (index = 4 ? 350 : 470) " h28 0x200 +0x8000 Hidden BackgroundTrans", "")
        btn.OnEvent("Click", DiagRun.Bind(spec[1], spec[3]))
        DiagRows[spec[1]] := {btn: btn, status: status}
        controls.Push(btn, status)
    }
    AppearanceFont(gui, "s9 Norm cFFFFFF", "Segoe UI")
    DiagResetBtn := AppearanceDarkButton(gui, "x566 y486 w110 h28 Hidden", "Reset Config…")
    DiagResetBtn.OnEvent("Click", ResetConfigOpen)
    AppearanceFont(gui, "s9 Norm cAAAAAA", "Segoe UI")
    controls.Push(DiagResetBtn, AppearanceAdd(gui, "Text", "x24 y522 w652 h20 Hidden BackgroundTrans",
        "Checks run when this tab opens or on Re-check. Lobby and Tower UI tests bring Roblox to the front. F2 cancels."))
    return controls
}

; Physical F2: the tests wait in short slices and check it between slices.
DiagCancelled() => GetKeyState("F2", "P")

; Waits ms milliseconds in 30 ms slices. false if F2 was pressed.
DiagWait(ms) {
    end := A_TickCount + ms
    while (A_TickCount < end) {
        if DiagCancelled()
            return false
        Sleep(30)
    }
    return !DiagCancelled()
}

DiagStrategyRunning() {
    global RunningStrategy, StateFile
    if (RunningStrategy)
        return true
    try return IniRead(StateFile, "State", "Running", 0) = 1
    return false
}

DiagSetStatus(id, text, color := "AAAAAA") {
    global DiagRows
    SetupUpdate(DiagRows[id].status, text, color)
}

DiagColorFor(results) {
    color := "06D6A0"
    for hit in results {
        if (hit.state = "error")
            return "FF5964"
        if (hit.state = "low")
            color := "FFB703"
    }
    return color
}

; Runs a test with its button disabled and restores it whatever happens. One at a time.
DiagRun(id, fn, *) {
    global DiagRows, DiagBusy, DiagBroughtFront, MainGui
    if (DiagBusy)
        return
    DiagBusy := true
    DiagBroughtFront := false
    btn := DiagRows[id].btn
    try {
        btn.Enabled := false
        fn(id)
    } catch as err {
        DiagSetStatus(id, "Could not run: " err.Message, "FF5964")
    } finally {
        btn.Enabled := true
        DiagBusy := false
        ; The macro window only regains focus if this test brought Roblox to the front and no strategy is running.
        if (DiagBroughtFront && !DiagStrategyRunning() && IsRobloxActive())
            try WinActivate("ahk_id " MainGui.Hwnd)
        DiagBroughtFront := false
    }
}

; Before bringing Roblox to the front: with a strategy running the window is not touched.
DiagRefuseIfRunning(id) {
    if !DiagStrategyRunning()
        return false
    DiagSetStatus(id, "A strategy is running. Stop it first.", "FFB703")
    return true
}

; --- Reading the Roblox window (read-only) ---

DiagRobloxInfo() {
    info := {found: false, w: 0, h: 0, active: false, dpi: 0}
    try {
        hwnd := GetRobloxHWND()
        if !hwnd
            return info
        info.found := true
        getRobloxPos(, , &w, &h, hwnd)
        info.w := w, info.h := h
        info.active := IsRobloxActive()
        dpiX := 0, dpiY := 0
        monitor := DllCall("user32\MonitorFromWindow", "Ptr", RobloxTopHwnd(), "UInt", 2, "Ptr")
        if (monitor && DllCall("shcore\GetDpiForMonitor", "Ptr", monitor, "Int", 0, "UInt*", &dpiX, "UInt*", &dpiY) = 0)
            info.dpi := dpiX
    }
    return info
}

DiagTestWindow(id) {
    info := DiagRobloxInfo()
    ok := info.found && info.w >= 200 && info.h >= 200
    DiagSetStatus(id, DiagWindowText(info), ok ? "06D6A0" : "FFB703")
}

; Lobby searches: same calls as JoinGame (Play) and EquipTowers (ITEMS) in Main.ahk, without clicks.
DiagLobbyScan() {
    results := []
    getRobloxPos(, , &rw, &rh)
    if (rw < 200 || rh < 200)
        return {cancelled: false, note: "Roblox client area is too small or minimized (" rw "x" rh ")", results: results}
    for check in DiagLobbyChecks() {
        if DiagCancelled()
            return {cancelled: true, note: "", results: results}
        if (check.id = "play")
            res := AdvancedImageSearch(check.file, Round(rw * 0.25), Round(rh * 0.66), Round(rw * 0.75), Round(rh * 0.34))
        else
            res := AdvancedImageSearch(check.file, 0, 0, Round(rw * 0.3), rh, 0.3, 1.1, 0.025)
        results.Push(DiagVerdict(check, res.HasProp("status") ? res.status : "error", DiagScoreOf(res)))
    }
    return {cancelled: DiagCancelled(), note: "", results: results}
}

; Brings Roblox to the front (the capture needs it) and runs the lobby searches. {cancelled, note, results}.
DiagFrontAndScan() {
    global DiagBroughtFront
    out := {cancelled: false, note: "", results: []}
    if !GetRobloxHWND() {
        out.note := "Roblox window not found"
        return out
    }
    if DiagStrategyRunning() {
        out.note := "A strategy is running. Stop it first."
        return out
    }
    if (DiagCancelled() || !ActivateRoblox()) {
        out.cancelled := DiagCancelled()
        out.note := out.cancelled ? "" : "Could not bring Roblox to the front"
        return out
    }
    DiagBroughtFront := true
    if !DiagWait(400) {
        out.cancelled := true
        return out
    }
    if !IsRobloxActive() {
        out.note := "Roblox lost focus"
        return out
    }
    return DiagLobbyScan()
}

DiagTestLobby(id) {
    if DiagRefuseIfRunning(id)
        return
    DiagSetStatus(id, "Looking for the lobby buttons...", "AAAAAA")
    scan := DiagFrontAndScan()
    if (scan.cancelled) {
        DiagSetStatus(id, "Cancelled", "AAAAAA")
        return
    }
    if (scan.note != "") {
        DiagSetStatus(id, scan.note, "FFB703")
        return
    }
    text := ""
    for hit in scan.results
        text .= (text = "" ? "" : "   ") hit.short
    DiagSetStatus(id, text, DiagColorFor(scan.results))
}

; Tower panel: same search as the macro (waitForTowerUI, 1.5 s deadline). A panel must be open in a match.
DiagTestTower(id) {
    global DiagBroughtFront
    if DiagRefuseIfRunning(id)
        return
    if !GetRobloxHWND() {
        DiagSetStatus(id, "Roblox window not found", "FFB703")
        return
    }
    DiagSetStatus(id, "Looking for an open tower panel...", "AAAAAA")
    if !ActivateRoblox() {
        DiagSetStatus(id, DiagCancelled() ? "Cancelled" : "Could not bring Roblox to the front", "FFB703")
        return
    }
    DiagBroughtFront := true
    if (!DiagWait(400) || !IsRobloxActive()) {
        DiagSetStatus(id, DiagCancelled() ? "Cancelled" : "Could not bring Roblox to the front", "FFB703")
        return
    }
    resV2 := "", resV1 := ""
    found := waitForTowerUI(&resV2, &resV1, 1500)
    if DiagCancelled() {
        DiagSetStatus(id, "Cancelled", "AAAAAA")
        return
    }
    checks := DiagTowerChecks()
    results := [DiagVerdict(checks[1], IsObject(resV2) && resV2.HasProp("status") ? resV2.status : "error", DiagScoreOf(resV2)),
        DiagVerdict(checks[2], IsObject(resV1) && resV1.HasProp("status") ? resV1.status : "error", DiagScoreOf(resV1))]
    DiagSetStatus(id, (found ? "Panel found. " : "No panel open. ") results[1].short "   " results[2].short, found ? "06D6A0" : "FFB703")
}

; --- Report ---

; Last n lines of macro.log. Reads only the end of the file. Never throws.
DiagReadLogTail(n := 30) {
    try {
        logFile := FileOpen(A_AppData "\Ultimate_Macro\Logs\macro.log", "r", "UTF-8-RAW")
        if !logFile
            return []
        try {
            seeked := logFile.Length > 24576
            if seeked
                logFile.Pos := logFile.Length - 24576
            text := logFile.Read()
        } finally logFile.Close()
        ; After seeking to the end, the first line is cut off (it may start in the middle of a URL): it is discarded.
        return DiagTailLines(text, n, seeked)
    }
    return []
}

; Deletes the extra <base>.<stamp>.bak backups in dir and keeps the newest keep (see DiagBackupsToDelete: it only
; touches names that match that pattern exactly). Never throws.
BackupPrune(dir, base, keep := 5) {
    try {
        names := []
        Loop Files, dir "\" base ".*.bak", "F"
            names.Push(A_LoopFileName)
        for name in DiagBackupsToDelete(names, base, keep)
            try FileDelete(dir "\" name)
    }
}

; The only place that writes to the clipboard: the text always goes through the masking.
DiagClipboardSet(text, literals := "") {
    A_Clipboard := DiagMaskText(text, literals)
}

; Exact values that must not appear in the report: they are read only to mask them (never shown or copied):
; webhook and VIP links, mention ID, Roblox names from the log (host and party, from [Multiplayer] in
; Settings.tds), Windows user, profile and OneDrive folder.
DiagSensitiveLiterals() {
    global SettingsFile, BotToken
    list := [A_UserName]
    for pair in [["Webhook", "Link"], ["Webhook", "Link2"], ["Webhook", "WebhookUserID"], ["Options", "VipLink"]] {
        try list.Push(IniRead(SettingsFile, pair[1], pair[2], ""))
    }
    for pair in [["Multiplayer", "HostName"], ["Multiplayer", "PartyMembers"]] {
        try {
            for name in DiagPartyNames(IniRead(SettingsFile, pair[1], pair[2], ""))
                list.Push(name)
        }
    }
    try list.Push(BotToken)
    for name in ["USERPROFILE", "OneDrive", "OneDriveConsumer", "OneDriveCommercial"] {
        try list.Push(EnvGet(name))
    }
    return list
}

DiagCopyReport(id) {
    global ver
    literals := DiagSensitiveLiterals()
    DiagSetStatus(id, "Collecting...", "AAAAAA")
    items := EnvEvaluate(SetupProbeRaw())
    SetupPageApply(items)
    window := DiagRobloxInfo()
    detections := [], note := ""
    if (!window.found) {
        note := "Skipped: Roblox window not found"
    } else if (DiagStrategyRunning()) {
        note := "Skipped: a strategy is running"
    } else {
        scan := DiagFrontAndScan()
        if (scan.cancelled) {
            DiagSetStatus(id, "Cancelled", "AAAAAA")
            return
        }
        note := scan.note
        for hit in scan.results
            detections.Push(hit)
    }
    report := DiagBuildReport({version: ver, time: FormatTime(, "yyyy-MM-dd HH:mm:ss"),
        os: "Windows " A_OSVersion (A_Is64bitOS ? " 64-bit" : " 32-bit") ", AutoHotkey " A_AhkVersion,
        items: items, window: window, detections: detections, detectNote: note, logLines: DiagReadLogTail(30),
        literals: literals})
    DiagClipboardSet(report, literals)
    DiagSetStatus(id, "Report copied. Review it before sharing.", "06D6A0")
}
