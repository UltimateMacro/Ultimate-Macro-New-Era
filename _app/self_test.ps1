param(
  [string]$Root = "",
  [string]$AhkPath = "",
  [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Root)) { $Root = Split-Path -Parent $MyInvocation.MyCommand.Path }
$Root = [IO.Path]::GetFullPath($Root)
if ([string]::IsNullOrWhiteSpace($AhkPath)) {
  # The AutoHotkey that comes with the package (submacros\AutoHotkey64.exe next to Main.ahk).
  $AhkPath = Join-Path (Split-Path -Parent $Root) 'submacros\AutoHotkey64.exe'
}
$failures = New-Object System.Collections.Generic.List[string]
$checks = New-Object System.Collections.Generic.List[string]

function Pass([string]$Text) {
  $checks.Add($Text)
  if (!$Quiet) { Write-Host ("[OK] " + $Text) -ForegroundColor Green }
}
function Fail([string]$Text) {
  $failures.Add($Text)
  Write-Host ("[FAIL] " + $Text) -ForegroundColor Red
}

function Test-RequiredFile([string]$Relative, [int]$MinimumBytes = 20) {
  $path = Join-Path $Root $Relative
  if (!(Test-Path -LiteralPath $path -PathType Leaf)) { Fail "Missing $Relative"; return }
  if ((Get-Item -LiteralPath $path).Length -lt $MinimumBytes) { Fail "$Relative is unexpectedly small"; return }
  Pass "File $Relative"
}

function Test-PowerShellSyntax([string]$Relative) {
  $path = Join-Path $Root $Relative
  if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return }
  $tokens = $null
  $errors = $null
  [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors) | Out-Null
  if ($errors.Count -gt 0) {
    $details = ($errors | ForEach-Object { $_.Message }) -join '; '
    Fail "PowerShell syntax $Relative :: $details"
  }
  else { Pass "PowerShell syntax $Relative" }
}

function Test-AhkSyntax([string]$Relative) {
  if ([string]::IsNullOrWhiteSpace($AhkPath) -or !(Test-Path -LiteralPath $AhkPath -PathType Leaf)) {
    Fail "AutoHotkey validator is unavailable for $Relative"
    return
  }
  $path = Join-Path $Root $Relative
  if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return }
  $tag = [Guid]::NewGuid().ToString('N')
  $stdout = Join-Path $env:TEMP ("strategy-lab-ahk-$tag.out.txt")
  $stderr = Join-Path $env:TEMP ("strategy-lab-ahk-$tag.err.txt")
  # A load-time warning opens a dialog and hangs the validator; the wrapper sends warnings to stdout instead.
  $wrapper = Join-Path $env:TEMP ("strategy-lab-ahk-$tag.ahk")
  try {
    [IO.File]::WriteAllText($wrapper, "#Warn All, StdOut`n#Include `"$path`"`n", (New-Object Text.UTF8Encoding($true)))
    $ahkArguments = '/ErrorStdOut=UTF-8 /Validate "' + $wrapper + '"'
    $proc = Start-Process -FilePath $AhkPath -ArgumentList $ahkArguments -WorkingDirectory $Root -Wait -PassThru `
      -RedirectStandardOutput $stdout -RedirectStandardError $stderr -WindowStyle Hidden
    $errText = if (Test-Path -LiteralPath $stderr) { [IO.File]::ReadAllText($stderr) } else { '' }
    $outText = if (Test-Path -LiteralPath $stdout) { [IO.File]::ReadAllText($stdout) } else { '' }
    if ($proc.ExitCode -ne 0) {
      $detail = (($errText + "`n" + $outText).Trim())
      if ([string]::IsNullOrWhiteSpace($detail)) { $detail = "exit code $($proc.ExitCode)" }
      Fail "AutoHotkey /Validate $Relative :: $detail"
    }
    else { Pass "AutoHotkey /Validate $Relative" }
  }
  catch {
    Fail "AutoHotkey /Validate $Relative :: $($_.Exception.Message)"
  }
  finally {
    Remove-Item -LiteralPath $stdout, $stderr, $wrapper -Force -ErrorAction SilentlyContinue
  }
}

function Test-AhkScript([string]$Relative, [string]$Label) {
  if ([string]::IsNullOrWhiteSpace($AhkPath) -or !(Test-Path -LiteralPath $AhkPath -PathType Leaf)) {
    Fail "AutoHotkey runtime is unavailable for $Relative"
    return
  }
  $path = Join-Path $Root $Relative
  if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return }
  $tag = [Guid]::NewGuid().ToString('N')
  $stdout = Join-Path $env:TEMP ("strategy-lab-ahk-test-$tag.out.txt")
  $stderr = Join-Path $env:TEMP ("strategy-lab-ahk-test-$tag.err.txt")
  try {
    $ahkArguments = '/ErrorStdOut=UTF-8 "' + $path.Replace('"', '\"') + '"'
    $proc = Start-Process -FilePath $AhkPath -ArgumentList $ahkArguments -WorkingDirectory $Root -Wait -PassThru `
      -RedirectStandardOutput $stdout -RedirectStandardError $stderr -WindowStyle Hidden
    $errText = if (Test-Path -LiteralPath $stderr) { [IO.File]::ReadAllText($stderr) } else { '' }
    $outText = if (Test-Path -LiteralPath $stdout) { [IO.File]::ReadAllText($stdout) } else { '' }
    if ($proc.ExitCode -ne 0) {
      $detail = (($errText + "`n" + $outText).Trim())
      if ([string]::IsNullOrWhiteSpace($detail)) { $detail = "exit code $($proc.ExitCode)" }
      Fail "$Label :: $detail"
    }
    else { Pass $Label }
  }
  catch { Fail "$Label :: $($_.Exception.Message)" }
  finally { Remove-Item -LiteralPath $stdout, $stderr -Force -ErrorAction SilentlyContinue }
}

