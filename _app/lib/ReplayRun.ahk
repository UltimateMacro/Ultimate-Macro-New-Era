; Status file of ONE Sandbox replay run, shared by the host (naming, pruning, terminal states) and the runner
; (writing). One run = one file: replay-status-<runId>.ini next to replay-current.strat. A reader can therefore never
; mistake the result of a previous execution for the current one.
;
; The runner writes only the states it can know about: launching/running while alive and ONE terminal state:
;   success, partial, failed, cancelled, refused. The first terminal state wins (Finish is idempotent).
; "crashed" (process gone while the file is not terminal) is deduced and written by the host (Settle), never by the runner.
; No dependency on any other file.

class ReplayRun {
    static StatusPath := ""
    static RunId := ""
    static Finished := false
    static State := ""
    static OnRelease := 0      ; callable run before the runner exits (releases held keys and buttons)
    static OnFinish := 0       ; callable(state, reason) run once, before the terminal state is written (closes the action in progress)
    static ShowDialogs := true
    static Written := false    ; the terminal state is on disk
    static Pending := 0        ; { state, reason, message } of a terminal state that could not be written yet
    static Pause := ReplayRunSleep   ; waits between write attempts; replaceable by tests
    static WriteAttempts := 3

    static Reset() {
        ReplayRun.StatusPath := ""
        ReplayRun.RunId := ""
        ReplayRun.Finished := false
        ReplayRun.State := ""
        ReplayRun.OnRelease := 0
        ReplayRun.OnFinish := 0
        ReplayRun.ShowDialogs := true
        ReplayRun.Written := false
        ReplayRun.Pending := 0
        ReplayRun.Pause := ReplayRunSleep
    }

    static Init(statusPath, runId := "") {
        ReplayRun.StatusPath := statusPath
        ReplayRun.RunId := ReplayRun.SanitizeId(runId)
    }

    ; Only letters, digits, "_" and "-", at most 40 characters: safe inside a file name and a command line.
    static SanitizeId(value) {
        id := RegExReplace(String(value), "[^A-Za-z0-9_-]", "")
        return SubStr(id, 1, 40)
    }

    static StatusFileName(runId := "") {
        id := ReplayRun.SanitizeId(runId)
        return id = "" ? "replay-status.ini" : "replay-status-" id ".ini"
    }

    static StatusPathFor(stratPath, runId := "") {
        SplitPath(stratPath, , &dir)
        return dir "\" ReplayRun.StatusFileName(runId)
    }

    ; One run, its own strat, status file and log: two launches never share a file. Without a run id the classic names.
    static StratPathFor(dir, runId := "") {
        id := ReplayRun.SanitizeId(runId)
        return dir "\" (id = "" ? "replay-current.strat" : "replay-current-" id ".strat")
    }

    static LogPathFor(stratPath, runId := "") {
        SplitPath(stratPath, , &dir)
        id := ReplayRun.SanitizeId(runId)
        return dir "\" (id = "" ? "replay.log" : "replay-" id ".log")
    }

    ; Why an uncaught error ends the run: an error that carries its own reason (GameFocusError) keeps it; a window command
    ; on a Roblox that is gone (TargetError) is roblox_closed; anything else is runtime_error.
    static FailureReason(err) {
        if !IsObject(err)
            return "runtime_error"
        if (err is TargetError)
            return "roblox_closed"
        if (err.HasProp("reason") && ReplayRun.Slug(err.reason) != "")
            return ReplayRun.Slug(err.reason)
        return "runtime_error"
    }

    static IsTerminal(state) {
        for item in ["success", "partial", "failed", "cancelled", "refused", "crashed"] {
            if (state = item)
                return true
        }
        return false
    }

    static Slug(text) {
        slug := StrLower(Trim(String(text)))
        slug := RegExReplace(slug, "[^a-z0-9]+", "_")
        return Trim(slug, "_")
    }

    static OneLine(text, maxLen := 300) {
        line := Trim(RegExReplace(String(text), "[\r\n\t]+", " "))
        return SubStr(line, 1, maxLen)
    }

