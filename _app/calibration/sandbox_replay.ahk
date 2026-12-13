#Requires AutoHotkey v2.0
#SingleInstance Force
#Include ..\..\lib\Gdip_All.ahk
#Include ..\..\lib\ImageSearch\ImageSearch.ahk
#Include ..\lib\StrategyMetadata.ahk
#Include ..\..\lib\SpatialActionContract.ahk
#Include ..\lib\GameInput.ahk
#Include ..\lib\CommandCompat.ahk
#Include ..\lib\ReplayInput.ahk
#Include ..\lib\ReplayAbility.ahk
#Include ..\lib\ReplayRun.ahk
#Include ..\lib\CameraLibrary.ahk

CoordMode("Mouse", "Client")
CoordMode("Pixel", "Client")
SendMode("Event")

global DebugConsole := 1
global LogLines := []
global OverlayHWND := 0
global OverlayBitmap := 0
global OverlayGraphics := 0
global OverlayPicHWND := 0
global OverlayWidth := 500
global OverlayHeight := 200
global OverlayX := 1400
global OverlayY := 820
global SLE_ReplayLogPath := ""
global SLE_ReplayUiState := { mode: "unknown", towerId: "", reason: "startup" }
global SLE_NoDialogs := false
; The command the run is executing (an action or an input): whatever ends the run closes it, it never stays "running".
global SLE_ActiveAction := 0
global SLE_MacroRootOverride := ""
global SLE_GdipToken := Gdip_Startup()
OnExit(SLE_CleanupGdip)
OnMessage(0x84, DebugOverlayHitTest)

Esc:: SLE_CancelReplay("Stopped with Esc.")
F2:: SLE_CancelReplay("Stopped with F2.")

; Arguments: <strat> [--run <id>] [--status-file <path>] [--no-dialogs] [--macro-root <path>] | --self-test
;   --run         id of this run (the host names the status file after it: replay-status-<id>.ini)
;   --no-dialogs  used by the tests: no MsgBox ever, and the runner stops with "refused / no_dialogs_mode" before it
;                 would touch Roblox. Only then are --status-file and --macro-root honored.
args := SLE_ParseRunnerArgs()
SLE_NoDialogs := args.noDialogs

if args.selfTest {
    try {
        SLE_ValidateReplayHandlerRegistry()
        SLE_ValidateReplayInputRegistry()
        SLE_RunParserContractSelfTest()
        SLE_RunParserTableSelfTest()
        SLE_RunParserAbilitySelfTest()
        ExitApp(0)
    } catch as err {
        FileAppend("Sandbox replay parser self-test failed: " err.Message " (" err.File ":" err.Line ")`n" err.Stack "`n", "**")
        ExitApp(2)
    }
}

