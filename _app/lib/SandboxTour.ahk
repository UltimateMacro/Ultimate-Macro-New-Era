#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\SandboxMaps.ahk
#Include %A_LineFile%\..\SandboxProbe.ahk

; The tour of maps: load each map of the Sandbox, capture it with the camera of the macro and capture its zones, with nobody
; touching anything. The interface leads it one step at a time (GoTo, Capture, Zones); this file says which step may run, keeps
; what the steps depend on and makes sure that nothing stays held, in hand or registered, however a step or the tour ends.
; The captures themselves are the ones of the host, which hands them over as functions.
;
;   - an image is only captured right after the map it is named after was loaded, and once per load: the alignment of the camera
;     counts on a character that has just appeared and a camera that nobody turned
;   - the zones only with the camera of that capture. They never click: a click would place the tower
;   - the probe (point by point, SandboxProbe.ahk) takes the tower of a slot for the length of ONE call and always cancels it, so
;     the tower is never in hand between two calls. It needs the same camera as the zones and does not click either
;   - Roblox may be brought to the front to load a map and to cancel a tower, never during a capture (Strict). If another window
;     gets in front the step ends
;
; The codes of the answers: no_tour, busy, cancelled, focus_lost, roblox_closed and error in any step; tour_running and
; stop_key_failed in Begin; those of SandboxMapsGo in GoTo; not_loaded in Capture; bad_slot, bad_plane and not_aligned in Zones;
; bad_slot, bad_points and not_aligned in Probe, which also gives the ones of SandboxProbeError as they are (client_size,
; client_scale, point_outside and coord_mode); and the ones of the capture of the host.

; Ends a step with a code.
class SandboxTourError extends Error {
    __New(code, message) {
        super.__New(message)
        this.Code := code
    }
}

class SandboxTour {
    ; replaceable by tests; the clock and the waits are the ones of SandboxMaps
    static Go := SandboxMapsGo
    static SetKey := SandboxTourDefaultSetKey       ; (name, on): the key stops the tour
    static SetWatch := SandboxTourDefaultSetWatch   ; (on): SandboxTourWatch from time to time

    static Active := false
    static Step := ""               ; the step that is running
    static Stopped := false         ; until the tour ends no step does anything else
    static Ending := false          ; the end came during a step, which ends the tour when it gets out
    static Strict := false          ; a capture is running: nobody brings Roblox back to the front
    static At := ""                 ; the map that was just loaded, with its character and its camera untouched
    static Aligned := ""            ; the map and the movement whose capture left the camera in place (SandboxTourCameraOf)
    static InHand := ""             ; the key that cancels the tower in hand
    static LastUsed := 0
    static Prepare := 0
    static Over := 0
    static Ready := 0               ; (step) => what every step does first, after Prepare (the host closes the chat of the game)
    static ProbeSeen := 0           ; how long the outlines took to show, kept from one probe to the next (SandboxProbeSeen)

    static Reset() {
        SandboxTour.Go := SandboxMapsGo
        SandboxTour.SetKey := SandboxTourDefaultSetKey
        SandboxTour.SetWatch := SandboxTourDefaultSetWatch
        SandboxTour.Clear()
    }

    static Clear() {
        SandboxTour.Active := false
        SandboxTour.Step := ""
        SandboxTour.Stopped := false
        SandboxTour.Ending := false
        SandboxTour.Strict := false
        SandboxTour.At := ""
        SandboxTour.Aligned := ""
        SandboxTour.InHand := ""
        SandboxTour.Prepare := 0
        SandboxTour.Over := 0
        SandboxTour.Ready := 0
        SandboxTour.ProbeSeen := 0
    }
}

; Times in ms. shield: the blue shield of a character that has just appeared was seen for 8 to 10 s. paint: the game paints the
; ground little by little, in less than 1 s. appear: the tower that was taken shows up where the mouse parked; the probe waits for
; each outline by itself (120 to 400 ms), so this only covers the first one and is a fraction of paint. idle: longer than the minute that a browser may hold back the timers of a hidden page.
SandboxTourLimits() {
    static limits := { shield: 12000, take: 100, paint: 1500, appear: 200, keyDown: 60, step: 100, idle: 120000, watch: 5000, points: 400 }
    return limits
}

; The ones that stop a replay (calibration\sandbox_replay.ahk). Esc does not reach the game, where it would open the menu.
SandboxTourStopKeys() {
    return ["Esc", "F2"]
}