    ; Writes a non terminal state (launching, running). Terminal states only go through Finish.
    static SetState(state) {
        if (ReplayRun.IsTerminal(state) || ReplayRun.StatusPath = "")
            return false
        try {
            if (ReplayRun.RunId != "")
                IniWrite(ReplayRun.RunId, ReplayRun.StatusPath, "Replay", "RunId")
            IniWrite(state, ReplayRun.StatusPath, "Replay", "State")
            return true
        } catch {
            return false
        }
    }

    ; Closes the run with a terminal state. true only for the call that closed it; later calls change nothing.
    ; State is written last so a reader that sees a terminal state also sees its reason and message.
    static Finish(state, reason := "", message := "") {
        if ReplayRun.Finished
            return false
        if !(state = "success" || state = "partial" || state = "failed" || state = "cancelled" || state = "refused")
            return false
        ReplayRun.Finished := true
        ReplayRun.State := state
        if ReplayRun.OnFinish
            try ReplayRun.OnFinish.Call(state, reason)
        if (ReplayRun.StatusPath = "")
            return true
        ReplayRun.Pending := { state: state, reason: reason, message: message }
        ReplayRun.FlushTerminal()
        return true
    }

    ; Writes the terminal state, retrying a few times (antivirus or OneDrive can hold the file for a moment). What still
    ; fails stays pending: OnExit calls this again. Never throws. true = the state is on disk.
    static FlushTerminal() {
        if ReplayRun.Written
            return true
        p := ReplayRun.Pending
        if !IsObject(p) || ReplayRun.StatusPath = ""
            return false
        attempt := 1
        while (attempt <= ReplayRun.WriteAttempts) {
            if ReplayRun.WriteTerminal(ReplayRun.StatusPath, ReplayRun.RunId, p.state, p.reason, p.message) {
                ReplayRun.Written := true
                ReplayRun.Pending := 0
                return true
            }
            if (attempt < ReplayRun.WriteAttempts)
                try ReplayRun.Pause.Call(100 * attempt)
            attempt += 1
        }
        return false
    }

    ; The final state of a run that executed every command it could. failureCount: supported commands that failed.
    ; skipped: lines the run omitted ([{ lineNo, text, class, reason }]: class "macro_only" or "ignored_by_macro").
    ; Failures win over omissions; either one makes the run "partial". Pure: no file, no state.
    static DecideFinal(failureCount, skipped) {
        omitted := skipped.Length
        notReplayed := 0
        ignored := 0
        for item in skipped {
            if (item.class = "macro_only")
                notReplayed += 1
            else if (item.class = "ignored_by_macro")
                ignored += 1
        }
        lines := omitted " line" (omitted = 1 ? "" : "s")
        split := (notReplayed > 0 || ignored > 0) ? " (" notReplayed " not replayed in Sandbox, " ignored " ignored by the macro)" : ""
        if (failureCount > 0) {
            message := failureCount " supported command(s) failed; see the replay log."
            if (omitted > 0)
                message .= " " lines " also skipped" split "."
            return { state: "partial", reason: "commands_failed", message: message }
        }
        if (omitted > 0) {
            return { state: "partial", reason: "steps_skipped",
                message: lines " skipped" split ": the replay did not run them; see the skipped list." }
        }
        return { state: "success", reason: "", message: "" }
    }

    ; Writes the omitted lines to the status file ([Skipped]); an empty list clears an older one. Never throws.
    static WriteSkipped(path, skipped) {
        try {
            try IniDelete(path, "Skipped")
            IniWrite(skipped.Length, path, "Skipped", "Count")
            for index, item in skipped {
                IniWrite(item.lineNo, path, "Skipped", "Line" index)
                IniWrite(ReplayRun.OneLine(item.text, 100), path, "Skipped", "Text" index)
                IniWrite(item.class, path, "Skipped", "Class" index)
                IniWrite(ReplayRun.Slug(item.reason), path, "Skipped", "Reason" index)
            }
            return true
        } catch {
            return false
        }
    }

