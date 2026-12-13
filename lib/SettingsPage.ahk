SettingsPageInit() {
    global SettingsPending := Map()
    global SettingsStatus := AppearanceAdd(MainGui, "Text", "x24 y546 w652 h16 Hidden BackgroundTrans", "")
    global SettingsAppHeading := AppearanceAdd(MainGui, "Text", "x332 y428 w344 h20 Hidden BackgroundTrans", "Application Settings")
    AppearanceFont(SettingsAppHeading, "s10 Norm c3A86FF")
    AppearanceFont(Tab5_Lbl4, "s10 Norm c3A86FF")
    for row in [
        [UseUpgradeHCtrl, "UseHForUpgrade", "UseHotkeyForUpgrade"],
        [UseRestartBtnCtrl, "UseRestartBtn"], [UsePlayAgainBtnCtrl, "UsePlayAgainBtn"], [CheckTheMapCtrl, "CheckTheMap"],
        [UseNumbersForHotbarCtrl, "UseNumbersForHotbar", "UseNumbers"], [AutoCloseChatCtrl, "AutoCloseChat"],
        [DebugConsoleCtrl, "DebugConsole"], [PotatoModeCtrl, "PotatoMode"], [CollectPlaytimeRewardsCtrl, "CollectPlaytimeRewards"],
        [AlwaysOnTopCtrl, "AlwaysOnTop"], [UseVipServerCtrl, "UseVipServer"], [LegacyModeCtrl, "LegacyMode"],
        [TimescaleBoostCtrl, "TimescaleBoostAfterSteps"]
    ] {
        spec := {name: row[2], key: row.Has(3) ? row[3] : row[2], section: "Options", kind: "toggle"}
        row[1].OnEvent("Click", SettingsCommit.Bind(spec))
    }
    TimeScaleModeCtrl.OnEvent("Change", SettingsTimeScaleChanged.Bind(TimeScaleModeCtrl))
    TimeScaleMainCtrl.OnEvent("Change", SettingsTimeScaleChanged.Bind(TimeScaleMainCtrl))
    for row in [[MouseSpeedUpDown, "DefaultMouseSpeed", 1, 3], [MouseDelayUpDown, "MouseDelay", -1, 75],
        [KeyDelayUpDown, "KeyDelay", -1, 100], [UpgradeDelayCtrl, "UpgradeDelay", 0, 999],
        [ScrollDelayCtrl, "ScrollDelay", 0, 9999, "MapScrollDelay"]] {
        row[1].OnEvent("Change", SettingsQueue.Bind({name: row[2], key: row.Has(5) ? row[5] : row[2], section: "Options", kind: "number", min: row[3], max: row[4]}))
    }
    VipLinkCtrl.OnEvent("Change", SettingsQueue.Bind({name: "VipLink", key: "VipLink", section: "Options", kind: "vip"}))
    for row in [[ChainKeyCtrl,"ChainKey","Chain"], [BeatKeyCtrl,"BeatKey","Beat"], [CaravanKeyCtrl,"CaravanKey","Caravan"],
        [RaiseDeadKeyCtrl,"RaiseDeadKey","RaiseTheDead"], [HologramKeyCtrl,"HologramKey","Hologram"], [RepoKeyCtrl,"RepoKey","Repo"],
        [UpgradeTowerGCtrl,"UpgradeTowerGKey","UpgradeTower"], [UpgradeTowerGBCtrl,"UpgradeTowerGBKey","UpgradeBottom"],
        [CancelPlacementKeyCtrl,"CancelPlacementKey","CancelPlacement"]] {
        row[1].OnEvent("Change", SettingsQueue.Bind({name: row[2], key: row[3], section: "Hotkeys", kind: "key"}))
    }
    ; A Hotkey control (it can hold F6 or Ctrl+F6): its text is valid by construction, so GetKeyVK does not apply.
    PauseStrategyKeyCtrl.OnEvent("Change", SettingsQueue.Bind({name: "PauseStrategyKey", key: "PauseStrategyKey", section: "Hotkeys", kind: "key", hotkey: true}))
    for row in [[PlaceTowerKeyCtrl,"PlaceTowerKey"], [UpgradeTowerKeyCtrl,"UpgradeTowerKey"], [AlignCameraKeyCtrl,"AlignCameraKey"],
        [ChangeDJTrackKeyCtrl,"ChangeDJTrackKey"], [SellTowerKeyCtrl,"SellTowerKey"], [DeleteTowerRecordingKeyCtrl,"DeleteTowerRecordingKey"],
        [RecordInputsKeyCtrl,"RecordInputsKey"], [HoloKeyCtrl,"HoloKey"], [ChangeTargetsCTRL,"ChangeTargetsKey"],
        [RecordAbilityKeyCtrl,"RecordAbilityKey"]] {
        row[1].OnEvent("Change", SettingsQueue.Bind({name: row[2], key: row[2], section: "RecordingHotkeys", kind: "record"}))
    }
}

