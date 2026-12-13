; Pure logic for the map selection options (scroll and Hardcore). No dependencies on Main.ahk.

; Wheel steps to reach the difficulty card: integer 5-20; invalid text = fallback.
ClampScrollAmount(value, fallback := 5) {
    try
        n := Integer(Trim(value))
    catch
        return fallback
    return Min(Max(n, 5), 20)
}

; Wait (ms) before the scroll: integer 0-9999; invalid text = fallback.
ClampScrollDelay(value, fallback := 1000) {
    try
        n := Integer(Trim(value))
    catch
        return fallback
    return Min(Max(n, 0), 9999)
}

; Checkbox saved in the .ini: any integer other than 0 is true; empty or text = default.
OptionFlag(value, default) {
    if IsInteger(value)
        return Integer(value) != 0 ? 1 : 0
    return default ? 1 : 0
}
