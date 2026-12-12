; Recognizes, from the text read by OCR, the Roblox error dialogs (disconnection, kick, idle, same account on
; another device, join error, failed teleport, error with a code). Pure function: no globals or side effects.
; Case-insensitive and tolerates the spaces OCR inserts ("Error Code :277", "ErrorCode: 279").

; Returns "" if the text is not a Roblox error dialog; otherwise a short reason in English.
; Needs a real dialog ANCHOR AND some dialog BUTTON word (Leave, Reconnect, Salir, Reconectar,
; Volver a conectar(se) - the Spanish ones match a Spanish Roblox client; whole word anywhere in the text: it does
; not prove it is the button, but chat and window titles rarely carry both anchor and button). Anchor: "Error Code"
; (or Spanish "Codigo de error", with or without accent) followed by an optional separator (: ; . ,) and 2 to 4
; digits (together with some button), OR "Disconnected" + "Reconnect" + "Leave" (all three, whole words). Player chat
; appears in the center of the screen ("lol I lost connection", "I got disconnected, reconnect pls") and another
; window's title ("Troubleshooting Roblox - Error Code: 277") has no buttons: they do not count.
; With an anchor, the specific rule gives the reason; if none matches, "error code N" or "disconnected". The game's
; own texts ("Error: That cannot be activated while stunned", "Cannot place here", a bare "Leave"...) do not count.
RobloxErrorDialogReason(text) {
    if !(text is String) || (text = "")
        return ""
    code := ""
    if RegExMatch(text, "i)(?:Error\s*Code|C.digo\s*de\s*error)\s*[:;.,]?\s*(\d{2,4})(?!\d)", &m)
        code := m[1]
    button := RegExMatch(text, "i)\b(?:Leave|Reconnect|Salir|Reconectar|Volver\s*a\s*conectar(?:se)?)\b")
    disconnected := RegExMatch(text, "i)\bDisconnected\b") && RegExMatch(text, "i)\bReconnect\b") && RegExMatch(text, "i)\bLeave\b")
    if !((code != "" && button) || disconnected)
        return ""
    if RegExMatch(text, "i)Same\s*account\s*launched")
        return "same account"
    if RegExMatch(text, "i)kicked\s*from\s*this")
        return "kicked"
    if RegExMatch(text, "i)disconnected\s*for\s*being\s*idle|Idle\s*for\s*\d")
        return "idle"
    if RegExMatch(text, "i)Join\s*Error")
        return "join error"
    if RegExMatch(text, "i)Lost\s*connection")
        return "lost connection"
    if RegExMatch(text, "i)Teleport\s*failed")
        return "teleport failed"
    if (code != "")
        return "error code " code
    return "disconnected"
}