SandboxTourDefaultSetKey(name, on) {
    if on
        Hotkey(name, SandboxTourStopKey, "On")
    else
        Hotkey(name, "Off")
}

SandboxTourDefaultSetWatch(on) {
    SetTimer(SandboxTourWatch, on ? SandboxTourLimits().watch : 0)
}

SandboxTourStopKey(*) {
    SandboxTourStop()
}

SandboxTourDone() {
    return { ok: true, code: "", reason: "" }
}

SandboxTourFail(code, reason) {
    return { ok: false, code: code, reason: reason }
}

; --- begin, stop and end ---

;   prepare  () => the settings of the thread that is going to send input; called at the start of every step
;   over     (quiet) => the tour ended and Roblox is free; quiet = nobody asked for it
;   ready    (step) => called at the start of every step, after prepare, before anything is sent or captured (optional)
SandboxTourBegin(prepare, over, ready := 0) {
    if SandboxTour.Active
        return SandboxTourFail("tour_running", "A tour of the maps is already running.")
    SandboxTour.Clear()
    SandboxTour.Active := true
    SandboxTour.LastUsed := SandboxMaps.Clock.Call()
    try {
        for name in SandboxTourStopKeys()
            SandboxTour.SetKey.Call(name, true)
        SandboxTour.SetWatch.Call(true)
    } catch as err {
        SandboxTourFinish(true)
        return SandboxTourFail("stop_key_failed", "The keys that stop the tour (Esc and F2) could not be set, so it did not begin: " err.Message)
    }
    SandboxTour.Prepare := prepare
    SandboxTour.Over := over
    SandboxTour.Ready := ready
    return SandboxTourDone()
}

; The step that is running answers "cancelled" as soon as it can, and so does any other until the tour ends.
SandboxTourStop() {
    if SandboxTour.Active
        SandboxTour.Stopped := true
    return SandboxTourDone()
}

; Can be called at any moment and any number of times. A step that is still running waits under this call and cannot get out
; before it returns: it is only asked to, and ends the tour itself.
SandboxTourEnd(quiet := false) {
    if !SandboxTour.Active
        return SandboxTourDone()
    if (SandboxTour.Step != "") {
        SandboxTour.Stopped := true
        SandboxTour.Ending := true
        return { ok: true, code: "ending", reason: "The tour ends as soon as the step that was running gets out." }
    }
    ; read before Finish clears it: if the cancel key cannot be sent the user has to press it
    key := SandboxTour.InHand
    if !SandboxTourFinish(quiet)
        return { ok: true, code: "tower_in_hand", reason: "A tower may still be in your hand in Roblox: press " StrUpper(key) " there before you click." }
    return SandboxTourDone()
}

; true when no tower is left in hand.
SandboxTourFinish(quiet) {
    ; a call that comes in during the wait for Roblox finds a step
    SandboxTour.Step := "end"
    over := SandboxTour.Over
    dropped := SandboxTourDrop()
    GameReleaseAll()
    for name in SandboxTourStopKeys()
        try SandboxTour.SetKey.Call(name, false)
    try SandboxTour.SetWatch.Call(false)
    SandboxTour.Clear()
    if over
        try over.Call(quiet)
    return dropped
}

; From a timer: the page that led the tour may have died, and the keys and Roblox cannot stay taken for ever.
SandboxTourWatch() {
    if (SandboxTour.Active && SandboxTour.Step = "" && SandboxMaps.Clock.Call() - SandboxTour.LastUsed > SandboxTourLimits().idle)
        SandboxTourEnd(true)
}

; The Lab is asked to close: the process may leave without giving the step another chance. true when a tower had to be cancelled.
SandboxTourLetGo() {
    SandboxTourStop()
    if (SandboxTour.InHand = "")
        return false
    SandboxTourDrop()
    return true
}

; --- steps ---

; Runs `work` as the only step of the tour. Nothing is thrown.
SandboxTourRun(name, work) {
    if !SandboxTour.Active
        return SandboxTourFail("no_tour", "There is no tour of the maps running, so nothing was done.")
    if (SandboxTour.Step != "")
        return SandboxTourFail("busy", "The tour is still busy with another step.")
    if SandboxTour.Stopped
        return SandboxTourFail("cancelled", "The tour was stopped, so nothing was done.")
    SandboxTour.Step := name
    try {
        SandboxTour.Prepare.Call()
        return work.Call()
    } catch as err {
        stop := SandboxTourReason(err)
        return SandboxTourFail(stop.Code, stop.Message)
    } finally {
        GameReleaseAll()
        SandboxTour.Strict := false
        SandboxTour.LastUsed := SandboxMaps.Clock.Call()
        SandboxTour.Step := ""
        if SandboxTour.Ending
            SandboxTourFinish(false)
    }
}

