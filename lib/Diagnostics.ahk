; Pure logic of the "Diagnostics" group (Setup tab): masking of sensitive data, verdict of a
; detection, report text and Reset Config plan. No GUI, no I/O and no game input: reading the
; system and the GUI live in DiagnosticsUI.ahk and ResetConfigDialog.ahk.

; Masks a line before it leaves the macro (report or clipboard): Discord webhooks (with any
; scheme, host or proxy, also JSON-escaped or encoded), Roblox VIP server links (https, roblox://,
; ro.blox.com and the code parameters), numeric IDs of 17 to 20 digits and C:\Users\<name> or UNC paths
; (the name may contain spaces). literals: exact values that are also replaced (see DiagMaskLiterals).
DiagMaskLine(text, literals := "") {
    sep := "(?:\\?/|%2F)"
    ; Exact values go first: a pattern that covers only part of one would stop the full literal from matching.
    text := DiagMaskLiterals(text, literals)
    ; .../api(/vN)/webhooks/<id>/<token>[?query], with or without a scheme and host in front.
    text := RegExReplace(text, "i)(?:(?:https?(?::|%3A)" sep "{2})?[\w.-]+)?" sep "api(?:" sep "v\d+)?" sep "webhooks" sep "[^\s" . '"' . "'<>]*", "<webhook>")
    ; VIP server links: roblox://..., ro.blox.com/... and roblox.com/share or with privateServerLinkCode.
    text := RegExReplace(text, "i)(?:https?(?::|%3A)" sep "{2})?ro\.blox\.com[^\s" . '"' . "'<>]*", "<vip link>")
    text := RegExReplace(text, "i)roblox(?::|%3A)" sep "{2}[^\s" . '"' . "'<>]*", "<vip link>")
    text := RegExReplace(text, "i)(?:https?(?::|%3A)" sep "{2})?(?:[\w-]+\.)*roblox\.com" sep "share[^\s" . '"' . "'<>]*", "<vip link>")
    text := RegExReplace(text, "i)(?:https?(?::|%3A)" sep "{2})?(?:[\w-]+\.)*roblox\.com" sep "games" sep "[^\s" . '"' . "'<>]*privateServerLinkCode[^\s" . '"' . "'<>]*", "<vip link>")
    text := RegExReplace(text, "i)\b(privateServerLinkCode|linkcode|code)(=|%3D)[^\s&" . '"' . "'<>]+", "$1$2<vip code>")
    text := RegExReplace(text, "(?<!\d)\d{17,20}(?!\d)", "<id>")
    ; UNC paths \\server\share\Users\<name> and local paths X:\Users\<name>. A name with spaces only
    ; counts if a slash follows, and it never swallows the start of another path on the same line.
    text := RegExReplace(text, 'i)\\\\[^\\/\s"<>|*?]+[\\/]+[^\\/\s"<>|*?]+[\\/]+Users[\\/]+[^\\/\r\n"<>|*?]+', "%USERPROFILE%")
    text := RegExReplace(text, 'i)[A-Z]:[\\/]+Users[\\/]+(?:(?:(?![A-Z]:[\\/])[^\\/\r\n"<>|*?])+(?=[\\/])|[^\s\\/"<>|*?]+)', "%USERPROFILE%")
    return DiagMaskLiterals(text, literals)
}

; Replaces the exact values of literals (list of texts): only those of 3 or more characters, case
; insensitive, longest first and also in their JSON-escaped (\/) and encoded (%2F) forms.
DiagMaskLiterals(text, literals) {
    if !IsObject(literals)
        return text
    list := []
    for lit in literals {
        lit := Trim(lit)
        if (StrLen(lit) >= 3)
            list.Push(lit)
    }
    loop list.Length - 1 {
        i := A_Index
        loop list.Length - i {
            j := i + A_Index
            if (StrLen(list[j]) > StrLen(list[i])) {
                tmp := list[i], list[i] := list[j], list[j] := tmp
            }
        }
    }
    for lit in list {
        text := StrReplace(text, lit, "<private>", false)
        if InStr(lit, "/") {
            text := StrReplace(text, StrReplace(lit, "/", "\/"), "<private>", false)
            text := StrReplace(text, StrReplace(StrReplace(lit, "/", "%2F"), ":", "%3A"), "<private>", false)
            text := StrReplace(text, StrReplace(lit, "/", "%2F"), "<private>", false)
        }
    }
    return text
}

