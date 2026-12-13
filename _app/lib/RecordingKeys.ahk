#Requires AutoHotkey v2.0

; Recording keys of the macro, read for the shortcut help of Strategy Lab. The macro keeps them in its settings file:
; [RecordingHotkeys] for the keys that work while a strategy is being recorded, and Repo / RaiseTheDead in [Hotkeys] (the
; macro presses them with Ctrl). The help shows what the user configured, so this reads the raw text of each value.
;
; Window-free and dependency-free. The settings file can hold private data (VIP link, webhook): only the names listed in
; RecordingKeysNames are ever read, nothing else is enumerated, returned or logged. The file is only read, never written.
; The defaults are not here: a key that is missing or empty is simply absent from the answer, and the help (ui\shortcuts.js)
; shows its default marked as such.
;
; Host wiring: RecordingKeysReadJson(settingsFile) returns JSON text, RecordingKeysRead the same data as an object.

; [section, name] of every key the help can show.
RecordingKeysNames() {
    static list := [
        ["RecordingHotkeys", "PlaceTowerKey"], ["RecordingHotkeys", "UpgradeTowerKey"], ["RecordingHotkeys", "AlignCameraKey"],
        ["RecordingHotkeys", "ChangeDJTrackKey"], ["RecordingHotkeys", "SellTowerKey"], ["RecordingHotkeys", "DeleteTowerRecordingKey"],
        ["RecordingHotkeys", "RecordInputsKey"], ["RecordingHotkeys", "HoloKey"], ["RecordingHotkeys", "ChangeTargetsKey"],
        ["RecordingHotkeys", "RecordAbilityKey"],
        ["Hotkeys", "Repo"], ["Hotkeys", "RaiseTheDead"]]
    return list
}

; { ok, error, keys: Map name -> value as written }. Not ok when the file is missing: no key is invented then.
RecordingKeysRead(settingsFile) {
    result := { ok: false, error: "", keys: Map() }
    if !FileExist(settingsFile) {
        result.error := "The macro settings file was not found, so the keys shown are the defaults. Run the macro once first."
        return result
    }
    for row in RecordingKeysNames() {
        value := ""
        try value := Trim(String(IniRead(settingsFile, row[1], row[2], "")))
        if (value != "")
            result.keys[row[2]] := value
    }
    result.ok := true
    return result
}

RecordingKeysQuote(value) {
    s := String(value)
    s := StrReplace(s, "\", "\\")
    s := StrReplace(s, '"', '\"')
    return '"' RegExReplace(s, "[\x00-\x1F]", " ") '"'
}

RecordingKeysReadJson(settingsFile) {
    r := RecordingKeysRead(settingsFile)
    keys := ""
    for name, value in r.keys
        keys .= (keys = "" ? "" : ",") RecordingKeysQuote(name) ":" RecordingKeysQuote(value)
    return '{"ok":' (r.ok ? "true" : "false") ',"error":' RecordingKeysQuote(r.error) ',"keys":{' keys "}}"
}