; Tab grid: left margin x24, right x676; Macro Settings inner columns at x332 and x520.
; Checkboxes and key rows use a constant step; each "?" sits right next to its control.
SettingsLayout() {
    left := 24, right := 332, col2 := 520, full := 652, leftW := 284, rightW := 344
    for row in [[Tab5_Section1,left,94,leftW,20], [Tab5_Line1,left,116,leftW,1],
        [Tab5_Section2,right,94,rightW,20], [Tab5_Line2,right,116,rightW,1],
        [Tab5_Lbl4,left,260,leftW,20], [Tab5_Line4,left,282,leftW,1],
        [Tab5_Section3,left,346,full,20], [Tab5_Line3,left,368,full,1],
        [SettingsAppHeading,left,486,full,20], [Tab5_Line5,left,508,full,1]] {
        row[1].Move(row[2], row[3], row[4], row[5])
    }
    ; TDS Keybinds: two columns (step 144) and rows every 26 px; label and key share a line. The pause key is a Hotkey
    ; control (wider than the one-letter fields) and closes the last row.
    keys := [[Tab5_Lbl1,ChainKeyCtrl], [Tab5_Lbl2,BeatKeyCtrl], [Tab5_Lbl3,CaravanKeyCtrl], [Tab5_Lbl44,RaiseDeadKeyCtrl,Tab5_Help12],
        [Tab5_Lbl55,HologramKeyCtrl], [Tab5_Lbl56,RepoKeyCtrl,Tab5_Help11], [Tab5_LblUPG,UpgradeTowerGCtrl],
        [Tab5_LblUPGBTM,UpgradeTowerGBCtrl], [Tab5_Lbl99,CancelPlacementKeyCtrl]]
    for index, row in keys {
        x := left + Mod(index - 1, 2) * 144
        y := 124 + Floor((index - 1) / 2) * 26
        row[1].Opt("+0x200")
        row[1].Move(x, y, 88, 24)
        row[2].Move(x + 92, y, 28, 24)
        if row.Has(3)
            row[3].Move(x + 124, y, 16, 24)
    }
    PauseKeyTEXT.Opt("+0x200")
    PauseKeyTEXT.Move(left + 144, 228, 56, 24)
    PauseStrategyKeyCtrl.Move(left + 204, 228, 80, 24)
    ; Macro Settings, checkbox block: 5 rows every 24 px; the "?" sits 2 px after the end of its checkbox.
    for index, row in [[UseUpgradeHCtrl,Tab5_Help6], [UseRestartBtnCtrl,Tab5_Help4], [UsePlayAgainBtnCtrl,Tab5_Help5],
        [CheckTheMapCtrl,Tab5_Help7], [UseNumbersForHotbarCtrl]] {
        y := 124 + (index - 1) * 24
        row[1].Opt("+0x2000")
        width := SettingsCheckWidth(row[1])
        row[1].Move(right, y, width, 22)
        if row.Has(2)
            row[2].Move(right + width + 2, y, 16, 22)
    }
    for index, ctrl in [AutoCloseChatCtrl, DebugConsoleCtrl, PotatoModeCtrl, CollectPlaytimeRewardsCtrl, TimescaleBoostCtrl] {
        ctrl.Opt("+0x2000")
        ctrl.Move(col2, 124 + (index - 1) * 24, Min(SettingsCheckWidth(ctrl), right + rightW - col2), 22)
    }
    ; Timing block: two columns x three rows every 28 px; all fields are 56 px wide and start 100 px
    ; after their label. Timescale goes under "2x after last step", which depends on it.
    for row in [[Tab1_Lbl3,254,col2], [MouseSpeedLbl,254,right], [MouseDelayLbl,282,right], [KeyDelayLbl,282,col2],
        [Tab1_Lbl4,310,right], [Tab5_LblScrollDelay,310,col2]] {
        row[1].Opt("+0x200")
        row[1].Move(row[3], row[2], 100, 24)
    }
    TimeScaleModeCtrl.Move(col2 + 100, 254, 56, 26)
    SettingsSpinnerMove(MouseSpeedTxt, MouseSpeedUpDown, right + 100, 254)
    SettingsSpinnerMove(MouseDelayTxt, MouseDelayUpDown, right + 100, 282)
    SettingsSpinnerMove(KeyDelayTxt, KeyDelayUpDown, col2 + 100, 282)
    UpgradeDelayCtrl.Move(right + 100, 310, 56, 24)
    ScrollDelayCtrl.Move(col2 + 100, 310, 56, 24)
    ; Recording hotkeys: three columns (step 222), rows every 26 px; Use Ability opens a fourth row under the tower keys.
    for row in [[PlcTowerTEXT,PlaceTowerKeyCtrl,0,0], [UpgTowerTEXT,UpgradeTowerKeyCtrl,0,1], [AlignCamTEXT,AlignCameraKeyCtrl,0,2],
        [RecAbilityTEXT,RecordAbilityKeyCtrl,0,3],
        [DjTrackTEXT,ChangeDJTrackKeyCtrl,1,0], [SellTowTEXT,SellTowerKeyCtrl,1,1], [DelRecTEXT,DeleteTowerRecordingKeyCtrl,1,2],
        [RecInputsTEXT,RecordInputsKeyCtrl,2,0], [HoloTEXT,HoloKeyCtrl,2,1], [RaiseDeadTEXT,ChangeTargetsCTRL,2,2]] {
        x := left + row[3] * 222
        y := 374 + row[4] * 26
        row[1].Opt("+0x200")
        row[1].Move(x, y, 112, 24)
        row[2].Move(x + 114, y, 94, 24)
    }
    ; VIP Server takes the left column under the keys; the link uses its full width.
    UseVipServerCtrl.Opt("+0x2000")
    UseVipServerCtrl.Move(left, 288, Min(SettingsCheckWidth(UseVipServerCtrl), leftW), 22)
    VipLinkCtrl.Move(left, 314, leftW, 24)
    VipLinkCtrl.Enabled := !!UseVipServerCtrl.Value
    ; Application Settings: one row; the second column matches those of Macro Settings.
    LanguageLbl.Opt("+0x200")
    LanguageLbl.Move(left, 516, 68, 24)
    LanguageCtrl.Move(96, 516, 120, 26)
    AppearanceLink.Move(224, 516, 84, 24)
    AlwaysOnTopCtrl.Opt("+0x2000")
    LegacyModeCtrl.Opt("+0x2000")
    AlwaysOnTopCtrl.Move(right, 517, SettingsCheckWidth(AlwaysOnTopCtrl), 22)
    LegacyModeCtrl.Move(col2, 517, SettingsCheckWidth(LegacyModeCtrl), 22)
}

