#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\SandboxMaps.ahk

; Asks the game where a tower can be placed, point by point. With a tower of the ground in hand the game outlines it white where it
; can be placed and red where it cannot, and draws nothing where there is no map. SandboxProbeRun moves the mouse over a list of
; points WITHOUT a click or a key (GameMove is the only input) and reads the outline around the mouse at each one. The caller
; (SandboxTour) takes the tower, checks that the tour can go on and cancels the tower; this file does none of that.
;
; The answer of a point, one character: v the tower can be placed, x it cannot, n no tower showed up (no map: it cannot either),
; ? it could not be told. ui\zone-probe.js chooses the points and builds the mask from these.
;
; What is read is a square of 51 px around the mouse, taken before the mouse gets there and again after, because only the pixels
; that are NEW count (a snowy map is nearly white without any tower). The tower that was on the screen before must be more than
; 64 px away, and so must the keys that the game writes beside it: when the next point is not that far the mouse first goes to the far
; side of the client, half way down.

; Ends a run with a code: coord_mode, client_size, client_scale or point_outside. Nothing was sent when it comes before the first move.
class SandboxProbeError extends Error {
    __New(code, message) {
        super.__New(message)
        this.code := code
    }
}

; Replaceable by tests, like the pieces of GameInput. The waits are the ones of SandboxMaps and the caller passes its own check in opts
; (SandboxProbeRun), so that the stop keys and the loss of focus can cut a run. The clock is not the one of SandboxMaps: A_TickCount
; moves in steps of 15 to 16 ms, too coarse to tell two readings that are one frame apart.
class SandboxProbe {
    static Open := SandboxProbeOpen         ; () => session: the resources of a run, made once
    static Close := SandboxProbeClose       ; (session): frees them; it may be called with a half built one
    static Grab := SandboxProbeGrab         ; (session, x, y, w, h) => Buffer of w * h BGRA pixels of the client, 4 bytes each
    static Clock := SandboxProbeClock       ; () => ms
    static Mouse := SandboxProbeMouse       ; () => [x, y]: where the mouse is, in client pixels (CoordMode Client)

    static Reset() {
        SandboxProbe.Open := SandboxProbeOpen
        SandboxProbe.Close := SandboxProbeClose
        SandboxProbe.Grab := SandboxProbeGrab
        SandboxProbe.Clock := SandboxProbeClock
        SandboxProbe.Mouse := SandboxProbeMouse
    }
}

; Times in ms and sizes in px. half: the square read is 2 * half + 1 wide. apart: a tower closer than this to the box shows in it.
; minWait: after the mouse arrives the game has not drawn yet; the colour of an outline was seen to change up to two frames late, so
; nothing is read before two frames (34 ms). settle: two readings that agree must be at least two frames apart. settleFree: the same for
; a white outline, but longer: the waits are fixed ms made for 60 fps, and at 30 fps or after a hitch two frames are ~67 ms, so
; the white of the point before could still be showing. A false v frees a path where a tower cannot go; a false x only loses a point.
; tallest, shortest:
; the sizes of the client that the measures hold for (the box, the outline and the thresholds are in pixels of a client 1009 high). lowest, highest, factor, memory: the time to
; wait for an outline that does not come is this many times the slowest of the last `memory` that did come, between lowest and highest. extra: the longest a reading that is still agreeing may take
; past that time (settleFree and two more readings, so that a white seen just before the time can still be confirmed).
SandboxProbeLimits() {
    static limits := { half: 25, apart: 64, minWait: 34, settle: 34, settleFree: 100, shortest: 900, tallest: 1200, lowest: 120, highest: 400, factor: 3, memory: 20, extra: 168 }
    return limits
}

