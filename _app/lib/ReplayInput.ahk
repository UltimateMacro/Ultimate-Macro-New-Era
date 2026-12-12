#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\GameInput.ahk
#Include %A_LineFile%\..\CommandCompat.ahk
#Include %A_LineFile%\..\..\..\lib\HyperSleep.ahk

; The Click(x, y[, Right]) and Send("key", hold:=ms) steps of the Sandbox replay. Same conversion and sequence as the
; macro's ExecuteStep (Main.ahk), but every input goes through lib\GameInput.ahk (focus guard first):
;
;   Click:  macro  Click(ScaleX(x) " " ScaleY(y) " " button)       ScaleX = Round(x * clientW / 1920)
;                                                                  ScaleY = Round(y * clientH / 1009)
;           replay GameClick(sx " " sy " " button)                 same numbers, the same single Click call
;           The base is always 1920x1009 (the macro does not use the strategy size for Click).
;   Send:   macro  HoldInput(key), HyperSleep(ms), ReleaseInput(key)
;           replay GameHold(key), the same HyperSleep time, GameRelease(key) in a finally block
;
; Differences from the macro, all on the safe side and reported (never silent): a click that would land outside the
; Roblox client is refused ("click_outside_client"), a key name that could inject other keys is refused
; ("invalid_key"), and a hold longer than MaxHoldMs is refused ("hold_too_long:N>MAX"; the macro has no limit). A long
; hold is waited in chunks and the focus guard runs after each one, the last included, so losing Roblox at any point of
; the hold releases the key and ends the run with GameFocusError. Everything can be replaced by tests: ClientSize, Wait (and GameInput's emitter).

class ReplayInput {
    static ClientSize := ReplayInputDefaultClientSize
    static Wait := HyperSleep
    static MaxHoldMs := 30000
    static HoldChunkMs := 250
    static BaseWidth := 1920
    static BaseHeight := 1009

    static Reset() {
        ReplayInput.ClientSize := ReplayInputDefaultClientSize
        ReplayInput.Wait := HyperSleep
        ReplayInput.MaxHoldMs := 30000
        ReplayInput.HoldChunkMs := 250
    }
}

; [width, height] of the Roblox client area. A window that is gone is a focus error, like in GameInput.Guard.
ReplayInputDefaultClientSize(hwnd) {
    if !hwnd || !WinExist("ahk_id " hwnd)
        throw GameFocusError("roblox_closed", "The Roblox window was closed; no input was sent.")
    WinGetClientPos(, , &width, &height, "ahk_id " hwnd)
    return [width, height]
}

; The macro's ScaleX / ScaleY: Round(base * (client / reference)).
ReplayInputScale(base, client, reference) {
    return Round(base * (client / reference))
}

; Same decision as the macro: any text that contains "Right" is a right click.
ReplayInputButton(text) {
    return InStr(text, "Right") ? "Right" : "Left"
}

; Click(x, y[, Right]) -> { x, y, button } or 0 when the line is not that form. Uses the macro's own regex (the table).
ReplayInputParseClick(line) {
    row := CommandCompatFindRow("Click")
    if !IsObject(row)
        return 0
    step := CommandCompatStripComment(line)
    if !RegExMatch(step, row.regex, &m)
        return 0
    return { x: Integer(m[1]), y: Integer(m[2]), button: ReplayInputButton(m[3]) }
}

; Send("key", hold:=ms) -> { key, ms } or 0.
ReplayInputParseSend(line) {
    row := CommandCompatFindRow("Send")
    if !IsObject(row)
        return 0
    step := CommandCompatStripComment(line)
    if !RegExMatch(step, row.regex, &m)
        return 0
    return { key: m[1], ms: Integer(m[2]) }
}

; Runs the click. Returns { ok, reason, x, y }; throws GameFocusError when Roblox is not usable.
ReplayInputClick(hwnd, x, y, button := "Left") {
    size := ReplayInput.ClientSize.Call(hwnd)
    width := size[1]
    height := size[2]
    if (width < 100 || height < 100)
        return { ok: false, reason: "invalid_client_rect", x: 0, y: 0 }
    sx := ReplayInputScale(x, width, ReplayInput.BaseWidth)
    sy := ReplayInputScale(y, height, ReplayInput.BaseHeight)
    if (sx < 0 || sy < 0 || sx > width - 1 || sy > height - 1)
        return { ok: false, reason: "click_outside_client", x: sx, y: sy }
    GameClick(sx " " sy " " ReplayInputButton(button))
    return { ok: true, reason: "", x: sx, y: sy }
}

; Holds a key for `ms` milliseconds and releases it, whatever happens in between. Returns { ok, reason }; throws
; GameFocusError when Roblox is lost (the key is released first). `key` can be a list of keys: they go down in that order
; and, whatever happens, come up in that order (the macro's two-key legs of SimplicityPath).
ReplayInputSendHold(hwnd, key, ms) {
    keys := (key is Array) ? key : [key]
    if !keys.Length
        return { ok: false, reason: "invalid_key" }
    for name in keys {
        if (name = "" || StrLen(name) > 32 || RegExMatch(name, "[{}\s]|[\x00-\x1F]"))
            return { ok: false, reason: "invalid_key" }
    }
    if (ms > ReplayInput.MaxHoldMs)
        return { ok: false, reason: "hold_too_long:" ms ">" ReplayInput.MaxHoldMs }
    down := []
    try {
        for name in keys {
            GameHold(name)
            down.Push(name)
            ; a focus that comes back while a later key goes down counts too: the first key was held through it
            if (A_Index = 1)
                recovered := GameInput.RecoveredCount
        }
        remaining := ms
        while (remaining > 0) {
            chunk := Min(remaining, ReplayInput.HoldChunkMs)
            ReplayInput.Wait.Call(chunk)
            remaining -= chunk
            GameInput.Guard()
            ; the focus went away and came back while the key was down: the hold is not the time that was asked for
            if (GameInput.RecoveredCount != recovered) {
                for name in keys
                    GameRelease(name)
                return { ok: false, reason: "focus_recovered" }
            }
        }
    } finally {
        ; once any key went down, every key of the leg is released: one that was being pressed when the focus went away
        ; may have gone out without being recorded (nothing is sent if no key went down at all)
        if down.Length {
            for name in keys
                GameRelease(name)
        }
    }
    return { ok: true, reason: "" }
}
