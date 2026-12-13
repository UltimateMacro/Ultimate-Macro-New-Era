; "Reset Config" dialog of the Setup tab. Lists what is reset and what is kept and touches nothing until the
; user presses "Reset". Only changes Settings.tds: first saves a timestamped copy in Backups (the 5 most
; recent are kept), applies IniDelete (the file is UTF-16, never rewritten as text) to a temporary copy in the
; same folder and swaps it in with FileMove only if there were no failures. Does not delete logs, strategies or recordings.
; The plan lives in Diagnostics.ahk.

ResetConfigNotice(text, type := "") {
    ModernMsgBox("Reset Config", text, "OK", type)
}

ResetConfigBullets(list) {
    out := ""
    for text in list
        out .= (out = "" ? "" : "`n") Chr(0x2022) " " text
    return out
}

ResetConfigOpen(*) {
    global ResetConfigDlg, MainGui, SettingsFile
    if (IsSet(ResetConfigDlg) && IsObject(ResetConfigDlg)) {
        try WinActivate("ahk_id " ResetConfigDlg.gui.Hwnd)
        return
    }
    if (DiagStrategyRunning()) {
        ResetConfigNotice("A strategy is running. Stop it before resetting.", "WARNING")
        return
    }
    plan := DiagResetItems()
    width := 460
    dlg := Gui("+Owner" MainGui.Hwnd, "Reset Config")
    dlg.MarginX := 0, dlg.MarginY := 0
    AppearanceDarkCaption(dlg)
    dlg.BackColor := MacroAppearance.Color("background", "121212")
    AppearanceFont(dlg, "s9 Norm cAAAAAA", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y16 w" (width - 40) " h20 BackgroundTrans", "Nothing happens until you press Reset.")
    y := 48
    for block in [["Will Be Reset", plan.reset], ["Will Be Kept", plan.keep]] {
        AppearanceFont(dlg, "s10 Norm c3A86FF", "Segoe UI")
        AppearanceAdd(dlg, "Text", "x20 y" y " w" (width - 40) " h22 BackgroundTrans", block[1])
        AppearanceAdd(dlg, "Progress", "x20 y" (y + 24) " w" (width - 40) " h1 Background333333", 0)
        y += 32
        AppearanceFont(dlg, "s9 Norm cE2E4E7", "Segoe UI")
        AppearanceAdd(dlg, "Text", "x20 y" y " w" (width - 40) " h" (block[2].Length * 16) " BackgroundTrans", ResetConfigBullets(block[2]))
        y += block[2].Length * 16 + 14
    }
    AppearanceFont(dlg, "s9 Norm cFFB703", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y" y " w" (width - 40) " h40 BackgroundTrans",
        "Settings.tds is copied to Backups first. Also resets settings of other Ultimate Macro builds that share this file.")
    y += 48
    state := {gui: dlg}
    reset := AppearanceDarkButton(dlg, "x" (width - 20 - 100 - 8 - 110) " y" y " w110 h30", "Reset")
    cancel := AppearanceDarkButton(dlg, "x" (width - 20 - 100) " y" y " w100 h30 Default", "Cancel", true)
    try {
        ResetConfigDlg := state
        reset.OnEvent("Click", ResetConfigApply.Bind(state))
        cancel.OnEvent("Click", ResetConfigClose.Bind(state))
        dlg.OnEvent("Escape", ResetConfigClose.Bind(state))
        dlg.OnEvent("Close", ResetConfigClose.Bind(state))
        ApplyMacroDarkControls(dlg)
        height := y + 30 + 16
        WinGetPos(&ownerX, &ownerY, &ownerW, &ownerH, "ahk_id " MainGui.Hwnd)
        scale := A_ScreenDPI / 96
        try WinSetEnabled(false, "ahk_id " MainGui.Hwnd)
        dlg.Show("x" Round(ownerX + (ownerW - width * scale) / 2) " y" Round(ownerY + (ownerH - height * scale) / 2)
            " w" width " h" height)
    } catch as openErr {
        ResetConfigClose(state)
        ResetConfigNotice("Could not open the Reset Config window:`n" openErr.Message, "WARNING")
    }
}

ResetConfigClose(state, *) {
    global ResetConfigDlg, MainGui
    ResetConfigDlg := ""
    try WinSetEnabled(true, "ahk_id " MainGui.Hwnd)
    try state.gui.Destroy()
    try WinActivate("ahk_id " MainGui.Hwnd)
}

; The only place that changes Settings.tds: invoked only from the dialog's "Reset" button.
ResetConfigApply(state, *) {
    global SettingsFile
    if (DiagStrategyRunning()) {
        ResetConfigNotice("A strategy is running. Stop it before resetting.", "WARNING")
        return
    }
    if !FileExist(SettingsFile) {
        ResetConfigClose(state)
        ResetConfigNotice("There is no Settings.tds to reset yet.")
        return
    }
    ; Pending GUI saves: flushed now so they do not rewrite old values after the reset.
    try SettingsFlush()
    try SetTimer(SaveScrollDownAmount, 0)
    try SetTimer(SaveLossRestartAt, 0)
    backupDir := A_AppData "\Ultimate_Macro\Backups"
    backupPath := backupDir "\" DiagBackupName("Settings.tds.before-reset", FormatTime(, "yyyyMMdd-HHmmss"))
    try {
        DirCreate(backupDir)
        FileCopy(SettingsFile, backupPath, 1)
        if (FileGetSize(backupPath) != FileGetSize(SettingsFile))
            throw Error("The copy is incomplete.")
    } catch as err {
        ResetConfigNotice("Could not back up Settings.tds. Nothing was reset.`n" err.Message, "WARNING")
        return
    }
    try BackupPrune(backupDir, "Settings.tds.before-reset", 5)
    ; Everything is deleted on a temporary copy; the original is replaced only if there were no failures.
    tempPath := SettingsFile ".um-reset." A_TickCount
    failures := 0
    try {
        FileCopy(SettingsFile, tempPath, 1)
        if (FileGetSize(tempPath) != FileGetSize(SettingsFile))
            throw Error("The temporary copy is incomplete.")
        stamp := FileGetTime(SettingsFile, "M") "|" FileGetSize(SettingsFile)
        layout := Map()
        for section in StrSplit(IniRead(tempPath), "`n", "`r") {
            if (section != "")
                layout[section] := DiagIniKeys(IniRead(tempPath, section))
        }
        for act in DiagResetActions(layout) {
            try {
                if (act.op = "section")
                    IniDelete(tempPath, act.section)
                else
                    IniDelete(tempPath, act.section, act.key)
            } catch
                failures += 1
        }
        ; If another macro saved the file in the meantime, that write is not overwritten.
        if (failures = 0 && FileGetTime(SettingsFile, "M") "|" FileGetSize(SettingsFile) != stamp)
            throw Error("Settings.tds changed during the reset.")
        if (failures = 0)
            FileMove(tempPath, SettingsFile, 1)
    } catch
        failures += 1
    if (failures) {
        try FileDelete(tempPath)
        MacroLogWrite("Reset Config: failed (" failures " failures); Settings.tds left unchanged")
        ResetConfigClose(state)
        ResetConfigNotice("Settings could not be reset. Settings.tds was not changed. Your copy is in the Backups folder.", "WARNING")
        return
    }
    MacroLogWrite("Reset Config: Settings.tds reset")
    ResetConfigClose(state)
    ResetConfigRestartAsk()
}

; After the reset it asks to restart: the old values stay in memory until then.
ResetConfigRestartAsk() {
    global MainGui
    width := 380
    dlg := Gui("+Owner" MainGui.Hwnd, "Reset Config")
    dlg.MarginX := 0, dlg.MarginY := 0
    AppearanceDarkCaption(dlg)
    dlg.BackColor := MacroAppearance.Color("background", "121212")
    AppearanceFont(dlg, "s9 Norm cE2E4E7", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y16 w" (width - 40) " h60 BackgroundTrans",
        "Settings were reset. Restart the macro now. Until then, changing a setting can bring old values back.")
    restart := AppearanceDarkButton(dlg, "x" (width - 20 - 120) " y88 w120 h30 Default", "Restart Now", true)
    later := AppearanceDarkButton(dlg, "x" (width - 20 - 120 - 8 - 90) " y88 w90 h30", "Later")
    state := {gui: dlg}
    try {
        restart.OnEvent("Click", ResetConfigRestartClose.Bind(state, true))
        later.OnEvent("Click", ResetConfigRestartClose.Bind(state, false))
        dlg.OnEvent("Escape", ResetConfigRestartClose.Bind(state, false))
        dlg.OnEvent("Close", ResetConfigRestartClose.Bind(state, false))
        WinGetPos(&ownerX, &ownerY, &ownerW, &ownerH, "ahk_id " MainGui.Hwnd)
        scale := A_ScreenDPI / 96
        try WinSetEnabled(false, "ahk_id " MainGui.Hwnd)
        dlg.Show("x" Round(ownerX + (ownerW - width * scale) / 2) " y" Round(ownerY + (ownerH - 134 * scale) / 2) " w" width " h134")
    } catch {
        ResetConfigRestartClose(state, false)
    }
}

ResetConfigRestartClose(state, restartNow, *) {
    global MainGui
    try WinSetEnabled(true, "ahk_id " MainGui.Hwnd)
    try state.gui.Destroy()
    try WinActivate("ahk_id " MainGui.Hwnd)
    if (restartNow)
        SafeReload("Reset Config")
}
