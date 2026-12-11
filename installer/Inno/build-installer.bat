@echo off
rem Builds installer\Inno\dist\WTS-Setup-1.0.0.exe (requires Inno Setup 6: https://jrsoftware.org/isinfo.php)
set ISCC="%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe"
if not exist %ISCC% set ISCC="%ProgramFiles%\Inno Setup 6\ISCC.exe"
if not exist %ISCC% set ISCC="%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe"
if not exist %ISCC% (
  echo Inno Setup 6 not found. Install it from https://jrsoftware.org/isdl.php and run again.
  exit /b 1
)
%ISCC% "%~dp0WTS.iss"
