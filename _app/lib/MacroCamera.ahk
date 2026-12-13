#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\MacroCameraCoords.ahk

; The camera contract of Strategy Lab with Ultimate Macro. This file has no input and no window: it recognises the
; macro's camera by a fingerprint of its source, decides what to do per map, and keeps the camera session and the image
; metadata on disk. The sequence itself (the inputs) is in MacroCameraAlign.ahk; the coordinate and movement rules are
; in MacroCameraCoords.ahk (included here).
;
; Why a fingerprint and not a list of regular expressions: a regular expression only proves that some text is somewhere
; in the file; it does not see a step added inside AlignCamera or a changed order. The fingerprint is the hash of the
; NORMAL FORM of each function (and block) that decides what the camera looks like. If one of them changes, the Lab
; refuses to capture or replay and says which one.

; ---- hash ----

; First 16 hex digits of the SHA-256 of the text (UTF-8).
MacroCameraHash(text) {
    text := String(text)
    len := StrPut(text, "UTF-8") - 1
    buf := Buffer(len + 1, 0)
    StrPut(text, buf, "UTF-8")
    digest := Buffer(32, 0)
    status := DllCall("bcrypt\BCryptHash", "Ptr", 0x41, "Ptr", 0, "UInt", 0, "Ptr", buf, "UInt", len, "Ptr", digest, "UInt", 32, "UInt")
    if (status != 0)
        throw Error("SHA-256 failed (BCryptHash " status ")")
    hex := ""
    loop 8
        hex .= Format("{:02x}", NumGet(digest, A_Index - 1, "UChar"))
    return hex
}

; ---- normal form ----

; Without comments, without blank lines and without spaces, except the one that keeps two words apart; the text of a
; string (single or double quotes) is never touched. Lines stay lines: a line break is a statement boundary. A
; LogToConsole line is NOT dropped: it becomes the marker "LogToConsole()" (its text is irrelevant, its place is not: it
; can be the whole body of an if or a loop), and only when the call is the entire line; a line that does something else
; after the call (LogToConsole("a"), Click()) is kept as it is.
MacroCameraNormalize(text) {
    out := []
    state := { inBlock: false }
    for rawLine in StrSplit(StrReplace(String(text), "`r", ""), "`n") {
        line := Trim(rawLine)
        if (line = "")
            continue
        if (!state.inBlock && MacroCameraIsWholeLogLine(line)) {
            out.Push("LogToConsole()")
            continue
        }
        norm := MacroCameraNormalizeLine(line, state)
        if (norm != "")
            out.Push(norm)
    }
    result := ""
    for item in out
        result .= (A_Index > 1 ? "`n" : "") item
    return result
}

; true when the whole line is one LogToConsole(...) call, optionally followed by a comment.
MacroCameraIsWholeLogLine(line) {
    if !RegExMatch(line, "i)^LogToConsole\s*\(", &m)
        return false
    close := MacroCameraMatchClose(line, m.Len)
    if !close
        return false
    rest := SubStr(line, close + 1)
    return (rest = "" || RegExMatch(rest, "^\s+;") || RegExMatch(rest, "^\s*$")) ? true : false
}

MacroCameraNormalizeLine(line, state) {
    result := ""
    i := 1
    n := StrLen(line)
    while (i <= n) {
        c := SubStr(line, i, 1)
        if state.inBlock {
            stop := InStr(line, "*/", , i)
            if !stop
                return result
            i := stop + 2
            state.inBlock := false
            continue
        }
        if (c = '"' || c = "'") {
            j := i + 1
            while (j <= n) {
                d := SubStr(line, j, 1)
                if (d = "``") {
                    j += 2
                    continue
                }
                if (d = c)
                    break
                j += 1
            }
            result .= SubStr(line, i, Min(j, n) - i + 1)
            i := j + 1
            continue
        }
        if (c = ";" && (i = 1 || RegExMatch(SubStr(line, i - 1, 1), "\s")))
            return result
        if (c = "/" && result = "" && SubStr(line, i, 2) = "/*") {
            state.inBlock := true
            i += 2
            continue
        }
        if RegExMatch(c, "\s") {
            j := i
            while (j <= n && RegExMatch(SubStr(line, j, 1), "\s"))
                j += 1
            if (result != "" && j <= n && RegExMatch(SubStr(result, -1), "\w") && RegExMatch(SubStr(line, j, 1), "\w"))
                result .= " "
            i := j
            continue
        }
        result .= c
        i += 1
    }
    return result
}

; ---- extraction by name ----

; Index of the last character of the string or comment that starts at i, or i when there is none.
MacroCameraSkipLiteral(text, i) {
    c := SubStr(text, i, 1)
    if (c = '"' || c = "'") {
        j := i + 1
        while (true) {
            d := SubStr(text, j, 1)
            if (d = "" || d = "`n")
                return j - 1
            if (d = "``") {
                j += 2
                continue
            }
            if (d = c)
                return j
            j += 1
        }
    }
    if (c = ";" && (i = 1 || RegExMatch(SubStr(text, i - 1, 1), "\s"))) {
        stop := InStr(text, "`n", , i)
        return stop ? stop - 1 : StrLen(text)
    }
    if (c = "/" && SubStr(text, i, 2) = "/*" && (i = 1 || SubStr(text, i - 1, 1) = "`n" || RegExMatch(SubStr(text, 1, i - 1), "\n[ \t]*$"))) {
        stop := InStr(text, "*/", , i + 2)
        return stop ? stop + 1 : StrLen(text)
    }
    return i
}

