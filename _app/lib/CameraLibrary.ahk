#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\MacroCameraAlign.ahk

; What the editor host and the Sandbox runner share around the camera module, kept out of both scripts so it can be
; tested without a window: the macro root and its contract, the plan of the camera for a replay (what will be sent
; before anything is), the answer of the host to the UI, and the library of camera images and calibrations.
;
; Nothing here is ever deleted. An image or a calibration that does not belong to the camera of the macro in use
; ("obsolete": no ContractId, another contract, another movement, another zoom or height) is shown as "outdated", is not
; used for calibrated projection, and, when a new file has to take its place, is renamed to <name>.outdated-<stamp>.<ext>.
; So is a verified capture when the user imports an image over it. Images the user imported are "unverified": they still
; work for editing.

; ---- macro root and contract ----

; The macro folder: the one above the editor's own folder (appDir = the _app folder) first, then the one the user chose
; in the editor (savedRoot). The Desktop is not searched. "" when none has Main.ahk and lib.
CameraLibraryFindRoot(appDir, savedRoot := "") {
    root := MacroCameraFindRoot(appDir)
    if (root != "")
        return root
    saved := RTrim(Trim(String(savedRoot), '"'), "\/")
    if (saved != "" && FileExist(saved "\Main.ahk") && DirExist(saved "\lib"))
        return saved
    return ""
}

; { ok, root, mainPath, version, profile, id, reason, changed, missing, specialMaps }
; reason names what changed in the macro ("Changed: AlignCamera, sY. Not found in the macro: closeChat.").
CameraLibraryContract(root) {
    out := { ok: false, root: root, mainPath: "", version: "", profile: 0, id: "", reason: "The macro folder was not found.", changed: [], missing: [], specialMaps: [] }
    if (root = "")
        return out
    out.mainPath := RTrim(root, "\/") "\Main.ahk"
    verdict := MacroCameraVerifyRoot(root)
    out.ok := verdict.ok ? true : false
    out.profile := verdict.profile
    ; id is the camera contract that calibrations are stamped with, not the profile id (see MacroCameraContractId).
    out.id := IsObject(verdict.profile) ? MacroCameraContractId(verdict.profile) : verdict.id
    out.reason := verdict.reason
    out.changed := verdict.changed
    out.missing := verdict.missing
    try {
        text := FileRead(out.mainPath, "UTF-8")
        if RegExMatch(text, 'm)^\s*ver\s*:=\s*"([^"]+)"', &vm)
            out.version := vm[1]
        out.specialMaps := MacroCameraSpecialMaps(text)
    }
    return out
}

; The camera session shared by the editor and the runner (one file, so the character is never walked twice).
CameraLibrarySessionPath() {
    dir := A_AppData "\Ultimate_Macro\StrategyLabEditor"
    if !DirExist(dir)
        DirCreate(dir)
    return dir "\camera-session.ini"
}

; ---- the plan of the camera for a replay (nothing is sent) ----

; { action: blocked | reuse | refuse_respawn | run_full, reason, policy, confirmFresh, confirmReuse }
; reuse always carries confirmReuse: a matching session is only used when the user says the camera is as it was left.
CameraLibraryPlan(profile, map, move, sessionPath, hwnd, clientW, clientH, specialMaps := 0) {
    policy := MacroCameraMapPolicy(map, specialMaps)
    if policy.blocked
        return { action: "blocked", reason: policy.reason, policy: policy, confirmFresh: false, confirmReuse: false }
    move := MacroCameraEffectiveMove(map, move, specialMaps)
    ; the checks of the sequence come before any question: what it would refuse is reported as blocked, nothing is asked
    problem := MacroCameraInputProblem(move, clientW, clientH, policy.walk)
    if IsObject(problem)
        return { action: "blocked", reason: problem.message, policy: policy, confirmFresh: false, confirmReuse: false }
    want := MacroCameraWant(hwnd, profile, map, move, policy, clientW, clientH)
    decision := MacroCameraSessionDecide(MacroCameraSessionRead(sessionPath), want)
    return { action: decision.action, reason: decision.reason, policy: policy, confirmFresh: decision.confirmFresh
        , confirmReuse: decision.action = "reuse" }
}

