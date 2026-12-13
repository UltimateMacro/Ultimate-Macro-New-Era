; Pure logic of the environment checklist (Setup tab): evaluates raw values and edits XML text.
; No GUI or I/O: reading the system lives in SetupPage.ahk and writing lives in SetupFixDialog.ahk.

EnvArrow() => Chr(0x2192)

; Checklist rows: [id, group, label]. A single source for the GUI and the evaluation.
EnvLayout() {
    return [["res", "Windows", "Resolution"], ["scale", "Windows", "Display scale"],
        ["taskbar", "Windows", "Taskbar auto-hide"], ["hdr", "Windows", "HDR"], ["night", "Windows", "Night light"],
        ["cam", "Roblox", "Camera mode"], ["gfx", "Roblox", "Graphics quality"], ["fps", "Roblox", "Max FPS"],
        ["full", "Roblox", "Fullscreen"], ["nav", "Roblox", "UI navigation"], ["text", "Roblox", "Text size"]]
}

; Settings of GlobalBasicSettings_13.xml: name, accepted values, value that Fix All writes and how it is shown.
EnvRobloxSpec(id) {
    static specs := Map(
        "cam", {xml: "ComputerCameraMovementMode", ok: ["0", "1"], target: "0", need: "Default or Classic"},
        "gfx", {xml: "SavedQualityLevel", ok: ["1"], target: "1", need: "1"},
        "fps", {xml: "FramerateCap", ok: ["60", "-1", "0"], target: "60", need: "60"},
        "full", {xml: "Fullscreen", ok: ["false"], target: "false", need: "Off"},
        "nav", {xml: "UiNavigationKeyBindEnabled", ok: ["true"], target: "true", need: "On"},
        "text", {xml: "PreferredTextSize", ok: ["1"], target: "1", need: "1"})
    return specs.Get(id, 0)
}

EnvXmlValueText(id, value) {
    if (value = "")
        return "(empty)"
    if (id = "cam")
        return Map("0", "Default", "1", "Classic", "2", "Follow", "3", "Orbital").Get(value, value)
    if (id = "full" || id = "nav")
        return value = "true" ? "On" : value = "false" ? "Off" : value
    return value
}

EnvInt(value) => IsInteger(value) ? Integer(value) : 0

; raw (Map): physW, physH (0 = unknown), dpi (0 = unknown), taskbar, hdr, night
; (-1 unknown, 0 off, 1 on), xmlState ("ok" | "missing" | "unreadable") and xmlText.
; Returns a list of {id, group, label, state, detail, fixKind, cur, target, uri, xmlName, xmlValue}.
; state: "ok" | "warn" | "bad" | "unknown". fixKind: "xml" | "taskbar" | "resolution" | "manual" | "".
EnvEvaluate(raw) {
    items := []
    for row in EnvLayout() {
        item := {id: row[1], group: row[2], label: row[3], state: "unknown", detail: "Can't check",
            fixKind: "", cur: "", target: "", uri: "", xmlName: "", xmlValue: ""}
        if (item.group = "Windows")
            EnvEvaluateWindows(item, raw)
        else
            EnvEvaluateRoblox(item, raw)
        items.Push(item)
    }
    return items
}

EnvEvaluateWindows(item, raw) {
    switch item.id {
        case "res":
            w := EnvInt(raw.Get("physW", 0)), h := EnvInt(raw.Get("physH", 0))
            if (w < 1 || h < 1)
                return
            item.cur := w "x" h, item.target := "1920x1080"
            if (w = 1920 && h = 1080) {
                item.state := "ok", item.detail := item.cur
            } else {
                item.state := "bad", item.detail := item.cur " (need 1920x1080)"
                item.fixKind := "resolution", item.uri := "ms-settings:display"
            }
        case "scale":
            dpi := EnvInt(raw.Get("dpi", 0))
            if (dpi < 1)
                return
            item.cur := Round(dpi * 100 / 96) " %", item.target := "100 %"
            if (dpi = 96) {
                item.state := "ok", item.detail := item.cur
            } else {
                item.state := "bad", item.detail := item.cur " (need 100 %)"
                item.fixKind := "manual", item.uri := "ms-settings:display"
            }
        case "taskbar":
            EnvEvaluateSwitch(item, raw.Get("taskbar", -1), "bad", "taskbar", "")
        case "hdr":
            EnvEvaluateSwitch(item, raw.Get("hdr", -1), "warn", "manual", "ms-settings:display")
        case "night":
            EnvEvaluateSwitch(item, raw.Get("night", -1), "warn", "manual", "ms-settings:nightlight")
    }
}

; Windows setting that must be off: 0 = good, 1 = bad (with the given state and fix), other = unknown.
EnvEvaluateSwitch(item, value, badState, fixKind, uri) {
    item.target := "Off"
    if (value = 0) {
        item.state := "ok", item.detail := "Off", item.cur := "Off"
    } else if (value = 1) {
        item.state := badState, item.detail := "On (need Off)", item.cur := "On"
        item.fixKind := fixKind, item.uri := uri
    }
}

EnvEvaluateRoblox(item, raw) {
    spec := EnvRobloxSpec(item.id)
    xmlState := raw.Get("xmlState", "missing")
    if (xmlState != "ok") {
        item.detail := xmlState = "missing" ? "Launch Roblox once" : "Can't read file"
        return
    }
    info := EnvXmlRead(raw.Get("xmlText", ""), spec.xml)
    if (info.status != "ok") {
        item.detail := info.status = "absent" ? "Not in file" : info.status = "duplicate" ? "Duplicate entry" : "Unreadable entry"
        return
    }
    shown := EnvXmlValueText(item.id, info.value)
    targetText := EnvXmlValueText(item.id, spec.target)
    isOk := false
    for okValue in spec.ok {
        if (StrLower(info.value) = okValue)
            isOk := true
    }
    item.cur := shown, item.target := targetText
    if (isOk) {
        item.state := "ok", item.detail := shown
    } else {
        item.state := "bad", item.detail := shown " (need " spec.need ")"
        item.fixKind := "xml", item.xmlName := spec.xml, item.xmlValue := spec.target
    }
}

