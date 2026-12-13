#Requires AutoHotkey v2.0

; Ability keys of Strategy Lab: read and write the key of each tower ability in [Hotkeys] of the macro's settings file.
; TDS hands out the ability keys on its own, so the user pins each ability to a key in TDS (Settings > Keybinds) and types
; the same key here; the macro reads it from [Hotkeys] on every use.
;
; Window-free and dependency-free apart from the catalog passed in (entries of lib\AbilityCatalog.ahk: id, label, tower,
; minLevel, path, aim, keyName, defaultKey). The settings file can hold private data (VIP link, webhook): this file only
; ever reads the hotkey names it knows and never enumerates, returns or logs anything else.
;
; Host wiring: AbilityKeysReadJson(settingsFile, AbilityCatalog()) and AbilityKeySetJson(settingsFile, AbilityCatalog(), id,
; key) return JSON text; AbilityKeysRead / AbilityKeySet return the same data as objects.

; The macro's own keys in [Hotkeys] (name, default, label), plus its recording keys in [RecordingHotkeys]. A key the user
; may not give to an ability because the macro already listens to it.
AbilityKeysMacroKeys() {
    static list := [
        ["Hotkeys", "Chain", "C", "Chain"], ["Hotkeys", "Beat", "B", "Beat"], ["Hotkeys", "Caravan", "J", "Caravan"],
        ["Hotkeys", "RaiseTheDead", "V", "Raise the Dead"], ["Hotkeys", "Hologram", "K", "Hologram"],
        ["Hotkeys", "Repo", "L", "Reposition"], ["Hotkeys", "CancelPlacement", "Q", "Cancel placement"],
        ["Hotkeys", "UpgradeTower", "E", "Upgrade"], ["Hotkeys", "UpgradeBottom", "Z", "Upgrade bottom path"],
        ["Hotkeys", "PursuitPatrol", "U", "Pursuit Patrol"], ["Hotkeys", "EnforcerVan", "N", "Enforcer Van"],
        ["RecordingHotkeys", "PlaceTowerKey", "f", "Recording: place tower"],
        ["RecordingHotkeys", "UpgradeTowerKey", "^u", "Recording: upgrade"],
        ["RecordingHotkeys", "AlignCameraKey", "^t", "Recording: align camera"],
        ["RecordingHotkeys", "ChangeDJTrackKey", "^d", "Recording: DJ track"],
        ["RecordingHotkeys", "SellTowerKey", "^x", "Recording: sell"],
        ["RecordingHotkeys", "DeleteTowerRecordingKey", "^b", "Recording: delete"],
        ["RecordingHotkeys", "RecordInputsKey", "^+e", "Recording: record inputs"],
        ["RecordingHotkeys", "HoloKey", "^!h", "Recording: hologram"],
        ["RecordingHotkeys", "ChangeTargetsKey", "^vkC0", "Recording: targets"]]
    return list
}

; Keys TDS itself uses and keys the macro listens to or presses globally (F1/F2 in Main.ahk, F3/F4 in the helper macros,
; F10/F11 and Tab sent by the macro). Searched in Main.ahk, lib and submacros. Each row: key, why it is not allowed, short label.
AbilityKeysGameKeys() {
    static list := [
        ["e", "E upgrades towers in TDS.", "Upgrade (TDS)"], ["t", "T upgrades the bottom path in TDS.", "Upgrade bottom path (TDS)"], ["x", "X sells towers in TDS.", "Sell (TDS)"],
        ["r", "R rotates towers in TDS.", "Rotate (TDS)"], ["q", "Q cancels tower placement in TDS.", "Cancel placement (TDS)"], ["Space", "Space jumps in TDS.", "Jump (TDS)"],
        ["Enter", "Enter opens the chat in TDS.", "Chat (TDS)"], ["NumpadEnter", "Enter opens the chat in TDS.", "Chat (TDS)"], ["Tab", "Tab is used by the game and by the macro.", "Tab (TDS and macro)"],
        ["/", "/ opens the chat in TDS.", "Chat (TDS)"],
        ["F1", "F1 starts the strategy in the macro.", "Start strategy (macro)"], ["F2", "F2 stops the strategy in the macro.", "Stop strategy (macro)"],
        ["F3", "F3 starts the helper macros.", "Start helpers (macro)"], ["F4", "F4 stops the helper macros.", "Stop helpers (macro)"],
        ["F10", "The macro presses F10 itself.", "Pressed by the macro"], ["F11", "F11 toggles full screen, and the macro presses it.", "Full screen (macro)"]]
    return list
}

; true when the ability has its own key in the macro settings (Chain, Caravan, Beat, Raise the Dead): the macro is already
; running with that value, so it is edited in the macro, not here.
AbilityKeysMacroOwned(entry) {
    return !RegExMatch(entry.keyName, "i)^Ability_")
}