stratPath := args.strat
statusPath := (SLE_NoDialogs && args.statusFile != "") ? args.statusFile
    : (stratPath != "" ? ReplayRun.StatusPathFor(stratPath, args.run) : A_Temp "\" ReplayRun.StatusFileName(args.run))
if (SLE_NoDialogs && args.macroRoot != "")
    SLE_MacroRootOverride := args.macroRoot
ReplayRun.Init(statusPath, args.run)
ReplayRun.Install(GameReleaseAll, !SLE_NoDialogs)
ReplayRun.OnFinish := SLE_CloseActiveAction
GameInput.Log := SLE_GameInputLog

try {
    SLE_ValidateReplayHandlerRegistry()
    SLE_ValidateReplayInputRegistry()
} catch as err {
    SLE_Refuse("handler_registry_invalid", "The replay handler registry is invalid: " err.Message,
        "Sandbox Replay handler registry is invalid.`n`n" err.Message, "Iconx", 2)
}

if (stratPath = "")
    SLE_Refuse("no_arguments", "No replay .strat was supplied.", "No replay .strat was supplied.", "Iconx")

if !FileExist(stratPath)
    SLE_Refuse("strat_not_found", "The replay strategy file was not found.", "Replay strategy was not found:`n" stratPath, "Iconx")

try replay := SLE_ParseReplay(stratPath)
catch as err {
    SLE_Refuse("parse_failed", "Could not read the replay strategy: " err.Message,
        "Could not read the replay strategy.`n`n" err.Message, "Iconx")
}

if (replay.steps.Length = 0)
    SLE_Refuse("no_spawn_steps", "The replay strategy has no SpawnTower steps.",
        "The replay strategy has no SpawnTower steps.", "Icon!")
for index, step in replay.steps {
    if (step.slot < 1 || step.slot > 5)
        SLE_Refuse("invalid_slot", "SpawnTower step " index " uses invalid slot " step.slot ".",
            "SpawnTower step " index " uses invalid slot " step.slot ".", "Iconx")
}

; The camera contract of the macro in use: the fingerprint of the functions that decide the camera (lib\MacroCamera.ahk).
; A refusal names the function that changed ("Changed: AlignCamera, sY. ...").
contract := CameraLibraryContract(SLE_FindMacroRoot())
if !contract.ok {
    SLE_Refuse("contract_unverified",
        "The installed Ultimate Macro camera/coordinate contract could not be verified: " contract.reason,
        "Strategy Lab refused to run an exact calibration replay because the installed Ultimate Macro camera/coordinate contract could not be verified.`n`n"
        . "Reason: " contract.reason "`n"
        . (contract.version != "" ? "Detected macro: " contract.version "`n" : "")
        . (contract.mainPath != "" ? "Main file: " contract.mainPath "`n`n" : "`n")
        . "This guard is intentional: a future macro camera change would make the measurement meaningless.",
        "Iconx")
}

specials := contract.specialMaps.Length ? contract.specialMaps : 0
policy := MacroCameraMapPolicy(replay.mapName, specials)
if policy.blocked
    SLE_Refuse("map_blocked", policy.reason, "Strategy Lab will not replay this map.`n`n" policy.reason, "Icon!")
; the movement that counts on this map (Simplicity never applies the one of the strategy: its walk is the macro's own)
replay.move := MacroCameraEffectiveMove(replay.mapName, replay.move, specials)
if (replay.move.enabled && replay.move.duration > ReplayInput.MaxHoldMs)
    SLE_Refuse("move_too_long", "The initial movement (" replay.move.moveKey ") is longer than the limit of " ReplayInput.MaxHoldMs " ms; nothing was sent.",
        "The initial movement of this strategy (" replay.move.moveKey ") is longer than " ReplayInput.MaxHoldMs " ms.", "Iconx")

; Last line of defense for the tests: every guard above passed, so the next steps would look for Roblox and send
; input. In no-dialogs mode that never happens.
if SLE_NoDialogs
    SLE_Refuse("no_dialogs_mode", "Test mode (--no-dialogs): stopped before touching Roblox.")

runtime := SLE_ReadMacroRuntimeSettings()
SetDefaultMouseSpeed(runtime.mouseSpeed)
SetMouseDelay(runtime.mouseDelay)
SetKeyDelay(runtime.keyDelay)

hwnd := SLE_GetRobloxHwnd()
if !hwnd
    SLE_Refuse("no_roblox", "Roblox was not found. Enter Sandbox first, then launch Replay again.",
        "Roblox was not found.`nEnter Sandbox first, then launch Replay again.", "Icon!")

try WinGetClientPos(&clientScreenX, &clientScreenY, &clientW, &clientH, "ahk_id " hwnd)
catch {
    SLE_Refuse("invalid_client_rect", "Could not read the Roblox client rectangle.",
        "Could not read the Roblox client rectangle.", "Iconx")
}
if (clientW < 100 || clientH < 100)
    SLE_Refuse("invalid_client_rect", "The Roblox client rectangle is not usable.",
        "The Roblox client rectangle is not usable.", "Iconx")

loadout := replay.requiredTowers.Length ? SLE_Join(replay.requiredTowers, " → ") : "(not declared)"
sizeNote := ""
referenceClient := MacroCameraReferenceClient(replay.width, replay.height)
if (!referenceClient.free && (referenceClient.width != clientW || referenceClient.height != clientH)) {
    sizeNote := "`n`nStrategy client size " referenceClient.width "×" referenceClient.height " differs from the current client " clientW "×" clientH ". SpawnTower, PursuitPatrol, EnforcerReposition and UseAbility are scaled with Ultimate Macro's sX/sY contract."
}

; What the camera will do, decided with the session shared with the editor, before anything is sent.
sessionPath := CameraLibrarySessionPath()
plan := CameraLibraryPlan(contract.profile, replay.mapName, replay.move, sessionPath, hwnd, clientW, clientH, specials)
if (plan.action = "refuse_respawn")
    SLE_Refuse("respawn_needed", plan.reason, "Respawn your character first.`n`n" plan.reason, "Icon!")
if (plan.action = "blocked") {
    ; A map without a camera handler, or a client, movement or CoordMode the sequence would refuse: nothing is asked or sent.
    planProblem := plan.policy.blocked ? 0 : MacroCameraInputProblem(replay.move, clientW, clientH)
    planCode := IsObject(planProblem) ? (planProblem.reason = "move_refused" ? "camera_failed" : planProblem.reason) : "map_blocked"
    SLE_Refuse(planCode, plan.reason, plan.reason, "Icon!")
}rawNames := []
for command in replay.commands {
    if (command.type = "action")
        rawNames.Push(command.command)
}
rawWarning := CameraLibraryRawWarning(rawNames, replay.width, replay.height, clientW, clientH)

; The host tells a runner that waits for this answer apart from one that never started, and gives up on it after a while.
ReplayRun.SetState("confirming")
answer := MsgBox(
    "SANDBOX STRATEGY REPLAY`n`n"
    . "Stay inside an already-open Sandbox match. This runner will NOT choose a map or mode.`n`n"
    . "Verified Ultimate Macro: " contract.version "`n"
    . "Coordinate space: Roblox CLIENT`n"
    . CameraLibraryPlanText(plan, replay.move) "`n`n"
    . "Loadout order:`n" loadout "`n`n"
    . "Placements: " replay.steps.Length "`n"
    . "Requested upgrades: " replay.requestedUpgrades "`n"
    . "Metadata-backed actions: " replay.actionCount "/" replay.actionTotal " supported`n"
    . (replay.ignored.Length ? "Lines this replay will NOT run (not replayed in Sandbox or ignored by the macro): " replay.ignored.Length "`n" : "")
    . (replay.warnings.Length ? "Lines where the macro reads something other than what is written (see the replay log): " replay.warnings.Length "`n" : "")
    . "Current client: " clientW "×" clientH "`n`n"
    . "It will then:`n"
    . "1) execute supported [Steps] (placements of slots 1-5, upgrades, Sleep, Click, Send and the supported actions) in their original order,`n"
    . "2) place towers, buy every requested UpgradeTower level/path, and confirm each input,`n"
    . "3) dispatch metadata-backed spatial/deployment actions through verified handlers,`n"
    . "4) report every skipped or failed command explicitly (the run ends PARTIAL if any line was skipped).`n`n"
    . "IMPORTANT: sell/clear the manual sample towers before continuing, otherwise the same positions are occupied."
    . sizeNote
    . (rawWarning != "" ? "`n`n" rawWarning : "")
    . "`n`n" CameraLibraryQuestion(plan, replay.move),
    "Strategy Lab Sandbox Replay", "YesNo Icon!")
if (answer != "Yes") {
    SLE_FinishReplay("cancelled", "user_declined", "The confirmation was declined; nothing was sent to Roblox.")
    ExitApp()
}
; Yes answers the question of the plan: when it asked whether the character just appeared, it is the confirmation.
freshConfirmed := (plan.action = "run_full" && plan.confirmFresh)
; ... or the one of a matching session: the user said the camera is exactly as the Lab left it.
reuseConfirmed := (plan.action = "reuse" && plan.confirmReuse)

logPath := ReplayRun.LogPathFor(stratPath, args.run)
if (args.run = "") {
    ; Manual launch: the classic shared status file, started from scratch as before.
    try FileDelete(statusPath)
} else {
    ; The host created this run's file (State=launching). Keep it; only drop leftovers of a reused name.
    try IniDelete(statusPath, "Steps")
    try IniDelete(statusPath, "Actions")
}
ReplayRun.SetState("running")
IniWrite(replay.steps.Length, statusPath, "Replay", "Total")
IniWrite(replay.actionTotal, statusPath, "Replay", "ActionTotal")
try FileDelete(logPath)
SLE_ReplayLogPath := logPath
ShowDebugConsole()
SLE_Log(logPath, "START strat=" stratPath)
SLE_Log(logPath, "macroVersion=" contract.version " main=" contract.mainPath)
SLE_Log(logPath, "coordMode=Client source=" replay.width "x" replay.height " client=" clientW "x" clientH)
SLE_Log(logPath, "camera plan=" plan.action " move=" replay.move.moveKey " fresh=" (freshConfirmed ? "1" : "0") " reuse=" (reuseConfirmed ? "1" : "0") " reason=" plan.reason)
SLE_Log(logPath, "map=" (replay.mapName != "" ? replay.mapName : "(not declared)") " cameraZoomInSteps=" policy.zoomInSteps)
SLE_Log(logPath, "clientScreenOrigin=" clientScreenX "," clientScreenY " (capture metadata only; never added to .strat X/Y)"
)
SLE_Log(logPath, "settings UseNumbers=" runtime.useNumbers " UseHotkeyForUpgrade=" runtime.useHotkeyForUpgrade
    " CancelPlacement=" runtime.cancelKey " UpgradeTower=" runtime.upgradeKey " UpgradeBottom=" runtime.upgradeBottomKey
    " Repo=" runtime.repoKey " EnforcerVan=" runtime.enforcerVanKey " PotatoMode=" runtime.potatoMode
    " MouseSpeed=" runtime.mouseSpeed " MouseDelay=" runtime.mouseDelay " KeyDelay=" runtime.keyDelay)
SLE_Log(logPath, "loadout=" loadout)
for diagnostic in runtime.settingsDiagnostics
    SLE_Log(logPath, "SETTINGS_DIAGNOSTIC " diagnostic)
for command in replay.commands {
    if (command.type = "action" || command.type = "input")
        SLE_WriteActionStatus(statusPath, command, "pending")
}
ReplayRun.WriteSkipped(statusPath, replay.ignored)
for item in replay.ignored {
    if item.HasOwnProp("actionIndex")
        SLE_WriteActionStatus(statusPath, item, "skipped", item.reason)
    SLE_Log(logPath, "SKIPPED line=" item.lineNo " class=" item.class " command=" item.text " reason=" item.reason)
}
for item in replay.warnings
    SLE_Log(logPath, "WARNING line=" item.lineNo " code=" item.warning " command=" item.command " :: " item.message)


try {
    placedSteps := []
    failedSteps := []
    commandFailures := []
    towers := Map()
    upgradesDone := 0
    actionsDone := 0
    SLE_ActiveAction := 0
    ; Roblox closing is noticed at any point (a wait loop that swallows errors would otherwise keep going): the run ends
    ; as failed / roblox_closed.
    GameInput.Watch(SLE_RobloxGone)
    ; The macro's own camera sequence, once per character: a reused session sends nothing.
    ensure := CameraLibraryEnsure(hwnd, contract.profile, replay.mapName, replay.move, sessionPath
        , { freshConfirmed: freshConfirmed, reuseConfirmed: reuseConfirmed, autoCloseChat: MacroCameraAutoCloseChat(A_AppData "\Ultimate_Macro\Options\Settings.tds"), specialMaps: specials
            , macroRoot: contract.root, checkTheMap: MacroCameraCheckTheMap(A_AppData "\Ultimate_Macro\Options\Settings.tds") })
    SLE_Log(logPath, "CAMERA action=" ensure.action " reason=" ensure.reason)
    if (ensure.action = "error") {
        if (ensure.code = "roblox_not_active" || ensure.code = "roblox_closed")
            throw GameFocusError(ensure.code, ensure.reason)
        cameraCode := (ensure.code = "unknown_profile") ? "contract_unverified" : (ensure.code = "move_refused" ? "camera_failed" : ensure.code)
        ; "refused" says that nothing was sent. The camera sequence is the first input of the run and starts by moving the
        ; mouse: once there is a pointer, the run failed half way.
        if IsObject(GameInput.Pointer)
            throw MacroCameraError(cameraCode, ensure.reason)
        SLE_Refuse(cameraCode, ensure.reason, ensure.reason, "Iconx")
    }
    if (ensure.action = "refuse_respawn")
        SLE_Refuse("respawn_needed", ensure.reason, ensure.reason, "Icon!")
    if (ensure.action = "blocked")
        SLE_Refuse("map_blocked", ensure.reason, ensure.reason, "Icon!")
    if (ensure.action = "confirm_fresh" || ensure.action = "confirm_reuse")
        SLE_Refuse("camera_failed", "The camera session changed while the confirmation was open: " ensure.reason " Launch the replay again.", ensure.reason, "Icon!")
    ; a reused camera sent nothing, so the chat of the game may still be open over the places that the replay clicks; after a full
    ; alignment it is closed already and this only reads the pixel. A chat that cannot be closed leaves the replay as it was.
    MacroCameraKeepChatClosed(hwnd, MacroCameraAutoCloseChat(A_AppData "\Ultimate_Macro\Options\Settings.tds"))
    Sleep(300)

    for commandIndex, command in replay.commands {
        if (command.type = "spawn") {
            stepIndex := command.placementIndex
            placement := SLE_PlaceReplayTower(contract.root, hwnd, command, replay, runtime, logPath, stepIndex)
            IniWrite(command.id, statusPath, "Steps", "ID" stepIndex)
            if placement.ok {
                placedSteps.Push({ index: stepIndex, slot: command.slot, id: command.id, x: placement.x, y: placement.y })
                towers[command.id] := { id: command.id, slot: command.slot, x: placement.x, y: placement.y, level: 0,
                    path: 0, pathLevel: 0, placementIndex: stepIndex }
                IniWrite("placed", statusPath, "Steps", "Status" stepIndex)
                SLE_Log(logPath, "PLACED command=" commandIndex " step=" stepIndex " slot=" command.slot " id=" command.id
                    " source=" command.x "," command.y " actual=" placement.x "," placement.y " attempts=" placement.attempts
                    " offset=" (placement.offset ? "1" : "0"))
                ; Placement confirmation is stronger evidence than a projected
                ; ground re-click. Preserve the known selected tower for the
                ; next command instead of immediately throwing that state away.
                SLE_MarkReplayTowerSelected(command.id, "placement_confirmed")
            } else {
                failedSteps.Push({ index: stepIndex, slot: command.slot, id: command.id, x: placement.x, y: placement.y })
                IniWrite("failed", statusPath, "Steps", "Status" stepIndex)
                commandFailures.Push({ lineNo: command.lineNo, text: command.raw, reason: placement.reason })
                SLE_Log(logPath, "FAILED command=" commandIndex " step=" stepIndex " slot=" command.slot " id=" command.id
                    " source=" command.x "," command.y " scaled=" placement.x "," placement.y " attempts=" placement.attempts
                    " reason=" placement.reason)
            }
            continue
        }

        if (command.type = "upgrade") {
            levelBefore := towers.Has(command.id) ? towers[command.id].level : 0
            result := SLE_ExecuteUpgradeCommand(contract.root, hwnd, command, towers, replay, runtime, logPath, statusPath)
            upgradesDone += result.done
            if result.ok {
                ; The replay buys by the metadata; the macro would buy by this line's pathLevel. Do not report it as
                ; faithful, but only for the levels this line really bought, and only when the line did not already fail.
                conflict := towers.Has(command.id) ? SLE_PathLevelConflict(command, towers[command.id], replay, levelBefore, levelBefore + result.done) : ""
                if (conflict != "") {
                    SLE_Log(logPath, "PATH_LEVEL_MISMATCH line=" command.lineNo " id=" command.id " " conflict
                        " (the macro would buy a different branch than this replay)")
                    commandFailures.Push({ lineNo: command.lineNo, text: command.raw, reason: conflict })
                }
            } else {
                commandFailures.Push({ lineNo: command.lineNo, text: command.raw, reason: result.reason })
            }
            continue
        }

        if (command.type = "sleep") {
            SLE_Log(logPath, "SLEEP line=" command.lineNo " ms=" command.ms)
            Sleep(command.ms)
            continue
        }

        if (command.type = "action" || command.type = "input") {
            SLE_WriteActionStatus(statusPath, command, "running")
            SLE_ActiveAction := command
            SLE_Log(logPath, "ACTION_RUNNING line=" command.lineNo " command=" command.command " handler=" command.handler)
            result := (command.type = "input")
                ? SLE_ExecuteInputCommand(contract.root, hwnd, command, towers, replay, runtime, logPath)
                : SLE_ExecuteMetadataAction(contract.root, hwnd, command, towers, replay, runtime, logPath)
            if result.ok
                actionsDone++
            else
                commandFailures.Push({ lineNo: command.lineNo, text: command.raw, reason: result.reason })
            SLE_WriteActionStatus(statusPath, command, result.ok ? "success" : "failed", result.reason)
            SLE_ActiveAction := 0
            SLE_Log(logPath, "ACTION_" (result.ok ? "SUCCESS" : "FAILED") " line=" command.lineNo " command=" command.command
                " reason=" result.reason)
            continue
        }
    }

    failedText := ""
    for item in failedSteps
        failedText .= "`n• Step " item.index ": slot " item.slot " - " item.id
    if (failedText = "")
        failedText := "`nNone - all placements were confirmed."
    failureText := ""
    for item in commandFailures
        failureText .= "`n• Line " item.lineNo ": " item.text " (" item.reason ")"
    if (failureText = "")
        failureText := "`nNone - every supported command completed."
    skippedText := ""
    for item in replay.ignored
        skippedText .= "`n• Line " item.lineNo ": " item.text " (" (item.class = "macro_only" ? "not replayed in Sandbox" : "ignored by the macro") ")"
    if (skippedText = "")
        skippedText := "`nNone."
    decision := ReplayRun.DecideFinal(commandFailures.Length, replay.ignored)
    finalState := decision.state
    SLE_FinishReplay(decision.state, decision.reason, decision.message)

    MsgBox(
        "Sandbox strategy replay " StrUpper(finalState) ".`n`n"
        . "Placed: " placedSteps.Length "/" replay.steps.Length "`n"
        . "Upgrade inputs confirmed: " upgradesDone "/" replay.requestedUpgrades "`n"
        . "Metadata-backed actions completed: " actionsDone "/" replay.actionCount "`n"
        . "Towers not confirmed:" failedText "`n`n"
        . "Failed supported commands:" failureText "`n`n"
        . "Skipped lines:" skippedText "`n`n"
        . "The full replay log is here:`n" logPath,
        "Strategy Lab Sandbox Replay", "Iconi")
} catch as err {
    ; A GameFocusError (Roblox closed / lost focus) ends the whole run; it is never a single-step failure.
    ; GameFocusError carries its own reason; a window command on a Roblox that is gone (TargetError) is roblox_closed.
    reason := ReplayRun.FailureReason(err)
    GameReleaseAll()
    ; Interrupted mid-action: do not leave it as "running" (SLE_CloseActiveAction, run by Finish). Steps that never
    ; started stay "pending".
    SLE_FinishReplay("failed", reason, err.Message)
    SLE_Log(logPath, "ERROR reason=" reason " " err.Message)
    if !SLE_NoDialogs
        MsgBox("Sandbox replay stopped.`n`n" err.Message "`n`nLog:`n" logPath, "Strategy Lab Sandbox Replay", "Iconx")
} finally {
    GameInput.StopWatch()
    GameReleaseAll()
}

ExitApp()

; The one place that closes a run: the first terminal state wins (ReplayRun.Finish is idempotent).
SLE_FinishReplay(state, reason := "", message := "") {
    return ReplayRun.Finish(state, reason, message)
}

; Early exit: write "refused" first, then (only if dialogs are allowed) tell the user, then leave.
SLE_Refuse(reason, message, dialogText := "", icon := "Iconx", exitCode := 0) {
    SLE_FinishReplay("refused", reason, message)
    if (dialogText != "" && !SLE_NoDialogs)
        MsgBox(dialogText, "Strategy Lab Sandbox Replay", icon)
    ExitApp(exitCode)
}

; Closes the action that was in progress when the run ended (Esc, F2, error, Roblox closed, any exit): "failed" with the
; reason, never left as "running". Called by ReplayRun.Finish before the terminal state is written.
SLE_CloseActiveAction(state, reason) {
    global SLE_ActiveAction
    action := SLE_ActiveAction
    if !IsObject(action)
        return
    SLE_ActiveAction := 0
    SLE_WriteActionStatus(ReplayRun.StatusPath, action, "failed", reason != "" ? reason : state)
}

; GameInput.Watch: Roblox has been gone for a moment. Ends the run where it stands.
SLE_RobloxGone() {
    ; The run is already over (the summary window is up): a Roblox that closes now changes nothing.
    if ReplayRun.Finished {
        GameInput.StopWatch()
        return
    }
    GameReleaseAll()
    SLE_FinishReplay("failed", "roblox_closed", "The Roblox window was closed while the replay was running.")
    SLE_Log(SLE_ReplayLogPath, "ERROR reason=roblox_closed The Roblox window was closed while the replay was running.")
    if !SLE_NoDialogs
        MsgBox("Sandbox replay stopped: the Roblox window was closed.", "Strategy Lab Sandbox Replay", "Iconx")
    ExitApp()
}

SLE_CancelReplay(message) {
    SLE_FinishReplay("cancelled", "user_escape", message)
    ExitApp()
}

SLE_GameInputLog(text) {
    global SLE_ReplayLogPath
    if (SLE_ReplayLogPath != "")
        SLE_Log(SLE_ReplayLogPath, text)
}

SLE_ParseRunnerArgs() {
    opts := { strat: "", run: "", statusFile: "", macroRoot: "", noDialogs: false, selfTest: false }
    index := 1
    while (index <= A_Args.Length) {
        arg := A_Args[index]
        if (arg = "--self-test") {
            opts.selfTest := true
        } else if (arg = "--no-dialogs") {
            opts.noDialogs := true
        } else if ((arg = "--run" || arg = "--status-file" || arg = "--macro-root") && index < A_Args.Length) {
            index += 1
            if (arg = "--run")
                opts.run := ReplayRun.SanitizeId(A_Args[index])
            else if (arg = "--status-file")
                opts.statusFile := A_Args[index]
            else
                opts.macroRoot := A_Args[index]
        } else if (opts.strat = "" && SubStr(arg, 1, 2) != "--") {
            opts.strat := arg
        }
        index += 1
    }
    return opts
}

SLE_ParseReplay(path) {
    required := []
    steps := []
    commands := []
    ignored := []
    warnings := []
    section := ""
    mapName := ""
    requestedUpgrades := 0
    actionCount := 0
    actionTotal := 0
    lineNo := 0

    loop read, path {
        lineNo++
        line := Trim(A_LoopReadLine)
        if (line = "" || SubStr(line, 1, 1) = ";")
            continue

        if RegExMatch(line, "^\[(.+)\]$", &sectionMatch) {
            section := StrLower(Trim(sectionMatch[1]))
            continue
        }

        if (section = "settings" && RegExMatch(line, "i)^requiredTowers\s*=\s*(.*)$", &m)) {
            for tower in StrSplit(m[1], ",") {
                name := Trim(tower)
                if (name != "")
                    required.Push(name)
            }
            continue
        }

        if (section = "settings" && RegExMatch(line, "i)^map\s*=\s*(.*)$", &mMap)) {
            mapName := Trim(mMap[1])
            continue
        }

    }

    ; The steps come from the macro's own table (lib\CommandCompat.ahk): which lines are steps, the text the macro really
    ; executes (`step`: a commented UpgradeTower still runs) and what each command accepts. A warning is never silent:
    ; it is kept in replay.warnings (the runner logs it) and the line is run, or listed as skipped, as the macro does.
    for verdict in CommandCompatClassifyFile(path) {
        if (verdict.class = "blank" || verdict.class = "comment" || verdict.class = "decoration")
            continue
        lineNo := verdict.lineNo
        line := verdict.step != "" ? verdict.step : verdict.text
        if (verdict.warning != "") {
            warnings.Push({ lineNo: lineNo, text: verdict.text, warning: verdict.warning, command: verdict.command,
                message: CommandCompatWarningText(verdict.warning, verdict.command) })
        }
        if (verdict.class = "ignored_by_macro") {
            ignored.Push({ lineNo: lineNo, text: line, class: "ignored_by_macro", reason: verdict.reason,
                command: verdict.command })
            continue
        }
        if (verdict.class = "macro_only") {
            item := { lineNo: lineNo, text: line, class: "macro_only", reason: verdict.reason, command: verdict.command }
            if IsObject(StrategyMetadataFindAction(SLE_MetadataRegistry(), verdict.command)) {
                actionTotal++
                item.actionIndex := actionTotal
            }
            ignored.Push(item)
            continue
        }

        if (verdict.command = "SpawnTower" && IsObject(spawn := CommandCompatSpawn(line))) {
            command := {
                type: "spawn",
                lineNo: lineNo,
                raw: line,
                x: spawn.x,
                y: spawn.y,
                slot: spawn.slot,
                id: SLE_UnquoteReplayId(spawn.id),
                placementIndex: steps.Length + 1
            }
            steps.Push(command)
            commands.Push(command)
            continue
        }

        if (verdict.command = "UpgradeTower" && IsObject(upgrade := CommandCompatUpgrade(line))) {
            amount := Max(1, Min(20, upgrade.amount))
            ; the replay keeps its own default for an absent path level (0 = no target level); pathLevelGiven tells them apart
            commands.Push({ type: "upgrade", lineNo: lineNo, raw: line, id: SLE_UnquoteReplayId(upgrade.id), amount: amount,
                path: upgrade.path, pathLevel: upgrade.pathLevelGiven ? upgrade.pathLevel : 0, pathLevelGiven: upgrade.pathLevelGiven })
            requestedUpgrades += amount
            continue
        }

        if (verdict.command = "Sleep" && IsObject(sleepStep := CommandCompatSleep(line))) {
            commands.Push({ type: "sleep", lineNo: lineNo, raw: line, ms: Max(0, sleepStep.ms) })
            continue
        }

        row := CommandCompatFindRow(verdict.command)
        replayKind := IsObject(row) ? row.replayKind : ""
        if (replayKind = "input") {
            inputCommand := SLE_ParseInputCommand(line, lineNo, verdict.command)
            if IsObject(inputCommand) {
                actionTotal++
                inputCommand.actionIndex := actionTotal
                actionCount++
                commands.Push(inputCommand)
                continue
            }
        }

        registeredAction := (replayKind = "metadata") ? SLE_ParseRegisteredAction(line, lineNo) : 0
        if IsObject(registeredAction) {
            actionTotal++
            registeredAction.actionIndex := actionTotal
            if registeredAction.supported {
                commands.Push(registeredAction)
                actionCount++
            } else {
                ignored.Push({ lineNo: lineNo, text: line, class: "macro_only", reason: registeredAction.reason,
                    actionIndex: actionTotal, command: registeredAction.command })
            }
            continue
        }

        ; The macro runs it, but the replay could not read its arguments the way its own parser needs.
        ignored.Push({ lineNo: lineNo, text: line, class: "macro_only", reason: "replay_could_not_read_arguments",
            command: verdict.command })
    }
    ; The macro's own reading: a missing width or height is 1920 x 1090; the initial movement is the one of LoadStrategyFile.
    ; Read with the same IniRead as the macro (hex included), not with a pattern of our own.
    size := MacroCameraNormalizeSize(IniRead(path, "DO NOT EDIT", "width", ""), IniRead(path, "DO NOT EDIT", "height", ""))
    ; the text the macro's IniRead sees (BOM included): a BOM in front of [Settings] hides the movement from the macro too
    move := MacroCameraMoveFromText(MacroCameraReadStratText(path))
    return { requiredTowers: required, steps: steps, commands: commands, ignored: ignored, width: size.width, height: size.height,
        move: move, mapName: mapName, requestedUpgrades: requestedUpgrades, actionCount: actionCount, actionTotal: actionTotal, warnings: warnings }
}

SLE_ParseRegisteredAction(line, lineNo) {
    if !RegExMatch(line, "i)^([A-Za-z_][A-Za-z0-9_]*)\s*\((.*)\)$", &match)
        return 0

    metadata := StrategyMetadataFindAction(SLE_MetadataRegistry(), match[1])
    if !IsObject(metadata) || metadata.command = "SpawnTower"
        return 0

    if (metadata.replaySupport != "supported") {
        return {
            supported: false,
            command: metadata.command,
            reason: metadata.unsupportedReason != "" ? metadata.unsupportedReason : "metadata_marks_action_unsupported"
        }
    }

    ; With a single number UseAbility(Name, n) means a wait, so the argument positions below do not apply to it.
    if (metadata.command = "UseAbility") {
        ability := ReplayAbilityParse(line)
        if !IsObject(ability)
            return { supported: false, command: metadata.command, reason: "replay_could_not_read_arguments" }
        return {
            supported: true,
            type: "action",
            command: metadata.command,
            handler: metadata.replayHandler,
            metadata: metadata,
            ability: ability,
            lineNo: lineNo,
            raw: line,
            sourceId: "",
            targetId: "",
            x: ability.x,
            y: ability.y,
            waitMs: ability.waitMs
        }
    }

    args := SLE_SplitReplayArguments(match[2])
    requiredPosition := Max(metadata.xArg, metadata.yArg, metadata.actorArg, metadata.targetArg)
    if (args.Length < requiredPosition) {
        return { supported: false, command: metadata.command, reason: "missing_required_arguments" }
    }

    x := 0
    y := 0
    if (metadata.xArg > 0 || metadata.yArg > 0) {
        xText := metadata.xArg > 0 ? Trim(args[metadata.xArg]) : "0"
        yText := metadata.yArg > 0 ? Trim(args[metadata.yArg]) : "0"
        if !IsNumber(xText) || !IsNumber(yText)
            return { supported: false, command: metadata.command, reason: "invalid_spatial_coordinates" }
        x := Round(Number(xText))
        y := Round(Number(yText))
    }

    waitMs := 0
    if (metadata.waitArg > 0 && metadata.waitArg <= args.Length && Trim(args[metadata.waitArg]) != "") {
        if !IsNumber(Trim(args[metadata.waitArg]))
            return { supported: false, command: metadata.command, reason: "invalid_wait_argument" }
        waitMs := Max(0, Round(Number(Trim(args[metadata.waitArg]))))
    }

    actorId := metadata.actorArg > 0 ? SLE_UnquoteReplayId(args[metadata.actorArg]) : ""
    targetId := metadata.targetArg > 0 ? SLE_UnquoteReplayId(args[metadata.targetArg]) : ""
    return {
        supported: true,
        type: "action",
        command: metadata.command,
        handler: metadata.replayHandler,
        metadata: metadata,
        lineNo: lineNo,
        raw: line,
        sourceId: actorId,
        targetId: targetId,
        x: x,
        y: y,
        waitMs: waitMs
    }
}

SLE_SplitReplayArguments(body) {
    ; Current strategy identifiers and numeric action arguments do not contain
    ; commas. Rejecting an ambiguous future syntax is safer than guessing.
    args := []
    if (Trim(body) = "")
        return args
    for value in StrSplit(body, ",")
        args.Push(Trim(value))
    return args
}

SLE_MetadataRegistry() {
    static registry := StrategyMetadataLoad(A_ScriptDir "\..\data\strategy_metadata.ini")
    return registry
}

SLE_UnquoteReplayId(value) {
    rawId := Trim(String(value))
    if (StrLen(rawId) >= 2) {
        firstChar := SubStr(rawId, 1, 1)
        lastChar := SubStr(rawId, -1)
        if ((firstChar = Chr(34) && lastChar = Chr(34)) || (firstChar = Chr(39) && lastChar = Chr(39)))
            rawId := SubStr(rawId, 2, StrLen(rawId) - 2)
    }
    return Trim(rawId)
}

; A tower that the game rejects is tried at the points next to it, as the macro does. The camera stays as it is: turning it
; would accept a placement that fails in the match, and move every later step.
SLE_PlaceReplayTower(root, hwnd, step, replay, runtime, logPath, stepIndex) {
    point := SLE_ReplayPoint(step, "SpawnTower", replay, hwnd)
    baseX := point.x
    baseY := point.y
    targets := SLE_BuildPlacementTargets(baseX, baseY, hwnd)
    targetIndex := 1
    placeAttempts := 0
    samePositionAttempts := 0
    maxPlacementAttempts := 9
    maxSameSpotRetries := 8

    loop {
        if (targetIndex > targets.Length || placeAttempts >= maxPlacementAttempts)
            return { ok: false, x: baseX, y: baseY, attempts: placeAttempts, reason: "retry_exhausted", offset: false }

        current := targets[targetIndex]
        currentX := current[1]
        currentY := current[2]

        WinActivate("ahk_id " hwnd)
        if !WinWaitActive("ahk_id " hwnd, , 2.0)
            throw GameFocusError("roblox_not_active", "Roblox lost focus before placement " stepIndex "; no input was sent.")

        ; Prefer a semantic UI transition over a blind click-out. Selecting a
        ; hotbar slot normally dismisses an existing tower panel by itself. Only
        ; fall back to an explicit close if the old panel actually remains.
        panelWasOpen := SLE_TowerPanelVisible(root, hwnd)
        if runtime.useNumbers {
            GameSend("{" step.slot "}")
        } else {
            slotPoint := SLE_DefaultSlotPoint(step.slot, hwnd)
            GameClick(slotPoint[1], slotPoint[2])
        }
        SLE_MarkReplayPlacement("hotbar_slot=" step.slot)
        Sleep(runtime.potatoMode = 1 ? 140 : 70)

        if (panelWasOpen && SLE_TowerPanelVisible(root, hwnd)) {
            SLE_Log(logPath, "PLACEMENT_PANEL_FALLBACK step=" stepIndex " slot=" step.slot
                . " reason=hotbar_did_not_dismiss_tower_panel")
            ; Do not let the fallback click-out accidentally place a tower if
            ; the hotbar key partially entered placement while leaving the old
            ; panel visible. Cancel first, neutralize, then select the slot again.
            GameSendEvent("{" runtime.cancelKey "}")
            Sleep(40)
            if !SLE_CloseTowerPanelIfOpen(root, hwnd, "placement_hotbar_fallback")
                return { ok: false, x: currentX, y: currentY, attempts: placeAttempts, reason: "tower_panel_stuck", offset: false }
            if runtime.useNumbers {
                GameSend("{" step.slot "}")
            } else {
                slotPoint := SLE_DefaultSlotPoint(step.slot, hwnd)
                GameClick(slotPoint[1], slotPoint[2])
            }
            SLE_MarkReplayPlacement("hotbar_retry_after_panel_close")
            Sleep(runtime.potatoMode = 1 ? 140 : 70)
        }
        GameMove(currentX, currentY, runtime.mouseSpeed)
        Sleep(runtime.potatoMode = 1 ? 100 : 40)
        GameMouseClick()
        placeAttempts++
        Sleep(100)
        GameSendEvent("{" runtime.cancelKey "}")

        if SLE_WaitForTowerConfirmation(root, hwnd, 5000) {
            SLE_MarkReplayTowerSelected(step.id, "placement_panel_visible")
            return {
                ok: true,
                x: currentX,
                y: currentY,
                attempts: placeAttempts,
                reason: "confirmed",
                offset: currentX != baseX || currentY != baseY
            }
        }

        if SLE_IsPlacementExplicitlyRejected(root, hwnd) {
            SLE_Log(logPath, "SPACE_REJECTED step=" stepIndex " slot=" step.slot " id=" step.id " x=" currentX " y=" currentY)
            targetIndex++
            samePositionAttempts := 0
            Sleep(350)
            continue
        }

        if (samePositionAttempts < maxSameSpotRetries) {
            samePositionAttempts++
            placeAttempts--
            SLE_Log(logPath, "RETRY_SAME_POSITION step=" stepIndex " slot=" step.slot " id=" step.id " x=" currentX " y=" currentY
                . " retry=" samePositionAttempts)
            Sleep(750)
            continue
        }

        return {
            ok: false,
            x: currentX,
            y: currentY,
            attempts: placeAttempts,
            reason: "unconfirmed",
            offset: currentX != baseX || currentY != baseY
        }
    }
}

; Before anything that turns the camera or may walk the character: with the session still on disk the next replay would offer
; to reuse a camera that is no longer there. false = it could not be removed, so `what` must not be sent.
SLE_DropCameraSession(what) {
    if MacroCameraSessionInvalidate(CameraLibrarySessionPath())
        return true
    GameInput.Note("CAMERA_SESSION_LOCKED " what " was not sent: the camera session file could not be removed.")
    return false
}

; The point of the step and then the offsets of SpawnTower in the macro: up, right, down and left, at 5 px and doubling. They
; are pixels of the client, not scaled. A point outside the client is left out: its click would be refused and end the run.
SLE_BuildPlacementTargets(baseX, baseY, hwnd) {
    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    targets := [[Round(baseX), Round(baseY)]]

    for radius in [5, 10, 20] {
        for offset in [[0, -radius], [radius, 0], [0, radius], [-radius, 0]] {
            x := Round(baseX) + offset[1]
            y := Round(baseY) + offset[2]
            if (x >= 0 && y >= 0 && x < w && y < h)
                targets.Push([x, y])
        }
    }

    return targets
}

SLE_BuildRepositionTargets(baseX, baseY, hwnd) {
    ; Spatial actions should preserve the requested strategy destination and
    ; never mutate camera pitch after a hard rejection. Keep recovery tiny and
    ; deterministic: exact point first, then four +/-5px cardinal candidates.
    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    rx := Max(2, Round(5 * (w / 1920.0)))
    ry := Max(2, Round(5 * (h / 1009.0)))
    return [
        [Round(baseX), Round(baseY)],
        [Round(baseX), Round(baseY - ry)],
        [Round(baseX), Round(baseY + ry)],
        [Round(baseX + rx), Round(baseY)],
        [Round(baseX - rx), Round(baseY)]
    ]
}

; skipPixels: judge by the images only (a UseAbility step that found a red object of the map, see ReplayAbilityPathClear).
SLE_IsPlacementExplicitlyRejected(root, hwnd, skipPixels := false) {
    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    x1 := Round(w * 0.2)
    y1 := Round(h * 0.18)
    x2 := Round(w * 0.7)
    y2 := Round(h * 0.3)

    ; Keep historical templates, plus a 2026-09-18 live capture of the current
    ; TDS font/rendering. A color-geometry fallback below prevents another font
    ; refresh from silently degrading an explicit rejection into a timeout.
    for fileName in ["cannot_place_here.png", "cannot_place_here_v2.png", "cannot_place_here_v3.png"] {
        image := root "\Resources\" fileName
        if !FileExist(image)
            continue
        try {
            if ImageSearch(&fx, &fy, x1, y1, x2, y2, "*Trans000000 *55 " image)
                return true
        }
    }
    return !skipPixels && SLE_RedPlacementBannerVisible(hwnd)
}

SLE_RedPlacementBannerVisible(hwnd) {
    ; Fast fallback for the live `You cannot place here!` banner. The previous
    ; implementation sampled ~10k pixels with PixelGetColor on every rejection
    ; poll, which could stall Replay inside ENTER_DESTINATION_MODE for tens of
    ; seconds. Use native PixelSearch over two separated halves of the message
    ; row instead: both halves must contain the same red family, preserving the
    ; wide-banner guard without an interpreted per-pixel loop.
    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    top := Round(h * 0.24)
    bottom := Round(h * 0.34)
    leftA := Round(w * 0.40)
    rightA := Round(w * 0.50)
    leftB := Round(w * 0.52)
    rightB := Round(w * 0.62)
    targetRed := 0xD30A10
    variation := 70

    try {
        if !PixelSearch(&lx, &ly, leftA, top, rightA, bottom, targetRed, variation)
            return false
        return PixelSearch(&rx, &ry, leftB, top, rightB, bottom, targetRed, variation)
    } catch {
        return false
    }
}

SLE_TowerPanelVisible(root, hwnd) {
    variant2 := root "\Resources\TowerUI\Variant2.png"
    variant1 := root "\Resources\TowerUI\Variant1.png"
    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)

    try {
        if FileExist(variant2) && ImageSearch(&foundX, &foundY, 0, Round(h / 2.5), Round(w * 0.25), Round(h * 0.95),
            "*50 " variant2)
            return true
        if FileExist(variant1) && ImageSearch(&foundX, &foundY, Round(w * 0.16), Round(h * 0.05), Round(w * 0.36),
            Round(h * 0.35), "*50 " variant1)
            return true
    }
    return false
}


SLE_SetReplayUiState(mode, towerId := "", reason := "") {
    global SLE_ReplayUiState
    SLE_ReplayUiState := { mode: mode, towerId: towerId, reason: reason }
}

SLE_MarkReplayTowerSelected(towerId, reason := "") {
    SLE_SetReplayUiState("tower", towerId, reason)
}

SLE_MarkReplayNeutral(reason := "") {
    SLE_SetReplayUiState("neutral", "", reason)
}

SLE_MarkReplayPlacement(reason := "") {
    SLE_SetReplayUiState("placement", "", reason)
}

SLE_MarkReplayAbility(reason := "") {
    SLE_SetReplayUiState("ability", "", reason)
}

SLE_MarkReplayUnknown(reason := "") {
    SLE_SetReplayUiState("unknown", "", reason)
}

SLE_ReplaySelectionMatches(root, hwnd, towerId) {
    global SLE_ReplayUiState
    if (SLE_ReplayUiState.mode != "tower" || SLE_ReplayUiState.towerId != towerId)
        return false
    if !SLE_TowerPanelVisible(root, hwnd) {
        SLE_MarkReplayUnknown("remembered_tower_panel_not_visible")
        return false
    }
    return true
}


SLE_CloseTowerPanelIfOpen(root, hwnd, reason := "explicit_neutralize") {
    global SLE_ReplayUiState
    if !SLE_TowerPanelVisible(root, hwnd) {
        ; "No tower panel" is not the same as neutral: we may already be in
        ; placement/ability mode. Only invalidate a stale remembered tower.
        if (SLE_ReplayUiState.mode = "tower")
            SLE_MarkReplayUnknown(reason ":remembered_panel_already_closed")
        return true
    }

    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    points := [
        [Round(150 * (w / 1920.0)), Round(200 * (h / 1009.0))],
        [Round(w * 0.60), Round(h * 0.18)],
        [Round(w * 0.82), Round(h * 0.22)]
    ]

    for point in points {
        GameMove(point[1], point[2], 0)
        GameClick()
        deadline := A_TickCount + 700
        while (A_TickCount < deadline) {
            if !SLE_TowerPanelVisible(root, hwnd) {
                SLE_MarkReplayNeutral(reason)
                return true
            }
            Sleep(80)
        }
    }
    return false
}

SLE_ReadMacroRuntimeSettings() {
    settingsPath := A_AppData "\Ultimate_Macro\Options\Settings.tds"
    diagnostics := []
    useNumbers := true
    useHotkeyForUpgrade := true
    cancelKey := "Q"
    potatoMode := 0
    mouseSpeed := 2
    mouseDelay := 10
    keyDelay := 20
    upgradeDelay := 200
    upgradeKey := "E"
    upgradeBottomKey := "Z"
    repoKey := "L"
    enforcerVanKey := "N"
    hologramKey := "K"
    pursuitPatrolKey := "U"

    if FileExist(settingsPath) {
        SLE_AuditSettingsFile(settingsPath, diagnostics)
        try useNumbers := (String(IniRead(settingsPath, "Options", "UseNumbers", "1")) != "0")
        catch as err
            diagnostics.Push("Options.UseNumbers invalid; default retained: " err.Message)
        try useHotkeyForUpgrade := (String(IniRead(settingsPath, "Options", "UseHotkeyForUpgrade", "1")) != "0")
        catch as err
            diagnostics.Push("Options.UseHotkeyForUpgrade invalid; default retained: " err.Message)
        try cancelKey := Trim(String(IniRead(settingsPath, "Hotkeys", "CancelPlacement", "Q")))
        catch as err
            diagnostics.Push("Hotkeys.CancelPlacement invalid; default retained: " err.Message)
        try potatoMode := Integer(IniRead(settingsPath, "Options", "PotatoMode", "0"))
        catch as err
            diagnostics.Push("Options.PotatoMode invalid; default retained: " err.Message)
        try mouseSpeed := Integer(IniRead(settingsPath, "Options", "DefaultMouseSpeed", "2"))
        catch as err
            diagnostics.Push("Options.DefaultMouseSpeed invalid; default retained: " err.Message)
        try mouseDelay := Integer(IniRead(settingsPath, "Options", "MouseDelay", "10"))
        catch as err
            diagnostics.Push("Options.MouseDelay invalid; default retained: " err.Message)
        try keyDelay := Integer(IniRead(settingsPath, "Options", "KeyDelay", "20"))
        catch as err
            diagnostics.Push("Options.KeyDelay invalid; default retained: " err.Message)
        try upgradeDelay := Integer(IniRead(settingsPath, "Options", "UpgradeDelay", "200"))
        catch as err
            diagnostics.Push("Options.UpgradeDelay invalid; default retained: " err.Message)
        try upgradeKey := Trim(String(IniRead(settingsPath, "Hotkeys", "UpgradeTower", "E")))
        catch as err
            diagnostics.Push("Hotkeys.UpgradeTower invalid; default retained: " err.Message)
        try upgradeBottomKey := Trim(String(IniRead(settingsPath, "Hotkeys", "UpgradeBottom", "Z")))
        catch as err
            diagnostics.Push("Hotkeys.UpgradeBottom invalid; default retained: " err.Message)
        try repoKey := Trim(String(IniRead(settingsPath, "Hotkeys", "Repo", "L")))
        catch as err
            diagnostics.Push("Hotkeys.Repo invalid; default retained: " err.Message)
        try enforcerVanKey := Trim(String(IniRead(settingsPath, "Hotkeys", "EnforcerVan", "N")))
        catch as err
            diagnostics.Push("Hotkeys.EnforcerVan invalid; default retained: " err.Message)
        try hologramKey := Trim(String(IniRead(settingsPath, "Hotkeys", "Hologram", "K")))
        catch as err
            diagnostics.Push("Hotkeys.Hologram invalid; default retained: " err.Message)
        try pursuitPatrolKey := Trim(String(IniRead(settingsPath, "Hotkeys", "PursuitPatrol", "U")))
        catch as err
            diagnostics.Push("Hotkeys.PursuitPatrol invalid; default retained: " err.Message)
    } else
        diagnostics.Push("Settings.tds is missing; safe defaults are in use. No file was created or reset.")

    if (cancelKey = "")
        cancelKey := "Q"
    mouseSpeed := Max(0, Min(100, mouseSpeed))
    mouseDelay := Max(-1, Min(1000, mouseDelay))
    keyDelay := Max(-1, Min(1000, keyDelay))
    upgradeDelay := Max(25, Min(2000, upgradeDelay))
    if (upgradeKey = "")
        upgradeKey := "E"
    if (upgradeBottomKey = "")
        upgradeBottomKey := "Z"
    if (repoKey = "")
        repoKey := "L"
    if (enforcerVanKey = "")
        enforcerVanKey := "N"
    if (hologramKey = "")
        hologramKey := "K"
    if (pursuitPatrolKey = "")
        pursuitPatrolKey := "U"
    return { useNumbers: useNumbers, useHotkeyForUpgrade: useHotkeyForUpgrade, cancelKey: cancelKey, upgradeKey: upgradeKey,
        potatoMode: potatoMode, mouseSpeed: mouseSpeed, mouseDelay: mouseDelay, keyDelay: keyDelay, upgradeDelay: upgradeDelay,
        upgradeBottomKey: upgradeBottomKey, repoKey: repoKey, enforcerVanKey: enforcerVanKey, hologramKey: hologramKey,
        pursuitPatrolKey: pursuitPatrolKey, settingsPath: settingsPath, settingsDiagnostics: diagnostics }
}

SLE_AuditSettingsFile(path, diagnostics) {
    try {
        size := FileGetSize(path)
        if (size <= 0) {
            diagnostics.Push("Settings.tds is empty; safe defaults are in use. The file was not modified.")
            return
        }
        raw := FileRead(path, "RAW")
        utf16 := raw.Size >= 2 && ((NumGet(raw, 0, "UChar") = 0xFF && NumGet(raw, 1, "UChar") = 0xFE)
            || (NumGet(raw, 0, "UChar") = 0xFE && NumGet(raw, 1, "UChar") = 0xFF))
        if !utf16 {
            loop raw.Size {
                if (NumGet(raw, A_Index - 1, "UChar") = 0) {
                    diagnostics.Push("Settings.tds contains an embedded NUL byte; readable values are used and the file is untouched.")
                    break
                }
            }
        }
        text := FileRead(path, utf16 ? "UTF-16" : "UTF-8-RAW")
        if !RegExMatch(text, "im)^\s*\[(Options|Hotkeys)\]\s*$")
            diagnostics.Push("Settings.tds has no [Options]/[Hotkeys] section marker; defaults may be used. The file is untouched.")
    } catch as err {
        diagnostics.Push("Settings.tds could not be fully audited; safe defaults remain available: " err.Message)
    }
}

SLE_GetRobloxHwnd() {
    if (hwnd := WinExist("Roblox ahk_exe RobloxPlayerBeta.exe"))
        return hwnd
    if (hwnd := WinExist("ahk_exe RobloxPlayerBeta.exe"))
        return hwnd
    if WinExist("Roblox ahk_exe ApplicationFrameHost.exe") {
        try return ControlGetHwnd("ApplicationFrameInputSinkWindow1")
    }
    return 0
}

SLE_FindMacroRoot() {
    ; --macro-root (only honored together with --no-dialogs, i.e. by the tests): exactly that folder or none.
    if (SLE_MacroRootOverride != "") {
        root := RTrim(SLE_MacroRootOverride, "\/")
        return FileExist(root "\Main.ahk") ? root : ""
    }
    saved := ""
    try saved := Trim(IniRead(A_AppData "\Ultimate_Macro\StrategyLabEditor\settings.ini", "Paths", "MacroRoot", ""))
    ; The folder above the editor's (_app) first; then the one the user chose in the editor. No Desktop scan.
    SplitPath(A_ScriptDir, , &appDir)
    return CameraLibraryFindRoot(appDir, saved)
}

; Where the macro puts a point of a step on the current client. Same rules as the macro (lib\MacroCameraCoords.ahk):
; SpawnTower, PursuitPatrol, EnforcerReposition and UseAbility are scaled with sX / sY (the window border comes off for a
; strategy of height 1090); CloneTower and BrawlerReposition use their coordinates as they are (raw); Click has its own base.
; Returns { x, y, mode }.
SLE_ReplayPoint(command, name, replay, hwnd) {
    WinGetClientPos(&clientX, &clientY, &clientW, &clientH, "ahk_id " hwnd)
    WinGetPos(&windowX, &windowY, , , "ahk_id " hwnd)
    return MacroCameraCommandToClient(name, command.x, command.y, replay.width, replay.height, clientW, clientH
        , clientX - windowX, clientY - windowY)
}

SLE_DefaultSlotPoint(slot, hwnd) {
    baseXs := [800, 880, 960, 1040, 1120]
    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    x := Round(baseXs[slot] * (w / 1920))
    y := Round(960 * (h / 1009))
    return [x, y]
}

SLE_WaitForTowerConfirmation(root, hwnd, timeout := 1600) {
    if !FileExist(root "\Resources\TowerUI\Variant2.png") && !FileExist(root "\Resources\TowerUI\Variant1.png")
        return false

    deadline := A_TickCount + timeout
    while (A_TickCount < deadline) {
        if SLE_TowerPanelVisible(root, hwnd)
            return true
        Sleep(100)
    }
    return false
}

SLE_KnownReplayPathMetadata(command, tower, replay) {
    towerName := ""
    if (tower.slot >= 1 && tower.slot <= replay.requiredTowers.Length)
        towerName := Trim(replay.requiredTowers[tower.slot])
    if (towerName = "")
        towerName := RegExReplace(String(command.id), "\d+$", "")

    return StrategyMetadataFindPathTower(SLE_MetadataRegistry(), towerName)
}

SLE_KnownReplayPathBranchLevel(command, tower, replay) {
    metadata := SLE_KnownReplayPathMetadata(command, tower, replay)
    return IsObject(metadata) ? metadata.branchLevel : 0
}

; The macro (Main.ahk UpgradeTower) buys the bottom branch when nextLevel > pathLevel, with pathLevel = the line's value,
; 4 when the line has none and 0 = never. This replay buys by the metadata branchLevel (the FIRST level of the branch), so
; the line only agrees with the macro when its effective pathLevel is branchLevel - 1. Path 0 and 1 always buy the top path
; in both. Returns "" or the reason; a replay that follows the metadata must not report such a line as faithful.
SLE_PathLevelConflict(command, tower, replay, fromLevel := -1, toLevel := -1) {
    if (command.path != 2)
        return ""
    metadata := SLE_KnownReplayPathMetadata(command, tower, replay)
    if !IsObject(metadata)
        return ""
    given := command.HasOwnProp("pathLevelGiven") ? command.pathLevelGiven : (command.pathLevel > 0)
    effective := given ? command.pathLevel : 4
    expected := metadata.branchLevel - 1
    if (effective = expected)
        return ""
    ; With the levels this line bought (fromLevel+1 .. toLevel) only those count: below the branch the macro and the replay
    ; buy the same path, and a line that bought nothing cannot disagree. Without them the line is judged as a whole.
    if (fromLevel >= 0 && toLevel >= 0) {
        differs := false
        level := fromLevel + 1
        while (level <= toLevel) {
            macroBottom := effective > 0 && level > effective
            replayBottom := level >= metadata.branchLevel
            if (macroBottom != replayBottom) {
                differs := true
                break
            }
            level += 1
        }
        if !differs
            return ""
    }
    return "path_level_conflicts_with_macro:" metadata.canonical ":macro_pathLevel" effective ":expected" expected
}

; The bottom branch sticks: a later purchase with another path never moves the tower back to the top (as in the macro).
SLE_NextTowerPath(currentPath, commandPath) {
    return (currentPath = 2) ? 2 : commandPath
}

SLE_ResolveReplayPathLevel(command, tower, replay) {
    ; Match the macro runtime: known towers always use their canonical branch
    ; level, even if an older strategy carries a stale explicit pathLevel.
    knownLevel := SLE_KnownReplayPathBranchLevel(command, tower, replay)
    if (knownLevel > 0)
        return knownLevel

    return (command.pathLevel > 0) ? command.pathLevel : 0
}

SLE_ResolveReplayUpgradePolicy(command, tower, replay, nextLevel, branchLevel) {
    metadata := SLE_KnownReplayPathMetadata(command, tower, replay)
    if IsObject(metadata)
        return StrategyMetadataResolveUpgradeInput(metadata, nextLevel, command.path)

    if (command.path < 1 || command.path > 2 || branchLevel <= 0 || nextLevel < branchLevel)
        return { ok: true, input: "upgrade", useBottom: false, phase: "pre-branch", policy: "legacy", reason: "" }
    if (nextLevel = branchLevel) {
        input := (command.path = 2) ? "upgradeBottom" : "upgrade"
        return { ok: true, input: input, useBottom: command.path = 2, phase: "branch", policy: "legacy", reason: "" }
    }
    return { ok: false, input: "", useBottom: false, phase: "post-branch", policy: "qa-required",
        reason: "path_policy_qa_required:unknown:path" command.path ":level" nextLevel }
}

SLE_ExecuteUpgradeCommand(root, hwnd, command, towers, replay, runtime, logPath, statusPath) {
    if !towers.Has(command.id) {
        SLE_Log(logPath, "UPGRADE_FAILED line=" command.lineNo " id=" command.id " reason=tower_not_placed")
        return { ok: false, done: 0, reason: "tower_not_placed" }
    }
    if (command.path < 0 || command.path > 2) {
        SLE_Log(logPath, "UPGRADE_FAILED line=" command.lineNo " id=" command.id " reason=invalid_path")
        return { ok: false, done: 0, reason: "invalid_path" }
    }

    tower := towers[command.id]
    branchLevel := SLE_ResolveReplayPathLevel(command, tower, replay)
    done := 0
    IniWrite("upgrading", statusPath, "Steps", "Status" tower.placementIndex)
    SLE_Log(logPath, "UPGRADE_BEGIN line=" command.lineNo " id=" command.id " amount=" command.amount " path=" command.path
        " pathLevel=" branchLevel " currentLevel=" tower.level)

    ; Reuse a positively known selection whenever possible. SpawnTower leaves
    ; the just-placed tower panel open, so an immediate UpgradeTower for the same
    ; ID can begin without throwing away that evidence and re-clicking a 3D model.
    ; If ownership is stale/unknown, the helper deliberately neutralizes once and
    ; falls back to deterministic tracked-point recovery.
    if !SLE_OpenReplayTowerUpgradePanel(root, hwnd, tower.x, tower.y, command.id, logPath) {
        IniWrite("upgrade_failed", statusPath, "Steps", "Status" tower.placementIndex)
        SLE_Log(logPath, "UPGRADE_FAILED line=" command.lineNo " id=" command.id
            " reason=upgrade_panel_not_stable")
        return { ok: false, done: 0, reason: "upgrade_panel_not_stable" }
    }

    loop command.amount {
        ; TDS can rebuild/close the panel after an upgrade animation. A broad
        ; panel-visible template is not enough here because global ability cards
        ; can transiently resemble panel chrome. Require the actual upgrade anchor
        ; before every input; only then preserve/reuse the known tower ownership.
        anchorReady := SLE_WaitForUpgradePoint(root, hwnd, false, 2200)
        if anchorReady.ok {
            SLE_MarkReplayTowerSelected(command.id, "upgrade_anchor_rebuild")
            SLE_Log(logPath, "UPGRADE_PANEL_REBUILT id=" command.id " passive=1 graceMs=2200"
                " anchorVariant=" anchorReady.variant)
        } else if !SLE_OpenReplayTowerUpgradePanel(root, hwnd, tower.x, tower.y, command.id, logPath) {
            IniWrite("upgrade_failed", statusPath, "Steps", "Status" tower.placementIndex)
            SLE_Log(logPath, "UPGRADE_FAILED line=" command.lineNo " id=" command.id
                " reason=upgrade_panel_closed_before_next_input completed=" done "/" command.amount)
            return { ok: false, done: done, reason: "upgrade_panel_not_stable" }
        }

        nextLevel := tower.level + 1
        pathPolicy := SLE_ResolveReplayUpgradePolicy(command, tower, replay, nextLevel, branchLevel)
        if !pathPolicy.ok {
            IniWrite("upgrade_failed", statusPath, "Steps", "Status" tower.placementIndex)
            SLE_Log(logPath, "UPGRADE_FAILED line=" command.lineNo " id=" command.id " nextLevel=" nextLevel " path="
                command.path " pathLevel=" branchLevel " completed=" done "/" command.amount " reason=" pathPolicy.reason)
            if SLE_TowerPanelVisible(root, hwnd)
                SLE_MarkReplayTowerSelected(command.id, "path_policy_failure_panel_preserved")
            else
                SLE_MarkReplayUnknown("path_policy_failure_panel_missing")
            return { ok: false, done: done, reason: pathPolicy.reason }
        }
        isBranchUpgrade := pathPolicy.phase = "branch"
        bottomPath := pathPolicy.useBottom

        ; Normal levels are rapid-fire. The split decision pauses once; metadata
        ; independently decides whether either branch key persists afterwards.
        if isBranchUpgrade
            Sleep(1000)

        result := SLE_BuyOneUpgrade(root, hwnd, bottomPath, runtime, logPath, command.id, nextLevel)
        if !result.ok {
            IniWrite("upgrade_failed", statusPath, "Steps", "Status" tower.placementIndex)
            SLE_Log(logPath, "UPGRADE_FAILED line=" command.lineNo " id=" command.id " nextLevel=" nextLevel " path="
                command.path " pathLevel=" branchLevel " completed=" done "/" command.amount " reason=" result.reason)
            if SLE_TowerPanelVisible(root, hwnd)
                SLE_MarkReplayTowerSelected(command.id, "upgrade_failure_panel_preserved")
            else
                SLE_MarkReplayUnknown("upgrade_failure_panel_missing")
            return { ok: false, done: done, reason: result.reason }
        }

        tower.level := nextLevel
        if ((command.path = 1 || command.path = 2) && branchLevel > 0 && tower.level >= branchLevel) {
            tower.path := SLE_NextTowerPath(tower.path, command.path)
            tower.pathLevel := branchLevel
        }
        towers[command.id] := tower
        done++
        SLE_Log(logPath, "UPGRADE_CONFIRMED line=" command.lineNo " id=" command.id " level=" tower.level " path=" tower.path
            " progress=" done "/" command.amount)
    }

    IniWrite("upgraded", statusPath, "Steps", "Status" tower.placementIndex)
    if SLE_TowerPanelVisible(root, hwnd)
        SLE_MarkReplayTowerSelected(command.id, "grouped_upgrade_complete")
    else
        SLE_MarkReplayUnknown("grouped_upgrade_complete_panel_missing")
    return { ok: true, done: done, reason: "" }
}

SLE_BuildTrackedTowerSelectionTargets(baseX, baseY, hwnd) {
    ; The recorded coordinate is the ground point, not necessarily the center of
    ; the 3D model. Live QA shows that rapid 120-260 ms click spray can advance
    ; while Roblox is still opening the panel. Probe likely perspective offsets
    ; first and give each click a bounded passive wait. The third tuple value is
    ; the maximum panel-open wait for that candidate.
    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    sx := Max(3, Round(8 * (w / 1920.0)))
    sy := Max(3, Round(8 * (h / 1009.0)))

    offsets := [
        [0, 0, 560], [0, -4, 560], [0, -6, 560], [0, -2, 500], [0, -8, 500],
        [-1, -4, 420], [1, -4, 420], [-1, -6, 420], [1, -6, 420], [0, -10, 420],
        [0, -1, 340], [0, -3, 340], [0, -5, 340], [0, -7, 340],
        [-2, -5, 320], [2, -5, 320], [-1, 0, 300], [1, 0, 300], [0, 1, 300]
    ]

    targets := []
    for offset in offsets
        targets.Push([Round(baseX + (offset[1] * sx)), Round(baseY + (offset[2] * sy)), offset[3]])
    return targets
}

SLE_BuildMovedTowerVerificationTargets(baseX, baseY, hwnd) {
    ; Destination-only verification may need a wider perspective cone than normal
    ; tower acquisition. The 09:07 live run shows a Brawler physically moved and
    ; cooling down while its 3D body landed ~30 px sideways and ~70 px above the
    ; accepted ground point. Keep ordinary selection conservative; widen only the
    ; post-move identity check where origin/destination visual evidence already
    ; proves that a spatial transition occurred.
    targets := SLE_BuildTrackedTowerSelectionTargets(baseX, baseY, hwnd)
    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    sx := Max(3, Round(8 * (w / 1920.0)))
    sy := Max(3, Round(8 * (h / 1009.0)))
    extra := [
        [3, -8, 520], [4, -8, 520], [-3, -8, 460], [-4, -8, 460],
        [3, -10, 500], [4, -10, 500], [-3, -10, 440], [-4, -10, 440],
        [2, -12, 460], [3, -12, 460], [4, -12, 460],
        [0, -12, 440], [0, -14, 420], [2, -14, 420], [4, -14, 420]
    ]
    for offset in extra
        targets.Push([Round(baseX + (offset[1] * sx)), Round(baseY + (offset[2] * sy)), offset[3]])
    return targets
}

SLE_FindReplayTowerPanelHit(root, hwnd, x, y, timeoutMs := 2200, closeAfter := false,
    reason := "tracked_tower_probe") {
    if !SLE_CloseTowerPanelIfOpen(root, hwnd, reason ":precondition")
        return { found: false, x: Round(x), y: Round(y) }

    deadline := A_TickCount + Max(450, timeoutMs)
    targets := InStr(reason, "_destination_verify")
        ? SLE_BuildMovedTowerVerificationTargets(x, y, hwnd)
        : SLE_BuildTrackedTowerSelectionTargets(x, y, hwnd)
    for point in targets {
        remaining := deadline - A_TickCount
        if (remaining <= 0)
            break
        GameMove(point[1], point[2], 0)
        GameClick()
        perTargetTimeout := Min(point[3], Max(140, remaining))
        if SLE_WaitForTowerConfirmation(root, hwnd, perTargetTimeout) {
            hit := { found: true, x: point[1], y: point[2] }
            if closeAfter
                SLE_CloseTowerPanelIfOpen(root, hwnd, reason ":cleanup")
            else
                SLE_MarkReplayUnknown(reason ":panel_owner_unknown")
            return hit
        }
        Sleep(35)
    }
    SLE_MarkReplayUnknown(reason ":not_found")
    return { found: false, x: Round(x), y: Round(y) }
}

SLE_OpenReplayTowerPanel(root, hwnd, x, y, towerId := "", logPath := "") {
    if (towerId != "" && SLE_ReplaySelectionMatches(root, hwnd, towerId)) {
        if (logPath != "")
            SLE_Log(logPath, "SELECTION_REUSED id=" towerId " reason=verified_panel_owner")
        return true
    }

    ; A visible panel whose owner is different or unknown is not proof that the
    ; requested tower is selected. Neutralize only in that case, then recover by
    ; the bounded tracked-point neighborhood.
    if SLE_TowerPanelVisible(root, hwnd) {
        if !SLE_CloseTowerPanelIfOpen(root, hwnd, "switch_tower_selection")
            return false
    }

    deadline := A_TickCount + 3200
    for point in SLE_BuildTrackedTowerSelectionTargets(x, y, hwnd) {
        remaining := deadline - A_TickCount
        if (remaining <= 0)
            break
        GameMove(point[1], point[2], 0)
        GameClick()
        if SLE_WaitForTowerConfirmation(root, hwnd, Min(point[3], Max(140, remaining))) {
            if (towerId != "") {
                SLE_MarkReplayTowerSelected(towerId, "tracked_point_reacquired")
                if (logPath != "")
                    SLE_Log(logPath, "SELECTION_ACQUIRED id=" towerId " x=" point[1] " y=" point[2])
            } else {
                SLE_MarkReplayUnknown("panel_open_owner_unspecified")
            }
            return true
        }
        Sleep(35)
    }
    SLE_MarkReplayUnknown("tower_panel_not_found")
    return false
}

SLE_OpenReplayTowerUpgradePanel(root, hwnd, x, y, towerId, logPath := "") {
    ; A broad panel-visible match is not enough before sending an upgrade key.
    ; The 09:07 live run produced a transient SELECTION_ACQUIRED for EnforcerCarry
    ; even though the real upgrade surface was already gone. Require the actual
    ; upgrade anchor to be image-searchable before ownership becomes trusted.
    if SLE_ReplaySelectionMatches(root, hwnd, towerId) {
        anchor := SLE_WaitForUpgradePoint(root, hwnd, false, 1800)
        if anchor.ok {
            if (logPath != "")
                SLE_Log(logPath, "UPGRADE_SELECTION_REUSED id=" towerId " anchorVariant=" anchor.variant)
            return true
        }
        SLE_MarkReplayUnknown("remembered_upgrade_anchor_missing")
    }

    if SLE_TowerPanelVisible(root, hwnd)
        SLE_CloseTowerPanelIfOpen(root, hwnd, "upgrade_switch_selection")

    deadline := A_TickCount + 4200
    for point in SLE_BuildTrackedTowerSelectionTargets(x, y, hwnd) {
        remaining := deadline - A_TickCount
        if (remaining <= 0)
            break
        GameMove(point[1], point[2], 0)
        GameClick()
        anchorTimeout := Min(point[3] + 420, Max(300, remaining))
        anchor := SLE_WaitForUpgradePoint(root, hwnd, false, anchorTimeout)
        if anchor.ok {
            SLE_MarkReplayTowerSelected(towerId, "upgrade_anchor_reacquired")
            if (logPath != "")
                SLE_Log(logPath, "UPGRADE_SELECTION_ACQUIRED id=" towerId " x=" point[1] " y=" point[2]
                    " anchorVariant=" anchor.variant)
            return true
        }
        Sleep(45)
    }

    SLE_MarkReplayUnknown("upgrade_anchor_not_found")
    return false
}

SLE_FindUpgradePoint(root, hwnd, bottomPath := false) {
    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    variant2 := root "\Resources\TowerUI\Variant2.png"
    variant1 := root "\Resources\TowerUI\Variant1.png"

    if FileExist(variant2) && ImageSearch(&menuX, &menuY, 0, Round(h / 2.5), Round(w * 0.25), Round(h * 0.95),
        "*50 " variant2) {
        pointX := menuX + Round(50 * w / 1920)
        pointY := menuY - Round((bottomPath ? 120 : 220) * h / 1009)
        return { ok: true, x: pointX, y: pointY, w: w, h: h, variant: 2 }
    }

    if FileExist(variant1) && ImageSearch(&menuX, &menuY, Round(w * 0.16), Round(h * 0.05), Round(w * 0.36),
        Round(h * 0.35), "*50 " variant1) {
        pointX := menuX - Round(164 * w / 1920)
        pointY := menuY + Round((bottomPath ? 483 : 383) * h / 1009)
        return { ok: true, x: pointX, y: pointY, w: w, h: h, variant: 1 }
    }

    return { ok: false, x: 0, y: 0, w: w, h: h, variant: 0 }
}

SLE_PixelLooksUpgradeGreen(color) {
    r := (color >> 16) & 0xFF
    g := (color >> 8) & 0xFF
    b := color & 0xFF
    return (g >= 55 && g >= r + 18 && g >= b + 8)
}

SLE_UpgradeGreenCoverage(centerX, centerY, clientWidth, clientHeight) {
    halfW := Max(24, Round(42 * clientWidth / 1920))
    halfH := Max(18, Round(28 * clientHeight / 1009))
    left := Max(0, centerX - halfW)
    top := Max(0, centerY - halfH)
    width := halfW * 2
    height := halfH * 2
    xSamples := [0.12, 0.31, 0.50, 0.69, 0.88]
    ySamples := [0.22, 0.50, 0.78]
    green := 0

    for yRatio in ySamples {
        for xRatio in xSamples {
            px := Round(left + width * xRatio)
            py := Round(top + height * yRatio)
            try color := PixelGetColor(px, py, "RGB")
            catch
                continue
            if SLE_PixelLooksUpgradeGreen(color)
                green++
        }
    }
    return green
}

SLE_WaitForUpgradeAffordance(point, timeoutMs := 2500) {
    deadline := A_TickCount + timeoutMs
    stable := 0
    while (A_TickCount < deadline) {
        if (SLE_UpgradeGreenCoverage(point.x, point.y, point.w, point.h) >= 3) {
            stable++
            if (stable >= 2)
                return true
        } else {
            stable := 0
        }
        Sleep(90)
    }
    return false
}

SLE_CaptureUpgradeEvidence(centerX, centerY, clientWidth, clientHeight) {
    halfW := Max(70, Round(145 * clientWidth / 1920))
    halfH := Max(35, Round(55 * clientHeight / 1009))
    left := Max(0, centerX - halfW)
    top := Max(0, centerY - halfH)
    width := halfW * 2
    height := halfH * 2
    xSamples := [0.06, 0.18, 0.30, 0.42, 0.54, 0.66, 0.78, 0.90]
    ySamples := [0.18, 0.50, 0.82]
    evidence := ""

    for yRatio in ySamples {
        for xRatio in xSamples {
            try {
                color := PixelGetColor(Round(left + width * xRatio), Round(top + height * yRatio), "RGB")
                evidence .= (color & 0xF8F8F8) "|"
            } catch {
                return ""
            }
        }
    }
    return evidence
}

SLE_UpgradeEvidenceDelta(beforeEvidence, afterEvidence) {
    if (beforeEvidence = "" || afterEvidence = "")
        return 0
    beforeParts := StrSplit(beforeEvidence, "|")
    afterParts := StrSplit(afterEvidence, "|")
    limit := Min(beforeParts.Length, afterParts.Length)
    changed := 0
    loop limit {
        if (beforeParts[A_Index] != afterParts[A_Index])
            changed++
    }
    return changed
}

SLE_WaitForUpgradeEvidenceChange(point, beforeEvidence, timeoutMs := 1800) {
    deadline := A_TickCount + timeoutMs
    changedFrames := 0
    while (A_TickCount < deadline) {
        afterEvidence := SLE_CaptureUpgradeEvidence(point.x, point.y, point.w, point.h)
        if (SLE_UpgradeEvidenceDelta(beforeEvidence, afterEvidence) >= 3) {
            changedFrames++
            if (changedFrames >= 2)
                return true
        } else {
            changedFrames := 0
        }
        Sleep(100)
    }
    return false
}

SLE_WaitForUpgradePoint(root, hwnd, bottomPath := false, timeoutMs := 1600) {
    deadline := A_TickCount + Max(250, timeoutMs)
    lastPoint := { ok: false, x: 0, y: 0, w: 0, h: 0, variant: 0 }
    while (A_TickCount < deadline) {
        lastPoint := SLE_FindUpgradePoint(root, hwnd, bottomPath)
        if lastPoint.ok
            return lastPoint
        Sleep(80)
    }
    return lastPoint
}

SLE_BuyOneUpgrade(root, hwnd, bottomPath, runtime, logPath, towerId, nextLevel) {
    if !SLE_TowerPanelVisible(root, hwnd) && !SLE_WaitForTowerConfirmation(root, hwnd, 650)
        return { ok: false, reason: "tower_panel_closed" }

    ; The panel can be visible before its upgrade anchor is image-searchable.
    ; Poll a short bounded window instead of failing on one transient frame.
    point := SLE_WaitForUpgradePoint(root, hwnd, bottomPath, 1600)
    if !point.ok
        return { ok: false, reason: "upgrade_button_not_found" }

    ; Fast gate: poll until the requested button is green, but do not require
    ; multiple stable frames or post-click evidence. This mirrors the last
    ; known-good fast macro behavior.
    deadline := A_TickCount + 15000
    while (A_TickCount < deadline) {
        if (SLE_UpgradeGreenCoverage(point.x, point.y, point.w, point.h) >= 3)
            break
        Sleep(runtime.potatoMode = 1 ? 120 : 35)
    }
    if (A_TickCount >= deadline)
        return { ok: false, reason: "upgrade_not_affordable" }

    if runtime.useHotkeyForUpgrade {
        key := bottomPath ? runtime.upgradeBottomKey : runtime.upgradeKey
        if (key = "")
            return { ok: false, reason: "upgrade_hotkey_missing" }

        WinActivate("ahk_id " hwnd)
        if !WinWaitActive("ahk_id " hwnd, , 2.0)
            throw GameFocusError("roblox_not_active", "Roblox is not the active window and could not be focused; no input was sent.")
        GameSendEvent("{" key "}")
        SLE_Log(logPath, "UPGRADE_INPUT id=" towerId " nextLevel=" nextLevel " mode=hotkey key=" key
            " bottomPath=" (bottomPath ? 1 : 0) " fast=1")
    } else {
        GameClick(point.x, point.y)
        SLE_Log(logPath, "UPGRADE_INPUT id=" towerId " nextLevel=" nextLevel " mode=click x=" point.x " y=" point.y
            " bottomPath=" (bottomPath ? 1 : 0) " fast=1")
    }

    Sleep(runtime.upgradeDelay)
    return { ok: true, reason: "" }
}



SLE_AbilitySearchRect(hwnd, scope, &x1, &y1, &x2, &y2) {
    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    if (scope = "global-stack") {
        ; Ability cards are the vertical stack on the far-left edge of TDS.
        ; Keep this deliberately narrower than the tower panel so the matcher
        ; never confuses an upgrade card with a global ready ability.
        x1 := 0
        x2 := Round(w * 0.13)
        y1 := Round(h * 0.20)
        y2 := Round(h * 0.82)
        return
    }
    ; Reserved for future UI layouts. Today all registered spatial abilities
    ; use the live-proven global stack.
    x1 := 0
    x2 := Round(w * 0.13)
    y1 := Round(h * 0.20)
    y2 := Round(h * 0.82)
}

SLE_FindReadyAbilityIcon(root, hwnd, fileName, &foundX := 0, &foundY := 0, &iconW := 0, &iconH := 0, logPath := "",
    label := "", scope := "global-stack") {
    image := root "\Resources\" fileName
    if !FileExist(image)
        return false

    SLE_AbilitySearchRect(hwnd, scope, &x1, &y1, &x2, &y2)
    result := AdvImageSearch(image, x1, y1, Max(1, x2 - x1), Max(1, y2 - y1), 0.62, 1.45, 0.05)
    if IsObject(result) && result.HasProp("status") && result.status = "success" && result.score >= 0.68 {
        foundX := result.x
        foundY := result.y
        iconW := result.HasProp("w") ? result.w : 0
        iconH := result.HasProp("h") ? result.h : 0
        if (logPath != "") {
            scale := result.HasProp("scale") ? result.scale : 1
            backend := result.HasProp("backend") ? result.backend : "unknown"
            SLE_Log(logPath, "VISION label=" label " template=" fileName " scope=" scope " backend=" backend
                " score=" result.score " x=" foundX " y=" foundY " scale=" scale)
        }
        return true
    }
    return false
}

SLE_FindRegisteredAbilityIcon(root, hwnd, metadata, &foundX := 0, &foundY := 0, &iconW := 0, &iconH := 0,
    logPath := "", label := "") {
    if !IsObject(metadata) || !metadata.HasProp("abilityReadyIcon") || Trim(metadata.abilityReadyIcon) = ""
        return false
    scope := metadata.HasProp("abilitySearchScope") && Trim(metadata.abilitySearchScope) != ""
        ? Trim(metadata.abilitySearchScope) : "global-stack"
    return SLE_FindReadyAbilityIcon(root, hwnd, metadata.abilityReadyIcon, &foundX, &foundY, &iconW, &iconH,
        logPath, label, scope)
}

SLE_WaitForRegisteredAbilityIcon(root, hwnd, metadata, timeoutMs, logPath, label) {
    deadline := A_TickCount + Max(1000, timeoutMs)
    while (A_TickCount < deadline) {
        if SLE_FindRegisteredAbilityIcon(root, hwnd, metadata, &fx, &fy, &iw, &ih, logPath, label)
            return { found: true, x: fx, y: fy, w: iw, h: ih }
        Sleep(250)
    }
    icon := IsObject(metadata) && metadata.HasProp("abilityReadyIcon") ? metadata.abilityReadyIcon : ""
    scope := IsObject(metadata) && metadata.HasProp("abilitySearchScope") ? metadata.abilitySearchScope : ""
    SLE_Log(logPath, "ABILITY_ICON_TIMEOUT label=" label " file=" icon " scope=" scope " timeoutMs=" timeoutMs)
    return { found: false, x: 0, y: 0, w: 0, h: 0 }
}

SLE_ClickRegisteredAbilityHit(metadata, hit, logPath, label) {
    if !IsObject(hit) || !hit.found
        return false
    GameClick()
    Sleep(260)
    SLE_Log(logPath, "ABILITY_ICON_CLICK label=" label " file=" metadata.abilityReadyIcon " scope="
        metadata.abilitySearchScope " x=" hit.x " y=" hit.y)
    return true
}

SLE_ClickRegisteredAbilityIcon(root, hwnd, metadata, timeoutMs, logPath, label) {
    hit := SLE_WaitForRegisteredAbilityIcon(root, hwnd, metadata, timeoutMs, logPath, label)
    if !hit.found
        return false
    GameMove(hit.x, hit.y, 0)
    Sleep(80)
    return SLE_ClickRegisteredAbilityHit(metadata, hit, logPath, label)
}

SLE_WaitForRegisteredAbilityIconChange(root, hwnd, metadata, timeoutMs := 1800) {
    deadline := A_TickCount + Max(300, timeoutMs)
    while (A_TickCount < deadline) {
        if !SLE_FindRegisteredAbilityIcon(root, hwnd, metadata)
            return true
        Sleep(120)
    }
    return false
}

SLE_WaitForAbilityIconChange(root, hwnd, fileName, timeoutMs := 1800) {
    deadline := A_TickCount + Max(300, timeoutMs)
    while (A_TickCount < deadline) {
        if !SLE_FindReadyAbilityIcon(root, hwnd, fileName)
            return true
        Sleep(120)
    }
    return false
}

SLE_CapturePointEvidence(x, y, radius := 24) {
    evidence := ""
    ratios := [-0.75, -0.35, 0, 0.35, 0.75]
    for yr in ratios {
        for xr in ratios {
            try {
                color := PixelGetColor(Round(x + radius * xr), Round(y + radius * yr), "RGB")
                evidence .= (color & 0xF8F8F8) "|"
            } catch {
                evidence .= "x|"
            }
        }
    }
    return evidence
}

SLE_CaptureSpatialCursorEvidence(radiusX := 150, radiusY := 105) {
    MouseGetPos(&mouseX, &mouseY)
    evidence := ""
    xRatios := [-0.9, -0.6, -0.3, 0, 0.3, 0.6, 0.9]
    yRatios := [-0.85, -0.4, 0, 0.4, 0.85]
    for yr in yRatios {
        for xr in xRatios {
            try {
                color := PixelGetColor(Round(mouseX + radiusX * xr), Round(mouseY + radiusY * yr), "RGB")
                evidence .= (color & 0xF8F8F8) "|"
            } catch {
                evidence .= "x|"
            }
        }
    }
    return evidence
}

SLE_EvidenceDelta(beforeEvidence, afterEvidence) {
    beforeParts := StrSplit(beforeEvidence, "|")
    afterParts := StrSplit(afterEvidence, "|")
    limit := Min(beforeParts.Length, afterParts.Length)
    changed := 0
    loop limit {
        if (beforeParts[A_Index] != afterParts[A_Index])
            changed++
    }
    return changed
}

SLE_PrepareGlobalAbilityStack(root, hwnd, runtime, logPath, label) {
    ; Deliberately click out only when an ability is about to run. Normal
    ; spawn/upgrade chains keep their useful selected-tower panel intact.
    GameSendEvent("{" runtime.cancelKey "}")
    Sleep(60)
    if !SLE_CloseTowerPanelIfOpen(root, hwnd, "ability_activation:" label) {
        SLE_Log(logPath, "ABILITY_PREP_FAILED label=" label " reason=tower_panel_stuck")
        return false
    }
    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    GameMove(Round(w * 0.42), Round(h * 0.34), 0)
    Sleep(120)
    SLE_MarkReplayNeutral("global_ability_stack_ready")
    return true
}

SLE_SelectHologramTargetByHoverCue(root, hwnd, targetId, baseX, baseY, action, logPath, timeoutMs := 6200) {
    ; Port of Ultimate Macro's long-standing CloneTower target acquisition.
    ; While Hologram is in "Select Tower" mode, hovering a valid tower exposes
    ; a small blue/cyan tooltip cue near the mouse. The stable v1.3.5 runtime
    ; uses that cue instead of requiring the ordinary upgrade panel to open.
    deadline := A_TickCount + Max(1200, timeoutMs)
    SpatialActionSelectTarget(action, "hologram_hover_target=" targetId)
    SLE_LogSpatialPhase(logPath, action, "target=" targetId " selector=legacy_hologram_hover_cue")

    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    sx := w / 1920.0
    sy := h / 1009.0
    cueOffsetX := Round(69 * sx)
    cueOffsetY := Round(-59 * sy)
    cueLeft := Max(8, Round(20 * sx))
    cueRight := Max(6, Round(10 * sx))
    cueUp := Max(3, Round(5 * sy))
    cueDown := Max(3, Round(5 * sy))
    stepY := Max(1, Round(sy))

    ; Preserve Darksen's proven ±7px vertical sweep around the recorded point.
    while (A_TickCount < deadline) {
        loop 15 {
            if (A_TickCount >= deadline)
                break
            variationY := A_Index - 8
            px := Round(baseX)
            py := Round(baseY + (variationY * stepY))
            GameMove(px, py, 0)
            Sleep(270)
            MouseGetPos(&mx, &my)

            cueX := mx + cueOffsetX
            cueY := my + cueOffsetY
            x1 := Max(0, cueX - cueLeft)
            y1 := Max(0, cueY - cueUp)
            x2 := Min(w - 1, cueX + cueRight)
            y2 := Min(h - 1, cueY + cueDown)

            if PixelSearch(&fx, &fy, x1, y1, x2, y2, 0x99BFD4, 6) {
                before := SLE_CaptureSpatialCursorEvidence()
                GameClick()
                transition := SLE_WaitForSpatialModeTransition(root, hwnd, before, 900)

                ; This is the safety check from the original runtime: if the
                ; ordinary upgrade panel opened, the click was not accepted as
                ; a Hologram target. Never call that success.
                if transition.panelOpened || SLE_WaitForTowerConfirmation(root, hwnd, 420) {
                    SLE_Log(logPath, "HACKER_TARGET_REJECTED id=" targetId
                        " selector=legacy_hover_cue reason=ordinary_tower_panel_opened")
                    SLE_CloseTowerPanelIfOpen(root, hwnd, "hologram_wrong_mode_cleanup")
                    SpatialActionConfirmTarget(action, false, true, false, "ordinary_tower_panel_opened")
                    return { ok: false, x: px, y: py, reason: "ordinary_tower_panel_opened" }
                }
                if (transition.reason != "" && transition.reason != "mode_transition_not_observed"
                    && transition.reason != "ability_mode_not_entered") {
                    SpatialActionConfirmTarget(action, false, false, true, transition.reason)
                    return { ok: false, x: px, y: py, reason: transition.reason }
                }

                ; Darksen did not require an extra intermediate UI detector here:
                ; hover cue + no ordinary panel was enough to proceed. Keep that
                ; proven behavior and let the final clone positive verification
                ; prove that a real clone appeared and the source remained.
                SpatialActionConfirmTarget(action, true, false, false,
                    "legacy_hover_cue_hit=" px "," py "; ui_delta=" transition.delta)
                SLE_Log(logPath, "HACKER_TARGET_CONFIRMED id=" targetId " selector=legacy_hover_cue hit="
                    px "," py " cue=" fx "," fy " uiDelta=" transition.delta)
                return { ok: true, x: px, y: py, reason: "" }
            }
        }
        Sleep(100)
    }

    ; Match the old runtime's final fallback: one click at the recorded point.
    ; Again, an ordinary tower panel means failure; otherwise final placement
    ; verification remains the authoritative success gate.
    GameMove(Round(baseX), Round(baseY), 0)
    Sleep(120)
    before := SLE_CaptureSpatialCursorEvidence()
    GameClick()
    transition := SLE_WaitForSpatialModeTransition(root, hwnd, before, 900)
    if transition.panelOpened || SLE_WaitForTowerConfirmation(root, hwnd, 420) {
        SLE_CloseTowerPanelIfOpen(root, hwnd, "hologram_base_fallback_cleanup")
        SpatialActionConfirmTarget(action, false, true, false, "ordinary_tower_panel_opened")
        return { ok: false, x: Round(baseX), y: Round(baseY), reason: "ordinary_tower_panel_opened" }
    }
    if (transition.reason != "" && transition.reason != "mode_transition_not_observed"
        && transition.reason != "ability_mode_not_entered") {
        SpatialActionConfirmTarget(action, false, false, true, transition.reason)
        return { ok: false, x: Round(baseX), y: Round(baseY), reason: transition.reason }
    }

    SpatialActionConfirmTarget(action, true, false, false,
        "legacy_base_fallback=" Round(baseX) "," Round(baseY) "; ui_delta=" transition.delta)
    SLE_Log(logPath, "HACKER_TARGET_CONFIRMED id=" targetId " selector=legacy_base_fallback hit="
        Round(baseX) "," Round(baseY) " uiDelta=" transition.delta)
    return { ok: true, x: Round(baseX), y: Round(baseY), reason: "" }
}

SLE_SelectTrackedAbilityTarget(root, hwnd, targetId, baseX, baseY, action, logPath, label, timeoutMs := 5200) {
    deadline := A_TickCount + Max(1000, timeoutMs)
    targets := SLE_BuildTrackedTowerSelectionTargets(baseX, baseY, hwnd)
    SpatialActionSelectTarget(action, "tracked_target=" targetId)
    SLE_LogSpatialPhase(logPath, action, "target=" targetId)

    for point in targets {
        remaining := deadline - A_TickCount
        if (remaining <= 0)
            break
        GameMove(point[1], point[2], 0)
        Sleep(120)
        before := SLE_CaptureSpatialCursorEvidence()
        GameClick()
        transition := SLE_WaitForSpatialModeTransition(root, hwnd, before, Min(900, Max(420, remaining)))
        if transition.ok {
            SpatialActionConfirmTarget(action, true, false, false,
                "tracked_target_hit=" point[1] "," point[2] "; ui_delta=" transition.delta)
            SLE_Log(logPath, "ABILITY_TARGET_CONFIRMED label=" label " id=" targetId " hit=" point[1] "," point[2]
                " uiDelta=" transition.delta)
            return { ok: true, x: point[1], y: point[2], reason: "" }
        }
        if transition.panelOpened {
            SpatialActionConfirmTarget(action, false, true, false, "ordinary_tower_panel_opened")
            SLE_Log(logPath, "ABILITY_TARGET_FAILED label=" label " id=" targetId " reason=ordinary_tower_panel_opened")
            return { ok: false, x: point[1], y: point[2], reason: "ordinary_tower_panel_opened" }
        }
        if (transition.reason != "" && transition.reason != "mode_transition_not_observed"
            && transition.reason != "ability_mode_not_entered") {
            SpatialActionConfirmTarget(action, false, false, true, transition.reason)
            return { ok: false, x: point[1], y: point[2], reason: transition.reason }
        }
        Sleep(40)
    }

    SpatialActionConfirmTarget(action, false, false, false, "tracked_target_not_confirmed")
    SLE_Log(logPath, "ABILITY_TARGET_FAILED label=" label " id=" targetId " reason=tracked_target_not_confirmed")
    return { ok: false, x: Round(baseX), y: Round(baseY), reason: "tracked_target_not_confirmed" }
}

; scope "" is every message; "stunned" only the stunned one; "no_pixels" every message except what the red-pixel detector sees.
SLE_SpatialRejectionReason(root, hwnd, scope := "") {
    if (scope = "stunned")
        return SLE_ReplayMessageImage(root, hwnd, "stunned.png") ? "ability_stunned" : ""
    if SLE_ReplayMessageImage(root, hwnd, "cannot_be_moved_there.png")
        return "cannot_be_moved_there"
    if SLE_IsPlacementExplicitlyRejected(root, hwnd, scope = "no_pixels")
        return "cannot_place_here"
    if SLE_ReplayMessageImage(root, hwnd, "stunned.png")
        return "ability_stunned"
    return ""
}

SLE_WaitForSpatialRejectionClear(root, hwnd, timeoutMs := 5500, scope := "") {
    deadline := A_TickCount + Max(500, timeoutMs)
    while (A_TickCount < deadline) {
        if (SLE_SpatialRejectionReason(root, hwnd, scope) = "")
            return true
        Sleep(120)
    }
    return false
}

SLE_WaitForSpatialModeTransition(root, hwnd, beforeEvidence, timeoutMs := 1100, minimumDelta := 5) {
    deadline := A_TickCount + Max(400, timeoutMs)
    while (A_TickCount < deadline) {
        rejection := SLE_SpatialRejectionReason(root, hwnd)
        if (rejection != "")
            return { ok: false, reason: rejection, panelOpened: false, delta: 0 }
        if SLE_TowerPanelVisible(root, hwnd)
            return { ok: false, reason: "ability_mode_not_entered", panelOpened: true, delta: 0 }
        delta := SLE_EvidenceDelta(beforeEvidence, SLE_CaptureSpatialCursorEvidence())
        if (delta >= minimumDelta)
            return { ok: true, reason: "", panelOpened: false, delta: delta }
        Sleep(100)
    }
    return { ok: false, reason: "mode_transition_not_observed", panelOpened: false, delta: 0 }
}

SLE_WaitForLocationModeTransition(root, hwnd, beforeEvidence, timeoutMs := 1400, minimumDelta := 5) {
    ; Pursuit Patrol intentionally leaves its normal tower panel visible while
    ; the large map-location placement circle is active, so panel visibility is
    ; evidence-neutral here. Positive mode evidence is the cursor/area delta.
    deadline := A_TickCount + Max(400, timeoutMs)
    bestDelta := 0
    while (A_TickCount < deadline) {
        rejection := SLE_SpatialRejectionReason(root, hwnd)
        if (rejection != "")
            return { ok: false, reason: rejection, panelOpened: SLE_TowerPanelVisible(root, hwnd), delta: bestDelta }
        delta := SLE_EvidenceDelta(beforeEvidence, SLE_CaptureSpatialCursorEvidence())
        bestDelta := Max(bestDelta, delta)
        if (delta >= minimumDelta)
            return { ok: true, reason: "", panelOpened: SLE_TowerPanelVisible(root, hwnd), delta: delta }
        Sleep(100)
    }
    return { ok: false, reason: "mode_transition_not_observed", panelOpened: SLE_TowerPanelVisible(root, hwnd),
        delta: bestDelta }
}

SLE_WaitForPursuitPatrolEvidence(root, hwnd, metadata, destX, destY, destinationBefore, timeoutMs := 3600) {
    deadline := A_TickCount + Max(1200, timeoutMs)
    bestDelta := 0
    readyChanged := false
    consecutive := 0
    while (A_TickCount < deadline) {
        rejection := SLE_SpatialRejectionReason(root, hwnd)
        if (rejection != "")
            return { ok: false, rejection: rejection, destinationDelta: bestDelta, readyChanged: readyChanged }

        if !SLE_FindRegisteredAbilityIcon(root, hwnd, metadata)
            readyChanged := true
        delta := SLE_EvidenceDelta(destinationBefore, SLE_CapturePointEvidence(destX, destY, 60))
        bestDelta := Max(bestDelta, delta)
        if (readyChanged && delta >= 5) {
            consecutive++
            if (consecutive >= 2)
                return { ok: true, rejection: "", destinationDelta: delta, readyChanged: true }
        } else {
            consecutive := 0
        }
        Sleep(150)
    }
    return { ok: false, rejection: "", destinationDelta: bestDelta, readyChanged: readyChanged }
}

SLE_WaitForRepositionVisualEvidence(root, hwnd, oldX, oldY, destX, destY, oldBefore, destBefore,
    timeoutMs := 4200) {
    deadline := A_TickCount + Max(900, timeoutMs)
    consecutive := 0
    bestOldDelta := 0
    bestDestinationDelta := 0
    while (A_TickCount < deadline) {
        rejection := SLE_SpatialRejectionReason(root, hwnd)
        if (rejection != "")
            return { ok: false, rejection: rejection, panelOpened: false, originDelta: bestOldDelta,
                destinationDelta: bestDestinationDelta }
        if SLE_TowerPanelVisible(root, hwnd)
            return { ok: false, rejection: "", panelOpened: true, originDelta: bestOldDelta,
                destinationDelta: bestDestinationDelta }

        oldDelta := SLE_EvidenceDelta(oldBefore, SLE_CapturePointEvidence(oldX, oldY))
        destinationDelta := SLE_EvidenceDelta(destBefore, SLE_CapturePointEvidence(destX, destY))
        bestOldDelta := Max(bestOldDelta, oldDelta)
        bestDestinationDelta := Max(bestDestinationDelta, destinationDelta)
        if (oldDelta >= 5 && destinationDelta >= 5) {
            consecutive++
            if (consecutive >= 2)
                return { ok: true, rejection: "", panelOpened: false, originDelta: oldDelta,
                    destinationDelta: destinationDelta }
        } else {
            consecutive := 0
        }
        Sleep(150)
    }
    return { ok: false, rejection: "", panelOpened: false, originDelta: bestOldDelta,
        destinationDelta: bestDestinationDelta }
}

SLE_OpenReplayTowerPanelStrict(root, hwnd, x, y, timeoutMs := 1800) {
    hit := SLE_FindReplayTowerPanelHit(root, hwnd, x, y, timeoutMs, false, "strict_probe")
    return hit.found
}

SLE_ProbeReplayTowerAtPoint(root, hwnd, x, y, timeoutMs := 1100) {
    hit := SLE_FindReplayTowerPanelHit(root, hwnd, x, y, timeoutMs, true, "strict_probe")
    return hit.found
}

SLE_LogSpatialPhase(logPath, action, detail := "") {
    SLE_Log(logPath, "SPATIAL_PHASE action=" action.label " phase=" action.phase
        . (detail != "" ? " evidence=" detail : ""))
}

SLE_TryRepositionDestination(root, hwnd, targetId, oldX, oldY, baseX, baseY, oldBefore, logPath,
    actionLabel, action) {
    targets := SLE_BuildRepositionTargets(baseX, baseY, hwnd)

    for point in targets {
        px := point[1]
        py := point[2]

        if !SLE_WaitForSpatialRejectionClear(root, hwnd) {
            SLE_Log(logPath, actionLabel "_ATTEMPT_BLOCKED target=" targetId " reason=rejection_not_cleared")
            SpatialActionFail(action, "rejection_not_cleared")
            return { ok: false, x: baseX, y: baseY,
                reason: "rejection_not_cleared" }
        }
        if !SLE_CloseTowerPanelIfOpen(root, hwnd) {
            SpatialActionFail(action, "tower_panel_stuck")
            return { ok: false, x: baseX, y: baseY, reason: "tower_panel_stuck" }
        }

        destinationBefore := SLE_CapturePointEvidence(px, py)
        attempt := SpatialActionBeginAttempt(action, px, py)
        SLE_Log(logPath, actionLabel "_ATTEMPT_START target=" targetId " attempt=" attempt.index " destination=" px
            "," py)
        GameMove(px, py, 0)
        Sleep(300)
        SpatialActionSelectDestination(action, attempt, "candidate=" px "," py)
        SLE_LogSpatialPhase(logPath, action, "attempt=" attempt.index)
        GameClick()
        SpatialActionWaitForSettle(action, "post_destination_settle")
        SLE_LogSpatialPhase(logPath, action, "attempt=" attempt.index)
        Sleep(750)
        WinGetClientPos(, , &clientW, &clientH, "ahk_id " hwnd)
        GameMove(Round(clientW * 0.18), Round(clientH * 0.36), 0)
        evidence := SLE_WaitForRepositionVisualEvidence(root, hwnd, oldX, oldY, px, py, oldBefore,
            destinationBefore)

        if (evidence.rejection != "") {
            SpatialActionRejectAttempt(action, attempt, evidence.rejection)
            SLE_Log(logPath, actionLabel "_ATTEMPT_REJECTED target=" targetId " attempt=" attempt.index
                " destination=" px "," py " reason=" evidence.rejection)
        } else if evidence.panelOpened {
            SpatialActionRejectAttempt(action, attempt, "ordinary_tower_panel_opened")
            SLE_CloseTowerPanelIfOpen(root, hwnd)
            SLE_Log(logPath, actionLabel "_ATTEMPT_REJECTED target=" targetId " attempt=" attempt.index
                " destination=" px "," py " reason=ordinary_tower_panel_opened")
            return { ok: false, x: px, y: py,
                reason: "ability_mode_not_entered" }
        } else if evidence.ok {
            destinationHit := SLE_FindReplayTowerPanelHit(root, hwnd, px, py, 5200, true,
                actionLabel "_destination_verify")
            destinationPanel := destinationHit.found
            originHit := SLE_FindReplayTowerPanelHit(root, hwnd, oldX, oldY, 900, true,
                actionLabel "_origin_verify")
            originPanel := originHit.found
            verified := SpatialActionVerifyAttempt(action, attempt, {
                destinationAccepted: true,
                originRegionChanged: evidence.originDelta >= 5,
                destinationRegionChanged: evidence.destinationDelta >= 5,
                destinationPanelConfirmed: destinationPanel,
                originPanelConfirmed: originPanel,
                explicitRejection: false
            })
            SLE_Log(logPath, actionLabel "_POSITIVE_VERIFY target=" targetId " attempt=" attempt.index
                " oldDelta=" evidence.originDelta " destinationDelta=" evidence.destinationDelta
                " destinationPanel=" destinationPanel " destinationHit=" destinationHit.x "," destinationHit.y
                " originPanel=" originPanel " confirmed=" verified)
            if verified
                return { ok: true, x: px, y: py, reason: "" }
            return { ok: false, x: px, y: py,
                reason: "destination_not_confirmed" }
        } else {
            SpatialActionVerifyAttempt(action, attempt, {
                destinationAccepted: false,
                originRegionChanged: evidence.originDelta >= 5,
                destinationRegionChanged: evidence.destinationDelta >= 5,
                destinationPanelConfirmed: false,
                originPanelConfirmed: false,
                explicitRejection: false
            })
            SLE_Log(logPath, actionLabel "_ATTEMPT_UNCONFIRMED target=" targetId " attempt=" attempt.index
                " destination=" px "," py " oldDelta=" evidence.originDelta " destinationDelta="
                evidence.destinationDelta " reason=destination_not_confirmed")
            return { ok: false, x: px, y: py,
                reason: "destination_not_confirmed" }
        }

        ; Explicit spatial rejection is ground-validity evidence, not a camera
        ; calibration failure. Never alter camera pitch here; simply try the
        ; next tiny deterministic candidate from the same camera state.
        if attempt.rejected
            SLE_Log(logPath, actionLabel "_REJECTION_RECOVERY target=" targetId
                " cameraPitch=unchanged nextCandidate=bounded")
    }

    SpatialActionFail(action, "destination_rejected")
    return { ok: false, x: baseX, y: baseY, reason: "destination_rejected" }
}

SLE_WriteActionStatus(statusPath, action, status, reason := "") {
    if !action.HasOwnProp("actionIndex")
        return
    index := action.actionIndex
    IniWrite(status, statusPath, "Actions", "Status" index)
    IniWrite(action.HasOwnProp("command") ? action.command : "", statusPath, "Actions", "Command" index)
    IniWrite(action.lineNo, statusPath, "Actions", "Line" index)
    IniWrite(reason, statusPath, "Actions", "Reason" index)
}

SLE_ReplayHandlerRegistry() {
    ; AutoHotkey v2 function objects must be registered explicitly. Func("name")
    ; is a v1-era string lookup and cannot resolve these user-defined handlers.
    static handlers := Map(
        "spawn_tower", SLE_PlaceReplayTower,
        "clone_tower", SLE_Action_clone_tower,
        "brawler_reposition", SLE_Action_brawler_reposition,
        "pursuit_patrol", SLE_Action_pursuit_patrol,
        "enforcer_reposition", SLE_Action_enforcer_reposition,
        "activate_enforcer_van", SLE_Action_activate_enforcer_van,
        "use_ability", SLE_Action_use_ability
    )
    return handlers
}

SLE_ValidateReplayHandlerRegistry() {
    handlers := SLE_ReplayHandlerRegistry()
    supportedCount := 0
    for _, metadata in SLE_MetadataRegistry().actions {
        if (metadata.replaySupport != "supported")
            continue
        supportedCount++
        if (metadata.replayHandler = "" || metadata.replayHandler = "unsupported")
            throw Error("Supported action " metadata.command " has no configured replay handler.")
        if !handlers.Has(metadata.replayHandler)
            throw Error("Supported action " metadata.command " is missing replay handler registration: "
                metadata.replayHandler)
        handler := handlers[metadata.replayHandler]
        if !HasMethod(handler)
            throw Error("Replay handler is not callable: " metadata.replayHandler)
        if (handler.MinParams > 7 || (!handler.IsVariadic && handler.MaxParams < 7))
            throw Error("Replay handler cannot accept the dispatcher contract: " metadata.replayHandler)
    }
    return supportedCount
}

SLE_ExecuteMetadataAction(root, hwnd, command, towers, replay, runtime, logPath) {
    if (command.metadata.replaySupport != "supported")
        return { ok: false, reason: command.metadata.unsupportedReason }
    handlers := SLE_ReplayHandlerRegistry()
    if !handlers.Has(command.handler)
        return { ok: false, reason: "registered_handler_missing:" command.handler }
    handler := handlers[command.handler]
    try return handler.Call(root, hwnd, command, towers, replay, runtime, logPath)
    catch as err {
        if (err is GameFocusError)
            throw err
        SLE_Log(logPath, "ACTION_HANDLER_ERROR command=" command.command " handler=" command.handler " error=" err.Message)
        return { ok: false, reason: "handler_error:" err.Message }
    }
}

; Click / Send hold: the two commands the replay runs through lib\ReplayInput.ahk instead of strategy_metadata.ini.
SLE_ParseInputCommand(line, lineNo, commandName) {
    if (commandName = "Click") {
        clickInfo := ReplayInputParseClick(line)
        if IsObject(clickInfo)
            return { type: "input", command: "Click", handler: "click", lineNo: lineNo, raw: line, x: clickInfo.x, y: clickInfo.y,
                button: clickInfo.button }
    } else if (commandName = "Send") {
        sendInfo := ReplayInputParseSend(line)
        if IsObject(sendInfo)
            return { type: "input", command: "Send", handler: "send_hold", lineNo: lineNo, raw: line, key: sendInfo.key,
                ms: sendInfo.ms }
    }
    return 0
}

SLE_ReplayInputHandlerRegistry() {
    static handlers := Map(
        "click", SLE_Input_click,
        "send_hold", SLE_Input_send_hold
    )
    return handlers
}

; Every input row of the command table has a callable handler, every handler has a table row, and the table agrees
; with strategy_metadata.ini about the metadata-backed commands.
SLE_ValidateReplayInputRegistry() {
    handlers := SLE_ReplayInputHandlerRegistry()
    rows := CommandCompatRows()
    inputRows := 0
    for row in rows {
        if (row.kind != "step" || row.replayKind != "input")
            continue
        inputRows++
        if (row.handler = "" || !handlers.Has(row.handler))
            throw Error("Input command " row.command " is missing its replay handler registration: " row.handler)
        handler := handlers[row.handler]
        if !HasMethod(handler)
            throw Error("Replay input handler is not callable: " row.handler)
        if (handler.MinParams > 7 || (!handler.IsVariadic && handler.MaxParams < 7))
            throw Error("Replay input handler cannot accept the dispatcher contract: " row.handler)
    }
    if (inputRows = 0 || inputRows != handlers.Count)
        throw Error("The input handler registry and the command table do not list the same commands.")
    metadata := SLE_MetadataRegistry()
    for row in rows {
        if (row.kind != "step" || row.replayKind != "metadata")
            continue
        action := StrategyMetadataFindAction(metadata, row.command)
        if (!IsObject(action) || action.replaySupport != "supported" || action.replayHandler != row.handler)
            throw Error("The command table and strategy_metadata.ini disagree about replaying " row.command)
    }
    for _, action in metadata.actions {
        if (action.replaySupport != "supported")
            continue
        row := CommandCompatFindRow(action.command)
        if (!IsObject(row) || !row.replay)
            throw Error("strategy_metadata.ini replays " action.command " but the command table does not.")
    }
    return inputRows
}

SLE_ExecuteInputCommand(root, hwnd, command, towers, replay, runtime, logPath) {
    handlers := SLE_ReplayInputHandlerRegistry()
    if !handlers.Has(command.handler)
        return { ok: false, reason: "registered_handler_missing:" command.handler }
    handler := handlers[command.handler]
    try return handler.Call(root, hwnd, command, towers, replay, runtime, logPath)
    catch as err {
        if (err is GameFocusError)
            throw err
        SLE_Log(logPath, "ACTION_HANDLER_ERROR command=" command.command " handler=" command.handler " error=" err.Message)
        return { ok: false, reason: "handler_error:" err.Message }
    }
}

SLE_Input_click(root, hwnd, command, towers, replay, runtime, logPath) {
    result := ReplayInputClick(hwnd, command.x, command.y, command.button)
    SLE_Log(logPath, "CLICK line=" command.lineNo " source=" command.x "," command.y " client=" result.x "," result.y
        " button=" command.button " ok=" (result.ok ? "1" : "0") " reason=" result.reason)
    return { ok: result.ok, reason: result.reason }
}

SLE_Input_send_hold(root, hwnd, command, towers, replay, runtime, logPath) {
    result := SLE_DropCameraSession("Send") ? ReplayInputSendHold(hwnd, command.key, command.ms) : { ok: false, reason: "session_locked" }
    SLE_Log(logPath, "SEND_HOLD line=" command.lineNo " key=" command.key " ms=" command.ms " ok=" (result.ok ? "1" : "0")
        " reason=" result.reason)
    return { ok: result.ok, reason: result.reason }
}

SLE_IsReplayTower(tower, replay, expectedName) {
    candidate := ""
    if (tower.slot >= 1 && tower.slot <= replay.requiredTowers.Length)
        candidate := replay.requiredTowers[tower.slot]
    if (candidate = "")
        candidate := RegExReplace(tower.id, "\d+$", "")
    ; The macro accepts the Evolved Enforcer as an Enforcer (lib\SpatialActions.ahk, RuntimeTowerType).
    if RegExMatch(Trim(candidate), "i)^Evolved\s*Enforcer$")
        candidate := "Enforcer"
    return StrategyMetadataNormalizeTower(candidate) = StrategyMetadataNormalizeTower(expectedName)
}

SLE_TowerMatchesActionProvider(tower, replay, metadata) {
    if (metadata.providerTower != "" && !SLE_IsReplayTower(tower, replay, metadata.providerTower))
        return false
    if (tower.level < metadata.providerMinLevel)
        return false
    if (metadata.providerPath > 0 && tower.path != metadata.providerPath)
        return false
    return true
}

SLE_FindActionProviders(towers, replay, metadata) {
    providers := []
    for towerId, tower in towers {
        if SLE_TowerMatchesActionProvider(tower, replay, metadata)
            providers.Push(towerId)
    }
    return providers
}

SLE_FindActionProvider(towers, replay, metadata) {
    providers := SLE_FindActionProviders(towers, replay, metadata)
    return providers.Length > 0 ? providers[1] : ""
}

SLE_ValidateVisualAbilityProvider(towers, replay, metadata, explicitId := "") {
    providers := SLE_FindActionProviders(towers, replay, metadata)
    if (providers.Length = 0)
        return { ok: false, reason: "registered_provider_not_placed", providers: providers }

    policy := metadata.HasProp("abilityProviderPolicy") ? metadata.abilityProviderPolicy : "any-ready"
    if (policy = "explicit-single") {
        foundExplicit := false
        for providerId in providers {
            if (providerId = explicitId) {
                foundExplicit := true
                break
            }
        }
        if !foundExplicit
            return { ok: false, reason: "explicit_provider_not_eligible", providers: providers }
        if (providers.Length != 1)
            return { ok: false, reason: "ambiguous_visual_provider", providers: providers }
    }
    return { ok: true, reason: "", providers: providers }
}

SLE_TryCloneDestination(root, hwnd, sourceId, sourceX, sourceY, baseX, baseY, logPath, action) {
    ; Clone has no safe way to pre-probe recovery offsets after placement mode
    ; begins. Use only the exact, pre-validated empty destination so an existing
    ; tower at a nearby offset can never masquerade as a new clone.
    targets := [[baseX, baseY]]
    for point in targets {
        px := point[1]
        py := point[2]
        if !SLE_WaitForSpatialRejectionClear(root, hwnd) {
            SpatialActionFail(action, "rejection_not_cleared")
            return { ok: false, x: px, y: py, reason: "rejection_not_cleared" }
        }
        destinationBefore := SLE_CapturePointEvidence(px, py)
        attempt := SpatialActionBeginAttempt(action, px, py)
        SLE_Log(logPath, "HACKER_CLONE_ATTEMPT_START source=" sourceId " attempt=" attempt.index " destination=" px
            "," py)
        GameMove(px, py, 0)
        Sleep(300)
        SpatialActionSelectDestination(action, attempt, "candidate=" px "," py)
        SLE_LogSpatialPhase(logPath, action, "attempt=" attempt.index)
        GameClick()
        SpatialActionWaitForSettle(action, "post_clone_settle")
        SLE_LogSpatialPhase(logPath, action, "attempt=" attempt.index)
        Sleep(750)
        WinGetClientPos(, , &clientW, &clientH, "ahk_id " hwnd)
        GameMove(Round(clientW * 0.18), Round(clientH * 0.36), 0)

        deadline := A_TickCount + 4200
        consecutive := 0
        bestDestinationDelta := 0
        rejection := ""
        panelOpened := false
        while (A_TickCount < deadline) {
            rejection := SLE_SpatialRejectionReason(root, hwnd)
            if (rejection != "")
                break
            if SLE_TowerPanelVisible(root, hwnd) {
                panelOpened := true
                break
            }
            destinationDelta := SLE_EvidenceDelta(destinationBefore, SLE_CapturePointEvidence(px, py))
            bestDestinationDelta := Max(bestDestinationDelta, destinationDelta)
            if (destinationDelta >= 5) {
                consecutive++
                if (consecutive >= 2)
                    break
            } else {
                consecutive := 0
            }
            Sleep(150)
        }

        if (rejection != "") {
            SpatialActionRejectAttempt(action, attempt, rejection)
            SLE_Log(logPath, "HACKER_CLONE_ATTEMPT_REJECTED source=" sourceId " attempt=" attempt.index
                " destination=" px "," py " reason=" rejection)
            continue
        }
        if panelOpened {
            SpatialActionRejectAttempt(action, attempt, "ordinary_tower_panel_opened")
            SLE_CloseTowerPanelIfOpen(root, hwnd)
            return { ok: false, x: px, y: py, reason: "ability_mode_not_entered" }
        }
        if (consecutive < 2) {
            SpatialActionVerifyAttempt(action, attempt, {
                destinationAccepted: false,
                destinationRegionChanged: bestDestinationDelta >= 5,
                destinationPanelConfirmed: false,
                sourcePanelConfirmed: false,
                explicitRejection: false
            })
            SLE_Log(logPath, "HACKER_CLONE_ATTEMPT_UNCONFIRMED source=" sourceId " attempt=" attempt.index
                " destinationDelta=" bestDestinationDelta " reason=destination_not_confirmed")
            return { ok: false, x: px, y: py, reason: "destination_not_confirmed" }
        }

        destinationPanel := SLE_ProbeReplayTowerAtPoint(root, hwnd, px, py)
        sourcePanel := SLE_ProbeReplayTowerAtPoint(root, hwnd, sourceX, sourceY)
        verified := SpatialActionVerifyAttempt(action, attempt, {
            destinationAccepted: true,
            destinationRegionChanged: bestDestinationDelta >= 5,
            destinationPanelConfirmed: destinationPanel,
            sourcePanelConfirmed: sourcePanel,
            explicitRejection: false
        })
        SLE_Log(logPath, "HACKER_CLONE_POSITIVE_VERIFY source=" sourceId " attempt=" attempt.index
            " destinationDelta=" bestDestinationDelta " destinationPanel=" destinationPanel " sourcePanel=" sourcePanel
            " confirmed=" verified)
        if verified
            return { ok: true, x: px, y: py, reason: "" }
        return { ok: false, x: px, y: py, reason: "destination_not_confirmed" }
    }

    SpatialActionFail(action, "destination_rejected")
    return { ok: false, x: baseX, y: baseY, reason: "destination_rejected" }
}

SLE_Action_clone_tower(root, hwnd, command, towers, replay, runtime, logPath) {
    if !towers.Has(command.sourceId)
        return { ok: false, reason: "clone_target_not_placed" }
    target := towers[command.sourceId]
    if SLE_IsReplayTower(target, replay, command.metadata.providerTower)
        return { ok: false, reason: "hacker_cannot_clone_hacker" }

    providerGuard := SLE_ValidateVisualAbilityProvider(towers, replay, command.metadata)
    if !providerGuard.ok
        return { ok: false, reason: providerGuard.reason }
    providerId := providerGuard.providers[1]
    if (command.waitMs > 0)
        Sleep(command.waitMs)

    ; raw: the macro uses these coordinates as they are (no sX / sY), so the replay does the same.
    point := SLE_ReplayPoint(command, "CloneTower", replay, hwnd)
    destinationX := point.x
    destinationY := point.y
    SLE_Log(logPath, "CLONE_COORDINATES rawDestination=" command.x "," command.y
        " scaledDestination=" destinationX "," destinationY " mode=" point.mode " source=" replay.width "x" replay.height)
    WinActivate("ahk_id " hwnd)
    if !WinWaitActive("ahk_id " hwnd, , 2.0)
        throw GameFocusError("roblox_not_active", "Roblox is not the active window and could not be focused; no input was sent.")

    action := SpatialActionBegin(command.metadata.kind, "HackerClone", providerId, command.sourceId)
    if !SLE_PrepareGlobalAbilityStack(root, hwnd, runtime, logPath, "HackerHologram")
        return { ok: false, reason: "ability_stack_not_available" }

    ; Let TDS' own Hologram target mode validate the target. Pre-opening the
    ; target's ordinary tower panel before activating Hologram was the brittle
    ; part of the old flow and caused clone_target_not_confirmed on valid towers.
    SpatialActionPrepare(action, "provider_target_registered_global_icon_flow")
    SLE_LogSpatialPhase(logPath, action, "provider=" providerId " target=" command.sourceId)

    readyHit := SLE_WaitForRegisteredAbilityIcon(root, hwnd, command.metadata, 95000, logPath, "HackerHologram")
    if !readyHit.found {
        SpatialActionFail(action, "ready_icon_not_found")
        return { ok: false, reason: "hologram_ready_icon_not_found" }
    }
    GameMove(readyHit.x, readyHit.y, 0)
    Sleep(100)
    modeBefore := SLE_CaptureSpatialCursorEvidence()
    if !SLE_ClickRegisteredAbilityHit(command.metadata, readyHit, logPath, "HackerHologram") {
        SpatialActionFail(action, "ready_icon_click_failed")
        return { ok: false, reason: "hologram_ready_icon_click_failed" }
    }
    SpatialActionActivate(action, "ready_icon_clicked")
    SLE_LogSpatialPhase(logPath, action, "activation=visual-global-icon")
    mode := SLE_WaitForSpatialModeTransition(root, hwnd, modeBefore, 1600)
    if SLE_ReplayMessageImage(root, hwnd, "hologram_tower_cooldown.png") {
        SpatialActionFail(action, "hologram_cooldown")
        return { ok: false, reason: "hologram_cooldown" }
    }
    if !SpatialActionConfirmAbilityMode(action, mode.ok, mode.panelOpened, "selection_ui_delta=" mode.delta)
        return { ok: false, reason: action.failureReason }
    SLE_MarkReplayAbility("hacker_clone_mode_confirmed")
    SLE_LogSpatialPhase(logPath, action, "uiDelta=" mode.delta)

    targetResult := SLE_SelectHologramTargetByHoverCue(root, hwnd, command.sourceId, target.x, target.y, action, logPath, 6200)
    if !targetResult.ok
        return { ok: false, reason: targetResult.reason }
    SpatialActionEnterDestinationMode(action, "clone_placement_mode_observed")
    SLE_LogSpatialPhase(logPath, action, "targetHit=" targetResult.x "," targetResult.y)

    result := SLE_TryCloneDestination(root, hwnd, command.sourceId, target.x, target.y, destinationX, destinationY,
        logPath, action)
    if !result.ok
        return { ok: false, reason: result.reason }
    if !SpatialActionCanCommitCoordinates(action)
        return { ok: false, reason: "positive_contract_not_satisfied" }
    SpatialActionMarkCoordinatesCommitted(action)
    SLE_Log(logPath, "CLONE_CONFIRMED line=" command.lineNo " provider=" providerId " target=" command.sourceId
        " destination=" result.x "," result.y)
    return { ok: true, reason: "" }
}

SLE_Action_brawler_reposition(root, hwnd, command, towers, replay, runtime, logPath) {
    if !towers.Has(command.sourceId)
        return { ok: false, reason: "source_tower_not_placed" }
    tower := towers[command.sourceId]
    if !SLE_TowerMatchesActionProvider(tower, replay, command.metadata)
        return { ok: false, reason: "source_does_not_match_registered_provider" }

    providerGuard := SLE_ValidateVisualAbilityProvider(towers, replay, command.metadata, command.sourceId)
    if !providerGuard.ok {
        SLE_Log(logPath, "BRAWLER_REPOSITION_FAILED source=" command.sourceId " reason=" providerGuard.reason
            " eligibleProviders=" providerGuard.providers.Length)
        return { ok: false, reason: providerGuard.reason }
    }

    ; raw: the macro uses these coordinates as they are (no sX / sY), so the replay does the same.
    point := SLE_ReplayPoint(command, "BrawlerReposition", replay, hwnd)
    destinationX := point.x
    destinationY := point.y
    SLE_Log(logPath, "BRAWLER_COORDINATES rawDestination=" command.x "," command.y
        " scaledDestination=" destinationX "," destinationY " mode=" point.mode " source=" replay.width "x" replay.height)
    WinActivate("ahk_id " hwnd)
    if !WinWaitActive("ahk_id " hwnd, , 2.0)
        throw GameFocusError("roblox_not_active", "Roblox is not the active window and could not be focused; no input was sent.")

    action := SpatialActionBegin(command.metadata.kind, "BrawlerReposition", command.sourceId, command.sourceId)
    oldBefore := SLE_CapturePointEvidence(tower.x, tower.y)
    if !SLE_PrepareGlobalAbilityStack(root, hwnd, runtime, logPath, "BrawlerReposition")
        return { ok: false, reason: "ability_stack_not_available" }

    ; The live UI exposes Reposition as a global ready card. Clicking the card
    ; is more reliable than reopening a compact 3D Brawler model just to send L.
    SpatialActionPrepare(action, "source_registered_global_icon_flow")
    SLE_LogSpatialPhase(logPath, action, "source=" command.sourceId)
    readyHit := SLE_WaitForRegisteredAbilityIcon(root, hwnd, command.metadata, 95000, logPath, "BrawlerReposition")
    if !readyHit.found {
        SpatialActionFail(action, "ready_icon_not_found")
        return { ok: false, reason: "reposition_ready_icon_not_found" }
    }
    GameMove(readyHit.x, readyHit.y, 0)
    Sleep(100)
    modeBefore := SLE_CaptureSpatialCursorEvidence()
    if !SLE_ClickRegisteredAbilityHit(command.metadata, readyHit, logPath, "BrawlerReposition") {
        SpatialActionFail(action, "ready_icon_click_failed")
        return { ok: false, reason: "reposition_ready_icon_click_failed" }
    }
    SpatialActionActivate(action, "ready_icon_clicked")
    SLE_LogSpatialPhase(logPath, action, "activation=visual-global-icon")
    mode := SLE_WaitForLocationModeTransition(root, hwnd, modeBefore, 1800)
    if SLE_ReplayMessageImage(root, hwnd, "reposition_cooldown.png") {
        SpatialActionFail(action, "reposition_cooldown")
        return { ok: false, reason: "reposition_cooldown" }
    }
    if !SpatialActionConfirmAbilityMode(action, mode.ok, mode.panelOpened, "location_ui_delta=" mode.delta)
        return { ok: false, reason: action.failureReason }
    SLE_MarkReplayAbility("brawler_reposition_mode_confirmed")
    SpatialActionSelectTarget(action, "source_bound_by_global_ability=" command.sourceId)
    SpatialActionConfirmTarget(action, true, false, false, "source_ability_card_accepted")
    SpatialActionEnterDestinationMode(action, "brawler_placement_mode_observed")
    SLE_LogSpatialPhase(logPath, action, "uiDelta=" mode.delta)

    result := SLE_TryRepositionDestination(root, hwnd, command.sourceId, tower.x, tower.y, destinationX,
        destinationY, oldBefore, logPath, "BRAWLER_REPOSITION", action)
    if !result.ok
        return { ok: false, reason: result.reason }
    if !SpatialActionCanCommitCoordinates(action)
        return { ok: false, reason: "positive_contract_not_satisfied" }
    SpatialActionMarkCoordinatesCommitted(action)
    tower.x := result.x
    tower.y := result.y
    towers[command.sourceId] := tower
    SLE_Log(logPath, "BRAWLER_REPOSITION_CONFIRMED line=" command.lineNo " source=" command.sourceId " destination=" result.x
        "," result.y)
    return { ok: true, reason: "" }
}

SLE_Action_pursuit_patrol(root, hwnd, command, towers, replay, runtime, logPath) {
    if !towers.Has(command.sourceId)
        return { ok: false, reason: "source_tower_not_placed" }
    tower := towers[command.sourceId]
    if !SLE_TowerMatchesActionProvider(tower, replay, command.metadata)
        return { ok: false, reason: "source_does_not_match_registered_provider" }

    providerGuard := SLE_ValidateVisualAbilityProvider(towers, replay, command.metadata, command.sourceId)
    if !providerGuard.ok {
        SLE_Log(logPath, "PURSUIT_PATROL_FAILED source=" command.sourceId " reason=" providerGuard.reason
            " eligibleProviders=" providerGuard.providers.Length)
        return { ok: false, reason: providerGuard.reason }
    }

    ; scaled with sX / sY, like the macro.
    point := SLE_ReplayPoint(command, "PursuitPatrol", replay, hwnd)
    destinationX := point.x
    destinationY := point.y
    SLE_Log(logPath, "PURSUIT_COORDINATES rawDestination=" command.x "," command.y
        " scaledDestination=" destinationX "," destinationY " mode=" point.mode " source=" replay.width "x" replay.height)
    WinActivate("ahk_id " hwnd)
    if !WinWaitActive("ahk_id " hwnd, , 2.0)
        throw GameFocusError("roblox_not_active", "Roblox is not the active window and could not be focused; no input was sent.")

    action := SpatialActionBegin(command.metadata.kind, "PursuitPatrol", command.sourceId, command.sourceId)
    if !SLE_PrepareGlobalAbilityStack(root, hwnd, runtime, logPath, "PursuitPatrol")
        return { ok: false, reason: "ability_stack_not_available" }

    ; Capture the destination with the cursor already parked there, then move to
    ; the ready card before taking the mode baseline. Cursor travel itself must
    ; never satisfy the location-mode transition.
    GameMove(destinationX, destinationY, 0)
    Sleep(180)
    destinationBefore := SLE_CapturePointEvidence(destinationX, destinationY, 60)

    SpatialActionPrepare(action, "source_registered_global_icon_flow")
    SLE_LogSpatialPhase(logPath, action, "source=" command.sourceId " destination=" destinationX "," destinationY)
    readyHit := SLE_WaitForRegisteredAbilityIcon(root, hwnd, command.metadata, 25000, logPath, "PursuitPatrol")
    if !readyHit.found
        return { ok: false, reason: "pursuit_patrol_cooldown_or_ready_icon_not_found" }
    GameMove(readyHit.x, readyHit.y, 0)
    Sleep(100)
    modeBefore := SLE_CaptureSpatialCursorEvidence()
    if !SLE_ClickRegisteredAbilityHit(command.metadata, readyHit, logPath, "PursuitPatrol")
        return { ok: false, reason: "pursuit_patrol_ready_icon_click_failed" }
    SpatialActionActivate(action, "ready_icon_clicked")
    SLE_LogSpatialPhase(logPath, action, "activation=visual-global-icon")
    mode := SLE_WaitForLocationModeTransition(root, hwnd, modeBefore, 1800)
    if !SpatialActionConfirmAbilityMode(action, mode.ok, mode.panelOpened, "location_ui_delta=" mode.delta)
        return { ok: false, reason: action.failureReason }
    SLE_MarkReplayAbility("pursuit_patrol_mode_confirmed")
    SLE_LogSpatialPhase(logPath, action, "uiDelta=" mode.delta " panelVisible=" mode.panelOpened)

    SpatialActionSelectTarget(action, "source_bound_by_global_ability=" command.sourceId)
    SpatialActionConfirmTarget(action, true, false, false, "pursuit_ability_card_accepted")
    SpatialActionEnterDestinationMode(action, "patrol_location_mode_observed")
    SLE_LogSpatialPhase(logPath, action)

    attempt := SpatialActionBeginAttempt(action, destinationX, destinationY)
    GameMove(destinationX, destinationY, 0)
    Sleep(250)
    SpatialActionSelectDestination(action, attempt, "patrol_destination=" destinationX "," destinationY)
    SLE_LogSpatialPhase(logPath, action, "attempt=" attempt.index)
    GameClick()
    SpatialActionWaitForSettle(action, "waiting_for_patrol_arrival_and_cooldown")
    SLE_LogSpatialPhase(logPath, action, "attempt=" attempt.index)
    Sleep(300)

    evidence := SLE_WaitForPursuitPatrolEvidence(root, hwnd, command.metadata, destinationX, destinationY,
        destinationBefore, 3600)
    if (evidence.rejection != "") {
        SpatialActionRejectAttempt(action, attempt, evidence.rejection)
        SpatialActionFail(action, evidence.rejection)
        return { ok: false, reason: evidence.rejection }
    }
    ; Like the macro: the evidence must hold on consecutive samples (evidence.ok). One positive sample, or a change seen
    ; on one sample and a delta on another, is not a confirmation.
    verified := evidence.ok && SpatialActionVerifyAttempt(action, attempt, {
        destinationAccepted: evidence.ok && evidence.readyChanged,
        destinationRegionChanged: evidence.ok && evidence.destinationDelta >= 5,
        abilityStateChanged: evidence.ok && evidence.readyChanged,
        explicitRejection: false
    })
    SLE_Log(logPath, "PURSUIT_PATROL_POSITIVE_VERIFY source=" command.sourceId " destination=" destinationX "," destinationY
        " destinationDelta=" evidence.destinationDelta " cooldownTransition=" evidence.readyChanged " confirmed=" verified)
    if !verified {
        SpatialActionFail(action, "destination_not_confirmed")
        return { ok: false, reason: "destination_not_confirmed" }
    }

    SLE_Log(logPath, "PURSUIT_PATROL_CONFIRMED line=" command.lineNo " source=" command.sourceId " destination="
        destinationX "," destinationY)
    return { ok: true, reason: "" }
}

SLE_Action_enforcer_reposition(root, hwnd, command, towers, replay, runtime, logPath) {
    return SLE_ExecuteEnforcerReposition(root, hwnd, command, towers, replay, runtime, logPath)
}

SLE_Action_activate_enforcer_van(root, hwnd, command, towers, replay, runtime, logPath) {
    return SLE_ExecuteEnforcerVan(root, hwnd, command, towers, replay, runtime, logPath)
}

SLE_ExecuteEnforcerReposition(root, hwnd, command, towers, replay, runtime, logPath) {
    if !towers.Has(command.sourceId) || !towers.Has(command.targetId) {
        SLE_Log(logPath, "ENFORCER_REPOSITION_FAILED line=" command.lineNo " reason=tower_not_placed source=" command.sourceId
            " target=" command.targetId)
        return { ok: false, reason: "source_or_target_not_placed" }
    }

    source := towers[command.sourceId]
    target := towers[command.targetId]
    if !SLE_TowerMatchesActionProvider(source, replay, command.metadata) {
        SLE_Log(logPath, "ENFORCER_REPOSITION_FAILED line=" command.lineNo " reason=source_not_top_path_level_5 source="
            command.sourceId " level=" source.level " path=" source.path)
        return { ok: false, reason: "source_not_top_path_level_5" }
    }
    providerGuard := SLE_ValidateVisualAbilityProvider(towers, replay, command.metadata, command.sourceId)
    if !providerGuard.ok {
        SLE_Log(logPath, "ENFORCER_REPOSITION_FAILED line=" command.lineNo " reason=" providerGuard.reason
            " eligibleProviders=" providerGuard.providers.Length)
        return { ok: false, reason: providerGuard.reason }
    }

    ; scaled with sX / sY, like the macro.
    point := SLE_ReplayPoint(command, "EnforcerReposition", replay, hwnd)
    destinationX := point.x
    destinationY := point.y
    SLE_Log(logPath, "ENFORCER_COORDINATES rawDestination=" command.x "," command.y
        " scaledDestination=" destinationX "," destinationY " mode=" point.mode " source=" replay.width "x" replay.height)
    WinActivate("ahk_id " hwnd)
    if !WinWaitActive("ahk_id " hwnd, , 2.0)
        throw GameFocusError("roblox_not_active", "Roblox is not the active window and could not be focused; no input was sent.")

    action := SpatialActionBegin(command.metadata.kind, "EnforcerReposition", command.sourceId, command.targetId)
    oldBefore := SLE_CapturePointEvidence(target.x, target.y)
    if !SLE_PrepareGlobalAbilityStack(root, hwnd, runtime, logPath, "EnforcerReposition") {
        SLE_Log(logPath, "ENFORCER_REPOSITION_FAILED line=" command.lineNo " reason=ability_stack_not_available")
        return { ok: false, reason: "ability_stack_not_available" }
    }

    ; The game itself highlights legal targets after the Helicopter card is
    ; clicked. Do not pre-open the target's ordinary tower menu; that was the
    ; source of target_not_confirmed_before_action on otherwise valid towers.
    SpatialActionPrepare(action, "provider_target_registered_global_icon_flow")
    SLE_LogSpatialPhase(logPath, action, "source=" command.sourceId " target=" command.targetId)
    readyHit := SLE_WaitForRegisteredAbilityIcon(root, hwnd, command.metadata, 95000, logPath, "EnforcerReposition")
    if !readyHit.found {
        SLE_Log(logPath, "ENFORCER_REPOSITION_FAILED line=" command.lineNo " reason=ability_icon_not_ready")
        return { ok: false, reason: "ability_icon_not_ready" }
    }
    GameMove(readyHit.x, readyHit.y, 0)
    Sleep(100)
    modeBefore := SLE_CaptureSpatialCursorEvidence()
    if !SLE_ClickRegisteredAbilityHit(command.metadata, readyHit, logPath, "EnforcerReposition")
        return { ok: false, reason: "ability_icon_click_failed" }
    SpatialActionActivate(action, "ready_icon_clicked")
    SLE_LogSpatialPhase(logPath, action, "activation=visual-global-icon")
    mode := SLE_WaitForSpatialModeTransition(root, hwnd, modeBefore, 1800)
    iconChanged := SLE_WaitForRegisteredAbilityIconChange(root, hwnd, command.metadata, 900)
    if !SpatialActionConfirmAbilityMode(action, mode.ok || iconChanged, mode.panelOpened,
        "target_mode_delta=" mode.delta "; ready_icon_state_changed=" iconChanged) {
        SLE_Log(logPath, "ENFORCER_REPOSITION_FAILED line=" command.lineNo " reason=" action.failureReason)
        return { ok: false, reason: action.failureReason }
    }
    SLE_MarkReplayAbility("enforcer_reposition_mode_confirmed")
    SLE_LogSpatialPhase(logPath, action, "uiDelta=" mode.delta " ready_icon_state_changed=" iconChanged)

    targetResult := SLE_SelectTrackedAbilityTarget(root, hwnd, command.targetId, target.x, target.y, action, logPath,
        "EnforcerRepositionTarget", 5200)
    if !targetResult.ok {
        SLE_Log(logPath, "ENFORCER_REPOSITION_FAILED line=" command.lineNo " reason=" targetResult.reason
            " target=" command.targetId)
        return { ok: false, reason: targetResult.reason }
    }
    SpatialActionEnterDestinationMode(action, "target_selection_accepted")
    SLE_LogSpatialPhase(logPath, action, "targetHit=" targetResult.x "," targetResult.y)

    result := SLE_TryRepositionDestination(root, hwnd, command.targetId, target.x, target.y, destinationX,
        destinationY, oldBefore, logPath, "ENFORCER_REPOSITION", action)
    if !result.ok {
        SLE_Log(logPath, "ENFORCER_REPOSITION_FAILED line=" command.lineNo " reason=" result.reason
            " destination=" destinationX "," destinationY)
        return { ok: false, reason: result.reason }
    }
    if !SpatialActionCanCommitCoordinates(action) {
        SLE_Log(logPath, "ENFORCER_REPOSITION_FAILED line=" command.lineNo " reason=positive_contract_not_satisfied")
        return { ok: false, reason: "positive_contract_not_satisfied" }
    }
    SpatialActionMarkCoordinatesCommitted(action)
    target.x := result.x
    target.y := result.y
    towers[command.targetId] := target
    SLE_Log(logPath, "ENFORCER_REPOSITIONED line=" command.lineNo " source=" command.sourceId " target=" command.targetId
        " destination=" result.x "," result.y)
    return { ok: true, reason: "" }
}

SLE_ReplayMessageImage(root, hwnd, fileName) {
    image := root "\\Resources\\" fileName
    if !FileExist(image)
        return false

    WinGetClientPos(, , &w, &h, "ahk_id " hwnd)
    x1 := Round(w * 0.2)
    y1 := Round(h * 0.18)
    x2 := Round(w * 0.7)
    y2 := Round(h * 0.3)
    try return ImageSearch(&fx, &fy, x1, y1, x2, y2, "*Trans000000 *50 " image)
    catch
        return false
}

SLE_ReplayEnforcerRepositionUnavailable(root, hwnd) {
    if SLE_ReplayMessageImage(root, hwnd, "helicopter_cooldown.png")
        return "cooldown"
    if SLE_ReplayMessageImage(root, hwnd, "helicopter_nocash.png")
        return "cash"
    if SLE_ReplayMessageImage(root, hwnd, "stunned.png")
        return "stunned"
    return ""
}

SLE_ReplayEnforcerVanUnavailable(root, hwnd) {
    if SLE_ReplayMessageImage(root, hwnd, "swat_cooldown.png")
        return "cooldown"
    if SLE_ReplayMessageImage(root, hwnd, "stunned.png")
        return "stunned"
    return ""
}

SLE_IsReplayEnforcer(tower, replay) {
    candidate := (tower.slot >= 1 && tower.slot <= replay.requiredTowers.Length)
        ? Trim(replay.requiredTowers[tower.slot]) : RegExReplace(tower.id, "\d+$", "")
    metadata := StrategyMetadataFindPathTower(SLE_MetadataRegistry(), candidate)
    return IsObject(metadata) && metadata.canonical = "Enforcer"
}


SLE_ExecuteEnforcerVan(root, hwnd, command, towers, replay, runtime, logPath) {
    providerGuard := SLE_ValidateVisualAbilityProvider(towers, replay, command.metadata)
    if !providerGuard.ok {
        SLE_Log(logPath, "ENFORCER_VAN_FAILED line=" command.lineNo " reason=" providerGuard.reason)
        return { ok: false, reason: providerGuard.reason }
    }
    sourceId := providerGuard.providers[1]

    if (command.waitMs > 0)
        Sleep(command.waitMs)
    WinActivate("ahk_id " hwnd)
    if !WinWaitActive("ahk_id " hwnd, , 2.0)
        throw GameFocusError("roblox_not_active", "Roblox is not the active window and could not be focused; no input was sent.")

    if !SLE_PrepareGlobalAbilityStack(root, hwnd, runtime, logPath, "SWATVan")
        return { ok: false, reason: "ability_stack_not_available" }

    ; SWAT Van is a global click-only ability. Keep keybind settings intact for
    ; manual users, but Replay never treats a key send as success evidence.
    loop 2 {
        if !SLE_ClickRegisteredAbilityIcon(root, hwnd, command.metadata, 95000, logPath, "SWATVan") {
            SLE_Log(logPath, "ENFORCER_VAN_FAILED line=" command.lineNo " reason=ready_icon_not_found")
            return { ok: false, reason: "ready_icon_not_found" }
        }

        if SLE_WaitForRegisteredAbilityIconChange(root, hwnd, command.metadata, 2200) {
            SLE_Log(logPath, "ENFORCER_VAN_CONFIRMED line=" command.lineNo " source=" sourceId
                " mode=global-icon waitMs=" command.waitMs " attempt=" A_Index)
            return { ok: true, reason: "" }
        }

        unavailable := SLE_ReplayEnforcerVanUnavailable(root, hwnd)
        if (unavailable != "") {
            SLE_Log(logPath, "ENFORCER_VAN_FAILED line=" command.lineNo " reason=" unavailable)
            return { ok: false, reason: unavailable }
        }
        Sleep(250)
    }

    SLE_Log(logPath, "ENFORCER_VAN_FAILED line=" command.lineNo " reason=ready_icon_state_unchanged")
    return { ok: false, reason: "ready_icon_state_unchanged" }
}

; UseAbility(Name [, x, y] [, wait]). The decisions are in lib\ReplayAbility.ahk; this connects them to the screen.
SLE_Action_use_ability(root, hwnd, command, towers, replay, runtime, logPath) {
    ability := command.ability
    label := ability.entry.id
    WinGetClientPos(, , &clientW, &clientH, "ahk_id " hwnd)
    point := ability.hasPoint ? SLE_ReplayPoint(command, "UseAbility", replay, hwnd) : { x: 0, y: 0 }
    check := ReplayAbilityCheck(ability, towers, replay.requiredTowers, runtime.settingsPath, point, clientW, clientH)
    if !check.ok {
        SLE_Log(logPath, "USE_ABILITY_FAILED line=" command.lineNo " ability=" label " reason=" check.reason " nothing was sent"
            . (check.reason = "ability_key_not_set" || check.reason = "ability_key_not_usable"
                ? " (fix this ability to a key in the TDS settings and enter the same key under Ability keys in Strategy Lab: "
                . ability.entry.keyName " in [Hotkeys])" : ""))
        return { ok: false, reason: check.reason }
    }

    game := {
        Wait: (ms) => Sleep(ms),
        Now: () => A_TickCount,
        Activate: () => SLE_FocusRobloxForAbility(hwnd),
        Prepare: () => SLE_PrepareGlobalAbilityStack(root, hwnd, runtime, logPath, label),
        Clear: (scope := "") => SLE_WaitForSpatialRejectionClear(root, hwnd, 5500, scope),
        Delta: (before, after) => SLE_EvidenceDelta(before, after),
        Stunned: () => SLE_ReplayMessageImage(root, hwnd, "stunned.png"),
        Rejection: (scope := "") => SLE_SpatialRejectionReason(root, hwnd, scope),
        Log: (text) => SLE_Log(logPath, "USE_ABILITY ability=" label " " text)
    }
    SLE_Log(logPath, "USE_ABILITY_BEGIN line=" command.lineNo " ability=" label " key=" check.key " waitMs=" ability.waitMs
        . (ability.hasPoint ? " source=" ability.x "," ability.y " client=" point.x "," point.y : " no point"))
    try result := ReplayAbilityRun(ability, check.key, runtime.cancelKey, point, game)
    finally SLE_MarkReplayUnknown("use_ability:" label)
    SLE_Log(logPath, "USE_ABILITY_" (result.ok ? "DONE" : "FAILED") " line=" command.lineNo " ability=" label " presses="
        result.presses " clicked=" (result.clicked ? "1" : "0") " reason=" result.reason
        . (result.reason = "key_sent_not_verified" ? " (the key was sent; the game shows nothing that proves it worked)" : ""))
    return { ok: result.ok, reason: result.reason }
}

SLE_FocusRobloxForAbility(hwnd) {
    WinActivate("ahk_id " hwnd)
    if !WinWaitActive("ahk_id " hwnd, , 2.0)
        throw GameFocusError("roblox_not_active", "Roblox is not the active window and could not be focused; no input was sent.")
}

SLE_SiblingPath(path, fileName) {
    SplitPath(path, , &dir)
    return dir "\" fileName
}

SLE_Join(items, separator := ", ") {
    result := ""
    for index, item in items
        result .= (index > 1 ? separator : "") item
    return result
}

SLE_RunParserContractSelfTest() {
    supportedCount := SLE_ValidateReplayHandlerRegistry()
    handlers := SLE_ReplayHandlerRegistry()
    if (supportedCount != handlers.Count)
        throw Error("expected supported metadata and replay registry counts to match, got " supportedCount "/"
            handlers.Count)

    fixturePath := A_Temp "\strategy-lab-replay-contract-" A_TickCount ".strat"
    fixture := "[Settings]`n"
        . "map=Dead Ahead`n"
        . "requiredTowers=Hacker, Brawler, Enforcer, Juggernaut`n`n"
        . "[DO NOT EDIT]`n"
        . "width=1920`n"
        . "height=1080`n`n"
        . "[Steps]`n"
        . "SpawnTower(900, 320, 1, Hack1)`n"
        . "SpawnTower(960, 320, 2, Brawl1)`n"
        . "SpawnTower(1047, 320, 3, EnfTop)`n"
        . "SpawnTower(1092, 541, 4, Jug1)`n"
        . "SpawnTower(1156, 347, 3, EnfBottom)`n"
        . "UpgradeTower(Hack1, false, 3)`n"
        . "CloneTower(Jug1, 850, 600, 4000)`n"
        . "BrawlerReposition(Brawl1, 900, 600)`n"
        . "UpgradeTower(EnfTop, false, 5, 1, 5)`n"
        . "UpgradeTower(EnfBottom, false, 5, 2, 5)`n"
        . "Sleep(1000)`n"
        . "EnforcerReposition(EnfTop, Jug1, 1211, 537)`n"
        . "Sleep(1200)`n"
        . "ActivateEnforcerVan(891)`n"
        . "Click(500, 510)`n"
        . "ActivateRaiseTheDead(1000)`n"
        . "------------------------ ( end )`n"
        . "Send(`"w`", hold:=300)`n"
        . "Timescale=2x`n"
        . "Send(`"w`")`n"
    try {
        FileAppend(fixture, fixturePath, "UTF-8")
        replay := SLE_ParseReplay(fixturePath)
        if (replay.steps.Length != 5)
            throw Error("expected 5 placements, got " replay.steps.Length)
        if (replay.commands.Length != 16)
            throw Error("expected 16 ordered supported commands, got " replay.commands.Length)
        if (replay.requestedUpgrades != 13)
            throw Error("expected 13 requested upgrades, got " replay.requestedUpgrades)
        if (replay.actionCount != 6 || replay.actionTotal != 7)
            throw Error("expected 6/7 supported/total actions, got " replay.actionCount "/" replay.actionTotal)
        if (replay.ignored.Length != 3)
            throw Error("expected 3 skipped lines, got " replay.ignored.Length)
        if (replay.ignored[1].class != "macro_only" || replay.ignored[2].class != "macro_only"
            || replay.ignored[3].class != "ignored_by_macro")
            throw Error("skipped lines were not classified as macro_only / macro_only / ignored_by_macro")
        if (replay.commands[15].type != "input" || replay.commands[15].handler != "click" || replay.commands[15].x != 500
            || replay.commands[15].button != "Left")
            throw Error("Click contract was not preserved")
        if (replay.commands[16].type != "input" || replay.commands[16].handler != "send_hold" || replay.commands[16].key != "w"
            || replay.commands[16].ms != 300)
            throw Error("Send hold contract was not preserved")
        if (ReplayRun.DecideFinal(0, replay.ignored).reason != "steps_skipped")
            throw Error("omitted lines must end the run as partial")
        if (replay.commands[6].type != "upgrade" || replay.commands[6].id != "Hack1" || replay.commands[6].amount != 3)
            throw Error("Hacker ability-provider upgrade contract was not preserved")
        if (replay.commands[7].type != "action" || replay.commands[7].sourceId != "Jug1")
            throw Error("Clone target contract was not preserved")
        if (replay.commands[9].type != "upgrade" || replay.commands[9].amount != 5 || replay.commands[9].path != 1
            || replay.commands[9].pathLevel != 5)
            throw Error("top-path grouped upgrade contract was not preserved")
        if (replay.commands[10].type != "upgrade" || replay.commands[10].amount != 5 || replay.commands[10].path != 2
            || replay.commands[10].pathLevel != 5)
            throw Error("bottom-path grouped upgrade contract was not preserved")
        if (replay.commands[12].type != "action" || replay.commands[12].handler != "enforcer_reposition"
            || replay.commands[12].sourceId != "EnfTop" || replay.commands[12].targetId != "Jug1"
            || replay.commands[12].x != 1211 || replay.commands[12].y != 537)
            throw Error("Enforcer reposition contract was not preserved")
        if (replay.commands[14].type != "action" || replay.commands[14].handler != "activate_enforcer_van"
            || replay.commands[14].waitMs != 891)
            throw Error("Enforcer Van wait contract was not preserved")
    } finally {
        try FileDelete(fixturePath)
    }
}

; The runner reads the steps with the macro's own table (lib\CommandCompat.ahk): a commented command the macro runs, a line
; with a space before the parenthesis, and a BOM in front of [Settings] must all come out as the macro sees them.
SLE_RunParserTableSelfTest() {
    body := "[Settings]`n"
        . "moveEnabled=true`n"
        . "moveDirection=S`n"
        . "moveDuration=1000`n"
        . "map=Dead Ahead`n"
        . "[DO NOT EDIT]`n"
        . "width=1920`n"
        . "height=1080`n`n"
        . "[Steps]`n"
        . "SpawnTower(900, 320, 1, Hack1)`n"
        . "`; UpgradeTower(Hack1, false, 2)`n"
        . "Sleep(500) `; wait`n"
        . "EnforcerReposition (EnfTop, Hack1, 1211, 537)`n"
        . "UpgradeTower(Hack1)`n"
    plain := A_Temp "\strategy-lab-table-" A_TickCount ".strat"
    withBom := A_Temp "\strategy-lab-table-bom-" A_TickCount ".strat"
    try {
        FileAppend(body, plain, "UTF-8-RAW")
        FileAppend(body, withBom, "UTF-8")
        replay := SLE_ParseReplay(plain)
        if (replay.commands.Length != 5)
            throw Error("table fixture: expected 5 commands, got " replay.commands.Length)
        if (replay.commands[2].type != "upgrade" || replay.commands[2].amount != 2 || replay.commands[2].lineNo != 12)
            throw Error("a commented UpgradeTower the macro runs must be one of the commands (line 12)")
        if (replay.commands[3].type != "sleep" || replay.commands[3].ms != 500)
            throw Error("Sleep with a trailing comment must be read")
        if (replay.commands[4].type != "action" || replay.commands[4].handler != "enforcer_reposition" || replay.commands[4].x != 1211)
            throw Error("EnforcerReposition with a space before the parenthesis must be read like the macro does")
        if (replay.commands[5].type != "upgrade" || replay.commands[5].amount != 1 || replay.commands[5].pathLevelGiven)
            throw Error("UpgradeTower without a path level keeps the default (pathLevelGiven false)")
        if (replay.warnings.Length != 1 || replay.warnings[1].lineNo != 12 || replay.warnings[1].warning != "commented_command_runs")
            throw Error("the commented command must leave a warning, got " replay.warnings.Length)
        if (replay.move.moveKey != "S1000")
            throw Error("movement of a file without BOM: expected S1000, got " replay.move.moveKey)
        if (SLE_ParseReplay(withBom).move.moveKey != "nomove")
            throw Error("a BOM in front of [Settings] hides the movement from the macro: expected nomove")
    } finally {
        try FileDelete(plain)
        try FileDelete(withBom)
    }
}

; UseAbility goes through the same table and registry as the rest, and its numbers keep the macro's meaning.
SLE_RunParserAbilitySelfTest() {
    fixturePath := A_Temp "\strategy-lab-ability-" A_TickCount ".strat"
    body := "[Settings]`n"
        . "requiredTowers=Military Base, Commander`n"
        . "[Steps]`n"
        . "SpawnTower(900, 320, 1, Base1)`n"
        . "UseAbility(Airstrike, 760, 300)`n"
        . "UseAbility(Airstrike, 761, 301, 2500) `; second one`n"
        . "UseAbility(CallToArms, 1500)`n"
        . "UseAbility(CallToArms)`n"
        . "UseAbility(Airstrike)`n"
        . "UseAbility(CallToArms, 1, 2)`n"
        . "UseAbility(Unknown, 1, 2)`n"
    try {
        FileAppend(body, fixturePath, "UTF-8-RAW")
        replay := SLE_ParseReplay(fixturePath)
        if (replay.commands.Length != 5 || replay.actionCount != 4)
            throw Error("ability fixture: expected 5 commands and 4 actions, got " replay.commands.Length "/" replay.actionCount)
        if (replay.ignored.Length != 3)
            throw Error("ability fixture: expected 3 malformed lines, got " replay.ignored.Length)
        for item in replay.ignored {
            if (item.class != "ignored_by_macro")
                throw Error("ability fixture: line " item.lineNo " must be ignored_by_macro, got " item.class)
        }
        expected := [[760, 300, 0, true], [761, 301, 2500, true], [0, 0, 1500, false], [0, 0, 0, false]]
        for index, want in expected {
            command := replay.commands[index + 1]
            if (command.type != "action" || command.handler != "use_ability" || command.x != want[1] || command.y != want[2]
                || command.waitMs != want[3] || command.ability.hasPoint != want[4])
                throw Error("ability fixture: step " index " was not read as the macro reads it")
        }
    } finally {
        try FileDelete(fixturePath)
    }
}

ShowDebugConsole() {
    global DebugConsole, OverlayHWND, OverlayBitmap, OverlayGraphics, OverlayPicHWND
    global OverlayX, OverlayY, OverlayWidth, OverlayHeight

    if (DebugConsole != "1" && DebugConsole != 1) {
        return
    }
    if (OverlayHWND && WinExist("ahk_id " OverlayHWND)) {
        return
    }

    OverlayWidth := Round(A_ScreenWidth * 0.26)
    OverlayHeight := Round(A_ScreenHeight * 0.185)
    OverlayX := Round(A_ScreenWidth * 0.73)
    OverlayY := Round(A_ScreenHeight * 0.76)

    og := Gui("+AlwaysOnTop +ToolWindow -Caption +E0x20 +E0x08000000 +E0x00000008 +LastFound")
    og.BackColor := "000000"
    og.Title := "DebugOverlay"

    global OverlayPicCtrl := og.Add("Picture", "x0 y0 w" OverlayWidth " h" OverlayHeight " +0xE")
    OverlayPicHWND := OverlayPicCtrl.Hwnd
    OverlayHWND := og.Hwnd

    og.Show("x" OverlayX " y" OverlayY " w" OverlayWidth " h" OverlayHeight " NA")

    WinSetTransColor("0x000000", "ahk_id " OverlayHWND)

    OverlayBitmap := Gdip_CreateBitmap(OverlayWidth, OverlayHeight)
    OverlayGraphics := Gdip_GraphicsFromImage(OverlayBitmap)
    Gdip_SetSmoothingMode(OverlayGraphics, 4)
}

DebugOverlayHitTest(wParam, lParam, msg, hwnd) {
    global OverlayHWND
    if (hwnd = OverlayHWND)
        return -1
}

HideDebugConsole() {
    global OverlayHWND, OverlayBitmap, OverlayGraphics, OverlayPicHWND

    if (OverlayGraphics) {
        Gdip_DeleteGraphics(OverlayGraphics)
        OverlayGraphics := 0
    }
    if (OverlayBitmap) {
        Gdip_DisposeImage(OverlayBitmap)
        OverlayBitmap := 0
    }
    if (OverlayHWND) {
        try {
            GuiFromHwnd(OverlayHWND).Destroy()
        } catch {
            try WinClose("ahk_id " OverlayHWND)
        }
    }
    OverlayHWND := 0
    OverlayPicHWND := 0
}

UpdateOverlay() {
    global OverlayBitmap, OverlayGraphics, OverlayPicHWND, LogLines, OverlayWidth, OverlayHeight
    if (!OverlayGraphics) {
        return
    }

    if (IsSet(OverlayGraphics) && OverlayGraphics) {
        if (OverlayGraphics != 0 && OverlayGraphics != "") {
            try {
                Gdip_GraphicsClear(OverlayGraphics, 0x00000000)
            } catch Error as err {
                OverlayGraphics := 0
                return
            }
        }
    }

    fontSize := 12
    fontName := "Consolas", style := 1
    textColor := 0xFFFFFFFF

    hFamilyOverlay := Gdip_FontFamilyCreate(fontName)
    hFontOverlay := Gdip_FontCreate(hFamilyOverlay, fontSize, style)
    hFormatOverlay := Gdip_StringFormatCreate(0x0000)

    if (!hFormatOverlay || !hFontOverlay || !hFamilyOverlay) {
        if (hFormatOverlay)
            Gdip_DeleteStringFormat(hFormatOverlay)
        if (hFontOverlay)
            Gdip_DeleteFont(hFontOverlay)
        if (hFamilyOverlay)
            Gdip_DeleteFontFamily(hFamilyOverlay)
        return
    }

    try {
        Gdip_SetStringFormatAlign(hFormatOverlay, 0)
    } catch {
        Gdip_DeleteStringFormat(hFormatOverlay)
        Gdip_DeleteFont(hFontOverlay)
        Gdip_DeleteFontFamily(hFamilyOverlay)
        return
    }

    pBrushTextOverlay := Gdip_BrushCreateSolid(textColor)
    pBrushBgOverlay := Gdip_BrushCreateSolid(0xAA000000)

    if (!pBrushTextOverlay || !pBrushBgOverlay) {
        if (pBrushTextOverlay)
            Gdip_DeleteBrush(pBrushTextOverlay)
        if (pBrushBgOverlay)
            Gdip_DeleteBrush(pBrushBgOverlay)
        Gdip_DeleteStringFormat(hFormatOverlay)
        Gdip_DeleteFont(hFontOverlay)
        Gdip_DeleteFontFamily(hFamilyOverlay)
        return
    }

    maxLines := Floor(OverlayHeight / (fontSize * 1.4))
    startIndex := Max(1, LogLines.Length - maxLines + 1)
    yPos := 5, maxWidth := OverlayWidth - 20

    wrappedLines := []
    loop maxLines {
        idx := startIndex + A_Index - 1
        if (idx > LogLines.Length)
            break
        line := LogLines[idx]
        while (StrLen(line) > 0) {
            if (StrLen(line) * fontSize * 0.6 <= maxWidth) {
                wrappedLines.Push(line)
                break
            }
            cutPos := Floor(maxWidth / (fontSize * 0.6))
            wrappedLines.Push(SubStr(line, 1, cutPos))
            line := SubStr(line, cutPos + 1)
        }
    }
    while (wrappedLines.Length > maxLines)
        wrappedLines.RemoveAt(1)

    for i, line in wrappedLines {
        Gdip_FillRectangle(OverlayGraphics, pBrushBgOverlay, 5, yPos, OverlayWidth - 10, fontSize * 1.4)
        CreateRectF(&RC, 5, yPos, OverlayWidth - 5, fontSize * 1.4)
        try {
            Gdip_DrawString(OverlayGraphics, line, hFontOverlay, hFormatOverlay, pBrushTextOverlay, &RC)
        }
        yPos += fontSize * 1.4
    }

    Gdip_DeleteBrush(pBrushTextOverlay)
    Gdip_DeleteBrush(pBrushBgOverlay)
    Gdip_DeleteStringFormat(hFormatOverlay)
    Gdip_DeleteFont(hFontOverlay)
    Gdip_DeleteFontFamily(hFamilyOverlay)

    if (IsSet(OverlayBitmap) && OverlayBitmap) {
        try {
            hBitmap := Gdip_CreateHBITMAPFromBitmap(OverlayBitmap)
            SetImage(OverlayPicHWND, hBitmap)
            DeleteObject(hBitmap)
        }
    }
}

LogToConsole(text, SendWebhookInstantly := false, flush := true) {
    global LogLines, OverlayHWND

    time := FormatTime(, "HH:mm:ss")
    formattedText := "[" time "] " text
    LogLines.Push(formattedText)
    while (LogLines.Length > 500)
        LogLines.RemoveAt(1)

    if (OverlayHWND && WinExist("ahk_id " OverlayHWND))
        UpdateOverlay()
}

SLE_CleanupGdip(*) {
    global SLE_GdipToken
    HideDebugConsole()
    if (SLE_GdipToken) {
        Gdip_Shutdown(SLE_GdipToken)
        SLE_GdipToken := 0
    }
}

SLE_Log(path, text) {
    try FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") " " text "`n", path, "UTF-8")
    LogToConsole(text)
}