; The thresholds of SandboxProbeRead, for a full square. An outline has 170 to 260 white pixels or 226 to 264 red ones. max: more than
; any outline has. busy: a ground that has this many white or red pixels by itself (snow, a red floor, a fog that brightens) cannot
; be read by counting colours. ui\zone-probe.js (BUSY) skips such points from the capture without a tower; the same count is made here
; on the square before the mouse arrives.
SandboxProbeColors() {
    static colors := { white: 235, redMin: 200, redOther: 70, sure: 60, none: 25, ratio: 3, max: 300, busy: 80 }
    return colors
}

SandboxProbeClock() {
    static frequency := SandboxProbeFrequency()
    count := 0
    DllCall("QueryPerformanceCounter", "Int64*", &count)
    return count * 1000 / frequency
}

SandboxProbeFrequency() {
    frequency := 0
    DllCall("QueryPerformanceFrequency", "Int64*", &frequency)
    return frequency
}

; --- one run ---

;   points    [[x, y], ...] in client pixels; a third value in a point (a second look at it) makes it wait for an outline as long as
;             it ever does
;   expected  [width, height] of the client that the points were made for. The run stops with an error if the client is not that
;             one (also later), or if it is not between 900 and 1200 px high, or if a point is not inside it. Nothing is cut or moved
;   opts      { check: () => throws when the run cannot go on (default: Roblox must exist and be in front),
;               seen: a list of SandboxProbeSeen() that the tour keeps from one run to the next (how long an outline took to show) }
; Answers a string with one character per point. Whatever ends the run (an exception included) frees what it took. If the mouse is
; not where it was sent (the user moved it) it throws a GameFocusError, like the loss of the focus.
SandboxProbeRun(points, expected, opts := 0) {
    check := (IsObject(opts) && opts.HasProp("check")) ? opts.check : SandboxProbeCheck
    seen := (IsObject(opts) && opts.HasProp("seen")) ? opts.seen : []
    if (SandboxMaps.MouseMode.Call() != "Client")
        throw SandboxProbeError("coord_mode", "CoordMode of the mouse must be Client to probe the map; nothing was sent.")
    size := SandboxProbeSize(expected)
    session := SandboxProbe.Open.Call()
    try {
        answers := ""
        for point in points {
            check.Call()
            SandboxProbeSize(expected)
            answers .= SandboxProbePoint(session, point, size, seen, check)
        }
        return answers
    } finally {
        SandboxProbe.Close.Call(session)
    }
}

; The client as it is now, if it is the one that was expected and of a size that the measures hold for.
SandboxProbeSize(expected) {
    limits := SandboxProbeLimits()
    size := GameInput.ClientSize.Call()
    if (size[1] != expected[1] || size[2] != expected[2])
        throw SandboxProbeError("client_size", "The Roblox client is " size[1] "x" size[2] " and the points were made for " expected[1] "x" expected[2] ". Leave the window as it was; nothing was read.")
    if (size[2] < limits.shortest || size[2] > limits.tallest)
        throw SandboxProbeError("client_scale", "The Roblox client is " size[2] " px high: the probe holds for clients between " limits.shortest " and " limits.tallest ". Nothing was read.")
    return size
}

; A new list for the times that outlines took to show up; keep it between runs of one tour.
SandboxProbeSeen() {
    return []
}

SandboxProbeMouse() {
    MouseGetPos(&x, &y)
    return [x, y]
}

; The mouse must still be where the probe sent it (2 px of slack): an answer read with the user moving it is not an answer.
SandboxProbeAt(x, y) {
    at := SandboxProbe.Mouse.Call()
    if (Abs(at[1] - x) > 2 || Abs(at[2] - y) > 2)
        throw GameFocusError("roblox_not_active", "The mouse was moved while the probe was reading; the probe stopped.")
}

SandboxProbeCheck() {
    if !GameInput.WindowExists.Call()
        throw GameFocusError("roblox_closed", "The Roblox window was closed; the probe stopped.")
    if !GameInput.IsActive.Call()
        throw GameFocusError("roblox_not_active", "Roblox is not the active window; the probe stopped.")
}

