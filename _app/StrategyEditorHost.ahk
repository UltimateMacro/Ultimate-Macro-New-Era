#Requires AutoHotkey v2.0
#SingleInstance Off
SetWorkingDir(A_ScriptDir)
CoordMode("Mouse", "Client")
CoordMode("Pixel", "Client")
SendMode("Event")
#Include vendor\WebViewToo\WebViewToo.ahk
#Include lib\StrategySafety.ahk
#Include lib\HostSupport.ahk
#Include lib\StrategyMetadata.ahk
#Include lib\CommandCompat.ahk
#Include lib\AbilityKeys.ahk
#Include lib\RecordingKeys.ahk
#Include lib\ProcessBounded.ahk
#Include lib\ReplayRun.ahk
#Include lib\ReplayHost.ahk
#Include lib\CameraLibrary.ahk
#Include lib\BuildZones.ahk
#Include lib\SandboxTour.ahk
#Include lib\MacroTheme.ahk
#Include ..\lib\AbilityCatalog.ahk
#Include ..\lib\Gdip_All.ahk
#Include ..\lib\Roblox.ahk

; The class of OCR.ahk creates its Windows objects when it is reached, and throws where Windows does not have them: the Lab would
; not open. Asked for here first, the error stays in this variable and only the tour of the maps cannot run (SLE_TourProblem).
global SLEOcrError := SLE_LoadOcr()
#Include ..\lib\OCR.ahk

global SLEWindowTitle := "Ultimate Macro — Strategy Editor"
global SLECopyDataTag := 0x534C4235
global SLEWindow := 0
global SLEUiReady := false
global SLEDoc := 0
; The strategy that was read to be opened and that the interface has not accepted yet.
global SLECandidate := 0
; The order of the last one that got there. It stays when the candidate is accepted: a slower, older one comes too late.
global SLECandidateOrder := 0
global SLEPendingPath := SLE_InitialStrategyArg()
; What the user has to know about a save that died half way, until the interface can show it.
global SLERecoverNote := ""
global SLETowerCatalog := 0
global SLEMapCatalog := 0
global SLEMacroRootCache := ""
; What the host remembers so a file is not read again while it is the same one. Every key carries the stamp of its files
; (SLE_FileStamp), so nothing is ever invalidated by hand: a file that changed or went is simply another key.
global SLEMemoCatalog := Map()    ; macro root -> { sig, keys }
global SLEMemoZones := Map()      ; request + stamp of the zone and its metadata -> the JSON answer
global SLEMemoPortraits := Map()  ; path + stamp -> the data URL
global SLEMemoStrats := Map()     ; folder + limit -> { sig, items } (the list of strategies)
global SLECalibrationSessionDir := ""
global SLELastReplayPath := ""
; The live (or last) replay run: { runId, pid, handle, statusPath }. Its process handle is what tells "the runner
; died" apart from "the runner is slow", never a PID that Windows may have reused.
global SLEReplayRun := 0
global SLEReplayStarting := false
global SLECapturing := false
; The window or the process was asked to close while a capture was running: its camera cannot be trusted any more.
global SLECaptureInterrupted := false
global SLECaptureTimeoutMs := 20000
global SLEBrandIcon := ""
global SLEDragging := false
global SLEDragOffsetX := 0
global SLEDragOffsetY := 0
global SLEDragLastX := 0
global SLEDragLastY := 0
global SLEDirty := false
global SLEForceClose := false
global SLECloseAsking := false
; Navigation guard (only the first load of the UI may navigate) and the protections that could not be turned on.
global SLENav := SLE_NavigationState()
global SLEHardenFailures := []

existing := WinExist(SLEWindowTitle)
if existing {
    if (SLEPendingPath != "" && FileExist(SLEPendingPath))
        SLE_SendOpenPath(existing, SLEPendingPath)
    try WinActivate("ahk_id " existing)
    ExitApp()
}

OnMessage(0x004A, SLE_ReceiveCopyData)
; Every way out (tray Exit, Reload Script, session end...) asks first when there are unsaved changes. First slot: WebViewToo
; registered its own exit (it closes the WebViews) when it was included, and that one must not run before the question, or
; answering "No" would leave an empty window.
OnExit(SLE_OnExit, -1)

dllPath := A_ScriptDir "\vendor\WebViewToo\" (A_PtrSize * 8) "bit\WebView2Loader.dll"
if !FileExist(dllPath) {
    MsgBox("Strategy Lab Editor dependencies are missing.`n`nExtract the full Ultimate Macro package into this folder again, or right-click _app\run_editor.ps1 and choose Run with PowerShell.", "Strategy Lab Editor", "Iconx")
    ExitApp()
}

localAppData := EnvGet("LOCALAPPDATA")
if (localAppData = "")
    localAppData := A_AppData
dataDir := localAppData "\Ultimate_Macro\StrategyLabEditorWebView"
if !DirExist(dataDir)
    DirCreate(dataDir)

for required in [
    A_ScriptDir "\ui\index.html",
    A_ScriptDir "\ui\styles.css",
    A_ScriptDir "\ui\spatial-actions.css",
    A_ScriptDir "\ui\app.js",
    A_ScriptDir "\ui\spatial-actions.js",
    A_ScriptDir "\ui\strat-text.js",
    A_ScriptDir "\ui\replay-status.js",
    A_ScriptDir "\ui\command-compat.js",
    A_ScriptDir "\ui\macro-coords.js",
    A_ScriptDir "\ui\theme.js",
    A_ScriptDir "\ui\action-map.js",
    A_ScriptDir "\ui\action-map.css",
    A_ScriptDir "\ui\ground-geometry.js",
    A_ScriptDir "\ui\build-zones.js",
    A_ScriptDir "\ui\zone-probe.js",
    A_ScriptDir "\ui\ground-view.js",
    A_ScriptDir "\ui\step-model.js",
    A_ScriptDir "\ui\step-list.js",
    A_ScriptDir "\ui\step-list.css",
    A_ScriptDir "\ui\ability-keys.js",
    A_ScriptDir "\ui\ability-keys.css",
    A_ScriptDir "\ui\shortcuts.js",
    A_ScriptDir "\ui\shortcuts.css",
    A_ScriptDir "\ui\edit-session.js",
    A_ScriptDir "\ui\map-tour.js",
    A_ScriptDir "\ui\map-tour.css",
    A_ScriptDir "\data\towers.ini",
    A_ScriptDir "\data\maps.ini",
    A_ScriptDir "\data\strategy_metadata.ini",
    A_ScriptDir "\lib\StrategyMetadata.ahk",
    A_ScriptDir "\lib\StrategySafety.ahk",
    A_ScriptDir "\lib\HostSupport.ahk",
    A_ScriptDir "\lib\ProcessBounded.ahk",
    A_ScriptDir "\lib\ReplayRun.ahk",
    A_ScriptDir "\lib\ReplayHost.ahk",
    A_ScriptDir "\lib\MacroTheme.ahk",
    A_ScriptDir "\lib\CommandCompat.ahk",
    A_ScriptDir "\lib\ReplayInput.ahk",
    A_ScriptDir "\lib\ReplayAbility.ahk",
    A_ScriptDir "\lib\AbilityKeys.ahk",
    A_ScriptDir "\lib\RecordingKeys.ahk",
    A_ScriptDir "\lib\CameraLibrary.ahk",
    A_ScriptDir "\lib\BuildZones.ahk",
    A_ScriptDir "\lib\SandboxMaps.ahk",
    A_ScriptDir "\lib\SandboxProbe.ahk",
    A_ScriptDir "\lib\SandboxTour.ahk",
    A_ScriptDir "\lib\MacroCamera.ahk",
    A_ScriptDir "\lib\MacroCameraCoords.ahk",
    A_ScriptDir "\lib\MacroCameraAlign.ahk",
    A_ScriptDir "\..\lib\Roblox.ahk",
    A_ScriptDir "\..\lib\AbilityCatalog.ahk",
    A_ScriptDir "\..\lib\OCR.ahk",
    A_ScriptDir "\capture_roblox.ps1",
    A_ScriptDir "\sync_portraits.ps1",
    A_ScriptDir "\calibration\sandbox_replay.ahk"
] {
    if !FileExist(required) {
        MsgBox("Strategy Lab Editor package is incomplete.`nMissing: " required, "Strategy Lab Editor", "Iconx")
        ExitApp()
    }
}

SLE_FinishInterruptedSave()
SLE_SetLabIcon()

try {
    SLEWindow := WebViewGui("+Resize -Caption MinSize1080x700", SLEWindowTitle, , {
        DllPath: dllPath,
        DataDir: dataDir,
        DefaultWidth: 1440,
        DefaultHeight: 900
    })
    SLEWindow.OnEvent("Close", SLE_OnWindowClose)
    SLEWindow.AddCallbackToScript("AppReady", SLE_AppReady)
    SLEWindow.AddCallbackToScript("PickStrategyPath", SLE_PickStrategyPath)
    SLEWindow.AddCallbackToScript("OpenStrategyPath", SLE_OpenStrategyPath)
    SLEWindow.AddCallbackToScript("CommitOpen", SLE_CommitOpen)
    SLEWindow.AddCallbackToScript("ListStrategies", SLE_ListStrategies)
    SLEWindow.AddCallbackToScript("SetDirty", SLE_SetDirty)
    SLEWindow.AddCallbackToScript("ParseStrategyText", SLE_ParseStrategyText)
    SLEWindow.AddCallbackToScript("GetStrategyMetadata", SLE_GetStrategyMetadata)
    SLEWindow.AddCallbackToScript("GetMapCatalog", SLE_GetMapCatalog)
    SLEWindow.AddCallbackToScript("ChooseMacroRoot", SLE_ChooseMacroRoot)
    SLEWindow.AddCallbackToScript("LoadCachedMap", SLE_LoadCachedMap)
    SLEWindow.AddCallbackToScript("AutoLoadMapBackground", SLE_AutoLoadMapBackground)
    SLEWindow.AddCallbackToScript("GetMapTemplate", SLE_GetMapTemplate)
    SLEWindow.AddCallbackToScript("RespawnedCamera", SLE_RespawnedCamera)
    SLEWindow.AddCallbackToScript("ImportMap", SLE_ImportMap)
    SLEWindow.AddCallbackToScript("CaptureRoblox", SLE_CaptureRoblox)
    SLEWindow.AddCallbackToScript("CaptureBuildZones", SLE_CaptureBuildZones)
    SLEWindow.AddCallbackToScript("SaveBuildZones", SLE_SaveBuildZones)
    SLEWindow.AddCallbackToScript("LoadBuildZones", SLE_LoadBuildZones)
    SLEWindow.AddCallbackToScript("SandboxTourList", SLE_SandboxTourList)
    SLEWindow.AddCallbackToScript("SandboxTourBegin", SLE_SandboxTourBegin)
    SLEWindow.AddCallbackToScript("SandboxTourGoTo", SLE_SandboxTourGoTo)
    SLEWindow.AddCallbackToScript("SandboxTourCapture", SLE_SandboxTourCapture)
    SLEWindow.AddCallbackToScript("SandboxTourZones", SLE_SandboxTourZones)
    SLEWindow.AddCallbackToScript("SandboxTourProbe", SLE_SandboxTourProbe)
    SLEWindow.AddCallbackToScript("SandboxTourStop", SLE_SandboxTourStop)
    SLEWindow.AddCallbackToScript("SandboxTourEnd", SLE_SandboxTourEnd)
    SLEWindow.AddCallbackToScript("SaveGeometry", SLE_SaveGeometry)
    SLEWindow.AddCallbackToScript("GetGeometry", SLE_GetGeometry)
    SLEWindow.AddCallbackToScript("GetPortrait", SLE_GetPortrait)
    SLEWindow.AddCallbackToScript("RefreshPortrait", SLE_RefreshPortrait)
    SLEWindow.AddCallbackToScript("GetPortraitStatus", SLE_GetPortraitStatus)
    SLEWindow.AddCallbackToScript("SyncLoadoutPortraits", SLE_SyncLoadoutPortraits)
    SLEWindow.AddCallbackToScript("SaveCopy", SLE_SaveCopy)
    SLEWindow.AddCallbackToScript("OverwriteStrategy", SLE_OverwriteStrategy)
    SLEWindow.AddCallbackToScript("CalibrationCapture", SLE_CalibrationCapture)
    SLEWindow.AddCallbackToScript("FocusRoblox", SLE_FocusRoblox)
    SLEWindow.AddCallbackToScript("OpenCalibrationFolder", SLE_OpenCalibrationFolder)
    SLEWindow.AddCallbackToScript("SaveCalibrationStrat", SLE_SaveCalibrationStrat)
    SLEWindow.AddCallbackToScript("ReplayCalibrationStrat", SLE_ReplayCalibrationStrat)
    SLEWindow.AddCallbackToScript("ReplayStrategySandbox", SLE_ReplayStrategySandbox)
    SLEWindow.AddCallbackToScript("GetReplayStatus", SLE_GetReplayStatus)
    SLEWindow.AddCallbackToScript("GetAbilityKeys", SLE_GetAbilityKeys)
    SLEWindow.AddCallbackToScript("SetAbilityKey", SLE_SetAbilityKey)
    SLEWindow.AddCallbackToScript("GetRecordingKeys", SLE_GetRecordingKeys)
    SLEWindow.AddCallbackToScript("MinimizeWindow", SLE_MinimizeWindow)
    SLEWindow.AddCallbackToScript("ToggleMaximize", SLE_ToggleMaximize)
    SLEWindow.AddCallbackToScript("BeginWindowDrag", SLE_BeginWindowDrag)
    SLEWindow.AddCallbackToScript("GetBrandIcon", SLE_GetBrandIcon)
    SLEWindow.AddCallbackToScript("GetMacroTheme", SLE_GetMacroTheme)
    SLEWindow.AddCallbackToScript("CloseWindow", SLE_CloseWindow)
    ; Before the UI loads: no reload, no history navigation, no dropped file can replace the page and drop unsaved work.
    SLEHardenFailures := SLE_HardenWebView(SLEWindow)
    SLEWindow.Navigate("ui/index.html")
    SLEWindow.Show("w1440 h900 Center")
    SLE_ReplaceTrayMenu()
} catch as err {
    MsgBox("Could not start Strategy Lab Editor.`n`n" err.Message "`n`nMake sure Microsoft Edge WebView2 Runtime is installed.",
        "Strategy Lab Editor", "Iconx")
    ExitApp()
}

SLE_ArgValue(name) {
    loop A_Args.Length {
        if (A_Args[A_Index] = name && A_Index < A_Args.Length)
            return A_Args[A_Index + 1]
    }
    return ""
}

SLE_InitialStrategyArg() {
    path := SLE_ArgValue("--strategy")
    if (path = "") {
        for arg in A_Args {
            if (SubStr(arg, 1, 2) != "--") {
                path := arg
                break
            }
        }
    }
    ; A relative path is the caller's: it is resolved from the folder the caller started the host in, not from _app.
    return SLE_ResolveStrategyArg(path, A_InitialWorkingDir)
}

SLE_SendOpenPath(hwnd, path) {
    global SLECopyDataTag
    if !hwnd || path = "" || !FileExist(path)
        return false

    charCount := StrPut(path, "UTF-16")
    if (charCount < 2 || charCount > 16384)
        return false
    payload := Buffer(charCount * 2, 0)
    StrPut(path, payload, "UTF-16")

    ptrOffset := A_PtrSize = 8 ? 16 : 8
    cdsSize := A_PtrSize = 8 ? 24 : 12
    cds := Buffer(cdsSize, 0)
    NumPut("UPtr", SLECopyDataTag, cds, 0)
    NumPut("UInt", payload.Size, cds, A_PtrSize)
    NumPut("Ptr", payload.Ptr, cds, ptrOffset)

    result := 0
    sent := 0
    try sent := DllCall("user32\SendMessageTimeoutW",
        "Ptr", hwnd, "UInt", 0x004A, "Ptr", 0, "Ptr", cds.Ptr,
        "UInt", 0x2, "UInt", 1000, "Ptr*", &result, "Ptr")
    return sent != 0 && result != 0
}

SLE_ReceiveCopyData(wParam, lParam, msg, hwnd) {
    global SLECopyDataTag, SLEUiReady, SLEPendingPath
    if !lParam
        return 0

    ptrOffset := A_PtrSize = 8 ? 16 : 8
    tag := NumGet(lParam, 0, "UPtr")
    bytes := NumGet(lParam, A_PtrSize, "UInt")
    dataPtr := NumGet(lParam, ptrOffset, "Ptr")
    if (tag != SLECopyDataTag || !dataPtr || bytes < 2 || bytes > 32768 || Mod(bytes, 2) != 0)
        return 0

    path := ""
    try path := RTrim(StrGet(dataPtr, Floor(bytes / 2), "UTF-16"), Chr(0))
    if (path = "" || !FileExist(path) || !RegExMatch(path, "i)\.strat$"))
        return 0

    if !SLEUiReady {
        SLEPendingPath := path
    } else {
        ; The document is only replaced after the UI confirms (it may hold unsaved changes).
        SetTimer(SLE_RequestOpenInWeb.Bind(path), -10)
    }
    return 1
}

SLE_RequestOpenInWeb(path) {
    global SLEWindow
    if IsObject(SLEWindow)
        try SLEWindow.ExecuteScriptAsync("window.strategyLab.requestOpen(" SLE_JsonQuote(path) ");")
}

; Window of Roblox for the editor, resolved by lib\Roblox.ahk (it also covers the UWP build, where the input sink
; is a child control of ApplicationFrameHost). 0 = Roblox is not open.
SLE_GetRobloxHwnd() {
    return GetRobloxHWND()
}

; true only when Roblox is the active window afterwards (ActivateRoblox restores it if minimized and waits <= 1 s).
SLE_FocusRoblox(WebView := 0, *) {
    return ActivateRoblox() ? true : false
}

SLE_Notify(message, kind := "error") {
    global SLEWindow, SLEUiReady
    if (!IsObject(SLEWindow) || !SLEUiReady || Trim(String(message)) = "")
        return
    script := "window.strategyLab.notify(" SLE_JsonQuote(message) "," SLE_JsonQuote(kind) ");"
    SetTimer(() => SLEWindow.ExecuteScriptAsync(script), -1)
}

SLE_TruthyArg(value) {
    if (value = "" || IsObject(value))
        return false
    if IsNumber(value)
        return Number(value) != 0
    text := StrLower(Trim(String(value)))
    return (text = "true" || text = "yes")
}

SLE_BeginWindowDrag(WebView, *) {
    global SLEWindow, SLEDragging, SLEDragOffsetX, SLEDragOffsetY, SLEDragLastX, SLEDragLastY
    if (!IsObject(SLEWindow) || SLEDragging)
        return false

    CoordMode("Mouse", "Screen")
    try {
        if (WinGetMinMax("ahk_id " SLEWindow.Hwnd) != 0)
            return false
        MouseGetPos(&mouseX, &mouseY)
        WinGetPos(&winX, &winY, , , "ahk_id " SLEWindow.Hwnd)
    } catch {
        return false
    }

    SLEDragOffsetX := winX - mouseX
    SLEDragOffsetY := winY - mouseY
    SLEDragLastX := winX
    SLEDragLastY := winY
    SLEDragging := true
    SetTimer(SLE_DragWindowStep, 8)
    return true
}

