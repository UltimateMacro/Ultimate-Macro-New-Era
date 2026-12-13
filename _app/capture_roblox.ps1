param(
    [Parameter(Mandatory = $true)][int]$X,
    [Parameter(Mandatory = $true)][int]$Y,
    [Parameter(Mandatory = $true)][int]$Width,
    [Parameter(Mandatory = $true)][int]$Height,
    [Parameter(Mandatory = $true)][string]$Target
)

$ErrorActionPreference = 'Stop'
if ($Width -lt 100 -or $Height -lt 100) { throw 'Roblox client rectangle is too small.' }
$dir = Split-Path -Parent $Target
if ($dir) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$tmp = $Target + '.capture.tmp.png'
Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue

Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class SLEDpi {
    [DllImport("user32.dll")]
    public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
}
public static class SLEWindow {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint processId);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr hwnd, StringBuilder text, int max);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hwnd, out RECT rect);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr hwnd, ref POINT point);
}
'@
try {
    [void][SLEDpi]::SetProcessDpiAwarenessContext([IntPtr](-4))
}
catch {
    Write-Verbose -Message "Per-monitor DPI awareness was unavailable; capture continues with the current process context: $($_.Exception.Message)"
}

# The window in front: process, title and client area in screen pixels. $null when there is none.
function Get-ForegroundWindowInfo {
    $hwnd = [SLEWindow]::GetForegroundWindow()
    $rect = New-Object SLEWindow+RECT
    $origin = New-Object SLEWindow+POINT
    if ($hwnd -eq [IntPtr]::Zero -or ![SLEWindow]::GetClientRect($hwnd, [ref]$rect) -or ![SLEWindow]::ClientToScreen($hwnd, [ref]$origin)) { return $null }
    [uint32]$processId = 0
    [void][SLEWindow]::GetWindowThreadProcessId($hwnd, [ref]$processId)
    $title = New-Object Text.StringBuilder 256
    [void][SLEWindow]::GetWindowTextW($hwnd, $title, $title.Capacity)
    return [pscustomobject]@{
        Process = [string](Get-Process -Id $processId -ErrorAction SilentlyContinue).ProcessName
        Title = $title.ToString()
        X = $origin.X; Y = $origin.Y; Width = $rect.Right; Height = $rect.Bottom
    }
}

# The same windows as lib\Roblox.ahk. The player has to be exactly where the host measured it; the Store app is measured by
# an inner window, so its frame only has to contain the rectangle.
function Test-RequestedRobloxInFront {
    $w = Get-ForegroundWindowInfo
    if (!$w -or $w.Title -cnotlike '*Roblox*') { return $false }
    if ($w.Process -eq 'RobloxPlayerBeta') {
        return $w.X -eq $X -and $w.Y -eq $Y -and $w.Width -eq $Width -and $w.Height -eq $Height
    }
    return $w.Process -eq 'ApplicationFrameHost' -and $X -ge $w.X -and $Y -ge $w.Y -and
        ($X + $Width) -le ($w.X + $w.Width) -and ($Y + $Height) -le ($w.Y + $w.Height)
}

function Copy-ScreenArea($Graphics, $X, $Y, $Width, $Height) {
    $Graphics.CopyFromScreen($X, $Y, 0, 0, [Drawing.Size]::new($Width, $Height), [Drawing.CopyPixelOperation]::SourceCopy)
}

$bmp = $null
$g = $null
$inFront = $false
try {
    $bmp = [Drawing.Bitmap]::new($Width, $Height, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [Drawing.Graphics]::FromImage($bmp)
    # The copy is by screen coordinates: with any other window in front it would be a picture of that window. Looked at on
    # both sides of the copy, and nothing is written to disk before the second look.
    if (Test-RequestedRobloxInFront) {
        Copy-ScreenArea $g $X $Y $Width $Height
        $inFront = Test-RequestedRobloxInFront
    }
    if ($inFront) { $bmp.Save($tmp, [Drawing.Imaging.ImageFormat]::Png) }
}
finally {
    if ($g) { $g.Dispose() }
    if ($bmp) { $bmp.Dispose() }
}

# The host only sees the exit code: 3 is this case, 1 is any other failure.
if (!$inFront) {
    [Console]::Error.WriteLine('roblox_not_foreground: the Roblox window was not the active one at the requested position, so nothing was captured.')
    exit 3
}
if (!(Test-Path -LiteralPath $tmp -PathType Leaf) -or (Get-Item -LiteralPath $tmp).Length -lt 1000) {
    throw 'Lossless Roblox capture was not created.'
}
Move-Item -LiteralPath $tmp -Destination $Target -Force
Write-Output $Target
