#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\MacroCamera.ahk
; The macro's own image search (opencv, 64-bit DLL) for the check that the character arrived (SimplicityPath).
#Include %A_LineFile%\..\..\..\lib\ImageSearch\ImageSearch.ahk

; The camera sequence of Ultimate Macro, sent through lib\GameInput.ahk (focus guard before every input, replaceable
; emitter, buttons and keys always released in a finally block). Include THIS file to get the whole module
; (MacroCamera.ahk, MacroCameraCoords.ahk, ReplayInput.ahk and GameInput.ahk come with it).
;
; The sequence is the macro's, call by call. Source: Main.ahk, AlignCamera(move := true, skipZoom := false), with
; closeChat() and ApplyStrategyMovement(); CataclysmPath() for the extra zoom; and SimplicityPath() for the walk and the
; check of the map. The camera fingerprint (MacroCameraVerify) is what says the macro's code still is this sequence. In order:
;
;   closeChat      AutoCloseChat on and the pixel (138, 37) of the client within 12 of (F4, F5, F8): MouseMove(140, 35, 2),
;                  Sleep 100, Click(), Sleep 100, MouseMove back to where the mouse was
;   MouseMove(rw/2, rh/2.5), Sleep 50             rw, rh = client size
;   HoldInput("RButton", "Input"), Sleep 30       SendInput {RButton down}
;   MouseMove(0, rh/8,, "R"), Sleep 25
;   ReleaseInput("RButton", "Input")              SendInput {RButton up}
;   Send "{WheelDown 30}"                         the macro runs SendMode Event, so this is SendEvent
;   ApplyStrategyMovement: Sleep 200, HoldInput(dir), HyperSleep(dur), ReleaseInput(dir)     SendEvent mode
;   CataclysmPath: SendEvent("{WheelUp}") after the movement
;   SimplicityPath: AlignCamera(false, false), then the legs of MacroCameraSimplicityWalk (HoldInput of each key in order,
;                  HyperSleep(ms), ReleaseInput in order, HyperSleep(300) between legs), then up to 5 searches of
;                  Resources\Maps\Simplicity.png (Sleep(300) between them): the score has to be above 0.65
;
; Differences from the macro, all on the safe side: it never sends anything when Roblox is not the active window (it
; makes one attempt to bring it to the front), the movement time is waited in chunks so the focus is checked while the
; key is down, a client that is not usable, a movement longer than ReplayInput.MaxHoldMs or a CoordMode that is not
; Client are refused BEFORE the first input, and a session of the camera is kept so the character does not walk twice.
; The macro's own settings of mouse speed, mouse delay and key delay apply as they do in the macro (the caller sets
; SetDefaultMouseSpeed / SetMouseDelay / SetKeyDelay from the macro's Settings.tds).

class MacroCameraError extends Error {
    ; reason: unknown_profile, move_too_long, move_refused, client_unusable, coord_mode, focus_recovered, walk_unconfirmed
    __New(reason, message) {
        super.__New(message)
        this.reason := reason
    }
}

; Replaceable by tests, like the pieces of GameInput: waits, pixel read, mouse position, client size, coordinate modes.
class MacroCamera {
    static ClientSize := ReplayInputDefaultClientSize
    static Delay := MacroCameraDefaultDelay
    static PixelColor := MacroCameraDefaultPixel
    static MousePos := MacroCameraDefaultMousePos
    static CoordModes := MacroCameraDefaultCoordModes
    static ProcessInfo := MacroCameraDefaultProcessInfo
    static WalkScore := MacroCameraDefaultWalkScore
    static WalkEngine := AdvImageSearch

    static Reset() {
        MacroCamera.WalkEngine := AdvImageSearch
        MacroCamera.WalkScore := MacroCameraDefaultWalkScore
        MacroCamera.ProcessInfo := MacroCameraDefaultProcessInfo
        MacroCamera.ClientSize := ReplayInputDefaultClientSize
        MacroCamera.Delay := MacroCameraDefaultDelay
        MacroCamera.PixelColor := MacroCameraDefaultPixel
        MacroCamera.MousePos := MacroCameraDefaultMousePos
        MacroCamera.CoordModes := MacroCameraDefaultCoordModes
    }
}

