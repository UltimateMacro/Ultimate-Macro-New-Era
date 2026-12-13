; Pause and resume of the strategy, the clocks that the retry caps and Drop the Beat measure on, and the pausable waits.
; Only Main.ahk's RunningStrategy global is read (through StrategyRunning). Time, sleep and the resume clean-up are injectable
; (StrategyPauseEnv) so tests run without a game, a clock or a window.
;
; Two clocks, both real time minus the time the strategy did not run:
;   pause clock  leaves out the paused time only
;   cap clock    leaves out the paused time and the time at 0x speed (the game does not advance there), overlap counted once
; A retry cap measures on the cap clock, so neither a pause nor 0x eats it, with a backstop on the pause clock (CapExpired).

; The hooks: now () -> ms, sleep (ms), normalise (afterRaw) -> after a resume put the game back in a known state (afterRaw: only
; bring the game window back, a tower may be in hand), announce () -> the
; strategy has really stopped (a pause was only requested until now). 0 = the real A_TickCount / Sleep / nothing.
StrategyPauseEnv() {
    static env := { now: 0, sleep: 0, normalise: 0, announce: 0 }
    return env
}

StrategyNow() {
    env := StrategyPauseEnv()
    return IsObject(env.now) ? env.now.Call() : A_TickCount
}

StrategyNap(ms) {
    env := StrategyPauseEnv()
    if IsObject(env.sleep)
        env.sleep.Call(ms)
    else
        Sleep(ms)
}

; The macro is still running (a stopped one must not wait for a resume or touch the game). True when Main.ahk has no flag.
StrategyRunning() {
    global RunningStrategy
    return IsSet(RunningStrategy) ? RunningStrategy ? true : false : true
}

; The accumulators. paused: a pause was asked for (the timers stand still and the clocks stop from then on); announced: the
; strategy really stopped at a gate or inside a pausable wait and said so; zero: at 0x speed; last: when they were last brought
; up to date; pauseTotal: paused time so far; unionTotal: time that was paused or at 0x; dirty: a stop was resumed that nothing
; has cleaned up after yet; afterRaw: the strategy stopped inside a pausable wait that came right after a Send/Click step (a
; tower may be in hand), so the clean-up of the resume must not cancel or click.
StrategyClockState() {
    static s := { paused: false, announced: false, zero: false, last: 0, pauseTotal: 0, unionTotal: 0, dirty: false, afterRaw: false }
    return s
}

; A new match: clocks and pause cleared, and the "Paused" notice (tooltip 19 of Main.ahk) taken down.
StrategyClockReset(now := "") {
    s := StrategyClockState()
    s.paused := false, s.announced := false, s.zero := false, s.pauseTotal := 0, s.unionTotal := 0, s.dirty := false, s.afterRaw := false
    s.last := now = "" ? StrategyNow() : now
    StrategyRawState().on := false
    StrategyRawState().held := false
    StrategyRawState().send := false
    try ToolTip(, , , 19)
}

; Brings the totals up to now with the states that held until now.
StrategyClockAdvance(now) {
    s := StrategyClockState()
    dt := Max(0, now - s.last)
    if s.paused
        s.pauseTotal += dt
    if (s.paused || s.zero)
        s.unionTotal += dt
    s.last := Max(s.last, now)
}

StrategyPaused() {
    return StrategyClockState().paused
}

; Turns the pause on or off. Returns true if the state changed. On means asked for: the strategy stops at its next gate. A
; resume of a stop that really happened (announced) leaves the dirty flag, so the next PauseGate cleans up; a request taken back
; before the strategy stopped leaves nothing to clean.
PauseSet(on, now := "") {
    s := StrategyClockState()
    on := on ? true : false
    if (s.paused = on)
        return false
    now := now = "" ? StrategyNow() : now
    StrategyClockAdvance(now)
    s.paused := on
    if !on {
        if s.announced
            s.dirty := true
        s.announced := false
    }
    return true
}

; Whether the strategy really stopped (as opposed to a pause that is only asked for).
StrategyPauseAnnounced() {
    return StrategyClockState().announced
}

; Called where the strategy stops (PauseGate, PausableSleep): says so once per pause through the announce hook. inWait: the stop
; is inside a pausable wait (not at a gate); if a Send/Click stretch is open there, the resume must leave the game as it is.
StrategyPauseAnnounce(inWait := false) {
    s := StrategyClockState()
    if (!s.paused || s.announced)
        return
    s.announced := true
    s.afterRaw := inWait && StrategyRawStretchOpen()
    env := StrategyPauseEnv()
    if IsObject(env.announce)
        env.announce.Call()
}

