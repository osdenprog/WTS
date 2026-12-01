@echo off
rem Builds installer\Dotnet\dist\WTS-Setup-NET-1.0.0.exe (requires the .NET 8 SDK: https://dotnet.microsoft.com/download)
where dotnet >nul 2>nul
if errorlevel 1 (
  echo .NET 8 SDK not found. Install it from https://dotnet.microsoft.com/download and run again.
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build-payload.ps1" || exit /b 1
dotnet publish "%~dp0WTS.Setup.csproj" -c Release -o "%~dp0dist\publish" || exit /b 1
copy /y "%~dp0dist\publish\WTS-Setup-NET.exe" "%~dp0dist\WTS-Setup-NET-1.0.0.exe" >nul
echo Built %~dp0dist\WTS-Setup-NET-1.0.0.exe
