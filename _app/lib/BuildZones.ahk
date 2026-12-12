#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\CameraLibrary.ahk

; The no-build zones of a map: where the game paints the ground salmon while a tower is in hand. The editor detects them
; from two captures (ui\build-zones.js) and hands the host a text (BZ1 or BZ2;<w>x<h>;s<scale>;<plane>;<runs>); this module
; only stores, validates and returns that text. It computes no geometry and sends no input.
;
; Files live in the map library, next to the camera images, one per map, initial movement and plane:
;   <dir>\<map>__<moveKey>__<plane>.zones      the text (UTF-8, no BOM)
;   <dir>\<map>__<moveKey>__<plane>.meta.ini   [Camera] (the same fields as an image: it expires when the camera changes)
;                                              [Zones] Plane, Width, Height, SavedAt
; A zone whose camera is not the current one is "outdated": it is reported, never applied, never deleted; when a new one
; has to take its place the old files are renamed to <name>.outdated-<stamp>.<ext>.

BuildZonesMaxText() {
    return 2000000
}

BuildZonesPlanes() {
    return ["ground", "cliff"]
}

BuildZonesPlaneOk(plane) {
    for p in BuildZonesPlanes() {
        if (p == plane)
            return true
    }
    return false
}

; <map>__<moveKey>__<plane>, or "" when the map has no usable name or the plane is unknown. Only letters, digits and
; dashes survive, so a map name or movement can never point outside the folder.
BuildZonesKey(map, moveKey, plane) {
    if !BuildZonesPlaneOk(plane)
        return ""
    base := MacroCameraImageKey(map, moveKey)
    return base = "" ? "" : base "__" plane
}

BuildZonesPath(dir, map, moveKey, plane) {
    key := BuildZonesKey(map, moveKey, plane)
    return key = "" ? "" : dir "\" key ".zones"
}

BuildZonesMetaPath(dir, map, moveKey, plane) {
    key := BuildZonesKey(map, moveKey, plane)
    return key = "" ? "" : dir "\" key ".meta.ini"
}

; Base 36 of a run length (digits and lower case letters), -1 when it is not one.
BuildZonesRun(token) {
    if !RegExMatch(token, "^[0-9a-z]{1,8}$")
        return -1
    n := 0
    loop parse token {
        code := Ord(A_LoopField)
        n := n * 36 + (code <= 57 ? code - 48 : code - 87)
    }
    return n
}

; { ok, reason, width, height, scale, plane } of a zone text. Never throws. `plane` (optional) must match the text's plane.
; The runs go over the cells of the mask in row order and must cover it exactly. BZ1: lengths that alternate free, zone, free...
; BZ2: each length comes after its state (0 free, 1 zone, 2 ground that nobody could observe).
BuildZonesValidate(text, plane := "") {
    fail(reason) => { ok: false, reason: reason, width: 0, height: 0, scale: 0, plane: "" }
    try {
        if (IsObject(text) || Type(text) != "String")
            return fail("The zone text is not text.")
        if (text = "")
            return fail("The zone text is empty.")
        if (StrLen(text) > BuildZonesMaxText())
            return fail("The zone text is too large.")
        parts := StrSplit(text, ";")
        if (parts.Length != 5)
            return fail("The zone text does not have the expected parts.")
        withStates := (parts[1] == "BZ2")
        if (!withStates && parts[1] !== "BZ1")
            return fail("Unsupported zone text version.")
        if !RegExMatch(parts[2], "^(\d{1,5})x(\d{1,5})$", &size)
            return fail("The zone text has a bad client size.")
        if !RegExMatch(parts[3], "^s([1-8])$", &sc)
            return fail("The zone text has a bad scale.")
        width := Integer(size[1]), height := Integer(size[2]), scale := Integer(sc[1])
        if (width < 1 || height < 1 || width > 8192 || height > 8192)
            return fail("The zone text has a bad client size.")
        if !BuildZonesPlaneOk(parts[4])
            return fail("The zone text has an unknown plane.")
        if (plane != "" && parts[4] != plane)
            return fail("The zone text is for the " parts[4] " plane, not " plane ".")
        cells := Ceil(width / scale) * Ceil(height / scale)
        runs := StrSplit(parts[5], ",")
        if (runs.Length < 1 || runs.Length > cells + 1)
            return fail("The zone text has a bad number of runs.")
        total := 0
        for token in runs {
            if (withStates && !InStr("012", SubStr(token, 1, 1)))
                return fail("The zone text has a bad run.")
            n := BuildZonesRun(withStates ? SubStr(token, 2) : token)
            if (n < 0)
                return fail("The zone text has a bad run.")
            total += n
            if (total > cells)
                return fail("The runs of the zone text exceed the mask.")
        }
        if (total != cells)
            return fail("The runs of the zone text do not cover the mask.")
        return { ok: true, reason: "", width: width, height: height, scale: scale, plane: parts[4] }
    } catch {
        return fail("The zone text could not be read.")
    }
}

