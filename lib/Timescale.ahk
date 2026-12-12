; Pure Timescale logic (no dependencies on Main.ahk).
; Steps of the game speed selector: 0 = 0x (pause), 1 = 0.5x, 2 = 1x, 3 = 1.5x, 4 = 2x.
; Each click on the button advances one step and after 2x it wraps back to 0x (cycle of 5).

; Parses a step value (0, 0.5, 1, 1.5, 2, with or without "x", "off", "pause"). false if invalid.
TimescaleParseTarget(text, &step := 0, &label := "") {
    targetText := StrLower(Trim(text, " `t`"'"))
    switch targetText {
        case "0x", "0", "pause":
            step := 0, label := "0x"
        case "0.5x", "0.5":
            step := 1, label := "0.5x"
        case "1x", "1", "off":
            step := 2, label := "1x"
        case "1.5x", "1.5":
            step := 3, label := "1.5x"
        case "2x", "2":
            step := 4, label := "2x"
        default:
            return false
    }
    return true
}

TimescaleStepLabel(step) {
    return step = 4 ? "2x" : step = 3 ? "1.5x" : step = 2 ? "1x" : step = 1 ? "0.5x" : "0x"
}

; Speed multiplier for the ability timers (pause or unknown step = 1).
TimescaleStepMultiplier(step) {
    return step = 4 ? 2 : step = 3 ? 1.5 : step = 1 ? 0.5 : 1
}

; Multiplier for any step value: an integer >= 0 (also as text such as "4" or " 4 ") uses TimescaleStepMultiplier, anything else = 1.
TimescaleMultiplierFor(step) {
    if IsInteger(step) && Integer(step) >= 0
        return TimescaleStepMultiplier(Integer(step))
    return 1
}

; Real milliseconds that span ms of game time at the given step (ms <= 0 or not a number = 0; no ticket or pause = 1x).
TimescaleGameMs(ms, step) {
    if !IsNumber(ms) || ms <= 0
        return 0
    return Min(Round(ms / TimescaleMultiplierFor(step)), 2147483647)
}

; Real time a wait of ms game time saves at the given step: how long a notice shown before the wait may still be on screen
; when the shorter wait ends (0 at 1x, 0.5x, pause or without a ticket).
TimescaleNoticeBudgetMs(ms, step) {
    if !IsNumber(ms) || ms <= 0
        return 0
    return Max(0, Round(ms) - TimescaleGameMs(ms, step))
}

; Real wait for a .strat Sleep(ms): 1000 ms or more is game time, shorter is a real-time UI pause.
TimescaleStrategySleepMs(ms, step) {
    if !IsNumber(ms) || ms <= 0
        return 0
    return ms < 1000 ? Round(ms) : TimescaleGameMs(ms, step)
}

; Live step of the match for lib code: MatchTimescaleStep of Main.ahk, or -1 (no ticket) when the global does not exist.
TimescaleLiveStep() {
    global MatchTimescaleStep
    return IsSet(MatchTimescaleStep) ? MatchTimescaleStep : -1
}

; Step the game is left at after activating the ticket, per the TimeScaleMode setting.
TimescaleStepForMode(mode) {
    return mode = "2x" ? 4 : mode = "1.5x" ? 3 : 2
}

; Clicks needed to go from current to target; -1 if there is no current step (ticket not activated in this match).
TimescalePresses(target, current) {
    if current < 0
        return -1
    return Mod(target - current + 5, 5)
}

; Speed up to 2x after the strategy steps finish: only with the option enabled (1), ticket active in this match
; (step >= 0) and not already at 2x (step 4). Any invalid value gives false.
TimescaleEndBoostWanted(enabled, currentStep) {
    return enabled = 1 && IsInteger(currentStep) && currentStep >= 0 && currentStep != 4
}

; If the .strat line is a Timescale step (Timescale=2x, Timescale(2), SetTimescale(2)), returns true and the raw value.
TimescaleParseStep(line, &value) {
    value := ""
    if RegExMatch(line, "i)^Timescale\s*=\s*(.+)$", &m) || RegExMatch(line, "i)^(?:Set)?Timescale\s*\(\s*(.+?)\s*\)$", &m) {
        value := Trim(m[1])
        return true
    }
    return false
}
