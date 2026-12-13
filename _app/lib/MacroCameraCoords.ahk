#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\ReplayInput.ahk

; Coordinates and initial movement of a strategy, with the SAME rules as Ultimate Macro. Pure functions: no window, no
; input, no globals. The JavaScript twin is ui\macro-coords.js; both are tested against the same vector file, obtained by
; running the macro's real sX / sY / ScaleX / ScaleY and the real movement block of LoadStrategyFile.
;
; Strategy size: the macro reads [DO NOT EDIT] width / height with "1920" / "1090" as the default, so an ABSENT size is
; 1920x1090 everywhere. A height of 1090 means "window height": the window border comes off and the scale is 1009.

; ---- strategy size ----

; width / height as read from a strategy (any text). Blank = the macro's default. Something that is not a number is the
; default too, flagged "invalid" (the macro itself would stop with an error). 0 is kept: it means "do not scale".
MacroCameraNormalizeSize(width, height) {
    out := { width: 1920, height: 1090, defaultedWidth: true, defaultedHeight: true, invalid: false }
    w := Trim(String(width))
    h := Trim(String(height))
    if (w != "") {
        if IsNumber(w) {
            out.width := Integer(w)
            out.defaultedWidth := false
        } else {
            out.invalid := true
        }
    }
    if (h != "") {
        if IsNumber(h) {
            out.height := Integer(h)
            out.defaultedHeight := false
        } else {
            out.invalid := true
        }
    }
    return out
}

MacroCameraSizeFromText(stratText) {
    return MacroCameraNormalizeSize(MacroCameraIniRead(stratText, "DO NOT EDIT", "width", ""), MacroCameraIniRead(stratText, "DO NOT EDIT", "height", ""))
}

; ---- the macro's sX / sY (Main.ahk) and their inverse (lib\BatchB.ahk, UpdateStrategyAfterRetry) ----

; Strategy point -> pixel of the Roblox client.
;   W, H   strategy size (StrategyWidth, StrategyHeight)
;   cw, ch client size (getRobloxPos); bx, by = window border (client position minus window position)
; sX:  W = 0 -> x as is; W = 1920 and H = 1090 -> x - bx; then Round(x * (cw / W))
; sY:  H = 0 -> y as is; H = 1090 -> y - by and the scale is 1009; then Round(y * (ch / H))
MacroStratToClient(x, y, W, H, cw, ch, bx := 0, by := 0) {
    return { x: MacroStratToClientX(x, W, H, cw, bx), y: MacroStratToClientY(y, H, ch, by) }
}

MacroStratToClientX(baseX, W, H, cw, bx := 0) {
    if (W == 0)
        return baseX
    if (W == 1920 && H == 1090)
        baseX := baseX - bx
    return Round(baseX * (cw / W))
}

MacroStratToClientY(baseY, H, ch, by := 0) {
    if (H == 0)
        return baseY
    if (H == 1090) {
        baseY := baseY - by
        H := 1009
    }
    return Round(baseY * (ch / H))
}

; Pixel of the client -> strategy point (the exact inverse of the above, up to the pixel rounding).
MacroClientToStrat(px, py, W, H, cw, ch, bx := 0, by := 0) {
    baseX := W ? Round(px * W / cw) : px
    baseY := H ? Round(py * (H = 1090 ? 1009 : H) / ch) : py
    if (H = 1090) {
        if (W = 1920)
            baseX += bx
        baseY += by
    }
    return { x: baseX, y: baseY }
}

; ---- the rule of each command ----
; scaled  SpawnTower (SpawnTower does X := sX(X, StrategyWidth)), PursuitPatrol, EnforcerReposition and UseAbility
;         (ExecuteStep scales them with sX / sY)
; raw     CloneTower and BrawlerReposition: ExecuteStep passes the numbers of the strategy as they are
; click   Click: ScaleX / ScaleY with a fixed 1920x1009 base (the same base as lib\ReplayInput.ahk, not a copy)
; none    anything else has no coordinates
MacroCameraCommandRule(command) {
    switch StrLower(Trim(String(command))) {
        case "spawntower", "pursuitpatrol", "enforcerreposition", "useability":
            return { mode: "scaled" }
        case "clonetower", "brawlerreposition":
            return { mode: "raw" }
        case "click":
            return { mode: "click", baseW: ReplayInput.BaseWidth, baseH: ReplayInput.BaseHeight }
        default:
            return { mode: "none" }
    }
}