; Numeric value (Text on the same background as the fields) with its arrows: 38 + 2 + 16 = 56 px, like the group's Edit fields.
SettingsSpinnerMove(valueCtrl, arrows, x, y) {
    static styled := Map()
    valueCtrl.Opt("+0x200 +Center")
    valueCtrl.Move(x, y, 38, 24)
    arrows.Move(x + 40, y, 16, 24)
    if !styled.Has(valueCtrl.Hwnd) {
        styled[valueCtrl.Hwnd] := true
        AppearanceOpt(valueCtrl, "Background181818")
        FarmRound(valueCtrl.Hwnd)
    }
}

; Width (in GUI units) a checkbox needs: text in its real font + box and margin.
SettingsCheckWidth(ctrl) {
    hdc := DllCall("GetDC", "Ptr", ctrl.Hwnd, "Ptr")
    old := DllCall("SelectObject", "Ptr", hdc, "Ptr", SendMessage(0x31, 0, 0, ctrl), "Ptr")
    text := ctrl.Text
    DllCall("GetTextExtentPoint32W", "Ptr", hdc, "Str", text, "Int", StrLen(text), "Ptr", size := Buffer(8, 0))
    DllCall("SelectObject", "Ptr", hdc, "Ptr", old, "Ptr")
    DllCall("ReleaseDC", "Ptr", ctrl.Hwnd, "Ptr", hdc)
    return Ceil(NumGet(size, 0, "Int") * 96 / A_ScreenDPI) + 22
}

