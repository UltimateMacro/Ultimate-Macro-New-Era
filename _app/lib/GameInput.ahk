; Input toward Roblox with a focus guard. Every Click / MouseMove / Send goes through one of the Game* functions,
; and each call first checks that the Roblox window still exists and is the active one. If it is not active it makes
; one ActivateRoblox attempt (<= 1 s) and logs FOCUS_RECOVERED; if that fails it throws GameFocusError and sends
; nothing. Releasing keys and buttons never goes through the guard: it is always emitted.
;
; The emitter, the window checks and the log are replaceable (GameInput.Emitter, .WindowExists, .IsActive,
; .Recover, .Log) so tests run without touching the keyboard, the mouse or any window. Keys held with GameHold are
; tracked by lib\SafeExit.ahk (its Sender is replaceable too).

#Include %A_LineFile%\..\..\..\lib\Gdip_All.ahk
#Include %A_LineFile%\..\..\..\lib\SafeExit.ahk
#Include %A_LineFile%\..\..\..\lib\Roblox.ahk

; reason: "roblox_not_active" or "roblox_closed".
class GameFocusError extends Error {
    __New(reason, message) {
        super.__New(message)
        this.reason := reason
    }
}

; A click that cannot be aimed safely. reason: "no_pointer_target" (nothing was moved to yet) or "click_outside_client".
class GameInputError extends Error {
    __New(reason, message) {
        super.__New(message)
        this.reason := reason
    }
}

class GameInput {
    static Emitter := GameInputDefaultEmit
    static WindowExists := GameInputDefaultExists
    static IsActive := IsRobloxActive
    static Recover := ActivateRoblox
    static ClientSize := GameInputDefaultClientSize
    static Log := 0
    static RecoveredCount := 0
    static HeldButtons := Map()
    static Pointer := 0            ; { x, y } of the last point GameInput moved the mouse to (client coordinates), 0 = unknown
    static WatchTimer := 0
    static WatchMisses := 0

    ; Back to the real thing (also forgets held buttons and the recovery count).
    static Reset() {
        GameInput.StopWatch()
        GameInput.Emitter := GameInputDefaultEmit
        GameInput.WindowExists := GameInputDefaultExists
        GameInput.IsActive := IsRobloxActive
        GameInput.Recover := ActivateRoblox
        GameInput.ClientSize := GameInputDefaultClientSize
        GameInput.Log := 0
        GameInput.RecoveredCount := 0
        GameInput.HeldButtons := Map()
        GameInput.Pointer := 0
    }

    ; Throws GameFocusError unless Roblox exists and is (or just became) the active window.
    static Guard() {
        if !GameInput.WindowExists.Call()
            throw GameFocusError("roblox_closed", "The Roblox window was closed; no input was sent.")
        if GameInput.IsActive.Call()
            return
        ; The recovery is only believed when Roblox really is the active window afterwards.
        if (GameInput.Recover.Call() && GameInput.IsActive.Call()) {
            GameInput.RecoveredCount += 1
            GameInput.Note("FOCUS_RECOVERED Roblox was not the active window; it was activated before sending input.")
            return
        }
        if !GameInput.WindowExists.Call()
            throw GameFocusError("roblox_closed", "The Roblox window was closed; no input was sent.")
        throw GameFocusError("roblox_not_active", "Roblox is not the active window and could not be brought to the front; no input was sent.")
    }

    ; Calls onGone() once when the Roblox window has been missing for `misses` checks in a row (one every periodMs). Runs
    ; from a timer, so it also fires while the script waits inside a loop that swallows errors; the misses guard against a
    ; window that is only briefly unavailable.
    static Watch(onGone, periodMs := 500, misses := 3) {
        GameInput.StopWatch()
        GameInput.WatchMisses := 0
        tick := GameInputWatchTick.Bind(onGone, misses)
        GameInput.WatchTimer := tick
        SetTimer(tick, periodMs)
    }

    static StopWatch() {
        if GameInput.WatchTimer {
            SetTimer(GameInput.WatchTimer, 0)
            GameInput.WatchTimer := 0
        }
    }

    static Note(text) {
        if GameInput.Log
            try GameInput.Log.Call(text)
    }

    static Emit(kind, args) {
        GameInput.Emitter.Call(kind, args)
    }

    ; Remembers where the mouse went: GameMove(x, y, speed [, "R"]) and every click that carries coordinates.
    static TrackMove(x, y, relative := false) {
        if !IsNumber(x) || !IsNumber(y) {
            GameInput.Pointer := 0
            return
        }
        if relative {
            if IsObject(GameInput.Pointer)
                GameInput.Pointer := { x: GameInput.Pointer.x + x, y: GameInput.Pointer.y + y }
            return
        }
        GameInput.Pointer := { x: Number(x), y: Number(y) }
    }

    ; [x, y] where a click without coordinates goes: the last point GameInput moved to, never the place the cursor
    ; happens to be (the user may have moved it). Refused when there is none or when it is outside the Roblox client.
    static PointerTarget() {
        p := GameInput.Pointer
        if !IsObject(p)
            throw GameInputError("no_pointer_target", "A click without coordinates needs a point the mouse was moved to first; no click was sent.")
        size := GameInput.ClientSize.Call()
        x := Round(p.x)
        y := Round(p.y)
        if (x < 0 || y < 0 || x >= size[1] || y >= size[2])
            throw GameInputError("click_outside_client", "The click point (" x "," y ") is outside the Roblox client (" size[1] "x" size[2] "); no click was sent.")
        return [x, y]
    }

