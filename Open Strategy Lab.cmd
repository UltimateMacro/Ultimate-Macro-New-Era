@echo off
setlocal DisableDelayedExpansion
rem Opens Strategy Lab with the AutoHotkey v2 interpreter that ships with this package (submacros), falling back to
rem an installed AutoHotkey v2. Any arguments (for example --strategy "path") are passed to the editor.
set "HOST=%~dp0_app\StrategyEditorHost.ahk"
if not exist "%HOST%" goto nohost
set "AHK=%~dp0submacros\AutoHotkey64.exe"
if exist "%AHK%" goto run
set "AHK="
for %%K in (HKLM HKCU) do call :registry %%K
if defined AHK goto run
if exist "%ProgramFiles%\AutoHotkey\v2\AutoHotkey64.exe" set "AHK=%ProgramFiles%\AutoHotkey\v2\AutoHotkey64.exe"
if defined AHK goto run
if exist "%ProgramW6432%\AutoHotkey\v2\AutoHotkey64.exe" set "AHK=%ProgramW6432%\AutoHotkey\v2\AutoHotkey64.exe"
if defined AHK goto run
if exist "%LocalAppData%\Programs\AutoHotkey\v2\AutoHotkey64.exe" set "AHK=%LocalAppData%\Programs\AutoHotkey\v2\AutoHotkey64.exe"
if defined AHK goto run
goto noahk

:registry
if defined AHK goto :eof
set "AHKDIR="
for /f "tokens=2*" %%A in ('reg query "%~1\SOFTWARE\AutoHotkey" /v InstallDir 2^>nul') do set "AHKDIR=%%B"
if not defined AHKDIR goto :eof
if exist "%AHKDIR%\v2\AutoHotkey64.exe" set "AHK=%AHKDIR%\v2\AutoHotkey64.exe"
goto :eof

:run
start "" "%AHK%" "%HOST%" %*
exit /b 0

:nohost
echo Strategy Lab could not start: the editor was not found.
echo Expected at: "%HOST%"
echo Extract the full Ultimate Macro package into this folder again.
pause
exit /b 1

:noahk
echo Strategy Lab could not start: no AutoHotkey v2 interpreter was found.
echo Looked for submacros\AutoHotkey64.exe in this folder, the AutoHotkey install folder from the registry,
echo and the Program Files and Local AppData locations. Install AutoHotkey v2 or restore the submacros folder.
pause
exit /b 1