; Index of the character that closes the bracket opened at `open` ("(" or "{"), or 0.
MacroCameraMatchClose(text, open) {
    opener := SubStr(text, open, 1)
    closer := (opener = "(") ? ")" : "}"
    depth := 0
    i := open
    n := StrLen(text)
    while (i <= n) {
        c := SubStr(text, i, 1)
        if (c = '"' || c = "'" || c = ";" || c = "/") {
            i := MacroCameraSkipLiteral(text, i) + 1
            continue
        }
        if (c = opener)
            depth += 1
        else if (c = closer) {
            depth -= 1
            if (depth = 0)
                return i
        }
        i += 1
    }
    return 0
}

; The text without block comments (a line that starts with /* up to the next */). The lines stay (blank), so nothing
; moves. Whatever follows a */ on its line is kept as live code: this never hides code, only what is plainly commented.
MacroCameraStripBlockComments(text) {
    text := StrReplace(String(text), "`r", "")
    if !InStr(text, "/*")
        return text
    lines := StrSplit(text, "`n")
    inBlock := false
    for index, line in lines {
        if inBlock {
            stop := InStr(line, "*/")
            if !stop {
                lines[index] := ""
                continue
            }
            lines[index] := SubStr(line, stop + 2)
            inBlock := false
        } else if RegExMatch(line, "^[ \t]*/\*", &open) {
            rest := SubStr(line, open.Len + 1)
            stop := InStr(rest, "*/")
            if stop {
                lines[index] := SubStr(rest, stop + 2)
            } else {
                lines[index] := ""
                inBlock := true
            }
        }
    }
    out := ""
    for line in lines
        out .= (A_Index > 1 ? "`n" : "") line
    return out
}

; The text of the function `name` (header to its closing brace), or "" when it is not defined at the start of a line.
; A definition inside a block comment is not a definition. More than one live definition is not a macro that works
; (AutoHotkey refuses it), so the result is a text that names the problem and never equals a known function.
MacroCameraExtractFunction(text, name) {
    text := MacroCameraStripBlockComments(text)
    pos := 1
    first := ""
    count := 0
    while (found := RegExMatch(text, "im)^\Q" name "\E[ \t]*\(", &m, pos)) {
        open := found + m.Len - 1
        closeParen := MacroCameraMatchClose(text, open)
        if (closeParen) {
            rest := SubStr(text, closeParen + 1, 400)
            if RegExMatch(rest, "^\s*\{", &b) {
                braceAt := closeParen + b.Len
                endAt := MacroCameraMatchClose(text, braceAt)
                if (endAt) {
                    count += 1
                    if (count = 1)
                        first := SubStr(text, found, endAt - found + 1)
                    pos := endAt + 1
                    continue
                }
            }
        }
        pos := found + 1
    }
    if (count > 1)
        return "!duplicate-definition " name " x" count
    return first
}

; The movement block of LoadStrategyFile: from `moveDown := IniRead(` to the line before `Commander := false`.
MacroCameraExtractMoveBlock(text) {
    fn := MacroCameraExtractFunction(text, "LoadStrategyFile")
    if (fn = "")
        return ""
    start := RegExMatch(fn, "im)^[ \t]*moveDown\s*:=\s*IniRead\(")
    stop := RegExMatch(fn, "im)^[ \t]*Commander\s*:=\s*false")
    if (!start || !stop || stop <= start)
        return ""
    return SubStr(fn, start, stop - start)
}

; The block that decides, at the start of a run, between aligning the camera and only moving.
MacroCameraExtractStartBlock(text) {
    text := String(text)
    if !RegExMatch(text, "i)if\s*\(\s*!IsRestarting\s*\)\s*\{(?=\s*cameraAligned\s*:=\s*CheckTheMapF\(\))", &m)
        return ""
    open := m.Pos + m.Len - 1
    stop := MacroCameraMatchClose(text, open)
    return stop ? SubStr(text, m.Pos, stop - m.Pos + 1) : ""
}

MacroCameraGatherLines(text, pattern) {
    out := ""
    for line in StrSplit(MacroCameraStripBlockComments(text), "`n") {
        if RegExMatch(line, pattern)
            out .= line "`n"
    }
    return out
}

; The lines of ExecuteStep that pass the coordinates of a command, and the two lines of SpawnTower that scale them.
MacroCameraExtractCommandCoords(text) {
    exec := MacroCameraExtractFunction(text, "ExecuteStep")
    if (exec = "")
        return ""
    out := ""
    for name in MacroCameraCoordinateCommands() {
        found := 0
        pos := 1
        while (at := RegExMatch(exec, "im)^[ \t]*(?:else[ \t]+)?if[ \t]+RegExMatch\(step,[^\n]*\b" name "\b[^\n]*(\{)[ \t]*$", &m, pos)) {
            stop := MacroCameraMatchClose(exec, m.Pos[1])
            if !stop
                break
            out .= name ":`n" SubStr(exec, at, stop - at + 1) "`n"
            found += 1
            pos := stop + 1
        }
        if !found
            out .= "!no-branch " name "`n"
    }
    return out
}

; The commands of ExecuteStep that take coordinates: each one's whole branch (the test of the line and the call that
; scales or does not scale the numbers) is part of the fingerprint.
MacroCameraCoordinateCommands() {
    return ["PursuitPatrol", "EnforcerReposition", "SpawnTower", "CloneTower", "BrawlerReposition", "Click"]
}

