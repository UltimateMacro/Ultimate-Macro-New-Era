RecordPageBuild(gui) {
    global RecordControls, RecordModifierChecks := Map(), RecordTutorial, RecordKeysButton
    RecordControls := [Tab2_Lbl1, RecMapsD, Tab2_Lbl2, RecDiffCtrl, Tab2_Lbl3, Tab2_Lbl4, RecTowersCtrl,
        Tab2_Info1, Tab2_Line2, Tab2_Line3, RecAutoChainCtrl, RecAutoCaravanCtrl, RecAutoDropCtrl,
        RecAutoSkipCtrl, RecAbilitySpamCtrl, RecMoveCtrl, DIRECTIONTEXTCtrl, RecMoveDirCtrl, Tab2_Txt4,
        RecMoveDurCtrl, Tab2_Btn1, Tab2_Btn2]
    ; Labels and controls in the same row share y and height (27), with the text vertically centered.
    for ctrl in [Tab2_Lbl1, Tab2_Lbl2, Tab2_Lbl4, DIRECTIONTEXTCtrl, Tab2_Txt4]
        ctrl.Opt("+0x200")
    for row in [[Tab2_Lbl1,24,120,65,27], [RecMapsD,93,120,243,27], [Tab2_Lbl2,360,120,65,27],
        [RecDiffCtrl,429,120,247,27], [Tab2_Lbl4,24,156,65,27], [RecTowersCtrl,93,156,583,27],
        [Tab2_Info1,93,189,583,29], [Tab2_Lbl3,24,231,325,22], [Tab2_Line2,24,254,325,1],
        [Tab2_Line3,373,254,303,1], [RecMoveCtrl,24,430,130,27], [DIRECTIONTEXTCtrl,341,430,70,27],
        [RecMoveDirCtrl,415,430,58,27], [Tab2_Txt4,485,430,105,27], [RecMoveDurCtrl,595,430,81,27],
        [Tab2_Btn1,505,502,171,32], [Tab2_Btn2,393,502,100,32]]
        row[1].Move(row[2],row[3],row[4],row[5])
    Tab2_Info1.Text := "Separate tower names with commas. Use G before a golden tower name."
    ; Match the "Recording options" heading next to it.
    AppearanceFont(Tab2_Lbl3, "s10 Norm c3A86FF", "Segoe UI")
    Tab2_Lbl3.Text := "Modifiers"
    AppearanceFont(gui, "s10 Norm c3A86FF", "Segoe UI")
    RecordControls.Push(AppearanceAdd(gui, "Text", "x24 y94 w310 h22 Hidden BackgroundTrans", "Strategy Setup"))
    RecordControls.Push(AppearanceAdd(gui, "Text", "x373 y231 w303 h22 Hidden BackgroundTrans", "Recording options"))
    AppearanceFont(gui, "s9 Norm cE2E4E7", "Segoe UI")
    for index, modifier in StratModNames() {
        x := 24 + Mod(index - 1, 3) * 109, y := 262 + Floor((index - 1) / 3) * 29
        ctrl := AppearanceAdd(gui, "Checkbox", "Hidden x" x " y" y " w105 h26", modifier)
        RecordModifierChecks[modifier] := ctrl
        RecordControls.Push(ctrl)
    }
    for index, ctrl in [RecAutoChainCtrl,RecAutoCaravanCtrl,RecAutoDropCtrl,RecAutoSkipCtrl,RecAbilitySpamCtrl]
        ctrl.Move(373, 262 + (index - 1) * 29, 303, 26)
    RecordControls.Push(AppearanceAdd(gui, "Progress", "x24 y418 w652 h1 Hidden Background333333", 0))
    RecordControls.Push(AppearanceAdd(gui, "Text", "x24 y470 w652 h24 Hidden BackgroundTrans", "A Timescale ticket can help when recording complex strategies."))
    RecordTutorial := AppearanceDarkButton(gui, "x24 y502 w175 h32 Hidden", "Recording Tutorial")
    RecordTutorial.OnEvent("Click", (*) => Run("https://www.youtube.com/watch?v=j8Y5qHBaYOs"))
    RecordControls.Push(RecordTutorial)
    ; Small button in the "Strategy Setup" heading row (right edge x676): shows the keys used while recording.
    RecordKeysButton := AppearanceDarkButton(gui, "x546 y92 w130 h26 Hidden", "Recording keys")
    RecordKeysButton.OnEvent("Click", (*) => RecordKeysPopup(gui))
    RecordControls.Push(RecordKeysButton)
    RecMoveCtrl.OnEvent("Click", RecordMovementUpdate)
    RecordMovementUpdate()
}