; Names from the "Party members" list (comma-separated) without the macro's placeholder values
; ("someone, someone..." or ellipsis), which would mask normal log text.
DiagPartyNames(text) {
    out := []
    for name in StrSplit(text, ",") {
        name := Trim(name)
        if (StrLen(name) >= 3 && !RegExMatch(name, "^\.+$") && !RegExMatch(name, "i)^someone\.*$"))
            out.Push(name)
    }
    return out
}

; Masks a multi-line text, keeping the line breaks.
DiagMaskText(text, literals := "") {
    out := ""
    for line in StrSplit(text, "`n", "`r")
        out .= DiagMaskLine(line, literals) "`r`n"
    return RTrim(out, "`r`n")
}

; Last n non-empty lines of a text (the log). With dropFirst the first line is discarded (the one that is cut off
; when the text starts mid-file; it may start in the middle of a URL).
DiagTailLines(text, n := 30, dropFirst := false) {
    if dropFirst {
        pos := InStr(text, "`n")
        text := pos ? SubStr(text, pos + 1) : ""
    }
    lines := []
    for line in StrSplit(text, "`n", "`r") {
        if (Trim(line) != "")
            lines.Push(line)
    }
    while (lines.Length > n)
        lines.RemoveAt(1)
    return lines
}

; --- Templates the macro looks for in the lobby ---
; Same files, regions, scales and thresholds as JoinGame (Play) and EquipTowers (ITEMS) in Main.ahk.
; op says how the macro compares: ">" or ">=". tests\diagnostics_contract.test.ps1 checks that they do not drift apart.
DiagLobbyChecks() {
    return [{id: "play", name: "Play button", label: "Play", file: "Resources\Play.png", min: 0.65, op: ">"},
        {id: "items", name: "ITEMS button", label: "ITEMS", file: "Resources\items.png", min: 0.56, op: ">"}]
}

; Templates of the tower panel inside a match (waitForTowerUI in Main.ahk).
DiagTowerChecks() {
    return [{id: "v2", name: "Vertical panel", label: "Vertical", file: "Resources\TowerUI\Variant2.png", min: 0.55, op: ">"},
        {id: "v1", name: "Legacy panel", label: "Legacy", file: "Resources\TowerUI\Variant1.png", min: 0.68, op: ">"}]
}

DiagScoreOf(res) {
    try {
        if (IsObject(res) && res.HasProp("score") && IsNumber(res.score))
            return res.score + 0.0
    }
    return 0.0
}

; Verdict of a detection. status: what the search returned ("success", "failed", "error"...).
; Returns {state: "ok" | "low" | "error", score, text, short}. "ok" only if it succeeded and the score exceeds the
; threshold using the same comparison the macro uses. short is the short version for the status line.
DiagVerdict(check, status, score) {
    need := (check.op = ">=" ? ">= " : "> ") Format("{:.2f}", check.min)
    if (status = "error")
        return {state: "error", score: 0.0, text: check.name ": no result", short: check.label " no result"}
    score := IsNumber(score) ? score + 0.0 : 0.0
    passed := status = "success" && (check.op = ">=" ? score >= check.min : score > check.min)
    return {state: passed ? "ok" : "low", score: score,
        text: check.name " " Format("{:.3f}", score) (passed ? " OK" : " below") " (needs " need ")",
        short: check.label " " Format("{:.2f}", score) (passed ? " OK" : " low") " (" need ")"}
}

; info: {found, w, h, active, dpi}. Text of "Test Roblox Window".
DiagWindowText(info) {
    if !info.found
        return "Roblox window not found"
    text := "Found, client " info.w "x" info.h
    if (info.w < 200 || info.h < 200)
        text .= " (too small or minimized)"
    if (info.dpi > 0)
        text .= ", DPI " info.dpi " (" Round(info.dpi * 100 / 96) " %)"
    return text ", " (info.active ? "in front" : "not in front")
}

DiagItemCur(items, id) {
    for item in items {
        if (item.id = id)
            return item.cur
    }
    return "unknown"
}

