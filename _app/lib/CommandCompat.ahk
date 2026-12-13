#Requires AutoHotkey v2.0

; The single command compatibility table of Strategy Lab. One row per form of a [Steps] command: does the macro
; understand it (Main.ahk ExecuteStep), does the Sandbox replay execute it, and what to tell the user otherwise.
; The Sandbox runner (sandbox_replay.ahk) and the editor UI (ui\command-compat.js, fed by CommandCompatJson through the
; host) both read THIS table; there is no second list of commands anywhere.
;
; Class of a [Steps] line:
;   blank / comment / decoration  nothing to execute (separators such as "-----" and Info keys such as "title=" are
;                                 decoration, not omissions)
;   supported                     the macro runs it and the Sandbox replay runs it
;   macro_only                    the macro runs it, the Sandbox replay omits it (for example Timescale)
;   ignored_by_macro              looks like a command but the macro does not recognize it: it would be skipped
;                                 silently (Send without hold, a misspelled name, malformed arguments)
;
; "regex" is the macro's own regular expression, copied verbatim from Main.ahk ExecuteStep (or from lib\Timescale.ahk
; TimescaleParseStep). tests\command_compat.test.ahk compares every verbatim row with the real source, so this table
; fails the test run when the macro changes. Every row is verbatim today; a row with verbatim=false would describe
; syntax that Main.ahk does not have yet, and the test skips its regex check.
;
; The macro does NOT classify a line only through ExecuteStep. Main.ahk has three more steps that this table copies and
; tests\command_compat.test.ahk checks literally against the source:
;   1. LoadStrategyFile (Main.ahk): the steps start at a line beginning with [Steps] and end ONLY at one beginning with
;      [Settings]; the lines under any other section after [Steps] are steps too (and run). The [Steps] line itself is
;      kept as a step, so a command written on it runs ("[Steps] ; UpgradeTower(A)"); the [Settings] line is not.
;   2. PlayStrategy (the step loop): it searches UpgradeTower( and SetDJTrack( on the RAW line, comment included and
;      before ExecuteStep strips it. So "; UpgradeTower(Scout1)" RUNS, and "SpawnTower(...) ; UpgradeTower(A)" only
;      upgrades. Rows with a rawRegex model this; the result carries a warning code (see CommandCompatWarningText).
;   3. ExecuteStep: SpatialMalformedStep (lib\SpatialActions.ahk) cuts any line that starts with PursuitPatrol,
;      EnforcerReposition or ActivateEnforcerVan and did not match the full forms above it; the kind "guard" row.
; A result is { class, command, reason, row, warning, step, section }. "step" is the text the macro acts on: the stripped
; line, or the matched UpgradeTower/SetDJTrack call when PlayStrategy takes it from the raw line. A runner that wants to
; behave like the macro parses "step" with the table's regex (CommandCompatSpawn / CommandCompatUpgrade), never its own.
;
; replayKind: "native" (the runner's own parser: SpawnTower/UpgradeTower/Sleep), "metadata" (a handler of
; strategy_metadata.ini, the runner's metadata handler registry), "input" (Click/Send, the runner's input handler registry), "" (not
; replayed). The macro matches rows in this order, first match wins; the order mirrors ExecuteStep.

; UseAbility(...) is validated by the macro's own parser (lib\AbilityCatalog.ahk), which also knows the ability names.
#Include ..\..\lib\AbilityCatalog.ahk

CommandCompatRows() {
    static rows := CommandCompatBuild()
    return rows
}

CommandCompatBuild() {
    skip := "not_replayed_in_sandbox"
    rows := []
    R(command, regex, macro, replay, replayKind, handler, syntax, note, reason, examples, invalid, verbatim := true,
        kind := "step", aliases := [], rawRegex := "") {
        rows.Push({ command: command, regex: regex, macro: macro, replay: replay, replayKind: replayKind,
            handler: handler, syntax: syntax, note: note, reason: reason, examples: examples, invalid: invalid,
            verbatim: verbatim, kind: kind, aliases: aliases, rawRegex: rawRegex })
    }

    R("Timescale", "i)^Timescale\s*=\s*(.+)$", true, false, "", "",
        "Timescale=2x | Timescale(2) | SetTimescale(2)",
        "The macro applies the timescale. Not applied in Sandbox: the replay never changes the game speed or spends tickets.",
        "timescale_not_applied_in_sandbox", ["Timescale=2x", "timescale = 3"], ["Timescale", "Timescale="], true, "step",
        ["SetTimescale"])
    R("Timescale", "i)^(?:Set)?Timescale\s*\(\s*(.+?)\s*\)$", true, false, "", "",
        "Timescale=2x | Timescale(2) | SetTimescale(2)",
        "The macro applies the timescale. Not applied in Sandbox: the replay never changes the game speed or spends tickets.",
        "timescale_not_applied_in_sandbox", ["Timescale(2)", "SetTimescale(3)"], ["Timescale()", "SetTimescale()"], true,
        "step", ["SetTimescale"])
    ; lib\Timescale.ahk TimescaleParseActivate: spends a timescale ticket at this step (the macro, with Timescale on, does not do it at the start).
    R("ActivateTimescale", "i)^ActivateTimescale\s*\(\s*(.+?)\s*\)$", true, false, "", "",
        "ActivateTimescale(1.5x | 2x)",
        "The macro spends a timescale ticket at this step and goes to the speed, only if Timescale is on in the macro. Not applied in Sandbox: the replay never changes the game speed or spends tickets.",
        "timescale_not_applied_in_sandbox", ["ActivateTimescale(2x)", "activatetimescale ( 1.5 )"], ["ActivateTimescale()", "ActivateTimescale"], true,
        "step")
    R("PursuitPatrol", "i)^PursuitPatrol\s*\(\s*([^,]+?)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)$", true, true, "metadata",
        "pursuit_patrol", "PursuitPatrol(towerID, x, y)",
        "Moves a Pursuit patrol area. The macro logs a malformed step instead of running it.", skip,
        ["PursuitPatrol(Pursuit1, 760, 300)"], ["PursuitPatrol(Pursuit1, 760)"])
    R("EnforcerReposition", "i)^EnforcerReposition\s*\(\s*([^,]+?)\s*,\s*([^,]+?)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)$", true, true,
        "metadata", "enforcer_reposition", "EnforcerReposition(enforcerID, towerID, x, y)",
        "Carries a tower with the Helicopter Reposition ability (top-path Enforcer, level 5 or higher). The macro logs a malformed step instead of running it.",
        skip, ["EnforcerReposition(Enf1, Mini1, 1024, 512)"], ["EnforcerReposition(Enf1, 1024, 512)"])
    R("ActivateEnforcerVan", "i)^ActivateEnforcerVan\s*\(\s*(\d*)\s*\)$", true, true, "metadata", "activate_enforcer_van",
        "ActivateEnforcerVan([wait])",
        "Uses the SWAT Van ability (bottom-path Enforcer, level 5 or higher). The macro logs a malformed step instead of running it.",
        skip, ["ActivateEnforcerVan()", "ActivateEnforcerVan(3000)"], ["ActivateEnforcerVan(abc)"])
    ; ExecuteStep: SpatialMalformedStep(step) comes right after the three spatial commands. Anything that starts with one of
    ; their names and did not match the full form is dropped ENTIRELY, including whatever else is on the line.
    R("SpatialMalformedStep", "i)^(?:PursuitPatrol|EnforcerReposition|ActivateEnforcerVan)\b", false, false, "", "",
        "PursuitPatrol(...) | EnforcerReposition(...) | ActivateEnforcerVan(...)",
        "The macro drops the whole line when it starts with one of these names and is not exactly the full form.",
        "bad_arguments", [], ["EnforcerReposition(E1, M1, 10, 20) SellTower(M1)"], true, "guard")
    ; ExecuteStep: AbilityParseStep(step, &ability) comes right after the guard above and before SpawnTower. The regexes are
    ; literally the ones in AbilityParseStep (lib\AbilityCatalog.ahk). The macro also needs the name to be a catalog id and
    ; the point to match the ability (a point ability needs one, a no-click ability takes none): CommandCompatClassifyStep
    ; asks AbilityParseStep for that.
    R("UseAbility", "i)^UseAbility\s*\(\s*([^,()]+?)((?:\s*,\s*\d{1,9}){0,3})\s*\)$", true, true, "metadata", "use_ability",
        "UseAbility(Name [, x, y] [, waitMs])",
        "Fires a tower ability with its hotkey. Name is an ability id. Abilities that ask for a point need x, y; the others take none. The key is the one set under Ability keys. The macro logs a malformed step instead of running it.",
        skip, ["UseAbility(CallToArms)", "UseAbility(Airstrike, 760, 300)", "UseAbility(Bounty, 10, 20, 500)"],
        ["UseAbility()", "UseAbility(Airstrike, 1, 2, 3, 4)"])
    R("AbilityMalformedStep", "i)^UseAbility\b", false, false, "", "", "UseAbility(...)",
        "The macro drops the whole line when it starts with UseAbility and is not exactly a valid form.",
        "bad_arguments", [], ["UseAbility(Airstrike, 1, 2) SellTower(M1)"], true, "guard")
    R("SpawnTower", "i)SpawnTower\s*\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d)\s*,\s*(.*?)\s*\)", true, true, "metadata",
        "spawn_tower", "SpawnTower(x, y, slot, towerID)",
        "Places a tower. The macro only accepts whole, non-negative coordinates and a one-digit slot. The replay places slots 1-5.",
        skip, ["SpawnTower(100, 200, 1, Scout1)"], ["SpawnTower(1, 2, 3)", "SpawnTower(-5, 2, 1, x)", "SpawnTower(a, 2, 1, x)"])
    R("UpgradeTower",
        "i)UpgradeTower\s*\(\s*([^,]+?)\s*(?:,\s*(false|true)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?\s*\)",
        true, true, "native", "", "UpgradeTower(towerID [, skipOpen] [, amount] [, path] [, pathLevel])",
        "Buys upgrades. pathLevel is the last level of the trunk: with path 2 the macro buys the bottom branch once the next level is above it. Without pathLevel it uses 4; 0 means it never takes the branch.", skip,
        ["UpgradeTower(Scout1)", "UpgradeTower(Scout1, false, 3)", "UpgradeTower(Hack1, false, 5, 1, 5)"],
        ["UpgradeTower()", "UpgradeTower(Scout1, maybe)"], true, "step", [],
        "i)UpgradeTower\s*\(\s*([^,]+?)\s*(?:,\s*(false|true)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?(?:,\s*(\d+)\s*)?\s*\)")
    R("CloneTower", "i)CloneTower\s*\(\s*([^,]+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)", true, true, "metadata",
        "clone_tower", "CloneTower(towerID, x, y [, wait])", "Clones a tower with the Hologram ability.", skip,
        ["CloneTower(Jug1, 850, 600, 4000)"], ["CloneTower(a, 1, 2, x)"])
    R("ToggleAutoskip", "i)^ToggleAutoskip\s*\(\s*\)$", true, false, "", "", "ToggleAutoskip()",
        "The macro presses the autoskip toggle. Not replayed in Sandbox.", skip, ["ToggleAutoskip()"],
        ["ToggleAutoskip(1)", "ToggleAutoskip"])
    R("ChangeTargets", "i)ChangeTargets\s*\(\s*([^,]+?)\s*,\s*([^)]+?)\s*\)", true, false, "", "",
        "ChangeTargets(towerID, target)", "The macro cycles the tower targeting. Not replayed in Sandbox.", skip,
        ["ChangeTargets(Mini1, Strongest)"], ["ChangeTargets(Mini1)"])
    R("CloneTower", "i)CloneTower\s*\(\s*([^,]+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)", true, true, "metadata", "clone_tower",
        "CloneTower(towerID, x, y [, wait])", "Clones a tower with the Hologram ability.", skip,
        ["CloneTower(Jug1, 850, 600)"], ["CloneTower(a, 1)", "CloneTower(a, b, c)"])
    R("ActivateRaiseTheDead", "i)ActivateRaiseTheDead\s*\(\s*(\d+)\s*\)", true, false, "", "",
        "ActivateRaiseTheDead([wait])",
        "The macro presses the Raise the Dead key. Not replayed in Sandbox (no image contract proves the summon).", skip,
        ["ActivateRaiseTheDead(2500)"], ["ActivateRaiseTheDead(abc)"])
    R("ActivateRaiseTheDead", "i)ActivateRaiseTheDead\s*\(\s*\)", true, false, "", "", "ActivateRaiseTheDead([wait])",
        "The macro presses the Raise the Dead key. Not replayed in Sandbox (no image contract proves the summon).", skip,
        ["ActivateRaiseTheDead()"], [])
    R("BrawlerReposition", "i)BrawlerReposition\s*\(\s*([^,]+?)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)", true, true, "metadata",
        "brawler_reposition", "BrawlerReposition(towerID, x, y)", "Moves a Brawler with its reposition ability.", skip,
        ["BrawlerReposition(Brawl1, 900, 600)"], ["BrawlerReposition(Brawl1, 900)"])
    R("SetDJTrack", "i)SetDJTrack\s*\(\s*(.+?)\s*\)", true, false, "", "", 'SetDJTrack("track")',
        "The macro selects the DJ track. Not replayed in Sandbox.", skip, ['SetDJTrack("green")'],
        ["SetDJTrack()", "SetDJTrack"], true, "step", [], "i)SetDJTrack\s*\(\s*([^\s,)]+)\s*\)")
    R("Click", "i)^Click\s*\(\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*(.+?))?\s*\)$", true, true, "input", "click",
        "Click(x, y [, Right])",
        "Whole coordinates on a fixed 1920x1009 base, scaled to the client size (not the strategy size), the same in the macro and in the replay. Add Right for a right click.",
        skip, ["Click(1750, 250)", "Click(1750, 250, Right)"], ["Click(10)", "Click(a, b)", "Click()", "Click(-5, 10)"])
    R("Send", 'i)^Send\s*\(\s*"([^"]+)"\s*,\s*hold:=(\d+)\s*\)$', true, true, "input", "send_hold", 'Send("key", hold:=ms)',
        "Only this form is understood: a Send without hold:=ms is ignored by the macro. The replay holds the key for the same time (at most 30000 ms).",
        skip, ['Send("w", hold:=1000)'], ['Send("w")', 'Send("w", 300)', 'Send(w, hold:=3)', 'Send("w", hold:=abc)',
            'Send("", hold:=3)'])
    R("Sleep", "i)^Sleep\s*\(\s*(\d+)\s*\)$", true, true, "native", "", "Sleep(ms)", "Waits.", skip, ["Sleep(1500)"],
        ["Sleep(abc)", "Sleep()"])
    R("Commander", "i)Commander\s*:=\s*true", true, false, "", "", "Commander := true",
        "Tells the macro a Commander is in the loadout. Not replayed in Sandbox.", skip, ["Commander := true"],
        ["Commander = true"])
    R("SellTower", "i)SellTower\s*\(\s*([^)]+?)\s*\)", true, false, "", "", "SellTower(towerID)",
        "The macro sells the tower. Not replayed in Sandbox.", skip, ["SellTower(Mini1)"], ["SellTower()"])
    R("modifiers", "", true, false, "", "", "modifiers=Fog, ...  ([Settings] key)",
        "The macro applies the match modifiers in the map menu. Not applied in Sandbox: the replay never opens the menu or spends tickets.",
        "", [], [], true, "setting")
    return rows
}

; Info keys and separators are decoration: nothing for the macro or the replay to do and nothing lost.
CommandCompatDecoration() {
    static patterns := ["^-{3,}", "i)^(?:title|author|desc|time|income)\s*=", "^={3,}"]
    return patterns
}

CommandCompatStripComment(line) {
    return Trim(RegExReplace(line, "\s*;.*$", ""))
}

; Lines under a section other than [Steps] that the macro still reads as steps (it only stops at [Settings]) but that carry
; no command: the section headings and "key=value" lines. The macro skips them without an effect, so they are decoration.
CommandCompatSectionDecoration() {
    static patterns := ["^\[[^\]]*\]", "^[A-Za-z_][A-Za-z0-9_ .-]*="]
    return patterns
}

; What the user is told when the macro does something different from what the line looks like. {command} is replaced by
; the command the macro runs. Sent to the UI inside CommandCompatJson, so the texts exist once.
CommandCompatWarnings() {
    static warnings := Map(
        "commented_command_runs", { message: "The macro runs this line even though it is commented out",
            detail: "The macro looks for {command}( on the whole line, comment included, so a commented-out {command} still runs. Delete the line to stop it." },
        "commented_command_replaces", { message: "The macro runs the {command} inside the comment on this line",
            detail: "The macro looks for {command}( on the whole line, comment included, so it runs the {command} after the semicolon instead of what comes before the comment." },
        "other_command_skipped", { message: "The macro runs only {command} on this line",
            detail: "The macro runs only {command} on this line and skips the rest of it." }
    )
    return warnings
}

CommandCompatWarningText(code, command, detail := false) {
    warnings := CommandCompatWarnings()
    if !warnings.Has(code)
        return ""
    return StrReplace(detail ? warnings[code].detail : warnings[code].message, "{command}", command)
}

CommandCompatResult(class, command := "", reason := "", row := 0, step := "", warning := "", section := "steps") {
    return { class: class, command: command, reason: reason, row: row, step: step, warning: warning, section: section }
}

; Classifies one line of the steps the way the macro treats it. Returns { class, command, reason, row, step, warning,
; section }. `line` is the line as the macro reads it (RAW, comment included): PlayStrategy (Main.ahk) searches UpgradeTower(
; and SetDJTrack( on it BEFORE ExecuteStep strips the comment, and runs that command whatever else the line holds.
; `section` is the section the line is in (a heading after [Steps] is a section whose lines the macro still reads).
CommandCompatClassify(line, section := "steps") {
    raw := Trim(String(line))
    if (raw = "")
        return CommandCompatResult("blank", , , , , , section)
    step := CommandCompatStripComment(raw)

    ; Main.ahk PlayStrategy: the raw-line searches, in this order, ahead of everything else.
    for row in CommandCompatRows() {
        if (row.kind != "step" || row.rawRegex = "")
            continue
        if !RegExMatch(raw, row.rawRegex, &hit)
            continue
        warning := ""
        if (step = "")
            warning := "commented_command_runs"
        else if !RegExMatch(step, row.rawRegex, &inStep)
            warning := "commented_command_replaces"
        else if (CommandCompatClassifyStep(step, section).command != row.command || CommandCompatSkipsCommand(step, inStep))
            warning := "other_command_skipped"
        if row.replay
            return CommandCompatResult("supported", row.command, , row, hit[0], warning, section)
        return CommandCompatResult("macro_only", row.command, row.reason, row, hit[0], warning, section)
    }

    if (step = "")
        return CommandCompatResult("comment", , , , , , section)
    return CommandCompatClassifyStep(step, section)
}

; ExecuteStep on a line whose comment is already stripped, in the macro's own order.
CommandCompatClassifyStep(step, section := "steps") {
    for row in CommandCompatRows() {
        if (row.kind = "guard" && RegExMatch(step, row.regex)) {
            ; SpatialMalformedStep: the whole line is dropped, whatever else it says.
            known := ""
            if RegExMatch(step, "^([A-Za-z_][A-Za-z0-9_]*)", &spatial)
                known := CommandCompatKnownName(spatial[1])
            return CommandCompatResult("ignored_by_macro", known, "bad_arguments", , step, , section)
        }
        if (row.kind != "step" || row.regex = "")
            continue
        if !RegExMatch(step, row.regex, &hit)
            continue
        ; AbilityParseStep also checks the name and the point against the catalog.
        if (row.command = "UseAbility" && AbilityParseStep(step, &abilitySpec) != "ok")
            return CommandCompatResult("ignored_by_macro", row.command, "bad_arguments", , step, , section)
        ; ExecuteStep returns after the first row that matches (unanchored ones match anywhere in the line), so a second command on
        ; the line is skipped without a word; the step is then the call the macro ran.
        warning := CommandCompatSkipsCommand(step, hit) ? "other_command_skipped" : ""
        ; The step is the call itself even without a second command: an unanchored row also matches inside "Call(...) note".
        shown := hit[0]
        if row.replay
            return CommandCompatResult("supported", row.command, , row, shown, warning, section)
        return CommandCompatResult("macro_only", row.command, row.reason, row, shown, warning, section)
    }

    for pattern in CommandCompatDecoration() {
        if RegExMatch(step, pattern)
            return CommandCompatResult("decoration", , , , , , section)
    }
    if (section != "steps") {
        for pattern in CommandCompatSectionDecoration() {
            if RegExMatch(step, pattern)
                return CommandCompatResult("decoration", , , , , , section)
        }
    }

    known := ""
    if RegExMatch(step, "^([A-Za-z_][A-Za-z0-9_]*)", &name)
        known := CommandCompatKnownName(name[1])
    if (known != "")
        return CommandCompatResult("ignored_by_macro", known, "bad_arguments", , step, , section)
    return CommandCompatResult("ignored_by_macro", , "unknown_command", , step, , section)
}

; true when a line that PlayStrategy takes holds another command besides the one it runs (hit, its match in step): that one
; is skipped without a word. A malformed one counts too:
; whoever wrote "UpgradeTower(A) SpawnTower(1, 2, 3)" expected both.
CommandCompatSkipsCommand(step, hit) {
    rest := Trim(SubStr(step, 1, hit.Pos - 1) " " SubStr(step, hit.Pos + hit.Len))
    if (rest = "")
        return false
    pos := 1
    while (pos := RegExMatch(rest, "([A-Za-z_][A-Za-z0-9_]*)\s*\(", &call, pos)) {
        if (CommandCompatKnownName(call[1]) != "")
            return true
        pos += call.Len
    }
    ; the forms without parentheses (Commander := true)
    for row in CommandCompatRows() {
        if (row.kind = "step" && row.regex != "" && RegExMatch(rest, row.regex))
            return true
    }
    return false
}

; The canonical command name when `name` is a command (or an alias of one) the table knows, else "".
CommandCompatKnownName(name) {
    for row in CommandCompatRows() {
        if (row.kind != "step")
            continue
        if (StrLower(row.command) = StrLower(name))
            return row.command
        for alias in row.aliases {
            if (StrLower(alias) = StrLower(name))
                return row.command
        }
    }
    return ""
}

; The syntax text of a command (for messages).
CommandCompatSyntax(command) {
    for row in CommandCompatRows() {
        if (row.command = command)
            return row.syntax
    }
    return ""
}

; The first row of a command, or 0.
CommandCompatFindRow(command) {
    for row in CommandCompatRows() {
        if (StrLower(row.command) = StrLower(command))
            return row
    }
    return 0
}

; Every [Steps] line of a .strat file, classified: [{ lineNo, text, class, command, reason }].
CommandCompatClassifyFile(path) {
    return CommandCompatClassifyText(FileRead(path, "UTF-8"))
}

; The lines the macro loads as steps, as Main.ahk LoadStrategyFile does: they start at a line that begins with [Steps] and
; stop ONLY at one that begins with [Settings] (a prefix match, either case). Every other heading after [Steps] is part of
; the steps: its lines are read, and run when they hold a command. The [Steps] line is a step too: it is listed only when
; the macro runs something on it, so a plain heading stays out. Each item: { lineNo, text, class, command, reason, warning, step, section }.
CommandCompatClassifyText(text) {
    items := []
    inSteps := false
    section := ""
    lineNo := 0
    for line in StrSplit(StrReplace(text, "`r"), "`n") {
        lineNo += 1
        trimmed := Trim(line)
        if RegExMatch(trimmed, "i)^\[Settings\]") {
            inSteps := false
            continue
        }
        if RegExMatch(trimmed, "i)^\[Steps\]") {
            inSteps := true
            section := "steps"
            heading := CommandCompatClassify(line, section)
            if (heading.class != "supported" && heading.class != "macro_only")
                continue
        }
        if !inSteps
            continue
        if RegExMatch(trimmed, "^\[([^\]]+)\]", &title)
            section := StrLower(Trim(title[1]))
        result := CommandCompatClassify(line, section)
        items.Push({ lineNo: lineNo, text: trimmed, class: result.class, command: result.command, reason: result.reason,
            warning: result.warning, step: result.step, section: result.section })
    }
    return items
}

; What the runner needs to behave like the macro, parsed from the text the macro acts on (the "step" of a classified line)
; with the macro's own regex from the table. Return 0 when the text is not that command.
CommandCompatSpawn(step) {
    row := CommandCompatFindRow("SpawnTower")
    if (!IsObject(row) || !RegExMatch(step, row.regex, &m))
        return 0
    return { x: Integer(m[1]), y: Integer(m[2]), slot: Integer(m[3]), id: Trim(m[4]) }
}

; UpgradeTower: defaults are the macro's (amount 1, path 0, pathLevel 4); the *Given flags say what the line wrote.
CommandCompatUpgrade(step) {
    row := CommandCompatFindRow("UpgradeTower")
    if (!IsObject(row) || !RegExMatch(step, row.regex, &m))
        return 0
    return { id: Trim(m[1]), skipOpen: (m[2] = "true"), amount: (m[3] != "") ? Integer(m[3]) : 1, amountGiven: (m[3] != ""),
        path: (m[4] != "") ? Integer(m[4]) : 0, pathGiven: (m[4] != ""),
        pathLevel: (m[5] != "") ? Integer(m[5]) : 4, pathLevelGiven: (m[5] != "") }
}

CommandCompatSleep(step) {
    row := CommandCompatFindRow("Sleep")
    if (!IsObject(row) || !RegExMatch(step, row.regex, &m))
        return 0
    return { ms: Integer(m[1]) }
}

CommandCompatQuote(text) {
    text := StrReplace(String(text), "\", "\\")
    text := StrReplace(text, '"', '\"')
    text := StrReplace(text, "`r", "\r")
    text := StrReplace(text, "`n", "\n")
    text := StrReplace(text, "`t", "\t")
    return '"' text '"'
}

; The table as the host sends it to the UI. The regular expressions travel without the "i)" prefix: the UI compiles
; them case-insensitively.
CommandCompatJson() {
    rows := ""
    for row in CommandCompatRows() {
        regex := RegExReplace(row.regex, "^i\)")
        aliases := ""
        for alias in row.aliases
            aliases .= (aliases = "" ? "" : ",") CommandCompatQuote(alias)
        rows .= (rows = "" ? "" : ",") "{"
            . '"command":' CommandCompatQuote(row.command) ','
            . '"kind":' CommandCompatQuote(row.kind) ','
            . '"regex":' CommandCompatQuote(regex) ','
            . '"macro":' (row.macro ? "true" : "false") ','
            . '"replay":' (row.replay ? "true" : "false") ','
            . '"replayKind":' CommandCompatQuote(row.replayKind) ','
            . '"handler":' CommandCompatQuote(row.handler) ','
            . '"syntax":' CommandCompatQuote(row.syntax) ','
            . '"note":' CommandCompatQuote(row.note) ','
            . '"reason":' CommandCompatQuote(row.reason) ','
            . '"rawRegex":' CommandCompatQuote(RegExReplace(row.rawRegex, "^i\)")) ','
            . '"aliases":[' aliases ']'
            . "}"
    }
    decoration := ""
    for pattern in CommandCompatDecoration()
        decoration .= (decoration = "" ? "" : ",") CommandCompatQuote(RegExReplace(pattern, "^i\)"))
    sectionDecoration := ""
    for pattern in CommandCompatSectionDecoration()
        sectionDecoration .= (sectionDecoration = "" ? "" : ",") CommandCompatQuote(pattern)
    warnings := ""
    for code, warning in CommandCompatWarnings()
        warnings .= (warnings = "" ? "" : ",") CommandCompatQuote(code) ':{"message":' CommandCompatQuote(warning.message)
            . ',"detail":' CommandCompatQuote(warning.detail) '}'
    ; What AbilityParseStep needs to judge a UseAbility line (name, aliases, whether it takes a point): the UI applies the same
    ; rule as the macro, so a name or point the macro drops is not shown as a line that runs.
    abilities := ""
    for entry in AbilityCatalog() {
        names := ""
        for alias in entry.aliases
            names .= (names = "" ? "" : ",") CommandCompatQuote(alias)
        abilities .= (abilities = "" ? "" : ",") '{"id":' CommandCompatQuote(entry.id) ',"aim":' CommandCompatQuote(entry.aim) ',"aliases":[' names ']}'
    }
    return '{"version":2,"rows":[' rows '],"decoration":[' decoration '],"sectionDecoration":[' sectionDecoration '],"warnings":{' warnings '},"abilities":[' abilities ']}'
}