SandboxProbeWait(ms, check) {
    check.Call()
    if (ms > 0)
        SandboxMaps.Delay.Call(ms)
}

; How long to wait for an outline: sized by the slowest that showed up lately on this computer.
SandboxProbeDeadline(seen) {
    limits := SandboxProbeLimits()
    if !seen.Length
        return limits.highest
    slowest := 0
    from := Max(1, seen.Length - limits.memory + 1)
    loop seen.Length - from + 1
        slowest := Max(slowest, seen[from + A_Index - 1])
    return Max(limits.lowest, Min(limits.highest, limits.factor * slowest))
}

; Where the mouse waits for the tower to leave a square: the far side, half way down. The corners are over the interface of the match
; (Return to Lobby, the version) and so are the middle of the top and of the bottom.
SandboxProbeFar(x, y, size) {
    left := [Round(size[1] * 0.03), Round(size[2] * 0.5)]
    right := [Round(size[1] * 0.97), Round(size[2] * 0.5)]
    return (x - left[1]) ** 2 > (x - right[1]) ** 2 ? left : right
}

; Whether the square read at (x, y) touches the keys that the game writes beside the tower of the point before (px, py): 13 to 104 px
; to its right and 26 to 150 below, in units of height / 1009 (the rectangle of keysShown in ui\build-zones.js). That menu darkens what
; is behind it, so a square under it is not the same before and after the menu goes away.
SandboxProbeMenuReaches(px, py, x, y, height) {
    s := height / 1009
    left := px + Round(13 * s)
    right := px + Round(104 * s) - 1
    top := py + Round(26 * s)
    bottom := py + Round(150 * s) - 1
    half := SandboxProbeLimits().half
    return x + half >= left && x - half <= right && y + half >= top && y - half <= bottom
}

SandboxProbePoint(session, point, size, seen, check) {
    limits := SandboxProbeLimits()
    x := Round(point[1])
    y := Round(point[2])
    if (x < 0 || y < 0 || x >= size[1] || y >= size[2])
        throw SandboxProbeError("point_outside", "The point (" x "," y ") is outside the Roblox client (" size[1] "x" size[2] "); nothing was moved.")
    again := point.Length >= 3 && point[3]
    last := GameInput.Pointer
    ; no known pointer: the real cursor may be next to the point, and its tower would already be in the first square
    ; the tower of the point before, or the keys of the game beside it, would be in the square
    if (!IsObject(last) || (last.x - x) ** 2 + (last.y - y) ** 2 <= limits.apart ** 2 || SandboxProbeMenuReaches(last.x, last.y, x, y, size[2])) {
        far := SandboxProbeFar(x, y, size)
        GameMove(far[1], far[2], 0)
        SandboxProbeSleep(SandboxProbe.Clock.Call(), limits.minWait, check)
    }
    ; the square, cut where the client ends
    left := Max(0, x - limits.half)
    top := Max(0, y - limits.half)
    box := [left, top, Min(size[1] - 1, x + limits.half) - left + 1, Min(size[2] - 1, y + limits.half) - top + 1]
    before := SandboxProbe.Grab.Call(session, box[1], box[2], box[3], box[4])
    ; doubtful from the start: no time is spent there and the mouse stays where it was
    if SandboxProbeBusy(before, [box[3], box[4]])
        return "?"
    GameMove(x, y, 0)
    moved := SandboxProbe.Clock.Call()
    SandboxProbeSleep(moved, limits.minWait, check)
    deadline := again ? limits.highest : SandboxProbeDeadline(seen)
    candidate := ""
    since := 0
    first := -1
    mixed := false
    loop {
        check.Call()
        began := SandboxProbe.Clock.Call()
        reading := SandboxProbeRead(before, SandboxProbe.Grab.Call(session, box[1], box[2], box[3], box[4]), [box[3], box[4]])
        now := SandboxProbe.Clock.Call()
        if (reading = "v" || reading = "x") {
            if (first < 0)
                first := began - moved
            if (reading = candidate && began - since >= (reading = "v" ? limits.settleFree : limits.settle)) {
                SandboxProbeAt(x, y)
                seen.Push(first)
                return reading
            }
            if (reading != candidate) {
                candidate := reading
                since := began
            }
        } else {
            candidate := ""
            if (reading = "?")
                mixed := true
        }
        waited := now - moved
        if (waited >= deadline + limits.extra || (waited >= deadline && candidate = ""))
            break
        SandboxProbeSleep(began, limits.settle, check)
    }
    SandboxProbeAt(x, y)
    return (first >= 0 || mixed) ? "?" : "n"
}