; What the host does with the answer of the camera before a zone capture. Capturing zones never aligns the camera: only a
; session the user confirms as untouched may be used.
;   -> { proceed, action, code, reason }   proceed = capture now; otherwise the host answers { action, code, reason }
BuildZonesGate(ensure) {
    refuse(action, code, reason) => { proceed: false, action: action, code: code, reason: reason }
    if !IsObject(ensure) || !ensure.HasOwnProp("action")
        return refuse("error", "no_answer", "The camera module gave no answer, so nothing was captured.")
    action := ensure.action
    reason := ensure.HasOwnProp("reason") ? ensure.reason : ""
    if (action = "reuse")
        return { proceed: true, action: "reuse", code: "", reason: reason }
    if (action = "confirm_reuse")
        return refuse("confirm_reuse", "", reason)
    if (action = "blocked")
        return refuse("blocked", "", reason)
    if (action = "error")
        return refuse("error", ensure.HasOwnProp("code") ? ensure.code : "error", reason)
    if (action = "confirm_fresh" || action = "refuse_respawn" || action = "run_full")
        return refuse("error", "needs_alignment"
            , "The camera would have to be aligned first, and capturing zones never sends input. Capture the map with Capture "
            . "(that aligns the camera), do not move the camera afterwards, then capture the zones. " reason)
    return refuse("error", "unknown_action", "The camera module answered something unexpected, so nothing was captured.")
}

; The map image a zone capture is compared with: a verified lossless capture of the same client. `found` is what
; CameraLibraryFindImage returned; w and h the client of the capture about to be made.
BuildZonesBaseCheck(found, w, h) {
    refuse(code, reason) => { ok: false, code: code, reason: reason }
    if !IsObject(found) || !found.HasOwnProp("state") || found.state != "current" || !found.HasOwnProp("path") || found.path = ""
        return refuse("no_base_map", "There is no verified capture of this map for this camera. Capture the map first (with the camera untouched), then the zones.")
    SplitPath(found.path, , , &ext)
    ext := StrLower(ext)
    if (ext != "png" && ext != "bmp")
        return refuse("no_base_map", "The saved map image is not lossless. Capture the map first, then the zones.")
    meta := found.HasOwnProp("meta") ? found.meta : 0
    if !IsObject(meta) || !meta.HasOwnProp("clientW") || !meta.HasOwnProp("clientH") || !IsNumber(meta.clientW) || !IsNumber(meta.clientH)
        return refuse("no_base_map", "The saved map image does not say which client it was captured from. Capture the map again first.")
    if (Integer(meta.clientW) != w || Integer(meta.clientH) != h)
        return refuse("client_changed", "The Roblox window is " w "x" h " but the saved map was captured at " meta.clientW "x" meta.clientH ". Capture the map again, then the zones.")
    return { ok: true, code: "", reason: "" }
}

