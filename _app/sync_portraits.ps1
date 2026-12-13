param(
  [Parameter(Mandatory = $true)][string]$CatalogPath,
  [Parameter(Mandatory = $true)][string]$TowerDir,
  [Parameter(Mandatory = $true)][string]$TowerNames,
  [int]$Force = 0
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
# tds.wiki is the official, maintained wiki and is asked first. The Fandom wiki is outdated (new towers are missing or
# wrong there), so it is only a fallback for a tower that tds.wiki cannot serve a valid portrait for.
$wikiSources = @('https://tds.wiki', 'https://tds.fandom.com')
$wikiRoot = $wikiSources[0]

# Network time limits, in seconds. The host (StrategyEditorHost.ahk, SLE_SyncPortraits) kills the whole run after
# 45 s + 60 s per tower (never more than 300 s), so a tower gets a hard budget below its 60 s share: every call below
# is clipped to what is left of it (Get-Budget), and a host that fails to connect or times out is marked down for the
# rest of the run (Invoke-Wiki) instead of being paid for again by every tower.
# Worst case for one tower: $towerBudgetSec (55) + local work (< 3) < 60. With tds.wiki not answering, the whole run pays
# one failed call there (15 + 20 = 35 s) and then goes straight to Fandom; with both down it is 35 + 35 s once, not per tower.
$apiTimeoutSec = 15
$apiCurlMaxSec = 20
$imageTimeoutSec = 20
$imageCurlMaxSec = 25
$connectSec = 8
$towerBudgetSec = 55
$script:SourceDown = @{}
$script:TowerDeadline = $null
$script:WebpCodec = $null
$ua ='Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/151.0.0.0 Safari/537.36 UltimateMacroStrategyLab/0.5.5'
New-Item -ItemType Directory -Force -Path $TowerDir | Out-Null
$metaDir = Join-Path $TowerDir 'meta'
New-Item -ItemType Directory -Force -Path $metaDir | Out-Null
$logRoot = Join-Path $env:APPDATA 'Ultimate_Macro\StrategyEditor'
New-Item -ItemType Directory -Force -Path $logRoot | Out-Null
$log = Join-Path $logRoot 'standalone-portrait-sync.log'
Add-Type -AssemblyName System.Drawing

function Log([string]$Text) {
  try {
    Add-Content -LiteralPath $log -Encoding UTF8 -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $Text)
  }
  catch {
    Write-Verbose -Message "Portrait sync log append failed: $($_.Exception.Message)"
  }
}

