; Child processes with a deadline. Run + handle + wait that keeps serving messages + kill of the whole tree on timeout.
; The process is created with CreateProcess so its handle exists before it can exit: the exit code and the "is it
; still the same process" question are answered by the handle, never by a PID that Windows may have reused.
; No dependency on any other file.

; PROCESS_QUERY_LIMITED_INFORMATION (0x1000) | SYNCHRONIZE (0x100000)
SLE_ProcAccess() => 0x101000

; Job Object with JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE: when its last handle closes (also when the host process dies, however
; it dies) Windows ends every process assigned to it. Returns the handle (0 when it cannot be created); the caller closes it.
SLE_CreateKillOnCloseJob() {
    job := DllCall("CreateJobObjectW", "Ptr", 0, "Ptr", 0, "Ptr")
    if !job
        return 0
    ; JOBOBJECT_EXTENDED_LIMIT_INFORMATION: LimitFlags is at offset 16 of the basic part; 144 bytes on x64, 112 on x86.
    info := Buffer(A_PtrSize = 8 ? 144 : 112, 0)
    NumPut("UInt", 0x2000, info, 16)
    if !DllCall("SetInformationJobObject", "Ptr", job, "Int", 9, "Ptr", info, "UInt", info.Size, "Int") {
        DllCall("CloseHandle", "Ptr", job)
        return 0
    }
    return job
}

; How many processes of the job are still running, -1 when Windows does not say (JobObjectBasicAccountingInformation).
SLE_JobActive(job) {
    info := Buffer(48, 0)
    if !DllCall("QueryInformationJobObject", "Ptr", job, "Int", 1, "Ptr", info, "UInt", info.Size, "Ptr", 0, "Int")
        return -1
    return NumGet(info, 40, "UInt")
}

; Ends everything that is in the job, whoever started it, and waits up to ms. true only when Windows confirms that nobody
; is left in it.
SLE_JobEnd(job, ms := 5000) {
    start := A_TickCount
    loop {
        active := SLE_JobActive(job)
        if (active = 0)
            return true
        if (A_TickCount - start >= ms)
            return false
        DllCall("TerminateJobObject", "Ptr", job, "UInt", 1, "Int")
        Sleep(20)
    }
}

; Full path of the system's taskkill: never resolved through PATH or the current folder.
SLE_TaskKillPath() {
    return A_WinDir "\System32\taskkill.exe"
}

; Starts cmd. hide: no console window for console children (CREATE_NO_WINDOW). Throws if it cannot start.
; job: handle of a job object to put the new process in. It is created suspended and put there before its first
; instruction, so nothing it starts can be outside. A process that cannot be assigned still runs: inJob says which.
; Returns { pid, handle, inJob }; the caller must SLE_ProcClose(handle).
SLE_SpawnProcess(cmd, dir := "", hide := true, job := 0) {
    cmdBuf := Buffer((StrLen(cmd) + 1) * 2, 0)
    StrPut(cmd, cmdBuf, "UTF-16")
    si := Buffer(A_PtrSize = 8 ? 104 : 68, 0)
    NumPut("UInt", si.Size, si, 0)
    pi := Buffer(A_PtrSize * 2 + 8, 0)
    flags := (hide ? 0x08000000 : 0) | (job ? 0x4 : 0)     ; CREATE_NO_WINDOW, CREATE_SUSPENDED
    ok := DllCall("CreateProcessW", "Ptr", 0, "Ptr", cmdBuf, "Ptr", 0, "Ptr", 0, "Int", 0, "UInt", flags, "Ptr", 0,
        "Ptr", dir != "" ? StrPtr(dir) : 0, "Ptr", si, "Ptr", pi, "Int")
    if !ok
        throw OSError(A_LastError, , "CreateProcess failed")
    handle := NumGet(pi, 0, "Ptr")
    thread := NumGet(pi, A_PtrSize, "Ptr")
    inJob := false
    resumed := true
    if job {
        inJob := DllCall("AssignProcessToJobObject", "Ptr", job, "Ptr", handle, "Int") ? true : false
        resumed := DllCall("ResumeThread", "Ptr", thread, "UInt") != 0xFFFFFFFF
        code := A_LastError
    }
    DllCall("CloseHandle", "Ptr", thread)
    if !resumed {
        DllCall("TerminateProcess", "Ptr", handle, "UInt", 1, "Int")
        DllCall("CloseHandle", "Ptr", handle)
        throw OSError(code, , "The new process could not be resumed")
    }
    return { pid: NumGet(pi, A_PtrSize * 2, "UInt"), handle: handle, inJob: inJob }
}

