#Requires AutoHotkey v2.0
; Reads the macro's active appearance theme for Strategy Lab. Read-only: nothing is written under %AppData%.
;
;   MacroThemeJson([settingsIni, bundledThemes, userThemes]) -> '{"id":..,"name":..,"scheme":"light|dark","colors":{..}}'
;   MacroThemeRead([settingsIni, bundledThemes, userThemes]) -> Map(id, name, scheme, colors) (colors is a Map)
;
; The search order and the checks are the ones in lib\Appearance.ahk (MacroAppearance.Load / Read / Validate): a
; bundled theme wins over a user theme with the same id, the id must match the macro's pattern, linked files are
; refused, theme.json may not exceed 64 KB, schemaVersion must be 1, every colour is six hex digits and the same
; text/background contrast pairs must hold. Missing, corrupt or "default" -> the macro's default colours. Never throws.
; Wallpaper and wording sections are not checked here (they are not used by the editor).
;
; lib\Appearance.ahk cannot be included on its own (it needs the macro's GUI, Gdip and Farming functions), so this file
; repeats the checks; tests\theme_macrotheme.test.ahk compares both implementations on every bundled theme.

#Include ..\..\lib\JSON.ahk

MacroThemeRoles() => ["background", "secondary", "chrome", "surface", "button", "hover", "border", "accent",
    "text", "muted", "error", "input", "inputText", "selected"]

MacroThemeDefaultColors() => Map("background", "121212", "secondary", "181818", "chrome", "0A0A0A",
    "surface", "202020", "button", "0E0E0F", "hover", "222222", "border", "333333", "accent", "3A86FF",
    "text", "FFFFFF", "muted", "888888", "error", "FF4D4D", "input", "181818", "inputText", "E2E4E7",
    "selected", "314662")

MacroThemeDefaultSettings() => A_AppData "\Ultimate_Macro\Appearance\appearance.ini"
MacroThemeDefaultUserThemes() => A_AppData "\Ultimate_Macro\Appearance\Themes"
MacroThemeDefaultBundled() {
    SplitPath(A_LineFile, , &libDir)
    SplitPath(libDir, , &appDir)
    SplitPath(appDir, , &macroDir)
    return macroDir "\Resources\Themes"
}

MacroThemeIdValid(id) => Type(id) = "String" && id ~= "iD)^[a-z0-9][a-z0-9_-]{0,39}$"

MacroThemeLuminance(hex) {
    rgb := Integer("0x" hex)
    total := 0
    for index, weight in [0.2126, 0.7152, 0.0722] {
        component := ((rgb >> (24 - index * 8)) & 255) / 255
        total += weight * (component <= 0.04045 ? component / 12.92 : ((component + 0.055) / 1.055) ** 2.4)
    }
    return total
}

MacroThemeContrast(first, second) {
    a := MacroThemeLuminance(first), b := MacroThemeLuminance(second)
    return (Max(a, b) + 0.05) / (Min(a, b) + 0.05)
}

; "light" when black text would read better on the background than white text.
MacroThemeScheme(background) => MacroThemeContrast(background, "000000") > MacroThemeContrast(background, "FFFFFF")
    ? "light" : "dark"

MacroThemeDefault() => Map("id", "default", "name", "Default", "scheme", MacroThemeScheme("121212"),
    "colors", MacroThemeDefaultColors())

; Throws on anything the macro would refuse. Returns Map(colors, name).
MacroThemeValidate(theme) {
    if !(theme is Map) || theme.Get("schemaVersion", 0) != 1
        throw Error("Expected a version 1 theme.")
    id := theme.Get("id", "")
    if !MacroThemeIdValid(id) || id = "default"
        throw Error("Invalid theme ID.")
    name := theme.Get("name", "")
    author := theme.Get("author", "")
    for value in [name, author] {
        if Type(value) != "String" || StrLen(value) > 80 || RegExMatch(value, "[\x00-\x1f]")
            throw Error("Check the theme name or author.")
    }
    if Trim(name) = ""
        throw Error("Check the theme name.")
    if !(theme.Get("colors", Map()) is Map)
        throw Error("Invalid colors.")
    for key, value in theme.Get("colors", Map()) {
        if Type(value) != "String" || !(value ~= "iD)^[a-f0-9]{6}$")
            throw Error("Use six hex digits for " key ".")
    }
    given := theme.Get("colors", Map())
    for pair in [["background", "121212", "text", "FFFFFF"], ["background", "121212", "muted", "888888"],
        ["secondary", "181818", "text", "FFFFFF"], ["button", "0E0E0F", "text", "FFFFFF"],
        ["input", "181818", "inputText", "E2E4E7"], ["selected", "314662", "inputText", "E2E4E7"]] {
        if MacroThemeContrast(given.Get(pair[1], pair[2]), given.Get(pair[3], pair[4])) < 4.5
            throw Error("Increase the contrast between " pair[1] " and " pair[3] ".")
    }
    colors := MacroThemeDefaultColors()
    for role in MacroThemeRoles() {
        if given.Has(role)
            colors[role] := StrUpper(given[role])
    }
    return Map("colors", colors, "name", name)
}

MacroThemeIsLinked(path) {
    try return InStr(FileGetAttrib(path), "L") > 0
    return true
}

MacroThemeReadFolder(root) {
    path := root "\theme.json"
    if MacroThemeIsLinked(root) || MacroThemeIsLinked(path)
        throw Error("Linked theme files are unsupported.")
    if FileGetSize(path) > 65536
        throw Error("The theme file is too large.")
    return MacroThemeValidate(JSON.Parse(FileRead(path, "UTF-8")))
}

MacroThemeRead(settingsIni := "", bundledThemes := "", userThemes := "") {
    if settingsIni = ""
        settingsIni := MacroThemeDefaultSettings()
    if bundledThemes = ""
        bundledThemes := MacroThemeDefaultBundled()
    if userThemes = ""
        userThemes := MacroThemeDefaultUserThemes()
    try {
        id := IniRead(settingsIni, "Appearance", "Theme", "default")
        if id != "default" && MacroThemeIdValid(id) {
            root := bundledThemes "\" id
            if !FileExist(root "\theme.json")
                root := userThemes "\" id
            read := MacroThemeReadFolder(root)
            colors := read["colors"]
            return Map("id", id, "name", read["name"], "scheme", MacroThemeScheme(colors["background"]),
                "colors", colors)
        }
    }
    return MacroThemeDefault()
}

MacroThemeJsonString(text) {
    text := StrReplace(text, "\", "\\")
    text := StrReplace(text, '"', '\"')
    return '"' text '"'
}

MacroThemeJson(settingsIni := "", bundledThemes := "", userThemes := "") {
    theme := MacroThemeRead(settingsIni, bundledThemes, userThemes)
    colors := ""
    for role in MacroThemeRoles()
        colors .= (colors = "" ? "" : ",") '"' role '":"' theme["colors"][role] '"'
    return '{"id":' MacroThemeJsonString(theme["id"]) ',"name":' MacroThemeJsonString(theme["name"])
        . ',"scheme":"' theme["scheme"] '","colors":{' colors '}}'
}
