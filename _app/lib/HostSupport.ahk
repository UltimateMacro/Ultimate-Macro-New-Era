#Requires AutoHotkey v2.0
#Include %A_LineFile%\..\StrategySafety.ahk

; Small, window-free helpers of StrategyEditorHost.ahk, kept apart so tests\host_support.test.ahk can run them.

; JSON string literal. Every control character below 0x20 and the line separators U+2028 / U+2029 are escaped, so the
; text is valid JSON and a valid JavaScript string literal wherever the host pastes it.
SLE_JsonQuote(value) {
    s := String(value)
    s := StrReplace(s, "\", "\\")
    s := StrReplace(s, '"', '\"')
    if RegExMatch(s, "[\x00-\x1F\x{2028}\x{2029}]") {
        s := StrReplace(s, "`b", "\b")
        s := StrReplace(s, "`t", "\t")
        s := StrReplace(s, "`n", "\n")
        s := StrReplace(s, "`f", "\f")
        s := StrReplace(s, "`r", "\r")
        ; What is left (NUL and the rest of the controls, U+2028/2029) goes one character at a time: StrReplace cannot
        ; search for a NUL character.
        if RegExMatch(s, "[\x00-\x1F\x{2028}\x{2029}]") {
            out := ""
            loop StrLen(s) {
                code := NumGet(StrPtr(s), (A_Index - 1) * 2, "UShort")
                out .= (code < 32 || code = 0x2028 || code = 0x2029) ? Format("\u{:04x}", code) : SubStr(s, A_Index, 1)
            }
            s := out
        }
    }
    return '"' s '"'
}

; The answer of a host call that did not do what it was asked: code for the interface to decide, error for the user.
; extra = more members, each one with its leading comma.
SLE_ErrorJson(code, message, extra := "") {
    return '{"ok":false,"code":' SLE_JsonQuote(code) ',"error":' SLE_JsonQuote(message) extra "}"
}

; What to add to the message of a helper that was stopped at its deadline (run = the answer of SLE_RunBounded): nothing when
; Windows confirmed that all of it ended.
SLE_LeftRunningNote(run) {
    return run.treeVerified ? "" : " Part of it could not be confirmed as stopped and may still be running."
}

; --- navigation guard -------------------------------------------------------------------------------------------------
; Only the first load of ui/index.html may navigate. Reload (F5, Ctrl+R, context menu), history navigation and a file
; dropped on the window would all replace the page and drop what was not saved, so everything after the first load of the
; page is cancelled. Before it, only the placeholder page of the WebView wrapper (data: / about:blank) passes.
SLE_NavigationState() => { indexStarted: false, cancelled: 0 }

; true = let the navigation go ahead. state comes from SLE_NavigationState().
SLE_NavigationAllowed(state, uri) {
    uri := String(uri)
    if state.indexStarted {
        state.cancelled += 1
        return false
    }
    if RegExMatch(uri, "i)^https://ahk\.localhost/ui/index\.html(?:[?#].*)?$") {
        state.indexStarted := true
        return true
    }
    if RegExMatch(uri, "i)^(?:data:|about:blank$)")
        return true
    state.cancelled += 1
    return false
}

; --- exit guard ------------------------------------------------------------------------------------------------------
; Returns 1 when the exit must be cancelled (OnExit callbacks cancel with a non-zero return). confirmed: the user already
; answered the question (window close handler) or the UI already asked. ask(reason) -> true when the user accepts to lose
; the changes. A script that is dying from a runtime error is not asked: nothing could save it anyway.
SLE_ExitDecision(reason, dirty, confirmed, ask) {
    if (!dirty || confirmed)
        return 0
    if (reason = "Error")
        return 0
    return ask.Call(reason) ? 0 : 1
}

; --- document identity -------------------------------------------------------------------------------------------------
; Every strategy the host loads gets its own id (different on every load, kept when the text is only re-analysed). The UI
; sends it back with parse, save copy and overwrite; a request that carries another id belongs to a document that is no
; longer open and must change nothing.
SLE_NewDocId() {
    static counter := 0
    counter += 1
    return Format("{:X}-{:X}-{:04X}-{:X}", A_TickCount, DllCall("kernel32\GetCurrentProcessId", "UInt"), Random(0, 65535), counter)
}

SLE_DocIdMatches(doc, docId) {
    if !IsObject(doc) || !doc.HasProp("DocId") || doc.DocId = ""
        return false
    if IsObject(docId)
        return false
    return String(docId) == doc.DocId
}

SLE_StaleDocumentJson() {
    return '{"ok":false,"code":"stale_document","error":"Another strategy was opened meanwhile. Nothing was saved."}'
}

; --- start-up arguments --------------------------------------------------------------------------------------------------
; A relative strategy path is the caller's: it is resolved against the folder the caller started the host from, not
; against the host's own folder. baseDir = A_WorkingDir as it was before the host changed it. "" stays "".
SLE_ResolveStrategyArg(path, baseDir) {
    path := Trim(String(path))
    if (path = "")
        return ""
    path := StrReplace(path, "/", "\")
    if RegExMatch(path, "^(?:[A-Za-z]:\\|\\\\)")
        return SLE_FullPath(path)
    if (SubStr(path, 1, 1) = "\")
        return SLE_FullPath(SubStr(baseDir, 1, 2) path)
    return SLE_FullPath(RTrim(baseDir, "\") "\" path)
}
