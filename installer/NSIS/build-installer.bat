@echo off
rem Builds installer\NSIS\dist\WTS-Setup-NSIS-1.0.1.exe (requires NSIS 3: https://nsis.sourceforge.io/Download)
set MAKENSIS="%ProgramFiles(x86)%\NSIS\makensis.exe"
if not exist %MAKENSIS% set MAKENSIS="%ProgramFiles%\NSIS\makensis.exe"
if not exist %MAKENSIS% (
  where makensis >nul 2>nul
  if errorlevel 1 (
    echo NSIS 3 not found. Install it from https://nsis.sourceforge.io/Download and run again.
    exit /b 1
  )
  set MAKENSIS=makensis
)
if not exist "%~dp0dist" mkdir "%~dp0dist"
%MAKENSIS% "%~dp0WTS.nsi" || exit /b 1
echo Built %~dp0dist\WTS-Setup-NSIS-1.0.1.exe
