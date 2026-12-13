#Requires AutoHotkey v2.0

; StrategyMetadata is the single runtime reader for tower-path and strategy-action
; contracts. Callers provide the registry path because Main, the editor host, and
; Sandbox Replay run from different script directories.
;
; UseAbility and its abilities do NOT come from the .ini: they are built from lib\AbilityCatalog.ahk, the list the macro uses.

#Include %A_LineFile%\..\..\..\lib\AbilityCatalog.ahk

StrategyMetadataLoad(path) {
    static caches := Map()
    fullPath := StrategyMetadataFullPath(path)
    if caches.Has(fullPath)
        return caches[fullPath]
    if !FileExist(fullPath)
        throw Error("Strategy metadata registry is missing: " fullPath)

    registry := {
        path: fullPath,
        schemaVersion: StrategyMetadataReadInt(fullPath, "Registry", "schemaVersion", 0),
        pathTowers: Map(),
        pathAliases: Map(),
        actions: Map(),
        capabilities: Map()
    }
    if (registry.schemaVersion != 2)
        throw Error("Unsupported strategy metadata schema: " registry.schemaVersion)

    for canonical in StrategyMetadataReadList(fullPath, "Registry", "pathTowers") {
        section := "PathTower." canonical
        tower := {
            canonical: canonical,
            display: IniRead(fullPath, section, "display", canonical),
            aliases: StrategyMetadataReadList(fullPath, section, "aliases"),
            branchLevel: StrategyMetadataReadInt(fullPath, section, "branchLevel", 0),
            maxLevel: StrategyMetadataReadInt(fullPath, section, "maxLevel", 0),
            topBranchInput: IniRead(fullPath, section, "topBranchInput", "upgrade"),
            bottomBranchInput: IniRead(fullPath, section, "bottomBranchInput", "upgradeBottom"),
            topPostBranchPolicy: IniRead(fullPath, section, "topPostBranchPolicy", "qa-required"),
            topPostBranchInput: IniRead(fullPath, section, "topPostBranchInput", "qa-required"),
            bottomPostBranchPolicy: IniRead(fullPath, section, "bottomPostBranchPolicy", "qa-required"),
            bottomPostBranchInput: IniRead(fullPath, section, "bottomPostBranchInput", "qa-required"),
            postBranchEvidence: IniRead(fullPath, section, "postBranchEvidence", ""),
            source: IniRead(fullPath, section, "source", "")
        }
        if (tower.branchLevel <= 0)
            throw Error(section " has an invalid branchLevel.")
        if (tower.maxLevel < tower.branchLevel)
            throw Error(section " has a maxLevel below its branchLevel.")
        StrategyMetadataValidatePostBranchPolicy(section, tower, 1)
        StrategyMetadataValidatePostBranchPolicy(section, tower, 2)
        registry.pathTowers[canonical] := tower
        for alias in tower.aliases {
            key := StrategyMetadataNormalizeTower(alias)
            if (key = "")
                continue
            if (registry.pathAliases.Has(key) && registry.pathAliases[key] != canonical)
                throw Error("Duplicate path-tower alias: " alias)
            registry.pathAliases[key] := canonical
        }
    }

    for command in StrategyMetadataReadList(fullPath, "Registry", "strategyActions") {
        section := "Action." command
        registry.actions[StrLower(command)] := {
            command: command,
            label: IniRead(fullPath, section, "label", command),
            kind: IniRead(fullPath, section, "kind", ""),
            editorMode: IniRead(fullPath, section, "editorMode", "nonspatial"),
            xArg: StrategyMetadataReadInt(fullPath, section, "xArg", 0),
            yArg: StrategyMetadataReadInt(fullPath, section, "yArg", 0),
            actorArg: StrategyMetadataReadInt(fullPath, section, "actorArg", 0),
            targetArg: StrategyMetadataReadInt(fullPath, section, "targetArg", 0),
            waitArg: StrategyMetadataReadInt(fullPath, section, "waitArg", 0),
            replayHandler: IniRead(fullPath, section, "replayHandler", "unsupported"),
            runtimeHandler: IniRead(fullPath, section, "runtimeHandler", "unsupported"),
            replaySupport: IniRead(fullPath, section, "replaySupport", "unsupported"),
            providerTower: IniRead(fullPath, section, "providerTower", ""),
            providerMinLevel: StrategyMetadataReadInt(fullPath, section, "providerMinLevel", 0),
            providerPath: StrategyMetadataReadInt(fullPath, section, "providerPath", 0),
            unsupportedReason: IniRead(fullPath, section, "unsupportedReason", ""),
            menuPolicy: IniRead(fullPath, section, "menuPolicy", "unchanged"),
            activationPolicy: IniRead(fullPath, section, "activationPolicy", ""),
            abilityReadyIcon: IniRead(fullPath, section, "abilityReadyIcon", ""),
            abilityCooldownIcon: IniRead(fullPath, section, "abilityCooldownIcon", ""),
            abilitySearchScope: IniRead(fullPath, section, "abilitySearchScope", "global-stack"),
            abilityFallback: IniRead(fullPath, section, "abilityFallback", "none"),
            abilityProviderPolicy: IniRead(fullPath, section, "abilityProviderPolicy", "any-ready"),
            successEvidence: IniRead(fullPath, section, "successEvidence", "none"),
            rejectionEvidence: IniRead(fullPath, section, "rejectionEvidence", "none"),
            manualQa: IniRead(fullPath, section, "manualQa", "required")
        }
    }

    ability := StrategyMetadataAbilityAction()
    registry.actions[StrLower(ability.command)] := ability

    for capabilityName in StrategyMetadataReadList(fullPath, "Registry", "auditedCapabilities") {
        section := "Capability." capabilityName
        registry.capabilities[capabilityName] := {
            name: capabilityName,
            tower: IniRead(fullPath, section, "tower", ""),
            ability: IniRead(fullPath, section, "ability", ""),
            spatialKind: IniRead(fullPath, section, "spatialKind", ""),
            strategySupport: IniRead(fullPath, section, "strategySupport", "unsupported"),
            unsupportedReason: IniRead(fullPath, section, "unsupportedReason", ""),
            source: IniRead(fullPath, section, "source", "")
        }
    }

    caches[fullPath] := registry
    return registry
}

