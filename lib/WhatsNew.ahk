; "What's New" window of the Credits tab: a read-only list, grouped by topic, of what was added since 1.3.3d.
; The content is data (WhatsNewData): to extend it, add groups or lines. No network and no updater.

WhatsNewData() {
    return [
        {heading: "New in 1.4.3", items: [
            "Pause key (F6, in Settings): pauses the strategy in a match and resumes it at the same step. F2 still stops everything.",
            "Paused time does not count toward the step time limits. At 0x speed the tower retries stop only at a safety limit (3x the usual one).",
            "While recording, Ctrl+A writes a UseAbility step (use the ability in the game yourself).",
            "Settings names the action that already uses a key, including F1, F2 and the pause key.",
            "The Recording keys button in the Record tab shows every recording action with its key.",
            "The Drop the Beat retry no longer holds up the strategy.",
            "Recording keys only answer with Roblox in front: keys typed in another window are not recorded.",
            "Before a match, if the strategy has many towers, the macro reads your Re-enforcements level in Skills (for now it only warns in the log).",
            "ActivateTimescale(2x) step: spends the timescale ticket at that point of the strategy instead of at the start (new, not tested in the game yet)."]},
        {heading: "New in 1.3.3g", items: [
            "Global timescale support: waits that represent game time follow the live speed (0.5x, 1x, 1.5x or 2x) in every strategy.",
            "Retry waits after an on-screen notice check that the old notice is gone, so it is never read as the result of the next try.",
            "A .strat Sleep of 1000 ms or more, and the wait of a command, count as game time: record strategies at 1x.",
            "The abbreviation UM is now ULT."]},
        {heading: "New in 1.3.3f", items: [
            "Wrong map notice at the end of a match, in the log (and in Discord with the currencies notice or a farming goal on).",
            "Correct map names in Discord for Retro Crossroads and Wrecked Battlefield II.",
            "Start warns when Roblox runs as Administrator and the macro does not.",
            "CloneTower only waits for the Hologram Tower's own cooldown.",
            "Log lines, messages and docs are all in English."]},
        {heading: "Lobby", items: [
            "More reliable tower equip and mode/difficulty detection.",
            "Lobby failures stop the run cleanly instead of hanging.",
            "Every lobby wait has a time limit and stops with F2."]},
        {heading: "Main", items: [
            "Edit button for strategies.",
            "Scroll Down for Map.",
            "Map Selection for Hardcore.",
            "Restart on Loss Streak.",
            "Timescale on Main.",
            "Strategy Modifiers editor."]},
        {heading: "Strategy Steps", items: [
            "New steps: PursuitPatrol, EnforcerReposition, ActivateEnforcerVan and UseAbility.",
            "Timescale=2x and Timescale=1.5x steps.",
            "Optional 2x after the last step.",
            "No step repeats forever: it gives up, logs it and the strategy continues.",
            "Steps on towers that are not placed yet are skipped instead of clicking the corner."]},
        {heading: "Match End", items: [
            "Losses are counted correctly in Discord and in the loss streak.",
            "Roblox error dialogs (kicked, idle, same account elsewhere) restart Roblox like a disconnect.",
            "The macro relaunches the watchdog if it stops during a match."]},
        {heading: "Discord", items: [
            "Per-event pings: win, loss, loss streak and timescale depleted.",
            "Screenshots show only the Roblox window.",
            "The webhook and the VIP link never appear in the log or in Copy Report."]},
        {heading: "Tools", items: [
            "Auto Skip."]},
        {heading: "Setup Tab", items: [
            "Windows and Roblox checklist.",
            "Fix All, with a confirmation before anything changes.",
            "Diagnostics, Copy Report and Reset Config."]},
        {heading: "Safety", items: [
            "Keys and mouse buttons are released when the macro stops, reloads or closes.",
            "No clicks or keys are sent unless Roblox is the active window.",
            "Only the player's own Roblox window is activated, measured or closed."]},
        {heading: "Housekeeping", items: [
            "Placement-fix backups now go to the Backups folder, one per strategy.",
            "The log is a rotating file in %AppData%\Ultimate_Macro\Logs."]}
    ]
}

; Plain text of the list: topic, bulleted lines and a blank line between topics.
WhatsNewText() {
    out := ""
    for group in WhatsNewData() {
        out .= (out = "" ? "" : "`r`n`r`n") TranslateText(group.heading)
        for item in group.items
            out .= "`r`n" Chr(0x2022) " " TranslateText(item)
    }
    return out
}

WhatsNewOpen(*) {
    global WhatsNewDlg, MainGui
    if (IsSet(WhatsNewDlg) && IsObject(WhatsNewDlg)) {
        try WinActivate("ahk_id " WhatsNewDlg.gui.Hwnd)
        return
    }
    width := 460
    dlg := Gui("+Owner" MainGui.Hwnd, "What's New")
    dlg.MarginX := 0, dlg.MarginY := 0
    AppearanceDarkCaption(dlg)
    dlg.BackColor := MacroAppearance.Color("background", "121212")
    AppearanceFont(dlg, "s9 Norm cAAAAAA", "Segoe UI")
    AppearanceAdd(dlg, "Text", "x20 y16 w" (width - 40) " h20 BackgroundTrans", "Added since version 1.3.3d.")
    AppearanceFont(dlg, "s9 Norm cE2E4E7", "Segoe UI")
    list := AppearanceAdd(dlg, "Edit", "x20 y48 w" (width - 40) " h320 +ReadOnly +Multi +VScroll", WhatsNewText())
    buttonY := 48 + 320 + 16
    close := AppearanceDarkButton(dlg, "x" (width - 20 - 100) " y" buttonY " w100 h30 Default", "Close", true)
    state := {gui: dlg}
    try {
        WhatsNewDlg := state
        close.OnEvent("Click", WhatsNewClose.Bind(state))
        dlg.OnEvent("Escape", WhatsNewClose.Bind(state))
        dlg.OnEvent("Close", WhatsNewClose.Bind(state))
        ApplyMacroDarkControls(dlg)
        SendMessage(0xB1, 0, 0, list)  ; EM_SETSEL: no text selected on open
        height := buttonY + 30 + 16
        WinGetPos(&ownerX, &ownerY, &ownerW, &ownerH, "ahk_id " MainGui.Hwnd)
        scale := A_ScreenDPI / 96
        try WinSetEnabled(false, "ahk_id " MainGui.Hwnd)
        dlg.Show("x" Round(ownerX + (ownerW - width * scale) / 2) " y" Round(ownerY + (ownerH - height * scale) / 2)
            " w" width " h" height)
        close.Focus()
        SendMessage(0xB1, 0, 0, list)
    } catch {
        WhatsNewClose(state)
    }
}

WhatsNewClose(state, *) {
    global WhatsNewDlg, MainGui
    WhatsNewDlg := ""
    try WinSetEnabled(true, "ahk_id " MainGui.Hwnd)
    try state.gui.Destroy()
    try WinActivate("ahk_id " MainGui.Hwnd)
}