SLE_DragWindowStep() {
    global SLEWindow, SLEDragging, SLEDragOffsetX, SLEDragOffsetY, SLEDragLastX, SLEDragLastY
    CoordMode("Mouse", "Screen")

    if (!SLEDragging || !IsObject(SLEWindow) || !GetKeyState("LButton", "P")) {
        SLEDragging := false
        SetTimer(SLE_DragWindowStep, 0)
        return
    }

    MouseGetPos(&mouseX, &mouseY)
    targetX := mouseX + SLEDragOffsetX
    targetY := mouseY + SLEDragOffsetY
    if (targetX = SLEDragLastX && targetY = SLEDragLastY)
        return

    SLEDragLastX := targetX
    SLEDragLastY := targetY
    static SWP_MOVEONLY := 0x1 | 0x4 | 0x10
    try DllCall("user32\SetWindowPos",
        "Ptr", SLEWindow.Hwnd, "Ptr", 0,
        "Int", targetX, "Int", targetY, "Int", 0, "Int", 0,
        "UInt", SWP_MOVEONLY)
}

; The icon of the window, of the taskbar and of the title bar: the own one of the Lab, or else the one of the macro. It is set before
; the window is made: a window takes the icon of the script when it is created (WebViewToo does not set another one).
SLE_SetLabIcon() {
    path := SLE_BrandIconPath()
    if (path != "")
        try TraySetIcon(path)
}

SLE_BrandIconPath() {
    candidates := [A_ScriptDir "\strategy-lab.ico"]
    SplitPath(A_ScriptDir, , &parent)
    if (parent != "")
        candidates.Push(parent "\icon.ico")
    candidates.Push(A_ScriptDir "\icon.ico")
    root := SLE_FindMacroRoot()
    if (root != "")
        candidates.Push(root "\icon.ico")

    for path in candidates {
        if FileExist(path)
            return path
    }
    return ""
}

SLE_GetBrandIcon(WebView := 0, *) {
    global SLEBrandIcon
    if (SLEBrandIcon != "")
        return SLEBrandIcon
    path := SLE_BrandIconPath()
    if (path = "")
        return ""
    try SLEBrandIcon := SLE_ImageDataUrl(path)
    catch
        return ""
    return SLEBrandIcon
}

SLE_MinimizeWindow(WebView, *) {
    global SLEWindow
    if !IsObject(SLEWindow)
        return false
    try {
        SLEWindow.Minimize()
        return true
    } catch {
        return false
    }
}

SLE_ToggleMaximize(WebView, *) {
    global SLEWindow
    if !IsObject(SLEWindow)
        return false
    try {
        if (WinGetMinMax("ahk_id " SLEWindow.Hwnd) = 1)
            SLEWindow.Restore()
        else
            SLEWindow.Maximize()
        return true
    } catch {
        return false
    }
}

SLE_CloseWindow(WebView, *) {
    global SLEWindow, SLEForceClose
    if !IsObject(SLEWindow)
        return false
    ; The UI already asked about unsaved changes, so the native close handler must not ask again.
    SLEForceClose := true
    try PostMessage(0x0010, 0, 0, , "ahk_id " SLEWindow.Hwnd)
    return true
}

SLE_SetDirty(WebView, flag := 0, *) {
    global SLEDirty
    SLEDirty := SLE_TruthyArg(flag)
    return true
}

; Native close (Alt+F4, taskbar): asks when the UI reported unsaved changes. Returning 1 cancels the close.
SLE_OnWindowClose(*) {
    global SLEDirty, SLEForceClose
    SLE_LetGoOfCaptureInputs()
    if (!SLEForceClose && SLEDirty && !SLE_AskLoseChanges())
        return 1
    ; Confirmed (or nothing to lose): the exit guard must not ask a second time.
    SLEForceClose := true
    ExitApp()
}

; A capture moves the camera inside this process (right button held, then a key for the walk) and ExitApp cuts that thread without
; its finally. So the inputs are let go of before the question, while it is on screen they are up. If the answer is "No" the
; capture goes on with Roblox out of focus and the mouse moved: it is marked, and it ends with an error (SLE_CaptureIsActive,
; SLE_CaptureNotInterrupted). A tour is stopped, and the tower it has in hand is cancelled: that takes Roblox to the front for a
; moment, and the question has to be seen.
SLE_LetGoOfCaptureInputs() {
    global SLEWindow, SLECapturing, SLECaptureInterrupted
    try GameReleaseAll()
    if SLECapturing
        SLECaptureInterrupted := true
    if (SandboxTourLetGo() && IsObject(SLEWindow))
        try WinActivate("ahk_id " SLEWindow.Hwnd)
}

; The focus checks of GameInput for the camera thread: after an interruption Roblox is never "active" and is not brought forward,
; so the next input of the sequence throws instead of going on. The same in a capture of a tour that was stopped; and a tour that
; loses the focus during a capture does not take it back.
SLE_CaptureIsActive() {
    global SLECaptureInterrupted
    return !SLECaptureInterrupted && !(SandboxTour.Strict && SandboxTour.Stopped) && IsRobloxActive()
}

SLE_CaptureRecover() {
    global SLECaptureInterrupted
    return !SLECaptureInterrupted && !SandboxTour.Strict && ActivateRoblox()
}

; The one question about unsaved changes (window close, tray, session end). true = the user accepts to lose them.
SLE_AskLoseChanges(*) {
    global SLECloseAsking, SLEWindow
    if SLECloseAsking
        return false
    SLECloseAsking := true
    answer := ""
    try {
        try SLEWindow.Opt("+OwnDialogs")
        answer := MsgBox("This strategy has unsaved changes.`n`nClose Strategy Lab and lose them?",
            "Strategy Lab Editor", "YesNo Icon! Default2")
    } finally {
        SLECloseAsking := false
    }
    return answer = "Yes"
}

; OnExit: any exit that did not come through the window (tray Exit, Reload Script, logoff, shutdown) also asks.
; Returning 1 cancels the exit.
SLE_OnExit(reason, code) {
    global SLEDirty, SLEForceClose
    SLE_LetGoOfCaptureInputs()
    if SLE_ExitDecision(reason, SLEDirty, SLEForceClose, SLE_AskLoseChanges)
        return 1
    ; Past the question, so a cancelled exit leaves the replay alone. Window, tray and session end all arrive here.
    SLE_EndReplayOnExit(reason)
    return 0
}

; The runner is a separate process: left alone it would keep sending input with nobody watching it. Ended once, with the
; same Retire as a new launch (ask, wait, kill its tree, release the inputs).
SLE_EndReplayOnExit(reason) {
    global SLEReplayRun, SLEReplayStarting
    ; From here no launch can start another runner (the one being launched would be created after this exit looked).
    SLEReplayStarting := true
    run := SLEReplayRun
    if !IsObject(run)
        return
    SLEReplayRun := 0
    ; A launch that is waiting for this runner to leave owns it (closing), and its thread will not go on: this exit ends it.
    run.closing := false
    ; Windows gives a closing session only a few seconds in all.
    grace := (reason = "Logoff" || reason = "Shutdown") ? Min(ReplayHost.GraceMs, 1500) : ReplayHost.GraceMs
    try ReplayHost.Retire(run, grace)
}

; The stock tray menu has Exit and Reload Script, which would drop unsaved work: only entries that go through the window.
SLE_ReplaceTrayMenu() {
    try {
        A_TrayMenu.Delete()
        A_TrayMenu.Add("Show Strategy Lab", SLE_ShowWindow)
        A_TrayMenu.Add("Close Strategy Lab", SLE_RequestClose)
        A_TrayMenu.Default := "Show Strategy Lab"
    }
}

SLE_ShowWindow(*) {
    global SLEWindow
    if IsObject(SLEWindow)
        try WinActivate("ahk_id " SLEWindow.Hwnd)
}

SLE_RequestClose(*) {
    global SLEWindow
    if IsObject(SLEWindow)
        try PostMessage(0x0010, 0, 0, , "ahk_id " SLEWindow.Hwnd)
}

; Browser behaviours that replace the page (F5, Ctrl+R, Reload in the context menu, Alt+Left, a file dropped on the
; window) would throw away unsaved work. Accelerator keys, the stock context menu and external drop are turned off; the
; navigation handler below is the second line, it also covers whatever a setting could not. Returns the names of the
; settings that could not be applied.
SLE_HardenWebView(window) {
    failures := []
    ctl := window.Control
    try ctl.Settings.AreBrowserAcceleratorKeysEnabled := 0
    catch
        failures.Push("browser keys")
    try ctl.Settings.AreDefaultContextMenusEnabled := 0
    catch
        failures.Push("context menu")
    try ctl.AllowExternalDrop := 0
    catch
        failures.Push("file drop")
    try ctl.wv.add_NavigationStarting(SLE_OnNavigationStarting)
    catch
        failures.Push("navigation guard")
    return failures
}

SLE_OnNavigationStarting(sender, args) {
    global SLENav
    allowed := false
    try allowed := SLE_NavigationAllowed(SLENav, args.Uri)
    if !allowed
        try args.Cancel := 1
}

; ahk.GetMacroTheme(): the macro's active theme as JSON. Never throws.
SLE_GetMacroTheme(WebView := 0, *) {
    try return MacroThemeJson()
    catch
        return '{"id":"default","name":"Default","scheme":"dark","colors":{}}'
}

; Runs before a strategy can be opened: the one that was being saved may only be there under a temporary name.
SLE_FinishInterruptedSave() {
    global SLERecoverNote
    try
        SLERecoverNote := SLE_RecoverSwap().message
    catch as err
        SLERecoverNote := "Strategy Lab could not check whether a save was interrupted: " err.Message
}

SLE_AppReady(WebView, *) {
    global SLEPendingPath, SLEUiReady, SLEHardenFailures, SLERecoverNote
    SLEUiReady := true
    ; a page that has just loaded leads no tour: it is the one of a page that is gone
    SandboxTourEnd()
    SLE_Notify(SLERecoverNote, "recovered")
    SLERecoverNote := ""
    if SLEHardenFailures.Length
        SLE_Notify("Some protections against losing unsaved work could not be turned on (" SLE_Join(SLEHardenFailures, ", ")
            . "). Save before pressing F5 or Alt+Left, or dropping a file on the window.", "warn")
    ; The interface opens it like any other. One that is gone by now is asked for too, so that the user is told.
    if (SLEPendingPath != "") {
        SetTimer(SLE_RequestOpenInWeb.Bind(SLEPendingPath), -80)
        SLEPendingPath := ""
    }
    return "ready"
}

; Every file dialog belongs to the window, as the question about unsaved changes does: it stays over it and the window waits with
; it. Otherwise a click on the window hides the dialog and the Lab looks stuck. (The option is of this thread.)
SLE_SelectFile(args*) {
    global SLEWindow
    SLEWindow.Opt("+OwnDialogs")
    return FileSelect(args*)
}

; Only chooses the file. The UI confirms before discarding changes and then calls OpenStrategyPath.
SLE_PickStrategyPath(WebView, *) {
    return SLE_SelectFile(1, , "Open Ultimate Macro strategy", "Strategy (*.strat)")
}

; Opening is two steps: this one reads the file and answers the document; nothing changes until the interface accepts it with
; CommitOpen (it asks about unsaved changes, and they may appear while the file is being read). One candidate: the last one
; asked for. The JSON is made before the candidate is kept, so a document that cannot be described is never opened.
SLE_OpenStrategyPath(WebView, path := "", *) {
    global SLECandidate, SLECandidateOrder
    static requests := 0
    requests += 1
    order := requests
    path := Trim(String(path))
    if (path = "" || !RegExMatch(path, "i)\.strat$") || !FileExist(path) || InStr(FileExist(path), "D"))
        return SLE_ErrorJson("not_strategy", "Could not open that strategy: it is not an existing .strat file.")
    try {
        doc := SLEStratDocument(path)
        json := doc.ToJson()
    } catch as err {
        return SLE_ErrorJson("open_failed", "Could not open that strategy: " err.Message)
    }
    ; Reading serves messages: a slow file does not take the place of one that was asked for later.
    if (SLECandidateOrder < order) {
        SLECandidateOrder := order
        SLECandidate := doc
    }
    return '{"ok":true,"doc":' json "}"
}

; The interface accepted the candidate: it is the open document from here on. The answer carries its map image (null when
; there is none); one that cannot be read only costs the background.
; haveStamp: the stamp of the image the interface already holds for this map and movement. When it is the current one the
; image is not read nor encoded: the answer says mapSame and the interface keeps what it has.
SLE_CommitOpen(WebView, docId := "", haveStamp := "", *) {
    global SLECandidate, SLEDoc
    if !SLE_DocIdMatches(SLECandidate, docId)
        return SLE_ErrorJson("stale_candidate", "Another strategy was asked for meanwhile. Nothing was opened.")
    doc := SLECandidate
    SLECandidate := 0
    SLEDoc := doc
    SLE_RecentNote(doc.Path)
    image := "null"
    mapError := ""
    mapSame := false
    mapStamp := ""
    ; null, undefined or an object from the page mean "holds nothing"; this never throws
    try haveStamp := IsObject(haveStamp) ? "" : String(haveStamp)
    catch
        haveStamp := ""
    if (doc.MapName != "") {
        try {
            found := SLE_MapImageFor(doc.MapName, doc.Move.moveKey)   ; the key is decided for the map there
            if (found.path != "") {
                resolved := SLE_ResolveMapName(doc.MapName)
                mapStamp := SLE_ImageStamp(found.path, found.source, resolved, found)
                if (mapStamp != "" && haveStamp == mapStamp)
                    mapSame := true
                else
                    image := SLE_ImagePayloadJson(found.path, found.source, resolved, found, mapStamp)
            }
        } catch as err {
            mapSame := false
            mapStamp := ""
            image := "null"
            mapError := "The strategy is open, but the map image could not be loaded: " err.Message
        }
    }
    return '{"ok":true,"map":' image ',"mapSame":' (mapSame ? "true" : "false") ',"mapStamp":' SLE_JsonQuote(mapStamp)
        . ',"mapError":' SLE_JsonQuote(mapError) "}"
}

SLE_ParseStrategyText(WebView, text := "", docId := "", *) {
    global SLEDoc

    if !IsObject(SLEDoc)
        return '{"ok":false,"error":"No strategy is open."}'
    ; The text belongs to the document the UI had open; if another one was opened meanwhile, nothing is touched.
    if !SLE_DocIdMatches(SLEDoc, docId)
        return SLE_StaleDocumentJson()

    try {
        text := String(text)
        if (Trim(text) = "")
            throw Error("Strategy text is empty.")
        ; Keeps the fingerprint of what was read from disk, so a later save still detects outside changes; the document
        ; keeps its identity and what was known about its encoding.
        parsed := SLEStratDocument(SLEDoc.Path, text, SLEDoc.Encoding, SLEDoc.DiskBytes, SLEDoc.DocId, SLEDoc.RoundTrip, SLEDoc.RoundTripReason)
        ; A long text takes a while: another strategy may be opened, or a save may change what is on disk. After a save it is
        ; described again, so the answer never tells the state from before it.
        loop {
            json := parsed.ToJson()
            if !SLE_DocIdMatches(SLEDoc, docId)
                return SLE_StaleDocumentJson()
            if (parsed.DiskBytes = SLEDoc.DiskBytes)
                break
            parsed.DiskBytes := SLEDoc.DiskBytes
            parsed.RoundTrip := SLEDoc.RoundTrip
            parsed.RoundTripReason := SLEDoc.RoundTripReason
        }
    } catch as err {
        return '{"ok":false,"error":' SLE_JsonQuote(err.Message) '}'
    }
    SLEDoc := parsed
    return '{"ok":true,"doc":' json '}'
}

SLE_GetMapCatalog(WebView, *) {
    catalog := SLE_MapCatalog()
    macroRoot := SLE_FindMacroRoot()
    installedMaps := SLE_InstalledMacroMapKeys(macroRoot)
    index := SLE_MapBackgroundIndex()    ; the folders are listed once for the whole list
    items := []
    for entry in catalog.list {
        key := SLE_SafeKey(entry.name)
        verified := installedMaps.Has(key)
        evidence := verified ? installedMaps[key] : ""
        cached := SLE_MapHasBackground(entry.name, index)
        items.Push("{"
            . '"name":' SLE_JsonQuote(entry.name) ','
            . '"category":' SLE_JsonQuote(entry.category) ','
            . '"difficulty":' SLE_JsonQuote(entry.difficulty) ','
            . '"supported":' (verified ? "true" : "false") ','
            . '"supportEvidence":' SLE_JsonQuote(evidence) ','
            . '"cached":' (cached ? "true" : "false") ','
            . '"ignoresMove":' SLE_JsonFlag(MacroCameraMapPolicy(entry.name, SLE_SpecialMaps()).ignoresMove)
            . "}")
    }
    return "{"
    . '"macroRoot":' SLE_JsonQuote(macroRoot) ','
        . '"maps":[' SLE_Join(items, ",") "]"
        . "}"
}

; ---- the strategies the Lab can switch to ----
; ahk.ListStrategies(): { ok, groups: [{ id, label, items: [{ path, name, map, modified }] }] }. recent: the last ones opened or saved
; here (settings.ini of the Lab, [Recent], newest first); folder: the strategies next to the open one; macro: the ones of the
; macro. Only the [Settings] map of each file is read, and a folder is not read again while its files are the same.
SLE_ListStrategies(WebView := 0, *) {
    global SLEDoc
    try {
        folder := []
        if IsObject(SLEDoc) {
            SplitPath(SLEDoc.Path, , &dir)
            folder := SLE_StratFolderItems(dir, 200)
        }
        root := SLE_FindMacroRoot()
        macro := (root != "") ? SLE_StratFolderItems(root "\Resources\Strats", 500) : []
        return '{"ok":true,"groups":['
            . '{"id":"recent","label":"Recent","items":[' SLE_Join(SLE_RecentItems(), ",") "]},"
            . '{"id":"folder","label":"Same folder","items":[' SLE_Join(folder, ",") "]},"
            . '{"id":"macro","label":"Macro strategies","items":[' SLE_Join(macro, ",") "]}]}"
    } catch as err {
        return '{"ok":false,"error":' SLE_JsonQuote(err.Message) "}"
    }
}

; The JSON of one item. `failed` says that the file could not be read (its map is then empty): such an answer is not remembered.
SLE_StratItemJson(path, modified, size, &failed) {
    text := MacroCameraReadStratText(path)
    map := ""
    if (text = "") {
        ; the reader answers "" for an empty file too: that one is read, it only has no map
        if (size > 0)
            failed := true
    } else {
        try map := Trim(MacroCameraIniRead(text, "Settings", "map", ""))
    }
    SplitPath(path, &file)
    return '{"path":' SLE_JsonQuote(path) ',"name":' SLE_JsonQuote(RegExReplace(file, "i)\.strat$")) ',"map":' SLE_JsonQuote(map)
        . ',"modified":' SLE_JsonQuote(modified) "}"
}