    ; The actual file write (reason, message and time first, State last). Never throws. Critical: a timer that settles the same
    ; run half way would leave the state of one and the reason of the other.
    static WriteTerminal(path, runId, state, reason := "", message := "") {
        previous := Critical("On")
        try {
            if (runId != "")
                IniWrite(runId, path, "Replay", "RunId")
            IniWrite(ReplayRun.Slug(reason), path, "Replay", "Reason")
            IniWrite(ReplayRun.OneLine(message), path, "Replay", "Message")
            IniWrite(FormatTime(, "yyyy-MM-dd HH:mm:ss"), path, "Replay", "FinishedAt")
            IniWrite(state, path, "Replay", "State")
            return true
        } catch {
            return false
        } finally {
            Critical(previous)
        }
    }

    ; Reads a status file into plain data. A missing or unreadable file reads as an empty status (state "").
    static ReadStatus(path) {
        info := { state: "", runId: "", reason: "", message: "", total: 0, actionTotal: 0, steps: [], actions: [], skipped: [] }
        if (path = "" || !FileExist(path))
            return info
        try {
            info.state := IniRead(path, "Replay", "State", "")
            info.runId := IniRead(path, "Replay", "RunId", "")
            info.reason := IniRead(path, "Replay", "Reason", "")
            info.message := IniRead(path, "Replay", "Message", "")
            info.total := Integer(IniRead(path, "Replay", "Total", "0"))
            info.actionTotal := Integer(IniRead(path, "Replay", "ActionTotal", "0"))
            index := 1
            while (index <= info.total) {
                info.steps.Push({ id: IniRead(path, "Steps", "ID" index, ""), status: IniRead(path, "Steps", "Status" index, "pending") })
                index += 1
            }
            index := 1
            while (index <= info.actionTotal) {
                info.actions.Push({
                    lineNo: Integer(IniRead(path, "Actions", "Line" index, "0")),
                    command: IniRead(path, "Actions", "Command" index, ""),
                    status: IniRead(path, "Actions", "Status" index, "pending"),
                    reason: IniRead(path, "Actions", "Reason" index, "")
                })
                index += 1
            }
            skippedCount := Integer(IniRead(path, "Skipped", "Count", "0"))
            index := 1
            while (index <= skippedCount) {
                info.skipped.Push({
                    lineNo: Integer(IniRead(path, "Skipped", "Line" index, "0")),
                    text: IniRead(path, "Skipped", "Text" index, ""),
                    class: IniRead(path, "Skipped", "Class" index, ""),
                    reason: IniRead(path, "Skipped", "Reason" index, "")
                })
                index += 1
            }
        }
        return info
    }

    ; What the host reports for a run. isAlive: callable, true while the runner process is the same live process.
    ; The liveness is checked BEFORE the file is read, so a terminal state written just before the process ended is
    ; never lost; if the process is gone and the file is still not terminal, the host calls it "crashed".
    ;
    ; A file that reads empty or not yet terminal right after the process ended can be a write in flight or a file the
    ; antivirus holds for a moment, so a dead runner is only "crashed" after `retries` more looks, gapMs apart.
    ; reader(path) replaces ReadStatus in tests.
    static Settle(path, isAlive, retries := 3, gapMs := 100, reader := 0) {
        alive := isAlive.Call()
        info := reader ? reader.Call(path) : ReplayRun.ReadStatus(path)
        if (alive || ReplayRun.IsTerminal(info.state))
            return info
        loop retries {
            if (gapMs > 0)
                Sleep(gapMs)
            info := reader ? reader.Call(path) : ReplayRun.ReadStatus(path)
            if ReplayRun.IsTerminal(info.state)
                return info
        }
        return ReplayRun.Crash(path, info)
    }

    ; Turns info into "crashed" and writes it to the file of the run, so it is still known when nobody polls any more. The
    ; file is looked at once more with no other thread in between: a terminal state that arrived meanwhile stays and is the
    ; answer. A file that is gone is not made again.
    static Crash(path, info) {
        previous := Critical("On")
        try {
            latest := ReplayRun.ReadStatus(path)
            if ReplayRun.IsTerminal(latest.state)
                return latest
            info.state := "crashed"
            info.reason := "runner_exited"
            info.message := "The replay runner ended without reporting a result."
            if FileExist(path)
                ReplayRun.WriteTerminal(path, info.runId, info.state, info.reason, info.message)
            return info
        } finally {
            Critical(previous)
        }
    }