MacroCameraDefaultDelay(ms) {
    Sleep(ms)
}

MacroCameraDefaultPixel(x, y) {
    return PixelGetColor(x, y, "RGB")
}

MacroCameraDefaultMousePos() {
    MouseGetPos(&x, &y)
    return [x, y]
}

; The Roblox process of a window: { pid, created } (creation time as the FILETIME number). { pid: 0, created: "" } when
; it cannot be read. Only reads; nothing is sent.
MacroCameraDefaultProcessInfo(hwnd) {
    none := { pid: 0, created: "" }
    try {
        pid := WinGetPID("ahk_id " hwnd)
        process := DllCall("OpenProcess", "UInt", 0x1000, "Int", 0, "UInt", pid, "Ptr")
        if !process
            return none
        times := Buffer(32, 0)
        ok := DllCall("GetProcessTimes", "Ptr", process, "Ptr", times, "Ptr", times.Ptr + 8, "Ptr", times.Ptr + 16, "Ptr", times.Ptr + 24)
        DllCall("CloseHandle", "Ptr", process)
        if !ok
            return none
        return { pid: pid, created: String(NumGet(times, 0, "Int64")) }
    }
    return none
}

MacroCameraDefaultCoordModes() {
    return [A_CoordModeMouse, A_CoordModePixel]
}

; The score of the image in the client of Roblox, with the macro's engine and the call of its SimplicityPath
; (AdvancedImageSearch(image, 0, 0, w, h, 0.5, 2)). Like the macro, the picture goes as the relative path
; Resources\Maps\<map>.png with the macro root as working folder (the engine takes the path as ANSI, which fails for a root
; with characters outside the ANSI page); the folder is restored in any case. When the engine says it could not look
; (status "error": no Roblox window...) this throws walk_unconfirmed saying that, which is not the same as "did not arrive".
; A search that ran and found nothing is a score of 0 (or whatever it says).
MacroCameraDefaultWalkScore(image, w, h, minScale, maxScale) {
    SplitPath(image, &file, &dir)
    arg := image
    root := ""
    if (SubStr(dir, -15) = "\Resources\Maps") {
        root := SubStr(dir, 1, StrLen(dir) - 15)
        arg := "Resources\Maps\" file
    }
    previous := A_WorkingDir
    try {
        if (root != "")
            SetWorkingDir(root)
        res := MacroCamera.WalkEngine.Call(arg, 0, 0, w, h, minScale, maxScale)
    } finally {
        SetWorkingDir(previous)
    }
    if (IsObject(res) && res.HasOwnProp("status") && res.status = "error") {
        why := res.HasOwnProp("message") ? res.message : "unknown error"
        throw MacroCameraError("walk_unconfirmed", "Whether the character arrived could not be checked (the image search failed: " why "), so nothing was saved. Fix that and try again; the character may be fine.")
    }
    return (IsObject(res) && res.HasOwnProp("score") && IsNumber(res.score)) ? res.score : 0
}

; Throws MacroCameraError("unknown_profile") unless the profile is one of the table and its executor is "wheel/1".
MacroCameraRequireProfile(profile) {
    known := MacroCameraKnownProfiles()
    if (IsObject(profile) && profile.HasOwnProp("id") && known.Has(profile.id) && known[profile.id].executor = "wheel/1"
        && profile.HasOwnProp("executor") && profile.executor = "wheel/1")
        return
    throw MacroCameraError("unknown_profile", "The camera sequence was not run: the macro's camera is not a profile this Lab can reproduce.")
}

; The macro's AutoCloseChat option (Settings.tds, [Options]; on when the file or the key is missing).
MacroCameraAutoCloseChat(settingsPath) {
    if !FileExist(settingsPath)
        return true
    value := IniRead(settingsPath, "Options", "AutoCloseChat", 1)
    return (value = "" || value = 0) ? false : true
}

