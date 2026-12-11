; WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
; Noncommercial license with attribution - see LICENSE and NOTICE.
;
; NSIS 3 script (Modern UI 2). Build with:   makensis installer\NSIS\WTS.nsi
; Output: installer\NSIS\dist\WTS-Setup-1.0.2.exe  (create the dist folder first; build-installer.bat does it)
;
; Per-user install (no admin rights). Appears in Windows Settings > Apps and in the classic Control Panel
; "Programs and Features" with an Uninstall button. Silent install: WTS-Setup-1.0.2.exe /S

Unicode true
!define APPNAME   "WTS"
!define VERSION   "1.0.2"
!define VERSIONNUM "1.0.2.0"
!define PUBLISHER "OSden GK init"
!define URL       "https://github.com/osdenprog/WTS"
!define UNINSTKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\WTS"
!define FRAGDIR   "$LOCALAPPDATA\Microsoft\Windows Terminal\Fragments\WTS"
!define FRAGGUID  "{7d3a6b52-9c1e-4f0a-8e55-2b6f1c0d4a7e}"

!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "WordFunc.nsh"
!insertmacro WordReplace

Name "${APPNAME} ${VERSION}"
OutFile "dist\WTS-Setup-${VERSION}.exe"
InstallDir "$LOCALAPPDATA\Programs\WTS"
InstallDirRegKey HKCU "Software\WTS" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID lzma
BrandingText "${APPNAME} ${VERSION} - ${PUBLISHER}"

VIProductVersion "${VERSIONNUM}"
VIAddVersionKey "ProductName" "${APPNAME}"
VIAddVersionKey "CompanyName" "${PUBLISHER}"
VIAddVersionKey "LegalCopyright" "Copyright (c) 2026 ${PUBLISHER}"
VIAddVersionKey "FileDescription" "${APPNAME} Setup"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "ProductVersion" "${VERSION}"

!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "Install ${APPNAME} ${VERSION}"
!define MUI_WELCOMEPAGE_TEXT "WTS : Windows Terminal Smart.$\r$\nSmart autocomplete / autosuggest popup for Windows Terminal (WT): PowerShell, DOS, Git, etc.$\r$\n$\r$\nOriginal idea and base code by ${PUBLISHER}.$\r$\nFree for noncommercial use; commercial use requires a license."
!define MUI_FINISHPAGE_TITLE "${APPNAME} is installed"
!define MUI_FINISHPAGE_TEXT "Open a NEW Windows Terminal tab and pick $\"PowerShell + WTS$\" from the dropdown.$\r$\n$\r$\nUninstall any time from Windows Settings > Apps > ${APPNAME}."
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_TEXT "Open Windows Terminal"
!define MUI_FINISHPAGE_RUN_FUNCTION LaunchWT
!define MUI_FINISHPAGE_RUN_NOTCHECKED

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_LICENSE "..\..\LICENSE"
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Function LaunchWT
  ExecShell "open" "wt.exe"
FunctionEnd

Section "WTS module and documents (required)" SecCore
  SectionIn RO
  ; Clean install: remove the previous version first, so files that no longer exist in this version
  ; (and leftovers of the old Inno/.NET installers or of an old Install.ps1) do not stay behind.
  ; Only when the folder really is a WTS module folder (the install folder may be one the user picked).
  ${If} ${FileExists} "$INSTDIR\WTS\WTS.psd1"
    RMDir /r "$INSTDIR\WTS"
    Delete "$INSTDIR\docs\*.md"
  ${EndIf}
  Delete "$INSTDIR\Install.ps1"
  Delete "$INSTDIR\after-install.txt"
  Delete "$INSTDIR\WTS-Setup.exe"
  Delete "$INSTDIR\unins000.exe"
  Delete "$INSTDIR\unins000.dat"
  SetOutPath "$INSTDIR\WTS"
  File /r "..\..\src\WTS\*.*"
  ; The command line tool: makes the WTS command (WTS --help, WTS --version) work for this install
  File "..\..\Install-WTS.ps1"
  SetOutPath "$INSTDIR\docs"
  File "..\..\docs\MANUAL.md"
  File "..\..\docs\ARCHITECTURE.md"
  SetOutPath "$INSTDIR"
  File "..\..\LICENSE"
  File "..\..\NOTICE"
  File "..\..\COMMERCIAL-LICENSE.md"
  File "..\..\README.md"
  WriteUninstaller "$INSTDIR\Uninstall.exe"

  ; Apps & features / Programs and Features entry (current user)
  WriteRegStr HKCU "${UNINSTKEY}" "DisplayName" "${APPNAME}"
  WriteRegStr HKCU "${UNINSTKEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTKEY}" "Publisher" "${PUBLISHER}"
  WriteRegStr HKCU "${UNINSTKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTKEY}" "DisplayIcon" "$INSTDIR\Uninstall.exe"
  WriteRegStr HKCU "${UNINSTKEY}" "URLInfoAbout" "${URL}"
  WriteRegStr HKCU "${UNINSTKEY}" "HelpLink" "${URL}/issues"
  WriteRegStr HKCU "${UNINSTKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${UNINSTKEY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNINSTKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTKEY}" "NoRepair" 1
  WriteRegDWORD HKCU "${UNINSTKEY}" "EstimatedSize" 400
  ; Registry keys that Install-WTS.ps1 --version reads
  WriteRegStr HKCU "Software\WTS" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "Software\WTS" "Version" "${VERSION}"
