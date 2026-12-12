#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\ProcessBounded.ahk
#Include %A_LineFile%\..\ReplayRun.ahk

; How the editor host supervises the Sandbox replay runner. The run record the host keeps is
;   { runId, pid, handle, statusPath, stratPath, launchedAt, lastState, stateSince, closing }
; and its process handle is what tells "the runner is gone" from "the runner is slow", never a pid Windows may reuse.
; Rules:
;   - never two runners: the old one is retired (asked to exit, so its OnExit releases what it holds; after the grace
;     time its whole tree is killed with the handle still open) BEFORE a new one starts, and its status file is closed;
;   - the handle is closed only when the process has really ended, never because a terminal state was seen (a runner
;     shows its final message window after writing the state and is still alive);
;   - ending a run takes a while and serves messages meanwhile: `closing` says that a Retire or a Stop owns the run until it
;     returns, so a Poll that gets in only reads the file and a second Retire starts nothing;
;   - a process is only killed while its handle says it is alive: without it the pid may be somebody else's;
;   - a runner that never reaches its confirmation window, or whose confirmation nobody answers, is cancelled with a
;     reason instead of being polled forever.

class ReplayHost {
    static LaunchingLimitMs := 60000      ; the runner never wrote "confirming" or "running"
    static ConfirmingLimitMs := 300000    ; its confirmation window stayed unanswered
    static GraceMs := 3000
    static ReleaseInputs := ReplayHostReleaseStuckInputs
    static KeyState := ReplayHostKeyState
    static KeySender := ReplayHostKeySender

    static Reset() {
        ReplayHost.LaunchingLimitMs := 60000
        ReplayHost.ConfirmingLimitMs := 300000
        ReplayHost.GraceMs := 3000
        ReplayHost.ReleaseInputs := ReplayHostReleaseStuckInputs
        ReplayHost.KeyState := ReplayHostKeyState
        ReplayHost.KeySender := ReplayHostKeySender
    }

    static NewRun(runId, proc, statusPath, stratPath) {
        return { runId: runId, pid: proc.pid, handle: proc.handle, statusPath: statusPath, stratPath: stratPath
            , launchedAt: A_TickCount, lastState: "", stateSince: A_TickCount, closing: false, leftDown: false }
    }

    ; Ends the previous run completely. Returns { gone, killed }: gone=false means the process could not be ended (its
    ; handle stays open and the caller must NOT start another runner), or that another call is already ending it.
    static Retire(run, graceMs := -1) {
        if !IsObject(run)
            return { gone: true, killed: false }
        if run.closing
            return { gone: false, killed: false }
        if (graceMs < 0)
            graceMs := ReplayHost.GraceMs
        run.closing := true
        try {
            killed := false
            if (run.handle && !ReplayHost.WaitForExit(run, graceMs)) {
                killed := SLE_ProcAlive(run.handle)
                if (killed && !SLE_KillTree(run.pid, run.handle))
                    return { gone: false, killed: true }
            }
            if killed
                ReplayHost.Conclude(run, true, "runner_stopped_by_host", "The previous replay runner did not stop in time and was ended by the editor.")
            else
                ReplayHost.Conclude(run, false, "replaced", "Another replay was launched and replaced this one.")
            return { gone: true, killed: killed }
        } finally {
            run.closing := false
        }
    }

    ; The process has ended: closes its file as cancelled (a terminal state stays what it was), lets go of the handle and
    ; releases what the runner left down: it was killed, or its file still says "running", so its OnExit never reported the
    ; end. Without a handle and without a claim the death was already dealt with (by Poll or by an earlier call): nothing is
    ; released again. In one go: if closing the Lab got in after the end is written, this thread would not come back to release.
    static Conclude(run, killed, reason, message) {
        previous := Critical("On")
        left := ReplayHost.LeftState(run)
        ; leftDown: a Poll saw the runner die while "running" and wrote "crashed", but was interrupted before it released. The
        ; claim holds even when that Poll already closed the handle: whoever clears it is the one that releases.
        release := (run.handle && (killed || left = "running")) || (run.leftDown && left = "crashed")
        run.leftDown := false
        if !ReplayRun.IsTerminal(left)
            ReplayRun.WriteTerminal(run.statusPath, run.runId, "cancelled", reason, message)
        ReplayHost.DropHandle(run)
        if release
            try ReplayHost.ReleaseInputs.Call()
        Critical(previous)
    }

    ; The state in the file of the run; the one of the last Poll when the file cannot be read right now.
    static LeftState(run) {
        state := ReplayRun.ReadStatus(run.statusPath).state
        return state = "" ? run.lastState : state
    }

    static DropHandle(run) {
        handle := run.handle
        run.handle := 0
        SLE_ProcClose(handle)
    }

    ; Asks the runner to exit and waits up to graceMs. A runner that is still loading has no window to ask yet, so it is
    ; looked for again until it was asked once. true = it ended.
    static WaitForExit(run, graceMs) {
        asked := false
        start := A_TickCount
        loop {
            if !asked
                asked := ReplayHost.AskToExit(run)
            left := graceMs - (A_TickCount - start)
            if SLE_ProcWait(run.handle, asked ? left : Min(left, 100))
                return true
            if (A_TickCount - start >= graceMs)
                return false
        }
    }