; Saves a zone text. fields = the [Camera] fields of the capture (as for an image: contractId, map, moveKey, zoom, clientW,
; clientH, macroVersion). Returns { ok, path, reason }. Never throws.
; The old zone is renamed aside together with its metadata. If the new one or its metadata cannot be written, both go back; once
; the new one is complete, an old zone of the same camera is deleted and one of another camera stays aside.
BuildZonesSave(dir, map, moveKey, plane, text, fields) {
    fail(reason) => { ok: false, path: "", reason: reason }
    temp := ""
    aside := []
    placed := false
    crit := ""
    try {
        key := BuildZonesKey(map, moveKey, plane)
        if (key = "")
            return fail("The map or the plane has no usable name.")
        check := BuildZonesValidate(text, plane)
        if !check.ok
            return fail(check.reason)
        if !IsObject(fields) || !fields.HasOwnProp("contractId") || fields.contractId = ""
            return fail("The camera is not verified, so the zone cannot be labelled with it.")
        if !fields.HasOwnProp("clientW") || !fields.HasOwnProp("clientH") || fields.clientW != check.width || fields.clientH != check.height
            return fail("The client size of the zone text and of the camera do not agree.")
        path := dir "\" key ".zones"
        metaPath := dir "\" key ".meta.ini"
        temp := path ".sle-" A_TickCount ".tmp"
        if !DirExist(dir)
            DirCreate(dir)
        try FileDelete(temp)
        FileAppend(text, temp, "UTF-8-RAW")
        if !FileExist(temp) || FileGetSize(temp) != StrLen(text)
            throw Error("The zone file was not written completely.")
        want := { contractId: fields.contractId, moveKey: fields.HasOwnProp("moveKey") ? fields.moveKey : moveKey, zoom: fields.HasOwnProp("zoom") ? fields.zoom : 0 }
        drop := !FileExist(path) || MacroCameraClassify(MacroCameraMetaRead(metaPath), want).state = "current"
        ; From setting the old zone aside until the new one has its metadata (or the old one is back), a timer or the window
        ; closing must not run: the zone would be missing or without the metadata of its camera.
        crit := Critical("On")
        aside := CameraLibraryArchive(dir, key, ["zones", "meta.ini"])
        FileMove(temp, path)
        placed := true
        if !MacroCameraMetaWrite(metaPath, fields)
            throw Error("its camera metadata could not be written.")
        IniWrite(plane, metaPath, "Zones", "Plane")
        IniWrite(check.width, metaPath, "Zones", "Width")
        IniWrite(check.height, metaPath, "Zones", "Height")
        IniWrite(FormatTime(, "yyyy-MM-dd HH:mm:ss"), metaPath, "Zones", "SavedAt")
    } catch as err {
        if (temp != "")
            try FileDelete(temp)
        ; if the new zone or its metadata cannot be removed, the old ones stay aside: they are never mixed
        try {
            if placed {
                FileDelete(path)
                if FileExist(metaPath)
                    FileDelete(metaPath)
            }
            CameraLibraryUnarchive(aside)
        }
        return fail("The zone could not be saved: " err.Message)
    } finally {
        if (crit != "")
            Critical(crit)
    }
    if drop {
        for item in aside
            try FileDelete(item.to)    ; one that cannot be deleted is just one more archived zone
    }
    return { ok: true, path: path, reason: "" }
}
; { ok, found, state: current | outdated, text, savedAt, width, height, plane, reason, code }.
;   want = { contractId, moveKey, zoom [, clientW, clientH] }: what a capture made now would be.
; Not found is not an error. A file of another camera is "outdated" and carries no text. A damaged file is { ok: false,
; code: "corrupt" }. Nothing is deleted or changed. Never throws.
BuildZonesLoad(dir, map, moveKey, plane, want) {
    key := BuildZonesKey(map, moveKey, plane)
    out := { ok: true, found: false, state: "none", text: "", savedAt: "", width: 0, height: 0, plane: plane, reason: "", code: "" }
    if (key = "") {
        out.ok := false, out.code := "bad_request", out.reason := "The map or the plane has no usable name."
        return out
    }
    path := dir "\" key ".zones"
    metaPath := dir "\" key ".meta.ini"
    if !FileExist(path)
        return out
    out.found := true
    try {
        if (FileGetSize(path) > BuildZonesMaxText() + 16)
            throw Error("The zone file is too large.")
        meta := MacroCameraMetaRead(metaPath)
        verdict := MacroCameraClassify(meta, want)
        if (verdict.state = "current" && want.HasOwnProp("clientW") && IsObject(meta) && meta.clientW != want.clientW)
            verdict := { state: "obsolete", reason: "width_changed" }
        if (verdict.state != "current") {
            out.state := "outdated"
            out.reason := "The zone was captured with another camera (" verdict.reason ") and is not used. Capture it again."
            return out
        }
        text := FileRead(path, "UTF-8-RAW")
        check := BuildZonesValidate(Trim(text, "`r`n"), plane)
        if !check.ok
            throw Error(check.reason)
        out.state := "current"
        out.text := Trim(text, "`r`n")
        out.width := check.width
        out.height := check.height
        out.savedAt := IniRead(metaPath, "Zones", "SavedAt", "")
    } catch as err {
        out.ok := false
        out.found := true
        out.state := "none"
        out.text := ""
        out.code := "corrupt"
        out.reason := "The saved zone could not be read: " err.Message
    }
    return out
}

; The JSON the UI receives.
BuildZonesJson(r) {
    q(value) => CameraLibraryQuote(value)
    flag(name) => r.HasOwnProp(name) ? (r.%name% ? "true" : "false") : "false"
    text(name) => r.HasOwnProp(name) ? q(r.%name%) : '""'
    num(name) => r.HasOwnProp(name) && IsNumber(r.%name%) ? r.%name% : 0
    return "{" '"ok":' flag("ok") ',"found":' flag("found") ',"state":' text("state") ',"plane":' text("plane")
        . ',"code":' text("code") ',"reason":' text("reason") ',"savedAt":' text("savedAt")
        . ',"width":' num("width") ',"height":' num("height") ',"text":' text("text") "}"
}
