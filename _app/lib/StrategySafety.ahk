#Requires AutoHotkey v2.0

global SLE_StrategyMaxBytes := 5 * 1024 * 1024
global SLE_StrategyMaxPlacements := 5000
global SLE_StrategyCoordinateEnvelope := 10000
; Tests only: pretend the system ANSI code page is this one (0 = ask Windows with GetACP).
global SLE_TestCodePage := 0
; Tests only: the folder of the save journal ("" = the one of the Lab).
global SLE_TestJournalDir := ""

SLE_StrategyHasNul(text) {
    loop StrLen(text) {
        if (Ord(SubStr(text, A_Index, 1)) = 0)
            return true
    }
    return false
}

SLE_StrategyTrimTerminalNuls(text) {
    removed := 0
    while (StrLen(text) > 0) {
        if (Ord(SubStr(text, -1, 1)) != 0)
            break
        text := SubStr(text, 1, StrLen(text) - 1)
        removed += 1
    }
    return { Text: text, Removed: removed }
}

SLE_StrategyGuessUtf16(raw) {
    sampleSize := Min(raw.Size, 4096)
    pairCount := Floor(sampleSize / 2)
    if (pairCount < 4)
        return ""

    evenZeros := 0
    oddZeros := 0
    loop pairCount {
        offset := (A_Index - 1) * 2
        if (NumGet(raw, offset, "UChar") = 0)
            evenZeros += 1
        if (NumGet(raw, offset + 1, "UChar") = 0)
            oddZeros += 1
    }

    threshold := Max(4, Floor(pairCount * 0.35))
    if (oddZeros >= threshold && oddZeros > evenZeros * 2)
        return "LE"
    if (evenZeros >= threshold && evenZeros > oddZeros * 2)
        return "BE"
    return ""
}

SLE_StrategyDecodeUtf16BE(raw, offset := 0) {
    byteCount := raw.Size - offset
    if (byteCount <= 0)
        return ""
    if (Mod(byteCount, 2) != 0)
        throw Error("UTF-16BE strategy has an odd byte count and appears truncated.")

    swapped := Buffer(byteCount + 2, 0)
    pairCount := Floor(byteCount / 2)
    loop pairCount {
        src := offset + (A_Index - 1) * 2
        dst := (A_Index - 1) * 2
        NumPut("UChar", NumGet(raw, src + 1, "UChar"), swapped, dst)
        NumPut("UChar", NumGet(raw, src, "UChar"), swapped, dst + 1)
    }
    return StrGet(swapped, pairCount, "UTF-16")
}

SLE_StrategyReadFile(path) {
    if (path = "" || !FileExist(path))
        throw Error("Strategy file does not exist.")

    raw := FileRead(path, "RAW")
    if (raw.Size <= 0)
        return { Text: "", Encoding: "UTF-8-RAW", TerminalNuls: 0, Raw: raw, RoundTrip: true, RoundTripReason: "" }

    b0 := raw.Size >= 1 ? NumGet(raw, 0, "UChar") : -1
    b1 := raw.Size >= 2 ? NumGet(raw, 1, "UChar") : -1
    b2 := raw.Size >= 3 ? NumGet(raw, 2, "UChar") : -1
    encoding := ""
    text := ""

    if (raw.Size >= 3 && b0 = 0xEF && b1 = 0xBB && b2 = 0xBF) {
        text := FileRead(path, "UTF-8")
        encoding := "UTF-8"
    } else if (raw.Size >= 2 && b0 = 0xFF && b1 = 0xFE) {
        text := FileRead(path, "UTF-16")
        encoding := "UTF-16"
    } else if (raw.Size >= 2 && b0 = 0xFE && b1 = 0xFF) {
        text := SLE_StrategyDecodeUtf16BE(raw, 2)
        encoding := "UTF-16BE"
    } else {
        guess := SLE_StrategyGuessUtf16(raw)
        if (guess = "LE") {
            text := FileRead(path, "UTF-16-RAW")
            encoding := "UTF-16-RAW"
        } else if (guess = "BE") {
            text := SLE_StrategyDecodeUtf16BE(raw)
            encoding := "UTF-16BE-RAW"
        } else {
            text := FileRead(path, "UTF-8-RAW")
            encoding := "UTF-8-RAW"
            if InStr(text, Chr(0xFFFD)) {
                ansi := FileRead(path, "CP0")
                if !InStr(ansi, Chr(0xFFFD)) {
                    text := ansi
                    encoding := "CP0"
                }
            }
        }
    }

    trimmed := SLE_StrategyTrimTerminalNuls(text)
    text := trimmed.Text
    if SLE_StrategyHasNul(text)
        throw Error("Strategy contains embedded NUL bytes inside its text and cannot be edited safely.")

    ; RoundTrip: false = saving this text with this encoding would NOT give back the bytes that were read (invalid bytes
    ; replaced by U+FFFD, terminal NULs dropped...). The host must warn before overwriting such a file.
    trip := SLE_StrategyRoundTrip(raw, text, encoding, trimmed.Removed)
    return { Text: text, Encoding: encoding, TerminalNuls: trimmed.Removed, Raw: raw,
        RoundTrip: trip.ok, RoundTripReason: trip.reason }
}

