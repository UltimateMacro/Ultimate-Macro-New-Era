; "Fix All" dialog of the Setup tab. Lists exactly what it would change and touches nothing until the user
; presses "Apply Selected". The automatic items are low risk and checked by default; the resolution (intrusive) comes
; unchecked and the rest (HDR, night light, scaling) is manual with a link to Windows Settings.

SetupNotice(text, type := "") {
    ModernMsgBox("Fix All", text, "OK", type)
}

SetupFixOpen(*) {
    global SetupFixDlg, MainGui
    if (IsSet(SetupFixDlg) && IsObject(SetupFixDlg)) {
        try WinActivate("ahk_id " SetupFixDlg.gui.Hwnd)
        return
    }
    if (DiagStrategyRunning()) {
        SetupNotice("A strategy is running. Stop it before changing settings.", "WARNING")
        return
    }
    try {
        raw := SetupProbeRaw()
        items := EnvEvaluate(raw)
        changes := EnvBuildChanges(items, {resolution: SetupCanSetResolution()})
    } catch as err {
        SetupNotice("Could not check your settings:`n" err.Message, "WARNING")
        return
    }
    SetupPageApply(items)
    if (changes.Length = 0) {
        SetupNotice("Nothing to fix right now.")
        return
    }

    width := 460
    dlg := Gui("+Owner" MainGui.Hwnd, "Fix All")
    dlg.MarginX := 0, dlg.MarginY := 0
    AppearanceDarkCaption(dlg)
    dlg.BackColor := MacroAppearance.Color("background", "121212")
    AppearanceFont(dlg, "s9 Norm cAAAAAA", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y16 w" (width - 40) " h20 BackgroundTrans", "Pick what to change. Nothing happens until you apply.")
    y := 48
    checks := Map()
    autoList := [], manualList := []
    for index, change in changes {
        if (change.auto)
            autoList.Push(index)
        else
            manualList.Push(index)
    }
    xmlOpen := false
    if (autoList.Length) {
        AppearanceFont(dlg, "s10 Norm c3A86FF", "Segoe UI")
        AppearanceAdd(dlg, "Text", "x20 y" y " w" (width - 40) " h22 BackgroundTrans", "Automatic Changes")
        AppearanceAdd(dlg, "Progress", "x20 y" (y + 24) " w" (width - 40) " h1 Background333333", 0)
        y += 34
        AppearanceFont(dlg, "s9 Norm cE2E4E7", "Segoe UI")
        for index in autoList {
            ctrl := AppearanceAdd(dlg, "Checkbox", "x20 y" y " w" (width - 40) " h24" (changes[index].checked ? " Checked" : ""), changes[index].text)
            checks[index] := ctrl
            y += 28
            if (changes[index].kind = "xml")
                xmlOpen := true
        }
        if (xmlOpen && SetupRobloxRunning()) {
            AppearanceFont(dlg, "s9 Norm cFFB703", "Segoe UI")
            AppearanceAdd(dlg, "Text", "x20 y" y " w" (width - 40) " h20 BackgroundTrans", "Roblox is open. Close it before applying Roblox changes.")
            y += 24
        }
        y += 8
    }
    if (manualList.Length) {
        AppearanceFont(dlg, "s10 Norm c3A86FF", "Segoe UI")
        AppearanceAdd(dlg, "Text", "x20 y" y " w" (width - 40) " h22 BackgroundTrans", "Manual Steps")
        AppearanceAdd(dlg, "Progress", "x20 y" (y + 24) " w" (width - 40) " h1 Background333333", 0)
        y += 34
        for index in manualList {
            AppearanceFont(dlg, "s9 Norm cE2E4E7", "Segoe UI")
            AppearanceAdd(dlg, "Text", "x20 y" y " w" (width - 40 - 124) " h26 0x200 +0x8000 BackgroundTrans", changes[index].text)
            if (changes[index].uri != "") {
                open := AppearanceDarkButton(dlg, "x" (width - 20 - 116) " y" y " w116 h26", "Open Settings")
                open.OnEvent("Click", SetupOpenSettings.Bind(changes[index].uri))
            }
            y += 32
        }
        y += 4
    }
    state := {gui: dlg, changes: changes, checks: checks, xmlText: raw["xmlText"], xmlBom: raw["xmlBom"]}
    apply := AppearanceDarkButton(dlg, "x" (width - 20 - 130) " y" y " w130 h30 Default", "Apply Selected", true)
    cancel := AppearanceDarkButton(dlg, "x" (width - 20 - 130 - 8 - 90) " y" y " w90 h30", "Cancel")
    try {
        SetupFixDlg := state
        apply.OnEvent("Click", SetupFixApply.Bind(state))
        cancel.OnEvent("Click", SetupFixClose.Bind(state))
        dlg.OnEvent("Escape", SetupFixClose.Bind(state))
        dlg.OnEvent("Close", SetupFixClose.Bind(state))
        ApplyMacroDarkControls(dlg)

        height := y + 30 + 16
        WinGetPos(&ownerX, &ownerY, &ownerW, &ownerH, "ahk_id " MainGui.Hwnd)
        scale := A_ScreenDPI / 96
        try WinSetEnabled(false, "ahk_id " MainGui.Hwnd)
        dlg.Show("x" Round(ownerX + (ownerW - width * scale) / 2) " y" Round(ownerY + (ownerH - height * scale) / 2)
            " w" width " h" height)
    } catch as openErr {
        ; A failure on open must not leave the button dead or the main window disabled.
        SetupFixClose(state)
        SetupNotice("Could not open the Fix All window:`n" openErr.Message, "WARNING")
    }
}

SetupFixClose(state, *) {
    global SetupFixDlg, MainGui
    SetupFixDlg := ""
    try WinSetEnabled(true, "ahk_id " MainGui.Hwnd)
    try state.gui.Destroy()
    try WinActivate("ahk_id " MainGui.Hwnd)
}

SetupOpenSettings(uri, *) {
    try Run(uri)
}

; The only place that applies changes: invoked only from the "Apply Selected" button.
SetupFixApply(state, *) {
    if (DiagStrategyRunning()) {
        SetupNotice("A strategy is running. Stop it before changing settings.", "WARNING")
        return
    }
    selected := []
    for index, change in state.changes {
        if (change.auto && state.checks.Has(index) && state.checks[index].Value)
            selected.Push(change)
    }
    if (selected.Length = 0) {
        SetupNotice("Nothing is selected.")
        return
    }
    xmlChanges := []
    for change in selected {
        if (change.kind = "xml")
            xmlChanges.Push(change)
    }
    if (xmlChanges.Length && SetupRobloxRunning()) {
        SetupNotice("Close Roblox and try again.", "WARNING")
        return
    }

    applied := [], failed := [], manual := []
    if (xmlChanges.Length) {
        try {
            SetupApplyXml(state, xmlChanges)
            for change in xmlChanges
                applied.Push(change.text)
        } catch as err {
            for change in xmlChanges
                failed.Push(change.text " (" err.Message ")")
        }
    }
    for change in selected {
        if (change.kind = "taskbar") {
            try {
                SetupApplyTaskbar()
                applied.Push(change.text)
            } catch as err {
                failed.Push(change.text " (" err.Message ")")
            }
        } else if (change.kind = "resolution") {
            try {
                outcome := SetupApplyResolution(state.gui.Hwnd)
                if (outcome = "kept")
                    applied.Push(change.text)
                else if (outcome = "restart")
                    applied.Push(change.text " (Restart required)")
                else
                    failed.Push(change.text " (not kept, previous resolution restored)")
            } catch as err {
                failed.Push(change.text " (" err.Message ")")
            }
        }
    }
    for change in state.changes {
        if (!change.auto)
            manual.Push(change.text)
    }
    for text in applied
        LogToConsole("Setup: applied - " text)
    for text in failed
        LogToConsole("Setup: failed - " text)

    SetupFixClose(state)
    SetupPageRefresh()
    SetupNotice(SetupFixReport(applied, manual, failed), failed.Length ? "WARNING" : "")
}

SetupFixReport(applied, manual, failed) {
    report := ""
    if (applied.Length)
        report .= "Applied:`n" SetupBullets(applied) "`n"
    if (manual.Length)
        report .= "Needs manual action:`n" SetupBullets(manual) "`n"
    for text in failed
        report .= "Failed: " text "`n"
    return RTrim(report, "`n")
}

SetupBullets(list) {
    out := ""
    for text in list
        out .= "- " text "`n"
    return out
}

; Fail-closed: if the check fails, it is treated as "open". Includes the Microsoft Store version.
SetupRobloxRunning() {
    try {
        if (ProcessExist("RobloxPlayerBeta.exe") || ProcessExist("Windows10Universal.exe") || GetRobloxHWND())
            return true
        return false
    }
    return true
}

; Writes the values to GlobalBasicSettings_13.xml: with Roblox closed, prior backup, temp file and FileMove.
; If the file changed since the dialog was opened, it writes nothing.
SetupApplyXml(state, changes) {
    path := SetupXmlPath()
    if (SetupRobloxRunning())
        throw Error("Close Roblox and try again")
    current := SetupReadXmlFile(path)
    if !(current.text == state.xmlText && current.bom = state.xmlBom)
        throw Error("The Roblox settings file changed; run Re-check and try again")
    text := current.text
    for change in changes
        text := EnvXmlSet(text, change.xmlName, change.xmlValue)
    backupDir := A_AppData "\Ultimate_Macro\Backups"
    backupPath := backupDir "\" DiagBackupName("GlobalBasicSettings_13.xml", FormatTime(, "yyyyMMdd-HHmmss"))
    DirCreate(backupDir)
    FileCopy(path, backupPath, 1)
    BackupPrune(backupDir, "GlobalBasicSettings_13.xml", 5)
    tempPath := path ".um-tmp"
    try {
        out := EnvXmlEncode(text, current.bom)
        written := 0
        file := FileOpen(tempPath, "w", "CP0")
        try {
            written := file.RawWrite(out, out.Size)
        } finally {
            file.Close()
        }
        if (written != out.Size)
            throw Error("Could not write the whole file")
        FileMove(tempPath, path, 1)
    } catch as err {
        try FileDelete(tempPath)
        throw err
    }
}

SetupApplyTaskbar() {
    abd := Buffer(A_PtrSize = 8 ? 48 : 36, 0)
    NumPut("UInt", abd.Size, abd, 0)
    state := DllCall("shell32\SHAppBarMessage", "UInt", 0x4, "Ptr", abd, "UPtr")
    if !(state & 1)
        return
    if (tray := WinExist("ahk_class Shell_TrayWnd"))
        NumPut("Ptr", tray, abd, A_PtrSize)
    NumPut("Ptr", state & ~1, abd, A_PtrSize = 8 ? 40 : 32)
    DllCall("shell32\SHAppBarMessage", "UInt", 0xA, "Ptr", abd, "UPtr")
    Loop 8 {
        Sleep(100)
        if (SetupTaskbarState() = 0)
            return
    }
    throw Error("Windows did not apply the change")
}

; Best 1920x1080 mode with the same bits per pixel and orientation as the current one, non-interlaced
; (highest refresh rate), or 0 if none exists.
SetupFindMode1080() {
    current := Buffer(220, 0)
    NumPut("UShort", 220, current, 68)
    if !DllCall("user32\EnumDisplaySettingsW", "Ptr", 0, "Int", -1, "Ptr", current, "Int")
        return 0
    bits := NumGet(current, 168, "UInt")
    orientation := NumGet(current, 84, "UInt")
    currentHz := NumGet(current, 184, "UInt")
    best := 0, bestHz := -1
    probe := Buffer(220, 0)
    Loop 4000 {
        NumPut("UShort", 220, probe, 68)
        if !DllCall("user32\EnumDisplaySettingsW", "Ptr", 0, "Int", A_Index - 1, "Ptr", probe, "Int")
            break
        if (NumGet(probe, 172, "UInt") = 1920 && NumGet(probe, 176, "UInt") = 1080 && NumGet(probe, 168, "UInt") = bits
            && NumGet(probe, 180, "UInt") = 0 && NumGet(probe, 84, "UInt") = orientation
            && bestHz != currentHz && (NumGet(probe, 184, "UInt") = currentHz || NumGet(probe, 184, "UInt") > bestHz)) {
            bestHz := NumGet(probe, 184, "UInt") ; keeps the current refresh rate if it exists; otherwise the highest
            best := Buffer(220, 0)
            DllCall("kernel32\RtlMoveMemory", "Ptr", best, "Ptr", probe, "UPtr", 220)
        }
    }
    return best
}

SetupCanSetResolution() {
    try return SetupFindMode1080() != 0
    return false
}

; The only call to ChangeDisplaySettingsExW. mode 0 with flags 0 returns the display to the mode saved in the registry.
SetupDisplayChange(mode, flags) {
    return DllCall("user32\ChangeDisplaySettingsExW", "Ptr", 0, "Ptr", mode, "Ptr", 0, "UInt", flags, "Ptr", 0, "Int")
}

; Resolution: CDS_TEST (0x2), temporary mode (flags 0), "Keep this resolution?" dialog with a countdown and, only with
; Keep, it is saved (CDS_UPDATEREGISTRY 0x1). Otherwise it goes back to the previous mode. Returns "kept", "reverted" or "restart"
; (DISP_CHANGE_RESTART = 1: a restart is needed; not a failure).
SetupApplyResolution(ownerHwnd := 0) {
    mode := SetupFindMode1080()
    if !mode
        throw Error("This display has no 1920x1080 mode")
    NumPut("UInt", 0x5C0080, mode, 72) ; DM_BITSPERPEL | DM_PELSWIDTH | DM_PELSHEIGHT | DM_DISPLAYFREQUENCY | DM_DISPLAYORIENTATION
    ; If Windows asks for a restart for this mode it cannot be tested before saving it: it is left as a manual step.
    result := SetupDisplayChange(mode, 0x2)
    if (result = 1)
        throw Error("Windows needs a restart for this mode. Change it in Display settings")
    if (result != 0)
        throw Error("Windows rejected the mode (code " result ")")
    result := SetupDisplayChange(mode, 0)
    if (result = 1)
        throw Error("Windows needs a restart for this mode. Change it in Display settings")
    if (result != 0)
        throw Error("Windows could not apply the mode (code " result ")")
    keep := false
    try keep := SetupResolutionConfirm(ownerHwnd)
    if !keep {
        if (SetupDisplayChange(0, 0) != 0)
            throw Error("Windows could not restore the previous resolution. Open Display settings to change it back")
        return "reverted"
    }
    result := SetupDisplayChange(mode, 0x1)
    if (result = 1)
        return "restart"
    if (result != 0) {
        SetupDisplayChange(0, 0)
        throw Error("Windows could not save the mode (code " result ")")
    }
    return "kept"
}

; "Keep this resolution?" with a 15 s countdown (SetTimer). Revert is the default button and also what happens on
; close or timeout. true only if the user presses Keep. Bounded wait: 16 s at most.
SetupResolutionConfirm(ownerHwnd := 0) {
    state := {choice: "", left: 15, label: 0}
    width := 380
    dlg := Gui("+AlwaysOnTop" (ownerHwnd ? " +Owner" ownerHwnd : ""), "Keep this resolution?")
    dlg.MarginX := 0, dlg.MarginY := 0
    AppearanceDarkCaption(dlg)
    dlg.BackColor := MacroAppearance.Color("background", "121212")
    AppearanceFont(dlg, "s9 Norm cE2E4E7", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y16 w" (width - 40) " h20 BackgroundTrans", "The display is now 1920x1080.")
    state.label := AppearanceAdd(dlg, "Text", "x20 y40 w" (width - 40) " h20 BackgroundTrans", "Reverting in 15 s unless you keep it.")
    keep := AppearanceDarkButton(dlg, "x" (width - 20 - 100 - 8 - 110) " y76 w110 h30", "Keep")
    revert := AppearanceDarkButton(dlg, "x" (width - 20 - 100) " y76 w100 h30 Default", "Revert", true)
    keep.OnEvent("Click", (*) => state.choice := "keep")
    revert.OnEvent("Click", (*) => state.choice := "revert")
    dlg.OnEvent("Escape", (*) => state.choice := "revert")
    dlg.OnEvent("Close", (*) => state.choice := "revert")
    tick := SetupResolutionTick.Bind(state)
    if (ownerHwnd)
        try WinSetEnabled(false, "ahk_id " ownerHwnd)
    try {
        SetTimer(tick, 1000)
        dlg.Show("w" width " h122")
        revert.Focus()
        deadline := A_TickCount + 15500
        while (state.choice = "" && A_TickCount < deadline)
            Sleep(50)
        ; Keep only counts within the deadline, even if the countdown timer lags.
        if (A_TickCount >= deadline)
            state.choice := "revert"
    } finally {
        SetTimer(tick, 0)
        if (ownerHwnd)
            try WinSetEnabled(true, "ahk_id " ownerHwnd)
        try dlg.Destroy()
    }
    return state.choice = "keep"
}

SetupResolutionTick(state) {
    if (state.choice != "")
        return
    state.left -= 1
    if (state.left <= 0) {
        state.choice := "revert"
        return
    }
    try state.label.Text := "Reverting in " state.left " s unless you keep it."
}