; Does the macro check the map after SimplicityPath? Its CheckTheMap option is 1 (on when the key is missing) and LegacyMode is
; off (Settings.tds, [Options]). Only these two keys are read. The macro also skips it when the modifiers of the strategy
; have fog: the Lab never applies modifiers in Sandbox, so there is no fog to see.
MacroCameraCheckTheMap(settingsPath) {
    check := 1
    legacy := 0
    if FileExist(settingsPath) {
        check := IniRead(settingsPath, "Options", "CheckTheMap", 1)
        legacy := IniRead(settingsPath, "Options", "LegacyMode", 0)
    }
    return (IsNumber(check) && check = 1 && !(IsNumber(legacy) && legacy != 0)) ? true : false
}

; The image the arrival is checked with: <macro root>\Resources\Maps\<map>.png, or "" when there is none (the macro does not
; check then either).
MacroCameraWalkImage(root, map) {
    if (Trim(String(root)) = "")
        return ""
    path := RTrim(root, "\/") "\Resources\Maps\" Trim(String(map)) ".png"
    return FileExist(path) ? path : ""
}

; Closes the chat like the macro's closeChat(). Returns true when it clicked. Client coordinates (the macro's
; getRobloxPos gives pX = pY = 0, and CoordMode Mouse / Pixel are Client).
MacroCameraCloseChat(hwnd) {
    GameInput.Guard()
    color := MacroCamera.PixelColor.Call(138, 37)
    r1 := (color >> 16) & 0xFF
    g1 := (color >> 8) & 0xFF
    b1 := color & 0xFF
    diff := Sqrt((r1 - 0xF4) ** 2 + (g1 - 0xF5) ** 2 + (b1 - 0xF8) ** 2)
    if (diff >= 12)
        return false
    pos := MacroCamera.MousePos.Call()
    GameMove(140, 35, 2)
    MacroCamera.Delay.Call(100)
    GameClick()
    MacroCamera.Delay.Call(100)
    GameMove(pos[1], pos[2])
    GameInput.Note("MACRO_CAMERA closed the chat")
    return true
}

; Is the chat panel open? The same pixel and tolerance as MacroCameraCloseChat, read through the same primitive.
MacroCameraChatIsOpen() {
    color := MacroCamera.PixelColor.Call(138, 37)
    r1 := (color >> 16) & 0xFF
    g1 := (color >> 8) & 0xFF
    b1 := color & 0xFF
    return Sqrt((r1 - 0xF4) ** 2 + (g1 - 0xF5) ** 2 + (b1 - 0xF8) ** 2) < 12
}

; Closes the chat before a capture or a click of the Lab that does not go through the full alignment (a reused camera, the
; Sandbox panel of a tour). MacroCameraCloseChat is the macro's copy and does not look at the result: here the pixel is read
; again and, if the chat is still open, ONE retry is made. enabled: the macro's AutoCloseChat option (off = nothing is read
; or sent). Returns true when the chat is closed at the end. Never throws: with no focus the operation goes on as it did.
MacroCameraKeepChatClosed(hwnd, enabled, stop := 0) {
    if !enabled
        return false
    try {
        loop 2 {
            ; stop: () => true when whoever asked wants no more clicks
            if (stop && stop.Call())
                return false
            if !MacroCameraCloseChat(hwnd)
                return true
            MacroCamera.Delay.Call(400)
            if !MacroCameraChatIsOpen()
                return true
        }
        return false
    } catch {
        return false
    }
}

; What would stop the sequence before its first input: { reason, message } or 0. The same checks that MacroCameraAlign
; makes, here without throwing so a decision (MacroCameraEnsure, the plan of a replay) can make them BEFORE it asks the user
; anything. A movement that is off is not looked at. clientW / clientH: the client size read for this decision.
; walk: the legs of the walk of the map ([] or 0 when there is none); a leg that cannot be held is refused like a movement.
MacroCameraInputProblem(move, clientW, clientH, walk := 0) {
    if (move.enabled && move.duration <= 0)
        return { reason: "move_refused", message: "The initial movement (" move.moveKey ") has no positive duration; no input was sent." }
    if (move.enabled && move.duration > ReplayInput.MaxHoldMs)
        return { reason: "move_too_long", message: "The initial movement (" move.moveKey ") is longer than the limit of " ReplayInput.MaxHoldMs " ms; no input was sent." }
    if IsObject(walk) {
        for leg in walk {
            if (leg.ms <= 0 || !leg.keys.Length)
                return { reason: "move_refused", message: "A leg of the walk has no positive duration or no key; no input was sent." }
            if (leg.ms > ReplayInput.MaxHoldMs)
                return { reason: "move_too_long", message: "A leg of the walk is longer than the limit of " ReplayInput.MaxHoldMs " ms; no input was sent." }
        }
    }
    modes := MacroCamera.CoordModes.Call()
    if (modes[1] != "Client" || modes[2] != "Client")
        return { reason: "coord_mode", message: "CoordMode of the mouse and the pixel must be Client for the camera sequence; no input was sent." }
    if (clientW < 100 || clientH < 100)
        return { reason: "client_unusable", message: "The Roblox client rectangle is not usable; no input was sent." }
    return 0
}

