; Setup tab: environment checklist (Windows and Roblox). Read-only: the check runs when the tab is
; opened and on "Re-check", never on a timer. The pure logic lives in EnvCheck.ahk and the changes
; (always after a confirmation) in SetupFixDialog.ahk.

SetupPageBuild(gui) {
    global SetupRows := Map(), SetupControls := [], SetupItems := [], SetupLast := Map()
    global SetupSummaryCtrl, SetupRecheckBtn, SetupFixBtn
    left := 24, right := 332
    AppearanceFont(gui, "s10 Norm c3A86FF", "Segoe UI")
    for group in [["Windows", left, 284], ["Roblox", right, 344]] {
        SetupControls.Push(AppearanceAdd(gui, "Text", "x" group[2] " y94 w" group[3] " h22 Hidden BackgroundTrans", group[1]))
        SetupControls.Push(AppearanceAdd(gui, "Progress", "x" group[2] " y116 w" group[3] " h1 Hidden Background333333", 0))
    }
    count := Map("Windows", 0, "Roblox", 0)
    for row in EnvLayout() {
        isWindows := row[2] = "Windows"
        x := isWindows ? left : right
        colW := isWindows ? 284 : 344
        y := 126 + count[row[2]] * 31
        count[row[2]] += 1
        valueX := x + 16 + 104
        AppearanceFont(gui, "s11 Norm c71717A", "Segoe UI")
        dot := AppearanceAdd(gui, "Text", "x" x " y" y " w16 h24 0x200 Hidden BackgroundTrans", Chr(0x25CB))
        AppearanceFont(gui, "s9 Norm cE2E4E7", "Segoe UI")
        label := AppearanceAdd(gui, "Text", "x" (x + 16) " y" y " w104 h24 0x200 Hidden BackgroundTrans", row[3])
        AppearanceFont(gui, "s9 Norm cAAAAAA", "Segoe UI")
        value := AppearanceAdd(gui, "Text", "x" valueX " y" y " w" (x + colW - valueX) " h24 0x200 +0x8000 Right Hidden BackgroundTrans", "")
        SetupRows[row[1]] := {dot: dot, label: label, value: value}
        SetupControls.Push(dot, label, value)
    }
    AppearanceFont(gui, "s10 Norm cAAAAAA", "Segoe UI")
    SetupSummaryCtrl := AppearanceAdd(gui, "Text", "x" left " y314 w416 h24 0x200 Hidden BackgroundTrans", "")
    AppearanceFont(gui, "s9 Norm cFFFFFF", "Segoe UI")
    SetupRecheckBtn := AppearanceDarkButton(gui, "x448 y312 w110 h28 Hidden", "Re-check")
    SetupFixBtn := AppearanceDarkButton(gui, "x566 y312 w110 h28 Hidden", "Fix All…", true)
    SetupRecheckBtn.OnEvent("Click", SetupPageRefresh)
    SetupFixBtn.OnEvent("Click", SetupFixOpen)
    SetupControls.Push(SetupSummaryCtrl, SetupRecheckBtn, SetupFixBtn)
    for ctrl in DiagnosticsBuild(gui)
        SetupControls.Push(ctrl)
}

SetupPageShow() {
    global SetupControls
    SetupPageRefresh()
    for ctrl in SetupControls
        ctrl.Visible := true
}

; Reads the system, evaluates and paints the list. A read failure leaves the row gray; never throws.
SetupPageRefresh(*) {
    try {
        items := EnvEvaluate(SetupProbeRaw())
    } catch {
        SetupSetSummary("Could not run the checks", "FF5964")
        return
    }
    SetupPageApply(items)
}

SetupPageApply(items) {
    global SetupRows, SetupItems
    SetupItems := items
    severity := 0
    for item in items {
        row := SetupRows.Get(item.id, 0)
        if !row
            continue
        SetupUpdate(row.dot, item.state = "unknown" ? Chr(0x25CB) : Chr(0x25CF), SetupStateColor(item.state))
        SetupUpdate(row.value, item.detail, item.state = "bad" || item.state = "warn" ? "E2E4E7" : "AAAAAA")
        severity := Max(severity, item.state = "bad" ? 3 : item.state = "warn" ? 2 : 0)
    }
    summary := EnvSummary(items)
    SetupSetSummary(summary, severity = 3 ? "FF5964" : severity = 2 ? "FFB703" : summary = "All set" ? "06D6A0" : "AAAAAA")
}

SetupStateColor(state) => state = "ok" ? "06D6A0" : state = "warn" ? "FFB703" : state = "bad" ? "FF5964" : "71717A"

SetupSetSummary(text, color) {
    global SetupSummaryCtrl
    SetupUpdate(SetupSummaryCtrl, text, color)
}

