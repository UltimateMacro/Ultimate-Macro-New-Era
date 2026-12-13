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

; ---------------------------------------------------------------------------------------------------------------------
; ActivateTimescale(2x) step: spends the ticket at that point of the strategy instead of at the start of the match.
; The expression is copied verbatim in the strategy editor's command table (tests keep them equal): only 1.5x and 2x
; (with or without the x) are valid values.

; Modes that never use a timescale ticket (the start of the match and the ActivateTimescale step share this list).
TimescaleModeExcluded(mode) {
    return mode = "Pizza Party" || mode = "Badlands II" || mode = "Polluted Wasteland II"
}

; If the (comment-free) line is an ActivateTimescale step, returns true and the raw value.
TimescaleParseActivate(line, &value) {
    value := ""
    if RegExMatch(line, "i)^ActivateTimescale\s*\(\s*(.+?)\s*\)$", &m) {
        value := Trim(m[1])
        return true
    }
    return false
}

; True only for the speeds a ticket can be activated at: 1.5x (step 3) and 2x (step 4).
TimescaleActivateTarget(value, &step := 0, &label := "") {
    if !TimescaleParseTarget(value, &parsed, &name)
        return false
    if (parsed != 3 && parsed != 4)
        return false
    step := parsed, label := name
    return true
}