SettingsFeedback(message := "") {
    if IsSet(SettingsStatus)
        LocalizationSetText(SettingsStatus, message)
}

SettingsQueue(spec, ctrl, *) {
    SettingsQueueAction(spec.name, SettingsCommit.Bind(spec, ctrl))
}

SettingsQueueAction(key, action) {
    global SettingsPending
    SettingsPending[key] := action
    SetTimer(SettingsFlush, -400)
}

SettingsFlush(*) {
    global SettingsPending
    if !IsSet(SettingsPending) || !SettingsPending.Count
        return
    pending := SettingsPending
    SettingsPending := Map()
    SetTimer(SettingsFlush, 0)
    for _, action in pending
        try action.Call()
}

; A rejected keybind goes back to the key that is really set, so the control does not show one that does nothing.
SettingsKeyRevert(ctrl, name) {
    global
    try ctrl.Value := %name%
}

SettingsCommit(spec, ctrl, *) {
    global
    local value := ctrl.Value, name := spec.name, previous, oldKeys, conflict, err
    try {
        if name = "UseVipServer"
            VipLinkCtrl.Enabled := !!value
        if spec.kind = "number" {
            if !IsInteger(value) || Integer(value) < spec.min || Integer(value) > spec.max {
                SettingsFeedback("Enter a valid number.")
                return
            }
            value := Integer(value)
        } else if spec.kind = "speed" {
            if !value
                return
            value := LocalizationTimeScaleValue(value)
        } else if spec.kind = "vip" {
            value := Trim(value)
            if value != "" && !SettingsValidVip(value) {
                SettingsFeedback("Enter a valid Roblox private server link.")
                return
            }
            if value = "" && UseVipServer {
                SettingsFeedback("Turn off VIP Server before clearing its link.")
                return
            }
        } else if spec.kind = "key" || spec.kind = "record" {
            ; The control already holds the saved key (a revert, or a Change event after it): nothing to check, say or save.
            if Trim(value) == %name%
                return
            if Recording || MacroRecording {
                SettingsFeedback("Stop recording before changing a keybind.")
                SettingsKeyRevert(ctrl, name)
                return
            }
            value := Trim(value)
            if value = "" || (spec.kind = "key" && !spec.HasProp("hotkey") && !GetKeyVK(value)) {
                SettingsFeedback("Enter a valid keybind.")
                SettingsKeyRevert(ctrl, name)
                return
            }
            ; Modifier-aware: Reposition and Raise the Dead also act as Ctrl+key while recording, and F1/F2 are taken.
            conflict := KeyConflictMessage(name, value, KeyCurrentValues())
            if conflict != "" {
                SettingsFeedback(conflict)
                SettingsKeyRevert(ctrl, name)
                return
            }
        }
        if name = "UseVipServer" && value && SettingsPending.Has("VipLink")
            SettingsFlush()
        if name = "UseVipServer" && value && !SettingsValidVip(VipLink) {
            ; Keep the field available for setup. Runtime remains off until the link is valid.
            VipLinkCtrl.Enabled := true
            SettingsFeedback("Enter a valid Roblox private server link.")
            return
        }
        if name = "LegacyMode" {
            if IniRead(SettingsFile, "Options", "LegacyMode", 0) != value
                IniWrite(value, SettingsFile, "Options", "LegacyMode")
            SettingsFeedback(value != LegacyMode ? "Legacy Mode changes take effect the next time you open Ultimate Macro." : "")
            return
        }
        previous := %name%
        if previous = value
            return
        oldKeys := spec.kind = "record" ? [previous] : name = "RepoKey" || name = "RaiseDeadKey" ? ["~^" previous] : false
        if oldKeys {
            %name% := value
            try {
                RegisterRecordingHotkeys(oldKeys)
                IniWrite(value, SettingsFile, spec.section, spec.key)
            } catch as err {
                %name% := previous
                try RegisterRecordingHotkeys([spec.kind = "record" ? value : "~^" value])
                throw err
            } finally HotIf()
        } else {
            IniWrite(value, SettingsFile, spec.section, spec.key)
            %name% := value
        }
        if name = "UseVipServer"
            VipLinkCtrl.Enabled := !!value
        else if name = "VipLink" && UseVipServerCtrl.Value && !UseVipServer && SettingsValidVip(value)
            SettingsCommit({name: "UseVipServer", key: "UseVipServer", section: "Options", kind: "toggle"}, UseVipServerCtrl)
        else if name = "TimeScaleMode" {
            TimeScaleMultiplier := value = "2x" ? 2 : value = "1.5x" ? 1.5 : 1
            UseTimeScale := TimeScaleMultiplier != 1
        } else if name = "AlwaysOnTop"
            MainGui.Opt(value ? "+AlwaysOnTop" : "-AlwaysOnTop")
        else if !MacroClosing && name = "DebugConsole" {
            if value
                ShowDebugConsole()
            else
                HideDebugConsole()
        } else if name = "DefaultMouseSpeed"
            SetDefaultMouseSpeed(value)
        else if name = "MouseDelay"
            SetMouseDelay(value)
        else if name = "KeyDelay"
            SetKeyDelay(value)
        SettingsFeedback()
    } catch {
        if spec.kind = "toggle"
            ctrl.Value := name = "LegacyMode" ? IniRead(SettingsFile, "Options", "LegacyMode", 0) : %name%
        else if spec.kind = "speed"
            ctrl.Choose(LocalizationTimeScaleIndex(TimeScaleMode))
        SettingsFeedback("Couldn't save settings.")
    }
}

; Timescale has a single setting (TimeScaleMode) and two controls: Settings and Main. It saves a single key.
SettingsTimeScaleChanged(ctrl, *) {
    SettingsCommit({name: "TimeScaleMode", key: "TimeScaleMode", section: "Options", kind: "speed"}, ctrl)
    TimeScaleSyncControls()
}

; Sets both dropdowns to the given mode (by default, the mode currently in TimeScaleMode).
TimeScaleSyncControls(mode := "") {
    global TimeScaleMode, TimeScaleModeCtrl, TimeScaleMainCtrl
    choice := LocalizationTimeScaleIndex(mode = "" ? TimeScaleMode : mode)
    if IsSet(TimeScaleModeCtrl) && TimeScaleModeCtrl.Value != choice
        TimeScaleModeCtrl.Choose(choice)
    if IsSet(TimeScaleMainCtrl) && TimeScaleMainCtrl.Value != choice
        TimeScaleMainCtrl.Choose(choice)
}

SettingsValidVip(url) {
    return url ~= "i)^https://(?:www\.)?roblox\.com/(?:(?:[a-z]{2}/)?games/3260590327/[^?\s]*\?privateServerLinkCode=|share\?code=)[a-f0-9]{32}(?:&[^\s]*)?$"
}