; Throws MacroCameraError (no input sent) when MacroCameraInputProblem finds something. Returns the client size it read.
MacroCameraCheckInputs(hwnd, move, walk := 0) {
    size := MacroCamera.ClientSize.Call(hwnd)
    problem := MacroCameraInputProblem(move, size[1], size[2], walk)
    if IsObject(problem)
        throw MacroCameraError(problem.reason, problem.message)
    return size
}

; Runs the sequence once.
;   hwnd         Roblox window
;   profile      what MacroCameraVerify returned (profile.id must be in MacroCameraKnownProfiles, executor "wheel/1")
;   move         MacroCameraParseMove(...) of the strategy: { enabled, direction, duration }
;   zoomInSteps  extra {WheelUp} after the movement: 1 on Cataclysm (CataclysmPath), 0 elsewhere
;   opts         { autoCloseChat := true, skipZoom := false, walk := [], walkImage := "" }
;                walk: the legs the character walks after the alignment (policy.walk); walkImage: the picture that says it
;                arrived ("" = not checked). MacroCameraEnsure fills both from the policy of the map.
; Returns { closedChat, moved, walked, zoomInSteps, clientW, clientH }: the size is the one the drag really used (read after
; the chat was closed). Throws MacroCameraError (before any input; walk_unconfirmed after the walk when the picture was not
; found) or GameFocusError (the buttons and keys that were down are released first).
MacroCameraAlign(hwnd, profile, move, zoomInSteps := 0, opts := 0) {
    MacroCameraRequireProfile(profile)
    autoClose := true
    skipZoom := false
    walk := []
    walkImage := ""
    if IsObject(opts) {
        if opts.HasOwnProp("autoCloseChat")
            autoClose := opts.autoCloseChat ? true : false
        if opts.HasOwnProp("skipZoom")
            skipZoom := opts.skipZoom ? true : false
        if (opts.HasOwnProp("walk") && IsObject(opts.walk))
            walk := opts.walk
        if opts.HasOwnProp("walkImage")
            walkImage := String(opts.walkImage)
    }
    MacroCameraCheckInputs(hwnd, move, walk)

    closed := false
    if autoClose
        closed := MacroCameraCloseChat(hwnd)

    size := MacroCamera.ClientSize.Call(hwnd)
    rw := size[1]
    rh := size[2]
    if (rw < 100 || rh < 100)
        throw MacroCameraError("client_unusable", "The Roblox client rectangle is not usable.")

    GameMove(rw/2, rh/2.5)
    MacroCamera.Delay.Call(50)
    GameHold("RButton", "Input")
    recovered := GameInput.RecoveredCount
    try {
        MacroCamera.Delay.Call(30)
        GameMove(0, rh/8,, "R")
        if (GameInput.RecoveredCount != recovered)
            throw MacroCameraError("focus_recovered", "Roblox lost the focus while the camera drag was held and got it back: the camera is not trustworthy. The button was released; try again.")
        MacroCamera.Delay.Call(25)
    } finally {
        GameRelease("RButton", "Input")
    }
    if !skipZoom
        GameSendEvent("{WheelDown 30}")

    moved := false
    if move.enabled {
        MacroCamera.Delay.Call(200)
        held := ReplayInputSendHold(hwnd, move.direction, move.duration)
        if (!held.ok && held.reason = "focus_recovered")
            throw MacroCameraError("focus_recovered", "Roblox lost the focus while the character walked and got it back: the walk is not trustworthy. The key was released; respawn and try again.")
        if !held.ok
            throw MacroCameraError("move_refused", "The initial movement was refused: " held.reason)
        moved := true
    }

    loop zoomInSteps
        GameSendEvent("{WheelUp}")

    walked := false
    if walk.Length {
        MacroCameraWalk(hwnd, walk)
        walked := true
        if (walkImage != "")
            MacroCameraConfirmWalk(hwnd, walkImage)
    }
    return { closedChat: closed, moved: moved, walked: walked, zoomInSteps: zoomInSteps, clientW: rw, clientH: rh }
}

