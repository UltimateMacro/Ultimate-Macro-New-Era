; Pure logic for the keys of the macro: how a hotkey is normalized and shown, which settings clash with which, the rows
; of the Record tab and the step recorded for an ability. It sends no input and opens no window; the only link to Main.ahk is
; KeyCurrentValues (reads the globals that hold the keys).
;
; Hotkey text follows AutoHotkey: ^ Ctrl, ! Alt, + Shift, # Win, then the key. The prefixes ~ $ * < > are dropped when keys
; are compared (they change how a hotkey fires, not which key it is). Keys are compared by their vk code, so vkC0 and the
; character the active layout has on that key (the backtick, the n with tilde) are one key.

; The two lookups that depend on the keyboard layout: { name: GetKeyName, vk: GetKeyVK }. Tests replace them with fixed ones.
KeyLookups(nameFn := 0, vkFn := 0) {
    static current := { name: GetKeyName, vk: GetKeyVK }
    if IsObject(nameFn)
        current.name := nameFn
    if IsObject(vkFn)
        current.vk := vkFn
    return current
}

; { ctrl, alt, shift, win, key } of a hotkey text. A symbol that is itself the key ("+", "^+") is told from the modifiers.
KeyParse(hk) {
    hk := Trim(String(hk))
    pos := 1
    while (pos <= StrLen(hk) && InStr("~$*<>^!+#", SubStr(hk, pos, 1)))
        pos += 1
    prefix := SubStr(hk, 1, pos - 1)
    key := SubStr(hk, pos)
    if (key = "" && prefix != "") {
        key := SubStr(prefix, -1)
        prefix := SubStr(prefix, 1, StrLen(prefix) - 1)
    }
    return { ctrl: InStr(prefix, "^") ? true : false, alt: InStr(prefix, "!") ? true : false,
        shift: InStr(prefix, "+") ? true : false, win: InStr(prefix, "#") ? true : false, key: key }
}

; Fixed name for the keys the layout lookup does not name: vkC0 is the key left of 1 on a US keyboard.
KeyName(key) {
    return StrLower(key) = "vkc0" ? "``" : key
}

; The name the active layout gives a vkXX or scXXX key ("" when it gives none or the key is not written that way).
KeyLayoutName(key) {
    name := ""
    if (key != "" && RegExMatch(key, "i)^(vk[0-9a-f]{2})?(sc[0-9a-f]{3})?$")) {
        try name := String(KeyLookups().name.Call(key))
    }
    return name
}

; The lowercase multi-character name the layout lookup gives a vkXX key ("f1" for vk70), or "" when it has none (a letter, a
; digit, a layout-dependent symbol or an unknown key).
KeyVkName(key) {
    name := StrLower(KeyLayoutName(key))
    return StrLen(name) > 1 && !RegExMatch(name, "^(vk|sc)[0-9a-f]{2,3}$") ? name : ""
}

; The key as it is compared: lowercase; a letter or digit by its character, a key with a name of several characters by that name
; ("f1" for F1 and vk70), any other vkXX key or single character by its vk code ("vkc0"), so the same physical key has one form
; however it was written. Unknown characters stay as they are.
KeyCanon(key) {
    key := StrLower(key)
    vk := 0
    ; A scan code spelling (scXXX, vkXXscYYY) is named by the scan code itself: two physical keys can share a vk (Enter and
    ; NumpadEnter, End and Numpad1) but not a scan code. With no name of several characters it goes on as a vk below.
    if RegExMatch(key, "^(vk[0-9a-f]{2})?sc[0-9a-f]{3}$") {
        scName := KeyVkName(key)
        if (scName != "")
            return scName
    }
    if RegExMatch(key, "^vk([0-9a-f]{2})$", &hex) {
        vk := Integer("0x" hex[1])
    } else if (RegExMatch(key, "^(vk[0-9a-f]{2})?sc[0-9a-f]{3}$") || (StrLen(key) = 1 && !RegExMatch(key, "^[a-z0-9]$"))) {
        try vk := Integer(KeyLookups().vk.Call(key))
        if (vk = 0 && key = "``")
            vk := 0xC0
    } else {
        return key
    }
    if (vk = 0)
        return key
    ; A key that has a name of several characters (F1, Space, NumpadAdd) is compared by that name, so vk70, sc03B and F1 are one key
    ; (a scan code that has no name of its own is resolved to its vk first).
    named := KeyVkName("vk" Format("{:02x}", vk))
    if (named != "")
        return named
    if ((vk >= 0x30 && vk <= 0x39) || (vk >= 0x41 && vk <= 0x5A))
        return StrLower(Chr(vk))
    return "vk" Format("{:02x}", vk)
}

