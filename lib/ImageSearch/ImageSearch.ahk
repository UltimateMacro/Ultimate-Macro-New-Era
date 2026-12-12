#Requires AutoHotkey v2.0

#Include %A_LineFile%/../../Gdip_All.ahk
#Include %A_LineFile%/../../Gdip_ImageSearch.ahk
#Include %A_LineFile%/../../Roblox.ahk

; this library is for ImageSearch. it uses image_search.dll, which utilizes opencv to search for images and return a score. this dll and this lib make it possible to support any screen resolution.
; also, If the dll call fails, it falls back to Gdip_ImageSearch.
AdvImageSearch(templatePath, ax := 0, ay := 0, aw := 0, ah := 0, minScale := 0.0, maxScale := 0.0, scaleStep := 0.05) {
    static hOpenCV := 0
    static hModule := 0
    static isInitialized := false
    static useFallback := false
    static gdipToken := 0

    if (!isInitialized) {
        SplitPath(A_LineFile, , &dir)
        opencvPath := dir "\opencv_world500.dll"
        dllPath := dir "\image_search.dll"

        if (!FileExist(opencvPath) || !FileExist(dllPath)) {
            useFallback := true
        } else {
            DllCall("Kernel32.dll\SetDllDirectory", "Str", dir)
            
            hOpenCV := DllCall("LoadLibrary", "Str", opencvPath, "Ptr")
            hModule := DllCall("LoadLibrary", "Str", dllPath, "Ptr")
            
            DllCall("Kernel32.dll\SetDllDirectory", "Ptr", 0)
            
            if (!hOpenCV || !hModule) {
                useFallback := true
                if (hOpenCV) {
                    DllCall("FreeLibrary", "Ptr", hOpenCV)
                    hOpenCV := 0
                }
                if (hModule) {
                    DllCall("FreeLibrary", "Ptr", hModule)
                    hModule := 0
                }
            }
        }
        isInitialized := true
    }

    if !(hwnd := GetRobloxHWND())
        return {status: "error", message: "Roblox window not found", score: 0}

    try
        WinGetClientPos(&xC, &yC, &widthC, &heightC, "ahk_id " hwnd)
    catch
        return {status: "error", message: "Roblox window not found", score: 0}

    if (widthC <= 0 || heightC <= 0)
        return {status: "error", message: "Roblox window has no client area", score: 0}

    baseScale := heightC / 1009

    if (maxScale == 0.0) {
        maxScale := baseScale + 0.1
    }

    if (minScale == 0.0) {
        minScale := baseScale - 0.1
    }
    
    if (maxScale == 0.0 && minScale == 0.0) {
        scaleStep := 0.025
    }
    
    if (maxScale <= 1.0) {
        maxScale := 1.05
    }

    if (!useFallback) {
        structResult := Buffer(28, 0) 

        try {
            DllCall("image_search.dll\AdvancedImageSearch", 
                "AStr", templatePath, 
                "Int", xC, "Int", yC, "Int", widthC, "Int", heightC,
                "Int", ax, "Int", ay, "Int", aw, "Int", ah,
                "Float", Float(minScale), "Float", Float(maxScale), "Float", Float(scaleStep),
                "Ptr", structResult,
                "Cdecl")
                
            status := NumGet(structResult, 0, "Int")
            score  := NumGet(structResult, 4, "Float")
            x      := NumGet(structResult, 8, "Int")
            y      := NumGet(structResult, 12, "Int")
            w      := NumGet(structResult, 16, "Int")
            h      := NumGet(structResult, 20, "Int")
            scale  := NumGet(structResult, 24, "Float")
            
            if ((status == 1 || status == 2) && score >= 0.0) {
                return {
                    status: "success", 
                    score: Round(Float(score), 4), 
                    x: Integer(x), 
                    y: Integer(y), 
                    w: Integer(w), 
                    h: Integer(h), 
                    scale: Round(Float(scale), 4), 
                    message: "success"
                }
            } else if (status == 3 || status == 4) {
                return {
                    status: "success", 
                    score: Round(Float(score), 4), 
                    x: Integer(x), 
                    y: Integer(y), 
                    w: Integer(w), 
                    h: Integer(h), 
                    scale: Round(Float(scale), 4), 
                    message: "success"
                }
            } else {
                errMsg := "error! code: " status
                return {status: "error", code: status, message: errMsg, score: score}
            }
            
        } catch Error as err {
            useFallback := true
            if (hOpenCV) {
                DllCall("FreeLibrary", "Ptr", hOpenCV)
                hOpenCV := 0
            }
            if (hModule) {
                DllCall("FreeLibrary", "Ptr", hModule)
                hModule := 0
            }
        }
    }
    
    ; GDI+ Fallback
    if (useFallback) {
        ; Only one GDI+ startup per process (the system releases it on exit).
        if (!gdipToken) {
            try gdipToken := Gdip_Startup()
            if (!gdipToken)
                return {status: "error", message: "GDI+ failed to start", score: 0}
        }

        ; xC,yC are the real origin of the client on screen (they can be negative).
        pBitmapHaystack := Gdip_BitmapFromScreen(xC "|" yC "|" widthC "|" heightC)
        pBitmapTemplate := Gdip_CreateBitmapFromFile(templatePath)
        
        if (pBitmapHaystack < 1 || !pBitmapTemplate) {
            if (pBitmapHaystack >= 1)
                Gdip_DisposeImage(pBitmapHaystack)
            if (pBitmapTemplate)
                Gdip_DisposeImage(pBitmapTemplate)
            return {status: "error", message: "GDI+ failed to load images", score: 0}
        }
        
        Gdip_GetImageDimensions(pBitmapTemplate, &tW, &tH)
        
        region := ImgClampRegion(ax, ay, aw, ah, widthC, heightC)
        searchX1 := region.x1
        searchY1 := region.y1
        searchX2 := region.x2
        searchY2 := region.y2
        
        bestResult := {
            status: "error", 
            message: "image not found via gdip (gdip used as dll call fallback)", 
            score: 0
        }
        outputList := ""
        
        result := !region.valid ? 0 : Gdip_ImageSearch(
            pBitmapHaystack, 
            pBitmapTemplate, 
            &outputList, 
            searchX1, 
            searchY1, 
            searchX2, 
            searchY2,
            40
        )
        
        if (result > 0 && outputList != "") {
            firstMatch := StrSplit(StrSplit(outputList, "`n")[1], ",")
            sX := Integer(firstMatch[1])
            sY := Integer(firstMatch[2])
            
            centerX := sX + Integer(tW / 2)
            centerY := sY + Integer(tH / 2)
            
            bestResult := {
                status: "success",
                score: 1.0,
                x: Integer(centerX),
                y: Integer(centerY),
                w: Integer(tW),
                h: Integer(tH),
                scale: 1.0,
                message: "success (Gdip fallback)"
            }
        }
        
        Gdip_DisposeImage(pBitmapHaystack)
        Gdip_DisposeImage(pBitmapTemplate)
        
        return bestResult
    }
    
    return {status: "error", message: "Unknown error occurred", score: 0}
}

; Pure: clips the search region (ax,ay,aw,ah; aw/ah = 0 means up to the edge) to the widthC x heightC client.
; valid = false if the clipped region ends up empty.
ImgClampRegion(ax, ay, aw, ah, widthC, heightC) {
    x1 := Max(ax, 0)
    y1 := Max(ay, 0)
    x2 := Min((aw == 0) ? widthC : (ax + aw), widthC)
    y2 := Min((ah == 0) ? heightC : (ay + ah), heightC)
    return {x1: x1, y1: y1, x2: x2, y2: y2, valid: (x2 > x1 && y2 > y1)}
}