; The items of the .strat files of a folder, by name, as JSON texts; limit 0 = all of them. Files of more than 2 MB are left out
; (the tour does the same). The list is remembered with the name, size and time of every file it was made from.
SLE_StratFolderItems(dir, limit) {
    global SLEMemoStrats
    if (dir = "" || !DirExist(dir))
        return []
    found := Map()
    keys := ""
    try {
        loop files, dir "\*.strat", "F" {
            if (A_LoopFileSize > 2000000)
                continue
            SplitPath(A_LoopFileName, , , , &base)
            key := StrLower(base)
            if found.Has(key)
                continue
            found[key] := { path: A_LoopFileFullPath, size: A_LoopFileSize, time: A_LoopFileTimeModified }
            keys .= key "`n"
        }
    } catch {
        return []
    }
    if (keys = "")
        return []
    names := StrSplit(Sort(RTrim(keys, "`n")), "`n")
    if (limit > 0 && names.Length > limit)
        names.Length := limit
    sig := ""
    for key in names
        sig .= found[key].path "/" found[key].size "/" found[key].time ";"
    if SLEMemoStrats.Has(dir "|" limit) && SLEMemoStrats[dir "|" limit].sig == sig
        return SLEMemoStrats[dir "|" limit].items
    items := []
    failed := false
    for key in names
        items.Push(SLE_StratItemJson(found[key].path, found[key].time, found[key].size, &failed))
    if !failed
        SLE_MemoPut(SLEMemoStrats, dir "|" limit, { sig: sig, items: items }, 16)
    return items
}

; The paths of the recent strategies, newest first, as the settings of the Lab keep them (keys 1 to 10 of [Recent]).
SLE_RecentRead() {
    paths := []
    ini := SLE_SettingsRoot() "\settings.ini"
    loop 10 {
        path := ""
        try path := Trim(IniRead(ini, "Recent", A_Index, ""))
        if (path = "")
            continue
        try path := SLE_FullPath(path)
        ; the same file twice (other letters, a ".." in the path) counts once, the first one
        seen := false
        for old in paths {
            if (old = path)
                seen := true
        }
        if !seen
            paths.Push(path)
    }
    return paths
}

SLE_RecentItems() {
    items := []
    for path in SLE_RecentRead() {
        try {
            attrs := FileExist(path)
            size := (attrs = "" || InStr(attrs, "D")) ? -1 : FileGetSize(path)
            if (size < 0 || size > 2000000)
                continue
            failed := false
            items.Push(SLE_StratItemJson(path, FileGetTime(path, "M"), size, &failed))
        }
    }
    return items
}

; Puts a strategy that was opened or saved first in the recent ones (once, ten at most). The settings are the user's: a file that
; cannot be written must never stop what the user was doing.
SLE_RecentNote(path) {
    try {
        path := SLE_FullPath(path)
        if (path = "")
            return
        paths := SLE_RecentRead()
        if (paths.Length && paths[1] = path)
            return
        list := [path]
        for old in paths {
            if (old != path)
                list.Push(old)
        }
        ini := SLE_SettingsRoot() "\settings.ini"
        loop 10 {
            if (A_Index <= list.Length)
                IniWrite(list[A_Index], ini, "Recent", A_Index)
            else
                try IniDelete(ini, "Recent", A_Index)
        }
    }
}

; A cheap signature of the two folders the keys come from (name, size and time of every file), taken by listing
; them: the strategies are not opened. "" when it cannot be taken. The signature is taken BEFORE the folders are read, so a
; file that arrives meanwhile only makes the next call read them again.
SLE_MacroMapsSignature(macroRoot) {
    sig := ""
    try {
        for pattern in [macroRoot "\Resources\Maps\*.png", macroRoot "\Resources\Strats\*.strat"] {
            ; every file by name, size and time: a rename or a copy over another file of the same size changes it too
            loop files, pattern, "F"
                sig .= A_LoopFileName "/" A_LoopFileSize "/" A_LoopFileTimeModified ";"
            sig .= "#"
        }
    } catch {
        return ""
    }
    return sig
}

SLE_InstalledMacroMapKeys(macroRoot) {
    global SLEMemoCatalog
    result := Map()
    if (macroRoot = "")
        return result

    sig := SLE_MacroMapsSignature(macroRoot)
    if (sig != "" && SLEMemoCatalog.Has(macroRoot) && SLEMemoCatalog[macroRoot].sig == sig)
        return SLEMemoCatalog[macroRoot].keys    ; read by the catalog only, never changed

    complete := true    ; false when anything could not be read: such a list is not remembered
    mapsDir := macroRoot "\Resources\Maps"
    if DirExist(mapsDir) {
        try {
            loop files, mapsDir "\*.png", "F" {
                SplitPath(A_LoopFileName, , , &ext, &nameNoExt)
                name := RegExReplace(nameNoExt, "i)_Selection$", "")
                key := SLE_SafeKey(name)
                if (key != "")
                    result[key] := InStr(nameNoExt, "_Selection") ? "selection-template" : "map-template"
            }
        } catch {
            complete := false
        }
    }

    stratsDir := macroRoot "\Resources\Strats"
    if DirExist(stratsDir) {
        try {
            loop files, stratsDir "\*.strat", "F" {
                ; one strategy that cannot be read does not stop the rest
                try {
                    mapName := Trim(IniRead(A_LoopFileFullPath, "Settings", "map", ""))
                    if (mapName = "") {
                        ; IniRead answers "" for a file it cannot open too: opening it tells the two apart
                        reader := FileOpen(A_LoopFileFullPath, "r")
                        reader.Close()
                    }
                    key := SLE_SafeKey(mapName)
                    if (key != "" && !result.Has(key))
                        result[key] := "bundled-strategy"
                } catch {
                    complete := false
                }
            }
        } catch {
            complete := false
        }
    }
    if (sig != "" && complete) {
        SLE_MemoPut(SLEMemoCatalog, macroRoot, { sig: sig, keys: result }, 8)
    }
    return result
}

; Adds to a memo; one that grew past `cap` entries starts again, so it cannot grow without limit.
SLE_MemoPut(memo, key, value, cap := 64) {
    if (memo.Count >= cap && !memo.Has(key))
        memo.Clear()
    memo[key] := value
}

; The stamp of a file: its size and its time of modification, "" when it is not there. The time has a resolution of
; seconds (two on FAT), which is why the size goes with it.
SLE_FileStamp(path) {
    try {
        if (path = "" || !FileExist(path))
            return ""
        return FileGetSize(path) "@" FileGetTime(path, "M")
    } catch {
        return ""
    }
}

SLE_LoadCachedMap(WebView, mapName := "", moveKey := "nomove", *) {
    mapName := Trim(String(mapName))
    if (mapName = "")
        return ""
    found := SLE_MapImageFor(mapName, moveKey)
    if (found.path = "")
        return ""
    try return SLE_ImagePayloadJson(found.path, found.source, SLE_ResolveMapName(mapName), found)
    catch
        return ""
}

SLE_ImportMap(WebView, mapName := "", moveKey := "nomove", *) {
    mapName := Trim(String(mapName))
    if (mapName = "") {
        SLE_Notify("Choose a map from the list first.", "warn")
        return ""
    }
    moveKey := SLE_MoveKeyFor(SLE_ResolveMapName(mapName), moveKey)

    path := SLE_SelectFile(1, , "Import exact Roblox client screenshot for " mapName,
        "Images (*.png; *.jpg; *.jpeg; *.bmp)")
    if (path = "")
        return ""

    try {
        SplitPath(path, , , &ext)
        ext := StrLower(ext)
        if !(ext = "png" || ext = "jpg" || ext = "jpeg" || ext = "bmp")
            throw Error("Unsupported image format.")

        resolved := SLE_ResolveMapName(mapName)
        ; An import has no camera metadata: it works for editing and is shown as "not verified".
        CameraLibraryPlaceImage(SLE_MapCameraDir(), path, resolved, moveKey, ext, SLE_CameraWant(resolved, moveKey), "manual-import")
        found := SLE_MapImageFor(resolved, moveKey)
        return SLE_ImagePayloadJson(found.path, "map-library-import", resolved, found)
    } catch as err {
        SLE_Notify("Map import failed: " err.Message)
        return ""
    }
}

SLE_MapCatalog() {
    global SLEMapCatalog
    if IsObject(SLEMapCatalog)
        return SLEMapCatalog

    result := { list: [], byKey: Map() }
    path := A_ScriptDir "\data\maps.ini"
    if !FileExist(path) {
        SLEMapCatalog := result
        return result
    }

    sections := IniRead(path)
    for section in StrSplit(StrReplace(sections, "`r"), "`n") {
        section := Trim(section)
        if (section = "")
            continue
        display := Trim(IniRead(path, section, "display", section))
        category := Trim(IniRead(path, section, "category", "Known"))
        difficulty := Trim(IniRead(path, section, "difficulty", ""))
        macroHintText := Trim(IniRead(path, section, "macroHint", "0"))
        entry := {
            name: display,
            category: category,
            difficulty: difficulty,
            macroHint: (macroHintText = "1")
        }
        result.list.Push(entry)
        result.byKey[SLE_SafeKey(section)] := entry
        result.byKey[SLE_SafeKey(display)] := entry
        aliases := IniRead(path, section, "aliases", display)
        for alias in StrSplit(aliases, "|") {
            key := SLE_SafeKey(alias)
            if (key != "")
                result.byKey[key] := entry
        }
    }
    SLEMapCatalog := result
    return result
}

SLE_SettingsRoot() {
    dir := A_AppData "\Ultimate_Macro\StrategyLabEditor"
    if !DirExist(dir)
        DirCreate(dir)
    return dir
}

SLE_ChooseMacroRoot(WebView, *) {
    global SLEMacroRootCache, SLEWindow
    start := SLE_FindMacroRoot()
    if (start = "")
        start := A_Desktop

    SetTimer(SLE_FocusMacroFolderPicker.Bind(0), -100)
    chosen := DirSelect(start, 0, "Select the Ultimate Macro / TDS_Macro folder")
    if IsObject(SLEWindow)
        try WinActivate("ahk_id " SLEWindow.Hwnd)
    if (chosen = "")
        return ""
    chosen := SLE_NormalizeDir(chosen)
    if !SLE_IsMacroRoot(chosen) {
        SLE_Notify(
            "That folder is not an Ultimate Macro root. Choose the folder that contains Main.ahk and Resources.",
            "warn")
        return ""
    }

    SLEMacroRootCache := chosen
    settings := SLE_SettingsRoot() "\settings.ini"
    try IniWrite(chosen, settings, "Paths", "MacroRoot")
    return chosen
}

SLE_FocusMacroFolderPicker(attempt := 0) {
    title := "Select the Ultimate Macro / TDS_Macro folder"
    hwnd := WinExist(title)
    if hwnd {
        try WinActivate("ahk_id " hwnd)
        return
    }
    if (attempt < 20)
        SetTimer(SLE_FocusMacroFolderPicker.Bind(attempt + 1), -100)
}

SLE_FindMacroRoot() {
    global SLEMacroRootCache
    if (SLEMacroRootCache != "" && SLE_IsMacroRoot(SLEMacroRootCache))
        return SLEMacroRootCache

    saved := ""
    try saved := Trim(IniRead(SLE_SettingsRoot() "\settings.ini", "Paths", "MacroRoot", ""))
    ; The folder above the editor's own first (lib\MacroCamera.ahk); then the one the user chose. No Desktop scan.
    root := CameraLibraryFindRoot(A_ScriptDir, saved)
    if (root != "")
        SLEMacroRootCache := SLE_NormalizeDir(root)
    return root
}

SLE_NormalizeDir(path) {
    path := Trim(String(path))
    path := Trim(path, '"')
    if (path = "")
        return ""

    buf := Buffer(32768 * 2, 0)
    length := 0
    try length := DllCall("kernel32\GetFullPathNameW", "Str", path, "UInt", 32767, "Ptr", buf.Ptr, "Ptr", 0, "UInt")
    if (length > 0 && length < 32767)
        path := StrGet(buf, length, "UTF-16")

    return StrLen(path) > 3 ? RTrim(path, "\/") : path
}

SLE_IsMacroRoot(path) {
    if (path = "")
        return false
    path := SLE_NormalizeDir(path)
    return FileExist(path "\Main.ahk") && DirExist(path "\Resources")
}


; The settings file of the macro (SettingsFile in Main.ahk). It also holds private data of the user: only the options named
; in this file and the ability hotkeys are read from it, and nothing of it is logged.
SLE_MacroSettingsPath() => A_AppData "\Ultimate_Macro\Options\Settings.tds"

; ahk.GetAbilityKeys() / ahk.SetAbilityKey(id, key): the ability hotkeys of the macro (lib\AbilityKeys.ahk).
SLE_GetAbilityKeys(WebView := 0, *) {
    return AbilityKeysReadJson(SLE_MacroSettingsPath(), AbilityCatalog())
}

SLE_SetAbilityKey(WebView, id := "", key := "", *) {
    return AbilityKeySetJson(SLE_MacroSettingsPath(), AbilityCatalog(), String(id), String(key))
}

; ahk.GetRecordingKeys(): the recording keys the macro has configured, for the shortcut help (lib\RecordingKeys.ahk).
SLE_GetRecordingKeys(WebView := 0, *) {
    return RecordingKeysReadJson(SLE_MacroSettingsPath())
}

SLE_ReadMacroRuntimeSettings() {
    settingsPath := SLE_MacroSettingsPath()
    result := { mouseSpeed: 2, mouseDelay: 10, keyDelay: 20, cancelKey: "Q", useNumbers: true }
    if !FileExist(settingsPath)
        return result
    try result.mouseSpeed := Integer(IniRead(settingsPath, "Options", "DefaultMouseSpeed", "2"))
    try result.mouseDelay := Integer(IniRead(settingsPath, "Options", "MouseDelay", "10"))
    try result.keyDelay := Integer(IniRead(settingsPath, "Options", "KeyDelay", "20"))
    try result.cancelKey := Trim(String(IniRead(settingsPath, "Hotkeys", "CancelPlacement", "Q")))
    try result.useNumbers := (String(IniRead(settingsPath, "Options", "UseNumbers", "1")) != "0")
    if (result.cancelKey = "")
        result.cancelKey := "Q"
    result.mouseSpeed := Max(0, Min(100, result.mouseSpeed))
    result.mouseDelay := Max(-1, Min(1000, result.mouseDelay))
    result.keyDelay := Max(-1, Min(1000, result.keyDelay))
    return result
}

; ---- camera: the macro's own sequence, one session, every input through GameInput (lib\CameraLibrary.ahk) ----

global SLEContractCache := { stamp: "", contract: 0 }

; The camera contract of the macro in use, verified by the fingerprint of its functions (cached until Main.ahk or one of
; the files MacroCameraReadHelpers reads change).
SLE_CameraContract() {
    global SLEContractCache
    root := SLE_FindMacroRoot()
    stamp := ""
    if (root != "") {
        try stamp := root
        for name in ["Main.ahk", "lib\SafeExit.ahk", "lib\Roblox.ahk", "lib\HyperSleep.ahk", "lib\SpatialActions.ahk"] {
            try stamp .= "|" FileGetTime(root "\" name, "M") "|" FileGetSize(root "\" name)
        }
    }
    if (stamp != "" && SLEContractCache.stamp = stamp && IsObject(SLEContractCache.contract))
        return SLEContractCache.contract
    contract := CameraLibraryContract(root)
    SLEContractCache := { stamp: stamp, contract: contract }
    return contract
}

; The list of special maps of the macro, or 0 when it could not be read (the module then uses its own default).
SLE_SpecialMaps() {
    list := SLE_CameraContract().specialMaps
    return list.Length ? list : 0
}

; What a capture made now would be: the contract, the movement and the zoom of the map.
SLE_CameraWant(mapName, moveKey) {
    policy := MacroCameraMapPolicy(mapName, SLE_SpecialMaps())
    return { contractId: SLE_CameraContract().id, moveKey: SLE_MoveKeyFor(mapName, moveKey), zoom: policy.zoomInSteps }
}

; The move key that counts on a map (text from the interface, "" = none): Simplicity ignores the movement of the strategy, as the
; macro does, so its key is always "nomove" (MacroCameraEffectiveMoveKey).
SLE_MoveKeyFor(mapName, moveKey) {
    moveKey := Trim(String(moveKey)) = "" ? "nomove" : Trim(String(moveKey))
    return MacroCameraEffectiveMoveKey(mapName, moveKey, SLE_SpecialMaps())
}

; Every thread that sends the camera sequence starts from the same settings: Client coordinates, Event mode and the
; macro's own mouse speed, mouse delay and key delay (these settings belong to the thread, so a window-drag timer or a
; callback that changed them cannot reach this one).
SLE_CameraThreadInit() {
    CoordMode("Mouse", "Client")
    CoordMode("Pixel", "Client")
    SendMode("Event")
    GameInput.IsActive := SLE_CaptureIsActive
    GameInput.Recover := SLE_CaptureRecover
    runtime := SLE_ReadMacroRuntimeSettings()
    SetDefaultMouseSpeed(runtime.mouseSpeed)
    SetMouseDelay(runtime.mouseDelay)
    SetKeyDelay(runtime.keyDelay)
}

; The initial movement that counts for a map: the one of the strategy (the text the UI sends, or the open document), unless
; the macro never applies it on that map (Simplicity: MacroCameraEffectiveMove).
SLE_CameraMove(moveText, mapName := "") {
    ; the tour passes the move itself (SLE_TourMove), which already counts on that map
    if IsObject(moveText)
        return moveText
    return MacroCameraEffectiveMove(mapName, SLE_StrategyMove(moveText), SLE_SpecialMaps())
}

SLE_StrategyMove(moveText) {
    global SLEDoc
    text := String(moveText)
    if (Trim(text) = "" && IsObject(SLEDoc))
        text := SLEDoc.Text
    ; as the macro reads the file: the BOM of the open document's file goes back in front (it hides [Settings] from IniRead)
    if IsObject(SLEDoc)
        text := MacroCameraWithBomOf(SLEDoc.Path, text)
    return MacroCameraMoveFromText(text)
}

; Decides and, when it has to, runs the camera once. Returns { action, reason, code? }; nothing is thrown.
SLE_CameraRun(hwnd, mapName, move, freshConfirmed, reuseConfirmed := false) {
    contract := SLE_CameraContract()
    if !contract.ok
        return { action: "error", code: "contract_unverified"
            , reason: "The macro's camera could not be verified, so nothing was sent: " contract.reason }
    global SLECaptureInterrupted
    SLECaptureInterrupted := false
    SLE_CameraThreadInit()
    opts := { freshConfirmed: freshConfirmed ? true : false, reuseConfirmed: reuseConfirmed ? true : false
        , autoCloseChat: MacroCameraAutoCloseChat(SLE_MacroSettingsPath())
        , specialMaps: SLE_SpecialMaps()
        , macroRoot: contract.root, checkTheMap: MacroCameraCheckTheMap(SLE_MacroSettingsPath()) }
    return SLE_CaptureNotInterrupted(CameraLibraryEnsure(hwnd, contract.profile, mapName, move, CameraLibrarySessionPath(), opts))
}

; A full run that was interrupted by a close question (and then went on) is not a camera to rely on: it ends with an error and
; its session is not kept. A run that sent nothing is not affected.
SLE_CaptureNotInterrupted(result) {
    global SLECaptureInterrupted
    if (!SLECaptureInterrupted || result.action != "run_full")
        return result
    try MacroCameraSessionInvalidate(CameraLibrarySessionPath())
    return { action: "error", code: "capture_interrupted"
        , reason: "The window was asked to close while the camera was being aligned, so the camera is not trustworthy and the capture was dropped. Try again." }
}

SLE_CameraErrorJson(code, reason) {
    return CameraLibraryResultJson({ action: "error", code: code, reason: reason })
}

; "My character respawned": the next capture or replay asks again and aligns once.
SLE_RespawnedCamera(WebView := 0, *) {
    return MacroCameraSessionInvalidate(CameraLibrarySessionPath()) ? "true" : "false"
}