; Compares SLE_StrategyEncode(text, encoding) with the original bytes. reason: "" when exact, otherwise
; "invalid_bytes_replaced", "terminal_nuls_dropped", "bytes_differ" or "encode_failed: <message>".
SLE_StrategyRoundTrip(raw, text, encoding, terminalNuls := 0) {
    try {
        again := SLE_StrategyEncode(text, encoding)
    } catch as err {
        return { ok: false, reason: "encode_failed: " err.Message }
    }
    if SLE_BytesEqual(again, raw)
        return { ok: true, reason: "" }
    if InStr(text, Chr(0xFFFD))
        return { ok: false, reason: "invalid_bytes_replaced" }
    if (terminalNuls > 0)
        return { ok: false, reason: "terminal_nuls_dropped" }
    return { ok: false, reason: "bytes_differ" }
}

SLE_ValidateStrategyText(text) {
    global SLE_StrategyMaxBytes, SLE_StrategyMaxPlacements, SLE_StrategyCoordinateEnvelope

    if (Trim(text) = "")
        throw Error("Strategy text is empty.")
    if (StrLen(text) * 2 > SLE_StrategyMaxBytes)
        throw Error("Strategy text is larger than the 5 MB editor safety limit.")
    if SLE_StrategyHasNul(text)
        throw Error("Strategy contains embedded NUL bytes inside its text and cannot be edited safely.")
    ; Same rule as Main.ahk LoadStrategyFile: the steps start at a line that, trimmed of spaces and tabs, begins with [Steps];
    ; whatever follows on that line (a note, even a command) does not matter.
    if !RegExMatch(text, "im)^[ \t]*\[Steps\]")
        throw Error("Strategy does not contain a [Steps] section.")

    calibrationOnly := RegExMatch(text, "im)^\s*strategyLabMode\s*=\s*sandbox-calibration\s*$")
    spawnCount := 0
    suspicious := 0
    for rawLine in StrSplit(StrReplace(text, "`r"), "`n") {
        ; the macro runs a command written on the [Steps] line itself, so a placement there is checked like any other
        line := RegExReplace(Trim(rawLine), "i)^\[Steps\]\s*", "")
        if !RegExMatch(line, "i)^SpawnTower\(")
            continue
        spawnCount += 1
        if (spawnCount > SLE_StrategyMaxPlacements)
            throw Error("Strategy contains more than 5,000 SpawnTower placements.")
        if !RegExMatch(line, "i)^SpawnTower\(\s*(-?\d+)\s*,\s*(-?\d+)", &m)
            throw Error("Strategy contains a SpawnTower line the visual editor cannot parse safely.")
        x := Integer(m[1])
        y := Integer(m[2])
        if (Abs(x) > SLE_StrategyCoordinateEnvelope || Abs(y) > SLE_StrategyCoordinateEnvelope)
            suspicious += 1
    }

    if (spawnCount = 0 && !calibrationOnly)
        throw Error("No SpawnTower placements were found in [Steps].")
    if (suspicious > 0)
        throw Error("Strategy contains placement coordinates outside the editor safety envelope.")

    return { Placements: spawnCount, CalibrationOnly: calibrationOnly }
}

SLE_LoadValidatedStrategy(path) {
    global SLE_StrategyMaxBytes

    if (path = "" || !FileExist(path))
        throw Error("Strategy file does not exist.")
    SplitPath(path, , , &ext)
    if (StrLower(ext) != "strat")
        throw Error("Only .strat files can be opened in Strategy Lab.")

    size := FileGetSize(path)
    if (size <= 0)
        throw Error("Strategy file is empty.")
    if (size > SLE_StrategyMaxBytes)
        throw Error("Strategy file is larger than the 5 MB editor safety limit.")

    loaded := SLE_StrategyReadFile(path)
    checked := SLE_ValidateStrategyText(loaded.Text)

    return {
        Text: loaded.Text,
        Encoding: loaded.Encoding,
        TerminalNuls: loaded.TerminalNuls,
        Raw: loaded.Raw,
        RoundTrip: loaded.RoundTrip,
        RoundTripReason: loaded.RoundTripReason,
        Size: size,
        Placements: checked.Placements,
        CalibrationOnly: checked.CalibrationOnly
    }
}

; ---------------------------------------------------------------------------------------------------------------------
; Safe writing. Nothing here touches a GUI, so it can be tested on its own (tests\strategy_safe_write.test.ahk).
; ---------------------------------------------------------------------------------------------------------------------