$required = @(
  'StrategyEditorHost.ahk', 'ui\index.html', 'ui\styles.css', 'ui\spatial-actions.css', 'ui\app.js', 'ui\spatial-actions.js',
  'ui\strat-text.js', 'ui\replay-status.js', 'ui\command-compat.js', 'ui\macro-coords.js', 'ui\theme.js', 'ui\action-map.js', 'ui\action-map.css', 'lib\MacroTheme.ahk', 'lib\HostSupport.ahk', 'lib\ReplayHost.ahk', 'lib\CameraLibrary.ahk', 'lib\MacroCamera.ahk', 'lib\MacroCameraCoords.ahk', 'lib\MacroCameraAlign.ahk',
  'tests\camera_library.test.ahk', 'tests\camera_wiring.test.ps1', 'tests\camera_ui_contract.test.js', 'tests\ui_coords_roundtrip.test.js', 'tests\macro_camera.test.ahk', 'tests\macro_camera_coords.test.ahk', 'tests\macro_coords.test.js', 'tests\macro_camera_align.test.ahk', 'tests\macro_camera_state.test.ahk',
  'lib\StrategySafety.ahk', 'tests\strategy_safe_write.test.ahk',
  'tests\strat_text.test.js', 'tests\strategy_save_contract.test.js',
  'tests\macro_coords.test.js',
  'tests\ui_coords_roundtrip.test.js',
  'tests\camera_ui_contract.test.js',
  'data\towers.ini', 'data\maps.ini', 'data\strategy_metadata.ini', 'lib\StrategyMetadata.ahk',
  '..\lib\SpatialActionContract.ahk', 'tests\spatial_action_contract.test.ahk',
  'lib\ProcessBounded.ahk', 'lib\ReplayRun.ahk', 'lib\GameInput.ahk', 'lib\CommandCompat.ahk', 'lib\ReplayInput.ahk',
  'tests\command_compat.test.ahk', 'tests\command_compat.test.js', 'tests\replay_skipped.test.ahk', 'tests\replay_skipped_ui.test.js', 'tests\replay_input.test.ahk', 'tests\replay_compat_contract.test.ps1', 'tests\support\command_compat_dump.ahk',
  'tests\replay_status.test.js', 'tests\process_bounded.test.ahk', 'tests\game_input.test.ahk', 'tests\replay_run.test.ahk',
  'tests\replay_run_process.test.ps1', 'tests\support\replay_run_probe.ahk', 'tests\replay_runner_status.test.ps1',
  'tests\replay_input_contract.test.ps1', 'tests\replay_host_contract.test.ps1', 'tests\replay_ui_contract.test.js',
  'capture_roblox.ps1', 'sync_portraits.ps1',
  'calibration\sandbox_replay.ahk', 'tests\logger_port.test.ps1', 'tests\qa_strategies.test.ps1',
  'tests\strategy_metadata.test.ps1', 'tests\replay_handler_registry.test.ps1',
  'tests\spatial_runtime_contract.test.ps1', 'tests\tower_selection_recovery.test.js',
  'tests\replay_selection_state.test.js', 'tests\moved_tower_continuity.test.js',
  'tests\theme_apply.test.js', 'tests\theme_contrast.test.js', 'tests\ui_css_rules.test.js', 'tests\ui_css_parse.js', 'tests\action_map.test.js',
  'tests\theme_macrotheme.test.ahk', 'tests\theme_macrotheme.test.ps1', 'tests\host_support.test.ahk', 'tests\replay_host.test.ahk', 'tests\host_guards_contract.test.ps1',
  'tests\ui_data_loss.test.js', 'tests\ui_action_wiring.test.js', 'tests\ui_layout.test.js', 'tests\ground_geometry.test.js', 'tests\build_zones.test.js',
  'tests\ground_view.test.js', 'tests\ground_ui.test.js', 'tests\geometry_zones_contract.test.js', 'tests\build_zones_library.test.ahk',
  'ui\ground-geometry.js', 'ui\build-zones.js', 'ui\ground-view.js', 'lib\BuildZones.ahk',
  'lib\SandboxMaps.ahk', 'lib\SandboxTour.ahk', '..\lib\OCR.ahk', 'tests\sandbox_maps.test.ahk', 'tests\sandbox_tour.test.ahk',
  'ui\map-tour.js', 'ui\map-tour.css', 'tests\map_tour.test.js',
  'lib\SandboxProbe.ahk', 'ui\zone-probe.js', 'tests\sandbox_probe.test.ahk', 'tests\zone_probe.test.js',
  '..\lib\AbilityCatalog.ahk', '..\lib\AbilityActions.ahk', 'lib\AbilityKeys.ahk', 'lib\RecordingKeys.ahk', 'lib\ReplayAbility.ahk',
  'ui\shortcuts.js', 'ui\shortcuts.css', 'tests\shortcuts.test.js', 'tests\ui_shortcuts.test.js', 'tests\recording_keys.test.ahk',
  'ui\step-model.js', 'ui\step-list.js', 'ui\step-list.css', 'ui\ability-keys.js', 'ui\ability-keys.css', 'ui\edit-session.js',
  'tests\step_model.test.js', 'tests\step_list.test.js', 'tests\edit_session.test.js',
  'tests\ui_steps.test.js', 'tests\ui_open_contract.test.js', 'tests\ui_late_answers.test.js', 'tests\ui_save_contract.test.js', 'tests\ui_keys_focus.test.js',
  'tests\replay_reasons.test.js', 'tests\ui_visual_details.test.js',
  'tests\tower_steps.test.js', 'tests\ui_map_keys.test.js', 'tests\tower_limits.test.js', 'tests\ui_tower_limits.test.js',
  'tests\ability_keys.test.js', 'tests\ability_keys.test.ahk', 'tests\ability_keys.test.ps1',
  'tests\replay_ability.test.ahk', 'tests\replay_ability_dump.ahk', 'tests\replay_ability_contract.test.ps1', 'tests\replay_ability_handler.test.ps1', 'tests\replay_runner_safety.test.ps1',
  'tests\capture_roblox.test.ps1', 'tests\support\replay_host_probe.ahk',
  'tests\host_behavior.test.ps1', 'tests\support\host_behavior_cases.ahk',
  'tests\command_compat_macro.test.ps1', 'tests\support\command_compat_cases.txt',
  'tests\suite_version.test.ps1',
  '..\Resources\swat_van_icon.png'
)
foreach ($rel in $required) { Test-RequiredFile $rel }