; The legs of a walk (SimplicityPath): each one holds its keys for its time, with the same pause between legs as the macro
; (its HyperSleep, here the one of the holds). Same guarantees as the initial movement: the focus is checked while the keys
; are down, they are always released, and a focus that was lost and came back means the walk is not what the macro does.
MacroCameraWalk(hwnd, legs) {
    for index, leg in legs {
        if (index > 1)
            ReplayInput.Wait.Call(MacroCameraWalkPauseMs())
        held := ReplayInputSendHold(hwnd, leg.keys, leg.ms)
        if (!held.ok && held.reason = "focus_recovered")
            throw MacroCameraError("focus_recovered", "Roblox lost the focus while the character walked and got it back: the walk is not trustworthy. The keys were released; respawn and try again.")
        if !held.ok
            throw MacroCameraError("move_refused", "The walk was refused: " held.reason)
    }
}

; The check of SimplicityPath: the picture of the map has to be found with a score above MacroCameraWalkCheck().minScore
; in up to .attempts searches. Otherwise nothing of this capture is to be kept (the macro would reset the character and walk
; again; the Lab does not touch the character).
; The focus is checked before and after every search and every wait: an answer given while Roblox was not in front says
; nothing about the character (it would be a false "did not arrive" or a false "arrived"), and a stop of the capture
; (which makes the guard throw) takes effect between searches. A focus that was lost and came back is not trusted.
MacroCameraConfirmWalk(hwnd, image) {
    check := MacroCameraWalkCheck()
    GameInput.Guard()
    recovered := GameInput.RecoveredCount
    size := MacroCamera.ClientSize.Call(hwnd)
    loop check.attempts {
        score := MacroCamera.WalkScore.Call(image, size[1], size[2], check.minScale, check.maxScale)
        MacroCameraWalkGuard(recovered)
        if (score > check.minScore)
            return
        if (A_Index < check.attempts) {
            MacroCamera.Delay.Call(check.retryMs)
            MacroCameraWalkGuard(recovered)
        }
    }
    SplitPath(image, , , , &mapName)
    throw MacroCameraError("walk_unconfirmed", "The character did not end up where the macro expects it on " mapName " (its picture of the map was not found), so nothing was saved. Let the character respawn and try again.")
}

MacroCameraWalkGuard(recoveredBefore) {
    GameInput.Guard()
    if (GameInput.RecoveredCount != recoveredBefore)
        throw MacroCameraError("focus_recovered", "Roblox lost the focus while the arrival of the character was being checked and got it back: the check is not trustworthy, so nothing was saved. Respawn and try again.")
}

; What a camera session made now would be (the pure part of the decision, shared with the plan of the replay).
; walks: the camera of this map includes a walk, so a character that has it must not walk again.
MacroCameraWant(hwnd, profile, map, move, policy, clientW, clientH) {
    info := MacroCamera.ProcessInfo.Call(hwnd)
    return { hwnd: hwnd, contractId: MacroCameraContractId(profile), map: MacroCameraMapKey(map), moveKey: move.moveKey
        , zoom: policy.zoomInSteps, clientW: clientW, clientH: clientH, pid: info.pid, created: info.created, walks: policy.walk.Length > 0 }
}