    ; Keeps the newest `keep` replay-status-*.ini files of dir (plus protectedPath) and deletes the rest.
    ; Only that file pattern: never a .strat, never the classic replay-status.ini. Returns how many it deleted.
    static Prune(dir, keep := 10, protectedPath := "") {
        if !DirExist(dir)
            return 0
        listing := ""
        loop files, dir "\replay-status-*.ini"
            listing .= FileGetTime(A_LoopFilePath, "M") "|" A_LoopFilePath "`n"
        listing := RTrim(listing, "`n")
        if (listing = "")
            return 0
        listing := Sort(listing, "R")
        removed := 0
        index := 0
        for line in StrSplit(listing, "`n") {
            index += 1
            if (index <= keep)
                continue
            path := SubStr(line, InStr(line, "|") + 1)
            if (protectedPath != "" && path = protectedPath)
                continue
            try {
                FileDelete(path)
            } catch {
                continue      ; a run whose status stays keeps its strat and its log: a later Prune takes the three
            }
            removed += 1
            ; the strat and the log of that same run go with it (never the classic replay-current.strat / replay.log)
            SplitPath(path, &statusName)
            if RegExMatch(statusName, "^replay-status-(.+)\.ini$", &idMatch) {
                try FileDelete(dir "\replay-current-" idMatch[1] ".strat")
                try FileDelete(dir "\replay-" idMatch[1] ".log")
            }
        }
        return removed
    }

    ; OnExit + OnError for the runner. release: callable that lets go of keys and buttons.
    static Install(release := 0, showDialogs := true) {
        ReplayRun.OnRelease := release
        ReplayRun.ShowDialogs := showDialogs
        ; -1: this callback runs before any other OnExit of the script, so the inputs are released first of all.
        OnExit(ReplayRunOnExit, -1)
        OnError(ReplayRunOnError, 1)
    }

    static Release() {
        if ReplayRun.OnRelease
            try ReplayRun.OnRelease.Call()
    }
}

ReplayRunSleep(ms) {
    Sleep(ms)
}

; If nobody closed the run, the exit itself is the terminal state. A terminal state that never reached the disk is
; written again here. The inputs are released before anything else.
ReplayRunOnExit(exitReason, exitCode) {
    ReplayRun.Release()
    if ReplayRun.Finished {
        ReplayRun.FlushTerminal()
        return 0
    }
    switch exitReason {
        case "Single":
            ReplayRun.Finish("cancelled", "replaced", "Another replay was launched and replaced this runner.")
        case "Error":
            ReplayRun.Finish("failed", "runtime_error", "The runner stopped on an unexpected error.")
        case "Close":
            ReplayRun.Finish("cancelled", "window_closed", "The runner was closed.")
        case "Logoff", "Shutdown":
            ReplayRun.Finish("cancelled", "session_ending", "The session was ending.")
        default:
            ReplayRun.Finish("cancelled", "runner_exited", "The runner exited before reporting a result.")
    }
    return 0
}

; Any uncaught runtime error: the run is "failed", inputs are released and the runner ends (its hotkeys would
; otherwise keep the process alive forever after the thread is cut).
ReplayRunOnError(thrown, mode) {
    text := ""
    try text := thrown.Message
    try text .= " (" thrown.File ":" thrown.Line ")"
    ReplayRun.Release()
    reason := ReplayRun.FailureReason(thrown)
    ReplayRun.Finish("failed", reason, (reason = "roblox_closed" ? "The Roblox window was closed. " : "Unexpected error: ") text)
    if ReplayRun.ShowDialogs
        try MsgBox("Sandbox replay stopped on an unexpected error.`n`n" text, "Strategy Lab Sandbox Replay", "Iconx")
    ExitApp(1)
    return 1
}