; Distance between the window and its client area, the border the macro's sX / sY take off.
SLE_WindowBorder(hwnd) {
    try {
        WinGetClientPos(&cx, &cy, , , "ahk_id " hwnd)
        WinGetPos(&wx, &wy, , , "ahk_id " hwnd)
        return { x: cx - wx, y: cy - wy }
    }
    return { x: 0, y: 0 }
}

; The [Camera] metadata of a capture: what a later load needs to know if the image still belongs to this camera.
SLE_CameraMetaFields(hwnd, mapName, move, info) {
    contract := SLE_CameraContract()
    policy := MacroCameraMapPolicy(mapName, SLE_SpecialMaps())
    border := SLE_WindowBorder(hwnd)
    return { contractId: contract.id, map: MacroCameraMapKey(mapName), moveKey: move.moveKey, zoom: policy.zoomInSteps
        , moveEnabled: move.enabled ? 1 : 0, moveDirection: move.direction, moveDuration: move.duration
        , clientW: info.w, clientH: info.h, borderX: border.x, borderY: border.y, macroVersion: contract.version }
}

SLE_DropTemp(path) {
    try FileDelete(path)
}

; A capture that did not happen for a reason the interface tells apart from a failure: its code.
class SLE_CaptureError extends Error {
    __New(code, message) {
        super.__New(message)
        this.Code := code
    }
}

SLE_RobloxNotActive() {
    return SLE_CaptureError("roblox_not_active", "Roblox was not the window in front, so nothing was captured or saved. Click its window, leave it uncovered and try again.")
}

; Bringing the window forward is not input. The capture copies the screen: with anything else in front it would be a
; picture of that, so without Roblox there is no capture. In a tour it is in front already, or the user took it away.
SLE_BringRobloxForward() {
    if SandboxTour.Strict {
        SandboxTourCheck()
        SandboxTourPark()
    } else if !ActivateRoblox() {
        throw SLE_RobloxNotActive()
    }
    Sleep(250)
}

SLE_CaptureFailureJson(err, what) {
    return (err is SLE_CaptureError || err is SandboxTourError) ? SLE_CameraErrorJson(err.Code, err.Message) : SLE_CameraErrorJson("capture_failed", what err.Message)
}