; Flips the pause. Returns the new state (true = paused).
PauseToggle(now := "") {
    PauseSet(!StrategyPaused(), now)
    return StrategyPaused()
}

; Call right after every assignment of MatchTimescaleStep: 0x time is left out of the cap clock.
StrategyClockMark(step, now := "") {
    s := StrategyClockState()
    zero := (IsInteger(step) && Integer(step) = 0)
    if (s.zero = zero)
        return
    now := now = "" ? StrategyNow() : now
    StrategyClockAdvance(now)
    s.zero := zero
}

; Real time minus the paused time.
PauseClockNow(now := "") {
    s := StrategyClockState()
    now := now = "" ? StrategyNow() : now
    return now - (s.pauseTotal + (s.paused ? Max(0, now - s.last) : 0))
}

; Real time minus the paused and 0x time (counted once where they overlap).
CapClockNow(now := "") {
    s := StrategyClockState()
    now := now = "" ? StrategyNow() : now
    return now - (s.unionTotal + (s.paused || s.zero ? Max(0, now - s.last) : 0))
}

; The start of a cap: both clocks at this moment.
CapMark(now := "") {
    return { cap: CapClockNow(now), pause: PauseClockNow(now) }
}

; Whether a cap of limitMs that began at mark has run out: the cap clock went past the limit, or, as a backstop for a strategy
; left at 0x (where the cap clock stands still), the pause clock went past three times the limit.
CapExpired(mark, limitMs, now := "") {
    now := now = "" ? StrategyNow() : now
    return CapClockNow(now) - mark.cap > limitMs || PauseClockNow(now) - mark.pause > 3 * limitMs
}

; Blocks while the strategy is paused, in 100 ms slices. Call it at the top of a loop, never inside Critical, a timer thread, a
; raw Send/Click sequence, a spatial action or between HoldInput and ReleaseInput. When it had to wait, or a resume happened
; inside a PausableSleep, it puts the game back in a known state once (the normalise hook) if the macro still runs. Returns
; true if it waited or cleaned up.
PauseGate() {
    s := StrategyClockState()
    if (!s.paused && !s.dirty)
        return false
    StrategyPauseAnnounce()
    while (s.paused && StrategyRunning())
        StrategyNap(100)
    if !StrategyRunning()
        return true
    s.dirty := false
    ; The gate only runs outside a Send/Click stretch: always the full clean-up, and no after-raw note survives it.
    s.afterRaw := false
    env := StrategyPauseEnv()
    if IsObject(env.normalise)
        env.normalise.Call(false)
    return true
}

; Sleep(ms) that does not count the paused time: the deadline moves by the time the strategy stayed paused. A resume inside it
; leaves the dirty flag, and the next PauseGate cleans up. If a Send/Click stretch is open (a tower may be in hand), PlayStrategy
; does not gate until the stretch ends, so the resume brings the game window back right here (the normalise hook in activate-only
; mode) and keeps the dirty flag for the full clean-up of the gate after the stretch.
PausableSleep(ms) {
    if (!IsNumber(ms) || ms <= 0)
        return
    end := PauseClockNow() + ms
    while StrategyRunning() {
        left := end - PauseClockNow()
        if (left <= 0)
            break
        StrategyPauseAnnounce(true)
        StrategyNap(Min(100, Ceil(left)))
        StrategyResumedInStretch()
    }
    ; A resume that landed after the check above but before the loop ended leaves the note: bring the game back once here.
    StrategyResumedInStretch()
}

; Right after a nap of a pausable wait (and once more when the wait ends): a pause that stopped it inside an open stretch was
; resumed, so bring the game back once.
StrategyResumedInStretch() {
    s := StrategyClockState()
    if (s.paused || !s.afterRaw || !StrategyRunning())
        return
    s.afterRaw := false
    env := StrategyPauseEnv()
    if IsObject(env.normalise)
        env.normalise.Call(true)
}

; The wait of a .strat step or a step parameter: requestedMs is what the line asks for, realMs what that is at the current game
; speed. 1000 ms or more is a game wait and can be paused; less is a real-time UI pause and is not touched.
StrategyWaitSleep(requestedMs, realMs) {
    if (IsNumber(requestedMs) && requestedMs >= 1000)
        PausableSleep(realMs)
    else
        StrategyNap(realMs)
}

; Whether the strategy is inside a run of raw steps: its last step was a Click or a Send, or a Sleep under 1000 ms (a real-time
; pause between raw steps). A Sleep of 1000 ms or more is a game wait and is not one. PlayStrategy notes every step it starts.
StrategyRawRun() {
    return StrategyRawState().on
}