; Waits until `ms` have passed since `start`, looking at the check on the way.
SandboxProbeSleep(start, ms, check) {
    loop {
        rest := ms - (SandboxProbe.Clock.Call() - start)
        if (rest <= 0)
            return
        SandboxProbeWait(Max(1, rest), check)
    }
}
; --- the reading ---

; v, x, n or ? from two squares of BGRA pixels (the one before the tower came and the one after), `size` = [w, h] or the side.
; Only pixels that are white (all channels above 235) or red (r above 200, g and b below 70) now and were not before count.
; ? when the ground already had 80 white or red pixels (kept) or more than 300 of one colour are new. x: at least 60 red and more
; than three times the white; v: the other way round; n: neither reaches 25; ? otherwise. A square cut
; by the border of the client is smaller, so the numbers are scaled by its area (a full square is 51 x 51).
SandboxProbeRead(before, after, size) {
    static full := (SandboxProbeLimits().half * 2 + 1) ** 2
    colors := SandboxProbeColors()
    count := IsObject(size) ? size[1] * size[2] : size * size
    white := colors.white
    redMin := colors.redMin
    redOther := colors.redOther
    reds := 0
    whites := 0
    keptReds := 0
    keptWhites := 0
    offset := 0
    loop count {
        c := NumGet(after, offset, "UInt") & 0xFFFFFF
        if ((c & 0xE0E0E0) = 0xE0E0E0) {
            if ((c & 0xFF) > white && ((c >> 8) & 0xFF) > white && (c >> 16) > white) {
                p := NumGet(before, offset, "UInt") & 0xFFFFFF
                if !((p & 0xFF) > white && ((p >> 8) & 0xFF) > white && (p >> 16) > white)
                    whites += 1
                else
                    keptWhites += 1
            }
        } else if ((c >> 16) > redMin && (c & 0xFF) < redOther && ((c >> 8) & 0xFF) < redOther) {
            p := NumGet(before, offset, "UInt") & 0xFFFFFF
            if !((p >> 16) > redMin && (p & 0xFF) < redOther && ((p >> 8) & 0xFF) < redOther)
                reds += 1
            else
                keptReds += 1
        }
        offset += 4
    }
    share := Min(1, count / full)
    if (keptReds >= colors.busy * share || keptWhites >= colors.busy * share || reds > colors.max * share || whites > colors.max * share)
        return "?"
    sure := colors.sure * share
    if (reds >= sure && reds > colors.ratio * whites)
        return "x"
    if (whites >= sure && whites > colors.ratio * reds)
        return "v"
    if (reds < colors.none * share && whites < colors.none * share)
        return "n"
    return "?"
}

; True when the square already has the white or red of an outline by itself: nothing can be told there by counting colours.
SandboxProbeBusy(img, size) {
    colors := SandboxProbeColors()
    count := IsObject(size) ? size[1] * size[2] : size * size
    white := colors.white
    redMin := colors.redMin
    redOther := colors.redOther
    limit := colors.busy * Min(1, count / (SandboxProbeLimits().half * 2 + 1) ** 2)
    reds := 0
    whites := 0
    offset := 0
    loop count {
        c := NumGet(img, offset, "UInt") & 0xFFFFFF
        if ((c & 0xE0E0E0) = 0xE0E0E0) {
            if ((c & 0xFF) > white && ((c >> 8) & 0xFF) > white && (c >> 16) > white)
                whites += 1
        } else if ((c >> 16) > redMin && (c & 0xFF) < redOther && ((c >> 8) & 0xFF) < redOther)
            reds += 1
        offset += 4
    }
    return whites >= limit || reds >= limit
}