; Pixel of the client for a point of a command. Throws when the command has no coordinates.
MacroCameraCommandToClient(command, x, y, W, H, cw, ch, bx := 0, by := 0) {
    rule := MacroCameraCommandRule(command)
    switch rule.mode {
        case "scaled":
            at := MacroStratToClient(x, y, W, H, cw, ch, bx, by)
            return { x: at.x, y: at.y, mode: "scaled" }
        case "raw":
            return { x: x, y: y, mode: "raw" }
        case "click":
            return { x: ReplayInputScale(x, cw, rule.baseW), y: ReplayInputScale(y, ch, rule.baseH), mode: "click" }
    }
    throw ValueError(command " has no coordinates")
}

; ---- raw coordinates against the current client ----

; The client size a strategy was recorded for: W wide and H high, where 1090 means a 1009 client. free = nothing to
; compare against (a size of 0 means "unscaled").
MacroCameraReferenceClient(W, H) {
    if (W == 0 || H == 0)
        return { width: W, height: H, free: true }
    return { width: W, height: (H == 1090) ? 1009 : H, free: false }
}

; Raw coordinates (CloneTower, BrawlerReposition) land where the strategy says only if the client has the size it was
; recorded for. displaced = they will land somewhere else; reason is a sentence for the warning.
MacroCameraRawMismatch(W, H, cw, ch) {
    ref := MacroCameraReferenceClient(W, H)
    out := { displaced: false, expectedW: ref.width, expectedH: ref.height, clientW: cw, clientH: ch, reason: "" }
    if (ref.free)
        return out
    if (cw != ref.width || ch != ref.height) {
        out.displaced := true
        out.reason := "This strategy was made for a " ref.width "x" ref.height " client but Roblox is " cw "x" ch
            . "; the macro uses these coordinates as they are, so they land displaced."
    }
    return out
}

; How far a raw point lands from where the scaled rule would put it: raw minus scaled, in client pixels.
MacroCameraRawOffset(x, y, W, H, cw, ch, bx := 0, by := 0) {
    at := MacroStratToClient(x, y, W, H, cw, ch, bx, by)
    return { dx: x - at.x, dy: y - at.y }
}

; ---- initial movement: LoadStrategyFile (Main.ahk) ----

; Same parse as the macro. The inputs are the raw values of moveEnabled, moveDirection, moveDuration and the old
; moveDown (IniRead trims them, so does this). Returns { enabled, direction, duration, moveKey }.
;   moveEnabled given: "true" or "1" is on, anything else off; a direction that is not W/A/S/D is W; a duration that is
;   not a number is 750 (it keeps the direction and duration even when it is off)
;   moveEnabled blank: moveDown = "true" means S for 750 ms, otherwise no movement (W, 750)
MacroCameraParseMove(enabled, dir, dur, moveDown := "false") {
    enabled := Trim(String(enabled))
    dir := Trim(String(dir))
    dur := Trim(String(dur))
    moveDown := Trim(String(moveDown))
    if (enabled != "") {
        on := (enabled = "true" || enabled = "1") ? true : false
        direction := (dir != "" && (dir = "W" || dir = "A" || dir = "S" || dir = "D")) ? dir : "W"
        duration := IsNumber(dur) ? Integer(dur) : 750
    } else if (moveDown = "true") {
        on := true, direction := "S", duration := 750
    } else {
        on := false, direction := "W", duration := 750
    }
    return { enabled: on, direction: direction, duration: duration, moveKey: MacroCameraMoveKey(on, direction, duration) }
}

; "nomove" or the direction and time: "S1000". It names the camera state a strategy needs, so it is file-safe.
MacroCameraMoveKey(enabled, direction, duration) {
    if !enabled
        return "nomove"
    return RegExReplace(StrUpper(direction) duration, "[^A-Za-z0-9-]", "")
}