AbilityKeysFindEntry(catalog, id) {
    id := StrLower(Trim(String(id)))
    for entry in catalog {
        if (StrLower(entry.id) = id)
            return entry
    }
    return 0
}

; A key as the user typed it -> the form that is stored, or "" with error set. Only a printable character or a simple key
; name: no braces, no modifiers, nothing that is not a key.
AbilityKeyNormalize(text, &error) {
    error := ""
    key := Trim(String(text))
    if (key = "")
        return ""
    if (StrLen(key) = 1) {
        code := Ord(key)
        if (code < 33 || code > 126 || InStr("{}^+!#~$<>*`"'`;=``", key)) {
            error := "That character cannot be used as an ability key."
            return ""
        }
        if RegExMatch(key, "[A-Za-z]")
            key := StrLower(key)
    } else {
        if !RegExMatch(key, "^[A-Za-z][A-Za-z0-9]*$") {
            error := "Use one key on its own, without modifiers or braces."
            return ""
        }
        if RegExMatch(key, "i)^(?:[LR]?(?:Shift|Ctrl|Control|Alt|Win)|AppsKey|Esc|Escape|[LRMX]?Button\d?|Wheel\w*)$") {
            error := "That key cannot be used as an ability key."
            return ""
        }
    }
    vk := GetKeyVK(key)
    if (vk = 0) {
        error := "That is not a key name the macro can press."
        return ""
    }
    for row in AbilityKeysGameKeys() {
        if (GetKeyVK(row[1]) = vk) {
            error := row[2]
            return ""
        }
    }
    if (vk >= 0x30 && vk <= 0x39) {
        error := "The number keys select the tower slots."
        return ""
    }
    if (vk = 0x57 || vk = 0x41 || vk = 0x53 || vk = 0x44) {
        error := "W, A, S and D move the character."
        return ""
    }
    if (StrLen(key) = 1 && AbilityKeyNeedsModifier(key)) {
        error := "That character needs Shift or AltGr on this keyboard, so it is not a key on its own."
        return ""
    }
    return key
}

; true when typing the character takes Shift, Ctrl or Alt in the current keyboard layout (":" or "_", for example). It
; changes from one layout to another, so Windows is asked. A character the layout does not have counts too.
AbilityKeyNeedsModifier(char) {
    scan := DllCall("VkKeyScanW", "UShort", Ord(char), "Short")
    return ((scan >> 8) & 0xFF) != 0
}

; The key of a macro setting without its "~", "" when it has a modifier (an ability key never has one, so they cannot clash)
; or is not a key at all ("None").
AbilityKeysBareKey(value) {
    key := RegExReplace(value, "^~(?=.)")
    if (StrLen(key) > 1 && InStr("^!+#<>", SubStr(key, 1, 1)))
        return ""
    return GetKeyVK(key) ? key : ""
}

; The reserved keys as [{ key, label, reason }] (game keys, then the macro's), read from the file (default when missing).
AbilityKeysReservedList(settingsFile) {
    out := []
    seen := Map()
    for row in AbilityKeysGameKeys() {
        if seen.Has(GetKeyVK(row[1]))
            continue
        seen[GetKeyVK(row[1])] := true
        out.Push({ key: row[1], label: row[3], reason: row[2] })
    }
    for row in AbilityKeysMacroKeys() {
        value := ""
        try value := Trim(String(IniRead(settingsFile, row[1], row[2], row[3])))
        if (value = "")
            value := row[3]
        key := AbilityKeysBareKey(value)
        if (key = "" || seen.Has(GetKeyVK(key)))
            continue
        seen[GetKeyVK(key)] := true
        out.Push({ key: key, label: row[4], reason: "The macro already uses that key for " row[4] "." })
    }
    return out
}

AbilityKeysCurrent(settingsFile, entry) {
    value := entry.defaultKey
    try value := Trim(String(IniRead(settingsFile, "Hotkeys", entry.keyName, entry.defaultKey)))
    return value
}

; { ok, error, keys: Map id -> key ("" = not set), abilities: [...], reserved: [{ key, label }] }
AbilityKeysRead(settingsFile, catalog) {
    result := { ok: false, error: "", keys: Map(), abilities: [], reserved: [] }
    if !FileExist(settingsFile) {
        result.error := "The macro settings file was not found, so the keys cannot be read. Run the macro once first."
        return result
    }
    for entry in catalog {
        key := AbilityKeysCurrent(settingsFile, entry)
        result.keys[entry.id] := key
        result.abilities.Push({ id: entry.id, label: entry.label, tower: entry.tower, minLevel: entry.minLevel,
            path: entry.path, aim: entry.aim, macroOwned: AbilityKeysMacroOwned(entry) })
    }
    result.reserved := AbilityKeysReservedList(settingsFile)
    result.ok := true
    return result
}

; Who already has this key (same virtual key, so "P" and "p" are one), or "". own = the id being edited.
AbilityKeyClash(settingsFile, catalog, ownId, key) {
    vk := GetKeyVK(key)
    for item in AbilityKeysReservedList(settingsFile) {
        if (GetKeyVK(item.key) = vk)
            return item.reason
    }
    for entry in catalog {
        if (StrLower(entry.id) = StrLower(ownId))
            continue
        other := AbilityKeysCurrent(settingsFile, entry)
        if (other != "" && GetKeyVK(other) = vk)
            return "That key is already used by " entry.label "."
    }
    return ""
}

; Sets (or, with key "", removes) the key of one ability. { ok, error, id, key, keys } where keys is the fresh map after the
; write. Only the one key is written, with IniWrite like the macro (which may be running); the file is never created.
AbilityKeySet(settingsFile, catalog, id, key) {
    result := { ok: false, error: "", id: String(id), key: "", keys: Map() }
    if !FileExist(settingsFile) {
        result.error := "The macro settings file was not found, so the key was not saved. Run the macro once first."
        return result
    }
    entry := AbilityKeysFindEntry(catalog, id)
    if !entry {
        result.error := "Unknown ability: " String(id)
        return result
    }
    result.id := entry.id
    if AbilityKeysMacroOwned(entry) {
        result.error := entry.label " has its key in the macro settings; change it there."
        return result
    }
    stored := AbilityKeyNormalize(key, &problem)
    if (problem != "") {
        result.error := problem
        return result
    }
    if (stored != "") {
        clash := AbilityKeyClash(settingsFile, catalog, entry.id, stored)
        if (clash != "") {
            result.error := clash
            return result
        }
    }
    try {
        if (stored = "")
            IniDelete(settingsFile, "Hotkeys", entry.keyName)
        else
            IniWrite(stored, settingsFile, "Hotkeys", entry.keyName)
    } catch as err {
        result.error := "The settings file could not be written: " err.Message
        return result
    }
    readBack := AbilityKeysCurrent(settingsFile, entry)
    if (StrLower(readBack) != StrLower(stored)) {
        result.error := "The key was written but reading it back gave a different value; check that the settings file is not read-only."
        return result
    }
    result.key := stored
    result.keys := AbilityKeysRead(settingsFile, catalog).keys
    result.ok := true
    return result
}

; ---- JSON for the host ----------------------------------------------------------------------------------------------

AbilityKeysJsonQuote(value) {
    s := String(value)
    s := StrReplace(s, "\", "\\")
    s := StrReplace(s, '"', '\"')
    s := StrReplace(s, "`n", "\n")
    s := StrReplace(s, "`r", "\r")
    s := StrReplace(s, "`t", "\t")
    return '"' RegExReplace(s, "[\x00-\x1F]", " ") '"'
}

AbilityKeysJsonBool(value) => value ? "true" : "false"

AbilityKeysJsonKeys(keys) {
    out := ""
    for id, key in keys
        out .= (out = "" ? "" : ",") AbilityKeysJsonQuote(id) ":" AbilityKeysJsonQuote(key)
    return "{" out "}"
}

AbilityKeysReadJson(settingsFile, catalog) {
    r := AbilityKeysRead(settingsFile, catalog)
    abilities := ""
    for item in r.abilities {
        abilities .= (abilities = "" ? "" : ",") '{"id":' AbilityKeysJsonQuote(item.id) ',"label":' AbilityKeysJsonQuote(item.label)
            . ',"tower":' AbilityKeysJsonQuote(item.tower) ',"minLevel":' Integer(item.minLevel) ',"path":' Integer(item.path)
            . ',"aim":' AbilityKeysJsonQuote(item.aim) ',"macroOwned":' AbilityKeysJsonBool(item.macroOwned) "}"
    }
    reserved := ""
    for item in r.reserved
        reserved .= (reserved = "" ? "" : ",") '{"key":' AbilityKeysJsonQuote(item.key) ',"label":' AbilityKeysJsonQuote(item.label) ',"reason":' AbilityKeysJsonQuote(item.reason) "}"
    return '{"ok":' AbilityKeysJsonBool(r.ok) ',"error":' AbilityKeysJsonQuote(r.error) ',"keys":' AbilityKeysJsonKeys(r.keys)
        . ',"abilities":[' abilities '],"reserved":[' reserved "]}"
}

AbilityKeySetJson(settingsFile, catalog, id, key) {
    r := AbilityKeySet(settingsFile, catalog, id, key)
    return '{"ok":' AbilityKeysJsonBool(r.ok) ',"error":' AbilityKeysJsonQuote(r.error) ',"id":' AbilityKeysJsonQuote(r.id)
        . ',"key":' AbilityKeysJsonQuote(r.key) ',"keys":' AbilityKeysJsonKeys(r.keys) "}"
}
