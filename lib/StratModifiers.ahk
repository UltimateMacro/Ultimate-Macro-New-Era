; Pure logic for the modifiers of a .strat (no dependencies on Main.ahk).
; Format (the same one StopRecord writes and LoadStrategyFile reads): in the [Settings] section,
; a line  modifiers=Broke, Fog  (comma-separated names; empty = no modifiers).
; The file is handled as bytes (CP28591 = ISO-8859-1, 1 byte = 1 character), so whatever is not
; touched (BOM, UTF-8, CRLF/LF, last line without a line break) comes back identical on save.

; Modifiers the GUI offers (same order as the checkboxes on the Record tab).
StratModNames() {
    return ["Broke", "Exploding", "Flying", "Fog", "Glass", "Healthy", "Hidden", "Inflation", "Jailed",
        "Limitation", "Committed", "Quarantine", "Speedy"]
}

; Canonical name (capitalization from StratModNames) or "" if it is not a known one.
StratModCanonical(name) {
    for known in StratModNames() {
        if (StrLower(known) = StrLower(Trim(name)))
            return known
    }
    return ""
}

; "Broke, fog" -> ["Broke", "fog"]. Strips spaces and empty items; keeps the text of unknown ones.
StratModSplit(value) {
    list := []
    Loop Parse, value, "," {
        item := Trim(A_LoopField)
        if (item != "")
            list.Push(item)
    }
    return list
}

StratModJoin(list) {
    out := ""
    for index, name in list
        out .= (index = 1 ? "" : ", ") name
    return out
}

; Final list to save: the checked known ones (canonical order, no repeats) followed by the unknown
; names the file already had (the GUI does not show them; they must not be lost).
StratModMerge(selected, original) {
    result := []
    for known in StratModNames() {
        for name in selected {
            if (StrLower(Trim(name)) = StrLower(known)) {
                result.Push(known)
                break
            }
        }
    }
    for name in original {
        if (StratModCanonical(name) = "") {
            dup := false
            for seen in result {
                if (StrLower(seen) = StrLower(name))
                    dup := true
            }
            if !dup
                result.Push(name)
        }
    }
    return result
}

StratModCount(list) {
    return list.Length
}

; Short text for the Main tab: "None" or "3 active".
StratModSummary(list) {
    return list.Length = 0 ? "None" : list.Length " active"
}

; Walks the text lines (LF or CRLF) and locates the modifiers= line inside [Settings].
; Returns {found, valStart, valEnd (exclusive), hasSettings, insertAfter (index of the last content
; character of [Settings]), eol, bom (BOM bytes at the start)}.
StratModLocate(text) {
    info := {found: false, valStart: 0, valEnd: 0, hasSettings: false, insertAfter: 0, eol: "`n", bom: 0}
    if (SubStr(text, 1, 3) = Chr(0xEF) Chr(0xBB) Chr(0xBF))
        info.bom := 3
    firstNl := InStr(text, "`n")
    if (firstNl > 1 && SubStr(text, firstNl - 1, 1) = "`r")
        info.eol := "`r`n"
    len := StrLen(text)
    pos := 1 + info.bom
    inSettings := false
    while (pos <= len) {
        nl := InStr(text, "`n", , pos)
        contentEnd := nl ? nl - 1 : len
        if (contentEnd >= pos && SubStr(text, contentEnd, 1) = "`r")
            contentEnd -= 1
        line := contentEnd >= pos ? SubStr(text, pos, contentEnd - pos + 1) : ""
        trimmed := Trim(line)
        if (SubStr(trimmed, 1, 1) = "[" && SubStr(trimmed, -1) = "]") {
            inSettings := (StrLower(trimmed) = "[settings]")
            if inSettings && !info.hasSettings {
                info.hasSettings := true
                info.insertAfter := contentEnd
            }
        } else if (inSettings && trimmed != "") {
            info.insertAfter := contentEnd
            if (!info.found && RegExMatch(line, "i)^\s*modifiers\s*=", &m)) {
                info.found := true
                info.valStart := pos + m.Len[0]
                info.valEnd := contentEnd + 1
            }
        }
        pos := nl ? nl + 1 : len + 1
    }
    return info
}

; Modifier list from the text of a .strat (the first modifiers= line of [Settings]); [] if there is none.
StratModParse(text) {
    info := StratModLocate(text)
    if !info.found
        return []
    return StratModSplit(SubStr(text, info.valStart, info.valEnd - info.valStart))
}

; Returns the text with the modifier list replaced. Only that line changes (or one is inserted at the
; end of [Settings]); the rest, including line endings, stays the same. Empty list and no line: unchanged.
StratModApply(text, list) {
    info := StratModLocate(text)
    value := StratModJoin(list)
    if info.found
        return SubStr(text, 1, info.valStart - 1) value SubStr(text, info.valEnd)
    if (list.Length = 0)
        return text
    if info.hasSettings
        return SubStr(text, 1, info.insertAfter) info.eol "modifiers=" value SubStr(text, info.insertAfter + 1)
    head := SubStr(text, 1, info.bom)
    return head "[Settings]" info.eol "modifiers=" value info.eol info.eol SubStr(text, info.bom + 1)
}

; Reads the file as bytes (1 byte = 1 character). Throws if it is UTF-16 (cannot be edited without re-encoding).
StratModLoad(path) {
    buf := FileRead(path, "RAW")
    if (buf.Size >= 2) {
        b0 := NumGet(buf, 0, "UChar"), b1 := NumGet(buf, 1, "UChar")
        if ((b0 = 0xFF && b1 = 0xFE) || (b0 = 0xFE && b1 = 0xFF))
            throw Error("The strategy file is UTF-16 and cannot be edited safely.")
    }
    text := buf.Size ? StrGet(buf, buf.Size, "CP28591") : ""
    if (StrLen(text) != buf.Size) ; a NUL cuts the string: it is not editable text
        throw Error("The strategy file contains NUL bytes and cannot be edited safely.")
    return text
}

; Message for when the .strat changed on disk since the dialog was opened (StratModSave throws an Error with this text).
StratModChangedMessage() {
    return "The strategy file changed on disk. Reopen Modifiers and try again."
}

; Saves the modifiers to the .strat with a safe write: temp file in the same folder, then replace.
; Re-reads the file from disk and applies the change to THAT content. If expected is passed (the text loaded
; when the dialog opened) and the disk no longer matches, throws StratModChangedMessage() and touches nothing.
; Returns true if it wrote, false if it was already the same. On any failure it throws and the original stays intact.
StratModSave(path, list, expected?) {
    SplitPath(path, &name, &dir)
    if (dir = "") { ; relative path: resolved so the temp file sits next to the .strat
        dir := RTrim(A_WorkingDir, "\")
        path := dir "\" name
    }
    text := StratModLoad(path)
    if (IsSet(expected) && !(text == expected))
        throw Error(StratModChangedMessage())
    updated := StratModApply(text, list)
    if (updated == text)
        return false
    count := StrLen(updated)
    buf := Buffer(count + 1)
    if (StrPut(updated, buf, count + 1, "CP28591") - 1 != count)
        throw Error("Could not encode the strategy file.")
    tmp := dir "\" name ".modsave" A_TickCount ".tmp"
    file := ""
    try {
        file := FileOpen(tmp, "w")
        written := file.RawWrite(buf, count)
        file.Close()
        file := ""
        if (written != count || FileGetSize(tmp) != count)
            throw Error("The temporary file was not written completely.")
        FileMove(tmp, path, 1)
    } catch as err {
        if IsObject(file)
            try file.Close()
        try FileDelete(tmp)
        throw err
    }
    return true
}
