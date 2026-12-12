; "Strategy Modifiers" window of the Main tab: view and edit the modifiers of Strategy 1's .strat.
; The pure logic and the safe write live in StratModifiers.ahk; here there is only GUI and state.

; Summary text next to the Main button ("None" / "3 active"); reads Strategy 1's .strat.
StratModRefreshSummary() {
    global StratModSummaryCtrl, Strategy1Ctrl
    if !IsSet(StratModSummaryCtrl) || !IsSet(Strategy1Ctrl)
        return
    summary := "None"
    try {
        path := Trim(Strategy1Ctrl.Value)
        if (path != "" && FileExist(path))
            summary := StratModSummary(StratModParse(StratModLoad(path)))
    }
    StratModSummaryCtrl.Text := summary
}

StratModNotice(text) {
    ModernMsgBox("Strategy Modifiers", text, "OK", "WARNING")
}

StratModOpen(*) {
    global StratModDlg, Strategy1Ctrl, MainGui
    if (IsSet(StratModDlg) && IsObject(StratModDlg)) {
        try WinActivate("ahk_id " StratModDlg.gui.Hwnd)
        return
    }
    path := Trim(Strategy1Ctrl.Value)
    if (path = "" || !FileExist(path)) {
        StratModNotice("Load a strategy first: pick an existing .strat file in Strategy before editing its modifiers.")
        return
    }
    try {
        loaded := StratModLoad(path)
        original := StratModParse(loaded)
    } catch as err {
        StratModNotice("Could not read the strategy file:`n" err.Message)
        return
    }
    active := Map()
    for name in original {
        known := StratModCanonical(name)
        if (known != "")
            active[known] := true
    }

    dlg := Gui("+Owner" MainGui.Hwnd, "Strategy Modifiers")
    dlg.MarginX := 0, dlg.MarginY := 0
    AppearanceDarkCaption(dlg)
    dlg.BackColor := MacroAppearance.Color("background", "121212")
    ; Same style as "Fix All" and "Reset Config": 460 wide, 20 margin, gray help text, blue title with a line.
    width := 460
    AppearanceFont(dlg, "s9 Norm cAAAAAA", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y16 w" (width - 40) " h20 BackgroundTrans", "Modifiers stored in this strategy file:")
    SplitPath(path, &fileName)
    AppearanceFont(dlg, "s9 Norm cE2E4E7", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y36 w" (width - 40) " h20 +0x8000 BackgroundTrans", fileName)
    AppearanceFont(dlg, "s10 Norm c3A86FF", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y68 w" (width - 40) " h22 BackgroundTrans", "Modifiers")
    AppearanceAdd(dlg, "Progress", "x20 y92 w" (width - 40) " h1 Background333333", 0)
    AppearanceFont(dlg, "s9 Norm cE2E4E7", "Segoe UI")
    checks := Map()
    for index, name in StratModNames() {
        x := 20 + Mod(index - 1, 3) * 140, y := 102 + Floor((index - 1) / 3) * 28
        ctrl := AppearanceAdd(dlg, "Checkbox", "x" x " y" y " w132 h24", name)
        ctrl.Value := active.Has(name) ? 1 : 0
        checks[name] := ctrl
    }
    buttonY := 102 + 5 * 28 + 8
    save := AppearanceDarkButton(dlg, "x" (width - 20 - 120) " y" buttonY " w120 h30 Default", "Save to Strat", true)
    cancel := AppearanceDarkButton(dlg, "x" (width - 20 - 120 - 8 - 90) " y" buttonY " w90 h30", "Cancel")
    state := {gui: dlg, path: path, original: original, text: loaded, checks: checks}
    try {
        StratModDlg := state
        save.OnEvent("Click", StratModDialogSave.Bind(state))
        cancel.OnEvent("Click", StratModDialogClose.Bind(state))
        dlg.OnEvent("Escape", StratModDialogClose.Bind(state))
        dlg.OnEvent("Close", StratModDialogClose.Bind(state))
        ApplyMacroDarkControls(dlg)

        height := buttonY + 30 + 16
        WinGetPos(&ownerX, &ownerY, &ownerW, &ownerH, "ahk_id " MainGui.Hwnd)
        scale := A_ScreenDPI / 96
        try WinSetEnabled(false, "ahk_id " MainGui.Hwnd)
        dlg.Show("x" Round(ownerX + (ownerW - width * scale) / 2) " y" Round(ownerY + (ownerH - height * scale) / 2)
            " w" width " h" height)
    } catch as openErr {
        ; A failure on open must not leave the button dead or the main window disabled.
        StratModDialogClose(state)
        StratModNotice("Could not open the modifiers window:`n" openErr.Message)
    }
}

StratModDialogClose(state, *) {
    global StratModDlg, MainGui
    StratModDlg := ""
    try WinSetEnabled(true, "ahk_id " MainGui.Hwnd)
    try state.gui.Destroy()
    try WinActivate("ahk_id " MainGui.Hwnd)
}

StratModDialogSave(state, *) {
    global RunningStrategy, Recording, modifiers
    if RunningStrategy {
        StratModNotice("A strategy is running. Stop it before saving modifiers.")
        return
    }
    selected := []
    for name, ctrl in state.checks {
        if ctrl.Value
            selected.Push(name)
    }
    list := StratModMerge(selected, state.original)
    try {
        StratModSave(state.path, list, state.text)
    } catch as err {
        if (err.Message == StratModChangedMessage())
            StratModNotice(err.Message)
        else
            StratModNotice("Could not save the modifiers; the strategy file was not changed.`n" err.Message)
        return
    }
    modifiers := StratModJoin(list)
    if !Recording
        RecordSetModifiers(list)
    StratModRefreshSummary()
    StratModDialogClose(state)
}