MacroCameraMoveFromText(stratText) {
    return MacroCameraParseMove(MacroCameraIniRead(stratText, "Settings", "moveEnabled", ""), MacroCameraIniRead(stratText, "Settings", "moveDirection", ""),
        MacroCameraIniRead(stratText, "Settings", "moveDuration", ""), MacroCameraIniRead(stratText, "Settings", "moveDown", "false"))
}

; The text of a .strat as the macro's IniRead sees it. IniRead (GetPrivateProfileString) knows two encodings: UTF-16 LE, with
; or without BOM, and the ANSI code page of Windows for everything else, UTF-8 included. So the accents of a UTF-8 file come
; out as the macro gets them, not as they were written, and the three bytes of a UTF-8 BOM stay in front of the first line: a
; [Settings] there does not exist for the macro (its movement is off, its size is the default). IsTextUnicode tells
; both apart as IniRead did in every file they were compared with. "" when the file cannot be read.
MacroCameraReadStratText(path) {
    try {
        bytes := FileRead(path, "RAW")
        if !DllCall("advapi32\IsTextUnicode", "Ptr", bytes, "Int", bytes.Size, "Ptr", 0, "Int")
            return StrGet(bytes, bytes.Size, "CP0")
        bom := (NumGet(bytes, 0, "UShort") = 0xFEFF) ? 2 : 0
        return StrGet(bytes.Ptr + bom, (bytes.Size - bom) // 2, "UTF-16")
    }
    return ""
}

; `text` as the macro would read the FILE at `path`: when the file starts with a UTF-8 BOM and the text (read without it,
; or edited in memory) does not, the BOM goes back at the start. The text is returned as it is otherwise.
MacroCameraWithBomOf(path, text) {
    text := String(text)
    if (SubStr(text, 1, 1) = Chr(0xFEFF))
        return text
    try {
        ; FileOpen in text mode skips a BOM, so the bytes are read whole.
        bytes := FileRead(path, "RAW")
    } catch {
        return text
    }
    return (bytes.Size >= 3 && NumGet(bytes, 0, "UChar") = 0xEF && NumGet(bytes, 1, "UChar") = 0xBB && NumGet(bytes, 2, "UChar") = 0xBF) ? Chr(0xFEFF) text : text
}

; IniRead on a TEXT (what the Lab has in memory): the same answers as IniRead on a file. Section and key are not case
; sensitive; the key and the value are trimmed; a value in quotes loses them; "; ..." lines are comments; only the first
; section of a name is read; the first key of a name wins; a key with an empty value is "", a missing key is the fallback.
; A U+FEFF at the very start of the text (the BOM of the file) makes the first line unreadable as a section header, like
; in IniRead on the file: it is never trimmed away.
MacroCameraIniRead(text, section, key, fallback := "") {
    inside := false
    seen := false
    wantSection := StrLower(Trim(section))
    wantKey := StrLower(Trim(key))
    for rawLine in StrSplit(String(text), "`n", "`r") {
        line := Trim(rawLine)
        if (line = "")
            continue
        if (SubStr(line, 1, 1) = "[") {
            close := InStr(line, "]")
            if (close > 1) {
                name := StrLower(Trim(SubStr(line, 2, close - 2)))
                if inside
                    return fallback
                if (name = wantSection && !seen) {
                    inside := true
                    seen := true
                }
                continue
            }
        }
        if (!inside || SubStr(line, 1, 1) = ";")
            continue
        eq := InStr(line, "=")
        if (eq < 2)
            continue
        if (StrLower(Trim(SubStr(line, 1, eq - 1))) != wantKey)
            continue
        value := Trim(SubStr(line, eq + 1))
        len := StrLen(value)
        if (len >= 2) {
            first := SubStr(value, 1, 1)
            if ((first = '"' || first = "'") && SubStr(value, len) = first)
                value := SubStr(value, 2, len - 2)
        }
        return value
    }
    return fallback
}
