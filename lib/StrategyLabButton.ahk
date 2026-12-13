; Strategy Lab button for the Record tab.

global StrategyLabButtonCtrl := 0
global StrategyLabWindowTitle := "Ultimate Macro — Strategy Editor"

StrategyLabButtonBuild(gui) {
    global RecordControls, StrategyLabButtonCtrl
    StrategyLabButtonCtrl := AppearanceDarkButton(gui, "x205 y502 w175 h32 Hidden", "Strategy Lab")
    StrategyLabButtonCtrl.OnEvent("Click", OpenStrategyLab)
    RecordControls.Push(StrategyLabButtonCtrl)
}

StrategyLabHostPath() {
    return A_ScriptDir "\_app\StrategyEditorHost.ahk"
}

StrategyLabWindow() {
    global StrategyLabWindowTitle
    prev := A_TitleMatchMode
    SetTitleMatchMode(2)
    try
        return WinExist(StrategyLabWindowTitle)
    finally
        SetTitleMatchMode(prev)
}

; Full path of the strategy currently loaded in the macro, if it is an existing .strat file ("" otherwise).
StrategyLabCurrentStrategy() {
    global Strategy1Path
    if !IsSet(Strategy1Path)
        return ""
    path := Trim(String(Strategy1Path))
    if (path = "" || !RegExMatch(path, "i)\.strat$") || !FileExist(path) || InStr(FileExist(path), "D"))
        return ""
    return StrategyLabFullPath(path)
}

; Absolute path of a file (the host resolves a relative one from its own folder, not from the macro's).
StrategyLabFullPath(path) {
    size := DllCall("GetFullPathNameW", "Str", path, "UInt", 0, "Ptr", 0, "Ptr", 0, "UInt")
    if !size
        return path
    buf := Buffer(size * 2, 0)
    written := DllCall("GetFullPathNameW", "Str", path, "UInt", size, "Ptr", buf, "Ptr", 0, "UInt")
    return (written && written < size) ? StrGet(buf, "UTF-16") : path
}

OpenStrategyLab(*) {
    host := StrategyLabHostPath()
    if (hwnd := StrategyLabWindow()) {
        ; The Lab is open: hand it the strategy loaded in the macro (the single running instance receives it) and focus it.
        if (strategy := StrategyLabCurrentStrategy()) {
            try Run('"' A_AhkPath '" "' host '" --strategy "' strategy '"', A_ScriptDir "\_app", "Hide")
        }
        try WinActivate("ahk_id " hwnd)
        return
    }
    if !FileExist(host) {
        MsgBox("Strategy Lab is not in this folder.`n`nExpected at:`n" host "`n`nExtract the full Ultimate Macro package into this folder again.", "Strategy Lab", "Icon!")
        return
    }
    cmd := '"' A_AhkPath '" "' host '"'
    if (strategy := StrategyLabCurrentStrategy())
        cmd .= ' --strategy "' strategy '"'
    try
        Run(cmd, A_ScriptDir "\_app")
    catch Error as err
        MsgBox("Windows could not open Strategy Lab.`n`n" err.Message, "Strategy Lab", "Icon!")
}