foreach ($rel in @('run_editor.ps1', 'self_test.ps1', 'capture_roblox.ps1', 'sync_portraits.ps1',
  'tests\strategy_metadata.test.ps1', 'tests\replay_handler_registry.test.ps1')) {
  Test-PowerShellSyntax $rel
}

Test-AhkSyntax 'StrategyEditorHost.ahk'
Test-AhkSyntax 'calibration\sandbox_replay.ahk'
Test-AhkSyntax '..\Main.ahk'
Test-AhkSyntax 'tests\spatial_action_contract.test.ahk'
Test-AhkScript 'tests\spatial_action_contract.test.ahk' 'Shared spatial-action state machine'
Test-AhkSyntax 'tests\strategy_safe_write.test.ahk'
Test-AhkScript 'tests\strategy_safe_write.test.ahk' 'Safe strategy writing'
foreach ($name in @('macro_camera', 'macro_camera_coords', 'macro_camera_state', 'macro_camera_align', 'camera_library')) {
  Test-AhkSyntax "tests\$name.test.ahk"
  Test-AhkScript "tests\$name.test.ahk" "Camera module: $name"
}
foreach ($name in @('host_support', 'theme_macrotheme', 'build_zones_library', 'ability_keys', 'recording_keys', 'replay_ability', 'command_compat')) {
  Test-AhkSyntax "tests\$name.test.ahk"
  Test-AhkScript "tests\$name.test.ahk" "Host/theme module: $name"
}
# sandbox_maps (18 s) is run by the project's battery, which kills this script at 120 s; only the quick one runs here
foreach ($name in @('sandbox_tour', 'sandbox_probe')) {
  Test-AhkSyntax "tests\$name.test.ahk"
  Test-AhkScript "tests\$name.test.ahk" "Sandbox maps module: $name"
}
foreach ($name in @('camera_wiring', 'capture_roblox', 'host_behavior', 'command_compat_macro', 'suite_version')) { Test-PowerShellSyntax "tests\$name.test.ps1" }