; True if the strategy has at least one ActivateTimescale step with a valid value that the macro really runs
; (the lines of RecordedSteps; ExecuteStep cuts a comment first, so a commented step does not count).
TimescaleStratActivates(steps) {
    if !(steps is Array)
        return false
    for step in steps {
        ; PlayStrategy tests UpgradeTower( and SetDJTrack( on the RAW line, comment included, and runs that step instead:
        ; "ActivateTimescale(2x) ; UpgradeTower(A)" buys an upgrade and never reaches ActivateTimescale.
        if TimescaleRawTakenByOtherStep(String(step))
            continue
        line := Trim(RegExReplace(String(step), "\s*;.*$", ""))
        if (TimescaleParseActivate(line, &value) && TimescaleActivateTarget(value))
            return true
    }
    return false
}

; True if PlayStrategy (Main.ahk) would run the raw line as an UpgradeTower or a SetDJTrack step (same expressions as there).
TimescaleRawTakenByOtherStep(line) {
    if RegExMatch(line, "i)UpgradeTower\s*\(\s*([^,]+?)\s*(?:,\s*(false|true)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?\s*\)")
        return true
    return RegExMatch(line, "i)SetDJTrack\s*\(\s*([^\s,)]+)\s*\)") > 0
}

; ---------------------------------------------------------------------------------------------------------------------
; Reading the speed button.
; The reader of the real button is OFF until it is checked in the game: while this is false TimescaleReadButton()
; (Main.ahk) returns -1 ("not read") and every speed change works blind, exactly as before.
; Why it is off: the screenshots of the user show the button (about x 612-676, y 932-1002 on the 1920x1009 base, label
; centered at 650,988) locked (grey, no ticket) and at 0.5x, but the crops of 0x, 1x, 1.5x and 2x are still missing, so the
; colours and the OCR of those labels have not been seen. Turn it on only after checking all five states in the game.
global TIMESCALE_READ_VERIFIED := false

; What the reader returns besides the steps 0..4: -1 = could not read, TIMESCALE_LOCKED = the button is locked (no ticket).
global TIMESCALE_LOCKED := -2

; Text of the button as the OCR gives it -> step 0..4, or -1 when it is not sure. Accepted: x0, x0.5, x1, x1.5, x2 with any
; case, spaces, a multiplication sign, a comma for the point and the usual OCR slips (l, I, | for 1; o, O for 0).
; Anything else is -1: a text cut at the point ("x1.") is never read as x1, and "xos" (what the OCR gives for a grey button)
; is not a speed.
TimescaleReadStepFromText(text) {
    if !(text is String)
        return -1
    t := StrLower(text)
    t := StrReplace(t, Chr(0xD7), "x")
    t := RegExReplace(t, "\s+", "")
    if (SubStr(t, 1, 1) != "x")
        return -1
    body := StrReplace(SubStr(t, 2), ",", ".")
    body := RegExReplace(body, "[il|!]", "1")
    body := StrReplace(body, "o", "0")
    switch body {
        case "0":
            return 0
        case "0.5":
            return 1
        case "1":
            return 2
        case "1.5":
            return 3
        case "2":
            return 4
    }
    return -1
}

; Colour of the button body (0xRRGGBB) -> "green" (ticket active, 0.5x-2x; about 0x4BC85D), "yellow" (0x, pause),
; "gray" (locked) or "" (anything else). The limits are an estimate from screenshots.
TimescaleClassifyColor(rgb) {
    if !IsInteger(rgb)
        return ""
    r := (rgb >> 16) & 0xFF, g := (rgb >> 8) & 0xFF, b := rgb & 0xFF
    hi := Max(r, g, b), lo := Min(r, g, b)
    if (hi - lo < 36)
        return "gray"
    if (g > r + 30 && g > b + 30)
        return "green"
    if (r > 170 && g > 140 && b < 110 && Abs(r - g) < 90)
        return "yellow"
    return ""
}

; True if the button already looks like an active ticket (green with a strong g, or yellow) in at least 2 of its 3 colour
; samples (0xRRGGBB). It needs no reader: the macro uses it to not press a button that was activated by hand. The strong
; green (g >= 150 and g - max(r, b) >= 70; the active green is about 0x4BC85D) keeps the locked grey and its tints out.
TimescaleLooksActive(samples) {
    if !(samples is Array) || samples.Length < 3
        return false
    hits := 0
    for rgb in samples {
        if !IsInteger(rgb)
            continue
        r := (rgb >> 16) & 0xFF, g := (rgb >> 8) & 0xFF, b := rgb & 0xFF
        if ((g >= 150 && g - Max(r, b) >= 70) || TimescaleClassifyColor(rgb) = "yellow")
            hits += 1
    }
    return hits >= 2
}

; Joins what the colour says with what the OCR read (textStep, -1 when it read nothing sure): grey = locked whatever the OCR
; says; yellow = 0x (the OCR may read nothing, or 0); green = the OCR step 1..4. A colour and a text that disagree, or an
; unknown colour, are -1.
TimescaleReadCombine(color, textStep) {
    if (color = "gray")
        return TIMESCALE_LOCKED
    if (color = "yellow")
        return (textStep = -1 || textStep = 0) ? 0 : -1
    if (color = "green")
        return (IsInteger(textStep) && textStep >= 1 && textStep <= 4) ? textStep : -1
    return -1
}

; ---------------------------------------------------------------------------------------------------------------------
; Confirmed speed change. Pure: the reader and the clicker come from the caller (Main.ahk gives the real ones, the tests a
; fake button), so nothing here touches the screen.
; io is a Map with: "read" () -> step 0..4, TIMESCALE_LOCKED or -1 (could not read); "click" () -> false to stop (window
; lost, F2); optional "step" (newStep) called every time the tracked step changes (-1 = the button reads locked),
; "sleep" (ms) and "log" (text).
; Behaviour: read before the first click (what is read wins over what was counted); one click; confirm that the reading is the
; expected next step within about 600 ms; no change = one retry, then give up; another value = recalculate from it; at most
; maxClicks clicks in total; ending at 0x without wanting it = try to leave within the cap and say so. If the first reading
; is -1 the whole change is blind: the clicks are counted, with a 100 ms wait after each (the old behaviour).
; Returns { step, clicks, ok, aborted, stalled, capped, paused, blind, corrected, locked }.
TimescaleChangeSpeed(target, counted, io, maxClicks := 10) {
    res := {step: counted, clicks: 0, ok: false, aborted: false, stalled: false, capped: false, paused: false, blind: true,
        corrected: false, locked: false}
    if (!IsInteger(counted) || counted < 0 || counted > 4 || !IsInteger(target) || target < 0 || target > 4)
        return res
    step := counted
    first := TimescaleSafeRead(io)
    if (first = TIMESCALE_LOCKED)
        first := TimescaleConfirmLocked(io)
    if (first = TIMESCALE_LOCKED) {
        res.locked := true, res.step := -1
        TimescaleIoLog(io, "Timescale button reads locked (no ticket active): not clicking")
        TimescaleIoStep(io, -1)
        return res
    }
    canRead := first >= 0
    if (canRead) {
        res.blind := false
        if (first != step) {
            TimescaleIoLog(io, "Timescale button shows " TimescaleStepLabel(first) " but the macro had counted " TimescaleStepLabel(step) ": using the reading")
            step := first, res.step := step, res.corrected := true
            TimescaleIoStep(io, step)
        }
    }
    Loop 2 {
        stuck := 0
        retried := false
        while (true) {
            if (step = target) {
                res.ok := true
                break
            }
            if (res.clicks >= maxClicks) {
                res.capped := true
                TimescaleIoLog(io, "Timescale: click limit (" maxClicks ") reached")
                break
            }
            if (TimescaleIoClick(io) != true) {
                res.aborted := true
                break
            }
            res.clicks += 1
            expected := Mod(step + 1, 5)
            if (!canRead) {
                step := expected, res.step := step
                TimescaleIoStep(io, step)
                TimescaleIoSleep(io, 100)
                continue
            }
            seen := TimescaleConfirmRead(io, step)
            ; After a retry a late click may still land: only a reading that stays the same is believed.
            if (seen >= 0 && seen != step && retried) {
                steady := TimescaleStableRead(io, seen)
                if (steady != seen)
                    TimescaleIoLog(io, "Timescale button kept moving after the retry: now " TimescaleStepLabel(steady))
                seen := steady
            }
            if (seen = -1 || seen = expected) {
                step := expected, stuck := 0, retried := false
            } else if (seen = step) {
                stuck += 1
                if (stuck >= 2) {
                    res.stalled := true
                    TimescaleIoLog(io, "Timescale button did not change after two clicks (still " TimescaleStepLabel(step) ")")
                    break
                }
                TimescaleIoLog(io, "Timescale click had no effect: retrying once")
                retried := true
                continue
            } else {
                TimescaleIoLog(io, "Timescale button shows " TimescaleStepLabel(seen) " (expected " TimescaleStepLabel(expected) "): recalculating")
                step := seen, stuck := 0, retried := false
            }
            res.step := step
            TimescaleIoStep(io, step)
        }
        paused := (step = 0 && target != 0 && !res.ok)
        if (paused)
            TimescaleIoLog(io, "Timescale stopped at 0x (the game is paused)")
        if (!paused || res.aborted || res.clicks >= maxClicks || A_Index = 2) {
            res.paused := paused
            break
        }
        res.stalled := false
    }
    return res
}

; Waits (6 x 100 ms) for the button to show something other than the step it had: returns that reading, the old step if it
; never changed, or -1 if it could not be read during the whole window (the caller then counts the click). A reading of -1 or
; of a locked button does not end the wait early: the screen may just be catching up with the click.
TimescaleConfirmRead(io, step) {
    seenAny := false
    Loop 6 {
        TimescaleIoSleep(io, 100)
        v := TimescaleSafeRead(io)
        if (v < 0)
            continue
        seenAny := true
        if (v != step)
            return v
    }
    return seenAny ? step : -1
}

; A reading that has to hold: the same value three times, 400 ms apart (the same one that was just seen counts as the first).
; Returns it, or the last different value if it moved again; -1/locked readings end the wait and keep the last good one.
TimescaleStableRead(io, first) {
    last := first, same := 1
    Loop 8 {
        TimescaleIoSleep(io, 400)
        v := TimescaleSafeRead(io)
        if (v < 0)
            return last
        if (v = last) {
            same += 1
            if (same >= 3)
                return last
        } else {
            last := v, same := 1
        }
    }
    return last
}

; The button read as locked once: two more readings, 500 ms apart, must also be locked. Returns TIMESCALE_LOCKED, or the first
; reading that was not (a speed or -1).
TimescaleConfirmLocked(io) {
    Loop 2 {
        TimescaleIoSleep(io, 500)
        v := TimescaleSafeRead(io)
        if (v != TIMESCALE_LOCKED)
            return v
    }
    return TIMESCALE_LOCKED
}

; One reading of the reader: an integer 0..4, TIMESCALE_LOCKED, or -1 (no reader, an error or a strange value).
TimescaleSafeRead(io) {
    if !io.Has("read")
        return -1
    try {
        v := io["read"]()
    } catch {
        return -1
    }
    if (IsInteger(v) && (v = TIMESCALE_LOCKED || (v >= 0 && v <= 4)))
        return Integer(v)
    return -1
}

TimescaleIoClick(io) {
    if !io.Has("click")
        return false
    return io["click"]()
}

TimescaleIoStep(io, step) {
    if io.Has("step")
        io["step"](step)
}

TimescaleIoSleep(io, ms) {
    if io.Has("sleep")
        io["sleep"](ms)
}

TimescaleIoLog(io, text) {
    if io.Has("log")
        io["log"](text)
}