; UseAbility(Name [, x, y] [, wait]). The positions are those of the form with a point; with a single number that number is
; the wait, so whoever reads a step goes through AbilityParseStep (the runner) or the same rule in ui\spatial-actions.js.
; The tower, level and path depend on the ability: they are in StrategyMetadataAbilitiesJson, not here.
StrategyMetadataAbilityAction() {
    return {
        command: "UseAbility",
        label: "Use Ability",
        kind: "ability-point",
        editorMode: "spatial",
        xArg: 2,
        yArg: 3,
        actorArg: 0,
        targetArg: 0,
        waitArg: 4,
        replayHandler: "use_ability",
        runtimeHandler: "use_ability",
        replaySupport: "supported",
        providerTower: "",
        providerMinLevel: 0,
        providerPath: 0,
        unsupportedReason: "",
        menuPolicy: "neutral-before-ability",
        activationPolicy: "configured-hotkey",
        abilityReadyIcon: "",
        abilityCooldownIcon: "",
        abilitySearchScope: "none",
        abilityFallback: "none",
        abilityProviderPolicy: "any-ready",
        successEvidence: "With a point: placement mode seen, one click and no rejection. Without one only the key press is known",
        rejectionEvidence: "cannot-place or stunned message, or placement mode never seen",
        manualQa: "required-release-qa"
    }
}

; The abilities as the interface receives them ("abilities" of the metadata JSON).
StrategyMetadataAbilitiesJson() {
    items := ""
    for entry in AbilityCatalog() {
        aliases := ""
        for alias in entry.aliases
            aliases .= (aliases = "" ? "" : ",") StrategyMetadataJsonQuote(alias)
        towerAliases := ""
        for alias in entry.towerAliases
            towerAliases .= (towerAliases = "" ? "" : ",") StrategyMetadataJsonQuote(alias)
        items .= (items = "" ? "" : ",") "{"
            . '"id":' StrategyMetadataJsonQuote(entry.id) ','
            . '"label":' StrategyMetadataJsonQuote(entry.label) ','
            . '"tower":' StrategyMetadataJsonQuote(entry.tower) ','
            . '"towerAliases":[' towerAliases '],'
            . '"aliases":[' aliases '],'
            . '"minLevel":' entry.minLevel ','
            . '"path":' entry.path ','
            . '"aim":' StrategyMetadataJsonQuote(entry.aim) ','
            . '"pressOnce":' (entry.pressOnce ? "true" : "false") ','
            . '"cooldown":' entry.cooldown ','
            . '"keyName":' StrategyMetadataJsonQuote(entry.keyName) ','
            . '"note":' StrategyMetadataJsonQuote(entry.note)
            . "}"
    }
    return "[" items "]"
}