; List of Fix All changes. caps.resolution says whether the 1920x1080 mode exists; if not, it becomes manual.
; Each change: {id, kind, auto, checked, text, xmlName, xmlValue, uri}. Only "xml" and "taskbar" come checked;
; resolution (intrusive) and manual ones never do.
EnvBuildChanges(items, caps := 0) {
    canResolution := IsObject(caps) && HasProp(caps, "resolution") && caps.resolution
    changes := []
    for item in items {
        if (item.state != "bad" && item.state != "warn")
            continue
        kind := item.fixKind
        if (kind = "")
            continue
        if (kind = "resolution" && !canResolution)
            kind := "manual"
        auto := kind != "manual"
        text := auto
            ? item.group ": " item.label " " item.cur " " EnvArrow() " " item.target
            : item.group ": " item.label " is " item.cur ", should be " item.target
        changes.Push({id: item.id, kind: kind, auto: auto, checked: kind = "xml" || kind = "taskbar",
            text: text, xmlName: item.xmlName, xmlValue: item.xmlValue, uri: item.uri})
    }
    return changes
}

EnvSummary(items) {
    attention := 0, unknown := 0
    for item in items {
        if (item.state = "bad" || item.state = "warn")
            attention += 1
        else if (item.state = "unknown")
            unknown += 1
    }
    if (attention > 0)
        return attention = 1 ? "1 item needs attention" : attention " items need attention"
    if (unknown > 0)
        return "No problems found, " unknown " could not be checked"
    return "All set"
}

; --- Texto XML (string -> string) ---

; {status: "ok" | "absent" | "duplicate" | "malformed", value}. Only looks at <type name="X">value</type> entries.
EnvXmlRead(text, name) {
    if !(name ~= "^\w+$")
        throw ValueError("Invalid setting name.")
    pattern := '<(?:token|int|bool|float|string)\s+name="' name '">([^<]*)</(?:token|int|bool|float|string)>'
    needle := 'name="' name '"'
    marks := 0, pos := 1
    while (found := InStr(text, needle, true, pos)) {
        marks += 1
        pos := found + StrLen(needle)
    }
    if (marks = 0)
        return {status: "absent", value: ""}
    if (marks > 1)
        return {status: "duplicate", value: ""}
    if !RegExMatch(text, pattern, &m)
        return {status: "malformed", value: ""}
    return {status: "ok", value: Trim(m[1])}
}

; Changes only the entry's value; the rest of the text stays byte-for-byte identical. Throws if there is no single valid entry.
EnvXmlSet(text, name, newValue) {
    if !(newValue ~= "^[A-Za-z0-9._-]{1,32}$")
        throw ValueError("Invalid value.")
    info := EnvXmlRead(text, name)
    if (info.status != "ok")
        throw Error("Setting " name " is " info.status ".")
    pattern := '<(?:token|int|bool|float|string)\s+name="' name '">([^<]*)</(?:token|int|bool|float|string)>'
    RegExMatch(text, pattern, &m)
    if (m[1] == newValue)
        return text
    return SubStr(text, 1, m.Pos(1) - 1) newValue SubStr(text, m.Pos(1) + m.Len(1))
}

; --- Bytes <-> text (keeps the BOM; rejects anything that does not survive a round trip) ---

; buf: Buffer with the file. Returns {text, bom}. Throws if it is empty, is UTF-16 or is not clean UTF-8.
EnvXmlDecode(buf) {
    n := buf.Size
    if (n < 1)
        throw Error("The file is empty.")
    b0 := NumGet(buf, 0, "UChar"), b1 := n > 1 ? NumGet(buf, 1, "UChar") : 0
    if ((b0 = 0xFF && b1 = 0xFE) || (b0 = 0xFE && b1 = 0xFF))
        throw Error("Unsupported file encoding.")
    bom := n >= 3 && b0 = 0xEF && b1 = 0xBB && NumGet(buf, 2, "UChar") = 0xBF
    offset := bom ? 3 : 0
    text := n > offset ? StrGet(buf.Ptr + offset, n - offset, "UTF-8") : ""
    again := EnvXmlEncode(text, bom)
    if (again.Size != n || DllCall("ntdll\RtlCompareMemory", "Ptr", again.Ptr, "Ptr", buf.Ptr, "UPtr", n, "UPtr") != n)
        throw Error("The file is not clean UTF-8.")
    return {text: text, bom: bom}
}

EnvXmlEncode(text, bom) {
    n := StrPut(text, "UTF-8") - 1
    offset := bom ? 3 : 0
    out := Buffer(offset + n, 0)
    if (bom) {
        NumPut("UChar", 0xEF, out, 0)
        NumPut("UChar", 0xBB, out, 1)
        NumPut("UChar", 0xBF, out, 2)
    }
    if (n > 0) {
        tmp := Buffer(n + 1, 0)
        StrPut(text, tmp, "UTF-8")
        DllCall("kernel32\RtlMoveMemory", "Ptr", out.Ptr + offset, "Ptr", tmp.Ptr, "UPtr", n)
    }
    return out
}