; Any error as the code and the reason of an answer. An input that was refused because the tour was stopped says that it was the focus.
SandboxTourReason(err) {
    if (err is SandboxTourError)
        return err
    if SandboxTour.Stopped
        return SandboxTourCancelled()
    ; a fault of the points or of the client, not a stop: its code reaches the interface as it is (after the stop, which wins)
    if (err is SandboxProbeError)
        return SandboxTourError(err.code, err.Message)
    if (err is GameFocusError)
        return err.reason = "roblox_closed" ? SandboxTourClosed() : SandboxTourLost()
    return SandboxTourError("error", "The step could not be finished: " err.Message " (" err.What ", line " err.Line ")")
}

SandboxTourCancelled() => SandboxTourError("cancelled", "The tour was stopped. Nothing of this step was saved.")
SandboxTourClosed() => SandboxTourError("roblox_closed", "The Roblox window was closed. Nothing of this step was saved.")
SandboxTourLost() => SandboxTourError("focus_lost", "Another window took the place of Roblox in front. Nothing of this step was saved. Leave Roblox in front during the tour.")

; Throws when the step cannot go on.
SandboxTourCheck() {
    if SandboxTour.Stopped
        throw SandboxTourCancelled()
    if !GameInput.WindowExists.Call()
        throw SandboxTourClosed()
    if !GameInput.IsActive.Call()
        throw SandboxTourLost()
}

SandboxTourPause(ms) {
    while (ms > 0) {
        SandboxTourCheck()
        chunk := Min(ms, SandboxTourLimits().step)
        SandboxMaps.Delay.Call(chunk)
        ms -= chunk
    }
    SandboxTourCheck()
}

; A key down long enough for a frame of the game to see it.
SandboxTourPress(name) {
    GameHold(name)
    try {
        SandboxMaps.Delay.Call(SandboxTourLimits().keyDown)
    } finally {
        GameRelease(name)
    }
}

; Loads a map and waits until its character has lost the shield. Answers what SandboxMapsGo does, which says the codes; the wait adds
; cancelled, focus_lost and roblox_closed (with loaded = true).
;   respawned  () => forgets the session of the camera: the character is going to be another one
SandboxTourGoTo(mapName, respawned) {
    return SandboxTourRun("goto", SandboxTourLoad.Bind(mapName, respawned))
}

SandboxTourLoad(mapName, respawned) {
    SandboxTour.At := ""
    SandboxTour.Aligned := ""
    ; one that could not be cancelled in its step: the clicks of the panel could place it
    if !SandboxTourDrop()
        throw SandboxTourLost()
    respawned.Call()
    ; ready: the loader calls it once its own refusals are behind it (nothing was sent before) and before it touches the panel
    result := SandboxTour.Go.Call(mapName, { cancelled: () => SandboxTour.Stopped, ready: SandboxTourReadyNow.Bind("goto") })
    if !result.ok
        return result
    try {
        SandboxTourPause(SandboxTourLimits().shield)
    } catch SandboxTourError as stop {
        result.ok := false
        result.code := stop.Code
        result.reason := stop.Message
        return result
    }
    ; the name that was read and confirmed in the game, not the one asked for
    SandboxTour.At := result.map
    return result
}

; What a step does first, with its own focus and stop rules (the host closes the chat of the game): never with a tower in hand,
; where a click could place it. A tower that is still in hand here is let go by the step itself.
SandboxTourReadyNow(step) {
    if (SandboxTour.Ready && SandboxTour.InHand = "")
        SandboxTour.Ready.Call(step)
}

; Captures the map that GoTo has just loaded.
;   capture  (mapName) => { ok, code, ... }: aligns the camera, captures and saves
;   moveKey  the initial movement of the capture, as the host decided it for this map ("nomove" or a direction and a time)
SandboxTourCapture(mapName, moveKey, capture) {
    return SandboxTourRun("capture", SandboxTourShoot.Bind(mapName, moveKey, capture))
}