RecordPageShow() {
    global RecordControls
    for ctrl in RecordControls
        ctrl.Visible := true
    RecordActionsUpdate()
    RecordMovementUpdate()
}

RecordSelectedModifiers() {
    global RecordModifierChecks
    selected := []
    for name, ctrl in RecordModifierChecks {
        if ctrl.Value
            selected.Push(name)
    }
    return selected
}

; Checks the boxes according to the list (e.g. after saving the modifiers from Main).
RecordSetModifiers(list) {
    global RecordModifierChecks
    for name, ctrl in RecordModifierChecks {
        ctrl.Value := 0
        for item in list {
            if (StrLower(item) = StrLower(name))
                ctrl.Value := 1
        }
    }
}

RecordMovementUpdate(*) {
    RecMoveDirCtrl.Enabled := !!RecMoveCtrl.Value
    RecMoveDurCtrl.Enabled := !!RecMoveCtrl.Value
}

RecordActionsUpdate() {
    Tab2_Btn1.Enabled := !Recording
    Tab2_Btn2.Enabled := !!Recording
}

; Popup with the keys used while recording, read as they are set when it opens (two columns of six: label on the left, key
; on the right). Owned by the main window and modal to it: the main window is disabled until the popup closes.
RecordKeysPopup(owner) {
    global RecordKeysPopupState
    rows := RecordKeyRows(KeyCurrentValues())
    width := 620, colW := 270, rowH := 28, perCol := 6, labelW := 136
    dlg := Gui("-Caption +Border +ToolWindow +Owner" owner.Hwnd)
    dlg.BackColor := MacroAppearance.Color("background", "121212")
    dlg.MarginX := 0, dlg.MarginY := 0
    dlg.Add("Progress", "x0 y0 w" width " h3 Background3A86FF", 0)
    AppearanceFont(dlg, "s10 w600 c3A86FF", "Segoe UI")
    caption := AppearanceAdd(dlg, "Text", "x20 y14 w" (width - 40) " h24 0x200 +0x80 BackgroundTrans", TranslateText("Recording keys"))
    caption.OnEvent("Click", (*) => PostMessage(0xA1, 2, , , dlg))
    AppearanceFont(dlg, "s9 w400 cAAAAAA", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y44 w" (width - 40) " h20 BackgroundTrans", TranslateText("Keys used while recording."))
    top := 76
    for index, row in rows {
        x := 20 + Floor((index - 1) / perCol) * (colW + 20), y := top + Mod(index - 1, perCol) * rowH
        AppearanceFont(dlg, "s9 w400 cAAAAAA", "Segoe UI")
        AppearanceAdd(dlg, "Text", "x" x " y" y " w" labelW " h22 0x200 BackgroundTrans", TranslateText(row.label))
        AppearanceFont(dlg, "s9 w400 cE2E4E7", "Segoe UI")
        AppearanceAdd(dlg, "Text", "x" (x + labelW + 2) " y" y " w" (colW - labelW - 2) " h22 0x200 BackgroundTrans", row.key)
    }
    hintY := top + perCol * rowH + 10
    AppearanceFont(dlg, "s9 w400 cAAAAAA", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y" (hintY + 4) " w300 h22 0x200 BackgroundTrans", TranslateText("Change them in Settings."))
    close := AppearanceDarkButton(dlg, "x" (width - 20 - 96) " y" hintY " w96 h30 Default", TranslateText("Close"), true)
    closePopup := RecordKeysPopupClose.Bind(dlg, owner)
    close.OnEvent("Click", closePopup)
    dlg.OnEvent("Escape", closePopup)
    dlg.OnEvent("Close", closePopup)
    ApplyMacroDarkControls(dlg)
    RecordKeysPopupState := {dlg: dlg, owner: owner}
    owner.Opt("+Disabled")
    try dlg.Show("w" width " h" (hintY + 30 + 16))
    catch as err {
        RecordKeysPopupState := 0
        owner.Opt("-Disabled")
        throw err
    }
}

; Closes the popup and gives the main window back (every close path goes through here).
RecordKeysPopupClose(dlg, owner, *) {
    global RecordKeysPopupState
    try owner.Opt("-Disabled")
    try dlg.Destroy()
    RecordKeysPopupState := 0
    try WinActivate("ahk_id " owner.Hwnd)
}

; Closes the popup if it is open, without bringing the main window forward. F1 hides the main window to start a strategy,
; and its owned popup would stay on screen (over the game) with the main window still disabled.
RecordKeysPopupDismiss() {
    global RecordKeysPopupState
    if !IsSet(RecordKeysPopupState) || !RecordKeysPopupState
        return
    state := RecordKeysPopupState, RecordKeysPopupState := 0
    try state.owner.Opt("-Disabled")
    try state.dlg.Destroy()
}

; Chooser for the ability to record: the catalog sorted by name in a list (typing jumps to a name), Enter or a double click
; picks it, Esc or Cancel closes it. Returns the catalog entry, or 0 when cancelled. Waits for the window like MacroDialog.
RecordAbilityChoose() {
    entries := RecordAbilityOrder(AbilityCatalog())
    names := []
    for entry in entries
        names.Push(RecordAbilityRowText(entry))

    ; No owner: the main window is usually minimized while recording, and that would hide an owned window.
    width := 380
    dlg := Gui("-Caption +Border +ToolWindow +AlwaysOnTop")
    dlg.BackColor := MacroAppearance.Color("background", "121212")
    dlg.MarginX := 0, dlg.MarginY := 0
    dlg.Add("Progress", "x0 y0 w" width " h3 Background3A86FF", 0)
    AppearanceFont(dlg, "s10 w600 c3A86FF", "Segoe UI")
    caption := AppearanceAdd(dlg, "Text", "x20 y14 w" (width - 40) " h24 0x200 +0x80 BackgroundTrans", TranslateText("Use Ability"))
    caption.OnEvent("Click", (*) => PostMessage(0xA1, 2, , , dlg))
    AppearanceFont(dlg, "s9 w400 cAAAAAA", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y44 w" (width - 40) " h34 BackgroundTrans",
        TranslateText("Pick the ability to record. Type to jump to a name, Enter to choose, Esc to cancel."))
    AppearanceFont(dlg, "s9 w400 cE2E4E7", "Segoe UI")
    list := AppearanceAdd(dlg, "ListBox", "x20 y84 w" (width - 40) " r12", names)
    list.Choose(1)
    list.GetPos(, &listY, , &listH)
    buttonY := listY + listH + 14
    state := {entry: 0}
    pick := RecordAbilityPicked.Bind(state, entries, list, dlg)
    choose := AppearanceDarkButton(dlg, "x" (width - 20 - 96) " y" buttonY " w96 h30 Default", TranslateText("Choose"), true)
    cancel := AppearanceDarkButton(dlg, "x" (width - 20 - 96 - 8 - 96) " y" buttonY " w96 h30", TranslateText("Cancel"))
    choose.OnEvent("Click", pick)
    list.OnEvent("DoubleClick", pick)
    cancel.OnEvent("Click", (*) => dlg.Destroy())
    dlg.OnEvent("Escape", (*) => dlg.Destroy())
    dlg.OnEvent("Close", (*) => dlg.Destroy())
    ApplyMacroDarkControls(dlg)

    hwnd := dlg.Hwnd
    dlg.Show("Center w" width " h" (buttonY + 30 + 16))
    list.Focus()
    WinWaitClose("ahk_id " hwnd)
    return state.entry
}

RecordAbilityPicked(state, entries, list, dlg, *) {
    index := list.Value
    if (index < 1 || index > entries.Length)
        return
    state.entry := entries[index]
    dlg.Destroy()
}