; d: {version, time, os, items, window, detections [{text}], detectNote, logLines, literals (optional)}. Every line goes through DiagMaskLine.
DiagBuildReport(d) {
    lines := ["Ultimate Macro report", "Version: " d.version, "Time: " d.time, "System: " d.os,
        "Resolution: " DiagItemCur(d.items, "res"), "Display scale: " DiagItemCur(d.items, "scale"), "", "[Windows and Roblox settings]"]
    for item in d.items
        lines.Push(item.group ": " item.label " = " item.detail " [" item.state "]")
    lines.Push("", "[Roblox window]", DiagWindowText(d.window), "", "[Detection scores]")
    if (d.detections.Length) {
        for hit in d.detections
            lines.Push(hit.text)
    } else {
        lines.Push(d.detectNote != "" ? d.detectNote : "Not run")
    }
    lines.Push("", "[Last " d.logLines.Length " log lines]")
    for line in d.logLines
        lines.Push(line)
    literals := d.HasProp("literals") ? d.literals : []
    out := ""
    for line in lines
        out .= DiagMaskLine(line, literals) "`r`n"
    return RTrim(out, "`r`n")
}

; --- Reset Config: plan as data ---

; Settings.tds keys that Reset Config never deletes: webhook links, mention ID and the Enabled switch,
; VIP link, welcome notices (so they do not reappear) and language. The rest of Webhook (pings, screenshots, logs) and
; everything else in Settings.tds is reset. The theme lives in appearance.ini (not in Settings.tds), so it is not touched.
DiagResetKeepKeys() {
    return [["Webhook", "Link"], ["Webhook", "Link2"], ["Webhook", "WebhookUserID"], ["Webhook", "Enabled"],
        ["Options", "VipLink"], ["Options", "UseVipServer"],
        ["Options", "FirstLaunchWelcomeDone"], ["Options", "SetupWelcomeShown"],
        ["Localization", "UseSystem"], ["Localization", "Locale"]]
}

; Text of the two blocks of the dialog (one line per item).
DiagResetItems() {
    return {reset: ["Hotkeys and recording hotkeys", "Delays, mouse speed and game options",
            "Strategy selection and modifiers", "Farming, loadouts, goals and ticket budget",
            "Webhook options (pings, screenshots, logs)", "Party settings"],
        keep: ["Webhook links, mention ID and on/off switch", "VIP server link", "Strategy (.strat) files", "Recordings",
            "Backups folder", "Logs, earnings, language and theme"]}
}

; INI is case-insensitive.
DiagResetIsKept(section, key) {
    for pair in DiagResetKeepKeys() {
        if (StrLower(pair[1]) = StrLower(section) && StrLower(pair[2]) = StrLower(key))
            return true
    }
    return false
}

; Key names from what IniRead(file, section) returns: "key=value" lines. Never returns values.
DiagIniKeys(sectionText) {
    keys := []
    for line in StrSplit(sectionText, "`n", "`r") {
        pos := InStr(line, "=")
        if (pos > 1)
            keys.Push(SubStr(line, 1, pos - 1))
    }
    return keys
}

; layout: Map section -> [keys]. Returns [{op: "section" | "key", section, key}]: deletes the whole section if it
; has no protected key; if it has one, only the unprotected keys.
DiagResetActions(layout) {
    actions := []
    for section, keys in layout {
        protectedSection := false
        for pair in DiagResetKeepKeys() {
            if (StrLower(pair[1]) = StrLower(section))
                protectedSection := true
        }
        if !protectedSection {
            actions.Push({op: "section", section: section, key: ""})
            continue
        }
        for key in keys {
            if !DiagResetIsKept(section, key)
                actions.Push({op: "key", section: section, key: key})
        }
    }
    return actions
}

; --- Timestamped backups ---

; <base>.<yyyyMMdd-HHmmss>.bak
DiagBackupName(base, stamp) => base "." stamp ".bak"

; names: file names (no path). Returns those to delete so that only the newest keep backups
; of <base> remain: only what matches <base>.<8 digits>-<6 digits>.bak exactly counts; nothing else is touched.
DiagBackupsToDelete(names, base, keep := 5) {
    pattern := "^" RegExReplace(base, "[.\\+*?^$()\[\]{}|]", "\$0") "\.(\d{8}-\d{6})\.bak$"
    matches := []
    for name in names {
        if RegExMatch(name, pattern, &m)
            matches.Push({name: name, stamp: m[1]})
    }
    loop matches.Length - 1 {
        i := A_Index
        loop matches.Length - i {
            j := i + A_Index
            if (StrCompare(matches[j].stamp, matches[i].stamp, true) > 0) {
                tmp := matches[i], matches[i] := matches[j], matches[j] := tmp
            }
        }
    }
    out := []
    for index, item in matches {
        if (index > keep)
            out.Push(item.name)
    }
    return out
}