; How the macro gets the size a strategy was made for: its defaults and every line of LoadStrategyFile that reads or
; changes StrategyWidth or StrategyHeight (not only the IniRead).
MacroCameraExtractSizeBlock(text) {
    defaults := MacroCameraGatherLines(text, "i)^global\s+Strategy(?:Width|Height)\s*:=")
    fn := MacroCameraExtractFunction(text, "LoadStrategyFile")
    reads := MacroCameraGatherLines(fn, "i)\bStrategy(?:Width|Height)\b")
    if (defaults = "" || reads = "")
        return ""
    return defaults reads
}

; A line that runs CoordMode, SendMode, SetDefaultMouseSpeed or a Set*Delay: with or without parentheses, indented or
; not, after else/try/{ on the same line. The command word must stand alone (A_CoordModeMouse does not count) and be
; used as a command (a name followed by :=, = or a comma is not).
MacroCameraInputCommandPattern(words) {
    return "i)^[^`"';\n]*\b(?:" words ")\b(?:[ \t]*\(|[ \t]+[^\s=:,.;(])"
}

; ---- fingerprint ----

MacroCameraFunctionNames() {
    return ["AlignCamera", "ApplyStrategyMovement", "CataclysmPath", "SimplicityPath", "CheckTheMapF", "closeChat", "sX", "sY", "ScaleX", "ScaleY"
        , "CloneTower", "BrawlerReposition", "SpawnTower", "GameSleep", "GameRetryWait"]
}

; Name -> hash ("" when what the name stands for is not in the text).
MacroCameraFingerprint(mainText) {
    mainText := String(mainText)
    parts := Map()
    for name in MacroCameraFunctionNames()
        parts[name] := MacroCameraExtractFunction(mainText, name)
    parts["LoadStrategyFile.move"] := MacroCameraExtractMoveBlock(mainText)
    parts["LoadStrategyFile.size"] := MacroCameraExtractSizeBlock(mainText)
    parts["StartCamera"] := MacroCameraExtractStartBlock(mainText)
    parts["CommandCoords"] := MacroCameraExtractCommandCoords(mainText)
    parts["SpecialMaps"] := MacroCameraGatherLines(mainText, "i)^global\s+SpecialMaps\s*:=")
    parts["CoordMode"] := MacroCameraGatherLines(mainText, MacroCameraInputCommandPattern("CoordMode"))
    parts["SendMode"] := MacroCameraGatherLines(mainText, MacroCameraInputCommandPattern("SendMode"))
    parts["InputSettings"] := MacroCameraGatherLines(mainText, MacroCameraInputCommandPattern("SetDefaultMouseSpeed|Set(?:Mouse|Key|Control|Win|Batch)?Delay"))
    fp := Map()
    for name, source in parts
        fp[name] := (source = "") ? "" : MacroCameraHash(MacroCameraNormalize(source))
    return fp
}

; The helpers the camera sequence calls from the macro's lib folder. HoldInput and ReleaseInput decide HOW a key goes
; out (SendEvent or SendInput, and that it is registered); getRobloxPos decides what "the client size" is. A change in
; any of them changes what the Lab's sequence means, so they are part of the contract. HyperSleep is NOT: it only
; waits, and the Lab waits with its own function. From lib\SpatialActions.ahk, the functions that check, move or emit a
; point of the client, and the ones that derive nearby points from a coordinate: they decide where a coordinate of a
; strategy lands.
MacroCameraHelperFiles() {
    files := Map("HoldInput", "SafeExit.ahk", "ReleaseInput", "SafeExit.ahk", "getRobloxPos", "Roblox.ahk")
    for name in MacroCameraSpatialCoordinateFunctions()
        files[name] := "SpatialActions.ahk"
    return files
}

MacroCameraSpatialCoordinateFunctions() {
    return ["SpatialClientSize", "SpatialInClient", "SpatialValidPoint", "SpatialEmitClick", "SpatialEmitMove", "SpatialClick", "SpatialMove"
        , "BuildPlacementTargets", "SpatialSelectionStep", "BuildRuntimeTrackedTowerSelectionTargets", "BuildRuntimeMovedTowerVerificationTargets"
        , "SpatialPanelClosePoints"]
}

; libTexts: file name -> text of the file in the macro's lib folder.
MacroCameraHelperFingerprint(libTexts) {
    fp := Map()
    for name, file in MacroCameraHelperFiles() {
        source := libTexts.Has(file) ? MacroCameraExtractFunction(libTexts[file], name) : ""
        fp[name] := (source = "") ? "" : MacroCameraHash(MacroCameraNormalize(source))
    }
    return fp
}

; Reads the helper files (and HyperSleep.ahk) of a macro folder: file name -> text.
MacroCameraReadHelpers(root) {
    texts := Map()
    for file in ["SafeExit.ahk", "Roblox.ahk", "HyperSleep.ahk", "SpatialActions.ahk"] {
        path := RTrim(root, "\") "\lib\" file
        if FileExist(path)
            try texts[file] := FileRead(path, "UTF-8")
    }
    return texts
}

; ---- known profiles ----

; Profile id -> { id, macroVersion, executor, fingerprints, helpers }. A profile is "this camera, and the sequence of
; MacroCameraAlign that reproduces it". "wheel/1" is that sequence: drag the right button, WheelDown 30, optional walk.
MacroCameraKnownProfiles() {
    static profiles := ""
    if IsObject(profiles)
        return profiles
    profiles := Map()
    ; Hashes of Ultimate Macro 1.3.3e, 1.3.3f, 1.3.3g and 1.4.3 (Main.ahk and lib\SafeExit.ahk, lib\Roblox.ahk, lib\SpatialActions.ahk).
    ; All four are kept, so the Lab still works with an install of any of them. To audit a new macro version run
    ; tests\support\gen_macro_camera_profile.ahk, read what changed, and add a profile.
    fp := Map()
    fp["AlignCamera"] := "66fc08d69f3b989f"
    fp["ApplyStrategyMovement"] := "ff15a69c94b3f920"
    fp["BrawlerReposition"] := "7e55579a6835ba71"
    fp["CataclysmPath"] := "1d90dc9d1dd9ca27"
    fp["CheckTheMapF"] := "034075a2006a36c0"
    fp["CloneTower"] := "727710f3123a84c1"
    fp["CommandCoords"] := "d7ad7cb06ac440b9"
    fp["CoordMode"] := "9b3f73d6615c1641"
    fp["InputSettings"] := "ac5b0fb6282b878a"
    fp["LoadStrategyFile.move"] := "040e64de415ffc8b"
    fp["LoadStrategyFile.size"] := "a16ba7e64ae9ff2d"
    fp["ScaleX"] := "0b8cb64a647921ed"
    fp["ScaleY"] := "1c9f109d36c6c76a"
    fp["SendMode"] := "7be2b309995db0df"
    fp["SimplicityPath"] := "2aa5af042910db11"
    fp["SpawnTower"] := "f7ace062b3c90221"
    fp["SpecialMaps"] := "a03d476aad274133"
    fp["StartCamera"] := "ff0961f9631ce654"
    fp["closeChat"] := "d6a1416aff7135b0"
    fp["sX"] := "484e4a0c0168ae60"
    fp["sY"] := "61a00cf1f1c827d1"
    helpers := Map()
    helpers["BuildPlacementTargets"] := "73cee72419a352f4"
    helpers["BuildRuntimeMovedTowerVerificationTargets"] := "3b5e011ffbd34462"
    helpers["BuildRuntimeTrackedTowerSelectionTargets"] := "e484054d5ee8a213"
    helpers["HoldInput"] := "36b966cfef96bd32"
    helpers["ReleaseInput"] := "13cef314aceae90e"
    helpers["SpatialClick"] := "42a665ed354af4f6"
    helpers["SpatialClientSize"] := "838e0656ddeea245"
    helpers["SpatialEmitClick"] := "4b89420c80c782ad"
    helpers["SpatialEmitMove"] := "47b6a76016f34e1a"
    helpers["SpatialInClient"] := "06ecbe04330c666c"
    helpers["SpatialMove"] := "d8841d5475488f35"
    helpers["SpatialPanelClosePoints"] := "9591a7c7557854cf"
    helpers["SpatialSelectionStep"] := "53d9fef05bdde62b"
    helpers["SpatialValidPoint"] := "038342a57c1b6134"
    helpers["getRobloxPos"] := "8f71617207dee653"
    ; id says which macro code this is (kept per version, with its fingerprints). contract says which camera and geometry
    ; contract the calibrations (captures, zones, sessions) belong to. Rule: a new profile reuses the previous contract only
    ; when its audit shows no change to camera, movement, coordinate or placement geometry; otherwise it gets a new contract id.
    profiles["um133e-wheel/1"] := { id: "um133e-wheel/1", contract: "um133e-wheel/1", macroVersion: "1.3.3e", executor: "wheel/1", fingerprints: fp, helpers: helpers }
    ; Ultimate Macro 1.3.3f. Audited against 1.3.3e: only CloneTower (hologram cooldown detection and retry) plus
    ; the reload reason strings of BrawlerReposition and SimplicityPath changed. The camera, movement, scaling, placement
    ; geometry and input timing are the same, and every lib helper is byte-for-byte the same in its normal form.
    ; So it shares 1.3.3e's camera contract: only log text and the hologram cooldown detection changed, no geometry.
    fp := Map()
    fp["AlignCamera"] := "66fc08d69f3b989f"
    fp["ApplyStrategyMovement"] := "ff15a69c94b3f920"
    fp["BrawlerReposition"] := "5306e2a045ec1f68"
    fp["CataclysmPath"] := "1d90dc9d1dd9ca27"
    fp["CheckTheMapF"] := "034075a2006a36c0"
    fp["CloneTower"] := "4a9006b1a9699ead"
    fp["CommandCoords"] := "d7ad7cb06ac440b9"
    fp["CoordMode"] := "9b3f73d6615c1641"
    fp["InputSettings"] := "ac5b0fb6282b878a"
    fp["LoadStrategyFile.move"] := "040e64de415ffc8b"
    fp["LoadStrategyFile.size"] := "a16ba7e64ae9ff2d"
    fp["ScaleX"] := "0b8cb64a647921ed"
    fp["ScaleY"] := "1c9f109d36c6c76a"
    fp["SendMode"] := "7be2b309995db0df"
    fp["SimplicityPath"] := "46afbed6412287e1"
    fp["SpawnTower"] := "f7ace062b3c90221"
    fp["SpecialMaps"] := "a03d476aad274133"
    fp["StartCamera"] := "ff0961f9631ce654"
    fp["closeChat"] := "d6a1416aff7135b0"
    fp["sX"] := "484e4a0c0168ae60"
    fp["sY"] := "61a00cf1f1c827d1"
    helpers := Map()
    helpers["BuildPlacementTargets"] := "73cee72419a352f4"
    helpers["BuildRuntimeMovedTowerVerificationTargets"] := "3b5e011ffbd34462"
    helpers["BuildRuntimeTrackedTowerSelectionTargets"] := "e484054d5ee8a213"
    helpers["HoldInput"] := "36b966cfef96bd32"
    helpers["ReleaseInput"] := "13cef314aceae90e"
    helpers["SpatialClick"] := "42a665ed354af4f6"
    helpers["SpatialClientSize"] := "838e0656ddeea245"
    helpers["SpatialEmitClick"] := "4b89420c80c782ad"
    helpers["SpatialEmitMove"] := "47b6a76016f34e1a"
    helpers["SpatialInClient"] := "06ecbe04330c666c"
    helpers["SpatialMove"] := "d8841d5475488f35"
    helpers["SpatialPanelClosePoints"] := "9591a7c7557854cf"
    helpers["SpatialSelectionStep"] := "53d9fef05bdde62b"
    helpers["SpatialValidPoint"] := "038342a57c1b6134"
    helpers["getRobloxPos"] := "8f71617207dee653"
    profiles["um133f-wheel/1"] := { id: "um133f-wheel/1", contract: "um133e-wheel/1", macroVersion: "1.3.3f", executor: "wheel/1", fingerprints: fp, helpers: helpers }
    ; Ultimate Macro 1.3.3g (global timescale support). Audited against 1.3.3f: only the waits of CloneTower and
    ; BrawlerReposition changed (the retry waits: fixed Sleep -> GameRetryWait, which waits game time and polls the notice;
    ; and the wait parameter of CloneTower, now scaled like a .strat Sleep), and GameSleep and GameRetryWait were added. The camera, movement, scaling, placement
    ; geometry and input timing are the same, and every lib helper is byte-for-byte the same in its normal form.
    ; So it shares 1.3.3e's camera contract.
    fp := fp.Clone()
    fp["BrawlerReposition"] := "3a0119f15572e3aa"
    fp["CloneTower"] := "8022507f72b9e8e9"
    fp["GameRetryWait"] := "3dfdd0b60c9f0804"
    fp["GameSleep"] := "c1f6c3ca97195475"
    profiles["um133g-wheel/1"] := { id: "um133g-wheel/1", contract: "um133e-wheel/1", macroVersion: "1.3.3g", executor: "wheel/1", fingerprints: fp, helpers: helpers }
    ; Ultimate Macro 1.4.3 (pause key, Drop the Beat that no longer holds the strategy up, caps on the play clock). Audited against
    ; 1.3.3g: only CloneTower, BrawlerReposition and SpawnTower changed, and only in how their retry loops wait: a PauseGate() at the
    ; top of each loop, and their caps measured on the cap clock / pause clock (CapMark, CapExpired, PauseClockNow) instead of
    ; A_TickCount; CloneTower's pre-wait is StrategyWaitSleep. Every click, key, move, coordinate and delay that does not
    ; belong to a pause is the same, AlignCamera, ApplyStrategyMovement, ScaleX/ScaleY, sX/sY and every lib helper are
    ; byte-for-byte the same, and GameSleep and GameRetryWait are untouched.
    ; So it shares 1.3.3e's camera contract.
    fp := fp.Clone()
    fp["BrawlerReposition"] := "9dce4eccd9f6c736"
    fp["CloneTower"] := "7c2091de36848624"
    fp["SpawnTower"] := "c22457ee621eb4f6"
    profiles["um15-wheel/1"] := { id: "um15-wheel/1", contract: "um133e-wheel/1", macroVersion: "1.4.3", executor: "wheel/1", fingerprints: fp, helpers: helpers }
    return profiles
}

; ---- verify ----

; result: { ok, id, profile, reason, changed, missing, complete }.
;   ok        the camera is a known profile (only what was given is compared)
;   complete  the helper files were given too. Without them only Main.ahk was compared: use MacroCameraVerifyRoot.
;   changed   names of the functions or blocks that are not what the profile expects
;   missing   names that are not in the text at all
;   reason    a sentence that names every one of them
MacroCameraVerify(mainText, libTexts := 0) {
    fp := MacroCameraFingerprint(mainText)
    helperFp := IsObject(libTexts) ? MacroCameraHelperFingerprint(libTexts) : 0
    best := ""
    for id, profile in MacroCameraKnownProfiles() {
        diff := MacroCameraCompare(profile, fp, helperFp)
        score := diff.changed.Length + diff.missing.Length
        if (score = 0)
            return { ok: true, id: id, profile: profile, reason: "", changed: [], missing: [], complete: IsObject(libTexts) }
        if (!IsObject(best) || score < best.score)
            best := { score: score, profile: profile, changed: diff.changed, missing: diff.missing }
    }
    reason := "The macro's camera is not one that Strategy Lab knows"
    if IsObject(best) {
        reason .= " (closest known: " best.profile.id ")."
        if best.changed.Length
            reason .= " Changed: " MacroCameraJoin(best.changed) "."
        if best.missing.Length
            reason .= " Not found in the macro: " MacroCameraJoin(best.missing) "."
        return { ok: false, id: "", profile: 0, reason: reason, changed: best.changed, missing: best.missing, complete: IsObject(libTexts) }
    }
    return { ok: false, id: "", profile: 0, reason: reason ".", changed: [], missing: [], complete: IsObject(libTexts) }
}

MacroCameraCompare(profile, fp, helperFp) {
    changed := []
    missing := []
    for name, want in profile.fingerprints {
        got := fp.Has(name) ? fp[name] : ""
        if (got = "")
            missing.Push(name)
        else if (got != want)
            changed.Push(name)
    }
    if IsObject(helperFp) {
        for name, want in profile.helpers {
            got := helperFp.Has(name) ? helperFp[name] : ""
            if (got = "")
                missing.Push(name)
            else if (got != want)
                changed.Push(name)
        }
    }
    return { changed: changed, missing: missing }
}

MacroCameraJoin(items, sep := ", ") {
    out := ""
    for item in items
        out .= (A_Index > 1 ? sep : "") item
    return out
}

; Reads Main.ahk and the helper files of a macro folder and verifies all of it.
MacroCameraVerifyRoot(root) {
    mainPath := RTrim(root, "\") "\Main.ahk"
    if !FileExist(mainPath)
        return { ok: false, id: "", profile: 0, reason: "Main.ahk was not found next to the Lab.", changed: [], missing: ["Main.ahk"], complete: false }
    try text := FileRead(mainPath, "UTF-8")
    catch
        return { ok: false, id: "", profile: 0, reason: "Main.ahk could not be read.", changed: [], missing: ["Main.ahk"], complete: false }
    return MacroCameraVerify(text, MacroCameraReadHelpers(root))
}

; The macro's folder is the one above the script's (A_ScriptDir\..). Nothing else is searched: no Desktop scan.
MacroCameraFindRoot(scriptDir) {
    SplitPath(RTrim(scriptDir, "\"), , &parent)
    if (parent != "" && FileExist(parent "\Main.ahk") && DirExist(parent "\lib"))
        return parent
    return ""
}

; ---- policy per map ----

; The maps the macro treats apart, from its own list (global SpecialMaps := [...]).
MacroCameraSpecialMaps(mainText) {
    list := []
    if !RegExMatch(String(mainText), "im)^global\s+SpecialMaps\s*:=\s*\[([^\]]*)\]", &m)
        return list
    pos := 1
    while (found := RegExMatch(m[1], '"([^"]*)"', &item, pos)) {
        list.Push(item[1])
        pos := found + item.Len
    }
    return list
}

; What the Lab may do on a map.
;   normal    the macro aligns the camera the usual way
;   Cataclysm the macro runs CataclysmPath: AlignCamera with the movement, then one WheelUp; global calibration
;             (global.ini) does not apply because the zoom is different
;   Simplicity SimplicityPath: AlignCamera without the movement of the strategy (the macro never applies it there, so
;             the image, the zones and the session are always "nomove"), then a walk by time (`walk`) and a check that the
;             character arrived (MacroCameraWalkCheck); global calibration does not apply
;   any other special map without a handler: blocked, with the reason
; Returns { kind, map, blocked, reason, canAlign, zoomInSteps, handler, useGlobalCalibration, walk, ignoresMove }.
; walk: the legs the character walks after the alignment ([] on the other maps); ignoresMove: the movement of the strategy
; does not count on this map.
MacroCameraMapPolicy(map, specialMaps := 0) {
    if !IsObject(specialMaps)
        specialMaps := ["Simplicity", "Cataclysm"]
    name := Trim(String(map))
    special := false
    if (name != "") {
        for item in specialMaps {
            if (item = name)
                special := true
        }
    }
    if !special
        return { kind: "normal", map: name, blocked: false, reason: "", canAlign: true, zoomInSteps: 0, handler: "", useGlobalCalibration: true, walk: [], ignoresMove: false }
    if (name = "Cataclysm")
        return { kind: "special", map: name, blocked: false, reason: "", canAlign: true, zoomInSteps: 1, handler: "CataclysmPath", useGlobalCalibration: false, walk: [], ignoresMove: false }
    if (name = "Simplicity")
        return { kind: "special", map: name, blocked: false, reason: "", canAlign: true, zoomInSteps: 0, handler: "SimplicityPath", useGlobalCalibration: false
            , walk: MacroCameraSimplicityWalk(), ignoresMove: true }
    return { kind: "special", map: name, blocked: true, canAlign: false, zoomInSteps: 0, handler: "", useGlobalCalibration: false, walk: [], ignoresMove: false
        , reason: name " is a special map of the macro with no known handler in the Lab, so the camera cannot be reproduced. You can still edit on an imported image (not verified)." }
}

; SimplicityPath of the macro after AlignCamera(false, false): the legs the character walks, in order. keys: scan codes
; pressed in this order and released in this order; ms: how long they are held. Pinned to Main.ahk by
; tests\simplicity_walk.test.ahk.
MacroCameraSimplicityWalk() {
    return [{ keys: ["sc01f"], ms: 2500 }, { keys: ["sc01f", "sc020"], ms: 2000 }, { keys: ["sc01e"], ms: 125 }
        , { keys: ["sc01f", "sc020"], ms: 2000 }, { keys: ["sc011"], ms: 1300 }]
}

; The pause between two legs of a walk.
MacroCameraWalkPauseMs() {
    return 300
}

; How long a walk takes, in seconds (the legs and the pauses between them).
MacroCameraWalkSeconds(legs) {
    total := 0
    for leg in legs
        total += leg.ms + (A_Index > 1 ? MacroCameraWalkPauseMs() : 0)
    return total / 1000
}

; How the macro checks that the character arrived (the AdvancedImageSearch loop of SimplicityPath): up to `attempts`
; searches of Resources\Maps\<map>.png with the scales minScale..maxScale, retryMs apart, and it arrived when the score is
; above minScore.
MacroCameraWalkCheck() {
    return { attempts: 5, retryMs: 300, minScore: 0.65, minScale: 0.5, maxScale: 2 }
}

; The movement that counts on a map: the one of the strategy, except where the macro never applies it (policy.ignoresMove),
; where it is off. The one place that decides it: every key, image, zone, session and replay of the Lab takes its movement
; from here.
MacroCameraEffectiveMove(map, move, specialMaps := 0) {
    if (move.enabled && MacroCameraMapPolicy(map, specialMaps).ignoresMove)
        return MacroCameraParseMove("false", move.direction, move.duration)
    return move
}

; The same for a move key that comes as text (the interface sends the one of the open document).
MacroCameraEffectiveMoveKey(map, moveKey, specialMaps := 0) {
    return MacroCameraMapPolicy(map, specialMaps).ignoresMove ? "nomove" : moveKey
}

; ---- keys of images and sessions ----

; "Dead Ahead" -> "dead-ahead" (same rule the Lab has always used for map files).
MacroCameraMapKey(map) {
    key := StrLower(Trim(String(map)))
    key := RegExReplace(key, "[^a-z0-9]+", "-")
    return Trim(key, "-")
}

; <map>__<moveKey>: the camera image of a map with that initial movement.
MacroCameraImageKey(map, moveKey) {
    key := MacroCameraMapKey(map)
    if (key = "")
        return ""
    move := RegExReplace(String(moveKey), "[^A-Za-z0-9-]", "")
    return key "__" (move = "" ? "nomove" : move)
}

; The id that calibrations are stamped with (not profile.id: several macro versions can share one contract).
; A profile without its own contract falls back to its id, so its stamps never match another version's.
MacroCameraContractId(profile) {
    return profile.HasOwnProp("contract") && profile.contract != "" ? profile.contract : profile.id
}

; ---- camera session on disk ----
; A session says: the camera of this window was aligned for this map and this movement, so the character is where the
; strategy expects it and no input is needed to capture or replay again. It is a small INI file written to a temporary
; name and moved over the real one, with an end marker: a file that is not whole is "no session".

; pid + created: the Roblox PROCESS (id and creation time). The window handle alone is not enough: after a restart of
; the PC or of Roblox the handle can repeat, and the character is another one.
MacroCameraSessionNew(hwnd, contractId, map, moveKey, zoom, clientW, clientH, pid := 0, created := "") {
    return { hwnd: hwnd, contractId: contractId, map: MacroCameraMapKey(map), moveKey: moveKey, zoom: zoom, clientW: clientW, clientH: clientH
        , pid: pid, created: created }
}

; true when the file was written; false (never an exception) when it could not be.
MacroCameraSessionWrite(path, session) {
    text := "[Session]`r`n"
        . "hwnd=" session.hwnd "`r`n"
        . "contractId=" session.contractId "`r`n"
        . "map=" session.map "`r`n"
        . "moveKey=" session.moveKey "`r`n"
        . "zoom=" session.zoom "`r`n"
        . "clientW=" session.clientW "`r`n"
        . "clientH=" session.clientH "`r`n"
        . "pid=" session.pid "`r`n"
        . "created=" session.created "`r`n"
        . "Complete=1`r`n"
    temp := path ".tmp"
    try {
        try FileDelete(temp)
        FileAppend(text, temp, "UTF-8-RAW")
        FileMove(temp, path, 1)
        return true
    } catch {
        try FileDelete(temp)
        return false
    }
}

; The session, or 0 when there is none, the file is not whole or any field is not what it should be.
MacroCameraSessionRead(path) {
    if !FileExist(path)
        return 0
    try text := FileRead(path, "UTF-8-RAW")
    catch
        return 0
    read(key) => MacroCameraIniRead(text, "Session", key, "")
    if (read("Complete") != "1")
        return 0
    s := { hwnd: read("hwnd"), contractId: read("contractId"), map: read("map"), moveKey: read("moveKey"), zoom: read("zoom"), clientW: read("clientW"), clientH: read("clientH")
        , pid: read("pid"), created: read("created") }
    for field in ["hwnd", "zoom", "clientW", "clientH", "pid"] {
        if !RegExMatch(s.%field%, "^-?\d+$")
            return 0
        s.%field% := Integer(s.%field%)
    }
    for field in ["contractId", "map", "moveKey"] {
        if (s.%field% = "")
            return 0
    }
    ; a session from before the process was recorded, or one whose process could not be read, is no session
    if (s.pid <= 0 || !RegExMatch(s.created, "^\d+$"))
        return 0
    return s
}

; true when there is no session file any more.
MacroCameraSessionInvalidate(path) {
    try FileDelete(path)
    return !FileExist(path)
}

; Pure. session: what is on disk (or 0). want: { hwnd, contractId, map (key), moveKey, zoom, clientW, clientH, pid, created }.
; Returns { action, reason, confirmFresh }:
;   run_full        do the whole sequence once; the caller asks the user to confirm the character has just appeared
;                   (confirmFresh) because the sequence walks and must not walk twice
;   reuse           the session matches: zero inputs. MacroCameraEnsure still asks the user (confirm_reuse) before using it
;   refuse_respawn  the character already walked with another movement (or the view changed after it walked): do not
;                   walk again; ask the user to reappear
MacroCameraSessionDecide(session, want) {
    if !IsObject(session)
        return { action: "run_full", confirmFresh: true, reason: "There is no camera session: align once with a character that has just appeared." }
    if (want.pid <= 0 || want.created = "")
        return { action: "run_full", confirmFresh: true, reason: "The Roblox process could not be identified, so the camera session cannot be trusted." }
    if (session.pid != want.pid || session.created != want.created)
        return { action: "run_full", confirmFresh: true, reason: "Roblox was restarted since the camera was aligned (another process): the character is another one." }
    if (session.hwnd != want.hwnd)
        return { action: "run_full", confirmFresh: true, reason: "The Roblox window is not the one the camera was aligned in." }
    if (session.contractId != want.contractId)
        return { action: "run_full", confirmFresh: true, reason: "The camera contract changed since the camera was aligned (" session.contractId " -> " want.contractId ")." }
    if (session.map != want.map)
        return { action: "run_full", confirmFresh: true, reason: "The camera was aligned for another map (" session.map ")." }
    if (session.moveKey != want.moveKey)
        return { action: "refuse_respawn", confirmFresh: false
            , reason: "The character was left with the movement " session.moveKey " and this strategy needs " want.moveKey ". Respawn the character (press 'I respawned') and capture again." }
    if (session.zoom != want.zoom || session.clientW != want.clientW || session.clientH != want.clientH) {
        ; a map whose camera includes a walk (want.walks) leaves the character walked even though its moveKey is "nomove"
        if (session.moveKey != "nomove")
            return { action: "refuse_respawn", confirmFresh: false
                , reason: "The window size or the zoom changed after the character walked (" session.moveKey "). Respawn the character (press 'I respawned') and capture again." }
        if (want.HasOwnProp("walks") && want.walks)
            return { action: "refuse_respawn", confirmFresh: false
                , reason: "The window size or the zoom changed after the character walked. Respawn the character (press 'I respawned') and capture again." }
        return { action: "run_full", confirmFresh: true, reason: "The window size or the zoom changed since the camera was aligned." }
    }
    return { action: "reuse", confirmFresh: false, reason: "The camera session is still valid." }
}

; ---- image and calibration metadata ----
; Section [Camera] of <map>.meta.ini (or of a calibration file). Anything without a ContractId, or with another one, is
; "obsolete": the Lab shows it as legacy and does not use it for calibrated projection or replay. NOTHING is deleted.

MacroCameraMetaFields() {
    return [["contractId", "ContractId"], ["map", "Map"], ["moveKey", "MoveKey"], ["zoom", "ZoomInSteps"], ["moveEnabled", "MoveEnabled"]
        , ["moveDirection", "MoveDirection"], ["moveDuration", "MoveDuration"], ["clientW", "ClientW"], ["clientH", "ClientH"]
        , ["borderX", "BorderX"], ["borderY", "BorderY"], ["macroVersion", "MacroVersion"]]
}

; Writes the fields that are given, then the end marker. The other sections of the file are kept. false on failure.
; The old [Camera] section goes first, whole: a capture never inherits a key of an older one (a field that is not given
; now stays empty) and the old Complete=1 cannot vouch for a half-written new one. If anything fails the section is
; removed again (or, if that is not possible, marked Complete=0): the file is "incomplete", never half old and half new.
MacroCameraMetaWrite(path, fields) {
    try {
        if FileExist(path)
            IniDelete(path, "Camera")
        for pair in MacroCameraMetaFields() {
            if fields.HasOwnProp(pair[1])
                IniWrite(fields.%pair[1]%, path, "Camera", pair[2])
        }
        IniWrite(1, path, "Camera", "Complete")
        return true
    } catch {
        try {
            IniDelete(path, "Camera")
        } catch {
            try IniWrite(0, path, "Camera", "Complete")
        }
        return false
    }
}

; The metadata, or 0 when there is no file. Missing fields are "".
MacroCameraMetaRead(path) {
    if !FileExist(path)
        return 0
    meta := {}
    try {
        for pair in MacroCameraMetaFields()
            meta.%pair[1]% := IniRead(path, "Camera", pair[2], "")
        meta.complete := (IniRead(path, "Camera", "Complete", "") = "1")
    } catch {
        return 0
    }
    return meta
}

; { state: "current"|"obsolete", reason, field, detail }. `want` says what the metadata must agree with; only the
; fields it has are compared (an image is labelled with the move key, a calibration with the zoom and the height).
; reasons: no_meta, no_contract_id, incomplete, contract_changed, move_changed, zoom_changed, height_changed.
MacroCameraClassify(meta, want) {
    obsolete(reason, field := "", detail := "") => { state: "obsolete", reason: reason, field: field, detail: detail }
    if !IsObject(meta)
        return obsolete("no_meta")
    if (meta.contractId = "")
        return obsolete("no_contract_id", "contractId")
    if !meta.complete
        return obsolete("incomplete")
    if (meta.contractId != want.contractId)
        return obsolete("contract_changed", "contractId", meta.contractId " -> " want.contractId)
    if (want.HasOwnProp("moveKey") && meta.moveKey != want.moveKey)
        return obsolete("move_changed", "moveKey", meta.moveKey " -> " want.moveKey)
    if (want.HasOwnProp("zoom") && meta.zoom != want.zoom)
        return obsolete("zoom_changed", "zoom", meta.zoom " -> " want.zoom)
    if (want.HasOwnProp("clientH") && meta.clientH != want.clientH)
        return obsolete("height_changed", "clientH", meta.clientH " -> " want.clientH)
    return { state: "current", reason: "", field: "", detail: "" }
}