; Changes the text and color of a transparent Text; if visible it hides it for an instant so no remnants are left.
SetupUpdate(ctrl, text, color) {
    global SetupLast
    key := text "|" color
    if (SetupLast.Get(ctrl.Hwnd, "") == key)
        return
    SetupLast[ctrl.Hwnd] := key
    shown := false
    try shown := ctrl.Visible
    if (shown)
        ctrl.Visible := false
    ctrl.Text := text
    AppearanceFont(ctrl, "c" color)
    if (shown)
        ctrl.Visible := true
}

SetupTabCtrl() {
    global TopPages, TabCtrl
    for index, page in TopPages {
        if (page = "Tab6")
            return TabCtrl[index]
    }
    return 0
}

; --- System reading (all read-only; each block isolated in its own try) ---

SetupProbeRaw() {
    raw := Map("physW", 0, "physH", 0, "dpi", 0, "taskbar", -1, "hdr", -1, "night", -1,
        "xmlState", "missing", "xmlText", "", "xmlBom", false)
    try SetupProbeScreen(raw)
    try raw["taskbar"] := SetupTaskbarState()
    try raw["hdr"] := SetupHdrState()
    try raw["night"] := SetupNightLightState()
    try SetupProbeXml(raw)
    return raw
}

SetupProbeScreen(raw) {
    global MainGui
    dc := DllCall("user32\GetDC", "Ptr", 0, "Ptr")
    if (dc) {
        try {
            raw["physW"] := DllCall("gdi32\GetDeviceCaps", "Ptr", dc, "Int", 118, "Int")
            raw["physH"] := DllCall("gdi32\GetDeviceCaps", "Ptr", dc, "Int", 117, "Int")
        } finally DllCall("user32\ReleaseDC", "Ptr", 0, "Ptr", dc)
    }
    if (raw["physW"] < 1 || raw["physH"] < 1)
        raw["physW"] := A_ScreenWidth, raw["physH"] := A_ScreenHeight
    dpiX := 0, dpiY := 0
    ; Resolution and DPI of the same monitor: the primary one (GetDC(0) is also the primary).
    monitor := DllCall("user32\MonitorFromPoint", "Int64", 0, "UInt", 1, "Ptr")
    if (monitor && DllCall("shcore\GetDpiForMonitor", "Ptr", monitor, "Int", 0, "UInt*", &dpiX, "UInt*", &dpiY) = 0 && dpiX > 0)
        raw["dpi"] := dpiX
    else
        raw["dpi"] := A_ScreenDPI
}

; ABM_GETSTATE: bit 1 = auto-hide. -1 on failure.
SetupTaskbarState() {
    abd := Buffer(A_PtrSize = 8 ? 48 : 36, 0)
    NumPut("UInt", abd.Size, abd, 0)
    try return (DllCall("shell32\SHAppBarMessage", "UInt", 0x4, "Ptr", abd, "UPtr") & 1) ? 1 : 0
    return -1
}

; HDR active on some display (DisplayConfig, documented API). -1 if it cannot be read.
SetupHdrState() {
    numPaths := 0, numModes := 0
    try {
        if (DllCall("user32\GetDisplayConfigBufferSizes", "UInt", 2, "UInt*", &numPaths, "UInt*", &numModes) != 0 || numPaths = 0)
            return -1
        paths := Buffer(numPaths * 72, 0)
        modes := Buffer(numModes * 64, 0)
        if (DllCall("user32\QueryDisplayConfig", "UInt", 2, "UInt*", &numPaths, "Ptr", paths, "UInt*", &numModes, "Ptr", modes, "Ptr", 0) != 0)
            return -1
        hdr := 0
        Loop numPaths {
            offset := (A_Index - 1) * 72
            info := Buffer(32, 0)
            NumPut("Int", 9, info, 0)
            NumPut("UInt", 32, info, 4)
            NumPut("Int64", NumGet(paths, offset + 20, "Int64"), info, 8)
            NumPut("UInt", NumGet(paths, offset + 28, "UInt"), info, 16)
            if (DllCall("user32\DisplayConfigGetDeviceInfo", "Ptr", info) = 0 && (NumGet(info, 20, "UInt") & 2))
                hdr := 1
        }
        return hdr
    }
    return -1
}

; Night light: reads (does not write) the state Windows stores. -1 if it cannot be read.
SetupNightLightState() {
    data := ""
    try data := RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\CloudStore\Store\DefaultAccount\Current\default$windows.data.bluelightreduction.bluelightreductionstate\windows.data.bluelightreduction.bluelightreductionstate", "Data")
    if (data = "")
        return -1
    return RegExMatch(data, "i)43420100.{10,}?434201001000") ? 1 : 0
}

