; Elevation check: is a process running as Administrator? Pure helpers, no dependencies on Main.ahk.
; Windows (UIPI) drops the mouse clicks and keys a normal process sends to an elevated window, so the macro warns
; when Roblox is elevated and the macro is not.

; "elevated" | "normal" | "denied" | "unknown" for the process with this PID.
; "denied" = access denied (A_LastError 5) on OpenProcess or OpenProcessToken. From a non-elevated caller that usually
; means the target runs elevated. Every handle that was opened is closed.
ProcessElevationState(pid) {
    static PROCESS_QUERY_LIMITED_INFORMATION := 0x1000, TOKEN_QUERY := 0x8, TokenElevation := 20, ERROR_ACCESS_DENIED := 5
    if (!IsInteger(pid) || pid <= 0)
        return "unknown"
    hProc := 0, hToken := 0
    try {
        hProc := DllCall("kernel32\OpenProcess", "UInt", PROCESS_QUERY_LIMITED_INFORMATION, "Int", 0, "UInt", pid, "Ptr")
        err := A_LastError
        if (!hProc)
            return err = ERROR_ACCESS_DENIED ? "denied" : "unknown"
        ok := DllCall("advapi32\OpenProcessToken", "Ptr", hProc, "UInt", TOKEN_QUERY, "Ptr*", &hToken, "Int")
        err := A_LastError
        if (!ok)
            return err = ERROR_ACCESS_DENIED ? "denied" : "unknown"
        info := Buffer(4, 0)
        returned := 0
        ok := DllCall("advapi32\GetTokenInformation", "Ptr", hToken, "Int", TokenElevation, "Ptr", info, "UInt", 4, "UInt*", &returned, "Int")
        err := A_LastError
        if (!ok)
            return err = ERROR_ACCESS_DENIED ? "denied" : "unknown"
        return NumGet(info, 0, "UInt") != 0 ? "elevated" : "normal"
    } catch {
        return "unknown"
    } finally {
        if (hToken)
            DllCall("kernel32\CloseHandle", "Ptr", hToken)
        if (hProc)
            DllCall("kernel32\CloseHandle", "Ptr", hProc)
    }
}

; True when the macro is not elevated and Roblox is (or, being "denied", most likely is). "unknown" never warns.
ElevationShouldWarn(robloxState, macroIsAdmin) {
    return !macroIsAdmin && (robloxState = "elevated" || robloxState = "denied")
}

; Text of the Yes/No question shown at Start.
ElevationWarnText(robloxState) {
    verb := robloxState = "denied" ? "seems to be running" : "is running"
    return "Roblox " verb " as Administrator, but the macro is not. Windows will block the macro's clicks and keys."
        . "`n`nClose Roblox and open it normally, or run the macro as Administrator.`n`nStart anyway?"
}
