; Registry of held inputs (to release them on stop, reload or exit)
; and file logging. No dependencies on Main.ahk.
; Sender is replaced in tests: (text, mode) => ...  mode: "Event" or "Input".
class SafeExit {
    static Held := Map()
    static Sender := 0

    static Emit(text, mode) {
        if SafeExit.Sender
            return SafeExit.Sender.Call(text, mode)
        if (mode = "Input")
            SendInput(text)
        else
            SendEvent(text)
    }
}

HoldInput(name, mode := "Event") {
    SafeExit.Held[mode "|" StrLower(name)] := [name, mode]
    SafeExit.Emit("{" name " down}", mode)
}

; Emits the "up" first: Map.Delete throws if the key no longer exists (e.g. after ReleaseAllInputs).
ReleaseInput(name, mode := "Event") {
    SafeExit.Emit("{" name " up}", mode)
    key := mode "|" StrLower(name)
    if SafeExit.Held.Has(key)
        SafeExit.Held.Delete(key)
}

; Idempotent. An entry is unregistered only if its "up" was emitted; failed ones stay for a retry.
ReleaseAllInputs() {
    pending := []
    for key, entry in SafeExit.Held
        pending.Push([key, entry])
    for item in pending {
        entry := item[2]
        try {
            SafeExit.Emit("{" entry[1] " up}", entry[2])
            if SafeExit.Held.Has(item[1])
                SafeExit.Held.Delete(item[1])
        }
    }
}

; Never throws: a disk failure must not take the macro down.
MacroLogWrite(line, logPath := "", maxBytes := 1048576) {
    try {
        if (logPath = "")
            logPath := A_AppData "\Ultimate_Macro\Logs\macro.log"
        SplitPath(logPath, , &dir, , &base)
        DirCreate(dir)
        if (FileExist(logPath) && FileGetSize(logPath) > maxBytes)
            FileMove(logPath, dir "\" base ".prev.log", 1)
        line := RegExReplace(line, "i)https?://(?:[\w-]+\.)?discord(?:app)?\.com/api(?:/v\d+)?/webhooks/\S*", "<webhook>")
        FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") " " line "`r`n", logPath, "UTF-8-RAW")
    }
}
