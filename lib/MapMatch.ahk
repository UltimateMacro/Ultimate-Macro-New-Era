; Pure helpers to match map names. No dependencies on Main.ahk.

; Comparison key of a map name: lowercase, without spaces, hyphens, underscores, colons, apostrophes or periods.
MapNameKey(name) {
    return StrLower(RegExReplace(String(name), "[\s\-_:'’.]+", ""))
}

; True when both names are the same map under MapNameKey. An empty name equals nothing.
MapNamesEqual(a, b) {
    keyA := MapNameKey(a)
    return keyA != "" && keyA = MapNameKey(b)
}

; True only when it is safe to say a different map was played. OCR can cut or misread the end of a name contained in
; another ("Wrecked Battlefield" for "Wrecked Battlefield II"), so a detected name inside the expected one is not a mismatch.
MapMismatch(detected, expected) {
    keyDetected := MapNameKey(detected)
    keyExpected := MapNameKey(expected)
    if (keyDetected = "" || keyExpected = "" || keyDetected = "unknown" || keyExpected = "unknown")
        return false
    if (keyDetected = keyExpected)
        return false
    return !InStr(keyExpected, keyDetected)
}

; The map from `names` (array) whose name appears in `text`, trying the LONGEST names first so that a name contained in
; another ("Crossroads" in "Retro Crossroads", "Wrecked Battlefield" in "Wrecked Battlefield II") never wins over it.
; Names of the same length keep their order in `names`. The search is case-insensitive (as InStr is by default).
; Returns "" when none appears.
MapMatchFromText(text, names) {
    sorted := []
    for name in names {
        if (name = "")
            continue
        at := sorted.Length + 1
        while (at > 1 && StrLen(sorted[at - 1]) < StrLen(name))
            at -= 1
        sorted.InsertAt(at, name)
    }
    for name in sorted {
        if InStr(text, name)
            return name
    }
    return ""
}