    ; WM_CLOSE to the hidden main window of the runner: AutoHotkey exits through its OnExit. Only while the handle says the
    ; process is alive: that is what keeps the pid from belonging to another process. true = the message was posted.
    static AskToExit(run) {
        if !SLE_ProcAlive(run.handle)
            return false
        asked := false
        previous := DetectHiddenWindows(true)
        try {
            for hwnd in WinGetList("ahk_class AutoHotkey ahk_pid " run.pid) {
                if DllCall("PostMessageW", "Ptr", hwnd, "UInt", 0x10, "Ptr", 0, "Ptr", 0, "Int")
                    asked := true
            }
        } finally {
            DetectHiddenWindows(previous)
        }
        return asked
    }

    ; Ends a live runner for a reason of the host (a cap) and closes its file as cancelled. Returns true when it is gone.
    static Stop(run, reason, message) {
        if !IsObject(run) || !run.handle
            return true
        if run.closing
            return false
        run.closing := true
        try {
            killed := SLE_ProcAlive(run.handle)
            if (killed && !SLE_KillTree(run.pid, run.handle))
                return false
            ReplayHost.Conclude(run, killed, reason, message)
            return true
        } finally {
            run.closing := false
        }
    }

    ; What the UI polls: the settled status of the run (see ReplayRun.Settle), after the caps.
    static Poll(run) {
        if run.closing
            return ReplayRun.ReadStatus(run.statusPath)
        ; One look at the process for the whole Poll, and the state a dead runner left before Settle turns it into "crashed".
        alive := SLE_ProcAlive(run.handle)
        left := ReplayHost.LeftState(run)
        ; Claimed before Settle writes "crashed": a Retire that gets in after that write sees a terminal file and would
        ; release nothing, and Poll would find no handle. Whoever concludes the run first takes the claim (releases once).
        if (run.handle && !alive && left = "running")
            run.leftDown := true
        info := ReplayRun.Settle(run.statusPath, () => alive)
        state := (info.state = "") ? "launching" : info.state
        if (state != run.lastState) {
            run.lastState := state
            run.stateSince := A_TickCount
        }
        if (run.handle && !ReplayRun.IsTerminal(state)) {
            stopped := false
            if (state = "launching" && A_TickCount - run.launchedAt > ReplayHost.LaunchingLimitMs)
                stopped := ReplayHost.Stop(run, "launch_timeout", "The replay runner did not reach its confirmation window within " Round(ReplayHost.LaunchingLimitMs / 1000) " seconds and was stopped.")
            else if (state = "confirming" && A_TickCount - run.stateSince > ReplayHost.ConfirmingLimitMs)
                stopped := ReplayHost.Stop(run, "confirmation_timeout", "The confirmation window was not answered within " Round(ReplayHost.ConfirmingLimitMs / 1000) " seconds and the replay was cancelled.")
            if stopped
                info := ReplayRun.ReadStatus(run.statusPath)
        }
        ; The handle goes only when the process has really ended, and that happens in one Poll only: it is the one that
        ; releases what a runner that died while running left down.
        if (run.handle && !alive)
            ReplayHost.DropHandle(run)
        ; The claim is still here only if nobody concluded the run meanwhile. A runner that wrote its own end in the middle
        ; ran its OnExit: nothing to release.
        previous := Critical("On")
        if run.leftDown {
            run.leftDown := false
            if (state = "crashed")
                try ReplayHost.ReleaseInputs.Call()
        }
        Critical(previous)
        return info
    }

    ; Watched keys and buttons that are logically down: what a runner that was killed or died mid-hold leaves behind. The physical
    ; state ("P") cannot narrow it down: without a hook in this process it is also down for an injected key. A key the user
    ; is holding right then is released too, which is why this only runs after a kill or a crash.
    static StuckKeys() {
        stuck := []
        for name in ReplayHostWatchedKeys() {
            if ReplayHost.KeyState.Call(name)
                stuck.Push(name)
        }
        return stuck
    }

    ; Sends an "up" for every stuck key. Returns how many. Never throws.
    static ReleaseStuckInputs() {
        count := 0
        try {
            text := ""
            for name in ReplayHost.StuckKeys() {
                text .= "{" name " up}"
                count += 1
            }
            if (text != "")
                ReplayHost.KeySender.Call(text)
        }
        return count
    }
}

ReplayHostReleaseStuckInputs() {
    ReplayHost.ReleaseStuckInputs()
}

ReplayHostKeyState(name) {
    return GetKeyState(name) ? true : false
}

; {Blind}: Send must not lift and press again a modifier that is down, it may be one of the keys being released.
ReplayHostKeySender(text) {
    SendEvent("{Blind}" text)
}

; A Send step accepts any key name, so every virtual key is watched: the keyboard ones (0x08-0xFE) and the mouse buttons.
; Not Shift, Ctrl and Alt without a side (0x10-0x12): they are down exactly when the left or the right one is.
ReplayHostWatchedKeys() {
    static names := ReplayHostBuildKeyNames()
    return names
}

ReplayHostBuildKeyNames() {
    names := []
    vk := 0x08
    while (vk <= 0xFE) {
        if (vk < 0x10 || vk > 0x12)
            names.Push(Format("vk{:02X}", vk))
        vk += 1
    }
    names.Push("LButton", "RButton", "MButton", "XButton1", "XButton2")
    return names
}
