#Requires AutoHotkey v2.0
#SingleInstance Force
; The shared libs name controls that only exist in Main.ahk; they are not used here.
#Warn VarUnset, Off

#Include %A_LineFile%/../../lib/JSON.ahk
#Include %A_LineFile%/../../lib/Localization.ahk
#Include %A_LineFile%/../../lib/Roblox.ahk
#Include %A_LineFile%/../../lib/ImageSearch/ImageSearch.ahk
#Include %A_LineFile%/../../lib/AutoSkip.ahk

SetWorkingDir(A_ScriptDir "\..")
CoordMode("Mouse", "Client")

global SettingsFile := A_AppData "\Ultimate_Macro\Options\Settings.tds"
global StateFile := A_AppData "\Ultimate_Macro\state.ini"
LocalizationInit(SettingsFile, A_ScriptDir "\..\Resources\Languages")

; Starting point taken from another macro; not verified in the game.
global SkipThreshold := 0.65
global SkipCooldownMs := 1000
global isRunning := false
global skippedWaves := 0
global lastClickTick := 0

global aGui := Gui("+LastFound +Border +ToolWindow +AlwaysOnTop")

aGui.SetFont("s9")
global text := aGui.Add("Text", "x10 y8 w180 h30 BackgroundTrans", "The tool for auto skipping waves.")
global skipped_text := aGui.Add("Text", "x10 y40 w180 BackgroundTrans", TF("Total skipped waves: {count}", Map("count", skippedWaves)))
global status_text := aGui.Add("Text", "x10 y58 w180 BackgroundTrans", "Stopped")

aGui.SetFont("s11")
global Start_Btn := aGui.Add("Button", "x10 y82 w85 h25", "Start (F3)")
global Stop_Btn := aGui.Add("Button", "x105 y82 w85 h25", "Stop (F4)")

Start_Btn.OnEvent("Click", (*) => StartMacro())
Stop_Btn.OnEvent("Click", (*) => StopMacro())

LocalizationApplyGui(aGui)
aGui.Show("w200 h115")
aGui.OnEvent("Close", (*) => ExitApp())

SetTimer(() => RemoveInitialFocus(), -50)

RemoveInitialFocus() {
    if !WinActive("ahk_id " aGui.Hwnd)
        return
    ControlFocus(text, "ahk_id " aGui.Hwnd)
}

F3::StartMacro()
F4::StopMacro()

StartMacro() {
    global isRunning
    if (isRunning)
        return
    isRunning := true

    try aGui.Title := "auto_skip.ahk - Running"
    SetStatus("Searching...")
    SetTimer(CheckSkipWave, 200)
}

StopMacro() {
    global isRunning
    if (!isRunning)
        return
    isRunning := false

    SetTimer(CheckSkipWave, 0)
    try aGui.Title := "auto_skip.ahk"
    SetStatus("Stopped")
}

SetStatus(msg) {
    if (status_text.Value != msg)
        status_text.Value := msg
}

CheckSkipWave() {
    global isRunning, lastClickTick, SkipThreshold, SkipCooldownMs
    if (!isRunning)
        return

    msSince := lastClickTick ? A_TickCount - lastClickTick : 999999
    reason := AutoSkipGate(IsRobloxActive(), AutoSkipMainRunning(StateFile), msSince, SkipCooldownMs)
    if (reason != "") {
        if (reason != "cooldown")
            SetStatus(AutoSkipStatusText(reason))
        return
    }

    w := 0, h := 0
    try {
        getRobloxPos(, , &w, &h)
    } catch {
        return
    }
    region := AutoSkipRegion(w, h)
    if (!region.w)
        return
    scales := AutoSkipScaleRange(h)

    try
        res := AdvImageSearch("Resources/skip.png", region.x, region.y, region.w, region.h, scales.min, scales.max)
    catch
        return

    ; The search is slow: the state may have changed (Stop, another window, the main macro) in the meantime.
    if (!isRunning)
        return
    msSince := lastClickTick ? A_TickCount - lastClickTick : 999999
    decision := AutoSkipDecide(res, SkipThreshold, IsRobloxActive(), AutoSkipMainRunning(StateFile), msSince, SkipCooldownMs)
    if (decision != "click") {
        SetStatus(AutoSkipStatusText(decision))
        return
    }
    ClickSkip(res.x, res.y)
}

; The only path that sends a click; it only acts if it is still running, Roblox is the active window and the main macro
; is not running a strategy, checked right before the click.
ClickSkip(x, y) {
    global isRunning, lastClickTick, skippedWaves
    MouseGetPos(&oldX, &oldY)
    if (!isRunning || !IsRobloxActive() || AutoSkipMainRunning(StateFile))
        return
    Click(x, y)
    MouseMove(oldX, oldY, 0)

    lastClickTick := A_TickCount
    skippedWaves++
    skipped_text.Value := TF("Total skipped waves: {count}", Map("count", skippedWaves))
    SetStatus(AutoSkipStatusText("click"))
}