; The chat panel covers part of the picture and of the places where the Lab clicks, and the camera sequence only closes it when it
; aligns. Closes it (when the macro's AutoCloseChat option is on) once, with Roblox in front, before the first input or the picture
; of an operation that does not go through the full alignment (a reused camera, the Sandbox panel of a tour). It checks the pixel
; again and retries once (MacroCameraKeepChatClosed). Roblox has to be the active window already, unless `bring`: the step that
; asks for it brings it forward anyway. owner: a step of a tour has done it already. stop: () => true asks to stop before
; the next click. Never an error: a chat that cannot be closed leaves the operation as it was. Returns true when the chat ends
; closed.
SLE_KeepChatClosed(hwnd, owner := 0, bring := false, stop := 0) {
    if (owner = SandboxTour)
        return true
    try {
        if (!bring && !GameInput.IsActive.Call())
            return false
        return MacroCameraKeepChatClosed(hwnd, MacroCameraAutoCloseChat(SLE_MacroSettingsPath()), stop)
    }
    return false
}

; What a step of a tour does before it touches the game (SandboxTourReadyNow: each step calls it where its own focus rules hold,
; the strict ones without taking Roblox back): the chat closed, unless the tour was stopped, also between two clicks.
SLE_TourReady(step) {
    if SandboxTour.Stopped
        return false
    return SLE_KeepChatClosed(SLE_GetRobloxHwnd(), 0, false, () => SandboxTour.Stopped)
}

; A minimised window has no size, and the camera measures it before it decides anything.
SLE_RestoreRoblox(hwnd) {
    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    if (w < 100 || h < 100)
        SLE_BringRobloxForward()
}

; One at a time with the Roblox window: a capture takes seconds and serves messages meanwhile. "" = it is free, and taken from
; now on (the capture gives it back with SLE_LeaveRoblox); otherwise the answer for the interface.
; owner: the first argument of the capture, which the bridge fills in with the window. The steps of a tour call the same functions
; with SandboxTour: the tour has Roblox from its beginning to its end.
SLE_TakeRoblox(owner := 0) {
    global SLECapturing
    if (owner = SandboxTour)
        return ""
    if SandboxTour.Active
        return SLE_CameraErrorJson("tour_running", SLE_TourRunningText())
    if SLE_ReplayIsLive()
        return SLE_CameraErrorJson("replay_running", "A Sandbox replay is running. Let it end or close it, then capture.")
    if SLECapturing
        return SLE_CameraErrorJson("capture_running", "Another capture is being made. Wait until it ends.")
    SLECapturing := true
    return ""
}

; The Lab comes back to the front, except between the steps of a tour.
SLE_LeaveRoblox(owner := 0) {
    global SLEWindow, SLECapturing
    if (owner = SandboxTour)
        return
    SLECapturing := false
    if IsObject(SLEWindow)
        try WinActivate("ahk_id " SLEWindow.Hwnd)
}

SLE_TourRunningText() => "A tour of the maps is using Roblox. Wait until it ends, or stop it with Esc or F2."

; Capture of the Roblox client for a map. Answers the structured result of the camera ({ ok, action, code, reason,
; image }); the image is only there when the camera is ready (reuse or run_full). confirm_fresh and refuse_respawn
; send nothing: the UI asks and calls again with freshConfirmed.
SLE_CaptureRoblox(WebView, mapName := "", moveText := "", freshConfirmed := false, reuseConfirmed := false, *) {
    mapName := SLE_ResolveMapName(Trim(String(mapName)))
    if (mapName = "")
        return SLE_CameraErrorJson("no_map", "Choose a map first so the capture has a name in the library.")
    hwnd := SLE_GetRobloxHwnd()
    if !hwnd
        return SLE_CameraErrorJson("no_roblox", "Roblox was not found. Open a TDS match first.")
    if ((json := SLE_TakeRoblox(WebView)) != "")
        return json

    temp := ""
    try {
        SLE_RestoreRoblox(hwnd)
        move := SLE_CameraMove(moveText, mapName)
        result := SLE_CameraRun(hwnd, mapName, move, SLE_TruthyArg(freshConfirmed), SLE_TruthyArg(reuseConfirmed))
        if (result.action = "reuse" || result.action = "run_full") {
            SLE_BringRobloxForward()
            ; a reused camera sends nothing, so the chat of the game would be in the picture
            SLE_KeepChatClosed(hwnd, WebView)
            x := 0, y := 0, w := 0, h := 0
            WinGetClientPos(&x, &y, &w, &h, "ahk_id " hwnd)
            if (w < 100 || h < 100)
                throw Error("Roblox client rectangle is not usable.")
            temp := SLE_MapRoot() "\capture-" A_TickCount ".png"
            SLE_RunCaptureHelper(x, y, w, h, temp, true)
            fields := SLE_CameraMetaFields(hwnd, mapName, move, { w: w, h: h })
            CameraLibraryPlaceImage(SLE_MapCameraDir(), temp, mapName, move.moveKey, "png"
                , SLE_CameraWant(mapName, move.moveKey), "standalone-aligned", fields)
            found := SLE_MapImageFor(mapName, move.moveKey)
            json := CameraLibraryResultJson(result, ',"image":' SLE_ImagePayloadJson(found.path, "roblox-client-lossless-aligned", mapName, found))
        } else {
            json := CameraLibraryResultJson(result)
        }
    } catch as err {
        json := SLE_CaptureFailureJson(err, "Could not capture Roblox: ")
    } finally {
        if (temp != "")
            SLE_DropTemp(temp)
        SLE_LeaveRoblox(WebView)
    }
    return json
}

; ---- no-build zones --------------------------------------------------------------------------------------------------
; The game paints the ground where a tower cannot be placed while one is in hand. The editor detects it from two captures
; (the saved map image and one made with a tower in hand); the host only takes the second capture and stores the result.

SLE_ZonesDir() {
    dir := SLE_MapRoot() "\zones"
    if !DirExist(dir)
        DirCreate(dir)
    return dir
}

; Screenshot of the Roblox client with a tower in hand, for the zone detection. It NEVER sends input (outside of a tour the user
; holds the tower, and a click could place it; in a tour of maps SLE_BringRobloxForward only takes the mouse out of the way, and
; the step closed the chat of the game before it took the tower): the camera is asked
; with freshConfirmed = false, so a session that does not match, or one the user does not confirm as untouched, ends here
; with a message (lib\BuildZones.ahk BuildZonesGate). The map image of the library is not touched: the answer carries the
; capture, and the interface compares it with the saved map. Same structured answer as the map capture
; ({ ok, action, code, reason, image }); the image is only there when the camera was confirmed untouched.
SLE_CaptureBuildZones(WebView, mapName := "", moveText := "", reuseConfirmed := false, plane := "ground", *) {
    plane := StrLower(Trim(String(plane)))
    if !BuildZonesPlaneOk(plane)
        return SLE_CameraErrorJson("bad_plane", "The zone plane must be ground or cliff.")
    mapName := SLE_ResolveMapName(Trim(String(mapName)))
    if (mapName = "")
        return SLE_CameraErrorJson("no_map", "Choose a map first so the zones belong to it.")
    hwnd := SLE_GetRobloxHwnd()
    if !hwnd
        return SLE_CameraErrorJson("no_roblox", "Roblox was not found. Open a TDS match first.")
    if ((json := SLE_TakeRoblox(WebView)) != "")
        return json

    temp := ""
    try {
        SLE_RestoreRoblox(hwnd)
        move := SLE_CameraMove(moveText, mapName)
        ensure := SLE_CameraRun(hwnd, mapName, move, false, SLE_TruthyArg(reuseConfirmed))
        gate := BuildZonesGate(ensure)
        if !gate.proceed {
            json := CameraLibraryResultJson({ action: gate.action, code: gate.code, reason: gate.reason })
        } else {
            SLE_BringRobloxForward()
            x := 0, y := 0, w := 0, h := 0
            WinGetClientPos(&x, &y, &w, &h, "ahk_id " hwnd)
            if (w < 100 || h < 100)
                throw Error("Roblox client rectangle is not usable.")
            base := BuildZonesBaseCheck(SLE_MapImageFor(mapName, move.moveKey), w, h)
            if !base.ok {
                json := CameraLibraryResultJson({ action: "error", code: base.code, reason: base.reason })
            } else {
                temp := SLE_MapRoot() "\zones-capture-" A_TickCount ".png"
                ; where the pointer is in the client: the detector needs it to tell the tower in hand from the rest of the picture
                mouseX := 0, mouseY := 0
                CoordMode("Mouse", "Client")
                MouseGetPos(&mouseX, &mouseY)
                SLE_RunCaptureHelper(x, y, w, h, temp, true)
                image := "{" '"name":' SLE_JsonQuote("build-zones-" plane ".png") ','
                    . '"mouse":{"x":' mouseX ',"y":' mouseY '},'
                    . '"mapName":' SLE_JsonQuote(mapName) ','
                    . '"source":"build-zones-capture","format":"png","lossless":true,'
                    . '"plane":' SLE_JsonQuote(plane) ','
                    . '"moveKey":' SLE_JsonQuote(move.moveKey) ','
                    . '"clientW":' w ',"clientH":' h ','
                    . '"dataUrl":' SLE_JsonQuote(SLE_ImageDataUrl(temp)) "}"
                json := CameraLibraryResultJson(gate, ',"image":' image)
            }
        }
    } catch as err {
        json := SLE_CaptureFailureJson(err, "Could not capture the zones: ")
    } finally {
        if (temp != "")
            SLE_DropTemp(temp)
        SLE_LeaveRoblox(WebView)
    }
    return json
}

; Saves the zone text of a map, initial movement and plane in the map library (next to the camera images, never inside
; the .strat). clientW / clientH = the client the capture was made at. Answer: BuildZonesJson.
SLE_SaveBuildZones(WebView, mapName := "", moveKey := "nomove", plane := "ground", clientW := 0, clientH := 0, text := "", *) {
    plane := StrLower(Trim(String(plane)))
    resolved := SLE_ResolveMapName(Trim(String(mapName)))
    moveKey := SLE_MoveKeyFor(resolved, moveKey)
    contract := SLE_CameraContract()
    if !contract.ok
        return BuildZonesJson({ ok: false, code: "contract_unverified", reason: "The macro's camera could not be verified, so the zone was not saved: " contract.reason })
    if (!IsNumber(clientW) || !IsNumber(clientH))
        return BuildZonesJson({ ok: false, code: "bad_request", reason: "The client size is missing." })
    policy := MacroCameraMapPolicy(resolved, SLE_SpecialMaps())
    fields := { contractId: contract.id, map: MacroCameraMapKey(resolved), moveKey: moveKey, zoom: policy.zoomInSteps
        , clientW: Integer(clientW), clientH: Integer(clientH), macroVersion: contract.version }
    saved := BuildZonesSave(SLE_ZonesDir(), resolved, moveKey, plane, text, fields)
    SLEMemoZones.Clear()    ; a save inside the same second with the same size cannot be told from the old file by its stamp
    if !saved.ok
        return BuildZonesJson({ ok: false, code: "save_failed", reason: saved.reason })
    return BuildZonesJson(BuildZonesLoad(SLE_ZonesDir(), resolved, moveKey, plane, SLE_CameraWant(resolved, moveKey)))
}

; The saved zone of a map, initial movement and plane. A zone of another camera is answered as outdated (no text); the
; optional client size (> 0) is the one of the image on screen. Answer: BuildZonesJson.
SLE_LoadBuildZones(WebView, mapName := "", moveKey := "nomove", plane := "ground", clientW := 0, clientH := 0, *) {
    plane := StrLower(Trim(String(plane)))
    resolved := SLE_ResolveMapName(Trim(String(mapName)))
    moveKey := SLE_MoveKeyFor(resolved, moveKey)
    want := SLE_CameraWant(resolved, moveKey)
    if (IsNumber(clientW) && IsNumber(clientH) && Integer(clientW) > 0 && Integer(clientH) > 0) {
        want.clientW := Integer(clientW)
        want.clientH := Integer(clientH)
    }
    zonesDir := SLE_ZonesDir()
    ; The answer depends on the zone file, its metadata and what was asked (the camera included), nothing else.
    memoKey := ""
    zoneStamp := SLE_FileStamp(BuildZonesPath(zonesDir, resolved, moveKey, plane))
    if (zoneStamp != "") {
        memoKey := resolved "|" moveKey "|" plane "|" want.contractId "|" want.zoom "|"
            . (want.HasOwnProp("clientW") ? want.clientW : "") "|" (want.HasOwnProp("clientH") ? want.clientH : "") "|"
            . zoneStamp "|" SLE_FileStamp(BuildZonesMetaPath(zonesDir, resolved, moveKey, plane))
        if SLEMemoZones.Has(memoKey)
            return SLEMemoZones[memoKey]
    }
    result := BuildZonesLoad(zonesDir, resolved, moveKey, plane, want)
    json := BuildZonesJson(result)
    ; a file or its metadata that could not be read this time may be readable the next one: only an answer that is a whole
    ; zone of this camera is remembered; outdated, corrupt, incomplete or missing ones are worked out every time
    if (memoKey != "" && result.ok && result.found && result.state = "current")
        SLE_MemoPut(SLEMemoZones, memoKey, json, 64)
    return json
}

; ---- the tour of maps ------------------------------------------------------------------------------------------------
; lib\SandboxTour.ahk with the pieces of the host. The steps use the captures above, with SandboxTour as their owner and without the
; movement of the open strategy: the images and the zones of a tour are the ones of "nomove".

SLE_LoadOcr() {
    try {
        side := OCR.MaxImageDimension    ; alone in its line it would be a call
        return ""
    } catch as err {
        return err.Message
    }
}

; { code, reason } of what keeps the tour from running on this computer, or 0.
SLE_TourProblem() {
    global SLEOcrError
    contract := SLE_CameraContract()
    if !contract.ok
        return { ok: false, code: "contract_unverified", reason: "The macro's camera could not be verified, so the maps cannot be captured: " contract.reason }
    missing := SLEOcrError
    if (missing = "") {
        try OCR.LoadLanguage("en-US")
        catch as err
            missing := err.Message
    }
    if (missing != "")
        return { ok: false, code: "ocr_unavailable", reason: "The tour reads the names of the maps with the text recognition of Windows in English, which is not available: "
            . missing " Add English (United States) with its text recognition in the language settings of Windows and open Strategy Lab again." }
    return 0
}

SLE_TourJson(action, result, extra := "") {
    return '{"ok":' (result.ok ? "true" : "false") ',"action":' SLE_JsonQuote(result.ok ? action : "error")
        . ',"code":' SLE_JsonQuote(result.code) ',"reason":' SLE_JsonQuote(result.reason) extra "}"
}

SLE_JsonFlag(value) => value ? "true" : "false"

SLE_TourKeysJson() {
    keys := []
    for name in SandboxTourStopKeys()
        keys.Push(SLE_JsonQuote(name))
    return "[" SLE_Join(keys) "]"
}

; The movements that the strategies use on each map: { map key: Map(move key -> { direction, duration, strats }) }. The ones of the
; macro (Resources\Strats) and the open one, which may be from another folder and have changes that were not saved. Only the
; settings are read, as the macro reads them; a file that cannot be read is left out and does not stop the list.
SLE_TourMoves(openText, openPath) {
    found := Map()
    openPath := Trim(String(openPath))
    root := SLE_FindMacroRoot()
    if (root != "" && DirExist(root "\Resources\Strats")) {
        try {
            loop files, root "\Resources\Strats\*.strat", "F" {
                if (A_LoopFileFullPath = openPath || A_LoopFileSize > 2000000)
                    continue
                try {
                    text := MacroCameraReadStratText(A_LoopFileFullPath)
                    SLE_TourAddMove(found, MacroCameraIniRead(text, "Settings", "map", ""), MacroCameraMoveFromText(text), RegExReplace(A_LoopFileName, "i)\.strat$"))
                }
            }
        }
    }
    openText := String(openText)
    if (Trim(openText) != "") {
        try {
            SplitPath(openPath, , , , &base)
            ; the map as the Lab reads it, the movement as the macro reads the file (with its BOM)
            SLE_TourAddMove(found, MacroCameraIniRead(openText, "Settings", "map", ""), MacroCameraMoveFromText(MacroCameraWithBomOf(openPath, openText)), base != "" ? base : "open strategy")
        }
    }
    return found
}

; The movement that counts on that map (Simplicity: none), unless the camera would refuse it: that one is not offered.
SLE_TourAddMove(found, mapName, move, strat) {
    mapName := SLE_ResolveMapName(mapName)
    if (mapName = "")
        return
    move := MacroCameraEffectiveMove(mapName, move, SLE_SpecialMaps())
    problem := MacroCameraInputProblem(move, 1920, 1080)
    if (IsObject(problem) && (problem.reason = "move_refused" || problem.reason = "move_too_long"))
        return
    key := SLE_SafeKey(mapName)
    if !found.Has(key)
        found[key] := Map()
    if !found[key].Has(move.moveKey)
        found[key][move.moveKey] := { direction: move.enabled ? move.direction : "", duration: move.enabled ? move.duration : 0, strats: [] }
    for name in found[key][move.moveKey].strats {
        if (name = strat)
            return
    }
    found[key][move.moveKey].strats.Push(strat)
}

; What a map has to be captured with: "nomove" always (a new strategy starts without walking), then one element for each movement
; that its strategies use. [{ moveKey, direction, duration, strats }]
SLE_TourElements(found, mapName, blocked) {
    key := SLE_SafeKey(mapName)
    none := { moveKey: "nomove", direction: "", duration: 0, strats: [] }
    if (blocked || !found.Has(key) || !found[key].Count)
        return [none]
    moves := found[key]
    list := [moves.Has("nomove") ? { moveKey: "nomove", direction: "", duration: 0, strats: moves["nomove"].strats } : none]
    keys := ""
    for moveKey in moves {
        if (moveKey != "nomove")
            keys .= moveKey "`n"
    }
    for moveKey in StrSplit(Sort(RTrim(keys, "`n")), "`n") {
        if (moveKey != "")
            list.Push({ moveKey: moveKey, direction: moves[moveKey].direction, duration: moves[moveKey].duration, strats: moves[moveKey].strats })
    }
    return list
}

; ahk.SandboxTourList(openText, openPath): the maps of the catalog, one element for each movement that the strategies use on it, and
; what each one has. openText / openPath: the strategy that is open in the editor. Only metadata is read, no image and no zone.
; canStart = false says with code and reason why a tour could not begin; the list is good all the same. The keys that stop a tour
; go here too: once it begins, Roblox covers the window.
SLE_SandboxTourList(WebView := 0, openText := "", openPath := "", *) {
    contractId := SLE_CameraContract().id
    specials := SLE_SpecialMaps()
    cameraDir := SLE_MapCameraDir()
    zonesDir := SLE_ZonesDir()
    found := SLE_TourMoves(openText, openPath)
    items := []
    for entry in SLE_MapCatalog().list {
        ; "Sandbox" (category Calibration) is the mode itself, not a map in the list of the game
        if (entry.category = "Calibration")
            continue
        ; "Legacy " and "Classic " maps are gone from the list of the game: a tour would only find them "Not listed"
        if (InStr(entry.name, "Legacy ") = 1 || InStr(entry.name, "Classic ") = 1)
            continue
        policy := MacroCameraMapPolicy(entry.name, specials)
        for element in SLE_TourElements(found, entry.name, policy.blocked) {
            want := { contractId: contractId, moveKey: element.moveKey, zoom: policy.zoomInSteps }
            image := CameraLibraryFindImage(cameraDir, entry.name, element.moveKey, want)
            ; zones made at another size do not fit the image
            if (image.state = "current") {
                want.clientW := image.meta.clientW
                want.clientH := image.meta.clientH
            }
            strats := []
            for name in element.strats
                strats.Push(SLE_JsonQuote(name))
            ; the seconds of walking: the movement, or the route that the macro walks on Simplicity
            walk := policy.walk.Length ? MacroCameraWalkSeconds(policy.walk) : element.duration / 1000
            ; pass: community maps are in the list, but without the Sandbox Plus+ gamepass a click on them does nothing
            items.Push('{"name":' SLE_JsonQuote(entry.name) ',"category":' SLE_JsonQuote(entry.category) ',"difficulty":' SLE_JsonQuote(entry.difficulty)
                . ',"moveKey":' SLE_JsonQuote(element.moveKey) ',"direction":' SLE_JsonQuote(element.direction) ',"duration":' element.duration
                . ',"walkSeconds":' Round(walk, 3) ',"strats":[' SLE_Join(strats) ']'
                . ',"image":' SLE_JsonFlag(image.state = "current")
                . ',"ground":' SLE_JsonFlag(SLE_HasZones(zonesDir, entry.name, element.moveKey, "ground", want))
                . ',"cliff":' SLE_JsonFlag(SLE_HasZones(zonesDir, entry.name, element.moveKey, "cliff", want))
                . ',"blocked":' SLE_JsonFlag(policy.blocked) ',"pass":' SLE_JsonFlag(entry.category = "Community") ',"reason":' SLE_JsonQuote(policy.reason) "}")
        }
    }
    problem := SLE_TourProblem()
    answer := { ok: true, code: IsObject(problem) ? problem.code : "", reason: IsObject(problem) ? problem.reason : "" }
    return SLE_TourJson("list", answer, ',"canStart":' SLE_JsonFlag(!IsObject(problem)) ',"stopKeys":' SLE_TourKeysJson() ',"maps":[' SLE_Join(items) "]")
}

; Is there a zone of this camera and movement? What BuildZonesLoad looks at before it reads the text, which can be big.
SLE_HasZones(dir, mapName, moveKey, plane, want) {
    if !FileExist(BuildZonesPath(dir, mapName, moveKey, plane))
        return false
    meta := MacroCameraMetaRead(BuildZonesMetaPath(dir, mapName, moveKey, plane))
    return MacroCameraClassify(meta, want).state = "current" && (!want.HasOwnProp("clientW") || meta.clientW = want.clientW)
}

; ahk.SandboxTourBegin(): from here until the end nobody else uses Roblox, and Esc or F2 stop the tour.
SLE_SandboxTourBegin(WebView := 0, *) {
    global SLECapturing
    if !SLE_GetRobloxHwnd()
        return SLE_CameraErrorJson("no_roblox", "Roblox was not found. Join a Sandbox match first.")
    problem := SLE_TourProblem()
    if IsObject(problem)
        return SLE_TourJson("begin", problem)
    if ((json := SLE_TakeRoblox()) != "")
        return json
    try {
        return SLE_TourJson("begin", SandboxTourBegin(SLE_TourPrepare, SLE_TourOver, SLE_TourReady), ',"stopKeys":' SLE_TourKeysJson())
    } finally {
        ; the tour is what keeps the others away from now on
        SLECapturing := false
    }
}

SLE_TourPrepare() {
    global SLECaptureInterrupted
    SLECaptureInterrupted := false
    SLE_CameraThreadInit()
}

SLE_TourOver(quiet) {
    if !quiet
        SLE_ShowWindow()
}

; ahk.SandboxTourGoTo(mapName): loads the map and waits until its character is ready.
SLE_SandboxTourGoTo(WebView := 0, mapName := "", *) {
    mapName := SLE_ResolveMapName(mapName)
    result := SandboxTourGoTo(mapName, SLE_RespawnedCamera)
    field(name, fallback) => result.HasOwnProp(name) ? result.%name% : fallback
    seen := []
    for name in field("seen", [])
        seen.Push(SLE_JsonQuote(name))
    return SLE_TourJson("goto", result, ',"map":' SLE_JsonQuote(field("map", mapName)) ',"loaded":' SLE_JsonFlag(field("loaded", false))
        . ',"panelClosed":' SLE_JsonFlag(field("panelClosed", true)) ',"seen":[' SLE_Join(seen) '],"elapsedMs":' field("elapsedMs", 0))
}

; ahk.SandboxTourCapture(mapName, moveKey): the answer of CaptureRoblox, for the map that was just loaded, with that movement.
SLE_SandboxTourCapture(WebView := 0, mapName := "", moveKey := "nomove", *) {
    mapName := SLE_ResolveMapName(mapName)
    tour := SLE_TourMove(mapName, moveKey)
    if !tour.ok
        return SLE_TourJson("capture", tour)
    return SLE_TourCaptureJson("capture", SandboxTourCapture(mapName, tour.key, SLE_TourCaptureMap.Bind(tour.move)))
}

SLE_TourCaptureMap(move, mapName) => SLE_TourAnswer(SLE_CaptureRoblox(SandboxTour, mapName, move, true))

; ahk.SandboxTourZones(mapName, moveKey, slot, plane): the answer of CaptureBuildZones, with the tower of that slot in hand.
SLE_SandboxTourZones(WebView := 0, mapName := "", moveKey := "nomove", slot := 0, plane := "ground", *) {
    mapName := SLE_ResolveMapName(mapName)
    tour := SLE_TourMove(mapName, moveKey)
    if !tour.ok
        return SLE_TourJson("zones", tour)
    return SLE_TourCaptureJson("zones", SandboxTourZones(mapName, tour.key, Trim(String(slot)), StrLower(Trim(String(plane)))
        , SLE_ReadMacroRuntimeSettings().cancelKey, SLE_TourCaptureZones.Bind(tour.move)))
}

SLE_TourCaptureZones(move, mapName, plane) => SLE_TourAnswer(SLE_CaptureBuildZones(SandboxTour, mapName, move, true, plane))

; ahk.SandboxTourProbe(mapName, moveKey, slot, width, height, pointsText): one step of the tour that asks the game, point by point,
; where the tower of that slot can be placed. width and height are the client that the points were made for; pointsText is
; "x,y;x,y,1;..." (SandboxTourPoints). The answer has "states" (one character per point) when it went well. A size or a text that
; is not right is bad_points, and nothing is sent to the game.
SLE_SandboxTourProbe(WebView := 0, mapName := "", moveKey := "nomove", slot := 0, width := 0, height := 0, pointsText := "", *) {
    mapName := SLE_ResolveMapName(mapName)
    tour := SLE_TourMove(mapName, moveKey)
    if !tour.ok
        return SLE_TourJson("probe", tour)
    ; a whole number that came as a Float (1920.0) is the same number
    width := RegExReplace(Trim(String(width)), "\.0+$")
    height := RegExReplace(Trim(String(height)), "\.0+$")
    points := SandboxTourPoints(pointsText)
    if (!IsObject(points) || !RegExMatch(width, "^[1-9]\d{0,4}$") || !RegExMatch(height, "^[1-9]\d{0,4}$"))
        return SLE_TourJson("probe", { ok: false, code: "bad_points", reason: "The points must be 1 to 400 pairs 'x,y' or 'x,y,1' separated by ';', for a client of whole numbers of pixels." })
    result := SandboxTourProbe(mapName, tour.key, Trim(String(slot)), SLE_ReadMacroRuntimeSettings().cancelKey, points, [Integer(width), Integer(height)])
    return SLE_TourJson("probe", result, result.ok ? ',"states":' SLE_JsonQuote(result.states) : "")
}

; The one place that turns the movement a step asks for into the one of the camera: the key of the list ("nomove", or a direction
; and a time in ms: S1000) is checked as the camera would, and becomes the move that counts on that map (Simplicity: none).
; { ok, key, move }, or { ok: false, code: "bad_move", reason }. The captures take the move itself, not a text: the strategy that
; is open must not add its BOM or its movement to it.
SLE_TourMove(mapName, moveKey) {
    text := Trim(String(moveKey))
    if (text = "" || text = "nomove")
        move := MacroCameraParseMove("false", "W", 750)
    else if RegExMatch(text, "i)^([WASD])(\d{1,7})$", &part)
        move := MacroCameraParseMove("true", part[1], part[2])
    else
        return { ok: false, code: "bad_move", reason: "The movement '" text "' is not 'nomove' nor a direction (W, A, S or D) and a time in ms." }
    problem := MacroCameraInputProblem(move, 1920, 1080)
    if (IsObject(problem) && (problem.reason = "move_refused" || problem.reason = "move_too_long"))
        return { ok: false, code: "bad_move", reason: problem.message }
    move := MacroCameraEffectiveMove(mapName, move, SLE_SpecialMaps())
    return { ok: true, code: "", reason: "", key: move.moveKey, move: move }
}

; The JSON of a capture with what its head says (CameraLibraryResultJson).
SLE_TourAnswer(json) {
    RegExMatch(json, '^\{"ok":(true|false),"action":"\w*","code":"(\w*)"', &head)
    return { ok: head[1] = "true", code: head[2], json: json }
}

SLE_TourCaptureJson(action, result) {
    return result.HasOwnProp("json") ? result.json : SLE_TourJson(action, result)
}

; ahk.SandboxTourStop(): what the keys do.
SLE_SandboxTourStop(WebView := 0, *) {
    return SLE_TourJson("stop", SandboxTourStop())
}

; ahk.SandboxTourEnd(): always, however the tour went. Lets go of everything and brings the Lab back to the front.
SLE_SandboxTourEnd(WebView := 0, *) {
    return SLE_TourJson("end", SandboxTourEnd())
}

SLE_CalibrationRoot() {
    dir := A_AppData "\Ultimate_Macro\StrategyEditor\CalibrationRuns"
    if !DirExist(dir)
        DirCreate(dir)
    return dir
}

SLE_CalibrationSession(reset := false) {
    global SLECalibrationSessionDir
    if (reset || SLECalibrationSessionDir = "") {
        stamp := FormatTime(, "yyyyMMdd-HHmmss")
        dir := SLE_CalibrationRoot() "\" stamp
        suffix := 1
        while DirExist(dir) {
            dir := SLE_CalibrationRoot() "\" stamp "-" suffix
            suffix += 1
        }
        DirCreate(dir)
        SLECalibrationSessionDir := dir
    }
    return SLECalibrationSessionDir
}

SLE_CaptureClientLossless(hwnd, target) {
    WinGetClientPos(&x, &y, &w, &h, "ahk_id " hwnd)
    if (w < 100 || h < 100)
        throw Error("Roblox client rectangle is not usable.")
    SLE_RunCaptureHelper(x, y, w, h, target, false)
    return { x: x, y: y, w: w, h: h }
}

; capture_roblox.ps1 with a deadline (SLECaptureTimeoutMs): on timeout the helper and its children are killed and
; the error says so, so the editor never stays "busy" behind a stuck PowerShell. Exit code 3: Roblox was not in front.
SLE_RunCaptureHelper(x, y, w, h, target, nonInteractive) {
    global SLECaptureTimeoutMs
    helper := A_ScriptDir "\capture_roblox.ps1"
    cmd := "powershell.exe -NoLogo -NoProfile " (nonInteractive ? "-NonInteractive -WindowStyle Hidden " : "")
        . '-ExecutionPolicy Bypass -File "' helper '" -X ' x " -Y " y " -Width " w " -Height " h ' -Target "' target '"'
    run := SLE_RunBounded(cmd, A_ScriptDir, SLECaptureTimeoutMs)
    if run.timedOut
        throw Error("The Roblox capture did not finish within " Round(SLECaptureTimeoutMs / 1000) " seconds and was stopped." SLE_LeftRunningNote(run))
    if (run.code = 3)
        throw SLE_RobloxNotActive()
    if (!run.ok || !FileExist(target) || FileGetSize(target) < 1000)
        throw Error("Lossless Roblox client capture failed.")
    ; the helper takes a second or two: a tour that was stopped meanwhile saves nothing
    if SandboxTour.Strict
        SandboxTourCheck()
}

SLE_CalibrationPayloadJson(path, stage, sessionPath, mapName, info, contract) {
    SplitPath(path, &name, , &ext)
    return "{"
    . '"name":' SLE_JsonQuote(name) ','
        . '"mapName":' SLE_JsonQuote(mapName) ','
        . '"source":' SLE_JsonQuote("sandbox-calibration-" stage) ','
        . '"format":' SLE_JsonQuote(StrLower(ext)) ','
        . '"lossless":true,'
        . '"calibrationStage":' SLE_JsonQuote(stage) ','
        . '"sessionPath":' SLE_JsonQuote(sessionPath) ','
        . '"clientX":' info.x ','
        . '"clientY":' info.y ','
        . '"clientWidth":' info.w ','
        . '"clientHeight":' info.h ','
        . '"macroVersion":' SLE_JsonQuote(contract.version) ','
        . '"cameraContract":' SLE_JsonQuote(contract.id) ','
        . '"path":' SLE_JsonQuote(path) ','
        . '"dataUrl":' SLE_JsonQuote(SLE_ImageDataUrl(path))
        . "}"
}

; Calibration capture (baseline or manual). Same structured answer as the capture: the camera is aligned once per
; session, so the manual capture after the baseline reuses it and sends nothing.
SLE_CalibrationCapture(WebView, stage := "baseline", mapName := "Sandbox", silent := false, moveText := "", freshConfirmed := false, reuseConfirmed := false, *) {
    stage := StrLower(Trim(String(stage)))
    if !(stage = "baseline" || stage = "manual")
        stage := "manual"
    ; The name of the catalog from the start: the camera decides its zoom by it, and the image and the session carry it.
    mapName := SLE_ResolveMapName(Trim(String(mapName)))
    if (mapName = "")
        mapName := "Sandbox"

    silent := SLE_TruthyArg(silent)

    hwnd := SLE_GetRobloxHwnd()
    if !hwnd {
        if !silent
            SLE_Notify("Roblox was not found. Enter Sandbox first, then run the calibration capture.", "warn")
        return SLE_CameraErrorJson("no_roblox", "Roblox was not found. Enter Sandbox first.")
    }
    if ((json := SLE_TakeRoblox()) != "")
        return json

    temp := ""
    try {
        SLE_RestoreRoblox(hwnd)
        move := SLE_CameraMove(moveText, mapName)
        result := SLE_CameraRun(hwnd, mapName, move, SLE_TruthyArg(freshConfirmed), SLE_TruthyArg(reuseConfirmed))
        if (result.action = "reuse" || result.action = "run_full") {
            SLE_BringRobloxForward()
            SLE_KeepChatClosed(hwnd)
            ; The session starts once there is a picture: a capture that fails leaves the one in use as it was.
            temp := SLE_CalibrationRoot() "\capture-" A_TickCount ".png"
            info := SLE_CaptureClientLossless(hwnd, temp)
            session := SLE_CalibrationSession(stage = "baseline")
            target := session "\" stage ".png"
            FileMove(temp, target, 1)
            contract := SLE_CameraContract()
            fields := SLE_CameraMetaFields(hwnd, mapName, move, info)

            meta := session "\session.ini"
            IniWrite(mapName, meta, "Calibration", "Map")
            IniWrite(stage, meta, "Calibration", "LastStage")
            IniWrite(FormatTime(, "yyyy-MM-dd HH:mm:ss"), meta, "Calibration", "CapturedAt")
            IniWrite(info.w, meta, "Calibration", "Width")
            IniWrite(info.h, meta, "Calibration", "Height")
            IniWrite("Ultimate Macro verified client-coordinate AlignCamera contract", meta, "Calibration", "Camera")
            IniWrite(contract.version, meta, "Calibration", "MacroVersion")
            IniWrite(contract.mainPath, meta, "Calibration", "MacroMain")
            IniWrite("Client", meta, "Calibration", "CoordinateSpace")
            MacroCameraMetaWrite(meta, fields)

            if (stage = "baseline") {
                try CameraLibraryPlaceImage(SLE_MapCameraDir(), target, mapName, move.moveKey, "png"
                    , SLE_CameraWant(mapName, move.moveKey), "calibration-baseline", fields)
                catch as err
                    SLE_Notify("The calibration capture is good, but it could not be saved as the image of the map: " err.Message, "warn")
            }
            json := CameraLibraryResultJson(result, ',"image":' SLE_CalibrationPayloadJson(target, stage, session, mapName, info, contract))
        } else {
            json := CameraLibraryResultJson(result)
        }
    } catch as err {
        json := SLE_CaptureFailureJson(err, "Calibration capture failed: ")
        if !silent
            SLE_Notify("Calibration capture failed: " err.Message)
    } finally {
        if (temp != "")
            SLE_DropTemp(temp)
        SLE_LeaveRoblox()
    }
    return json
}

SLE_OpenCalibrationFolder(WebView := 0, *) {
    dir := SLE_CalibrationSession(false)
    try Run('explorer.exe "' dir '"')
    return dir
}

SLE_SaveCalibrationStrat(WebView, text := "", *) {
    try {
        text := String(text)
        try {
            SLE_ValidateStrategyText(text)
        } catch as err {
            return SLE_SaveFailureJson(err, "invalid")
        }
        suggestedDir := SLE_CalibrationSession(false)
        suggested := suggestedDir "\StrategyLab_Sandbox_Replay.strat"
        path := SLE_SelectFile("S16", suggested, "Save Sandbox calibration replay", "Strategy (*.strat)")
        if (path = "")
            return SLE_SaveCancelledJson()
        if !RegExMatch(path, "i)\.strat$")
            path .= ".strat"
        return SLE_SaveResultJson(SLE_SafeWriteFile(path, SLE_StrategyEncode(text, "UTF-8-RAW")))
    } catch as err {
        return SLE_SaveFailureJson(err)
    }
}

; The replay of the open strategy. The macro reads the initial movement with IniRead, and the BOM of a UTF-8 file hides a
; [Settings] on the first line from it: the runner's copy starts like the real file, so both decide the same.
SLE_ReplayStrategySandbox(WebView, text := "", *) {
    global SLEDoc
    return SLE_ReplayCalibrationStrat(WebView, text, IsObject(SLEDoc) ? SLEDoc.Encoding : "")
}

; Starts the runner on a text. encoding "UTF-8" writes its copy with a BOM; the calibration text is the interface's own.
SLE_ReplayCalibrationStrat(WebView, text := "", encoding := "", *) {
    global SLELastReplayPath, SLEReplayRun, SLEReplayStarting, SLECapturing
    text := String(text)
    if (Trim(text) = "")
        return ""
    if SandboxTour.Active
        return SLE_ErrorJson("tour_running", SLE_TourRunningText())
    if SLECapturing
        return SLE_ErrorJson("capture_running", "A capture of Roblox is being made. Wait until it ends.")
    ; Ending the previous runner takes a while and serves messages: a second click comes in here meanwhile.
    if SLEReplayStarting
        return SLE_ErrorJson("replay_starting", "A replay is already being started. Wait for its window.")
    SLEReplayStarting := true
    try {
        ; Never two runners: the previous one is ended completely (graceful wait, then its whole tree is killed with its
        ; handle still open, its status file is closed, held inputs are released) BEFORE a new one is started.
        previous := SLEReplayRun
        if IsObject(previous) {
            retired := ReplayHost.Retire(previous)
            if !retired.gone {
                SLE_Notify("The previous replay runner could not be stopped, so no new replay was started. Close it and try again.")
                return ""
            }
            SLEReplayRun := 0
        }

        try {
            session := SLE_CalibrationSession(false)
            ; One launch = its own strat, status file and log: two launches never share a file.
            runId := SLE_NewReplayRunId(session)
            path := ReplayRun.StratPathFor(session, runId)
            ; the replay strat is a derived file: safe write, but no backup copy of the previous one.
            SLE_SafeWriteFile(path, SLE_StrategyEncode(text, encoding = "UTF-8" ? "UTF-8" : "UTF-8-RAW"), { backup: false })
        } catch as err {
            SLE_Notify("Could not write the Sandbox replay strategy: " err.Message)
            return ""
        }
        SLELastReplayPath := path

        ; One status file per launch: nothing the runner or an older run wrote before can be read as this run's result.
        statusPath := ReplayRun.StatusPathFor(path, runId)
        try {
            IniWrite(runId, statusPath, "Replay", "RunId")
            IniWrite("launching", statusPath, "Replay", "State")
        } catch as err {
            SLE_Notify("Could not create the replay status file: " err.Message)
            return ""
        }

        runner := A_ScriptDir "\calibration\sandbox_replay.ahk"
        cmd := '"' A_AhkPath '" "' runner '" "' path '" --run ' runId
        ; No other thread between creating the process and putting it on record: an exit that got in there would not know it.
        crit := Critical("On")
        failure := ""
        try {
            try {
                proc := SLE_SpawnProcess(cmd, A_ScriptDir, false)
            } catch as err {
                failure := err.Message
            }
            if (failure = "")
                SLEReplayRun := ReplayHost.NewRun(runId, proc, statusPath, path)
        } finally {
            Critical(crit)
        }
        if (failure != "") {
            ReplayRun.WriteTerminal(statusPath, runId, "failed", "launch_failed", "The runner could not be started: " failure)
            SLE_Notify("Could not start the Sandbox replay runner: " failure)
            return ""
        }
        SetTimer(SLE_WatchReplay, 1000)
        ReplayRun.Prune(session, 10, statusPath)
        return "{" . '"ok":true,"runId":' SLE_JsonQuote(runId) . ',"path":' SLE_JsonQuote(path) "}"
    } finally {
        SLEReplayStarting := false
    }
}

; true while a replay is being started or its runner is alive (its last message window counts: it is in front of Roblox).
SLE_ReplayIsLive() {
    global SLEReplayRun, SLEReplayStarting
    return SLEReplayStarting || (IsObject(SLEReplayRun) && SLE_ProcAlive(SLEReplayRun.handle))
}

; Every second while there is a runner, whether the interface asks or not: the time limits and the release of what a dead
; runner left down cannot depend on a page that polls.
SLE_WatchReplay() {
    global SLEReplayRun
    if (!IsObject(SLEReplayRun) || !SLEReplayRun.handle) {
        SetTimer(, 0)
        return
    }
    try SLE_PollReplay(SLEReplayRun)
}

; One look at a time. The look that finds the runner dead closes its file and then releases its inputs; another one in
; between would find the file closed and release nothing.
SLE_PollReplay(run) {
    static busy := false
    if busy
        return ReplayRun.ReadStatus(run.statusPath)
    busy := true
    try {
        return ReplayHost.Poll(run)
    } finally {
        busy := false
    }
}

SLE_NewReplayRunId(dir) {
    loop 50 {
        id := FormatTime(, "yyyyMMdd-HHmmss") "-" Format("{:04X}", Random(0, 65535))
        if !FileExist(ReplayRun.StatusPathFor(dir "\x.strat", id))
            return id
    }
    return FormatTime(, "yyyyMMdd-HHmmss") "-" A_TickCount
}

; What the UI polls. The state comes from this run's own file; the runner process (by handle) decides "crashed".
SLE_GetReplayStatus(WebView := 0, *) {
    global SLEReplayRun
    run := SLEReplayRun
    if !IsObject(run)
        return ""

    ; The runner process (by handle) decides "crashed"; the handle stays open until the process has really ended, and a
    ; runner stuck in "launching" or with an unanswered confirmation is cancelled by ReplayHost.Poll.
    info := SLE_PollReplay(run)
    state := info.state
    if (state = "")
        state := "launching"

    failed := []
    steps := []
    for item in info.steps {
        steps.Push("{" . '"id":' SLE_JsonQuote(item.id) . ',"status":' SLE_JsonQuote(item.status) "}")
        if (item.status = "failed")
            failed.Push(SLE_JsonQuote(item.id))
    }
    actions := []
    for item in info.actions {
        actions.Push("{" . '"lineNo":' item.lineNo
            . ',"command":' SLE_JsonQuote(item.command)
            . ',"status":' SLE_JsonQuote(item.status)
            . ',"reason":' SLE_JsonQuote(item.reason) "}")
    }
    skipped := []
    for item in info.skipped {
        skipped.Push("{" . '"lineNo":' item.lineNo
            . ',"text":' SLE_JsonQuote(item.text)
            . ',"class":' SLE_JsonQuote(item.class)
            . ',"reason":' SLE_JsonQuote(item.reason) "}")
    }
    runId := info.runId != "" ? info.runId : run.runId
    return "{" . '"runId":' SLE_JsonQuote(runId) . ',"state":' SLE_JsonQuote(state)
        . ',"reason":' SLE_JsonQuote(info.reason) . ',"message":' SLE_JsonQuote(info.message)
        . "," . '"total":' info.total . "," . '"failed":[' SLE_Join(failed, ",") "]"
        . ',"steps":[' SLE_Join(steps, ",") "]," . '"actions":[' SLE_Join(actions, ",") "]"
        . ',"skipped":[' SLE_Join(skipped, ",") "]}"
}

SLE_SiblingPath(path, fileName) {
    SplitPath(path, , &dir)
    return dir "\" fileName
}

SLE_GetPortrait(WebView, towerName := "", *) {
    towerName := Trim(String(towerName))
    if (towerName = "" || !IsObject(SLE_TowerCatalogEntry(towerName)))
        return ""

    path := SLE_PortraitPath(towerName)
    if (path = "") {
        try SLE_SyncPortraits(towerName, false)
        path := SLE_PortraitPath(towerName)
    }
    if (path = "")
        return ""
    ; The data URL is encoded from the file: it is remembered for the same path, size and time of modification.
    stamp := SLE_FileStamp(path)
    memoKey := stamp = "" ? "" : path "|" stamp
    if (memoKey != "" && SLEMemoPortraits.Has(memoKey))
        return SLEMemoPortraits[memoKey]
    try {
        url := SLE_ImageDataUrl(path)
    } catch {
        return ""
    }
    ; an image that could not be read comes back empty: not remembered
    if (memoKey != "" && url != "")
        SLE_MemoPut(SLEMemoPortraits, memoKey, url, 128)
    return url
}

SLE_RefreshPortrait(WebView, towerName := "", *) {
    towerName := Trim(String(towerName))
    if (towerName = "" || !IsObject(SLE_TowerCatalogEntry(towerName)))
        return ""

    old := SLE_PortraitPath(towerName)
    backup := ""
    if (old != "") {
        backup := old ".strategy-lab-refresh-backup"
        try {
            if FileExist(backup)
                FileDelete(backup)
            FileMove(old, backup, true)
        }
    }

    ok := false
    try ok := SLE_SyncPortraits(towerName, true)
    SLEMemoPortraits.Clear()    ; the file was replaced by a download: do not trust size and second alone

    fresh := SLE_PortraitPath(towerName)
    if (fresh != "") {
        if (backup != "" && FileExist(backup))
            try FileDelete(backup)
        try return SLE_ImageDataUrl(fresh)
        catch
            return ""
    }

    if (backup != "" && FileExist(backup)) {
        SplitPath(old, , , &ext)
        try FileMove(backup, old, true)
        try return SLE_ImageDataUrl(old)
    }
    return ""
}

SLE_GetPortraitStatus(WebView := 0, *) {
    global SLEDoc
    if !IsObject(SLEDoc) || SLEDoc.RequiredTowers.Length = 0
        return '{"total":0,"available":0,"missing":[]}'

    seen := Map()
    missing := []
    total := 0
    available := 0

    for tower in SLEDoc.RequiredTowers {
        name := Trim(String(tower))
        if (name = "")
            continue
        key := SLE_SafeKey(SLE_CanonicalTowerName(name))
        if (key = "" || seen.Has(key))
            continue
        seen[key] := true
        total += 1
        if (SLE_PortraitPath(name) != "")
            available += 1
        else
            missing.Push(name)
    }

    missingJson := []
    for name in missing
        missingJson.Push(SLE_JsonQuote(name))

    return "{"
    . '"total":' total ","
        . '"available":' available ","
        . '"missing":[' SLE_Join(missingJson, ",") "]"
        . "}"
}

SLE_SyncLoadoutPortraits(WebView, *) {
    global SLEDoc
    if !IsObject(SLEDoc) || SLEDoc.RequiredTowers.Length = 0
        return SLE_GetPortraitStatus()

    names := []
    for tower in SLEDoc.RequiredTowers {
        name := Trim(String(tower))
        if (name != "")
            names.Push(name)
    }
    joined := SLE_Join(names, "|")
    try SLE_SyncPortraits(joined, false)
    return SLE_GetPortraitStatus()
}

SLE_PortraitPath(towerName) {
    root := A_AppData "\Ultimate_Macro\StrategyEditor\TowerLibrary"
    if !DirExist(root)
        DirCreate(root)
    key := SLE_SafeKey(SLE_CanonicalTowerName(towerName))
    ; The key is only [a-z0-9-], so it cannot leave the folder; an empty one would name the file ".png".
    if (key = "")
        return ""
    for ext in ["png","jpg", "jpeg", "bmp", "webp"] {
        path := root "\" key "." ext
        if FileExist(path)
            return path
    }
    return ""
}

SLE_SyncPortraits(towerNames, force := false) {
    root := A_AppData "\Ultimate_Macro\StrategyEditor\TowerLibrary"
    if !DirExist(root)
        DirCreate(root)
    helper := A_ScriptDir "\sync_portraits.ps1"
    catalog := A_ScriptDir "\data\towers.ini"
    ; Only the title of a catalog tower leaves this machine: the name in a .strat is the file's text, not ours.
    canonical := []
    for tower in StrSplit(String(towerNames), "|") {
        entry := SLE_TowerCatalogEntry(tower)
        if IsObject(entry) && entry.display != ""
            canonical.Push(entry.display)
    }
    if (canonical.Length = 0)
        return false
    cleanNames := StrReplace(SLE_Join(canonical, "|"), '"', "")
    cleanRoot := StrReplace(root, '"', "")
    cleanCatalog := StrReplace(catalog, '"', "")
    cmd := 'powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "' helper
        . '" -CatalogPath "' cleanCatalog '" -TowerDir "' cleanRoot
        . '" -TowerNames "' cleanNames '" -Force ' (force ? "1" : "0")
    ; sync_portraits.ps1 gives every web request 20-35 s (curl fallback up to 45 s) and handles the towers one by one,
    ; saving each portrait as soon as it is ready. 45 s of start-up plus 60 s per tower, never more than 5 minutes: a
    ; healthy download finishes well inside it, a stuck network call is stopped and what was saved stays.
    budgetMs := Min(300000, 45000 + 60000 * Max(1, canonical.Length))
    run := SLE_RunBounded(cmd, A_ScriptDir, budgetMs)
    ; every download goes through here (the loadout, one tower, a refresh): the files it wrote or replaced are not the ones remembered
    SLEMemoPortraits.Clear()
    if run.timedOut {
        static lastNotice := 0
        if (A_TickCount - lastNotice > 60000) {
            lastNotice := A_TickCount
            SLE_Notify("Tower portrait download timed out after " Round(budgetMs / 1000) " seconds and was stopped. Check the connection and try again." SLE_LeftRunningNote(run), "warn")
        }
        return false
    }
    return run.ok
}

SLE_SaveResultJson(result) {
    ; verified=false: the file WAS replaced but could not be read back to check it (a success with a warning).
    verified := (result.HasProp("verified") && !result.verified) ? "false" : "true"
    reason := result.HasProp("unverifiedReason") ? result.unverifiedReason : ""
    ; displaced: where the version that another program saved in that same moment was kept ("" = there was none).
    displaced := result.HasProp("displaced") ? result.displaced : ""
    ; journalError: the file is saved, but not the record that would repair an interrupted save.
    journalError := result.HasProp("journalError") ? result.journalError : ""
    return '{"ok":true,"path":' SLE_JsonQuote(result.path) ',"backup":' SLE_JsonQuote(result.backup)
        . ',"displaced":' SLE_JsonQuote(displaced) ',"journalError":' SLE_JsonQuote(journalError)
        . ',"verified":' verified ',"unverifiedReason":' SLE_JsonQuote(reason) "}"
}

SLE_SaveCancelledJson() {
    return '{"ok":false,"cancelled":true}'
}

SLE_SaveFailureJson(err, code := "") {
    if (code = "")
        code := (err is SLE_ChangedOnDiskError) ? "changed_on_disk" : "write_failed"
    return '{"ok":false,"code":' SLE_JsonQuote(code) ',"error":' SLE_JsonQuote(err.Message) "}"
}

; Validates and encodes the text for the open strategy (throws when the text is not a safe strategy or cannot be
; represented in the file's encoding).
SLE_PrepareStrategyBytes(text, encoding) {
    SLE_ValidateStrategyText(text)
    return SLE_StrategyEncode(text, encoding)
}

; What a save leaves in the open document, only if it is still the one that was saved. When its text was analysed again
; during the write (another object, the same id) that newer text stays; what is on disk is what was written.
SLE_RememberSaved(doc, text, bytes) {
    global SLEDoc
    if !SLE_DocIdMatches(SLEDoc, doc.DocId)
        return
    if (SLEDoc = doc)
        SLEDoc.Text := text
    SLEDoc.DiskBytes := bytes
    ; what is on disk now is exactly what this encoding produces
    SLEDoc.RoundTrip := true
    SLEDoc.RoundTripReason := ""
}

; The file dialog and the write serve messages, so another strategy may be opened meanwhile: from here to the end a save
; works with the document it was asked for (doc), never with whatever SLEDoc is by then. The same in OverwriteStrategy.
SLE_SaveCopy(WebView, text := "", docId := "", *) {
    global SLEDoc
    doc := SLEDoc
    try {
        if !IsObject(doc)
            return SLE_SaveFailureJson(Error("No strategy is open."), "invalid")
        if !SLE_DocIdMatches(doc, docId)
            return SLE_StaleDocumentJson()
        text := String(text)
        try {
            bytes := SLE_PrepareStrategyBytes(text, doc.Encoding)
        } catch as err {
            return SLE_SaveFailureJson(err, "invalid")
        }
        ; What the disk held when the copy was asked for: with an Overwrite while the dialog is open, this text is the older one.
        expected := doc.DiskBytes
        SplitPath(doc.Path, &name, &dir, &ext, &nameNoExt)
        suggested := dir "\" nameNoExt ".strategy-lab." (ext != "" ? ext : "strat")
        path := SLE_SelectFile("S16", suggested, "Save strategy copy", "Strategy (*.strat)")
        if (path = "")
            return SLE_SaveCancelledJson()
        if !RegExMatch(path, "i)\.strat$")
            path .= ".strat"

        ; A copy that lands on the file that is open gets the same changed-on-disk check as Overwrite.
        options := {}
        sameFile := SLE_SamePath(path, doc.Path)
        if (sameFile && expected is Buffer)
            options.expected := expected
        result := SLE_SafeWriteFile(path, bytes, options)
        if sameFile
            SLE_RememberSaved(doc, text, bytes)
        SLE_RecentNote(path)
        SLEMemoStrats.Clear()    ; two saves in one second of the same size cannot be told apart by their stamp
        return SLE_SaveResultJson(result)
    } catch as err {
        return SLE_SaveFailureJson(err)
    }
}

; force: the user confirmed replacing a version that changed on disk (the backup keeps that version).
SLE_OverwriteStrategy(WebView, text := "", force := false, docId := "", *) {
    global SLEDoc
    doc := SLEDoc
    try {
        if !IsObject(doc)
            return SLE_SaveFailureJson(Error("No strategy is open."), "invalid")
        if !SLE_DocIdMatches(doc, docId)
            return SLE_StaleDocumentJson()
        text := String(text)
        try {
            bytes := SLE_PrepareStrategyBytes(text, doc.Encoding)
        } catch as err {
            return SLE_SaveFailureJson(err, "invalid")
        }
        options := {}
        if (!SLE_TruthyArg(force) && doc.DiskBytes is Buffer)
            options.expected := doc.DiskBytes
        result := SLE_SafeWriteFile(doc.Path, bytes, options)
        SLEMemoStrats.Clear()
        SLE_RememberSaved(doc, text, bytes)
        return SLE_SaveResultJson(result)
    } catch as err {
        return SLE_SaveFailureJson(err)
    }
}

class SLEStratDocument {
    __New(path, text := "", encoding := "", diskBytes := "", docId := "", roundTrip := true, roundTripReason := "") {
        ; The normalized path: with a relative path or a ".." the same file is always recognised as the same.
        this.Path := SLE_FullPath(path)
        path := this.Path
        ; Identity of this document (new on every load, kept when the text is only re-analysed) and whether saving it
        ; gives back the bytes that were read.
        this.DocId := (docId != "") ? docId : SLE_NewDocId()
        this.RoundTrip := roundTrip ? true : false
        this.RoundTripReason := roundTripReason
        ; Exact bytes this document was read from (or last saved as); Overwrite compares the disk against them.
        this.DiskBytes := diskBytes
        if (text != "") {
            SLE_ValidateStrategyText(text)
            this.Text := text
            this.Encoding := (encoding != "") ? encoding : "UTF-8-RAW"
        } else {
            if !FileExist(path)
                throw Error("Strategy file does not exist.")
            loaded := SLE_LoadValidatedStrategy(path)
            this.Text := loaded.Text
            this.Encoding := loaded.Encoding
            this.DiskBytes := loaded.Raw
            this.RoundTrip := loaded.RoundTrip ? true : false
            this.RoundTripReason := loaded.RoundTripReason
        }
        this.Newline := InStr(this.Text, "`r`n") ? "`r`n" : "`n"
        this.Lines := StrSplit(StrReplace(this.Text, "`r"), "`n")
        this.Placements := []
        this.RequiredTowers := []
        this.Settings := Map()
        this.Meta := Map()
        this.MapName := ""
        this.StrategyLabMode := ""
        this.Parse()
    }

    ; The steps are the lines the macro loads and what it does with each one (lib\CommandCompat.ahk): only [Settings] closes
    ; them, the line of [Steps] is one, and a commented UpgradeTower runs.
    Parse() {
        section := ""
        for lineNo, line in this.Lines {
            if RegExMatch(Trim(line), "^\[([^\]]+)\]", &sectionMatch) {
                section := StrLower(Trim(sectionMatch[1]))
                continue
            }
            if (section != "settings" && section != "do not edit")
                continue
            if RegExMatch(line, "^\s*([^=]+?)\s*=\s*(.*)$", &kv) {
                key := StrLower(Trim(kv[1]))
                value := Trim(kv[2])
                if (section = "settings")
                    this.Settings[key] := value
                else
                    this.Meta[key] := value
            }
        }
        for item in CommandCompatClassifyText(this.Text) {
            if (item.command = "SpawnTower") {
                spawn := CommandCompatSpawn(item.step)
                ; One the macro ignores (a negative coordinate, an odd slot) is still shown: the user is told on its line.
                if (!IsObject(spawn) && RegExMatch(item.step, "i)^SpawnTower\(\s*(-?\d+)\s*,\s*(-?\d+)\s*,\s*([^,]+?)\s*,\s*([^)]+?)\s*\)$", &m))
                    spawn := { x: Integer(m[1]), y: Integer(m[2]), slot: Trim(m[3]), id: Trim(m[4]) }
                if IsObject(spawn)
                    this.Placements.Push({ lineNo: item.lineNo, x: spawn.x, y: spawn.y, slot: spawn.slot, towerId: spawn.id, upgrades: 0, path: 0 })
            } else if (item.command = "UpgradeTower" && IsObject(upgrade := CommandCompatUpgrade(item.step))) {
                index := this.Placements.Length
                while (index >= 1) {
                    if (this.Placements[index].towerId = upgrade.id) {
                        this.Placements[index].upgrades += Max(1, Min(20, upgrade.amount))
                        if (upgrade.path = 1 || upgrade.path = 2)
                            this.Placements[index].path := upgrade.path
                        break
                    }
                    index -= 1
                }
            }
        }
        towersText := this.Settings.Has("requiredtowers") ? this.Settings["requiredtowers"] : ""
        if (towersText != "") {
            for tower in StrSplit(towersText, ",") {
                tower := Trim(tower)
                if (tower != "")
                    this.RequiredTowers.Push(tower)
            }
        }
        this.MapName := this.Settings.Has("map") ? Trim(String(this.Settings["map"])) : ""
        this.StrategyLabMode := this.Settings.Has("strategylabmode") ? Trim(String(this.Settings["strategylabmode"])) :
            ""
        ; The macro's own reading of the size (a missing width or height is 1920 x 1090) and of the initial movement.
        size := MacroCameraNormalizeSize(this.Meta.Has("width") ? this.Meta["width"] : "", this.Meta.Has("height") ? this.Meta["height"] : "")
        this.HasExplicitDimensions := !size.defaultedWidth && !size.defaultedHeight
        this.StrategyWidth := size.width
        this.StrategyHeight := size.height
        this.CoordinateContract := this.HasExplicitDimensions ? "explicit-client" : "default-1920x1090"
        ; ... the one the strategy has. Which one counts depends on the map that is chosen in the list, not on this one (Simplicity
        ; never applies it): the interface asks the catalog (ignoresMove) and the host decides again with SLE_MoveKeyFor.
        this.Move := MacroCameraMoveFromText(MacroCameraWithBomOf(this.Path, this.Text))
    }

    TowerNameForSlot(slotText) {
        if !RegExMatch(String(slotText), "^\d+$")
            return ""
        slot := Integer(slotText)
        return (slot >= 1 && slot <= this.RequiredTowers.Length) ? this.RequiredTowers[slot] : ""
    }

    ToJson() {
        SplitPath(this.Path, &name)
        towers := []
        for tower in this.RequiredTowers
            towers.Push(SLE_JsonQuote(tower))

        ; The towers that can be placed, also the ones that are not on the map yet: the step editor draws them before the click.
        loadout := []
        for slot, tower in this.RequiredTowers
            loadout.Push('{"slot":' slot ',"towerName":' SLE_JsonQuote(tower) "," SLE_TowerFieldsJson(SLE_TowerInfo(tower))
                . ',"maxLevel":' SLE_TowerMaxLevel(tower) "}")

        geometry := SLE_GeometryConfig(this.MapName, this.Move.moveKey)
        placements := []
        for index, p in this.Placements {
            towerName := this.TowerNameForSlot(p.slot)
            towerInfo := SLE_TowerInfo(towerName)
            rangeSource := towerInfo.ranges
            if (p.path = 1 && towerInfo.rangeTop.Length)
                rangeSource := towerInfo.rangeTop
            else if (p.path = 2 && towerInfo.rangeBottom.Length)
                rangeSource := towerInfo.rangeBottom
            maxLevel := Max(0, rangeSource.Length - 1)
            level := Max(0, Min(maxLevel, p.upgrades))
            rangeStuds := rangeSource.Length ? rangeSource[level + 1] : 0
            placements.Push("{"
                . '"lineNo":' p.lineNo ','
                . '"x":' p.x ','
                . '"y":' p.y ','
                . '"slot":' (IsNumber(p.slot) ? Integer(p.slot) : 0) ','
                . '"towerId":' SLE_JsonQuote(p.towerId) ','
                . '"towerName":' SLE_JsonQuote(towerName) ','
                . SLE_TowerFieldsJson(towerInfo, rangeSource) ','
                . '"upgrades":' p.upgrades ','
                . '"upgradeLevel":' level ','
                . '"maxUpgradeLevel":' maxLevel ','
                . '"upgradePath":' p.path ','
                . '"rangeStuds":' rangeStuds
                . "}")
        }
        return "{"
        . '"path":' SLE_JsonQuote(this.Path) ','
            . '"name":' SLE_JsonQuote(name) ','
            . '"text":' SLE_JsonQuote(this.Text) ','
            . '"newline":' SLE_JsonQuote(this.Newline) ','
            . '"encoding":' SLE_JsonQuote(this.Encoding) ','
            . '"docId":' SLE_JsonQuote(this.DocId) ','
            . '"roundTrip":' (this.RoundTrip ? "true" : "false") ','
            . '"roundTripReason":' SLE_JsonQuote(this.RoundTripReason) ','
            . '"strategyWidth":' this.StrategyWidth ','
            . '"strategyHeight":' this.StrategyHeight ','
            . '"hasExplicitDimensions":' (this.HasExplicitDimensions ? "true" : "false") ','
            . '"coordinateContract":' SLE_JsonQuote(this.CoordinateContract) ','
            . '"moveEnabled":' (this.Move.enabled ? "true" : "false") ','
            . '"moveDirection":' SLE_JsonQuote(this.Move.direction) ','
            . '"moveDuration":' this.Move.duration ','
            . '"moveKey":' SLE_JsonQuote(this.Move.moveKey) ','
            . '"cameraPolicy":' SLE_CameraPolicyJson(this.MapName) ','
            . '"mapName":' SLE_JsonQuote(this.MapName) ','
            . '"mapCanonical":' SLE_JsonQuote(SLE_ResolveMapName(this.MapName)) ','
            . '"strategyLabMode":' SLE_JsonQuote(this.StrategyLabMode) ','
            . '"geometry":' SLE_GeometryJson(geometry) ','
            . '"requiredTowers":[' SLE_Join(towers, ",") '],'
            . '"loadout":[' SLE_Join(loadout, ",") '],'
            . '"placements":[' SLE_Join(placements, ",") ']'
            . "}"
    }
}

SLE_TowerCatalog() {
    global SLETowerCatalog
    if IsObject(SLETowerCatalog)
        return SLETowerCatalog

    result := Map()
    path := A_ScriptDir "\data\towers.ini"
    if !FileExist(path) {
        SLETowerCatalog := result
        return result
    }

    sections := IniRead(path)
    for section in StrSplit(StrReplace(sections, "`r"), "`n") {
        section := Trim(section)
        if (section = "")
            continue
        radiusText := IniRead(path, section, "placementFootprint", "1.5")
        radius := IsNumber(radiusText) ? Number(radiusText) : 1.5
        status := StrLower(Trim(IniRead(path, section, "footprintStatus", IniRead(path, section,
            "verificationStatus", "estimated"))))
        known := (status = "wiki-exact" || status = "wiki-labelled" || status = "verified-current" || status =
            "reviewed")
        placementType := StrLower(Trim(IniRead(path, section, "placementType", "unknown")))
        if !(placementType = "ground" || placementType = "cliff" || placementType = "both")
            placementType := "unknown"
        rangeText := Trim(IniRead(path, section, "range", ""))
        rangeTopText := Trim(IniRead(path, section, "rangeTop", ""))
        rangeBottomText := Trim(IniRead(path, section, "rangeBottom", ""))
        rangeStatus := StrLower(Trim(IniRead(path, section, "rangeStatus", "unknown")))
        ranges := SLE_ParseRangeValues(rangeText)
        rangeTop := SLE_ParseRangeValues(rangeTopText)
        rangeBottom := SLE_ParseRangeValues(rangeBottomText)
        if !ranges.Length
            rangeStatus := "unknown"
        display := Trim(IniRead(path, section, "display", section))
        if (display = "")
            display := section
        ; How many of this tower a player can have alive at once: a positive whole number, or "none" / missing (0 here = no limit).
        limitText := Trim(IniRead(path, section, "placementLimit", "none"))
        placementLimit := (RegExMatch(limitText, "^\d+$") && Integer(limitText) > 0) ? Integer(limitText) : 0
        entry := { display: display, radius: Max(0.25, Min(6.0, radius)), known: known, status: status,
            placementType: placementType, placementLimit: placementLimit,
            ranges: ranges, rangeTop: rangeTop, rangeBottom: rangeBottom, rangeStatus: rangeStatus }
        result[SLE_SafeKey(section)] := entry
        result[SLE_SafeKey(display)] := entry
        aliases := IniRead(path, section, "aliases", section)
        for alias in StrSplit(aliases, "|") {
            key := SLE_SafeKey(alias)
            if (key != "")
                result[key] := entry
        }
    }
    SLETowerCatalog := result
    return result
}

SLE_ParseRangeValues(text) {
    values := []
    for piece in StrSplit(text, ",") {
        piece := Trim(piece)
        if (piece = "" || !IsNumber(piece))
            continue
        values.Push(Max(0.0, Min(200.0, Number(piece))))
    }
    return values
}

SLE_LoadoutVariant(towerName) {
    text := Trim(String(towerName))
    golden := RegExMatch(text, "i)\b(Golden|G\.|G)\b") ? true : false
    stripped := Trim(RegExReplace(text, "i)\b(Golden|G\.|G|Regular|R\.|R)\b\s*|\."))
    return { baseName: stripped, golden: golden }
}

SLE_TowerCatalogKeys(towerName) {
    keys := []
    raw := SLE_SafeKey(towerName)
    if (raw != "")
        keys.Push(raw)

    variant := SLE_LoadoutVariant(towerName)
    if (variant.baseName = "")
        return keys

    if (variant.golden) {
        goldenKey := SLE_SafeKey("Golden " variant.baseName)
        if (goldenKey != "" && goldenKey != raw)
            keys.Push(goldenKey)
    }
    baseKey := SLE_SafeKey(variant.baseName)
    if (baseKey != "" && baseKey != raw)
        keys.Push(baseKey)
    return keys
}

SLE_TowerCatalogEntry(towerName) {
    catalog := SLE_TowerCatalog()
    for key in SLE_TowerCatalogKeys(towerName) {
        if catalog.Has(key)
            return catalog[key]
    }
    return 0
}

SLE_CanonicalTowerName(towerName) {
    entry := SLE_TowerCatalogEntry(towerName)
    return IsObject(entry) ? entry.display : Trim(String(towerName))
}

SLE_TowerInfo(towerName) {
    entry := SLE_TowerCatalogEntry(towerName)
    if IsObject(entry)
        return entry
    return { display: Trim(String(towerName)), radius: 1.5, known: false, status: "estimated", placementType: "unknown", placementLimit: 0, ranges: [], rangeTop: [], rangeBottom: [], rangeStatus: "unknown" }
}

; What the catalog knows about a tower, for the interface: its footprint, where it goes, how many can be alive at once (null = no
; limit) and its range at each level.
SLE_TowerFieldsJson(info, ranges := info.ranges) {
    return '"footprint":' info.radius
        . ',"footprintKnown":' (info.known ? "true" : "false")
        . ',"footprintStatus":' SLE_JsonQuote(info.status)
        . ',"placementType":' SLE_JsonQuote(info.placementType)
        . ',"placementLimit":' (info.placementLimit > 0 ? info.placementLimit : "null")
        . ',"rangeStatus":' SLE_JsonQuote(info.rangeStatus)
        . ',"rangeLevels":[' SLE_Join(ranges, ",") "]"
}

; The last level of a tower, or null: an incomplete table of ranges says nothing about it.
SLE_TowerMaxLevel(towerName) {
    tower := StrategyMetadataFindPathTower(SLE_StrategyMetadata(), towerName)
    if IsObject(tower)
        return tower.maxLevel
    info := SLE_TowerInfo(towerName)
    return (info.rangeStatus = "wiki-exact") ? info.ranges.Length - 1 : "null"
}

; The names that can be written in requiredTowers. The macro calls the golden version of a tower "G <tower>".
SLE_TowerNamesJson() {
    names := Map()
    for key, tower in SLE_TowerCatalog()
        names[RegExReplace(tower.display, "^Golden ", "G ")] := true
    items := []
    for name in names
        items.Push(SLE_JsonQuote(name))
    return "[" SLE_Join(items, ",") "]"
}

; The camera height (studs over the floor) the ground model of the editor uses when nothing was calibrated: the table of
; ui\ground-geometry.js (DEFAULTS), kept equal by tests\geometry_zones_contract.test.js. The host does not compute with it:
; it stores and returns numbers. zoomSteps = how many zoom steps closer than normal the camera of the map sits (the policy
; of the macro's camera module). One step closer is an estimate until a calibration measures it.
SLE_DefaultCameraHeight(zoomSteps) {
    return zoomSteps > 0 ? { value: 36.0, origin: "estimated" } : { value: 44.35, origin: "model" }
}

SLE_GeometryCalibrationDir() {
    dir := SLE_MapRoot() "\calibration"
    if !DirExist(dir)
        DirCreate(dir)
    return dir
}

; What the map policy says about the camera (blocked maps, zoom), for the UI.
SLE_CameraPolicyJson(mapName) {
    policy := MacroCameraMapPolicy(SLE_ResolveMapName(mapName), SLE_SpecialMaps())
    return "{" '"kind":' SLE_JsonQuote(policy.kind) ',"blocked":' (policy.blocked ? "true" : "false")
        . ',"reason":' SLE_JsonQuote(policy.reason) ',"zoomInSteps":' policy.zoomInSteps
        . ',"useGlobalCalibration":' (policy.useGlobalCalibration ? "true" : "false")
        . ',"walks":' (policy.walk.Length ? "true" : "false") ',"ignoresMove":' (policy.ignoresMove ? "true" : "false") "}"
}

; The ground model of a map and initial movement: ONE model (perspective-v1) with one number, the camera height. Without a
; calibration it is the default of the zoom (origin "model", or "estimated" one step closer); with a CURRENT calibration it
; is the measured height (origin "calibrated", with its residual and the rings it came from). A calibration of another
; camera contract, movement or zoom, the old <map>.ini / global.ini and the old pixels-per-stud files are not applied: they
; are counted (legacyIgnored) and reported, never deleted.
SLE_GeometryConfig(mapName, moveKey := "nomove") {
    resolved := SLE_ResolveMapName(mapName)
    moveKey := SLE_MoveKeyFor(resolved, moveKey)
    policy := MacroCameraMapPolicy(resolved, SLE_SpecialMaps())
    def := SLE_DefaultCameraHeight(policy.zoomInSteps)
    result := {
        model: "perspective-v1",
        cameraHeight: def.value,
        heightOrigin: def.origin,
        residual: 0.0,
        rings: 0,
        points: 0,
        source: "default",
        zoomInSteps: policy.zoomInSteps,
        calibrationState: "none",
        outdatedCount: 0,
        legacyIgnored: 0,
        warning: ""
    }
    pick := CameraLibraryGeometryFile(SLE_GeometryCalibrationDir(), resolved, moveKey
        , SLE_CameraWant(resolved, moveKey), policy)
    result.outdatedCount := pick.outdated.Length
    result.legacyIgnored := pick.outdated.Length
    if (pick.path != "") {
        path := pick.path
        try {
            model := StrLower(Trim(String(IniRead(path, "Geometry", "Model", ""))))
            height := IniRead(path, "Geometry", "CameraHeight", "")
            if (model = "perspective-v1" && IsNumber(height) && Number(height) >= 5 && Number(height) <= 300) {
                result.cameraHeight := Number(height)
                result.heightOrigin := "calibrated"
                result.calibrationState := pick.state
                result.source := String(IniRead(path, "Geometry", "Source", "calibration"))
                residual := IniRead(path, "Geometry", "Residual", 0)
                rings := IniRead(path, "Geometry", "Rings", 0)
                points := IniRead(path, "Geometry", "Points", 0)
                result.residual := IsNumber(residual) ? Max(0.0, Number(residual)) : 0.0
                result.rings := IsNumber(rings) ? Max(0, Integer(rings)) : 0
                result.points := IsNumber(points) ? Max(0, Integer(points)) : 0
            } else {
                ; a calibration of this camera that was made with the old pixels-per-stud model
                result.legacyIgnored += 1
            }
        } catch {
            result.legacyIgnored += 1
        }
    }
    if (result.legacyIgnored > 0)
        result.warning := "Old calibrations (pixels per stud) were found for this map. They are ignored: the camera height is "
            . (result.heightOrigin = "calibrated" ? "the calibrated one" : "the default of this zoom")
            . ". Calibrate again to measure it. The old files were not deleted."
    return result
}

SLE_ParseFields(text) {
    fields := Map()
    for line in StrSplit(StrReplace(String(text), "`r"), "`n") {
        if !RegExMatch(line, "^\s*([A-Za-z0-9_]+)\s*=\s*(.*)$", &m)
            continue
        fields[StrLower(Trim(m[1]))] := Trim(m[2])
    }
    return fields
}

SLE_GeometryNumberArg(source, key, fallback := 0.0) {
    key := StrLower(key)
    if !source.Has(key)
        return fallback
    value := source[key]
    return IsNumber(value) ? Number(value) : fallback
}

; Stores a calibration the interface measured (fitHeight on real ring captures): the camera height, how well it fits
; (median residual in pixels) and the rings it came from. The host only validates the numbers. Answers { ok, code, error,
; geometry }: the geometry of the map when it was saved, null and the reason when it was not.
SLE_SaveGeometry(WebView, payload := "", *) {
    text := Trim(String(payload))
    data := SLE_ParseFields(text)
    if !data.Count
        return SLE_GeometryErrorJson("bad_request", "The calibration is empty, so nothing was saved.")

    mapName := data.Has("mapname") ? Trim(data["mapname"]) : ""
    if (MacroCameraMapKey(mapName) = "")
        return SLE_GeometryErrorJson("bad_request", "The calibration does not say which map it belongs to, so nothing was saved.")
    height := SLE_GeometryNumberArg(data, "cameraHeight", 0)
    residual := SLE_GeometryNumberArg(data, "medianResidual", -1)
    rings := Integer(SLE_GeometryNumberArg(data, "rings", 0))
    points := Integer(SLE_GeometryNumberArg(data, "points", 0))
    if (height < 5.0 || height > 300.0)
        return SLE_GeometryErrorJson("bad_height", "Calibration produced a camera height outside the supported 5-300 studs range.")
    if (residual < 0.0 || residual > 5.0 || rings < 1 || points < 12)
        return SLE_GeometryErrorJson("not_accurate", "The calibration is not accurate enough to be saved.")

    solve := {
        height: height,
        residual: residual,
        rings: rings,
        points: points,
        source: data.Has("source") ? Trim(data["source"]) : "sandbox-calibration"
    }

    ; Saved for this map and initial movement (and shared with the maps that have the same zoom) with the camera
    ; metadata; a calibration of another camera that has the same name is moved aside (renamed), never overwritten.
    resolved := SLE_ResolveMapName(mapName)
    moveKey := SLE_MoveKeyFor(resolved, data.Has("movekey") ? data["movekey"] : "")
    contract := SLE_CameraContract()
    if !contract.ok
        return SLE_GeometryErrorJson("contract_unverified", "The macro's camera could not be verified, so the calibration was not saved: " contract.reason)
    policy := MacroCameraMapPolicy(resolved, SLE_SpecialMaps())
    want := SLE_CameraWant(resolved, moveKey)
    fields := { contractId: contract.id, map: MacroCameraMapKey(resolved), moveKey: moveKey, zoom: policy.zoomInSteps
        , clientW: SLE_GeometryNumberArg(data, "clientWidth", 0), clientH: SLE_GeometryNumberArg(data, "clientHeight", 0)
        , macroVersion: contract.version }
    try {
        dir := SLE_GeometryCalibrationDir()
        mapPath := CameraLibraryGeometryTarget(dir, MacroCameraImageKey(resolved, moveKey), want)
        SLE_WriteGeometryIni(mapPath, mapName, solve)
        if !MacroCameraMetaWrite(mapPath, fields)
            throw Error("the camera metadata could not be written.")
        if policy.useGlobalCalibration {
            globalWant := { contractId: contract.id, zoom: policy.zoomInSteps }
            globalPath := CameraLibraryGeometryTarget(dir, CameraLibraryGlobalName(), globalWant)
            SLE_WriteGeometryIni(globalPath, mapName, solve)
            if !MacroCameraMetaWrite(globalPath, { contractId: contract.id, zoom: policy.zoomInSteps, macroVersion: contract.version })
                throw Error("the shared camera metadata could not be written.")
        }
    } catch as err {
        return SLE_GeometryErrorJson("save_failed", "Could not save the calibrated geometry: " err.Message)
    }

    return '{"ok":true,"code":"","error":"","geometry":' SLE_GeometryConfigJson(mapName, moveKey) "}"
}

SLE_GeometryErrorJson(code, message) => SLE_ErrorJson(code, message, ',"geometry":null')

SLE_WriteGeometryIni(path, mapName, solve) {
    IniWrite("perspective-v1", path, "Geometry", "Model")
    IniWrite(Round(solve.height, 3), path, "Geometry", "CameraHeight")
    IniWrite(Round(solve.residual, 3), path, "Geometry", "Residual")
    IniWrite(solve.rings, path, "Geometry", "Rings")
    IniWrite(solve.points, path, "Geometry", "Points")
    IniWrite(solve.source, path, "Geometry", "Source")
    IniWrite(mapName, path, "Geometry", "Map")
    IniWrite(FormatTime(, "yyyy-MM-dd HH:mm:ss"), path, "Geometry", "SolvedAt")
}

SLE_GetGeometry(WebView, mapName := "", moveKey := "nomove", *) {
    return SLE_GeometryConfigJson(Trim(String(mapName)), moveKey)
}

SLE_GeometryConfigJson(mapName, moveKey := "nomove") {
    return SLE_GeometryJson(SLE_GeometryConfig(mapName, moveKey), mapName)
}

; The members of the geometry answer, also embedded in the document the host sends when a strategy is opened.
SLE_GeometryJson(geometry, mapName := "") {
    return "{"
        . '"mapName":' SLE_JsonQuote(mapName) ','
        . '"model":' SLE_JsonQuote(geometry.model) ','
        . '"cameraHeight":' geometry.cameraHeight ','
        . '"heightOrigin":' SLE_JsonQuote(geometry.heightOrigin) ','
        . '"residual":' geometry.residual ','
        . '"rings":' geometry.rings ','
        . '"points":' geometry.points ','
        . '"source":' SLE_JsonQuote(geometry.source) ','
        . '"zoomInSteps":' geometry.zoomInSteps ','
        . '"calibrationState":' SLE_JsonQuote(geometry.calibrationState) ','
        . '"calibrationOutdated":' geometry.outdatedCount ','
        . '"legacyIgnored":' geometry.legacyIgnored ','
        . '"warning":' SLE_JsonQuote(geometry.warning)
        . "}"
}

SLE_MapRoot() {
    dir := A_AppData "\Ultimate_Macro\StrategyEditor\MapLibrary"
    if !DirExist(dir)
        DirCreate(dir)
    return dir
}

SLE_MapCameraDir() {
    dir := SLE_MapRoot() "\camera"
    if !DirExist(dir)
        DirCreate(dir)
    return dir
}

; The image of a map for an initial movement: the library of lib\CameraLibrary.ahk (<map>__<moveKey>; the old
; <map>.png is shown as outdated; imported and bundled images are "unverified"). { path, state, reason, source, key, meta }
SLE_MapImageFor(mapName, moveKey := "nomove") {
    resolved := SLE_ResolveMapName(mapName)
    if (resolved = "")
        resolved := Trim(String(mapName))
    moveKey := SLE_MoveKeyFor(resolved, moveKey)
    return CameraLibraryFindImage(SLE_MapCameraDir(), resolved, moveKey, SLE_CameraWant(resolved, moveKey), SLE_MapBackgroundDirs())
}

SLE_ResolveMapName(mapName) {
    name := Trim(String(mapName))
    if (name = "")
        return ""
    catalog := SLE_MapCatalog()
    key := SLE_SafeKey(name)
    if (key != "" && catalog.byKey.Has(key))
        return catalog.byKey[key].name
    return name
}

SLE_MapBackgroundDirs() {
    dirs := []
    macroRoot := SLE_FindMacroRoot()
    if (macroRoot != "") {
        dirs.Push(macroRoot "\Resources\Maps\Backgrounds")
        dirs.Push(macroRoot "\Resources\MapBackgrounds")
    }
    dirs.Push(A_ScriptDir "\data\backgrounds")
    return dirs
}

; The names of the files of a folder, read once, ready to be asked directly: { set: Map(lower case name -> true),
; pref: Map("<key>|<ext>" -> true) for every name <key>__<anything>.<ext> }. A key is only [a-z0-9-], so it ends at the first "__".
SLE_DirNames(dir) {
    names := { set: Map(), pref: Map() }
    exts := CameraLibraryExts()
    try {
        loop files, dir "\*", "F" {
            lower := StrLower(A_LoopFileName)
            names.set[lower] := true
            at := InStr(lower, "__")
            if (at < 2)
                continue
            for ext in exts {
                tail := "." StrLower(ext)
                if (StrLen(lower) >= at + 1 + StrLen(tail) && SubStr(lower, -StrLen(tail)) = tail)
                    names.pref[SubStr(lower, 1, at - 1) "|" StrLower(ext)] := true
            }
        }
    }
    return names
}

; What SLE_MapHasBackground looks at, read from disk once: the library of captures and the folders of backgrounds. The list
; of maps asks about every map, and each of them used to read the same folders again.
SLE_MapBackgroundIndex() {
    return { camera: SLE_DirNames(SLE_MapCameraDir()), dirs: SLE_MapBackgroundNames() }
}

SLE_MapBackgroundNames() {
    out := []
    for dir in SLE_MapBackgroundDirs()
        out.Push(SLE_DirNames(dir))
    return out
}

; Is there any image for the map (of any movement and any state)? Only for the catalog list. `index`: SLE_MapBackgroundIndex()
; of the same call; without it the folders are read for this map alone.
SLE_MapHasBackground(mapName, index := 0) {
    key := SLE_SafeKey(SLE_ResolveMapName(mapName))
    if (key = "")
        return false
    if !IsObject(index)
        index := SLE_MapBackgroundIndex()
    for ext in CameraLibraryExts() {
        ext := StrLower(ext)
        if index.camera.set.Has(key "." ext)
            return true
        ; <key>__<anything>.<ext>: an image of some movement
        if index.camera.pref.Has(key "|" ext)
            return true
    }
    resolved := StrLower(SLE_ResolveMapName(mapName))
    for names in index.dirs {
        for ext in CameraLibraryExts() {
            ext := StrLower(ext)
            if names.set.Has(resolved "." ext) || names.set.Has(key "." ext)
                return true
        }
    }
    return false
}

SLE_MapTemplatePath(mapName) {
    macroRoot := SLE_FindMacroRoot()
    if (macroRoot = "")
        return ""
    for name in [SLE_ResolveMapName(mapName), Trim(String(mapName))] {
        if (name = "")
            continue
        path := macroRoot "\Resources\Maps\" name ".png"
        if FileExist(path)
            return path
    }
    return ""
}

SLE_GetMapTemplate(WebView, mapName := "", *) {
    path := SLE_MapTemplatePath(Trim(String(mapName)))
    if (path = "")
        return ""
    try return SLE_ImagePayloadJson(path, "macro-map-template", SLE_ResolveMapName(mapName))
    catch
        return ""
}

; Reads the library only. It never captures and never sends input, whatever the UI asks.
SLE_AutoLoadMapBackground(WebView, mapName := "", moveKey := "nomove", *) {
    mapName := Trim(String(mapName))
    if (mapName = "")
        return ""
    found := SLE_MapImageFor(mapName, moveKey)
    if (found.path = "")
        return ""
    try return SLE_ImagePayloadJson(found.path, found.source, SLE_ResolveMapName(mapName), found)
    catch
        return ""
}

SLE_Join(items, sep := ",") {
    out := ""
    for index, value in items
        out .= (index = 1 ? "" : sep) value
    return out
}



SLE_SafeKey(value) {
    key := StrLower(Trim(String(value)))
    key := RegExReplace(key, "[^a-z0-9]+", "-")
    return Trim(key, "-")
}

SLE_JsonNumber(value) {
    return IsNumber(value) ? Number(value) : "null"
}

; found (optional): what the library said about the image { state, reason, key, meta }. The UI marks an outdated image
; "Outdated capture" and an imported or bundled one "not verified"; the border is the one saved with the capture.
; stamp (optional): the one SLE_ImageStamp gave for these same arguments, when the caller already has it.
SLE_ImagePayloadJson(path, source := "file", mapName := "", found := 0, stamp := "") {
    SplitPath(path, &name, , &ext)
    ext := StrLower(ext)
    lossless := ext = "png" || ext = "bmp"
    extra := ""
    ; taken before the file is read: if it changes meanwhile the stamp is older than the data, never newer
    if (stamp = "")
        stamp := SLE_ImageStamp(path, source, mapName, found)
    if IsObject(found) {
        meta := SLE_ImageMeta(found)
        extra := ',"cameraState":' SLE_JsonQuote(found.state)
            . ',"cameraReason":' SLE_JsonQuote(found.reason)
            . ',"contractId":' SLE_JsonQuote(meta.contractId)
            . ',"moveKey":' SLE_JsonQuote(meta.moveKey)
            . ',"clientW":' SLE_JsonNumber(meta.clientW)
            . ',"clientH":' SLE_JsonNumber(meta.clientH)
            . ',"borderX":' SLE_JsonNumber(meta.borderX)
            . ',"borderY":' SLE_JsonNumber(meta.borderY)
    }
    return "{" . '"name":' SLE_JsonQuote(name) ','
        . '"mapName":' SLE_JsonQuote(mapName) ','
        . '"source":' SLE_JsonQuote(source) ','
        . '"format":' SLE_JsonQuote(ext) ','
        . '"lossless":' (lossless ? "true" : "false") extra ','
        . '"stamp":' SLE_JsonQuote(stamp) ','
        . '"dataUrl":' SLE_JsonQuote(SLE_ImageDataUrl(path)) . "}"
}

SLE_ImageMeta(found) {
    return IsObject(found.meta) ? found.meta : { clientW: "", clientH: "", borderX: "", borderY: "", contractId: "", moveKey: "" }
}

; The stamp of what SLE_ImagePayloadJson would answer for these arguments, without reading the image: the file (path, size,
; time of modification) and every other field of the answer. It is opaque for the interface, which only compares it. ""
; when the file is not there or cannot be sealed: the interface never saves work with it.
SLE_ImageStamp(path, source := "file", mapName := "", found := 0) {
    fileStamp := SLE_FileStamp(path)
    if (fileStamp = "")
        return ""
    SplitPath(path, &fileName)   ; the name only: the folder is the user's and says nothing the size and time do not
    parts := [fileName, fileStamp, source, mapName]
    if IsObject(found) {
        meta := SLE_ImageMeta(found)
        parts.Push("found", found.state, found.reason, meta.contractId, meta.moveKey, meta.clientW, meta.clientH, meta.borderX, meta.borderY)
    } else {
        parts.Push("nofound")
    }
    return SLE_Join(parts, "|")
}

SLE_ImageDataUrl(path) {
    if !FileExist(path)
        return ""
    SplitPath(path, , , &ext)
    ext := StrLower(ext)
    mime := ext = "png" ? "image/png"
        : ext = "bmp" ? "image/bmp"
        : ext = "webp" ? "image/webp"
        : ext = "ico" ? "image/x-icon"
        : "image/jpeg"
    raw := FileRead(path, "RAW")
    if (raw.Size <= 0)
        return ""
    flags := 0x40000001
    chars := 0
    if !DllCall("crypt32\CryptBinaryToStringW", "Ptr", raw.Ptr, "UInt", raw.Size, "UInt", flags, "Ptr", 0, "UInt*", &
        chars)
        throw Error("Could not encode image.")
    buf := Buffer(chars * 2, 0)
    if !DllCall("crypt32\CryptBinaryToStringW", "Ptr", raw.Ptr, "UInt", raw.Size, "UInt", flags, "Ptr", buf.Ptr,
        "UInt*", &chars)
        throw Error("Could not encode image.")
    return "data:" mime ";base64," StrGet(buf, chars, "UTF-16")
}

SLE_GetStrategyMetadata(WebView, *) {
    registry := SLE_StrategyMetadata()
    pathTowers := []
    actions := []
    capabilities := []

    for canonical, tower in registry.pathTowers {
        aliases := []
        for alias in tower.aliases
            aliases.Push(SLE_JsonQuote(alias))
        pathTowers.Push("{"
            . '"canonical":' SLE_JsonQuote(canonical) ','
            . '"display":' SLE_JsonQuote(tower.display) ','
            . '"aliases":[' SLE_Join(aliases, ",") "],"
            . '"branchLevel":' tower.branchLevel ','
            . '"maxLevel":' tower.maxLevel ','
            . '"topBranchInput":' SLE_JsonQuote(tower.topBranchInput) ','
            . '"bottomBranchInput":' SLE_JsonQuote(tower.bottomBranchInput) ','
            . '"topPostBranchPolicy":' SLE_JsonQuote(tower.topPostBranchPolicy) ','
            . '"topPostBranchInput":' SLE_JsonQuote(tower.topPostBranchInput) ','
            . '"bottomPostBranchPolicy":' SLE_JsonQuote(tower.bottomPostBranchPolicy) ','
            . '"bottomPostBranchInput":' SLE_JsonQuote(tower.bottomPostBranchInput) ','
            . '"postBranchEvidence":' SLE_JsonQuote(tower.postBranchEvidence)
            . "}")
    }

    for key, action in registry.actions {
        actions.Push("{"
            . '"command":' SLE_JsonQuote(action.command) ','
            . '"label":' SLE_JsonQuote(action.label) ','
            . '"kind":' SLE_JsonQuote(action.kind) ','
            . '"editorMode":' SLE_JsonQuote(action.editorMode) ','
            . '"xArg":' action.xArg ','
            . '"yArg":' action.yArg ','
            . '"actorArg":' action.actorArg ','
            . '"targetArg":' action.targetArg ','
            . '"waitArg":' action.waitArg ','
            . '"replayHandler":' SLE_JsonQuote(action.replayHandler) ','
            . '"runtimeHandler":' SLE_JsonQuote(action.runtimeHandler) ','
            . '"replaySupport":' SLE_JsonQuote(action.replaySupport) ','
            . '"providerTower":' SLE_JsonQuote(action.providerTower) ','
            . '"providerMinLevel":' action.providerMinLevel ','
            . '"providerPath":' action.providerPath ','
            . '"unsupportedReason":' SLE_JsonQuote(action.unsupportedReason) ','
            . '"menuPolicy":' SLE_JsonQuote(action.menuPolicy) ','
            . '"activationPolicy":' SLE_JsonQuote(action.activationPolicy) ','
            . '"successEvidence":' SLE_JsonQuote(action.successEvidence) ','
            . '"rejectionEvidence":' SLE_JsonQuote(action.rejectionEvidence) ','
            . '"manualQa":' SLE_JsonQuote(action.manualQa)
            . "}")
    }

    for name, capability in registry.capabilities {
        capabilities.Push("{"
            . '"name":' SLE_JsonQuote(name) ','
            . '"tower":' SLE_JsonQuote(capability.tower) ','
            . '"ability":' SLE_JsonQuote(capability.ability) ','
            . '"spatialKind":' SLE_JsonQuote(capability.spatialKind) ','
            . '"strategySupport":' SLE_JsonQuote(capability.strategySupport) ','
            . '"unsupportedReason":' SLE_JsonQuote(capability.unsupportedReason)
            . "}")
    }

    return "{"
        . '"schemaVersion":' registry.schemaVersion ','
        . '"pathTowers":[' SLE_Join(pathTowers, ",") "],"
        . '"actions":[' SLE_Join(actions, ",") "],"
        . '"capabilities":[' SLE_Join(capabilities, ",") "],"
        . '"abilities":' StrategyMetadataAbilitiesJson() ','
        . '"towers":' SLE_TowerNamesJson() ','
        . '"commandCompat":' CommandCompatJson()
        . "}"
}

SLE_StrategyMetadata() {
    static registry := StrategyMetadataLoad(A_ScriptDir "\data\strategy_metadata.ini")
    return registry
}
