/***********************************************************
* @description: Functions for automating the Roblox window
* @author SP
***********************************************************/

; Updates global variables windowX, windowY, windowWidth, windowHeight
; Optionally takes a known window handle to skip GetRobloxHWND call
; Returns: 1 = successful; 0 = TargetError
GetRobloxClientPos(hwnd?)
{
    global windowX, windowY, windowWidth, windowHeight
    if !IsSet(hwnd)
        hwnd := GetRobloxHWND()

    try
        WinGetClientPos &windowX, &windowY, &windowWidth, &windowHeight, "ahk_id " hwnd
    catch TargetError
        return windowX := windowY := windowWidth := windowHeight := 0
    else
        return 1
}

getRobloxPos(&x := "", &y := "", &width := "", &height := "", hwnd := "") {
    x := y := width := height := 0
    if (!hwnd)
        hwnd := GetRobloxHWND()
    if (!hwnd)
        return

    buf := Buffer(16, 0)
    DllCall("GetClientRect", "UPtr", hwnd, "Ptr", buf)
    width := NumGet(buf, 8, "Int")
    height := NumGet(buf, 12, "Int")
}

; Roblox client area in screen coordinates, "x|y|w|h" (x and y can be negative).
; "" if there is no window or its size is <= 0 (e.g. minimized). Never throws.
; With "" do not capture: Gdip_BitmapFromScreen() without a region takes the whole virtual desktop.
RobloxCaptureRect()
{
    try {
        if !(hwnd := GetRobloxHWND())
            return ""
        WinGetClientPos(&capX, &capY, &capW, &capH, "ahk_id " hwnd)
        return (capW > 0 && capH > 0) ? capX "|" capY "|" capW "|" capH : ""
    } catch
        return ""
}

; Captures only the Roblox window (never the whole desktop). GDI+ bitmap, or 0 if there is no window or it fails.
RobloxCaptureBitmap()
{
    ; The capture uses screen coordinates: if another window covers Roblox, its pixels would be captured.
    if !IsRobloxActive()
        return 0
    rect := RobloxCaptureRect()
    if (rect = "")
        return 0
    bitmap := Gdip_BitmapFromScreen(rect)
    return bitmap > 0 ? bitmap : 0
}

; WinExist criteria to find Roblox. Static so tests can point it at their own Gui.
class RobloxWin {
    static Criteria := ["Roblox ahk_exe RobloxPlayerBeta.exe", "Roblox ahk_exe ApplicationFrameHost.exe"]
}

; Returns: hWnd = successful; 0 = window not found
GetRobloxHWND()
{
    for crit in RobloxWin.Criteria {
        if !(hwnd := WinExist(crit))
            continue
        if !InStr(crit, "ApplicationFrameHost")
            return hwnd
        try
            hwnd := ControlGetHwnd("ApplicationFrameInputSinkWindow1")
        catch TargetError
            hwnd := 0
        return hwnd
    }
    return 0
}

; Roblox top-level window (on UWP, GetRobloxHWND returns a child control). 0 = none.
RobloxTopHwnd()
{
    if !(hwnd := GetRobloxHWND())
        return 0
    return DllCall("GetAncestor", "Ptr", hwnd, "UInt", 2, "Ptr") || hwnd
}

; Activates only the Roblox window (by HWND), restores it if minimized and waits <= 1 s.
; Returns: 1 = Roblox is active; 0 = no window or it could not be activated. Never throws.
ActivateRoblox()
{
    try {
        if !(hwnd := RobloxTopHwnd())
            return 0
        w := "ahk_id " hwnd
        if (WinGetMinMax(w) = -1)
            WinRestore(w)
        if !WinActive(w)
            WinActivate(w)
        return WinWaitActive(w, , 1) ? 1 : 0
    } catch
        return 0
}

; true if the active window is Roblox.
IsRobloxActive()
{
    try
        return (hwnd := RobloxTopHwnd()) && WinActive("ahk_id " hwnd) ? true : false
    catch
        return false
}

; Closes only the Roblox window (a second attempt at 500 ms) and waits up to timeoutMs.
; Returns: true if the window is gone.
CloseRobloxWindow(timeoutMs := 5000)
{
    try {
        if !(hwnd := RobloxTopHwnd())
            return true
        w := "ahk_id " hwnd
        WinClose(w)
        first := Min(500, timeoutMs)
        if (first > 0)
            WinWaitClose(w, , first / 1000)
        if WinExist(w) {
            WinClose(w)
            if (timeoutMs > 500)
                WinWaitClose(w, , (timeoutMs - 500) / 1000)
        }
        return !WinExist(w)
    } catch
        return false
}

; Pure: true only for Roblox player processes (never Roblox Studio).
RobloxShouldKill(procName)
{
    static names := Map("robloxplayerbeta.exe", 1, "robloxplayerlauncher.exe", 1, "robloxcrashhandler.exe", 1)
    return names.Has(StrLower(procName))
}

; Pure: true if the command line references exactly that full script path
; (case-insensitive, with "/" or "\", quoted or space-separated).
AhkCmdLineIsScript(cmdLine, scriptFullPath)
{
    path := StrLower(StrReplace(StrReplace(scriptFullPath, "/", "\"), '"'))
    if (cmdLine = "" || path = "")
        return false
    cmd := StrLower(StrReplace(cmdLine, "/", "\"))
    pos := 1
    while (pos := InStr(cmd, path, , pos)) {
        before := (pos = 1) ? "" : SubStr(cmd, pos - 1, 1)
        after := SubStr(cmd, pos + StrLen(path), 1)
        if (before = "" || before = '"' || before = " ") && (after = "" || after = '"' || after = " ")
            return true
        pos += 1
    }
    return false
}