SandboxTourShoot(mapName, moveKey, capture) {
    if (SandboxTour.At = "" || SandboxTour.At !== mapName)
        throw SandboxTourError("not_loaded", "'" mapName "' is not the map that the tour has just loaded, so it was not captured.")
    SandboxTour.At := ""
    SandboxTour.Strict := true
    SandboxTourCheck()
    SandboxTourReadyNow("capture")
    answer := SandboxTourVerdict(capture.Call(mapName))
    if answer.ok
        SandboxTour.Aligned := SandboxTourCameraOf(mapName, moveKey)
    return answer
}

; What a camera is made of: the map and the movement of its capture.
SandboxTourCameraOf(mapName, moveKey) => mapName "|" moveKey

; What a capture answered, in the words of the tour. One that is good is good although the tour was stopped right after it: it may be
; in the library already.
SandboxTourVerdict(answer) {
    if answer.ok
        return answer
    SandboxTourCheck()
    if (answer.code = "roblox_not_active")
        throw SandboxTourLost()
    if (answer.code = "no_roblox")
        throw SandboxTourClosed()
    return answer
}

; Captures the map with the tower of a slot in hand, with the camera that Capture left, and cancels the tower.
;   moveKey    the one of the capture that left the camera: another movement is another camera
;   cancelKey  the key that cancels a placement in the game
;   capture    (mapName, plane) => { ok, code, ... }: captures and saves nothing
SandboxTourZones(mapName, moveKey, slot, plane, cancelKey, capture) {
    if !RegExMatch(String(slot), "^[1-5]$")
        return SandboxTourFail("bad_slot", "The slot of the tower must be a number from 1 to 5.")
    if !(plane == "ground" || plane == "cliff")
        return SandboxTourFail("bad_plane", "The zone plane must be ground or cliff.")
    ; in lower case: an upper case letter is sent with Shift
    return SandboxTourRun("zones", SandboxTourPaint.Bind(mapName, moveKey, String(slot), plane, StrLower(cancelKey), capture))
}

SandboxTourPaint(mapName, moveKey, slot, plane, cancelKey, capture) {
    if (SandboxTour.Aligned = "" || SandboxTour.Aligned !== SandboxTourCameraOf(mapName, moveKey))
        throw SandboxTourError("not_aligned", "The camera is not the one of a capture of '" mapName "' (" moveKey ") made by this tour, so its zones were not captured.")
    SandboxTour.Aligned := ""
    SandboxTour.Strict := true
    SandboxTourCheck()
    SandboxTourReadyNow("zones")
    recovered := GameInput.RecoveredCount
    SandboxTourPark()
    answer := 0
    failure := 0
    SandboxTour.InHand := cancelKey
    try {
        SandboxTourPress(slot)
        SandboxTourPause(SandboxTourLimits().take)
        ; the tower goes where the mouse is when the mouse moves
        SandboxTourPark(1)
        SandboxTourPause(SandboxTourLimits().paint)
        answer := SandboxTourVerdict(capture.Call(mapName, plane))
    } catch as err {
        failure := SandboxTourReason(err)
    }
    ; also when the closing of the window cancelled it already: the key of the tower may have gone out after that
    SandboxTour.InHand := cancelKey
    dropped := SandboxTourDrop()
    if (!IsObject(failure) && (!dropped || GameInput.RecoveredCount != recovered))
        failure := SandboxTour.Stopped ? SandboxTourCancelled() : SandboxTourLost()
    if IsObject(failure)
        throw dropped ? failure : SandboxTourError(failure.Code, failure.Message " The tower may still be in hand: press " StrUpper(cancelKey) " in Roblox before you click there.")
    SandboxTourCheck()
    SandboxTour.Aligned := SandboxTourCameraOf(mapName, moveKey)
    return answer
}

; Asks the game, with the tower of a slot in hand and the camera that Capture left, where the tower can be placed at each point, and
; cancels the tower before it answers. Nothing is clicked: the probe only moves the mouse.
;   points     [[x, y], ...] or [[x, y, 1], ...] as SandboxTourPoints gives them: 1 to 400, in client pixels
;   expected   [width, height] of the client that the points were made for
; Answers { ok, code, reason, states }: one character per point (v, x, n or ?, see SandboxProbe.ahk).
SandboxTourProbe(mapName, moveKey, slot, cancelKey, points, expected) {
    if !RegExMatch(String(slot), "^[1-5]$")
        return SandboxTourFail("bad_slot", "The slot of the tower must be a number from 1 to 5.")
    if (!IsObject(points) || !points.Length || points.Length > SandboxTourLimits().points)
        return SandboxTourFail("bad_points", "The points to probe must be from 1 to " SandboxTourLimits().points ".")
    return SandboxTourRun("probe", SandboxTourSurvey.Bind(mapName, moveKey, String(slot), StrLower(cancelKey), points, expected))
}