StrategyMetadataJsonQuote(text) {
    text := StrReplace(String(text), "\", "\\")
    text := StrReplace(text, '"', '\"')
    text := StrReplace(text, "`r", "\r")
    text := StrReplace(text, "`n", "\n")
    text := StrReplace(text, "`t", "\t")
    return '"' text '"'
}

StrategyMetadataFullPath(path) {
    size := DllCall("Kernel32.dll\GetFullPathNameW", "Str", path, "UInt", 0, "Ptr", 0, "Ptr", 0, "UInt")
    if (size <= 0)
        return path
    pathBuffer := Buffer(size * 2, 0)
    DllCall("Kernel32.dll\GetFullPathNameW", "Str", path, "UInt", size, "Ptr", pathBuffer, "Ptr", 0, "UInt")
    return StrGet(pathBuffer)
}

StrategyMetadataNormalizeTower(value) {
    value := RegExReplace(Trim(value), "i)\d+$")
    return StrLower(RegExReplace(value, "[^A-Za-z0-9]"))
}

StrategyMetadataFindPathTower(registry, towerName) {
    key := StrategyMetadataNormalizeTower(towerName)
    if (key != "" && registry.pathAliases.Has(key))
        return registry.pathTowers[registry.pathAliases[key]]
    return 0
}

StrategyMetadataFindAction(registry, command) {
    key := StrLower(Trim(command))
    return registry.actions.Has(key) ? registry.actions[key] : 0
}

StrategyMetadataValidatePostBranchPolicy(section, tower, path) {
    policy := (path = 2) ? tower.bottomPostBranchPolicy : tower.topPostBranchPolicy
    input := (path = 2) ? tower.bottomPostBranchInput : tower.topPostBranchInput
    branchInput := (path = 2) ? tower.bottomBranchInput : tower.topBranchInput
    label := (path = 2) ? "bottom" : "top"

    if !(policy = "persistent" || policy = "branch-selection-only" || policy = "not-applicable"
        || policy = "qa-required")
        throw Error(section " has an invalid " label "PostBranchPolicy: " policy)

    if (tower.maxLevel = tower.branchLevel) {
        if (policy != "not-applicable" || input != "not-applicable")
            throw Error(section " must mark its " label " post-branch policy/input not-applicable.")
        return
    }

    if (policy = "not-applicable")
        throw Error(section " has post-branch levels but marks the " label " policy not-applicable.")
    if (policy = "qa-required") {
        if (input != "qa-required")
            throw Error(section " must pair qa-required " label " policy and input.")
        return
    }
    if !(input = "upgrade" || input = "upgradeBottom")
        throw Error(section " has an invalid " label "PostBranchInput: " input)
    if (policy = "persistent" && input != branchInput)
        throw Error(section " persistent " label " policy must retain its branch input.")
}

StrategyMetadataResolveUpgradeInput(tower, nextLevel, path) {
    if !IsObject(tower)
        return { ok: true, input: "upgrade", useBottom: false, phase: "pre-branch", policy: "default", reason: "" }
    ; Strategy syntax historically treats omitted/default path 0 as Top.
    if (path = 0)
        path := 1
    if (path < 1 || path > 2) {
        return { ok: false, input: "", useBottom: false, phase: "pre-branch", policy: "invalid",
            reason: "invalid_path:" tower.canonical ":" path }
    }
    if (nextLevel < tower.branchLevel)
        return { ok: true, input: "upgrade", useBottom: false, phase: "pre-branch", policy: "default", reason: "" }

    branchInput := (path = 2) ? tower.bottomBranchInput : tower.topBranchInput
    if (nextLevel = tower.branchLevel) {
        return { ok: true, input: branchInput, useBottom: branchInput = "upgradeBottom", phase: "branch",
            policy: "branch-selection", reason: "" }
    }

    if (nextLevel > tower.maxLevel) {
        return { ok: false, input: "", useBottom: false, phase: "post-branch", policy: "not-applicable",
            reason: "level_exceeds_known_max:" tower.canonical ":" nextLevel }
    }

    policy := (path = 2) ? tower.bottomPostBranchPolicy : tower.topPostBranchPolicy
    input := (path = 2) ? tower.bottomPostBranchInput : tower.topPostBranchInput
    if (policy = "qa-required") {
        return { ok: false, input: "", useBottom: false, phase: "post-branch", policy: policy,
            reason: "path_policy_qa_required:" tower.canonical ":path" path ":level" nextLevel }
    }
    if (policy = "not-applicable") {
        return { ok: false, input: "", useBottom: false, phase: "post-branch", policy: policy,
            reason: "post_branch_not_applicable:" tower.canonical ":path" path ":level" nextLevel }
    }

    return { ok: true, input: input, useBottom: input = "upgradeBottom", phase: "post-branch", policy: policy,
        reason: "" }
}

StrategyMetadataReadList(path, section, key) {
    result := []
    raw := IniRead(path, section, key, "")
    for value in StrSplit(raw, "|") {
        value := Trim(value)
        if (value != "")
            result.Push(value)
    }
    return result
}

StrategyMetadataReadInt(path, section, key, fallback := 0) {
    value := IniRead(path, section, key, fallback)
    try return Integer(value)
    catch
        return fallback
}