; on: the step in progress is raw. held: a Send/Click stretch is open: a raw step opens it, a game wait (Sleep of 1000 ms or more)
; keeps it as it was, any other step closes it. So a tower taken in hand by a Send is still "held" across a long Sleep. It is
; what the pause gate and the resume go by.
; send / sendAt: for Drop the Beat, narrower: a Send may have put a tower in hand until a Click places it. A Send opens it (sendAt
; = pause clock at that moment), a Click or any non-Sleep step closes it, any Sleep keeps it.
StrategyRawState() {
    static r := { on: false, held: false, send: false, sendAt: 0 }
    return r
}

; How long a Send is assumed to still have a tower in hand with no Click after it (pause clock ms): an older one is assumed gone.
StrategySendHoldMs() {
    return 15000
}

; Whether a Send opened less than StrategySendHoldMs() ago (on the pause clock) with no Click or other step since.
StrategySendOpen(now := "") {
    r := StrategyRawState()
    return r.send && PauseClockNow(now) - r.sendAt < StrategySendHoldMs()
}

; Whether a Send/Click stretch is open, also across the game waits inside it (a tower may be in hand).
StrategyRawStretchOpen() {
    return StrategyRawState().held
}

; The step the strategy starts (empty = none: not in a raw run).
StrategyRawRunNote(step) {
    r := StrategyRawState()
    r.on := StrategyStepIsRaw(step)
    if r.on
        r.held := true
    else if !RegExMatch(step, "i)^Sleep\s*\(")
        r.held := false
    if RegExMatch(step, "i)^Send\s*\(") {
        r.send := true
        r.sendAt := PauseClockNow()
    } else if !RegExMatch(step, "i)^Sleep\s*\(")
        r.send := false
}

StrategyStepIsRaw(step) {
    if RegExMatch(step, "i)^(Click|Send)\s*\(")
        return true
    if RegExMatch(step, "i)^Sleep\s*\(\s*(\d+)\s*\)", &m)
        return Integer(m[1]) < 1000
    return false
}

; Drop the Beat as a state machine the 750 ms timer steps once per tick, so a stunned DJ never holds the strategy up.
;   tries: stunned attempts of this cycle   retryAt: cap clock time of the next retry   noticeUntil: real time until which the
;   "stunned" notice of the last attempt may still be on screen.
BeatState() {
    static b := { tries: 0, retryAt: 0, noticeUntil: 0 }
    return b
}

BeatReset() {
    b := BeatState()
    b.tries := 0, b.retryAt := 0, b.noticeUntil := 0
}

; One timer tick. wanted: the option is on and the DJ is placed at level 3 or more (otherwise the state is cleared);
; lastDrop: cap clock time of the last attempt; intervalMs: the cycle (28000 / speed); step: MatchTimescaleStep;
; noticeVisible(): is the stunned notice still on screen (only asked on a retry whose real-time window is still open).
; Returns "attempt" when the key should be pressed now, otherwise "".
BeatTick(wanted, lastDrop, intervalMs, step, noticeVisible, now := "") {
    b := BeatState()
    if !wanted {
        BeatReset()
        return ""
    }
    ; At 0x the game stands still: the key would do nothing and the cap clock does not move.
    if (IsInteger(step) && Integer(step) = 0)
        return ""
    now := now = "" ? StrategyNow() : now
    ; In a run of raw steps (Send, Click, a short Sleep), or while a Send may have put a tower in hand (no Click since, under 15 s
    ; of strategy time), a press would cancel it or click the DJ: keep the state, try on a later tick. A Click, any other step or
    ; the 15 s end it, so a long Sleep after them does not hold Drop the Beat back.
    if (StrategyRawRun() || StrategySendOpen(now))
        return ""
    if (b.tries = 0)
        return CapClockNow(now) - lastDrop > intervalMs ? "attempt" : ""
    if (CapClockNow(now) < b.retryAt)
        return ""
    ; The retry came due before the notice of the last attempt faded (a faster speed): wait for it, at most for its window.
    if (now < b.noticeUntil && IsObject(noticeVisible) && noticeVisible())
        return ""
    return "attempt"
}

; After an attempt: stunned? Returns "success" (state cleared), "retry" (retry in retryMs of game time, as real ms at the current
; speed) or "giveup" (maxTries stunned attempts, state cleared).
BeatAfterAttempt(stunned, retryMs, now := "", maxTries := 5, noticeMs := 4400) {
    b := BeatState()
    if !stunned {
        BeatReset()
        return "success"
    }
    b.tries += 1
    if (b.tries >= maxTries) {
        BeatReset()
        return "giveup"
    }
    now := now = "" ? StrategyNow() : now
    b.retryAt := CapClockNow(now) + retryMs
    b.noticeUntil := now + noticeMs
    return "retry"
}
