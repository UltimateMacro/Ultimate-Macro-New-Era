; Restart on Loss Streak: after N consecutive losses Roblox is closed and reopened instead of pressing Restart/Play Again.
; Pure logic over two .ini files: Settings.tds (options) and state.ini (count and flag). No dependencies on Main.ahk;
; shared by Main.ahk and submacros\watchdog.ahk. No function throws exceptions.
; Keys of its OWN: Settings.tds is shared with other variants of the macro, which use other names.

; Loss threshold: integer 1-99; empty or non-integer = fallback.
LossRestartClampAt(value, fallback := 3) {
    try {
        raw := Trim(String(value))
        if !IsInteger(raw)
            return fallback
        return Min(Max(Integer(raw), 1), 99)
    } catch
        return fallback
}

; {enabled: 0|1, at: 1-99}. Off by default.
LossRestartSettings(settingsFile) {
    enabled := 0, at := 3
    try {
        raw := Trim(IniRead(settingsFile, "Options", "LossStreakRestart", "0"))
        enabled := (IsInteger(raw) && Integer(raw) != 0) ? 1 : 0
    }
    try at := LossRestartClampAt(IniRead(settingsFile, "Options", "LossStreakRestartAt", "3"))
    return {enabled: enabled, at: at}
}

; Records the result of a match. With the option off it counts nothing: it clears the count and the flag and returns 0,
; whatever the result (so enabling it mid-session does not inherit old losses). With the option on,
; "Triumph" clears the count and the flag; "Loss" adds a loss and, if the threshold is reached, sets [State] LossRestartDue=1
; and the count to 0. "Loss" only adds if [State] TimeWhenStartedPlaying exists. Any other result changes nothing.
; Returns the new count, or -1 if it sets the flag.
LossRestartRecord(stateFile, settingsFile, result) {
    opts := LossRestartSettings(settingsFile)
    if !opts.enabled {
        LossRestartReset(stateFile)
        return 0
    }
    count := 0
    try {
        raw := Trim(IniRead(stateFile, "State", "LossRestartCount", "0"))
        if RegExMatch(raw, "^\d{1,6}$")
            count := Integer(raw)
    }
    if (result = "Triumph") {
        LossRestartReset(stateFile)
        return 0
    }
    if (result != "Loss")
        return count
    ; Without [State] TimeWhenStartedPlaying nothing is added: SendInfo deletes it when it counts the match, so a watchdog
    ; relaunched in front of the same defeat screen does not count it twice (same rule as the ping streak).
    started := ""
    try started := Trim(IniRead(stateFile, "State", "TimeWhenStartedPlaying", ""))
    if (started = "")
        return count
    count :=Min(count + 1, 999999)
    if (count >= opts.at) {
        try IniWrite(1, stateFile, "State", "LossRestartDue")
        try IniWrite(0, stateFile, "State", "LossRestartCount")
        return -1
    }
    try IniWrite(count, stateFile, "State", "LossRestartCount")
    return count
}

; true if a restart is pending (LossRestartDue=1). Single-use read: clears the flag.
LossRestartTakeDue(stateFile) {
    due := false
    try due := Trim(IniRead(stateFile, "State", "LossRestartDue", "0")) = "1"
    if due
        try IniDelete(stateFile, "State", "LossRestartDue")
    return due
}

; Clears the count and the flag (session start and end, or Roblox just opened).
LossRestartReset(stateFile) {
    try IniDelete(stateFile, "State", "LossRestartCount")
    try IniDelete(stateFile, "State", "LossRestartDue")
}