$htmlPath = Join-Path $Root 'ui\index.html'
$jsPath = Join-Path $Root 'ui\app.js'
if ((Test-Path $htmlPath) -and (Test-Path $jsPath)) {
  $html = [IO.File]::ReadAllText($htmlPath)
  $js = [IO.File]::ReadAllText($jsPath)
  $ids = @([regex]::Matches($html, '\bid="([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
  $duplicates = @($ids | Group-Object | Where-Object Count -gt 1 | ForEach-Object Name)
  if ($duplicates.Count) { Fail ('Duplicate HTML IDs: ' + ($duplicates -join ', ')) } else { Pass 'HTML IDs unique' }
  $refs = @([regex]::Matches($js, "\$\('([^']+)'\)") | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
  $missingRefs = @($refs | Where-Object { $_ -notin $ids })
  if ($missingRefs.Count) { Fail ('JavaScript references missing HTML IDs: ' + ($missingRefs -join ', ')) } else { Pass 'JavaScript/HTML ID contract' }

  if ($js -match 'clientX\s*\|\|\s*0\).*\+' -or $js -match 'imageX\s*\+\s*Number\(state\.calibration\.clientX') {
    Fail 'Calibration still adds screen client origin to .strat X/Y'
  }
  else { Pass 'Calibration X/Y remain client-local' }
}

Test-PowerShellSyntax 'tests\spatial_runtime_contract.test.ps1'

$node = Get-Command node.exe -ErrorAction SilentlyContinue
if (!$node) { $node = Get-Command node -ErrorAction SilentlyContinue }
$deno = Get-Command deno.exe -ErrorAction SilentlyContinue
if (!$deno) { $deno = Get-Command deno -ErrorAction SilentlyContinue }
# The slow ones (edit_session, ui_steps, ui_open_contract, ui_late_answers, ui_save_contract, ui_keys_focus, ui_map_keys, ui_tower_limits: more than a minute together)
# are only required above: run_editor.ps1 waits for this script before it opens the Lab, and ..\tests\strategy_lab.test.ps1 runs them all.
$jsTests = @(
  'tests\strategy_metadata.test.js',
  'tests\spatial_actions.test.js',
  'tests\tower_selection_recovery.test.js',
  'tests\replay_selection_state.test.js',
  'tests\moved_tower_continuity.test.js',
  'tests\strat_text.test.js',
  'tests\strategy_save_contract.test.js',
  'tests\theme_apply.test.js',
  'tests\theme_contrast.test.js',
  'tests\ui_css_rules.test.js',
  'tests\action_map.test.js',
  'tests\ui_data_loss.test.js',
  'tests\ui_action_wiring.test.js',
  'tests\ui_layout.test.js',
  'tests\ground_geometry.test.js',
  'tests\build_zones.test.js',
  'tests\zone_probe.test.js',
  'tests\ground_view.test.js',
  'tests\ground_ui.test.js',
  'tests\geometry_zones_contract.test.js',
  'tests\command_compat.test.js',
  'tests\step_model.test.js',
  'tests\step_list.test.js',
  'tests\tower_steps.test.js',
  'tests\tower_limits.test.js',
  'tests\ability_keys.test.js',
  'tests\shortcuts.test.js',
  'tests\ui_shortcuts.test.js',
  'tests\replay_reasons.test.js',
  'tests\ui_visual_details.test.js'
)
if ($node) {
  try {
    & $node.Source --check $jsPath 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { Fail 'JavaScript parser check failed' } else { Pass 'JavaScript syntax (node --check)' }
    foreach ($test in $jsTests) {
      & $node.Source (Join-Path $Root $test) 2>&1 | Out-Null
      if ($LASTEXITCODE -ne 0) { Fail "JavaScript test failed: $test" } else { Pass "JavaScript test $test" }
    }
  }
  catch { Fail "JavaScript syntax/test check :: $($_.Exception.Message)" }
}
elseif ($deno) {
  try {
    & $deno.Source check $jsPath (Join-Path $Root 'ui\spatial-actions.js') 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { Fail 'JavaScript parser check failed' } else { Pass 'JavaScript syntax (deno check)' }
    foreach ($test in $jsTests) {
      & $deno.Source run --allow-read --unstable-detect-cjs (Join-Path $Root $test) 2>&1 | Out-Null
      if ($LASTEXITCODE -ne 0) { Fail "JavaScript test failed: $test" } else { Pass "JavaScript test $test" }
    }
  }
  catch { Fail "JavaScript syntax/test check :: $($_.Exception.Message)" }
}
elseif (!$Quiet) {
  Write-Host '[INFO] Node.js/Deno not installed; skipped optional JavaScript checks.' -ForegroundColor DarkGray
}

try {
  & (Join-Path $Root 'tests\strategy_metadata.test.ps1') -Root (Split-Path -Parent $Root) 2>&1 | Out-Null
  Pass 'Path and action metadata contract'
}
catch { Fail "Path and action metadata contract :: $($_.Exception.Message)" }
try {
  & (Join-Path $Root 'tests\replay_handler_registry.test.ps1') -Root (Split-Path -Parent $Root) 2>&1 | Out-Null
  Pass 'Metadata/replay handler registry consistency'
}
catch { Fail "Metadata/replay handler registry consistency :: $($_.Exception.Message)" }
try {
  & (Join-Path $Root 'tests\logger_port.test.ps1') -Root (Split-Path -Parent $Root) 2>&1 | Out-Null
  Pass 'Normal macro logger port contract'
}
catch { Fail "Normal macro logger port contract :: $($_.Exception.Message)" }
try {
  & (Join-Path $Root 'tests\qa_strategies.test.ps1') -Root (Split-Path -Parent $Root) 2>&1 | Out-Null
  Pass 'QA strategy contract'
}
catch { Fail "QA strategy contract :: $($_.Exception.Message)" }
try {
  & (Join-Path $Root 'tests\spatial_runtime_contract.test.ps1') -Root (Split-Path -Parent $Root) 2>&1 | Out-Null
  Pass 'Shared spatial runtime integration contract'
}
catch { Fail "Shared spatial runtime integration contract :: $($_.Exception.Message)" }
try {
  & (Join-Path $Root 'tests\suite_version.test.ps1') -Root (Split-Path -Parent $Root) 2>&1 | Out-Null
  Pass 'Developer test suite version marker'
}
catch { Fail "Developer test suite version marker :: $($_.Exception.Message)" }

$mainPath = Join-Path (Split-Path -Parent $Root) 'Main.ahk'
$mainText = if (Test-Path -LiteralPath $mainPath) { [IO.File]::ReadAllText($mainPath) } else { '' }
$replayText = [IO.File]::ReadAllText((Join-Path $Root 'calibration\sandbox_replay.ahk'))
if ($replayText -match 'CoordMode\("Mouse",\s*"Screen"\)') { Fail 'Replay uses Screen mouse coordinates' } else { Pass 'Replay mouse coordinates are Client-local' }
if ($replayText -match '1339\s*,\s*236' -or $replayText -match '1200\s*,\s*2\s*,\s*"R"') { Fail 'Replay contains obsolete pre-v1.3 camera constants' } else { Pass 'Replay uses current relative camera sequence' }
if ($replayText -match '\[800,\s*1000\]') { Fail 'Replay contains obsolete fixed hotbar Y=1000 contract' } else { Pass 'Replay hotbar coordinates follow current macro contract' }
if ($replayText -notmatch 'CameraLibraryEnsure\(' -or $replayText -notmatch 'CameraLibraryPlan\(' -or $replayText -match 'SLE_HyperSleep\(750\)') { Fail 'Replay does not run the camera through the macro camera module (CameraLibraryEnsure)' } else { Pass 'Replay camera runs through the macro camera module (MacroCameraAlign)' }
if ($replayText -notmatch 'PotatoMode') { Fail 'Replay does not mirror PotatoMode placement timing' } else { Pass 'Replay mirrors PotatoMode placement timing' }
if ($replayText -notmatch 'SLE_PlaceReplayTower' -or $replayText -notmatch 'SLE_BuildPlacementTargets' -or $replayText -notmatch 'maxPlacementAttempts := 9' -or $replayText -notmatch 'maxSameSpotRetries := 8') { Fail 'Replay bounded placement-recovery contract is incomplete' } else { Pass 'Replay bounded placement-recovery contract' }
if ($replayText -notmatch 'SLE_IsPlacementExplicitlyRejected' -or $replayText -notmatch 'cannot_place_here_v2\.png') { Fail 'Replay explicit space-rejection detection is incomplete' } else { Pass 'Replay explicit space-rejection detection' }
if ($replayText -match 'SLE_ApplyPlacementSafePitch|CAMERA_PITCH_RECOVERY|pitchRecovered|cameraPitchRecovered') { Fail 'Replay still has the camera-pitch recovery that the macro does not do' } else { Pass 'Replay has no camera-pitch recovery' }
if ($replayText -match 'GameHoldButton\(') { Fail 'Replay moves the camera during a placement (GameHoldButton)' } else { Pass 'Replay does not move the camera during a placement' }
if ($replayText -notmatch 'SLE_CloseTowerPanelIfOpen' -or $replayText -notmatch 'SLE_TowerPanelVisible') { Fail 'Replay tower-panel lifecycle cleanup is incomplete' } else { Pass 'Replay tower-panel lifecycle cleanup' }
if ($replayText -match 'SLE_WaitForTowerConfirmation\(contract\.root, hwnd, 1600\)') { Fail 'Replay still uses the old one-shot 1600ms placement confirmation' } else { Pass 'Replay no longer uses one-shot placement confirmation' }
if ($replayText -notmatch 'ShowDebugConsole\(\)' -or $replayText -notmatch 'UpdateOverlay\(\)' -or $replayText -notmatch 'LogToConsole\(') { Fail 'Replay does not include the normal macro LogToConsole GUI' } else { Pass 'Replay includes the normal macro LogToConsole GUI' }
if ($replayText -notmatch 'SLE_ExecuteMetadataAction' -or $replayText -notmatch 'SLE_ReplayHandlerRegistry' -or $replayText -notmatch 'SLE_ValidateReplayHandlerRegistry' -or $replayText -notmatch 'StrategyMetadataFindPathTower' -or $replayText -notmatch 'SLE_Action_clone_tower' -or $replayText -notmatch 'SLE_Action_brawler_reposition' -or $replayText -notmatch 'SLE_Action_pursuit_patrol' -or $replayText -notmatch 'SLE_Action_enforcer_reposition' -or $replayText -notmatch 'SLE_Action_activate_enforcer_van') { Fail 'Replay metadata-driven action dispatch is incomplete' } else { Pass 'Replay metadata-driven action dispatch' }
if ($replayText -match 'Func\(\s*handlerName\s*\)' -or $replayText -match 'Func\(\s*"SLE_Action_' -or $mainText -match 'Func\(\s*"StrategyAction_') { Fail 'A metadata dispatcher still uses an AutoHotkey v1 string-function lookup' } else { Pass 'Metadata dispatchers use explicit AutoHotkey v2 function registries' }
if ($replayText -notmatch 'StrategyMetadataResolveUpgradeInput' -or $replayText -notmatch 'pathPolicy\.useBottom' -or $replayText -notmatch 'path_policy_qa_required') { Fail 'Replay per-path post-branch policy is incomplete' } else { Pass 'Replay enforces per-path post-branch metadata policy' }
if ($replayText -notmatch 'ReplayRun\.StatusPathFor\(' -or $replayText -notmatch 'SLE_WriteActionStatus' -or $replayText -notmatch 'SLE_AuditSettingsFile') { Fail 'Replay status/settings diagnostics are incomplete' } else { Pass 'Replay status and Settings diagnostics' }
if ($replayText -notmatch 'SLE_FindActionProvider' -or $replayText -match 'source_is_not_hacker' -or $replayText -notmatch 'clone_target_not_confirmed' -or $replayText -notmatch 'sourcePanelConfirmed') { Fail 'Replay Hacker provider/clone-target evidence contract is incomplete' } else { Pass 'Replay Hacker provider and clone-target evidence contract' }
if ($replayText -notmatch 'SLE_WaitForRepositionVisualEvidence' -or $replayText -notmatch 'SpatialActionVerifyAttempt' -or $replayText -notmatch 'destination_not_confirmed' -or $replayText -notmatch 'SLE_WaitForRegisteredAbilityIconChange' -or $replayText -notmatch 'ready_icon_state_unchanged') { Fail 'Replay spatial actions can still falsely report success' } else { Pass 'Replay spatial action false-success guards' }
if ($replayText -notmatch 'AdvImageSearch\(' -or $replayText -notmatch 'VISION label=' -or $replayText -notmatch 'backend=' -or $replayText -notmatch 'score=') { Fail 'Replay ability vision does not use/log the shared image-search contract' } else { Pass 'Replay shared image-search diagnostics' }

$hostText = [IO.File]::ReadAllText((Join-Path $Root 'StrategyEditorHost.ahk'))
if ($hostText -notmatch 'SLE_CameraRun\(' -or $hostText -notmatch 'CameraLibraryEnsure\(' -or $hostText -match 'SLE_HyperSleep\(750\)') { Fail 'Host camera alignment does not use the macro camera module' } else { Pass 'Host camera alignment uses the macro camera module (MacroCameraAlign)' }
if ($hostText -notmatch 'SLE_CameraWant\(' -or $hostText -notmatch 'MacroCameraMapPolicy\(' -or $replayText -notmatch 'MacroCameraMapPolicy\(' -or $replayText -notmatch 'replay\.mapName') { Fail 'Map specific camera zoom is not decided by the camera module in both Strategy Lab camera paths' } else { Pass 'Strategy Lab camera paths take the map specific zoom from MacroCameraMapPolicy' }
if ($hostText -notmatch 'MacroCameraNormalizeSize\(' -or $replayText -notmatch 'MacroCameraNormalizeSize\(' -or $replayText -match ':=\s*1009\s*$') { Fail 'Host and replay do not read a missing strategy size with the macro rule (1920x1090)' } else { Pass 'A strategy without width/height is read as 1920x1090 by host and replay' }
if ($hostText -notmatch 'SLE_GeometryConfig' -or $hostText -notmatch 'SLE_DefaultCameraHeight' -or $hostText -notmatch 'perspective-v1' -or $hostText -match 'PpuX0') { Fail 'Host perspective calibration contract is incomplete' } else { Pass 'Host perspective calibration contract (camera height)' }
if ($hostText -notmatch 'SLE_SaveGeometry' -or $hostText -notmatch 'SLE_WriteGeometryIni' -or $hostText -notmatch '"Geometry", "CameraHeight"') { Fail 'Host cannot persist a solved calibration geometry' } else { Pass 'Host persists solved calibration geometry' }
if ($hostText -notmatch 'CameraLibraryGeometryTarget\(dir, CameraLibraryGlobalName\(\)' -or $hostText -notmatch 'useGlobalCalibration') { Fail 'A solved calibration is not shared with the maps that have the same zoom' } else { Pass 'Solved calibration is shared only with the maps that have the same zoom (not Cataclysm)' }
if ($hostText -notmatch 'rangeTop' -or $hostText -notmatch 'rangeBottom' -or $hostText -notmatch '"upgradePath"') { Fail 'Split-path attack range tracking is incomplete' } else { Pass 'Split-path attack range tracking' }
if ($hostText -notmatch 'SLE_ParseRangeValues') { Fail 'Tower catalog range parser is incomplete' } else { Pass 'Tower catalog range parser' }
if ($hostText -notmatch 'SLE_MapImageFor' -or $hostText -notmatch 'SLE_AutoLoadMapBackground' -or $hostText -notmatch 'CameraLibraryFindImage\(') { Fail 'Host map image library (<map>__<moveKey>) is missing' } else { Pass 'Host map image library by map and initial movement' }
if ($hostText -match 'for\s+\w+\s+in\s+\d+\.\.') { Fail 'Host uses an AutoHotkey range operator that does not exist in v2' } else { Pass 'Host loops are valid AutoHotkey v2' }
if ($js -notmatch 'function rebuildView\(\)' -or $js -notmatch 'function ringPath\(p, studs\)' -or $js -notmatch 'svgEl\(''path'', ''footprint''\)' -or $js -match 'function projectionAt') { Fail 'Web renderer perspective footprint paths are missing' } else { Pass 'Web renderer perspective footprint paths' }
if ($js -notmatch 'function rangeStuds\(p\)' -or $js -notmatch 'function rangeShown\(p\)' -or $js -notmatch 'function buildRanges\(\)') { Fail 'Web renderer has no separate attack range layer' } else { Pass 'Web renderer attack range layer' }
if ($js -match 'radiusPx / ppu' -or $js -match 'footprintOverride = footprint;') { Fail 'Calibration still writes a measured range ring into the placement footprint' } else { Pass 'Calibration keeps range and footprint separate' }
if ($js -notmatch 'function recomputeCollisions' -or $js -notmatch 'view\.pairsFor\(' -or $js -match 'function pairCollides') { Fail 'Overlap detection does not use the ground distance of the module' } else { Pass 'Overlap detection uses the ground distance of the module' }
if ($js -match 'effectiveFootprint\(p\) \* projection' -or $js -match 'rangeStuds\(p\)[^)]*collision') { Fail 'Overlap detection is contaminated by attack range' } else { Pass 'Overlap detection ignores attack range' }

$towersIni = [IO.File]::ReadAllText((Join-Path $Root 'data\towers.ini'))
$towerSections = @([regex]::Matches($towersIni, '(?m)^\[(.+)\]\s*$') | ForEach-Object { $_.Groups[1].Value })
$rangeKeys = @([regex]::Matches($towersIni, '(?m)^range=(.*)$') | ForEach-Object { $_.Groups[1].Value })
if ($towerSections.Count -ne $rangeKeys.Count) { Fail "Tower catalog is missing range rows: $($towerSections.Count) towers, $($rangeKeys.Count) range entries" } else { Pass 'Tower catalog declares a range row per tower' }
$withRange = @($rangeKeys | Where-Object { $_ -match '^\d' }).Count
if ($withRange -lt ($towerSections.Count * 0.9)) { Fail "Only $withRange of $($towerSections.Count) towers have published range data" } else { Pass "Tower range data present for $withRange/$($towerSections.Count) towers" }
$dupTowers = @($towerSections | Group-Object | Where-Object Count -gt 1 | ForEach-Object Name)
if ($dupTowers.Count) { Fail ('Duplicate tower catalog sections: ' + ($dupTowers -join ', ')) } else { Pass 'Tower catalog sections are unique' }
$enforcerBlock = [regex]::Match($towersIni, '(?ms)^\[Enforcer\]\s*(.*?)(?=^\[|\z)').Groups[1].Value
if ($enforcerBlock -notmatch 'wikiPage=Enforcer' -or $enforcerBlock -notmatch 'category=Evolved' -or $enforcerBlock -notmatch 'availability=current' -or $enforcerBlock -notmatch 'placementFootprint=1' -or $enforcerBlock -notmatch 'rangeTop=10,12,12,12,12,17,19\.5,19\.5' -or $enforcerBlock -notmatch 'rangeBottom=10,12,12,12,12,13,13,14') { Fail 'Enforcer evolved tower catalog support is incomplete' } else { Pass 'Enforcer evolved tower catalog support' }
$kingpinBlock = [regex]::Match($towersIni, '(?ms)^\[Kingpin\]\s*(.*?)(?=^\[|\z)').Groups[1].Value
if ($kingpinBlock -notmatch 'wikiPage=Kingpin' -or $kingpinBlock -notmatch 'category=Evolved' -or $kingpinBlock -notmatch 'availability=current' -or $kingpinBlock -notmatch 'placementFootprint=1\.5' -or $kingpinBlock -notmatch 'rangeTop=17\.5,20,20,20,20,20,21\.5' -or $kingpinBlock -notmatch 'rangeBottom=17\.5,20,20,20,22,23,23') { Fail 'Kingpin evolved tower catalog support is incomplete' } else { Pass 'Kingpin evolved tower catalog support' }

# The spatial actions of the normal macro live in lib\SpatialActions.ahk (Main.ahk parses the steps and includes it).
# The two Enforcer checks below were adapted from the original Main: EnforcerVanKey belongs to the recording hotkey and
# TryExecuteRegisteredStrategyAction/StrategyActionHandlerRegistry to the original macro's registry dispatcher; neither is
# ported (ExecuteStep keeps its own anchored branches, so Clone, Brawler, Click and RaiseTheDead keep their routes).
# The zoom-table checks further down describe the camera/zoom contract of slice D, which this package's Main does not
# have yet (tests\strategy_lab.test.ps1 no longer lists any test as pending).
$runtimeText = $mainText + "`n" + [IO.File]::ReadAllText((Join-Path (Split-Path -Parent $Root) 'lib\SpatialActions.ahk'))
if ($runtimeText -notmatch 'ActivateEnforcerVan' -or $runtimeText -notmatch 'EnforcerReposition' -or $mainText -notmatch '\^ActivateEnforcerVan' -or $mainText -notmatch '\^EnforcerReposition') { Fail 'Main runtime Enforcer ability commands are incomplete' } else { Pass 'Main runtime Enforcer ability commands' }
if ($runtimeText -notmatch 'WaitForRuntimeRepositionEvidence' -or $runtimeText -notmatch 'SpatialActionCanCommitCoordinates' -or $runtimeText -notmatch 'WaitForEnforcerAbilityIconToChange' -or $mainText -notmatch '#Include lib\\SpatialActions\.ahk') { Fail 'Main runtime action evidence contract is incomplete' } else { Pass 'Main runtime action evidence contract' }
if ($replayText -notmatch 'SLE_CloseTowerPanelIfOpen\(root, hwnd\)') { Fail 'Replay global ability tower-menu closure contract is incomplete' } else { Pass 'Replay global ability tower-menu closure contract' }

$spatialPath = Join-Path $Root 'ui\spatial-actions.js'
$spatialText = if (Test-Path -LiteralPath $spatialPath) { [IO.File]::ReadAllText($spatialPath) } else { '' }
if ($spatialText -notmatch 'function configure\(' -or $spatialText -notmatch 'xArg' -or $spatialText -notmatch 'function rewriteLine\(') { Fail 'Strategy Lab metadata-driven spatial-action parser/rewriter is incomplete' } else { Pass 'Strategy Lab metadata-driven spatial-action parser/rewriter' }
if ($hostText -notmatch 'GetStrategyMetadata' -or $hostText -notmatch 'StrategyMetadataLoad') { Fail 'Strategy Lab host does not expose the shared metadata registry' } else { Pass 'Strategy Lab host exposes shared metadata registry' }
if ($html -notmatch 'id="actionLayer"' -or $html -notmatch 'id="stepList"' -or $html -notmatch 'id="lineCheck"' -or $html -notmatch 'id="replaySkipped"' -or $html -notmatch 'spatial-actions\.js' -or $html -notmatch 'Strategy Lab v4\.4') { Fail 'Strategy Lab v4.4 spatial-action UI shell is incomplete' } else { Pass 'Strategy Lab v4.4 spatial-action UI shell' }
if ($js -notmatch 'buildActionLayer' -or $js -notmatch 'selectAction' -or $js -notmatch 'moveAction' -or $js -notmatch 'StrategySpatial\??\.rewriteLine') { Fail 'Strategy Lab spatial-action visual editing is incomplete' } else { Pass 'Strategy Lab spatial-action visual editing' }
# The old action guide of app.js was replaced by the action map (ui\action-map.js): a move is drawn from its origin to its destination.
$actionMapText = [IO.File]::ReadAllText((Join-Path $Root 'ui\action-map.js'))
if ($actionMapText -notmatch 'am-origin') { Fail 'The action map does not draw the origin of a move' } else { Pass 'The action map draws the origin of a move' }
if ($js -notmatch 'function strategyReplayText\(' -or $js -notmatch 'const lines = renderText\(\)' -or $js -notmatch 'Strategy Lab replay skipped invalid slot') { Fail 'Strategy Lab Replay does not preserve the edited full strategy' } else { Pass 'Strategy Lab Replay preserves full edited strategy commands' }
if ($js -notmatch 'ReplayStatus\.createTracker' -or ([IO.File]::ReadAllText((Join-Path $Root 'ui\replay-status.js')) -notmatch "'success', 'partial', 'failed', 'cancelled', 'refused', 'crashed'") -or $replayText -notmatch 'ReplayRun\.DecideFinal\(') { Fail 'Replay terminal success/partial/failed state model is incomplete' } else { Pass 'Replay terminal success/partial/failed state model' }

if ($js -notmatch "name: 'EnforcerReposition'" -or $js -notmatch "name: 'ActivateEnforcerVan'") { Fail 'Strategy Lab command reference is missing the Enforcer ability commands' } else { Pass 'Strategy Lab command reference documents the Enforcer ability commands' }
$libraryText = [IO.File]::ReadAllText((Join-Path $Root 'lib\MacroCamera.ahk'))
if ($libraryText -notmatch 'zoomInSteps' -or $libraryText -notmatch 'cataclysm') { Fail 'The camera module does not keep the Cataclysm extra zoom' } else { Pass 'The camera module keeps the Cataclysm extra zoom (one step), the same for host and replay' }
if ($mainText -notmatch 'CataclysmPath\(\)' -or $mainText -notmatch 'SendEvent\("\{WheelUp\}"\)') { Fail 'The macro no longer has the Cataclysm WheelUp the Lab copies' } else { Pass 'The macro still has the Cataclysm WheelUp the Lab copies' }
if ($html -notmatch 'Strategy Lab v4\.4' -or $html -notmatch 'pizzaroles24') { Fail 'Strategy Lab v4.4 credit/version marker is missing' } else { Pass 'Strategy Lab v4.4 credit/version marker' }

$bootstrapText = [IO.File]::ReadAllText((Join-Path $Root 'run_editor.ps1'))
if ($bootstrapText -notmatch 'Assert-CriticalAhkSyntax' -or $bootstrapText -notmatch 'Main\.ahk' -or $bootstrapText -notmatch 'sandbox_replay\.ahk') { Fail 'Bootstrap critical AHK syntax gate is incomplete' } else { Pass 'Bootstrap critical AHK syntax gate' }
if ($bootstrapText -notmatch 'noncritical Strategy Lab contract self-test failed; the editor will still launch' -or $bootstrapText -match "throw 'Strategy Lab pre-launch self-test failed") { Fail 'Bootstrap can still hard-block on a noncritical contract test' } else { Pass 'Bootstrap noncritical self-test warning policy' }
if ($bootstrapText -match 'Installing WebView2 Runtime silently' -or $bootstrapText -notmatch 'will not install system packages automatically') { Fail 'Bootstrap system-package policy is unsafe' } else { Pass 'Bootstrap does not auto-install system packages' }

if ($failures.Count -gt 0) {
  Write-Host ''
  Write-Host ("Strategy Lab self-test FAILED: {0} issue(s)." -f $failures.Count) -ForegroundColor Red
  foreach ($item in $failures) { Write-Host (" - " + $item) -ForegroundColor Red }
  throw "Strategy Lab self-test failed with $($failures.Count) issue(s)."
}

if (!$Quiet) {
  Write-Host ''
  Write-Host ("Strategy Lab self-test passed: {0} checks." -f $checks.Count) -ForegroundColor Cyan
}