; --- the screen ---

; A device context of the screen and a bitmap of the biggest square to copy it into, once for the whole run. The timer of Windows
; goes to 1 ms for the run: a wait of one frame is otherwise two.
SandboxProbeOpen() {
    side := SandboxProbeLimits().half * 2 + 1
    session := { screen: 0, memory: 0, bitmap: 0, previous: 0, bits: 0, side: side, period: false }
    try {
        info := Buffer(40, 0)    ; BITMAPINFOHEADER: 32 bits, the first row on top
        NumPut("UInt", 40, "Int", side, "Int", -side, "UShort", 1, "UShort", 32, info)
        if !(session.screen := DllCall("GetDC", "Ptr", 0, "Ptr"))
            throw Error("The screen could not be opened for reading.")
        if !(session.memory := DllCall("CreateCompatibleDC", "Ptr", session.screen, "Ptr"))
            throw Error("The screen could not be opened for reading.")
        bits := 0
        session.bitmap := DllCall("CreateDIBSection", "Ptr", session.screen, "Ptr", info, "UInt", 0, "Ptr*", &bits, "Ptr", 0, "UInt", 0, "Ptr")
        session.bits := bits
        if (!session.bitmap || !session.bits)
            throw Error("The screen could not be opened for reading.")
        if !(session.previous := DllCall("SelectObject", "Ptr", session.memory, "Ptr", session.bitmap, "Ptr"))
            throw Error("The screen could not be opened for reading.")
        session.period := DllCall("winmm\timeBeginPeriod", "UInt", 1, "UInt") = 0
    } catch as err {
        SandboxProbeClose(session)
        throw err
    }
    return session
}

; Idempotent: what is already free is skipped.
SandboxProbeClose(session) {
    if !IsObject(session)
        return
    if session.period {
        DllCall("winmm\timeEndPeriod", "UInt", 1)
        session.period := false
    }
    if session.previous {
        DllCall("SelectObject", "Ptr", session.memory, "Ptr", session.previous)
        session.previous := 0
    }
    if session.bitmap {
        DllCall("DeleteObject", "Ptr", session.bitmap)
        session.bitmap := 0
    }
    if session.memory {
        DllCall("DeleteDC", "Ptr", session.memory)
        session.memory := 0
    }
    if session.screen {
        DllCall("ReleaseDC", "Ptr", 0, "Ptr", session.screen)
        session.screen := 0
    }
}

; The square (x, y, w, h) of the client, as it is on the screen now. The client rectangle is read every time: the window may move.
SandboxProbeGrab(session, x, y, w, h) {
    rect := SandboxMaps.ClientRect.Call()
    if !DllCall("BitBlt", "Ptr", session.memory, "Int", 0, "Int", 0, "Int", w, "Int", h, "Ptr", session.screen,
        "Int", rect[1] + x, "Int", rect[2] + y, "UInt", 0x00CC0020)
        throw Error("The screen could not be read.")
    DllCall("GdiFlush")
    out := Buffer(w * h * 4)
    if (w = session.side) {
        DllCall("RtlMoveMemory", "Ptr", out, "Ptr", session.bits, "UPtr", w * h * 4)
    } else {
        loop h
            DllCall("RtlMoveMemory", "Ptr", out.Ptr + (A_Index - 1) * w * 4, "Ptr", session.bits + (A_Index - 1) * session.side * 4, "UPtr", w * 4)
    }
    return out
}