; The whole decision for one capture or replay, with the session on disk.
;   opts  { freshConfirmed := false, reuseConfirmed := false, autoCloseChat := true, specialMaps := the macro's list,
;           macroRoot := the macro's folder, checkTheMap := true }
;         macroRoot + checkTheMap (MacroCameraCheckTheMap): where the picture of a map with a walk is looked for. Without the
;         folder, or without the file, the arrival is not checked (as in the macro). `move` is replaced by the one that counts
;         on the map (MacroCameraEffectiveMove).
; Returns { action, reason }:
;   blocked         the map has no camera handler (a special map that is not known): nothing was sent
;   confirm_reuse   the session matches: nothing was sent; ask "is the camera exactly as the Lab left it? You have not
;                   respawned, changed match or moved the camera" and call again with reuseConfirmed
;   reuse           reuseConfirmed and the session matches: nothing was sent, the sequence is not run again
;   refuse_respawn  the character already walked with another movement: nothing was sent; ask the user to reappear
;   confirm_fresh   no valid session: nothing was sent; ask "has the character just appeared?" and call again with
;                   freshConfirmed
;   run_full        the sequence ran once. sessionSaved: the session was written; if not, sessionReason says why
; freshConfirmed overrides ANY session (it is removed first; if it cannot be removed nothing is sent and
; MacroCameraError session_locked is thrown). If the sequence fails the session is removed and the error is thrown again.
MacroCameraEnsure(hwnd, profile, map, move, sessionPath, opts := 0) {
    MacroCameraRequireProfile(profile)
    fresh := IsObject(opts) && opts.HasOwnProp("freshConfirmed") && opts.freshConfirmed
    reuseOk := IsObject(opts) && opts.HasOwnProp("reuseConfirmed") && opts.reuseConfirmed
    specials := (IsObject(opts) && opts.HasOwnProp("specialMaps")) ? opts.specialMaps : 0
    policy := MacroCameraMapPolicy(map, specials)
    if policy.blocked
        return { action: "blocked", reason: policy.reason }
    move := MacroCameraEffectiveMove(map, move, specials)
    ; the checks come before any question: a client, a movement or a CoordMode the sequence would refuse is not worth asking about
    size := MacroCameraCheckInputs(hwnd, move, policy.walk)
    want := MacroCameraWant(hwnd, profile, map, move, policy, size[1], size[2])
    decision := MacroCameraSessionDecide(MacroCameraSessionRead(sessionPath), want)
    if !fresh {
        if (decision.action = "reuse") {
            if reuseOk
                return { action: "reuse", reason: decision.reason }
            return { action: "confirm_reuse", reason: "Is the camera exactly as the Lab left it? You have not respawned, changed match or moved the camera." }
        }
        if (decision.action = "refuse_respawn")
            return { action: "refuse_respawn", reason: decision.reason }
        return { action: "confirm_fresh", reason: decision.reason }
    }
    if !MacroCameraSessionInvalidate(sessionPath)
        throw MacroCameraError("session_locked", "The old camera session could not be removed, so nothing was sent. Close whatever has " sessionPath " open and try again.")
    alignOpts := IsObject(opts) ? opts.Clone() : {}
    alignOpts.walk := policy.walk
    alignOpts.walkImage := ""
    if (policy.walk.Length && IsObject(opts) && opts.HasOwnProp("macroRoot") && (!opts.HasOwnProp("checkTheMap") || opts.checkTheMap))
        alignOpts.walkImage := MacroCameraWalkImage(opts.macroRoot, policy.map)
    try {
        aligned := MacroCameraAlign(hwnd, profile, move, policy.zoomInSteps, alignOpts)
    } catch as err {
        MacroCameraSessionInvalidate(sessionPath)
        throw err
    }
    ; without the process nobody could tell later that Roblox is still the same one: a session like that is never valid
    saved := false
    why := "The Roblox process could not be identified, so the camera session was not saved: the next capture will ask again."
    if (want.pid > 0 && want.created != "") {
        saved := MacroCameraSessionWrite(sessionPath, MacroCameraSessionNew(hwnd, want.contractId, map, move.moveKey, policy.zoomInSteps, aligned.clientW, aligned.clientH, want.pid, want.created))
        why := saved ? "" : "The camera session could not be written: the next capture will ask again."
    }
    return { action: "run_full", reason: decision.reason, sessionSaved: saved, sessionReason: why }
}