; The camera paragraph of the confirmation of the replay. When the plan walks the character, the question of the
; confirmation is whether it has just appeared: a Yes is then the freshConfirmed of MacroCameraEnsure.
CameraLibraryPlanText(plan, move) {
    if (plan.action = "reuse")
        return "Camera: the camera session matches this window, map and movement, so nothing will be sent to align it (the character does not walk again), as long as you confirm the camera is exactly as the Lab left it."
    if (plan.action = "run_full") {
        walk := move.enabled
            ? "then walk " move.direction " for " move.duration " ms ONCE"
            : "this strategy has no initial movement, so the character will not walk"
        ; the movement of the strategy does not count there: the character does the walk of the macro (SimplicityPath) once
        if plan.policy.walk.Length
            walk := "then walk the route of the macro on " plan.policy.map " (about " Round(MacroCameraWalkSeconds(plan.policy.walk)) " seconds, ONCE)"
        zoom := plan.policy.zoomInSteps > 0 ? " (" plan.policy.map " keeps the camera " plan.policy.zoomInSteps " zoom step closer)" : ""
        return "Camera: it will align the camera with the macro's own sequence" zoom "; " walk ". "
            . plan.reason
    }
    return "Camera: " plan.reason
}

; The closing question: with a walk to do, "Yes" says the character has just appeared.
CameraLibraryQuestion(plan, move) {
    if (plan.action = "run_full" && plan.confirmFresh)
        return "Has your character JUST appeared (it has not moved or walked since it spawned)?`n"
            . "Yes = I confirm it just appeared: align the camera" (move.enabled || plan.policy.walk.Length ? " and walk once" : "") " and run the replay.`n"
            . "No = cancel; nothing is sent to Roblox."
    if (plan.action = "reuse" && plan.confirmReuse)
        return "Is the camera exactly as the Lab left it? You have not respawned, changed match or moved the camera.`n"
            . "Yes = it is: nothing is sent to align it and the replay runs.`n"
            . "No = cancel; nothing is sent to Roblox. Press 'My character respawned' in the editor, then run the replay again."
    return "Run the replay?"
}

; Commands that use their coordinates as they are (CloneTower, BrawlerReposition) land displaced when the client is not the
; size the strategy was made for. names = the command names of the replay. "" when there is nothing to say.
CameraLibraryRawWarning(names, W, H, cw, ch) {
    count := 0
    for name in names {
        if (MacroCameraCommandRule(name).mode = "raw")
            count += 1
    }
    if (count = 0)
        return ""
    mismatch := MacroCameraRawMismatch(W, H, cw, ch)
    if !mismatch.displaced
        return ""
    return "Warning: " count " raw-coordinate command" (count = 1 ? "" : "s") " (CloneTower / BrawlerReposition). " mismatch.reason
}

; ---- the host's answer to the UI ----