    ; Click(...) arguments with the point filled in. Coordinates given: unchanged (and remembered).
    static ResolveClick(args) {
        if args.Length {
            first := args[1]
            if IsNumber(first) && args.Length >= 2 && IsNumber(args[2]) {
                GameInput.TrackMove(args[1], args[2])
                return args
            }
            if (first is String) && RegExMatch(first, "^\s*(-?\d+(?:\.\d+)?)[\s,]+(-?\d+(?:\.\d+)?)", &m) {
                GameInput.TrackMove(m[1], m[2])
                return args
            }
            if (first is String) && RegExMatch(first, "i)\b(?:Down|Up)\b")
                return args
        }
        target := GameInput.PointerTarget()
        button := (args.Length && (args[1] is String)) ? Trim(args[1]) : ""
        return [target[1] " " target[2] (button != "" ? " " button : "")]
    }

    ; MouseClick(WhichButton, X, Y, ...) arguments with the point filled in.
    static ResolveMouseClick(args) {
        if (args.Length >= 3 && IsNumber(args[2]) && IsNumber(args[3])) {
            GameInput.TrackMove(args[2], args[3])
            return args
        }
        target := GameInput.PointerTarget()
        return [args.Length ? args[1] : "Left", target[1], target[2]]
    }
}

GameInputWatchTick(onGone, misses) {
    if GameInput.WindowExists.Call() {
        GameInput.WatchMisses := 0
        return
    }
    GameInput.WatchMisses += 1
    if (GameInput.WatchMisses >= misses) {
        GameInput.StopWatch()
        onGone.Call()
    }
}

; [width, height] of the Roblox client. A Roblox that is gone is a focus error, like in Guard.
GameInputDefaultClientSize() {
    hwnd := GetRobloxHWND()
    if !hwnd
        throw GameFocusError("roblox_closed", "The Roblox window was closed; no input was sent.")
    try {
        WinGetClientPos(, , &width, &height, "ahk_id " hwnd)
    } catch TargetError {
        throw GameFocusError("roblox_closed", "The Roblox window was closed; no input was sent.")
    }
    return [width, height]
}

GameInputDefaultEmit(kind, args) {
    switch kind {
        case "Click":
            Click(args*)
        case "MouseClick":
            MouseClick(args*)
        case "MouseMove":
            MouseMove(args*)
        case "Send":
            Send(args*)
        case "SendEvent":
            SendEvent(args*)
        default:
            throw ValueError("Unknown input kind: " kind)
    }
}

GameInputDefaultExists() {
    return RobloxTopHwnd() ? true : false
}

; --- guarded input: same arguments and semantics as the built-in of the same name ---

; A click without coordinates goes to the last point GameMove moved to (checked against the client), never to the cursor.
GameClick(args*) {
    GameInput.Guard()
    GameInput.Emit("Click", GameInput.ResolveClick(args))
}

GameMouseClick(args*) {
    GameInput.Guard()
    GameInput.Emit("MouseClick", GameInput.ResolveMouseClick(args))
}

GameMove(args*) {
    GameInput.Guard()
    GameInput.Emit("MouseMove", args)
    if (args.Length >= 2)
        GameInput.TrackMove(args[1], args[2], args.Length >= 4 && (args[4] is String) && StrUpper(args[4]) = "R")
}

GameSend(args*) {
    GameInput.Guard()
    GameInput.Emit("Send", args)
}

GameSendEvent(args*) {
    GameInput.Guard()
    GameInput.Emit("SendEvent", args)
}

; --- keys held down: the "down" is guarded and registered (SafeExit); the "up" is never guarded ---

GameHold(name, mode := "Event") {
    GameInput.Guard()
    HoldInput(name, mode)
}

; Always emitted, never throws. true when the "up" went out.
GameRelease(name, mode := "Event") {
    try {
        ReleaseInput(name, mode)
        return true
    } catch {
        return false
    }
}

; --- mouse buttons held down (Click "Right Down" / "Right Up") ---

; Registered BEFORE the Down goes out: if the emission fails half-way the button is still on the list of what must be
; released.
GameHoldButton(button) {
    GameInput.Guard()
    GameInput.HeldButtons[StrLower(button)] := button
    GameInput.Emit("Click", [button " Down"])
}

; Always emitted, never throws. true when the "up" went out.
GameReleaseButton(button) {
    try {
        GameInput.Emit("Click", [button " Up"])
    } catch {
        return false
    }
    key := StrLower(button)
    if GameInput.HeldButtons.Has(key)
        GameInput.HeldButtons.Delete(key)
    return true
}

; Releases every key and button still held. Idempotent; one failure does not stop the others.
GameReleaseAll() {
    pending := []
    for key, button in GameInput.HeldButtons
        pending.Push(button)
    for button in pending
        GameReleaseButton(button)
    try ReleaseAllInputs()
}
