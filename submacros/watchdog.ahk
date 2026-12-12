#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon

ListLines(False)
KeyHistory(0)

#MaxThreads 1

CoordMode("Mouse", "Client")
CoordMode("Pixel", "Client")

SetWorkingDir(A_ScriptDir "\..\")

#Include  "%A_LineFile%\..\..\lib\ImageSearch\ImageSearch.ahk"
#Include "%A_LineFile%\..\..\lib\Gdip_All.ahk"
#Include "%A_LineFile%\..\..\lib\OCR.ahk"
#Include "%A_LineFile%\..\..\lib\Roblox.ahk"
#Include "%A_LineFile%\..\..\lib\TowerXP.ahk"
#Include "%A_LineFile%\..\..\lib\TowerXPRewards.ahk"
#Include "%A_LineFile%\..\..\lib\BatchProgress.ahk"
#Include "%A_LineFile%\..\..\lib\WebhookMentions.ahk"
#Include "%A_LineFile%\..\..\lib\WebhookPings.ahk"
#Include "%A_LineFile%\..\..\lib\JSON.ahk"
#Include "%A_LineFile%\..\..\lib\EarningsLog.ahk"
#Include "%A_LineFile%\..\..\lib\SafeExit.ahk"
#Include "%A_LineFile%\..\..\lib\LobbyGuard.ahk"
#Include "%A_LineFile%\..\..\lib\LossRestart.ahk"
#Include "%A_LineFile%\..\..\lib\RobloxErrorDialog.ahk"
#Include "%A_LineFile%\..\..\lib\MapMatch.ahk"

Opt := A_AppData "\Ultimate_Macro\Options"
SettingsFile := Opt "\Settings.tds"
global BotSettings := Opt "\Discord-Bot-Settings.ini"
global StateFile := A_AppData "\Ultimate_Macro\state.ini"

global WebhookLink := IniRead(SettingsFile, "Webhook", "Link", "")
tWebhook := IniRead(SettingsFile, "Webhook", "Enabled", 0)
global WebhookEnabled := (tWebhook = 1) ? true : false
global SendCurrenciesEnabled := IniRead(SettingsFile, "Webhook", "SendCurrencies", 1)
global WebhookScreenshots := IniRead(SettingsFile, "Webhook", "WebhookScreenshots", 1)
global WebhookTriumphScreenshots := IniRead(SettingsFile, "Webhook", "WebhookTriumphScreenshots", 1)
global WebhookSepatateTriumphScreenshots := IniRead(SettingsFile, "Webhook", "WebhookSepatateTriumphScreenshots", 0)
global WebhookLink2 := IniRead(SettingsFile, "Webhook", "Link2", "")

global LegacyMode := IniRead(SettingsFile, "Options", "LegacyMode", 0)

global botEnabled := IniRead(BotSettings, "Settings", "Enabled", 0)

global ResourcesDir := A_WorkingDir "\Resources"
global TriumphImg1 := ResourcesDir "\triumph.png"
global TriumphImg2 := ResourcesDir "\PlayAgain.png"
global YouLostImg := ResourcesDir "\YouLost.png"
global ReviveIMG := ResourcesDir "\use_revive_ticket.png"
global RestartImg := ResourcesDir "\Restart.png"
global RestartImg2 := ResourcesDir "\Restart2.png"
global cancel := ResourcesDir "\cancel.png"

pToken := Gdip_Startup()

OnExit(CleanupGdip)

; Deadline for the OCR's asynchronous WinRT waits: if Windows does not respond, WaitForAsync throws TimeoutError
; (reading the error dialog is already in a try) instead of leaving the watchdog hung.
; In a try: it is the first reference to the OCR class; if WinRT fails to initialize it, the watchdog must not die on startup.
try OCR.AsyncTimeoutMs := 5000

global ID := Random(0.0, 1.0)

if (A_Args.Length < 1) {
    MsgBox("You are not supposed to run it manually!")
    ExitApp()
}

MainPID := A_Args[1]

if (WebhookEnabled && WebhookLink != "" && WebhookScreenshots = "1") {
    screenshotDelay := Random(25000, 300000)
    SetTimer(TakeRandomScreenshot, screenshotDelay)
}

Sleep(15000)
Loop 60 {
    if WinExist("Roblox ahk_exe RobloxPlayerBeta.exe")
        break
    if WinExist("Roblox ahk_exe ApplicationFrameHost.exe")
        break
        
    Sleep(500)
}
loopCounter := 0
errorDialogHits := 0

Loop {
    getRobloxPos(,,&w,&h)

    loopCounter++ 

    ; At most one ini read per second (the loop runs every ~300 ms or more).
    if (Mod(loopCounter, 4) == 0 && WatchdogPhaseStuck(&stuckPhase))
        WatchdogLobbyFail("phase " stuckPhase " stuck")

    if (Mod(loopCounter, 15) == 0) {
        if !Integer(IniRead(StateFile, "State", "Running", 0)) {
            ExitApp()
        }
    }

    if RobloxCrashWindowShown() {
        if (WebhookEnabled && WebhookLink != "") {
            SendScreenshot(,"Roblox has crashed!")
        }
        WatchdogRestart("Roblox closed with an error")
        return
    }

    if !WinExist("Roblox ahk_exe RobloxPlayerBeta.exe") && !WinExist("Roblox ahk_exe ApplicationFrameHost.exe") {
        ; In "launch" the opening deadline belongs to Main; if it hangs, the phase limit expires and counts.
        if WatchdogDefersToMain() {
            Sleep(1000)
            continue
        }
        if (WebhookEnabled && WebhookLink != "") {
            SendScreenshot(,"Roblox is not running!")
        }
        WatchdogRestart("Roblox is not open")
        return
    }

    if (Mod(loopCounter, 3) == 0) {
        CoordMode("Pixel", "Screen")
        
        sw := A_ScreenWidth
        sh := A_ScreenHeight
        
        try {
            if ImageSearch(&FoundX, &FoundY, 0, 0, sw, sh, "*26 Resources/Disconnected.png") {
                CoordMode("Pixel", "Client")
                if (WebhookEnabled && WebhookLink != "") {
                    SendScreenshot(, "Disconnected, rejoining")
                }
                WatchdogRestart("disconnection")
                ExitApp()
            } else if ImageSearch(&FoundX, &FoundY, 0, 0, sw, sh, "*26 Resources/disconnected2.png") {
                CoordMode("Pixel", "Client")
                if (WebhookEnabled && WebhookLink != "") {
                    SendScreenshot(, "Disconnected, rejoining")
                }
                WatchdogRestart("disconnection")
                ExitApp()
            }
        } catch Error as err {
            CoordMode("Pixel", "Client")
        }
        
        CoordMode("Pixel", "Client")
    }

    ; Roblox error dialogs via OCR (kicked, idle, other account, join error, error code).
    ; Two positive reads in consecutive passes of this block are needed; an empty one resets the counter to zero.
    if (Mod(loopCounter, 6) == 1) {
        errorReason := ""
        try {
            errorReason := WatchdogErrorDialogCheck()
            if (errorReason = "") {
                errorDialogHits := 0
            } else {
                errorDialogHits++
            }
        } catch {
            errorReason := ""
            errorDialogHits := 0
        }
        ; Outside the try: if the notice or the restart fails halfway it is not hidden, and the loop does not carry on with Main closed.
        if (errorReason != "" && errorDialogHits >= 2) {
            if (WebhookEnabled && WebhookLink != "") {
                try SendScreenshot(, "Roblox error: " errorReason ", rejoining")
            }
            WatchdogRestart("Roblox error: " errorReason)
        }
    }

    if (Mod(loopCounter, 2) == 0) {
        resTriumph1 := AdvancedImageSearch(TriumphImg1, w * 0.2, h * 0.2, w * 0.6, h * 0.7)
        
        if (resTriumph1.status == "success" && resTriumph1.score > 0.7) {
            matchEnded := A_TickCount
            CloseMain()
            try LossRestartRecord(StateFile, SettingsFile, "Triumph")
            Sleep 1300
            try SendInfo("Triumph", matchEnded)
            BatchFinishMatch(SettingsFile, StateFile)
            RestartMain()
            ExitApp()
        }
    } else {
        ; YouLost first: the Play Again button also appears on the defeat screen, so a defeat
        ; must not be counted as a victory. PlayAgain only counts as Triumph if YouLost is not visible.
        resLost := AdvancedImageSearch(YouLostImg, w * 0.2, h * 0.2, w * 0.6, h * 0.7)

        if (resLost.status == "success" && resLost.score > 0.7) {
            matchEnded := A_TickCount
            CloseMain()
            try LossRestartRecord(StateFile, SettingsFile, "Loss")
            Sleep 1300
            try SendInfo("Loss", matchEnded)
            BatchFinishMatch(SettingsFile, StateFile)
            RestartMain()
            ExitApp()
        }

        Sleep 200
        resTriumph2 := AdvancedImageSearch(TriumphImg2, w * 0.2, h * 0.2, w * 0.6, h * 0.7)

        if (resTriumph2.status == "success" && resTriumph2.score > 0.7) {
            ; Play Again can appear before YouLost reaches 0.7 (animation): second look before declaring the victory.
            Sleep 300
            resLost2 := AdvancedImageSearch(YouLostImg, w * 0.2, h * 0.2, w * 0.6, h * 0.7)
            if (resLost2.status == "success" && resLost2.score > 0.7) {
                matchEnded := A_TickCount
                CloseMain()
                try LossRestartRecord(StateFile, SettingsFile, "Loss")
                Sleep 1300
                try SendInfo("Loss", matchEnded)
                BatchFinishMatch(SettingsFile, StateFile)
                RestartMain()
                ExitApp()
            }

            ; Play Again alone (without YouLost) does not prove the victory: triumph.png is checked once. If it shows up, it is Triumph
            ; as usual. If not, the result is ambiguous: the loss streak is neither incremented nor reset ("Unknown").
            ; The statistics (SendInfo "Triumph") and the shutdown stay the same; only the streak is left neutral.
            resTriumph3 := AdvancedImageSearch(TriumphImg1, w * 0.2, h * 0.2, w * 0.6, h * 0.7)
            triumphSeen := (resTriumph3.status == "success" && resTriumph3.score > 0.7)

            matchEnded := A_TickCount
            CloseMain()
            if triumphSeen {
                try LossRestartRecord(StateFile, SettingsFile, "Triumph")
            } else {
                try LossRestartRecord(StateFile, SettingsFile, "Unknown")
                try MacroLogWrite("Watchdog: Play Again without Triumph or YouLost; the loss streak is left untouched")
            }
            Sleep 1300
            try SendInfo("Triumph", matchEnded)
            BatchFinishMatch(SettingsFile, StateFile)
            RestartMain()
            ExitApp()
        }
    }

    if (Mod(loopCounter, 6) == 0) {
        resRevive := AdvancedImageSearch(ReviveIMG, w * 0.2, h * 0.2, w * 0.6, h * 0.7)

        if (resRevive.status == "success" && resRevive.score > 0.7) {
            resCancel := AdvancedImageSearch(cancel, w * 0.2, h * 0.2, w * 0.6, h * 0.7)
            
            if (resCancel.status == "success" && resCancel.score > 0.7) {
                ActivateRoblox()
                Click(resCancel.x, resCancel.y)
            }
        }
    }
    Sleep(300)
}

sX(baseX, Width := 1920) {
    getRobloxPos(&pX, &pY, &currentWidth, &currentHeight)
    return Round(baseX * (currentWidth / Width))
}

sY(baseY, Height := 1009) {
    getRobloxPos(&pX, &pY, &currentWidth, &currentHeight)
    return Round(baseY * (currentHeight / Height))
}

SendInfo(matchResult, matchEnded) {
    global SettingsFile
    towerReward := ""
    try towerReward := TowerXPReadReward(SettingsFile, StateFile)
    global WebhookLink, StateFile, SendCurrenciesEnabled, WebhookEnabled, WebhookSepatateTriumphScreenshots, WebhookLink2

    if (WebhookSepatateTriumphScreenshots = 1 && WebhookLink2 != "") {
        WebhookLink := WebhookLink2
    }

    mentionID := WebhookMentionSettings(SettingsFile)
    pingFlags := PingSettingsRead(SettingsFile)
    mapName := "Unknown"
    wrongMapLine := ""
    timeInSeconds := 0
    ocrTarget := ""
    coinVal := 0
    gemVal := 0
    expVal := 0

    timeCompleted_T := IniRead(StateFile, "State", "TimeWhenStartedPlaying", "Failed")

    if (timeCompleted_T != "Failed") {
        ms := Max(0, matchEnded - timeCompleted_T)

        total_seconds := ms // 1000
        timeInSeconds := total_seconds
        hours := total_seconds // 3600
        minutes := (total_seconds // 60) - (hours * 60)
        seconds := Mod(total_seconds, 60)
        
        timeCompleted := ""
        if (hours > 0)
            timeCompleted .= hours "h "
        if (minutes > 0 || hours > 0)
            timeCompleted .= minutes "m "
        timeCompleted .= seconds "s"
    } else {
        ; Without a start time the streak is not counted: only the win and loss flags mention.
        if mentionID != "" && WebhookEnabled && WebhookLink != "" && PingDecide(matchResult = "Triumph" ? "win" : "loss", pingFlags, 0).mention
            SendScreenshot(0, matchResult = "Triumph" ? "Match won." : "Match lost.", matchResult = "Triumph" ? 3066993 : 12434877, 0, mentionID)
        ; A victory without a start time still ends the streak; defeats are not counted here.
        if (matchResult = "Triumph")
            PingLossStreakReset(StateFile)
        return
    }

    IniDelete(StateFile, "State", "TimeWhenStartedPlaying")

    getRobloxPos(&pX, &pY, &w, &h)

    MouseMove(Round(w*0.5), Round(h*0.1),3)

    FoundX := 0
    FoundY := 0

    Loop 3 {
        Play_Again := AdvancedImageSearch(TriumphImg2, w * 0.2, h * 0.2, w * 0.6, h * 0.7)
        Restart := AdvancedImageSearch(RestartImg, w * 0.2, h * 0.2, w * 0.6, h * 0.7)
        Restart2 := AdvancedImageSearch(RestartImg2, w * 0.2, h * 0.2, w * 0.6, h * 0.7)

        if (Play_Again.status = "success" && Play_Again.score > 0.7) {
            FoundX := Play_Again.x
            FoundY := Play_Again.y
            break
        } else if (Restart.status = "success" && Restart.score > 0.7) {
            FoundX := Restart.x
            FoundY := Restart.y
            break
        } else if (Restart2.status = "success" && Restart2.score > 0.7) {
            FoundX := Restart2.x
            FoundY := Restart2.y
            break
        }
        Sleep(500)
    }

    if FoundY != 0 {
        ; The button is the vertical anchor. Reward cards sit left of the results panel center.
        buttonY := LegacyMode ? pY + FoundY : FoundY
        targetY := Max(pY, buttonY - Round(h * 0.28))
        cropHeight := Max(1, buttonY - Round(h * 0.045) - targetY)
        ocrTarget := ReadResultsCrop(pX + Round(w * 0.30), targetY, Round(w * 0.23), cropHeight)
        ocrInfo := ReadResultsCrop(pX + Round(w * 0.53), targetY, Round(w * 0.18), cropHeight)
        xpTop := Max(pY, buttonY - Round(h * 0.37))
        xpText := ReadResultsCrop(pX + Round(w * 0.36), xpTop, Round(w * 0.13), Max(1, targetY - xpTop + Round(h * 0.028)))

        if RegExMatch(ocrTarget, "i)(\d[\d,]*)\s*c[o0]ins?", &coinsMatch)
            coinVal := Integer(StrReplace(coinsMatch[1], ",", ""))
        
        if RegExMatch(ocrTarget, "i)(\d[\d,]*)\s*(?:[g6c]\s*[e30c]ms?|[c]\s*[c]\s*ms?)", &gemsMatch)
            gemVal := Integer(StrReplace(gemsMatch[1], ",", ""))

        if RegExMatch(xpText, "i)\+\s*(\d[\d,]*)\s*XP\b", &expMatch)
            || RegExMatch(ocrTarget, "im)(?<![+\d])\b(\d[\d,]*)[ \t]*XP\b", &expMatch)
            expVal := Integer(StrReplace(expMatch[1], ",", ""))

        mapName := "Unknown"

        mapList := [
        "Abandoned City", "Abyssal Trench", "Area 52", "Atlas Colosseum", "Autumn Falling", 
        "Badlands II", "Black Spot Exchange", "Candy Valley", "Cataclysm", "Chess Board", 
        "Construction Crazy", "Coral Deep", "Crossroads", "Crystal Cave", 
        "Cyber City", "Dead Ahead", "Derelict Outpost", "Deserted Village", "Dusty Bridges", 
        "Enchanted Forest", "Farm Lands", "Forest Camp", "Forgetten Docks", "Four Seasons", 
        "Fungi Island", "Gilded Path", "Grass Isle", "Simplicity", "Happy Home of Robloxia", "Harbor", "Honey Valley", 
        "Hot Spot", "Iceville", "Infernal Abyss", "Lay By", "Lighthaos", "Marshlands", "Mason Arch", "Medieval Times", "Meltdown", 
        "Midnight Issue", "Moon Base", "Musaceae Kingdom", "Necropolis", "Nether", "Night Station", 
        "Northern Lights", "Outskirts Commune", "Pier Pressure", "Pizza Party", "Polluted Wasteland II", 
        "Portland", "Retro Crossroads", "Retro Lighthouse", "Retro Rocket Arena", "Retro Stained Temple", 
        "Retro The Heights", "Retro Zone", "Rocket Arena", "Ruby Escort", "Sacred Mountains", 
        "Sky Islands", "Space City", "Spring Fever", "Stained Temple", "Sugar Rush", "Summer Castle", 
        "The Heavens", "The Heights", "Toyboard", "Tropical Industries", "Tropical Isles", "U-Turn", 
        "Unknown Garden", "Winter Abyss", "Winter Bridges", "Winter Stronghold", "Wrecked Battlefield", 
        "Wrecked Battlefield II", "Wretched Front"
    ]

        ; Longest names first: "Crossroads" must not win over "Retro Crossroads" (see lib\MapMatch.ahk).
        matchedMap := MapMatchFromText(ocrInfo, mapList)
        if (matchedMap != "")
            mapName := matchedMap

        ; Wrong-map warning (log and webhook line only): the macro stored the map it queued in [Earnings] Map when the match
        ; started (PlayStrategy). Empty or "Unknown" on either side = nothing to compare.
        expectedMap := Trim(IniRead(StateFile, "Earnings", "Map", ""))
        if (MapMismatch(mapName, expectedMap)) {
            try MacroLogWrite("Watchdog: wrong map: the results screen shows " mapName ", the macro expected " expectedMap)
            wrongMapLine := "Expected map: **" expectedMap "** (a different map was played)`n"
        }
    }

    totalTriumphs := IniRead(StateFile, "State", "TotalTriumphs", 0)
    totalLosses := IniRead(StateFile, "State", "TotalLosses", 0)
    
    if (matchResult = "Triumph") {
        totalTriumphs += 1
        IniWrite(totalTriumphs, StateFile, "State", "TotalTriumphs")
    } else if (matchResult = "Loss") {
        totalLosses += 1
        IniWrite(totalLosses, StateFile, "State", "TotalLosses")
    }
    ; Loss streak persisted in state.ini: a victory resets it. Decides whether this result mentions.
    lossStreak := PingLossStreakUpdate(StateFile, matchResult = "Triumph")
    pingDecision := PingDecide(matchResult = "Triumph" ? "win" : "loss", pingFlags, lossStreak)
    if !pingDecision.mention
        mentionID := ""
    
    savedCoins := IniRead(StateFile, "State", "Coins", 0)
    savedGems := IniRead(StateFile, "State", "Gems", 0)
    savedExp := IniRead(StateFile, "State", "EXP", 0)
    savedTime := IniRead(StateFile, "State", "TotalTimeSeconds", 0)
    
    totalCoins := savedCoins + coinVal
    totalGems := savedGems + gemVal
    totalExp := savedExp + expVal
    totalTime := savedTime + timeInSeconds
    
    IniWrite(totalCoins, StateFile, "State", "Coins")
    IniWrite(totalGems, StateFile, "State", "Gems")
    IniWrite(totalExp, StateFile, "State", "EXP")
    IniWrite(totalTime, StateFile, "State", "TotalTimeSeconds")

    strategyPath := IniRead(StateFile, "State", "Strategy", "")
    SplitPath(strategyPath, &strategyName)
    entry := Map("kind", "Match", "result", matchResult, "duration", timeInSeconds,
        "strategy", strategyName, "preset", IniRead(SettingsFile, "Earnings", "Preset", ""),
        "map", mapName = "Unknown" ? IniRead(StateFile, "Earnings", "Map", "") : mapName,
        "difficulty", IniRead(StateFile, "Earnings", "Difficulty", ""),
        "timescaleUsed", Integer(IniRead(StateFile, "Earnings", "TimescaleUsed", 0)))
    if IsSet(expMatch) && IsObject(expMatch)
        entry["playerXP"] := expVal
    if IsSet(coinsMatch) && IsObject(coinsMatch)
        entry["coins"] := coinVal
    if IsSet(gemsMatch) && IsObject(gemsMatch)
        entry["gems"] := gemVal
    if RegExMatch(towerReward, "i)^(.+?) \+(\d+) Tower XP", &towerMatch) {
        entry["tower"] := towerMatch[1]
        entry["towerXP"] := Integer(towerMatch[2])
    }
    for field, label in Map("timescale", "Timescale", "spin", "Spin") {
        if RegExMatch(ocrTarget, "im)^\s*\+?\s*(\d+)\s+" label "\s+Tickets?\s*$", &ticketMatch)
            entry[field] := Integer(ticketMatch[1])
    }
    try EarningsWrite(entry)

    autorunStart := IniRead(StateFile, "State", "StartTime", 0)
    coinsPerHour := 0, gemsPerHour := 0, expPerHour := 0
    if (autorunStart > 0) {
        elapsedMs := A_TickCount - autorunStart
        elapsedHours := elapsedMs / 3600000
        if (elapsedHours > 0.001) {
            coinsPerHour := Round(totalCoins / elapsedHours)
            gemsPerHour := Round(totalGems / elapsedHours)
            expPerHour := Round(totalExp / elapsedHours)
        }
    }
    
    totalMatches := totalTriumphs + totalLosses
    winrate := (totalMatches > 0) ? Round((totalTriumphs / totalMatches) * 100) : 0
    wlRatio := (totalLosses > 0) ? Round(totalTriumphs / totalLosses, 1) : totalTriumphs
    wlRatioStr := StrReplace(String(wlRatio), ".", ".")

    avgTimeStr := "0s"
    if (totalMatches > 0 && totalTime > 0) {
        avgSeconds := Round(totalTime / totalMatches)
        avgMinutes := Floor(avgSeconds / 60)
        avgRemSeconds := Mod(avgSeconds, 60)
        avgTimeStr := (avgMinutes > 0) ? avgMinutes "m " avgRemSeconds "s" : avgRemSeconds "s"
    }

    description := ""
    color := 12434877

    if (matchResult = "Triumph") {
        description := "### :trophy: TRIUMPH!"
        color := 3066993
    } else {
        description := "### :skull: YOU LOST!"
        color := 0xFF322E
    }

    if (SendCurrenciesEnabled = "1" || BatchGoal(SettingsFile, StateFile)) {
        description .= "`n"
        description .= "Map: **" mapName "**  Time Completed: **" timeCompleted "**`n"
        description .= wrongMapLine
        description .= (entry.Has("playerXP") ? "+" expVal " XP (+" totalExp ")" : "XP unreadable") "`n"
        description .= (entry.Has("coins") ? "+" coinVal " Coins (+" totalCoins ")" : "Coins unreadable")
            . "  " (entry.Has("gems") ? "+" gemVal " Gems (+" totalGems ")" : "Gems unreadable") "`n"
        description .= "-# Total Matches: " totalMatches ", wins: " totalTriumphs ", losses: " totalLosses ", W/R: " winrate "%, W/L ratio: " wlRatioStr ", " coinsPerHour " coins/h, " gemsPerHour " gems/h, " expPerHour " exp/h, avg. time: " avgTimeStr
    }

    if (pingDecision.streakHit)
        description .= "`n-# Loss Streak: " lossStreak

    if (WebhookEnabled && WebhookLink != "") {
        pBitmap := RobloxCaptureBitmap()
        if (pBitmap > 0) {
            SendScreenshot(pBitmap, description, color, WebhookTriumphScreenshots, mentionID)
            If IsSet(pBitmapInfo){
                Gdip_DisposeImage(pBitmapInfo)
            }
            Gdip_DisposeImage(pBitmap)
        } else
            SendScreenshot(0, description, color, 0, mentionID)
    }
    if (WebhookLink = WebhookLink2) {
        WebhookLink := IniRead(SettingsFile, "Webhook", "Link", "")
    }
}

ReadResultsCrop(x, y, width, height) {
    bitmap := Gdip_BitmapFromScreen(x "|" y "|" width "|" height)
    if bitmap <= 0
        return ""
    try {
        result := OCR.FromBitmap(bitmap, {lang: "en-US", scale: 4})
        return result.Text
    } catch {
        return ""
    } finally Gdip_DisposeImage(bitmap)
}

BinarizeTargetBitmap(pBitmap) {
    Gdip_GetImageDimensions(pBitmap, &w, &h)
    Rect := Buffer(16, 0)
    NumPut("int", 0, Rect, 0), NumPut("int", 0, Rect, 4)
    NumPut("int", w, Rect, 8), NumPut("int", h, Rect, 12)
    
    BitmapData := Buffer(A_PtrSize = 8 ? 32 : 24, 0)
    if DllCall("gdiplus\GdipBitmapLockBits", "Ptr", pBitmap, "Ptr", Rect, "UInt", 3, "Int", 0x26200A, "Ptr", BitmapData)
        return
        
    Scan0 := NumGet(BitmapData, A_PtrSize = 8 ? 16 : 12, "Ptr")
    Stride := NumGet(BitmapData, 8, "Int")
    
    Loop h {
        y := A_Index - 1
        Loop w {
            x := A_Index - 1
            offset := (y * Stride) + (x * 4)
            b := NumGet(Scan0 + offset, 0, "UChar")
            g := NumGet(Scan0 + offset, 1, "UChar")
            r := NumGet(Scan0 + offset, 2, "UChar")
            
            brightness := (r + g + b) / 3
            if (brightness > 200) { 
                NumPut("UChar", 255, Scan0 + offset, 0)
                NumPut("UChar", 255, Scan0 + offset, 1)
                NumPut("UChar", 255, Scan0 + offset, 2)
            } else {
                NumPut("UChar", 0, Scan0 + offset, 0)
                NumPut("UChar", 0, Scan0 + offset, 1)
                NumPut("UChar", 0, Scan0 + offset, 2)
            }
        }
    }
    DllCall("gdiplus\GdipBitmapUnlockBits", "Ptr", pBitmap, "Ptr", BitmapData)
}


TakeRandomScreenshot() {
    global WebhookEnabled, WebhookLink
    if (!WebhookEnabled || WebhookLink = "")
        return
    
    if (WebhookLink = WebhookLink2)
        WebhookLink := IniRead(SettingsFile, "Webhook", "Link", "")
    
    pBitmap := RobloxCaptureBitmap()
    if (pBitmap > 0) {
        SendScreenshot(pBitmap, "Automatic screenshot", 3447003)
        Gdip_DisposeImage(pBitmap)
    } else
        MacroLogWrite("Watchdog: automatic screenshot skipped, there is no Roblox window")
    
    screenshotDelay := Random(180000, 360000)
    SetTimer(TakeRandomScreenshot, screenshotDelay)
}

SendScreenshot(pBitmap?, description := "", color := 12434877, screenshot := WebhookScreenshots, mentionID := "") {
    global WebhookLink

    if !IsSet(pBitmap) {
        pBitmap := RobloxCaptureBitmap()
        if !pBitmap {
            MacroLogWrite("Watchdog: no Roblox window, notice sent without an image")
            screenshot := 0
        }
    }

    escapedDescription := StrReplace(description, "\", "\\")
    escapedDescription := StrReplace(escapedDescription, '"', '\"')
    escapedDescription := StrReplace(escapedDescription, "`n", "\n")

    fields := []

    if (screenshot == "0" || screenshot == 0) {
        payload_json := '{' WebhookMentionFields(mentionID) '"embeds": [{"description": "' escapedDescription '", "color": ' color '}]}'
        fields.Push(Map("name", "payload_json", "content-type", "application/json", "content", payload_json))
    } 
    else {
        payload_json := '{' WebhookMentionFields(mentionID) '"embeds": [{"description": "' escapedDescription '", "color": ' color ', "image": {"url": "attachment://screenshot.png"}}]}'
        fields.Push(Map("name", "payload_json", "content-type", "application/json", "content", payload_json))
        fields.Push(Map("name", "files[0]", "filename", "screenshot.png", "content-type", "image/png", "pBitmap", pBitmap))
    }
    
    CreateFormData(&postdata, &contentType, fields)

    if (screenshot != "0" && screenshot != 0) {
        try Gdip_DisposeImage(pBitmap)
    }

    try {
        whr := ComObject("WinHttp.WinHttpRequest.5.1")
        whr.Open("POST", WebhookLink "?wait=true", false)
        whr.SetRequestHeader("Content-Type", contentType)
        whr.SetTimeouts(90000, 60000, 60000, 60000)

        MaxAttempts := 3
        Loop MaxAttempts {
            try {
                whr.Send(postdata)
                break
            } catch as err {
                if (A_Index == MaxAttempts) {
                } else {
                    Sleep(2500)
                }
            }
        }
    }
}

CreateFormData(&retData, &contentType, fields) {
    charArray := StrSplit("0123456789abcdefghijklmnopqrstuvwxyz")
    boundary := ""
    Loop 12 {
        boundary .= charArray[Random(1, charArray.Length)]
    }
    
    hData := DllCall("GlobalAlloc", "UInt", 0x2, "UPtr", 0, "Ptr")
    DllCall("ole32\CreateStreamOnHGlobal", "Ptr", hData, "Int", 0, "PtrP", &pStream := 0, "UInt")
    
    for index, field in fields {
        str := "`r`n------------------------------" boundary "`r`n"
        str .= 'Content-Disposition: form-data; name="' field["name"] '"'
        
        if field.Has("filename")
            str .= '; filename="' field["filename"] '"'
        
        str .= "`r`n"
        str .= "Content-Type: " field["content-type"] "`r`n`r`n"
        
        if field.Has("content")
            str .= field["content"] "`r`n"
        
        length := StrPut(str, "UTF-8") - 1
        utf8 := Buffer(length)
        StrPut(str, utf8, "UTF-8")
        DllCall("shlwapi\IStream_Write", "Ptr", pStream, "Ptr", utf8.Ptr, "UInt", length, "UInt")
        
        if field.Has("pBitmap") {
            try {
                pFileStream := Gdip_SaveBitmapToStream(field["pBitmap"])
                DllCall("shlwapi\IStream_Size", "Ptr", pFileStream, "UInt64P", &size := 0, "UInt")
                DllCall("shlwapi\IStream_Reset", "Ptr", pFileStream, "UInt")
                DllCall("shlwapi\IStream_Copy", "Ptr", pFileStream, "Ptr", pStream, "UInt", size, "UInt")
                DllCall("ole32\IUnknown_Release", "Ptr", pFileStream)
            }
        }
    }
    
    str := "`r`n------------------------------" boundary "--`r`n"
    length := StrPut(str, "UTF-8") - 1
    utf8 := Buffer(length)
    StrPut(str, utf8, "UTF-8")
    DllCall("shlwapi\IStream_Write", "Ptr", pStream, "Ptr", utf8.Ptr, "UInt", length, "UInt")
    
    pStream := ""
    
    pData := DllCall("GlobalLock", "Ptr", hData, "Ptr")
    size := DllCall("GlobalSize", "Ptr", pData, "UPtr")
    
    retData := ComObjArray(0x11, size)  
    pvData := NumGet(ComObjValue(retData), 8 + A_PtrSize, "Ptr")
    DllCall("RtlMoveMemory", "Ptr", pvData, "Ptr", pData, "Ptr", size)
    
    DllCall("GlobalUnlock", "Ptr", hData)
    DllCall("GlobalFree", "Ptr", hData, "Ptr")
    
    contentType := "multipart/form-data; boundary=----------------------------" boundary
}

; "Roblox Crash" only counts if the window belongs to a Roblox process (not a browser tab).
RobloxCrashWindowShown() {
    try {
        for hwnd in WinGetList("Roblox Crash") {
            if RobloxShouldKill(WinGetProcessName("ahk_id " hwnd))
                return true
        }
    }
    return false
}

; Closes this project's Main: the received PID and the AutoHotkey processes running this Main.ahk.
StopMain() {
    global MainPID

    ; Orderly shutdown: Main releases the keys and exits with ExitApp (keeps the state). If it is still alive after 2 s, it is force-closed.
    prevHidden := A_DetectHiddenWindows
    DetectHiddenWindows(true)
    try {
        PostMessage(DllCall("RegisterWindowMessage", "Str", "UltimateMacro_SafeExit", "UInt"), 0, 0, , "ahk_pid " MainPID " ahk_class AutoHotkey")
        ProcessWaitClose(MainPID, 2)
    }
    DetectHiddenWindows(prevHidden)
    if ProcessExist(MainPID)
        try ProcessClose(MainPID)

    mainScript := A_WorkingDir "\Main.ahk"
    try {
        wmi := ComObjGet("winmgmts:")
        query := "SELECT * FROM Win32_Process WHERE Name = 'AutoHotkey.exe' OR Name = 'AutoHotkeyU64.exe' OR Name = 'AutoHotkeyU32.exe' OR Name = 'AutoHotkey64.exe' OR Name = 'AutoHotkey32.exe'"
        for process in wmi.ExecQuery(query) {
            try cmd := process.CommandLine
            catch
                continue
            if (AhkCmdLineIsScript(cmd, mainScript)) {
                try ProcessClose(process.ProcessId)
            }
        }
    }
}

CloseMain() {
    StopMain()
}

; true if Main has been in a pre-match phase longer than its limit. Reads Phase before PhaseAt (see PhaseSet).
WatchdogPhaseStuck(&phase) {
    global StateFile
    phase := IniRead(StateFile, "State", "Phase", "")
    phaseAt := IniRead(StateFile, "State", "PhaseAt", "")
    return PhaseIsStuck(phase, phaseAt, A_NowUTC, PhaseLobbyLimits())
}

; true if Main is in "launch" within its deadline: Roblox being absent is normal and nothing is done.
WatchdogDefersToMain() {
    global StateFile
    phase := IniRead(StateFile, "State", "Phase", "")
    phaseAt := IniRead(StateFile, "State", "PhaseAt", "")
    return PhaseDefersToMain(phase, phaseAt, A_NowUTC, PhaseLobbyLimits())
}

; Reads the center of the Roblox window via OCR and returns the error dialog reason ("" if there is none).
; Only captures if the pixels belong to Roblox: the capture uses screen coordinates and, if another window
; covers Roblox (even just a corner of the crop) or it is minimized, foreign pixels would be captured. That is why
; nine points are checked: a 3x3 grid over the crop (corners, side midpoints and center; the
; extremes sit 2 px inward). Roblox does not need to be active. Always frees the bitmap.
WatchdogErrorDialogCheck() {
    static noLangLogged := false
    rect := RobloxCaptureRect()
    if (rect = "")
        return ""
    parts := StrSplit(rect, "|")
    ; Crop: the central 50 %, from 25 % to 75 % of width and height (screen coordinates).
    x := Integer(parts[1]) + Round(Integer(parts[3]) * 0.25)
    y := Integer(parts[2]) + Round(Integer(parts[4]) * 0.25)
    w := Round(Integer(parts[3]) * 0.5)
    h := Round(Integer(parts[4]) * 0.5)
    if (w < 1 || h < 1)
        return ""

    ; The nine points of the crop's 3x3 grid must belong to the Roblox window
    ; (on UWP, to its top-level window).
    robloxTop := RobloxTopHwnd()
    if (!robloxTop)
        return ""
    points := [[x + 2, y + 2], [x + w // 2, y + 2], [x + w - 3, y + 2]
             , [x + 2, y + h // 2], [x + w // 2, y + h // 2], [x + w - 3, y + h // 2]
             , [x + 2, y + h - 3], [x + w // 2, y + h - 3], [x + w - 3, y + h - 3]]
    for pt in points {
        px := pt[1]
        py := pt[2]
        hit := DllCall("WindowFromPoint", "Int64", (py << 32) | (px & 0xFFFFFFFF), "Ptr")
        if (!hit)
            return ""
        if (DllCall("GetAncestor", "Ptr", hit, "UInt", 2, "Ptr") != robloxTop)
            return ""
    }

    ; OCR language: the first one starting with "en"; if none, the first available (the dialog usually appears
    ; in the system language and the error code pattern also recognizes Spanish).
    lang := ""
    firstLang := ""
    for availableLang in StrSplit(OCR.GetAvailableLanguages(), "`n", "`r") {
        if (availableLang = "")
            continue
        if (firstLang = "")
            firstLang := availableLang
        if (SubStr(availableLang, 1, 2) = "en") {
            lang := availableLang
            break
        }
    }
    if (lang = "")
        lang := firstLang
    if (lang = "") {
        if !noLangLogged {
            noLangLogged := true
            try MacroLogWrite("Watchdog: no OCR languages installed, Roblox error dialogs will not be detected")
        }
        return ""
    }
    if (SubStr(lang, 1, 2) != "en" && !noLangLogged) {
        noLangLogged := true
        try MacroLogWrite("Watchdog: no English OCR language; using " lang " to detect Roblox error dialogs")
    }

    bitmap := Gdip_BitmapFromScreen(x "|" y "|" w "|" h)
    if !(bitmap > 0)
        return ""
    text := ""
    try {
        text := OCR.FromBitmap(bitmap, {lang: lang, scale: 1.5}).Text
    } catch {
        text := ""
    } finally {
        Gdip_DisposeImage(bitmap)
    }
    return RobloxErrorDialogReason(text)
}

; Restart on anomaly (Roblox missing, crash, disconnection): before the match it counts as a lobby failure;
; in match or with no phase it stays as usual. Never returns: ends in RestartMain or ExitApp.
WatchdogRestart(reason) {
    global StateFile
    phase := IniRead(StateFile, "State", "Phase", "")
    if PhaseLobbyLimits().Has(phase)
        WatchdogLobbyFail(reason)
    RestartMain()
}

; Lobby failure seen from the watchdog: counts against the same budget as Main's LobbyFail.
; "retry" restarts Main; "stop" closes it, leaves Running=0 and the notice, and relaunches Main idle. Never returns.
WatchdogLobbyFail(reason) {
    global StateFile
    MacroLogWrite("Watchdog: lobby failure: " reason)
    if (LobbyFailRegister(StateFile) = "retry") {
        ; Main is closed before clearing the phase, so it does not rewrite it.
        StopMain()
        PhaseClear(StateFile)
        RestartMain()
    }
    StopMain()
    try IniWrite(0, StateFile, "State", "Running")
    try IniWrite("could not get past the lobby after 3 attempts (" reason ")", StateFile, "State", "StopReason")
    LobbyFailReset(StateFile)
    PhaseClear(StateFile)
    RestartMain()
}

RestartMain() {
    global SettingsFile

    StopMain()
    WebhookLink := IniRead(SettingsFile, "Webhook", "Link", "")
    tempWebhook := IniRead(SettingsFile, "Webhook", "Enabled", "OFF")
    WebhookEnabled := (tempWebhook = "1") ? true : false

    if (A_PtrSize == 4) {
    Run('"' A_WorkingDir '\submacros\AutoHotkey32.exe" "' A_WorkingDir '\Main.ahk"')
    } else {
        Run('"' A_WorkingDir '\submacros\AutoHotkey64.exe" "' A_WorkingDir '\Main.ahk"')
    }

    ExitApp()
}

CleanupGdip(exitReason, exitCode) {
    global pToken
    Gdip_Shutdown(pToken)
}

AdvancedImageSearch(templ, x, y, w, h, minScale := 0.0, maxScale := 0.0, scaleStep := 0.05) {
    if (LegacyMode) {
        nx := 0
        ny := 0

        score := ImageSearch(&nx, &ny, x, y, x+w, y+h, "*80 " templ)

        status := "failed"

        if score == 1
            status := "success"

        return {score: score, x: nx, y: ny, message: " ", status: status}
    } else {
        return AdvImageSearch(templ, x, y, w, h, minScale, maxScale, scaleStep)
    }
}
