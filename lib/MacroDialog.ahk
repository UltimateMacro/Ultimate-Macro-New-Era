; Themed replacement for MsgBox so help popups, warnings and info boxes match the dark UI.
; Accepts the same options MsgBox does (numeric flags, "YesNo", "Iconi", "T60", ...) and
; returns the same strings ("OK", "Cancel", "Yes", "No", "Retry", "Abort", "Ignore", "Timeout").

MacroDialog(text, title := "", options := "") {
    global MainGui, AlwaysOnTop
    spec := MacroDialogParse(options)
    if (title = "")
        title := "Ultimate Macro"

    accent := spec.icon = "error" ? "FF4D4D" : spec.icon = "warning" ? "F0B429" : "3A86FF"
    background := MacroAppearance.Color("background", "121212")
    textColor := MacroAppearance.Color("text", "E2E4E7")
    width := StrLen(text) > 600 ? 560 : 440

    owner := 0
    try {
        if (IsSet(MainGui) && MainGui && DllCall("IsWindowVisible", "Ptr", MainGui.Hwnd))
            owner := MainGui.Hwnd
    }
    onTop := spec.topmost || !owner || AlwaysOnTop = 1

    dlg := Gui("-Caption +Border +ToolWindow" (onTop ? " +AlwaysOnTop" : "") (owner ? " +Owner" owner : ""))
    dlg.BackColor := background
    dlg.MarginX := 0, dlg.MarginY := 0

    dlg.Add("Progress", "x0 y0 w" width " h3 Background" accent, 0)
    dlg.SetFont("s10 w600 c" accent, "Segoe UI")
    caption := dlg.Add("Text", "x20 y14 w" (width - 40) " h24 0x200 +0x80 BackgroundTrans", title)
    caption.OnEvent("Click", (*) => PostMessage(0xA1, 2, , , dlg))

    dlg.SetFont("s9 w400 c" textColor, "Segoe UI")
    body := dlg.Add("Text", "x20 y44 w" (width - 40) " +0x80 BackgroundTrans", text)
    body.GetPos(, &bodyY, , &bodyH)

    state := {result: ""}
    buttonW := 96, buttonH := 30, gap := 8
    buttonY := bodyY + bodyH + 20
    x := width - 20 - spec.buttons.Length * buttonW - (spec.buttons.Length - 1) * gap
    dlg.SetFont("s9 w400", "Segoe UI")
    for index, name in spec.buttons {
        isDefault := index = spec.default
        btn := AppearanceDarkButton(dlg, "x" x " y" buttonY " w" buttonW " h" buttonH (isDefault ? " Default" : ""),
            TranslateText(name), isDefault)
        btn.OnEvent("Click", MacroDialogClose.Bind(state, dlg, name))
        x += buttonW + gap
    }
    cancelResult := spec.buttons.Length = 1 ? spec.buttons[1]
        : MacroDialogHas(spec.buttons, "Cancel") ? "Cancel" : MacroDialogHas(spec.buttons, "No") ? "No" : ""
    if (cancelResult != "") {
        dlg.OnEvent("Escape", MacroDialogClose.Bind(state, dlg, cancelResult))
        dlg.OnEvent("Close", MacroDialogClose.Bind(state, dlg, cancelResult))
    }

    height := buttonY + buttonH + 18
    position := "Center"
    if owner {
        try {
            WinGetPos(&ownerX, &ownerY, &ownerW, &ownerH, "ahk_id " owner)
            ; Show scales w/h by DPI but not x/y, so center using the scaled size.
            scale := A_ScreenDPI / 96
            position := "x" Round(ownerX + (ownerW - width * scale) / 2) " y" Round(ownerY + (ownerH - height * scale) / 2)
        }
    }

    hwnd := dlg.Hwnd
    if owner
        try WinSetEnabled(false, "ahk_id " owner)
    try {
        dlg.Show(position " w" width " h" height)
        closed := spec.timeout > 0 ? WinWaitClose("ahk_id " hwnd, , spec.timeout) : WinWaitClose("ahk_id " hwnd)
        if !closed {
            state.result := "Timeout"
            try dlg.Destroy()
        }
    } finally {
        if owner {
            try WinSetEnabled(true, "ahk_id " owner)
            try WinActivate("ahk_id " owner)
        }
    }
    return state.result != "" ? state.result : cancelResult != "" ? cancelResult : spec.buttons[1]
}

MacroDialogClose(state, dlg, result, *) {
    state.result := result
    try dlg.Destroy()
}

MacroDialogHas(list, value) {
    for item in list
        if (item = value)
            return true
    return false
}

MacroDialogParse(options) {
    spec := {buttons: ["OK"], icon: "", timeout: 0, topmost: false, default: 1}
    flags := 0, kind := -1
    if IsNumber(options) {
        flags := Integer(options)
    } else {
        for token in StrSplit(Trim(options), [" ", "`t"]) {
            if (token = "")
                continue
            if IsNumber(token)
                flags |= Integer(token)
            else if RegExMatch(token, "i)^T(\d+(?:\.\d+)?)$", &m)
                spec.timeout := Number(m[1])
            else if RegExMatch(token, "i)^Default([1-3])$", &m)
                spec.default := Integer(m[1])
            else if (token ~= "i)^(OK|O)$")
                kind := 0
            else if (token ~= "i)^(OKCancel|O/C|OC)$")
                kind := 1
            else if (token ~= "i)^(AbortRetryIgnore|A/R/I|ARI)$")
                kind := 2
            else if (token ~= "i)^(YesNoCancel|Y/N/C|YNC)$")
                kind := 3
            else if (token ~= "i)^(YesNo|Y/N|YN)$")
                kind := 4
            else if (token ~= "i)^(RetryCancel|R/C|RC)$")
                kind := 5
            else if (token = "Iconx")
                spec.icon := "error"
            else if (token = "Icon!")
                spec.icon := "warning"
            else if (token = "Iconi" || token = "Icon?")
                spec.icon := "info"
        }
    }
    if (kind = -1)
        kind := flags & 0xF
    spec.buttons := [["OK"], ["OK", "Cancel"], ["Abort", "Retry", "Ignore"], ["Yes", "No", "Cancel"],
        ["Yes", "No"], ["Retry", "Cancel"]].Get(kind + 1, ["OK"])
    if (spec.icon = "") {
        iconFlags := flags & 0xF0
        spec.icon := iconFlags = 0x10 ? "error" : iconFlags = 0x30 ? "warning" : "info"
    }
    if (flags & 0x100)
        spec.default := 2
    else if (flags & 0x200)
        spec.default := 3
    spec.default := Min(spec.default, spec.buttons.Length)
    spec.topmost := spec.topmost || (flags & 0x1000) || (flags & 0x40000)
    return spec
}