SetupXmlPath() => EnvGet("LOCALAPPDATA") "\Roblox\GlobalBasicSettings_13.xml"

; Reads the XML as bytes and decodes it without losing the BOM. Throws if it is not clean UTF-8 or is huge.
SetupReadXmlFile(path) {
    file := FileOpen(path, "r")
    try {
        size := file.Length
        if (size < 1 || size > 2097152)
            throw Error("Unexpected file size.")
        buf := Buffer(size)
        file.Pos := 0 ; FileOpen skips the BOM; here all the bytes are read
        if (file.RawRead(buf, size) != size)
            throw Error("Could not read the whole file.")
    } finally file.Close()
    return EnvXmlDecode(buf)
}

SetupProbeXml(raw) {
    path := SetupXmlPath()
    if !FileExist(path) {
        raw["xmlState"] := "missing"
        return
    }
    try {
        xml := SetupReadXmlFile(path)
        raw["xmlText"] := xml.text, raw["xmlBom"] := xml.bom, raw["xmlState"] := "ok"
    } catch {
        raw["xmlState"] := "unreadable"
    }
}

; --- First-launch welcome: a single message that only switches tabs ---

; Only on a real first launch: Settings.tds did not exist before this launch (g_SettingsExistedAtLaunch) and the macro
; has never started a strategy (g_IsFirstLaunch). Anyone who already had Settings.tds is just marked, seeing nothing.
; If another modal dialog or a running strategy is present, it does not mark and retries a few times (limit: 5 attempts).
SetupWelcomeMaybe(*) {
    global autoRun, SettingsFile, MainGui, g_SettingsExistedAtLaunch, g_IsFirstLaunch
    static tries := 0
    try {
        if (IniRead(SettingsFile, "Options", "SetupWelcomeShown", 0) = 1)
            return
        if (g_SettingsExistedAtLaunch || g_IsFirstLaunch != 1) {
            IniWrite(1, SettingsFile, "Options", "SetupWelcomeShown")
            return
        }
        if (autoRun = 1 || DiagStrategyRunning() || !DllCall("user32\IsWindowEnabled", "Ptr", MainGui.Hwnd, "Int")) {
            if (++tries < 5)
                SetTimer(SetupWelcomeMaybe, -2000)
            return
        }
        IniWrite(1, SettingsFile, "Options", "SetupWelcomeShown")
    } catch {
        return
    }
    SetupWelcomeOpen()
}

SetupWelcomeOpen() {
    global MainGui
    width := 380
    dlg := Gui("+Owner" MainGui.Hwnd, "Setup")
    dlg.MarginX := 0, dlg.MarginY := 0
    AppearanceDarkCaption(dlg)
    dlg.BackColor := MacroAppearance.Color("background", "121212")
    AppearanceFont(dlg, "s10 Norm c3A86FF", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y16 w" (width - 40) " h22 BackgroundTrans", "Welcome")
    AppearanceFont(dlg, "s9 Norm cE2E4E7", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y44 w" (width - 40) " h40 BackgroundTrans", "New here? The Setup tab checks your Windows and Roblox settings.")
    open := AppearanceDarkButton(dlg, "x" (width - 20 - 110) " y96 w110 h30 Default", "Open Setup", true)
    later := AppearanceDarkButton(dlg, "x" (width - 20 - 110 - 8 - 90) " y96 w90 h30", "Not now")
    state := {gui: dlg}
    try {
        open.OnEvent("Click", SetupWelcomeClose.Bind(state, true))
        later.OnEvent("Click", SetupWelcomeClose.Bind(state, false))
        dlg.OnEvent("Escape", SetupWelcomeClose.Bind(state, false))
        dlg.OnEvent("Close", SetupWelcomeClose.Bind(state, false))
        WinGetPos(&ownerX, &ownerY, &ownerW, &ownerH, "ahk_id " MainGui.Hwnd)
        scale := A_ScreenDPI / 96
        try WinSetEnabled(false, "ahk_id " MainGui.Hwnd)
        dlg.Show("x" Round(ownerX + (ownerW - width * scale) / 2) " y" Round(ownerY + (ownerH - 142 * scale) / 2) " w" width " h142")
    } catch {
        SetupWelcomeClose(state, false)
    }
}

SetupWelcomeClose(state, goToSetup, *) {
    global MainGui
    try WinSetEnabled(true, "ahk_id " MainGui.Hwnd)
    try state.gui.Destroy()
    try WinActivate("ahk_id " MainGui.Hwnd)
    if (goToSetup && (tab := SetupTabCtrl()))
        SelectTab(tab)
}