; Same hotkey, same text: modifiers in a fixed order, key in canonical form, no ~ $ * < >. "" for an empty hotkey.
KeyNormalize(hk) {
    parsed := KeyParse(hk)
    if (parsed.key = "")
        return ""
    return (parsed.ctrl ? "^" : "") (parsed.alt ? "!" : "") (parsed.shift ? "+" : "") (parsed.win ? "#" : "")
        . KeyCanon(parsed.key)
}

; Readable form: "^+e" -> "Ctrl+Shift+E", "^vkC0" -> "Ctrl+`" (the name the layout gives it), "F6" -> "F6". "None" when empty.
KeyDisplay(hk) {
    parsed := KeyParse(hk)
    if (parsed.key = "")
        return "None"
    key := KeyLayoutName(parsed.key)
    if (key = "")
        key := KeyName(parsed.key)
    if (StrLen(key) = 1 || RegExMatch(key, "i)^f\d{1,2}$"))
        key := StrUpper(key)
    else if RegExMatch(key, "i)^vk([0-9a-f]{2})$", &hex)
        key := "vk" StrUpper(hex[1])
    else if RegExMatch(key, "i)^sc([0-9a-f]{3})$", &hex)
        key := "sc" StrUpper(hex[1])
    else
        key := StrUpper(SubStr(key, 1, 1)) SubStr(key, 2)
    return (parsed.ctrl ? "Ctrl+" : "") (parsed.alt ? "Alt+" : "") (parsed.shift ? "Shift+" : "") (parsed.win ? "Win+" : "") key
}

; The Send text that types the key again (used when a recording hotkey fires while nothing is being recorded).
KeyResendText(hk) {
    parsed := KeyParse(hk)
    if (parsed.key = "")
        return ""
    return "{Blind}" (parsed.ctrl ? "^" : "") (parsed.shift ? "+" : "") (parsed.alt ? "!" : "") (parsed.win ? "#" : "")
        . "{" parsed.key "}"
}

; Every key setting that can clash with another. name = the variable of Main.ahk (and the settings key); kind:
;   record   a hotkey that is only live while recording
;   game     a key the macro sends to the game
;   gamectrl a game key that is also a recording hotkey with Ctrl held (Reposition, Raise the Dead: "~^" key)
;   global   a hotkey that is always live
KeyActions() {
    static list := [
        { name: "PlaceTowerKey", label: "Place Tower", kind: "record" },
        { name: "UpgradeTowerKey", label: "Upgrade Tower", kind: "record" },
        { name: "AlignCameraKey", label: "Align Camera", kind: "record" },
        { name: "ChangeDJTrackKey", label: "Change DJ Track", kind: "record" },
        { name: "SellTowerKey", label: "Sell Tower", kind: "record" },
        { name: "DeleteTowerRecordingKey", label: "Delete Record", kind: "record" },
        { name: "RecordInputsKey", label: "Record Inputs", kind: "record" },
        { name: "HoloKey", label: "Hologram Tower", kind: "record" },
        { name: "ChangeTargetsKey", label: "Change Targets", kind: "record" },
        { name: "RecordAbilityKey", label: "Use Ability", kind: "record" },
        { name: "ChainKey", label: "Call of Arms", kind: "game" },
        { name: "BeatKey", label: "Drop the Beat", kind: "game" },
        { name: "CaravanKey", label: "Support Caravan", kind: "game" },
        { name: "HologramKey", label: "Hologram", kind: "game" },
        { name: "UpgradeTowerGKey", label: "Upgrade (game)", kind: "game" },
        { name: "UpgradeTowerGBKey", label: "Upgrade Bottom (game)", kind: "game" },
        { name: "CancelPlacementKey", label: "Cancel Placement", kind: "game" },
        { name: "RaiseDeadKey", label: "Raise the Dead", kind: "gamectrl" },
        { name: "RepoKey", label: "Reposition", kind: "gamectrl" },
        { name: "PauseStrategyKey", label: "Pause Strategy", kind: "global" }
    ]
    return list
}

; Hotkeys the macro owns and the settings cannot take: F1 and F2 (Main.ahk: ~F1, ~F2).
KeyReserved() {
    static list := [
        { label: "Start Strategy", combo: "f1", text: "F1 starts the strategy." },
        { label: "Stop Strategy", combo: "f2", text: "F2 stops the strategy." }
    ]
    return list
}

; The normalized combos an action listens to for a value: gamectrl keys also act as Ctrl+key while recording.
KeyBindings(action, value) {
    plain := KeyNormalize(value)
    if (plain = "")
        return []
    if (action.kind = "gamectrl")
        return [plain, KeyNormalize("^" value)]
    return [plain]
}