; Handle of an already running process (0 when it does not exist or cannot be opened).
SLE_OpenProcessHandle(pid) {
    if (pid <= 0)
        return 0
    return DllCall("OpenProcess", "UInt", SLE_ProcAccess(), "Int", 0, "UInt", pid, "Ptr")
}

SLE_ProcClose(handle) {
    if handle
        DllCall("CloseHandle", "Ptr", handle)
}

; true only when the handle is valid and the process has not ended.
SLE_ProcAlive(handle) {
    if !handle
        return false
    return DllCall("WaitForSingleObject", "Ptr", handle, "UInt", 0, "UInt") = 0x102
}

; Waits up to ms for the process to end, serving messages and timers meanwhile. true = it ended.
SLE_ProcWait(handle, ms) {
    if !handle
        return true
    start := A_TickCount
    loop {
        if !SLE_ProcAlive(handle)
            return true
        if (A_TickCount - start >= ms)
            return false
        Sleep(20)
    }
}

; -1 when the code cannot be read; 259 (STILL_ACTIVE) while it runs.
SLE_ProcExitCode(handle) {
    code := 0
    if !handle || !DllCall("GetExitCodeProcess", "Ptr", handle, "UInt*", &code, "Int")
        return -1
    return code
}

; Kills the process and everything it started (the system's taskkill /T /F, then ProcessClose as a second try). Never
; throws. Returns true only when the process is gone afterwards: judged by `handle` (a handle the caller keeps open, so a
; reused pid cannot fool it) or, without one, by the pid. The answer is about that process only: taskkill follows the
; parents that are still alive, so a grandchild whose parent has exited is neither found nor counted (a job does that).
SLE_KillTree(pid, handle := 0) {
    if (pid <= 0)
        return false
    killer := 0
    try {
        killer := SLE_SpawnProcess('"' SLE_TaskKillPath() '" /PID ' pid ' /T /F', "", true)
        SLE_ProcWait(killer.handle, 5000)
    } catch {
    } finally {
        if IsObject(killer)
            SLE_ProcClose(killer.handle)
    }
    if (handle ? SLE_ProcAlive(handle) : ProcessExist(pid))
        try ProcessClose(pid)
    return handle ? SLE_ProcWait(handle, 2000) : (!ProcessExist(pid))
}

; Runs cmd and waits at most timeoutMs. Never throws. The command and everything it starts live in a job of their own that
; ends with the call (and with this process, if it dies first): nothing it leaves behind survives it.
;   ok           true only when it finished in time with exit code 0
;   code         exit code, -1 when it could not start or timed out
;   timedOut     true when the deadline passed (the process and its children were killed)
;   error        text when it could not start, "" otherwise
;   treeVerified true only when Windows confirmed that no process of the operation is left
;   treeReason   "" or why not: "not_in_job" (the process could not be put in a job: after a deadline it was killed with
;                SLE_KillTree, which cannot vouch for its descendants) or "still_alive" (they did not end in time)
; createJob: replaced by tests.
SLE_RunBounded(cmd, dir := "", timeoutMs := 30000, createJob := SLE_CreateKillOnCloseJob) {
    job := createJob.Call()
    try {
        proc := SLE_SpawnProcess(cmd, dir, true, job)
    } catch as err {
        SLE_ProcClose(job)
        return { ok: false, code: -1, timedOut: false, error: err.Message, treeVerified: true, treeReason: "" }
    }
    try {
        inTime := SLE_ProcWait(proc.handle, timeoutMs)
        code := inTime ? SLE_ProcExitCode(proc.handle) : -1
        if proc.inJob
            treeReason := SLE_JobEnd(job) ? "" : "still_alive"
        else {
            treeReason := "not_in_job"
            if !inTime
                SLE_KillTree(proc.pid, proc.handle)
        }
        return { ok: inTime && code = 0, code: code, timedOut: !inTime, error: "", treeVerified: treeReason = "", treeReason: treeReason }
    } finally {
        SLE_ProcClose(proc.handle)
        SLE_ProcClose(job)
    }
}