CameraLibraryQuote(value) {
    s := String(value)
    s := StrReplace(s, "\", "\\")
    s := StrReplace(s, '"', '\"')
    s := StrReplace(s, "`r", "\r")
    s := StrReplace(s, "`n", "\n")
    s := StrReplace(s, "`t", "\t")
    return '"' s '"'
}

; MacroCameraEnsure that never throws: an error becomes { action: "error", code, reason }.
; code: a MacroCameraError reason (unknown_profile, move_too_long, move_refused, client_unusable, coord_mode, walk_unconfirmed),
; roblox_not_active / roblox_closed (GameFocusError) or camera_failed.
CameraLibraryEnsure(hwnd, profile, map, move, sessionPath, opts := 0) {
    try {
        return MacroCameraEnsure(hwnd, profile, map, move, sessionPath, opts)
    } catch as err {
        code := (err is MacroCameraError || err is GameFocusError) ? err.reason : "camera_failed"
        return { action: "error", code: code, reason: err.Message }
    }
}

; The JSON the UI receives. action: confirm_fresh | confirm_reuse | refuse_respawn | blocked | reuse | run_full | error.
; ok = the camera is ready (reuse or run_full). extra = ready-made JSON members (starting with a comma) to append.
CameraLibraryResultJson(result, extra := "") {
    ok := (result.action = "reuse" || result.action = "run_full")
    code := result.HasOwnProp("code") ? result.code : ""
    return "{" '"ok":' (ok ? "true" : "false") ',"action":' CameraLibraryQuote(result.action)
        . ',"code":' CameraLibraryQuote(code) ',"reason":' CameraLibraryQuote(result.reason) extra "}"
}

; ---- the library of camera images (one image per map and initial movement: <map>__<moveKey>) ----

CameraLibraryExts() {
    return ["png", "jpg", "jpeg", "bmp"]
}

; The metadata of an image: [Camera] (ContractId...) written by a verified capture, [Capture] Stage written by every
; writer. "manual-import" = the user brought the image.
CameraLibraryImported(metaPath) {
    if !FileExist(metaPath)
        return false
    try return (IniRead(metaPath, "Capture", "Stage", "") = "manual-import")
    return false
}

; { path, state: current | outdated | unverified | none, reason, source, key, meta }
;   want  { contractId, moveKey, zoom } (what a capture made now would be)
;   bundledDirs  folders with background images that come with the Lab or the macro (always "unverified")
; The usable ones (current, then unverified) come first; an outdated one is only returned when nothing usable exists.
CameraLibraryFindImage(cameraDir, map, moveKey, want, bundledDirs := 0) {
    key := MacroCameraImageKey(map, moveKey)
    mapKey := MacroCameraMapKey(map)
    none := { path: "", state: "none", reason: "", source: "", key: key, meta: 0 }
    if (key = "")
        return none
    outdated := 0
    for ext in CameraLibraryExts() {
        path := cameraDir "\" key "." ext
        if !FileExist(path)
            continue
        metaPath := cameraDir "\" key ".meta.ini"
        meta := MacroCameraMetaRead(metaPath)
        ; before the camera: an older version could leave the [Camera] of a replaced capture next to an import
        if CameraLibraryImported(metaPath)
            return { path: path, state: "unverified", reason: "imported", source: "map-library-cache", key: key, meta: meta }
        verdict := MacroCameraClassify(meta, want)
        if (verdict.state = "current")
            return { path: path, state: "current", reason: "", source: "map-library-cache", key: key, meta: meta }
        if !IsObject(outdated)
            outdated := { path: path, state: "outdated", reason: verdict.reason, source: "map-library-cache", key: key, meta: meta }
    }
    ; the image of the old library: one per map, no movement in the name
    for ext in CameraLibraryExts() {
        path := cameraDir "\" mapKey "." ext
        if !FileExist(path)
            continue
        metaPath := cameraDir "\" mapKey ".meta.ini"
        if CameraLibraryImported(metaPath)
            return { path: path, state: "unverified", reason: "imported", source: "map-library-cache", key: mapKey, meta: MacroCameraMetaRead(metaPath) }
        if !IsObject(outdated)
            outdated := { path: path, state: "outdated", reason: "legacy", source: "map-library-cache", key: mapKey, meta: 0 }
    }
    if IsObject(bundledDirs) {
        for dir in bundledDirs {
            if !DirExist(dir)
                continue
            for ext in CameraLibraryExts() {
                for name in [Trim(String(map)), mapKey] {
                    if (name != "" && FileExist(dir "\" name "." ext))
                        return { path: dir "\" name "." ext, state: "unverified", reason: "bundled", source: "bundled-map-background", key: key, meta: 0 }
                }
            }
        }
    }
    if IsObject(outdated)
        return outdated
    ; images that an earlier capture left aside when a new one took their place
    newest := ""
    newestStem := ""
    loop files, cameraDir "\" key ".outdated-*", "F" {
        if InStr(A_LoopFileName, ".meta.")
            continue
        SplitPath(A_LoopFileName, , , &ext, &stem)    ; without the extension: <stamp>-2 comes after <stamp>
        if (ext = "png" || ext = "jpg" || ext = "jpeg" || ext = "bmp") && (newest = "" || StrCompare(stem, newestStem) > 0) {
            newest := A_LoopFileName
            newestStem := stem
        }
    }
    if (newest != "")
        return { path: cameraDir "\" newest, state: "outdated", reason: "replaced", source: "map-library-cache", key: key, meta: 0 }
    return none
}

; Renames (never deletes) the files of `base` with those extensions to base.outdated-<suffix>.<ext>. The suffix is the stamp,
; or <stamp>-2, -3... when any file has it already, and it is the same for the whole call: an image and its metadata
; ("meta.ini", last in the list) stay together. If one cannot be renamed, the others go back and the error is thrown.
; Returns [{ from, to }].
CameraLibraryArchive(dir, base, exts, stamp := "") {
    moved := []
    if (stamp = "")
        stamp := FormatTime(, "yyyyMMdd-HHmmss")
    suffix := stamp
    n := 1
    while FileExist(dir "\" base ".outdated-" suffix ".*") {
        n += 1
        suffix := stamp "-" n
    }
    try {
        for ext in exts {
            from := dir "\" base "." ext
            if !FileExist(from)
                continue
            to := dir "\" base ".outdated-" suffix "." ext
            FileMove(from, to)
            moved.Push({ from: from, to: to })
        }
    } catch as err {
        CameraLibraryUnarchive(moved)
        throw err
    }
    return moved
}

; Puts the files of an archive back, in order, up to the first one that cannot (its name is taken or the file is locked):
; the metadata is the last, so it never comes back without its image. Never throws.
CameraLibraryUnarchive(moved) {
    try {
        for item in moved
            FileMove(item.to, item.from)
    }
}

; Puts an image in the library under <map>__<moveKey>. `fields` are the [Camera] fields of the capture
; (MacroCameraMetaWrite) or 0 for an import, which only gets the [Capture] stage. Returns the new path.
; What has that name is renamed aside first, its metadata included: the new image never stands next to the metadata of
; another one. If anything fails, it is put back and the error is thrown. Once the new image is complete, an outdated
; image and a verified capture replaced by an import stay aside; an import, and a capture replaced by a newer one, go.
; One critical stretch: closing Strategy Lab cuts the thread, and the image would be left without its metadata.
CameraLibraryPlaceImage(args*) {
    previous := Critical("On")
    try
        return CameraLibraryPlaceImageNow(args*)
    finally
        Critical(previous)
}

CameraLibraryPlaceImageNow(cameraDir, sourcePath, map, moveKey, ext, want, stage, fields := 0) {
    key := MacroCameraImageKey(map, moveKey)
    if (key = "")
        throw ValueError("The map has no usable name.")
    target := cameraDir "\" key "." ext
    metaPath := cameraDir "\" key ".meta.ini"
    existing := CameraLibraryFindImage(cameraDir, map, moveKey, want)
    drop := existing.key = key && (existing.state = "unverified" || (existing.state = "current" && IsObject(fields)))
    temp := target ".sle-" A_TickCount ".tmp"
    placed := false
    parts := CameraLibraryExts()
    parts.Push("meta.ini")
    aside := CameraLibraryArchive(cameraDir, key, parts)
    try {
        for item in aside {
            if (sourcePath = item.from)    ; the image being imported is the library's own
                sourcePath := item.to
        }
        FileCopy(sourcePath, temp, true)
        if !FileExist(temp) || FileGetSize(temp) < 200
            throw Error("Map image was not copied correctly.")
        FileMove(temp, target)
        placed := true
        IniWrite(stage, metaPath, "Capture", "Stage")
        IniWrite(FormatTime(, "yyyy-MM-dd HH:mm:ss"), metaPath, "Capture", "CapturedAt")
        IniWrite(ext, metaPath, "Capture", "Format")
        if (IsObject(fields) && !MacroCameraMetaWrite(metaPath, fields))
            throw Error("The camera metadata could not be written.")
    } catch as err {
        try FileDelete(temp)
        ; if the new image or its metadata cannot be removed, the old ones stay aside: they are never mixed
        try {
            if placed {
                FileDelete(target)
                if FileExist(metaPath)
                    FileDelete(metaPath)
            }
            CameraLibraryUnarchive(aside)
        }
        throw err
    }
    if drop {
        for item in aside
            try FileDelete(item.to)    ; one that cannot be deleted is just one more archived image
    }
    return target
}

; ---- the library of calibrations (pixels per stud): <map>__<moveKey>.ini and the shared global__v2.ini ----

CameraLibraryGlobalName() {
    return "global__v2"
}

; Which file a map should use. want { contractId, moveKey, zoom }; policy = MacroCameraMapPolicy(map).
; Returns { path, kind: map | global | none, state, reason, outdated: [paths] }. `outdated` lists the files of the old
; library (<map>.ini, global.ini) and the ones whose camera changed: they are shown, never applied, never deleted.
CameraLibraryGeometryFile(calDir, map, moveKey, want, policy) {
    out := { path: "", kind: "none", state: "none", reason: "", outdated: [] }
    mapFile := calDir "\" MacroCameraImageKey(map, moveKey) ".ini"
    candidates := [[mapFile, "map", want]]
    if policy.useGlobalCalibration {
        globalWant := { contractId: want.contractId, zoom: want.zoom }
        candidates.Push([calDir "\" CameraLibraryGlobalName() ".ini", "global", globalWant])
    }
    for pair in candidates {
        if !FileExist(pair[1])
            continue
        verdict := MacroCameraClassify(MacroCameraMetaRead(pair[1]), pair[3])
        if (verdict.state = "current") {
            out.path := pair[1], out.kind := pair[2], out.state := "current"
            break
        }
        out.outdated.Push(pair[1])
        if (out.reason = "")
            out.reason := verdict.reason
    }
    legacyMap := calDir "\" MacroCameraMapKey(map) ".ini"
    if (MacroCameraMapKey(map) != "" && FileExist(legacyMap))
        out.outdated.Push(legacyMap)
    if FileExist(calDir "\global.ini")
        out.outdated.Push(calDir "\global.ini")
    return out
}

; The path to write a calibration to. An existing file that is not current is moved aside (renamed, kept).
CameraLibraryGeometryTarget(calDir, name, want) {
    path := calDir "\" name ".ini"
    if FileExist(path) {
        verdict := MacroCameraClassify(MacroCameraMetaRead(path), want)
        if (verdict.state != "current")
            CameraLibraryArchive(calDir, name, ["ini"])
    }
    return path
}