; The first clash of setting `name` set to `value` with another key, or 0. keys: Map of setting name -> current value
; (a name that is missing is skipped). Result: { label, text, viaCtrl, otherCtrl, shown }: the action it clashes with, the
; fixed message for F1 and F2 (else ""), whether the clash comes from this key's own Ctrl form, whether it comes from the
; other key's Ctrl form, and the combo as it should be shown.
KeyConflict(name, value, keys) {
    mine := 0
    for action in KeyActions() {
        if (action.name = name)
            mine := action
    }
    if !IsObject(mine)
        return 0
    for ownIndex, combo in KeyBindings(mine, value) {
        viaCtrl := ownIndex = 2
        shown := KeyDisplay(viaCtrl ? "^" value : value)
        for reserved in KeyReserved() {
            if (combo = reserved.combo)
                return { label: reserved.label, text: reserved.text, viaCtrl: false, otherCtrl: false, shown: shown }
        }
        for action in KeyActions() {
            if (action.name = name || !keys.Has(action.name))
                continue
            for otherIndex, other in KeyBindings(action, keys[action.name]) {
                if (other = combo)
                    return { label: action.label, text: "", viaCtrl: viaCtrl, otherCtrl: otherIndex = 2, shown: shown }
            }
        }
    }
    return 0
}

; The name of the action `value` clashes with, or "".
KeyConflictName(name, value, keys) {
    clash := KeyConflict(name, value, keys)
    return clash ? clash.label : ""
}

; The sentence for a clash found by KeyConflict, e.g. "Ctrl+U is already used by Upgrade Tower.".
KeyClashText(name, clash) {
    if (clash.text != "")
        return clash.text
    if clash.viaCtrl {
        mine := ""
        for action in KeyActions() {
            if (action.name = name)
                mine := action.label
        }
        return mine " also acts as " clash.shown " while recording, and " clash.label " already uses it."
    }
    if clash.otherCtrl
        return clash.shown " is already used by " clash.label " (it acts as " clash.shown " while recording)."
    return clash.shown " is already used by " clash.label "."
}

; The message for the Settings status line, or "" when there is no clash.
KeyConflictMessage(name, value, keys) {
    clash := KeyConflict(name, value, keys)
    return clash ? KeyClashText(name, clash) : ""
}

; The names of the keys that are registered as hotkeys while recording, oldest first: the older actions keep a key two of them
; share. Reposition and Raise the Dead register "~^" key. withPause adds the pause key (the newest) for the slice that
; registers it.
KeyRegistrationOrder(withPause := false) {
    order := ["PlaceTowerKey", "UpgradeTowerKey", "AlignCameraKey", "ChangeDJTrackKey", "SellTowerKey", "DeleteTowerRecordingKey",
        "RecordInputsKey", "HoloKey", "ChangeTargetsKey", "RepoKey", "RaiseDeadKey", "RecordAbilityKey"]
    if withPause
        order.Push("PauseStrategyKey")
    return order
}

; The combo an action registers as a hotkey while recording: the key itself, or Ctrl + key for Reposition and Raise the Dead
; (registered as "~^" key; their plain letter is only a key sent to the game and never collides with a recording hotkey).
KeyRegisteredCombo(action, value) {
    return KeyNormalize(action.kind = "gamectrl" ? "^" value : value)
}

; The keys that must NOT be registered because an older one (or F1/F2) already has the combo: Map of setting name -> clash
; ({ label, text, viaCtrl, otherCtrl, shown } as KeyConflict returns, naming the action that keeps the key). Only the combos
; that are really registered are compared (the Settings check, KeyConflict, is stricter: it also protects the game keys).
; keys: Map of setting name -> value (see KeyCurrentValues); a name that is missing or empty is not registered. A skipped
; key does not block the ones after it.
KeyRegistrationSkips(keys, withPause := false) {
    owners := Map(), skipped := Map()
    for name in KeyRegistrationOrder(withPause) {
        if (!keys.Has(name) || KeyNormalize(keys[name]) = "")
            continue
        action := 0
        for candidate in KeyActions() {
            if (candidate.name = name)
                action := candidate
        }
        if !IsObject(action)
            continue
        combo := KeyRegisteredCombo(action, keys[name])
        ownCtrl := action.kind = "gamectrl"
        shown := KeyDisplay(ownCtrl ? "^" keys[name] : keys[name])
        clash := 0
        for reserved in KeyReserved() {
            if (combo = reserved.combo)
                clash := { label: reserved.label, text: reserved.text, viaCtrl: false, otherCtrl: false, shown: shown }
        }
        if (!clash && owners.Has(combo))
            clash := { label: owners[combo].label, text: "", viaCtrl: ownCtrl, otherCtrl: owners[combo].kind = "gamectrl", shown: shown }
        if clash
            skipped[name] := clash
        else
            owners[combo] := action
    }
    return skipped
}