; Raised when the file on disk no longer matches the bytes the editor loaded (someone else changed it).
class SLE_ChangedOnDiskError extends Error {
}

; Backups of a strategy that is about to be replaced. Kept outside Resources\Strats so the macro never lists them as
; strategies. They are never pruned.
SLE_StrategyBackupDir() {
    return A_AppData "\Ultimate_Macro\Backups"
}

SLE_FullPath(path) {
    path := StrReplace(String(path), "/", "\")
    size := DllCall("kernel32\GetFullPathNameW", "WStr", path, "UInt", 0, "Ptr", 0, "Ptr", 0, "UInt")
    if (size = 0)
        return path
    buf := Buffer(size * 2, 0)
    written := DllCall("kernel32\GetFullPathNameW", "WStr", path, "UInt", size, "Ptr", buf, "Ptr", 0, "UInt")
    return written ? StrGet(buf, written, "UTF-16") : path
}

SLE_SamePath(a, b) {
    return SLE_FullPath(a) = SLE_FullPath(b)
}

; Short stable hash (FNV-1a, 8 hex) of the full path in lower case: tells apart two strategies with the same name.
SLE_PathShortHash(path) {
    hash := 2166136261
    for char in StrSplit(StrLower(SLE_FullPath(path)))
        hash := ((hash ^ Ord(char)) * 16777619) & 0xFFFFFFFF
    return Format("{:08x}", hash)
}

SLE_BytesEqual(a, b) {
    if (a.Size != b.Size)
        return false
    return a.Size = 0 || DllCall("ntdll\RtlCompareMemory", "Ptr", a, "Ptr", b, "UPtr", a.Size, "UPtr") = a.Size
}

SLE_StrPutBytes(text, encoding) {
    if (text = "")
        return Buffer(0)
    if (encoding = "UTF-16") {
        buf := Buffer(StrLen(text) * 2, 0)
        DllCall("kernel32\RtlMoveMemory", "Ptr", buf, "Ptr", StrPtr(text), "UPtr", buf.Size)
        return buf
    }
    bytes := StrPut(text, encoding)
    buf := Buffer(bytes, 0)
    StrPut(text, buf, encoding)
    buf.Size := bytes - 1
    return buf
}

; ANSI code page bytes. Refuses (instead of writing "?") when a character has no exact representation.
SLE_AnsiBytes(text) {
    global SLE_TestCodePage
    if (text = "")
        return Buffer(0)
    ; With "Use Unicode UTF-8" (ACP 65001) WideCharToMultiByte rejects the flags and lpUsedDefaultChar: CP0 is UTF-8 there
    ; (AHK reads CP0 the same way), written without BOM. The B1 round trip flags whatever does not come back identical.
    if ((SLE_TestCodePage ? SLE_TestCodePage : DllCall("kernel32\GetACP", "UInt")) = 65001)
        return SLE_StrPutBytes(text, "UTF-8")
    length := StrLen(text)
    needed := DllCall("kernel32\WideCharToMultiByte", "UInt", 0, "UInt", 0x400, "Ptr", StrPtr(text), "Int", length,
        "Ptr", 0, "Int", 0, "Ptr", 0, "Ptr", 0, "Int")
    if (needed <= 0)
        throw Error("The strategy text could not be converted to the ANSI code page.")
    buf := Buffer(needed, 0)
    usedDefault := 0
    converted := DllCall("kernel32\WideCharToMultiByte", "UInt", 0, "UInt", 0x400, "Ptr", StrPtr(text), "Int", length,
        "Ptr", buf, "Int", needed, "Ptr", 0, "Int*", &usedDefault, "Int")
    if (converted != needed)
        throw Error("The strategy text could not be converted to the ANSI code page.")
    if usedDefault
        throw Error("The strategy contains characters that the ANSI (CP0) file encoding cannot hold.")
    return buf
}

; Exact bytes of the file for an encoding name returned by SLE_StrategyReadFile (BOM included for UTF-8 and UTF-16).
SLE_StrategyEncode(text, encoding) {
    text := String(text)
    bom := []
    if (encoding = "UTF-8" || encoding = "UTF-8-RAW") {
        body := SLE_StrPutBytes(text, "UTF-8")
        if (encoding = "UTF-8")
            bom := [0xEF, 0xBB, 0xBF]
    } else if (encoding = "UTF-16" || encoding = "UTF-16-RAW") {
        body := SLE_StrPutBytes(text, "UTF-16")
        if (encoding = "UTF-16")
            bom := [0xFF, 0xFE]
    } else if (encoding = "UTF-16BE" || encoding = "UTF-16BE-RAW") {
        little := SLE_StrPutBytes(text, "UTF-16")
        body := Buffer(little.Size, 0)
        if little.Size
            DllCall("msvcrt\_swab", "Ptr", little, "Ptr", body, "Int", little.Size, "Cdecl")
        if (encoding = "UTF-16BE")
            bom := [0xFE, 0xFF]
    } else if (encoding = "CP0") {
        body := SLE_AnsiBytes(text)
    } else {
        throw Error("Unsupported strategy encoding: " encoding)
    }

    result := Buffer(bom.Length + body.Size, 0)
    for index, value in bom
        NumPut("UChar", value, result, index - 1)
    if (body.Size)
        DllCall("kernel32\RtlMoveMemory", "Ptr", result.Ptr + bom.Length, "Ptr", body, "UPtr", body.Size)
    return result
}

; MoveFileExW without MOVEFILE_REPLACE_EXISTING, so a file created meanwhile is never overwritten.
SLE_MoveNew(source, target) {
    ; MOVEFILE_WRITE_THROUGH (0x8)
    if !DllCall("kernel32\MoveFileExW", "WStr", source, "WStr", target, "UInt", 0x8, "Int") {
        code := A_LastError
        if (code = 80 || code = 183)
            throw SLE_ChangedOnDiskError("The file was created by someone else while it was being saved.")
        throw OSError(code, , "Could not replace " target)
    }
}

; Moves what is at target, whatever it is at that very instant, to the name kept and puts replacement in its place. Neither
; rename overwrites anything, so no version of anybody can be lost; target does not exist for the moment between both (under
; a millisecond). Returns 0 or the Windows error code; after an error, kept exists only if the first rename was done.
; Not ReplaceFileW: with two programs saving at once it overwrote versions the other one saved while it was working.
SLE_SwapFiles(target, replacement, kept) {
    ; Between the two renames a timer or the window closing could run another thread while the strategy is not at its path:
    ; the thread stays uninterruptible until both are done, and the previous setting comes back whatever happens.
    previous := Critical("On")
    try {
        if !DllCall("kernel32\MoveFileExW", "WStr", target, "WStr", kept, "UInt", 0, "Int")
            return A_LastError
        return DllCall("kernel32\MoveFileExW", "WStr", replacement, "WStr", target, "UInt", 0x8, "Int") ? 0 : A_LastError
    } finally {
        Critical(previous)
    }
}

; Returns a displaced version to its name, never over another file. "back", "taken" (there is something at path and kept was
; not touched) or "stuck" (kept can be neither renamed nor read).
SLE_PutBack(kept, path) {
    loop 5 {
        if DllCall("kernel32\MoveFileExW", "WStr", kept, "WStr", path, "UInt", 0x8, "Int")
            return "back"
        ; it cannot be renamed while somebody has it open; a copy only needs to read it
        if DllCall("kernel32\CopyFileW", "WStr", kept, "WStr", path, "Int", 1, "Int") {
            SLE_DeleteWithRetries(kept)
            return "back"
        }
        if FileExist(path)
            return "taken"
        Sleep(50 * A_Index)
    }
    return "stuck"
}

; Puts temp at path, where there was a file a moment ago. Returns { kept, error }:
;   kept   where the version it displaced is, "" when there was none (somebody had just deleted the file)
;   error  "" when temp is in place; otherwise the save failed AND the original is at kept, not at path
; Throws when the save failed and the strategy is at path as it was. kept: the free name for the displaced version. buf: the
; bytes of temp. swapFiles: SLE_SwapFiles or the double of a test.
SLE_ReplaceKeeping(temp, path, kept, buf, swapFiles) {
    ; One critical stretch from the swap to the put-back: when the swap fails half done, the strategy is missing from its path
    ; until it is back, and no gap between the error and the put-back may let another thread run.
    previous := Critical("On")
    try {
        code := swapFiles.Call(path, temp, kept)
        if (code = 0)
            return { kept: kept, error: "" }
        failure := OSError(code, , "Could not replace " path)
        if !FileExist(kept) {
            if FileExist(path)
                throw failure
            ; somebody deleted the strategy meanwhile: there is no version to lose, and it must not stay missing
            SLE_MoveNew(temp, path)
            return { kept: "", error: "" }
        }
        ; half done: the original was moved to kept and the new file did not take its place
        put := SLE_PutBack(kept, path)
    } finally {
        Critical(previous)
    }
    if (put = "back")
        throw failure
    if (put = "taken")
        return { kept: kept, error: SLE_ChangedOnDiskError("The file was created by someone else while it was being saved.") }
    ; The original is out of reach: better the new version than no strategy at all. From memory, temp may be held as well.
    again := SLE_UniqueSibling(path, "sle-")
    try {
        SLE_WriteBytesVerified(again, buf)
        SLE_MoveNew(again, path)
    } catch as err {
        SLE_DeleteWithRetries(again)
        return { kept: kept, error: err }
    }
    SLE_DeleteWithRetries(temp)
    return { kept: kept, error: "" }
}

; The displaced file is the version that was backed up (current): it is deleted and the answer is "". It is another one
; (somebody saved at that instant) or current is not a Buffer: it goes to the backup folder and the answer is its path. When it
; cannot be read or copied it stays where it is and the answer is that path. Never throws.
SLE_SettleDisplaced(kept, path, current, backupDir) {
    if !FileExist(kept)
        return ""
    bytes := SLE_ReadBackWithRetries(kept, SLE_ReadUnlessWritten)
    if !(bytes is Buffer)
        return kept
    copy := ""
    if !(current is Buffer && SLE_BytesEqual(bytes, current)) {
        try {
            copy := SLE_WriteStrategyBackup(path, bytes, backupDir)
        } catch {
            return kept
        }
    }
    SLE_DeleteWithRetries(kept)
    return copy
}

; The bytes of a file nobody has open for writing. A program that still holds the old file could write to it after it was
; compared, so then this throws.
SLE_ReadUnlessWritten(path) {
    file := FileOpen(path, "r -w")
    try {
        bytes := Buffer(file.Length)
        file.Seek(0)      ; FileOpen leaves the position after a BOM
        if (bytes.Size && file.RawRead(bytes) != bytes.Size)
            throw Error("Short read from " path)
        return bytes
    } finally {
        file.Close()
    }
}

SLE_DeleteWithRetries(path) {
    loop 4 {
        try {
            FileDelete(path)
            return
        }
        Sleep(50 * A_Index)
    }
}

; Reads the file back after the swap. Antivirus or OneDrive can hold it for a moment, so it retries a few times with short
; waits. Returns the Buffer, or "" if it still cannot be read (the reason goes to lastError).
SLE_ReadBackWithRetries(path, readBack := "", &lastError := "") {
    lastError := ""
    loop 5 {
        try {
            return IsObject(readBack) ? readBack.Call(path) : FileRead(path, "RAW")
        } catch as err {
            lastError := err.Message
        }
        if (A_Index < 5)
            Sleep(50 * A_Index)
    }
    return ""
}

SLE_WriteBytesVerified(path, buf) {
    file := FileOpen(path, "w -rwd")
    try {
        written := buf.Size ? file.RawWrite(buf, buf.Size) : 0
        DllCall("kernel32\FlushFileBuffers", "Ptr", file.Handle)
    } finally {
        file.Close()
    }
    if (written != buf.Size)
        throw Error("Short write to " path)
    if !SLE_BytesEqual(FileRead(path, "RAW"), buf)
        throw Error("Verification failed for " path ": the bytes on disk differ from what was written.")
}

SLE_UniqueSibling(path, tag) {
    SplitPath(path, &name, &dir)
    loop {
        candidate := dir "\" name "." tag A_TickCount "-" Random(100000, 999999) ".tmp"
        if !FileExist(candidate)
            return candidate
    }
}

; Copies the bytes that are about to be replaced into the backup folder and verifies the copy.
SLE_WriteStrategyBackup(path, currentBytes, backupDir := "") {
    if (backupDir = "")
        backupDir := SLE_StrategyBackupDir()
    if !DirExist(backupDir)
        DirCreate(backupDir)
    if !DirExist(backupDir)
        throw Error("The backup folder could not be created: " backupDir)

    SplitPath(path, &name)
    stem := backupDir "\" name "." SLE_PathShortHash(path) "." FormatTime(, "yyyyMMdd-HHmmss") "-" Format("{:03}", A_MSec)
    candidate := stem ".strategy-lab.bak"
    counter := 1
    while FileExist(candidate) {
        candidate := stem "-" counter ".strategy-lab.bak"
        counter += 1
    }
    try {
        SLE_WriteBytesVerified(candidate, currentBytes)
    } catch as err {
        try FileDelete(candidate)
        throw err
    }
    return candidate
}

; Replaces a .strat without ever deleting it first: writes a unique temporary file next to it, verifies it, keeps a
; verified copy of the current bytes (unless options.backup is false), and swaps it in (SLE_SwapFiles).
; options: { backup: true, backupDir: "", expected: Buffer }. When "expected" differs from what is on disk,
; SLE_ChangedOnDiskError is thrown and nothing is touched. Any failure removes the temporary file and leaves the
; original as it was. Returns { path, backup, displaced, verified, unverifiedReason, journalError }: verified=false means the
; file WAS replaced but could not be read back to check it (not a failure; the host should say "saved, not verified").
; displaced is "" or the path of a version that was on disk at the instant of the swap and is not known to be the one in backup
; (somebody else saved then): the user has to be told where it is. journalError is "" or why the journal of this save could not
; be written (it is saved all the same). Test hooks in options: readBack(path), beforeReplace() and swapFiles(target,
; replacement, kept), which returns 0 or a Windows error code.
SLE_SafeWriteFile(path, buf, options := "") {
    if !(buf is Buffer)
        throw Error("SLE_SafeWriteFile needs a Buffer.")
    path := SLE_FullPath(path)
    SplitPath(path, , &dir, &ext)
    if (StrLower(ext) != "strat")
        throw Error("Strategies can only be saved with the .strat extension.")
    if (dir = "" || !DirExist(dir))
        throw Error("The destination folder does not exist: " dir)

    wantBackup := true
    backupDir := ""
    expected := ""
    readBack := ""
    beforeReplace := ""
    swapFiles := SLE_SwapFiles
    if IsObject(options) {
        if options.HasProp("swapFiles")
            swapFiles := options.swapFiles
        if options.HasProp("readBack")
            readBack := options.readBack
        if options.HasProp("beforeReplace")
            beforeReplace := options.beforeReplace
        if options.HasProp("backup")
            wantBackup := options.backup ? true : false
        if options.HasProp("backupDir")
            backupDir := options.backupDir
        if options.HasProp("expected")
            expected := options.expected
    }
    if (!(expected is Buffer) && !(expected is String && expected = ""))
        throw Error("options.expected must be a Buffer.")

    temp := ""
    backupPath := ""
    displaced := ""
    replaced := false
    unverified := ""
    journal := { path: "", file: "", error: "" }
    keepJournal := false
    try {
        attributes := FileExist(path)
        if InStr(attributes, "D")
            throw Error("The destination is a folder: " path)
        if InStr(attributes, "R")
            throw OSError(5, , "Could not replace " path)     ; a rename would not mind that it is read-only
        current := attributes ? FileRead(path, "RAW") : ""
        if (expected is Buffer && (!attributes || !SLE_BytesEqual(current, expected)))
            throw SLE_ChangedOnDiskError("The file changed on disk after it was opened.")

        temp := SLE_UniqueSibling(path, "sle-")
        SLE_WriteBytesVerified(temp, buf)
        for flag in ["H", "S"] {
            if InStr(attributes, flag)
                try FileSetAttrib("+" flag, temp)
        }

        if (attributes && wantBackup)
            backupPath := SLE_WriteStrategyBackup(path, current, backupDir)
        kept := ""
        if attributes {
            kept := SLE_UniqueSibling(path, "sle-old-")
            journal := SLE_JournalBegin(path, kept, temp, backupPath, backupDir, buf)
        }
        if (attributes && (wantBackup || expected is Buffer)) {
            if !FileExist(path) || !SLE_BytesEqual(FileRead(path, "RAW"), current)
                throw SLE_ChangedOnDiskError("The file changed on disk while it was being saved.")
        }

        if IsObject(beforeReplace)
            beforeReplace.Call()
        ; Somebody else can still save between the last check and the swap: what was there is looked at afterwards.
        if !attributes {
            SLE_MoveNew(temp, path)
        } else {
            swap := SLE_ReplaceKeeping(temp, path, kept, buf, swapFiles)
            if IsObject(swap.error) {
                backupPath := ""      ; the original is not in its place: its backup stays too
                if (FileExist(kept) && !FileExist(path)) {
                    ; The strategy has no file at its path and the original is at kept: it is the only copy that can be put back by
                    ; name, so it is not touched (settling it would copy it to the backup and delete it) and the journal stays
                    ; for the next start to return it.
                    swap.error.Message .= " The version that was there is at " kept "."
                    keepJournal := true
                } else {
                    swap.error.Message .= " The version that was there is at " SLE_SettleDisplaced(kept, path, "", backupDir) "."
                    keepJournal := FileExist(kept) ? true : false      ; the next start of the Lab tries again
                }
                throw swap.error
            }
            kept := swap.kept
        }
        replaced := true
        temp := ""
        onDisk := SLE_ReadBackWithRetries(path, readBack, &readError)
        if (kept != "")
            displaced := SLE_SettleDisplaced(kept, path, current, backupDir)
        if !(onDisk is Buffer)
            unverified := "The file was replaced but could not be read back to verify it (" readError ")."
        else if !SLE_BytesEqual(onDisk, buf)
            throw Error("The saved file did not verify after replacing " path
                . (backupPath != "" ? ". The previous version is at " backupPath : "")
                . (displaced != "" ? ". Another version that was on disk is at " displaced : "") ".")
    } catch as err {
        if (temp != "")
            try FileDelete(temp)
        if (backupPath != "" && !replaced)
            try FileDelete(backupPath)
        throw err
    } finally {
        SLE_JournalEnd(journal, keepJournal)
    }
    return { path: path, backup: backupPath, displaced: displaced, verified: (unverified = ""), unverifiedReason: unverified
        , journalError: journal.error }
}

; ---------------------------------------------------------------------------------------------------------------------
; The journal of the swap. If this process (or the PC) dies between the two renames of SLE_SwapFiles the strategy does not exist
; and its content is next to it under another name. So every swap first writes down what it is about to do, in a file of its own
; that stays open and locked until the save ends: a journal that can be opened belongs to a save that died.
; ---------------------------------------------------------------------------------------------------------------------

SLE_SwapJournalDir() {
    global SLE_TestJournalDir
    return SLE_TestJournalDir != "" ? SLE_TestJournalDir : A_AppData "\Ultimate_Macro\StrategyLabEditor\SaveJournal"
}

; SHA-256 of a Buffer, in hexadecimal.
SLE_BytesHash(bytes) {
    digest := Buffer(32, 0)
    ; 0x41: BCRYPT_SHA256_ALG_HANDLE
    status := DllCall("bcrypt\BCryptHash", "Ptr", 0x41, "Ptr", 0, "UInt", 0, "Ptr", bytes, "UInt", bytes.Size, "Ptr", digest, "UInt", 32, "UInt")
    if status
        throw Error("SHA-256 failed (BCryptHash " status ")")
    hex := ""
    loop 32
        hex .= Format("{:02x}", NumGet(digest, A_Index - 1, "UChar"))
    return hex
}

; Never throws: a save goes on without a journal, and error says why there is none.
SLE_JournalBegin(target, kept, temp, backup, backupDir, buf) {
    journal := { path: "", file: "", error: "" }
    try {
        dir := SLE_SwapJournalDir()
        if !DirExist(dir)
            DirCreate(dir)
        bytes := SLE_StrPutBytes("SLE-SWAP-1`ntarget=" target "`nkept=" kept "`ntemp=" temp "`nbackup=" backup "`nbackupDir=" backupDir
            . "`nsha256=" SLE_BytesHash(buf) "`nend`n", "UTF-16")
        path := dir "\" FormatTime(, "yyyyMMdd-HHmmss") "-" Format("{:03}", A_MSec) "-" Random(100000, 999999) ".swap"
        journal.file := FileOpen(path, "w -rwd")
        journal.path := path
        written := journal.file.RawWrite(bytes)
        ; on the disk before the swap starts (asking for the handle empties the buffer of AutoHotkey)
        if (written != bytes.Size || !DllCall("kernel32\FlushFileBuffers", "Ptr", journal.file.Handle, "Int"))
            throw Error("The save journal could not be written: " path)
    } catch as err {
        SLE_JournalEnd(journal)
        journal.path := ""
        journal.error := err.Message
    }
    return journal
}

SLE_JournalEnd(journal, keep := false) {
    if IsObject(journal.file)
        journal.file.Close()
    journal.file := ""
    if (!keep && journal.path != "")
        SLE_DeleteWithRetries(journal.path)
}

; What a journal says, 0 unless it is whole and its names are the ones a save makes: files next to a .strat with a full path.
SLE_JournalParse(text) {
    if !RegExMatch(text, "^SLE-SWAP-1\ntarget=([^\n]+)\nkept=([^\n]+)\ntemp=([^\n]+)\nbackup=([^\n]*)\nbackupDir=([^\n]*)\nsha256=([0-9a-f]{64})\nend\n\z", &m)
        return 0
    target := m[1]
    if (SLE_FullPath(target) !== target || !RegExMatch(target, "i)^(?:[A-Z]:\\|\\\\).*\.strat$"))
        return 0
    for pair in [[m[2], target ".sle-old-"], [m[3], target ".sle-"]] {
        if (SubStr(pair[1], 1, StrLen(pair[2])) !== pair[2] || !RegExMatch(SubStr(pair[1], StrLen(pair[2]) + 1), "^\d+-\d+\.tmp$"))
            return 0
    }
    return { target: target, kept: m[2], temp: m[3], backup: m[4], backupDir: m[5], hash: m[6] }
}

; Finishes what a save that died left half done. The host calls it once when it starts, before it opens a strategy. Never throws
; and never overwrites; a file is deleted only when the same bytes are verified somewhere else. Returns
;   recovered  true when a strategy that was missing is back in its place
;   target     its path (the last one that was saved, when there were several)
;   message    what the user has to know, "" when there is nothing to say
;   entries    one { state, target, journal, message } per journal. States: recovered; cleaned (the save was done, or it had not
;              changed anything); in_use (a save that is under way in another instance); pending (it could not be looked at
;              now: the next start tries again); not_saved, conflict, missing, corrupt (a doubt: nothing was touched; the journal
;              is renamed to .seen, so it is said once)
SLE_RecoverSwap() {
    result := { recovered: false, target: "", message: "", entries: [] }
    names := ""
    loop files, SLE_SwapJournalDir() "\*.swap", "F"
        names .= A_LoopFilePath "`n"
    ; Newest first: when two saves of one strategy died, the last version that was in place is the one that goes back.
    for path in StrSplit(Sort(RTrim(names, "`n"), "R"), "`n") {
        if (path = "")
            continue
        entry := SLE_RecoverJournal(path)
        result.entries.Push(entry)
        if (entry.state = "recovered" && !result.recovered) {
            result.recovered := true
            result.target := entry.target
        }
        if (entry.message != "")
            result.message .= (result.message = "" ? "" : "`n") entry.message
    }
    return result
}

SLE_RecoverJournal(path) {
    entry := { state: "in_use", target: "", journal: path, message: "" }
    file := ""
    ; an antivirus can have it open for a moment; a save that is under way, for as long as it lasts
    loop 8 {
        try {
            file := FileOpen(path, "r -rwd")
            break
        }
        if !FileExist(path)
            break
        Sleep(20 * A_Index)
    }
    if !IsObject(file)
        return entry
    try {
        bytes := Buffer(Min(file.Length, 0x40000))
        file.Seek(0)
        if bytes.Size
            file.RawRead(bytes)
        told := SLE_JournalParse(bytes.Size ? StrGet(bytes, bytes.Size // 2, "UTF-16") : "")
        if IsObject(told) {
            entry.target := told.target
            SLE_RecoverEntry(told, entry)
        } else {
            entry.state := "corrupt"
            entry.message := "The journal of an interrupted save cannot be understood, so nothing was touched. If a strategy is missing, look for a .tmp file next to it or in the backups. The journal is " path ".seen"
        }
    } catch as err {
        entry.state := "pending"
        entry.message := "An interrupted save" (entry.target != "" ? " of " entry.target : "") " could not be checked (" err.Message "). Strategy Lab will try again when it starts."
    } finally {
        file.Close()
    }
    switch entry.state {
        case "recovered", "cleaned":
            SLE_DeleteWithRetries(path)
        case "pending":
        default:
            try FileMove(path, path ".seen", 1)
    }
    return entry
}

; told: the journal. Sets the state and the message of entry.
SLE_RecoverEntry(told, entry) {
    ; Missing has to stay missing: another instance may be between its own two renames right now.
    loop 3 {
        there := FileExist(told.target)
        if there
            break
        Sleep(40)
    }
    hasKept := FileExist(told.kept)
    unsaved := FileExist(told.temp) ? " The version that was being saved is at " told.temp "." : ""

    if (!there && hasKept) {
        put := SLE_PutBack(told.kept, told.target)
        if (put = "back") {
            entry.state := "recovered"
            entry.message := "The last save of " told.target " was interrupted. The strategy is back as it was before that save." unsaved
            return
        }
        if (put = "stuck") {
            entry.state := "pending"
            entry.message := "The last save of " told.target " was interrupted and the strategy is at " told.kept ", which another program has open. Strategy Lab will put it back when it starts again."
            return
        }
        there := FileExist(told.target)
    }
    if !there {
        SplitPath(told.target, , &dir)
        if !DirExist(dir) {
            entry.state := "pending"
            entry.message := "The last save of " told.target " was interrupted and its folder is not available now. Strategy Lab will look again when it starts."
            return
        }
        entry.state := "missing"
        entry.message := "The last save of " told.target " was interrupted and the strategy is not there."
            . (told.backup != "" && FileExist(told.backup) ? " The version before that save is at " told.backup "." : "") unsaved
        return
    }

    onDisk := InStr(there, "D") ? "" : SLE_ReadBackWithRetries(told.target, , &readError)
    if !(onDisk is Buffer || InStr(there, "D"))
        throw Error(readError)
    if (onDisk is Buffer && SLE_BytesHash(onDisk) = told.hash) {
        ; the save was done and only its cleaning was left, which is what SLE_SafeWriteFile does
        entry.state := "cleaned"
        if hasKept {
            backup := (told.backup != "" && FileExist(told.backup)) ? SLE_ReadBackWithRetries(told.backup) : ""
            displaced := SLE_SettleDisplaced(told.kept, told.target, backup, told.backupDir)
            if (displaced != "")
                entry.message := "The last save of " told.target " was interrupted after it was done. The version that was there before is at " displaced "."
            if (displaced = told.kept)
                entry.state := "pending"
        }
        if (unsaved != "") {
            copy := SLE_ReadBackWithRetries(told.temp)
            if (copy is Buffer && SLE_BytesHash(copy) = told.hash)
                SLE_DeleteWithRetries(told.temp)
        }
        return
    }
    if hasKept {
        entry.state := "conflict"
        entry.message := "The last save of " told.target " was interrupted and there is another file with that name now. Nothing was touched: the version before that save is at " told.kept "." unsaved
        return
    }
    entry.state := unsaved = "" ? "cleaned" : "not_saved"
    if (unsaved != "")
        entry.message := "The last save of " told.target " was interrupted before it changed the strategy." unsaved
}