SectionEnd

Section 'Windows Terminal profile "PowerShell + WTS" (hide or show it in WT settings to turn WTS off or on)' SecProfile
  ; Windows Terminal has no plugin API: a profile fragment adds the profile.
  ; (FileWrite uses the ANSI code page: user names with special characters may not be written correctly; use Install-WTS.ps1 --profile then.)
  CreateDirectory "${FRAGDIR}"
  ${WordReplace} "$INSTDIR\WTS\WTS.psd1" "\" "/" "+" $R0
  ${WordReplace} "$R0" "'" "''" "+" $R0
  SearchPath $R1 "pwsh.exe"
  ${If} $R1 == ""
    StrCpy $R1 "powershell.exe"
  ${Else}
    StrCpy $R1 "pwsh.exe"
  ${EndIf}
  FileOpen $0 "${FRAGDIR}\wts.json" w
  FileWrite $0 `{$\r$\n`
  FileWrite $0 `  "profiles": [$\r$\n`
  FileWrite $0 `    {$\r$\n`
  FileWrite $0 `      "name": "PowerShell + WTS",$\r$\n`
  FileWrite $0 `      "guid": "${FRAGGUID}",$\r$\n`
  FileWrite $0 `      "commandline": "$R1 -NoLogo -NoExit -ExecutionPolicy Bypass -Command \"Import-Module '$R0' -DisableNameChecking; WTS-Enable\"",$\r$\n`
  FileWrite $0 `      "startingDirectory": "%USERPROFILE%",$\r$\n`
  FileWrite $0 `      "icon": "ms-appx:///ProfileIcons/{574e775e-4f2a-5b96-ac1e-a2962a402336}.png",$\r$\n`
  FileWrite $0 `      "hidden": false$\r$\n`
  FileWrite $0 `    }$\r$\n`
  FileWrite $0 `  ]$\r$\n`
  FileWrite $0 `}$\r$\n`
  FileClose $0
SectionEnd

LangString DESC_Core    ${LANG_ENGLISH} "The WTS module, the manual and the license files."
LangString DESC_Profile ${LANG_ENGLISH} "Adds a Windows Terminal profile that starts PowerShell with WTS enabled. Hide or show it in Windows Terminal settings to deactivate or activate WTS."
!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${SecCore} $(DESC_Core)
  !insertmacro MUI_DESCRIPTION_TEXT ${SecProfile} $(DESC_Profile)
!insertmacro MUI_FUNCTION_DESCRIPTION_END

Section "Uninstall"
  RMDir /r "$INSTDIR\WTS"
  RMDir /r "$INSTDIR\docs"
  Delete "$INSTDIR\Install.ps1"
  Delete "$INSTDIR\LICENSE"
  Delete "$INSTDIR\NOTICE"
  Delete "$INSTDIR\COMMERCIAL-LICENSE.md"
  Delete "$INSTDIR\README.md"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  RMDir /r "${FRAGDIR}"
  DeleteRegKey HKCU "${UNINSTKEY}"
  DeleteRegKey HKCU "Software\WTS"
  ${If} ${FileExists} "$APPDATA\WTS\*.*"
    MessageBox MB_YESNO|MB_ICONQUESTION|MB_DEFBUTTON2 "Also delete your WTS settings?$\r$\n$APPDATA\WTS" /SD IDNO IDNO +2
    RMDir /r "$APPDATA\WTS"
  ${EndIf}
SectionEnd