; The warning for a key that was not registered, for the log.
KeySkipMessage(name, clash) {
    mine := name
    for action in KeyActions() {
        if (action.name = name)
            mine := action.label
    }
    return mine ": " KeyClashText(name, clash) " It is not active; change it in Settings."
}

; The current value of every key setting that is set (reads the globals of Main.ahk).
KeyCurrentValues() {
    global
    local values := Map(), action, key
    for action in KeyActions() {
        key := action.name
        try values[key] := %key%
    }
    return values
}

; The rows of the Recording keys popup (Record tab), in the order of its two columns of six: { label, key } with the key readable.
; keys: Map of setting name -> value (see KeyCurrentValues). Reposition and Raise the Dead act as Ctrl + their game key.
; A key that is not registered because another one has it shows "(in use)" first, so a cut-off text keeps the marker.
RecordKeyRows(keys) {
    rows := []
    skips := KeyRegistrationSkips(keys)
    for item in [["Place tower", "PlaceTowerKey"], ["Upgrade tower", "UpgradeTowerKey"], ["Sell tower", "SellTowerKey"],
        ["Delete record", "DeleteTowerRecordingKey"], ["Use ability", "RecordAbilityKey"], ["Hologram tower", "HoloKey"],
        ["Change targets", "ChangeTargetsKey"], ["Align camera", "AlignCameraKey"], ["Brawler reposition", "RepoKey", true],
        ["Raise the Dead", "RaiseDeadKey", true], ["Change DJ track", "ChangeDJTrackKey"], ["Record inputs", "RecordInputsKey"]] {
        value := keys.Get(item[2], "")
        if (value != "" && item.Has(3))
            value := "^" value
        rows.Push({ label: item[1], key: (skips.Has(item[2]) ? "(in use) " : "") KeyDisplay(value) })
    }
    return rows
}

; Whether the recording hotkeys answer: only while recording and with none of the macro's own dialogs open (typing a letter in
; a dialog must not fire the hotkey of that letter). recording: the Recording flag; dialogs: how many are open.
RecordHotkeysLive(recording, dialogs) {
    return recording != false && dialogs <= 0
}

; The two decisions of the Record Inputs hook (Main.ahk OnKeyDown / OnKeyUp). downs: Map of key id -> tick of its recorded down;
; dialogs: how many of the macro's own dialogs are open (typing in them is not a recording).
; A down is recorded (true) unless a dialog is open or the key is already down (auto-repeat); an ignored down leaves no entry.
RecordInputKeyDown(downs, dialogs, keyId, now) {
    if (dialogs > 0 || downs.Has(keyId))
        return false
    downs[keyId] := now
    return true
}

; An up is recorded with its hold time in ms, or -1 when there is nothing to record: a dialog is open, or this key's down was
; not recorded (it came inside a dialog, or before the recording started). The entry of the key is dropped either way, so an up
; seen inside a dialog cannot leave the key looking pressed.
RecordInputKeyUp(downs, dialogs, keyId, now) {
    if !downs.Has(keyId)
        return -1
    hold := now - downs[keyId]
    downs.Delete(keyId)
    return dialogs > 0 ? -1 : hold
}

; Whether a point in client coordinates is inside a client area of width x height.
RecordPointInClient(x, y, width, height) {
    return x >= 0 && y >= 0 && x < width && y < height
}

; What to do with the mouse position for an ability of the given aim (the catalog values "point", "none", "either"):
;   record   record it as it is (no point needed, or the point is inside the game window)
;   refuse   it needs a point and the mouse is not over the game: record nothing
;   ask      it may take a point and the mouse is over the game: ask the player
;   nopoint  it may take a point but the mouse is not over the game: record it without one
RecordAbilityPointDecision(aim, inClient) {
    if (aim = "point")
        return inClient ? "record" : "refuse"
    if (aim = "either")
        return inClient ? "ask" : "nopoint"
    return "record"
}

; The line recorded for an ability: the mouse point is kept for a "point" ability, dropped for a "none" one and kept for an
; "either" one only when hasPoint (the player chose to aim). It parses with AbilityParseStep.
RecordAbilityStep(entry, hasPoint, x, y) {
    if (entry.aim = "point" || (entry.aim = "either" && hasPoint))
        return "UseAbility(" entry.id ", " Integer(x) ", " Integer(y) ")"
    return "UseAbility(" entry.id ")"
}

; The catalog entries sorted by label, for the chooser (a copy: the catalog is not touched).
RecordAbilityOrder(entries) {
    ordered := []
    for entry in entries {
        at := ordered.Length + 1
        while (at > 1 && StrCompare(ordered[at - 1].label, entry.label) > 0)
            at -= 1
        ordered.InsertAt(at, entry)
    }
    return ordered
}

; One line of the chooser.
RecordAbilityRowText(entry) {
    return entry.label " - " entry.tower
}