SandboxTourSurvey(mapName, moveKey, slot, cancelKey, points, expected) {
    if (SandboxTour.Aligned = "" || SandboxTour.Aligned !== SandboxTourCameraOf(mapName, moveKey))
        throw SandboxTourError("not_aligned", "The camera is not the one of a capture of '" mapName "' (" moveKey ") made by this tour, so its points were not probed.")
    SandboxTour.Aligned := ""
    SandboxTour.Strict := true
    SandboxTourCheck()
    SandboxTourReadyNow("probe")
    if !IsObject(SandboxTour.ProbeSeen)
        SandboxTour.ProbeSeen := SandboxProbeSeen()
    recovered := GameInput.RecoveredCount
    SandboxTourPark()
    answer := ""
    failure := 0
    SandboxTour.InHand := cancelKey
    try {
        SandboxTourPress(slot)
        SandboxTourPause(SandboxTourLimits().take)
        ; the tower goes where the mouse is when the mouse moves
        SandboxTourPark(1)
        SandboxTourPause(SandboxTourLimits().appear)
        answer := SandboxProbeRun(points, expected, { check: SandboxTourCheck, seen: SandboxTour.ProbeSeen })
    } catch as err {
        failure := SandboxTourReason(err)
    }
    ; also when the closing of the window cancelled it already: the key of the tower may have gone out after that
    SandboxTour.InHand := cancelKey
    dropped := SandboxTourDrop()
    if (!IsObject(failure) && (!dropped || GameInput.RecoveredCount != recovered))
        failure := SandboxTour.Stopped ? SandboxTourCancelled() : SandboxTourLost()
    if IsObject(failure)
        throw dropped ? failure : SandboxTourError(failure.Code, failure.Message " The tower may still be in hand: press " StrUpper(cancelKey) " in Roblox before you click there.")
    SandboxTourCheck()
    SandboxTour.Aligned := SandboxTourCameraOf(mapName, moveKey)
    return { ok: true, code: "", reason: "", states: answer }
}

; The points of the interface, "x,y" or "x,y,1" separated by ";", as the list that SandboxTourProbe takes, or 0 when the text is
; anything else: no spaces, no signs, no decimals, from 1 to 400 points. The third value is the second look at the point.
SandboxTourPoints(text) {
    if (IsObject(text) || !(text is String))
        return 0
    parts := StrSplit(text, ";")
    if (!parts.Length || parts.Length > SandboxTourLimits().points)
        return 0
    points := []
    for part in parts {
        ; \z, not $: the end of the text, not before a last line break
        if !RegExMatch(part, "^(\d{1,5}),(\d{1,5})(,1)?\z", &m)
            return 0
        point := [Integer(m[1]), Integer(m[2])]
        if (m.Count >= 3 && m[3] != "")
            point.Push(1)
        points.Push(point)
    }
    return points
}

; The mouse to the left side, half way down: far from the interface of the match, and there half of the tower and its circle fall
; outside of the picture. The game draws its own cursor too, which would be in the middle of the map after the alignment.
SandboxTourPark(nudge := 0) {
    size := GameInput.ClientSize.Call()
    GameMove(Round(size[1] * 0.03) + nudge, Round(size[2] * 0.5))
}

; Cancels the tower in hand, if there is one. Here Roblox may be brought back to the front: otherwise the next click of the user
; would place the tower. false when the key could not be sent.
SandboxTourDrop() {
    if (SandboxTour.InHand = "")
        return true
    strict := SandboxTour.Strict
    SandboxTour.Strict := false
    try {
        loop 2 {
            if !GameInput.WindowExists.Call() {
                SandboxTour.InHand := ""
                return true
            }
            try {
                SandboxTourPress(SandboxTour.InHand)
                SandboxTour.InHand := ""
                return true
            }
        }
        return false
    } finally {
        SandboxTour.Strict := strict
    }
}
