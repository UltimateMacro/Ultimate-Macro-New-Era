; Discord pings per event (win, loss, loss streak, Timescale depleted).
; No dependencies on Main.ahk. Shared by Main and the watchdog.
; The final mention still goes through WebhookMentionSettings (general MentionEvents switch + valid ID):
; this only decides whether THIS specific event mentions. Never touches the webhook URL.
;
; Own keys in [Webhook] of Settings.tds (not those of another macro that shares the file):
;   MentionOnWin (1), MentionOnLoss (1), MentionOnTimescale (1), MentionOnLossStreak (0), MentionLossStreakAt (3).
; The defaults keep the previous behavior: with MentionEvents=1 every win, loss and the Timescale
; depleted notice mentioned; the streak is new and stays off.

; Pure. Streak threshold: integer between 1 and 99 (clamped). Empty or non-numeric: default.
PingThresholdClamp(raw, default := 3) {
    raw := Trim(String(raw))
    if !RegExMatch(raw, "^[+-]?\d+$")
        return default
    if (SubStr(raw, 1, 1) = "-")
        return 1
    digits := LTrim(LTrim(raw, "+"), "0")
    if (StrLen(digits) > 2)
        return 99
    return digits = "" ? 1 : Max(1, Integer(digits))
}

; Pure. "1" -> 1, "0" -> 0, anything else -> default.
PingFlag(raw, default := 0) {
    raw := Trim(String(raw))
    return raw = "1" ? 1 : raw = "0" ? 0 : default
}

; Reads the settings. Never throws: if reading fails the defaults remain.
PingSettingsRead(settings) {
    flags := {general: 0, win: 1, loss: 1, streak: 0, streakAt: 3, timescale: 1}
    try {
        flags.general := Trim(String(IniRead(settings, "Webhook", "MentionEvents", 0))) = "1" ? 1 : 0
        flags.win := PingFlag(IniRead(settings, "Webhook", "MentionOnWin", ""), 1)
        flags.loss := PingFlag(IniRead(settings, "Webhook", "MentionOnLoss", ""), 1)
        flags.timescale := PingFlag(IniRead(settings, "Webhook", "MentionOnTimescale", ""), 1)
        flags.streak := PingFlag(IniRead(settings, "Webhook", "MentionOnLossStreak", ""), 0)
        flags.streakAt := PingThresholdClamp(IniRead(settings, "Webhook", "MentionLossStreakAt", ""), 3)
    }
    return flags
}

; Pure. event: "win", "loss" or "timescale". lossStreak: consecutive losses ALREADY counting the current one.
; Returns {mention, streakHit}. The streak alerts ONCE per streak: only when the count equals the threshold
; (not on every later loss). If MentionOnLoss is also on, every loss already mentions.
PingDecide(event, flags, lossStreak := 0) {
    mention := false
    streakHit := false
    if flags.general {
        if (event = "win")
            mention := !!flags.win
        else if (event = "loss") {
            streakHit := !!flags.streak && lossStreak = flags.streakAt
            mention := !!flags.loss || streakHit
        } else if (event = "timescale")
            mention := !!flags.timescale
    }
    return {mention: mention, streakHit: streakHit}
}

; Pure. Next consecutive-loss count: a win resets it; an invalid previous count counts as 0.
PingStreakNext(prev, isWin) {
    if isWin
        return 0
    prev := Trim(String(prev))
    count := RegExMatch(prev, "^\d{1,6}$") ? Integer(prev) : 0
    return Min(count + 1, 999999)
}

; Persisted in [State] LossStreak of the shared state.ini (cleared with the session, like the totals).
; Returns the new count. Never throws; if it cannot write, it still returns the computed count.
PingLossStreakUpdate(stateFile, isWin) {
    prev := 0
    try prev := IniRead(stateFile, "State", "LossStreak", "0")
    next := PingStreakNext(prev, isWin)
    try IniWrite(next, stateFile, "State", "LossStreak")
    return next
}

; Never throws.
PingLossStreakReset(stateFile) {
    try IniDelete(stateFile, "State", "LossStreak")
}

; Pure. Ticket depletion transition: "notify" (becomes depleted), "quiet" (still depleted, no notice),
; "rearm" (a ticket is available again) or "none".
PingDepletionTransition(wasDepleted, depletedNow) {
    if depletedNow
        return wasDepleted ? "quiet" : "notify"
    return wasDepleted ? "rearm" : "none"
}

; Marks depletion in [State] TimescaleDepleted. true ONLY if it is the first mark since it was
; re-armed (Discord must be notified once). If the mark cannot be written it returns false: without a mark
; it would notify on every match. Never throws.
TimescaleDepletedMark(stateFile) {
    was := false
    try was := Trim(String(IniRead(stateFile, "State", "TimescaleDepleted", "0"))) = "1"
    if (PingDepletionTransition(was, true) != "notify")
        return false
    try {
        IniWrite(1, stateFile, "State", "TimescaleDepleted")
    } catch
        return false
    return true
}

; Re-arms the notice: called when a ticket is confirmed and when the macro stops. Never throws.
TimescaleDepletedClear(stateFile) {
    try {
        if (Trim(String(IniRead(stateFile, "State", "TimescaleDepleted", "0"))) = "1")
            IniDelete(stateFile, "State", "TimescaleDepleted")
    }
}

; Convenience for Main: true if the event mentions per the current settings (no ID check: that is validated
; by WebhookMentionSettings when sending).
PingMentionFor(settings, event, lossStreak := 0) {
    return PingDecide(event, PingSettingsRead(settings), lossStreak).mention
}