function Safe-Key([string]$Value) {
  if ([string]::IsNullOrWhiteSpace($Value)) { return '' }
  return (($Value.Trim().ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-'))
}

function Read-Ini([string]$Path) {
  $result = [ordered]@{}
  $section = $null
  foreach ($raw in Get-Content -LiteralPath $Path) {
    $line = $raw.Trim()
    if (!$line -or $line.StartsWith(';') -or $line.StartsWith('#')) { continue }
    if ($line -match '^\[(.+)\]$') {
      $section = $Matches[1].Trim()
      if (!$result.Contains($section)) { $result[$section] = [ordered]@{} }
      continue
    }
    if ($section -and $line -match '^([^=]+)=(.*)$') {
      $result[$section][$Matches[1].Trim()] = $Matches[2].Trim()
    }
  }
  return $result
}

# Seconds a network call may take: the default, or what is left of this tower's budget when that is less.
function Get-Budget([int]$Default) {
  if ($null -eq $script:TowerDeadline) { return $Default }
  $left = [int][Math]::Floor(($script:TowerDeadline - (Get-Date)).TotalSeconds)
  if ($left -lt 2) { throw 'Tower time budget exhausted.' }
  return [Math]::Min($Default, $left)
}

function Invoke-Wiki([hashtable]$Params) {
  if ($script:SourceDown.ContainsKey($wikiRoot)) { throw "Wiki $wikiRoot is marked down for this run." }
  $parts = New-Object System.Collections.Generic.List[string]
  foreach ($key in $Params.Keys) {
    $parts.Add(([Uri]::EscapeDataString([string]$key) + '=' + [Uri]::EscapeDataString([string]$Params[$key])))
  }
  $parts.Add('format=json')
  $parts.Add('origin=*')
  $url = $wikiRoot + '/api.php?' + ($parts -join '&')
  $irmSec = Get-Budget $apiTimeoutSec
  try {
    return Invoke-RestMethod -UseBasicParsing -Uri $url -Headers @{
      'User-Agent' = $ua; 'Accept' = 'application/json'; 'Referer' = $wikiRoot + '/'
    } -TimeoutSec $irmSec
  }
  catch {
    # No HTTP response at all (refused, DNS, TLS, timeout) is what can mean "down"; a 404 or 500 means the host answers.
    $noResponse = ($null -eq $_.Exception.Response)
    $tmp = Join-Path $env:TEMP ('sle-wiki-' + [guid]::NewGuid().ToString('N') + '.json')
    try {
      $curlSec = Get-Budget $apiCurlMaxSec
      & curl.exe -L --fail --silent --show-error --compressed --connect-timeout ([Math]::Min($connectSec, $curlSec)) --max-time $curlSec `
        -A $ua -e ($wikiRoot + '/') -H 'Accept: application/json' -o $tmp $url
      $code = $LASTEXITCODE
      if ($code -ne 0 -or !(Test-Path -LiteralPath $tmp)) {
        # curl 22 is an HTTP error status; these are the ones where nothing answered. A call that was clipped by the
        # tower budget proves nothing about the host, so it does not mark it.
        $transport = @(6, 7, 28, 35, 51, 52, 55, 56, 58, 59, 60)
        if ($noResponse -and ($code -in $transport) -and $irmSec -ge $apiTimeoutSec -and $curlSec -ge $apiCurlMaxSec) {
          $script:SourceDown[$wikiRoot] = $true
          Log "wiki $wikiRoot did not answer (curl exit $code); skipped for the rest of this run"
        }
        throw 'Wiki API unavailable.'
      }
      return ([IO.File]::ReadAllText($tmp) | ConvertFrom-Json)
    }
    finally {
      Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    }
  }
}

function Normalize-FileTitle([string]$Title) {
  if ([string]::IsNullOrWhiteSpace($Title)) { return $null }
  if ($Title.StartsWith('File:')) { return $Title }
  return 'File:' + $Title
}

function Page-Images([string]$Page) {
  try {
    $r = Invoke-Wiki @{action = 'query'; titles = $Page; prop = 'images'; imlimit = 'max'; redirects = '1' }
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($po in $r.query.pages.PSObject.Properties.Value) {
      foreach ($img in @($po.images)) {
        if ($img.title) { $out.Add([string]$img.title) }
      }
    }
    return @($out)
  }
  catch {
    Log "page-images FAIL $Page :: $($_.Exception.Message)"
    return @()
  }
}

function Search-Files([string]$Query) {
  try {
    $r = Invoke-Wiki @{action = 'query'; list = 'search'; srsearch = $Query; srnamespace = '6'; srlimit = '30' }
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($item in @($r.query.search)) {
      if ($item.title) { $out.Add((Normalize-FileTitle([string]$item.title))) }
    }
    return @($out)
  }
  catch {
    Log "file-search FAIL $Query :: $($_.Exception.Message)"
    return @()
  }
}

function Primary-Image([string]$Page) {
  try {
    $r = Invoke-Wiki @{action = 'query'; titles = $Page; prop = 'pageimages'; piprop = 'name'; redirects = '1' }
    foreach ($po in $r.query.pages.PSObject.Properties.Value) {
      if ($po.pageimage) { return Normalize-FileTitle([string]$po.pageimage) }
    }
  }
  catch {
    Log "primary-image FAIL $Page :: $($_.Exception.Message)"
  }
  return $null
}

function Original-Url([string]$FileTitle) {
  $ft = Normalize-FileTitle $FileTitle
  if (!$ft) { return $null }
  $r = Invoke-Wiki @{action = 'query'; titles = $ft; prop = 'imageinfo'; iiprop = 'url' }
  foreach ($po in $r.query.pages.PSObject.Properties.Value) {
    $ii = @($po.imageinfo)
    if ($ii.Count -gt 0 -and $ii[0].url) {
      $u = [string]$ii[0].url
      # Fandom's CDN serves WebP unless asked for the original; tds.wiki serves the uploaded file as is.
      if ($wikiRoot -notlike '*fandom.com*') { return $u }
      if ($u.Contains('?')) { return $u + '&format=original' }
      return $u + '?format=original'
    }
  }
  return $null
}

function Get-Candidates([string]$Tower, [string]$Page) {
  $seen = @{}
  $out = New-Object System.Collections.Generic.List[string]

  function Add-Candidate([string]$Title) {
    $normalized = Normalize-FileTitle $Title
    if (!$normalized) { return }
    $key = $normalized.ToLowerInvariant()
    if ($seen.ContainsKey($key)) { return }
    $seen[$key] = $true
    $out.Add($normalized)
  }

  foreach ($title in @(Page-Images $Page)) { Add-Candidate $title }
  foreach ($title in @(Page-Images ($Page + '/Gallery'))) { Add-Candidate $title }

  # The IconIG / Default naming is Fandom's; the file search finds nothing useful on tds.wiki, so it is skipped there.
  if ($wikiRoot -like '*fandom.com*') {
    foreach ($q in @(
        ('"' + $Tower + '" IconIG'),
        ('"Default ' + $Tower + '"'),
        ($Tower + ' IconIG'),
        ($Tower + ' render')
      )) {
      foreach ($title in @(Search-Files $q)) { Add-Candidate $title }
    }
  }

  # The wiki's own main image of the tower page (tds.wiki: Default<Tower>0.png) is the strongest hint there is, so the
  # ranking is told which candidates came from there.
  $script:PrimaryTitles = @()
  foreach ($primary in @((Primary-Image $Page), (Primary-Image ($Page + '/Gallery')))) {
    Add-Candidate $primary
    if ($primary) { $script:PrimaryTitles += (Normalize-FileTitle $primary) }
  }
  return @($out)
}

# Pattern of the tower's own name inside a file name, whatever separators the file uses ("Gatling Gun", "GatlingGun").
function Tower-NamePattern([string]$Tower) {
  $letters = @(($Tower -replace '^(?i)Golden\s+', '') -replace '[^A-Za-z0-9]', '' | ForEach-Object { $_.ToCharArray() })
  if ($letters.Count -eq 0) { return $null }
  return (($letters | ForEach-Object { [regex]::Escape([string]$_) }) -join '[^A-Za-z0-9]*')
}

function Rank-Candidates([string]$Tower, [string[]]$Titles, [string[]]$Preferred = @()) {
  $golden = $Tower -match '^(?i)Golden\s+'
  $towerFull = ($Tower -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
  $towerBase = (($Tower -replace '^(?i)Golden\s+', '') -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
  $namePattern = Tower-NamePattern $Tower

  # The plain version of the tower is the wrong picture for a golden one, however well it scores: when "Golden X" is
  # asked for, only files that say "golden" are candidates at all. If none is usable the caller keeps what it has.
  if ($golden) { $Titles = @($Titles | Where-Object { $_ -match '(?i)golden' }) }

  $ranked = foreach ($title in $Titles) {
    $name = $title -replace '^File:', ''
    $flat = ($name -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
    # The keyword penalties below look at what is left once the tower's own name is removed: otherwise "gun" punishes
    # Minigunner, "ost" punishes Frost Blaster and "ui" punishes Pursuit.
    $rest = if ($namePattern) { [regex]::Replace($name, '(?i)' + $namePattern, '') } else { $name }
    $rest = $rest -replace '(?i)golden', ''   # "Golden" contains "old"; whether it is wanted is scored separately
    $score = 0
    $hasDefault = $name -match '(?i)default'
    $hasIconIG = $name -match '(?i)icon\s*ig|iconig'
    $hasGolden = $name -match '(?i)golden'

    if ($flat.Contains($towerFull)) { $score += 260 }
    elseif ($flat.Contains($towerBase)) { $score += 180 }
    elseif ($Preferred -notcontains (Normalize-FileTitle $title)) {
      # Not the wiki's main image and it does not name the tower: this is how "Customrender.png" or another tower's
      # picture ended up as a portrait. Such a file is never accepted (see the cut-off in the download loop).
      $score -= 5000
    }

    if ($hasIconIG) { $score += 420 }
    if ($hasDefault) { $score += 220 }
    if ($hasDefault -and $hasIconIG) { $score += 520 }
    if ($name -match '(?i)render|portrait|dynamic|static') { $score += 120 }
    if ($name -match '(?i)\.png$') { $score += 55 }
    elseif ($name -match '(?i)\.jpe?g$') { $score += 20 }

    if ($golden) {
      if ($hasGolden) { $score += 330 }
    }
    elseif ($hasGolden) {
      $score -= 650
    }

    # A file that starts with the tower's own name ("DefaultScout...", "ScoutIconIG", "GoldenScout...") is the tower itself;
    # one that starts with another word ("CoralPrincessSaboteur...", "HW24DefaultSlasher...") is a skin or a variant.
    $cleanStart = if ($golden) { "golden$towerBase" } else { "(default)?$towerBase" }
    if ($flat -match ('^' + $cleanStart)) { $score += 250 }
    if ($Preferred -contains (Normalize-FileTitle $title)) { $score += 300 }

    if ($rest -match '(?i)old|legacy|unused|outdated|deprecated|beta|concept|development') { $score -= 500 }
    if ($rest -match '(?i)skin|crate|plushie|plush|neko|bunny|ducky|pirate|galactic|prime|mage|fallen|blazing|loader|rudolph|lovestriker') { $score -= 360 }
    if ($rest -match '(?i)weapon|fist|gun|sound|voice|theme|ost|ogg|gif|emoji|badge|banner|face|ability|upgrade|level[1-9]|arrow|divider|line|button|ui') { $score -= 430 }
    if ($rest -match '(?i)thumbnail|promotional|trailer|gameicon|game icon') { $score -= 220 }
    if ($rest -match '(?i)bug|teaser|proof|unlock|lobby') { $score -= 300 }

    [pscustomobject]@{Title = (Normalize-FileTitle $title); Name = $name; Score = $score }
  }

  if ($null -eq $ranked) { return @() }
  # Equal scores (the undated "DefaultXIconIG" and its dated re-uploads) are ordered by the shorter, plain name and then
  # alphabetically, so the same tower gets the same portrait on every run.
  return @($ranked | Sort-Object @{Expression = 'Score'; Descending = $true}, @{Expression = { $_.Name.Length }}, @{Expression = { $_.Name.ToLowerInvariant() }})
}

# Among the candidates tied at the top score, the most recently uploaded file goes first: the plain "DefaultXIconIG" is
# often the old art and its dated re-upload ("...Aug26") the current one. On any API failure the order is left as it is.
function Prefer-Newest($Ranked) {
  $Ranked = @($Ranked)
  if ($Ranked.Count -lt 2) { return $Ranked }
  $topScore = $Ranked[0].Score
  $ties = @($Ranked | Where-Object { $_.Score -eq $topScore } | Select-Object -First 12)
  if ($ties.Count -lt 2) { return $Ranked }
  try {
    $r = Invoke-Wiki @{action = 'query'; titles = (($ties | ForEach-Object { $_.Title }) -join '|'); prop = 'imageinfo'; iiprop = 'timestamp' }
    $stamp = @{}
    foreach ($po in $r.query.pages.PSObject.Properties.Value) {
      $ii = @($po.imageinfo)
      if ($po.title -and $ii.Count -gt 0 -and $ii[0].timestamp) { $stamp[([string]$po.title).ToLowerInvariant()] = [string]$ii[0].timestamp }
    }
    if ($stamp.Count -eq 0) { return $Ranked }
    $ordered = @($ties | Sort-Object @{Expression = { if ($stamp.ContainsKey($_.Title.ToLowerInvariant())) { $stamp[$_.Title.ToLowerInvariant()] } else { '' } }; Descending = $true })
    $rest = @($Ranked | Where-Object { $ordered -notcontains $_ })
    return @($ordered + $rest)
  }
  catch {
    Log "newest-first FAIL :: $($_.Exception.Message)"
    return $Ranked
  }
}

function Image-Kind([string]$Path) {
  if (!(Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
  $b = [IO.File]::ReadAllBytes($Path)
  if ($b.Length -ge 8 -and $b[0] -eq 0x89 -and $b[1] -eq 0x50 -and $b[2] -eq 0x4E -and $b[3] -eq 0x47) { return 'png' }
  if ($b.Length -ge 3 -and $b[0] -eq 0xFF -and $b[1] -eq 0xD8 -and $b[2] -eq 0xFF) { return 'jpg' }
  if ($b.Length -ge 2 -and $b[0] -eq 0x42 -and $b[1] -eq 0x4D) { return 'bmp' }
  if ($b.Length -ge 12 -and $b[0] -eq 0x52 -and $b[1] -eq 0x49 -and $b[2] -eq 0x46 -and $b[3] -eq 0x46 -and
    $b[8] -eq 0x57 -and $b[9] -eq 0x45 -and $b[10] -eq 0x42 -and $b[11] -eq 0x50) { return 'webp' }
  return ''
}

function Download-Image([string]$Url, [string]$Target) {
  Remove-Item -LiteralPath $Target -Force -ErrorAction SilentlyContinue
  $webSec = Get-Budget $imageTimeoutSec
  try {
    Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $Target -Headers @{
      'User-Agent' = $ua; 'Accept' = 'image/png,image/jpeg,image/bmp,*/*;q=0.1'; 'Referer' = $wikiRoot + '/'
    } -TimeoutSec $webSec | Out-Null
  }
  catch {
    $curlSec = Get-Budget $imageCurlMaxSec
    & curl.exe -L --fail --silent --show-error --compressed --connect-timeout ([Math]::Min($connectSec, $curlSec)) --max-time $curlSec `
      -A $ua -e ($wikiRoot + '/') -H 'Accept: image/png,image/jpeg,image/bmp,*/*;q=0.1' -o $Target $Url
    if ($LASTEXITCODE -ne 0) { throw 'Image download failed.' }
  }
  if (!(Test-Path -LiteralPath $Target) -or (Get-Item -LiteralPath $Target).Length -lt 200) { throw 'Downloaded portrait was empty.' }
  if ((Image-Kind $Target) -eq 'webp') {
    Remove-Item -LiteralPath $Target -Force -ErrorAction SilentlyContinue
    $curlSec = Get-Budget $imageCurlMaxSec
    & curl.exe -L --fail --silent --show-error --compressed --connect-timeout ([Math]::Min($connectSec, $curlSec)) --max-time $curlSec `
      -A $ua -e ($wikiRoot + '/') -H 'Accept: image/png,image/jpeg,image/bmp,*/*;q=0.01' `
      -H 'Cache-Control: no-cache' -H 'Pragma: no-cache' -o $Target $Url
    if ($LASTEXITCODE -ne 0) { throw 'Original-image retry failed.' }
    if ((Image-Kind $Target) -eq 'webp') {
      Log 'Fandom kept WebP after original-format retry; WebView2 fallback may be used.'
    }
  }
}

function Get-VisualInfo([string]$Path) {
  $img = [System.Drawing.Image]::FromFile($Path)
  $preview = $null
  $g = $null
  try {
    if ($img.Width -lt 32 -or $img.Height -lt 32) { return [pscustomobject]@{Valid = $false; Reason = 'source too small'; Width = $img.Width; Height = $img.Height } }
    $ratio = $img.Width / [double]$img.Height
    if ($ratio -lt 0.24 -or $ratio -gt 4.2) { return [pscustomobject]@{Valid = $false; Reason = ('extreme aspect ratio ' + [Math]::Round($ratio, 2)); Width = $img.Width; Height = $img.Height } }

    $canvas = 128
    $preview = [System.Drawing.Bitmap]::new($canvas, $canvas, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($preview)
    $g.Clear([System.Drawing.Color]::Transparent)
    $scale = [Math]::Min($canvas / [double]$img.Width, $canvas / [double]$img.Height)
    $dw = [Math]::Max(1, [int][Math]::Round($img.Width * $scale))
    $dh = [Math]::Max(1, [int][Math]::Round($img.Height * $scale))
    $dx = [int][Math]::Floor(($canvas - $dw) / 2)
    $dy = [int][Math]::Floor(($canvas - $dh) / 2)
    $g.DrawImage($img, $dx, $dy, $dw, $dh)

    $minX = $canvas; $minY = $canvas; $maxX = -1; $maxY = -1; $visible = 0
    for ($y = 0; $y -lt $canvas; $y += 2) {
      for ($x = 0; $x -lt $canvas; $x += 2) {
        $a = $preview.GetPixel($x, $y).A
        if ($a -gt 20) {
          $visible++
          if ($x -lt $minX) { $minX = $x }; if ($x -gt $maxX) { $maxX = $x }
          if ($y -lt $minY) { $minY = $y }; if ($y -gt $maxY) { $maxY = $y }
        }
      }
    }
    if ($visible -lt 24 -or $maxX -lt $minX -or $maxY -lt $minY) { return [pscustomobject]@{Valid = $false; Reason = 'almost empty/transparent'; Width = $img.Width; Height = $img.Height } }
    $bboxW = ($maxX - $minX + 2) / [double]$canvas
    $bboxH = ($maxY - $minY + 2) / [double]$canvas
    if ($bboxW -lt 0.10 -or $bboxH -lt 0.10) { return [pscustomobject]@{Valid = $false; Reason = ('visible content too thin ' + [Math]::Round($bboxW, 2) + 'x' + [Math]::Round($bboxH, 2)); Width = $img.Width; Height = $img.Height } }
    return [pscustomobject]@{Valid = $true; Reason = 'ok'; Width = $img.Width; Height = $img.Height; VisibleW = $bboxW; VisibleH = $bboxH }
  }
  finally {
    if ($g) { $g.Dispose() }
    if ($preview) { $preview.Dispose() }
    if ($img) { $img.Dispose() }
  }
}

function Test-Portrait([string]$Path) {
  try {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf) -or (Get-Item -LiteralPath $Path).Length -lt 300) { return $false }
    $kind = Image-Kind $Path
    if ($kind -eq 'webp') {
      return (Get-Item -LiteralPath $Path).Length -ge 1000
    }
    if ($kind -notin @('png', 'jpg', 'bmp')) { return $false }
    $info = Get-VisualInfo $Path
    return [bool]$info.Valid
  }
  catch { return $false }
}

# WebP is decoded with WIC (System.Windows.Media.Imaging, PresentationCore), the same codec Windows uses: System.Drawing
# (GDI+) cannot read WebP. Test-Portrait only looks at the RIFF/WEBP signature and the size of a WebP, so a truncated file
# passes it; decoding it here is what proves it is a picture.
function Test-WebpCodec {
  if ($null -ne $script:WebpCodec) { return [bool]$script:WebpCodec }
  $script:WebpCodec = $false
  try {
    Add-Type -AssemblyName PresentationCore, WindowsBase
    # a 1x1 lossless WebP
    $bytes = [Convert]::FromBase64String('UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA==')
    $ms = New-Object IO.MemoryStream (, $bytes)
    try {
      $d = [System.Windows.Media.Imaging.BitmapDecoder]::Create($ms, [System.Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
      $script:WebpCodec = ($d.Frames[0].PixelWidth -eq 1)
    }
    finally { $ms.Dispose() }
  }
  catch { $script:WebpCodec = $false }
  return [bool]$script:WebpCodec
}

# Decodes every pixel of a WebP and writes it as PNG; throws when the file cannot be decoded (no codec, or corrupt).
function Convert-WebpToPng([string]$Source, [string]$PngOut) {
  Add-Type -AssemblyName PresentationCore, WindowsBase
  $fs = [IO.File]::Open($Source, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
  try {
    $decoder = [System.Windows.Media.Imaging.BitmapDecoder]::Create($fs, [System.Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
    $frame = New-Object System.Windows.Media.Imaging.FormatConvertedBitmap ($decoder.Frames[0], [System.Windows.Media.PixelFormats]::Bgra32, $null, 0)
    if ($frame.PixelWidth -lt 1 -or $frame.PixelHeight -lt 1) { throw 'WebP has no pixels.' }
    $encoder = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $encoder.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($frame))
    $out = [IO.File]::Create($PngOut)
    try { $encoder.Save($out) } finally { $out.Dispose() }
  }
  finally { $fs.Dispose() }
}

function Save-Optimized([string]$Source, [string]$Target) {
  $img = [System.Drawing.Image]::FromFile($Source)
  $bmp = $null
  $g = $null
  $tmpOut = $Target + '.tmp.png'
  try {
    $canvas = 256
    $pad = 10
    $usable = $canvas - 2 * $pad
    $scale = [Math]::Min($usable / [double]$img.Width, $usable / [double]$img.Height)
    $w = [Math]::Max(1, [int][Math]::Round($img.Width * $scale))
    $h = [Math]::Max(1, [int][Math]::Round($img.Height * $scale))
    $x = [int][Math]::Floor(($canvas - $w) / 2); $y = [int][Math]::Floor(($canvas - $h) / 2)
    $bmp = [System.Drawing.Bitmap]::new($canvas, $canvas, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::Transparent)
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.DrawImage($img, $x, $y, $w, $h)
    Remove-Item -LiteralPath $tmpOut -Force -ErrorAction SilentlyContinue
    $bmp.Save($tmpOut, [System.Drawing.Imaging.ImageFormat]::Png)
    if (!(Test-Portrait $tmpOut)) { throw 'Optimized portrait failed visual validation.' }
    Move-Item -LiteralPath $tmpOut -Destination $Target -Force
  }
  finally {
    if ($g) { $g.Dispose() }
    if ($bmp) { $bmp.Dispose() }
    if ($img) { $img.Dispose() }
    Remove-Item -LiteralPath $tmpOut -Force -ErrorAction SilentlyContinue
  }
}

# Bump this when the way a portrait is chosen changes: every cached portrait written under an older version (or with no
# meta at all, as the Fandom-only versions of this script left them) is chosen again on the next normal sync.
$selectionVersion = 3

# Was the cached portrait of this tower chosen by the current selection logic? A Fandom source counts as "not yet":
# it means tds.wiki had nothing valid at that time, so it is asked again.
function Test-CacheCurrent([string]$Key) {
  $path = Join-Path $metaDir ($Key + '.ini')
  if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return $false }
  try {
    $meta = Read-Ini $path
    if (!$meta.Contains('Portrait')) { return $false }
    $p = $meta['Portrait']
    $version = 0
    if (!$p.Contains('SelectionVersion') -or ![int]::TryParse([string]$p['SelectionVersion'], [ref]$version) -or $version -lt $selectionVersion) { return $false }
    if (!$p.Contains('Source') -or [string]::IsNullOrWhiteSpace([string]$p['Source'])) { return $false }
    if (([string]$p['Source']) -like '*fandom.com*') { return $false }
    return $true
  }
  catch { return $false }
}

function Write-Meta([string]$Key, [string]$Tower, [string]$SourceTitle, [string]$Source) {
  $path = Join-Path $metaDir ($Key + '.ini')
  $body = @"
[Portrait]
CacheVersion=2
SelectionVersion=$selectionVersion
Tower=$Tower
SourceTitle=$SourceTitle
Source=$Source
Validated=1
UpdatedAt=$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
"@
  [IO.File]::WriteAllText($path, $body, (New-Object Text.UTF8Encoding($false)))
}

try {
  if (!(Test-Path -LiteralPath $CatalogPath -PathType Leaf)) { throw 'Tower catalog missing.' }
  $ini = Read-Ini $CatalogPath

  $index = @{}
  foreach ($section in $ini.Keys) {
    $entry = $ini[$section]
    $index[(Safe-Key $section)] = $section
    if ($entry.Contains('display')) { $index[(Safe-Key ([string]$entry['display']))] = $section }
    if ($entry.Contains('aliases')) {
      foreach ($a in ([string]$entry['aliases']).Split('|')) {
        $k = Safe-Key $a
        if ($k) { $index[$k] = $section }
      }
    }
  }

  $success = 0
  $requested = @($TowerNames.Split('|') | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique)
  foreach ($tower in $requested) {
    $key = Safe-Key $tower
    $section = if ($index.ContainsKey($key)) { [string]$index[$key] } else { $tower }
    $entry = if ($ini.Contains($section)) { $ini[$section] } else { $null }
    $page = if ($entry -and $entry.Contains('wikiPage')) { [string]$entry['wikiPage'] } else { $tower }
    $base = Join-Path $TowerDir $key
    $target = $base + '.png'

    # A cached portrait that is replaced stays on disk until its replacement has been downloaded and validated:
    # $keepOld is the usable old one (kept when the new download fails), $dropOnFail an unusable one (removed then).
    $keepOld = $null
    $dropOnFail = $null
    $hasValidOld = $false
    $variants = @(@('.png', '.jpg', '.jpeg', '.bmp', '.webp') | ForEach-Object { $base + $_ } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
    # Any usable variant counts as the cached portrait (an unusable .png next to a good .jpg must not hide it): the success
    # cleanup below removes every other variant, and an undecoded WebP is never accepted while one of them is usable.
    $existing = $variants | Where-Object { Test-Portrait $_ } | Select-Object -First 1
    if (!$existing) { $existing = $variants | Select-Object -First 1 }
    if ($existing) {
      if (Test-Portrait $existing) {
        $hasValidOld = $true
        if (!$Force -and (Test-CacheCurrent $key)) {
          $success++; Log "portrait CACHE $tower -> $existing"; continue
        }
        if (!$Force) {
          Log "portrait STALE CACHE $tower -> $existing; choosing again"
          $keepOld = $existing
        }
      }
      elseif (!$Force) {
        Log "portrait INVALID CACHE $tower -> $existing; replacing"
        $dropOnFail = $existing
      }
    }

    $download = $base + '.download'
    $decoded = $download + '.png'
    $script:TowerDeadline = (Get-Date).AddSeconds($towerBudgetSec)
    try {
      $chosen = $null
      $finalPath = $null
      foreach ($source in $wikiSources) {
        $wikiRoot = $source
        if ($script:SourceDown.ContainsKey($source)) { Log "portrait skip $source for $tower (marked down)"; continue }
        if ((Get-Date) -ge $script:TowerDeadline) { Log "portrait time budget used up before $source for $tower"; break }
        $candidates = @(Get-Candidates $tower $page)
        $ranked = @(Prefer-Newest (Rank-Candidates $tower $candidates $script:PrimaryTitles))
        $attempts = 0
        foreach ($candidate in $ranked) {
          if ($attempts -ge 12) { break }
          if ($candidate.Score -le -1000) { break }
          if ($candidate.Score -lt 40 -and $attempts -gt 0) { break }
          $attempts++
          try {
            $url = Original-Url $candidate.Title
            if (!$url) { throw 'no original URL' }
            Download-Image $url $download
            $kind = Image-Kind $download

            if ($kind -eq 'webp') {
              if ($candidate.Score -lt 500) { throw 'WebP fallback rejected because candidate confidence is too low.' }
              # Decode it and go through the same checks as any PNG. A WebP that cannot be decoded never replaces a usable
              # portrait; only when the machine has no WebP codec at all and there is nothing to lose is the signature-only
              # check still accepted, as before.
              $converted = $false
              try {
                Convert-WebpToPng $download $decoded
                $converted = $true
              }
              catch {
                $why = $_.Exception.Message
                if ((Test-WebpCodec) -or $hasValidOld) { throw ('WebP could not be decoded (' + $why + '); the existing portrait is kept') }
                Log ("portrait WebP for " + $tower + " installed without decoding (no WebP codec on this machine): " + $why)
              }
              if ($converted) {
                if (!(Test-Portrait $decoded)) { throw 'Decoded WebP failed visual validation.' }
                Save-Optimized $decoded $target
                $finalPath = $target
              }
              else {
                $webpTarget = $base + '.webp'
                if (!(Test-Portrait $download)) { throw 'WebP fallback file was not usable.' }
                Move-Item -LiteralPath $download -Destination $webpTarget -Force
                $finalPath = $webpTarget
              }
            }
            else {
              if (!(Test-Portrait $download)) {
                $info = $null
                try {
                  $info = Get-VisualInfo $download
                }
                catch {
                  Write-Verbose -Message "Portrait visual diagnostics failed for $download`: $($_.Exception.Message)"
                }
                $why = if ($info) { [string]$info.Reason } else { 'visual validation failed' }
                throw $why
              }
              Save-Optimized $download $target
              $finalPath = $target
            }

            $chosen = [string]$candidate.Title
            break
          }
          catch {
            Log ("portrait candidate REJECT " + $tower + " <- " + $candidate.Title + " score=" + $candidate.Score + " (" + $source + ") :: " + $_.Exception.Message)
          }
          finally {
            Remove-Item -LiteralPath $download -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $decoded -Force -ErrorAction SilentlyContinue
          }
        }
        if ($chosen) { break }
        Log "portrait no usable candidate on $source for $tower"
      }

      if (!$chosen -or !$finalPath -or !(Test-Portrait $finalPath)) { throw "No validated portrait candidate found for '$tower' (wiki page '$page')." }
      foreach ($ext in @('.png', '.jpg', '.jpeg', '.bmp', '.webp')) {
        $variant = $base + $ext
        if ($variant -ne $finalPath) { Remove-Item -LiteralPath $variant -Force -ErrorAction SilentlyContinue }
      }
      Write-Meta $key $tower $chosen $source
      $success++
      Log "portrait OK $tower <- $chosen ($source)"
    }
    catch {
      if ($keepOld -and (Test-Path -LiteralPath $keepOld -PathType Leaf) -and (Test-Portrait $keepOld)) {
        $success++
        Log ("portrait KEPT OLD " + $tower + " -> " + $keepOld + " (replacement failed: " + $_.Exception.Message + ")")
      }
      else {
        if ($dropOnFail) { Remove-Item -LiteralPath $dropOnFail -Force -ErrorAction SilentlyContinue }
        Log ("portrait FAIL " + $tower + " :: " + $_.Exception.Message)
      }
    }
    finally {
      Remove-Item -LiteralPath $download -Force -ErrorAction SilentlyContinue
      Remove-Item -LiteralPath $decoded -Force -ErrorAction SilentlyContinue
    }
  }

  if ($success -lt 1 -and $requested.Count -gt 0) { exit 2 }
  exit 0
}
catch {
  Log ("SYNC ERROR :: " + $_.Exception.ToString())
  exit 3
}
