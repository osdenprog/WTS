# WTS

**Autosuggest popup for PowerShell in Windows Terminal.** Type a command and a popup with
completions appears under the cursor (or press **Ctrl+Space**). Navigate with the arrow keys,
insert with Enter or Tab. Themed from your Windows Terminal color scheme, or dark/light.

> Original idea and base code by **OSden GK init**.
> Free for **noncommercial** use. **Commercial use (for-profit companies) requires a paid license.**
> See [LICENSE](LICENSE) and [COMMERCIAL-LICENSE.md](COMMERCIAL-LICENSE.md).

<img width="1850" height="1254" alt="WTS" src="https://github.com/user-attachments/assets/e6b6c061-9563-412c-bd1b-d18ce6ad2c6c" />

## Features
- Completions from PowerShell's own engine (commands, parameters, paths, variables, .NET members, history)
- Popup under the cursor while typing, and on Ctrl+Space; details panel with tooltips
- Follows the active Windows Terminal color scheme, or a dark/light mode (sun/moon button in the popup)
- File and folder icons (Nerd Font glyphs when your terminal uses a Nerd Font, e.g. for oh-my-posh), letters D / F otherwise
- The popup follows the Windows Terminal window when you move it
- About window (info button in the popup): version, author, license summary
- Settings window (gear button in the popup); provider system for adding your own completions
- Two Windows installers (Inno Setup and .NET) that add a **"PowerShell + WTS"** profile to Windows Terminal
- `Tog-WTS` toggles WTS on/off in the current tab

## Requirements
Windows 10/11, Windows Terminal, PowerShell 7 (recommended; module manifest allows 5.1), PSReadLine 2.x.

## Install
**Installer (recommended):** download `WTS-Setup-1.0.0.exe` (Inno Setup) or `WTS-Setup-NET-1.0.0.exe` (.NET) from the [Releases](https://github.com/osdenprog/WTS/releases) page and run it (standard Windows installer; per-user, no admin rights; listed in Settings > Apps and Control Panel > Programs and Features). Use only one of the two. Then open a new
Windows Terminal tab and pick **PowerShell + WTS** in the dropdown.

**One-line install from GitHub (PowerShell):**
```powershell
irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install.ps1 | iex
```
With options (enable in every Windows Terminal tab, pin a version, or uninstall):
```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install.ps1))) -Profile
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install.ps1))) -Ref v1.0.0
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install.ps1))) -Uninstall
```
It downloads the repository, copies the module to `Documents\PowerShell\Modules\WTS`, and tells you how to enable it.
Piping a script into `iex` runs it with your rights: read [Install.ps1](Install.ps1) first if you want to check it.

**Manual (from a clone or the release folder):**
```powershell
git clone https://github.com/osdenprog/WTS.git; cd WTS
.\Install.ps1              # copies the module; add -Profile to auto-enable in every WT tab
# or without installing:
Import-Module .\src\WTS\WTS.psd1 -Force; Enable-WTS
```
If Windows says the script is not digitally signed: `Get-ChildItem . -Recurse -File | Unblock-File`
or `Set-ExecutionPolicy -Scope Process Bypass`.

## Manual (short)
| Action | How |
|---|---|
| Show suggestions | type, or **Ctrl+Space** |
| Navigate / insert / close | **Up/Down**, **Enter** or **Tab**, **Esc** |
| Settings | gear button in the popup |
| About (version, author, license) | info button in the popup, or `Show-WTSAbout` |
| Icons | gear > File/folder icons (Auto / Nerd Font / Letters) |
| Dark/light | sun/moon button (only when "Use Windows Terminal theme" is off) |
| Turn off in a tab | `Disable-WTS` |
| Toggle on/off in a tab | `Tog-WTS` (alias of `Switch-WTS`) |
| Turn off for good | hide the profile in WT Settings > Profiles, or uninstall |
| Status / debug | `Get-WTSStatus`, `$env:WTS_DEBUG=1` then `%TEMP%\WTS.log` |

Full manual: [docs/MANUAL.md](docs/MANUAL.md).

## Architecture (summary)
PSReadLine blocks the shell thread while waiting for keys, so a window created there would never paint.
WTS therefore splits into two parts:

```
 Windows Terminal tab (pwsh)                         WTS UI thread (own STA runspace)
┌──────────────────────────────────────┐  Dispatcher ┌───────────────────────────────┐
│ PSReadLine key handlers (Engine.ps1) │ ──────────▶ │ WPF popup + settings window   │
│  - read buffer (GetBufferState)      │  Show/Hide/ │ non-activating, topmost       │
│  - providers -> CompleteInput        │  Select     │ (UiThread.ps1, SettingsWindow)│
│  - insert chosen text                │             └───────────────────────────────┘
└──────────────────────────────────────┘
```
Key files: `core/Engine.ps1` (key handlers, orchestration), `core/Settings.ps1` + `core/TerminalTheme.ps1`
(settings, WT theme import), `providers/*` (completion sources), `ui/*` (popup and settings).
Details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Commands
| Command | What it does |
|---|---|
| `Enable-WTS` / `Disable-WTS` | turn WTS on / off in the current tab |
| `Tog-WTS` (alias of `Switch-WTS`) | toggles WTS each time you run it: enabled -> disabled -> enabled (`Switch` is the approved PowerShell verb, `Tog-WTS` is the short alias) |
| `Get-WTSStatus` | state, theme, icons, font, providers |
| `Show-WTSAbout` / `Show-WTSSettingsWindow` | open the About / Settings window |
| `Test-WTSPopup`, `Test-WTSCompletion -Line 'Get-Chi'` | diagnostics |
| `Get-WTSProvider`, `Set-WTSProviderEnabled`, `Register-WTSProvider` | completion providers |
| `Get-WTSTerminalTheme` | read the active Windows Terminal color scheme |

## Installers
Both installers are per-user (no administrator rights), show a license page, add the optional Windows Terminal profile
**PowerShell + WTS**, and register WTS in Windows Settings > Apps and Control Panel > Programs and Features so it can be uninstalled.
Install only one of them.

| | Inno Setup installer | .NET installer |
|---|---|---|
| Source | `installer/Inno/WTS.iss` | `installer/Dotnet/` (C#, WinForms, .NET 8) |
| Output | `WTS-Setup-1.0.0.exe` | `WTS-Setup-NET-1.0.0.exe` (self-contained, no .NET runtime needed) |
| Build tool | [Inno Setup 6](https://jrsoftware.org/isinfo.php) | [.NET 8 SDK](https://dotnet.microsoft.com/download) |
| Build locally (Windows) | `installer\Inno\build-installer.bat` | `installer\Dotnet\build-installer.bat` |
| Silent install / uninstall | `WTS-Setup-1.0.0.exe /VERYSILENT` | `WTS-Setup-NET-1.0.0.exe /S` (add `/noprofile` to skip the profile); `/uninstall /S` |

On GitHub: push a tag (`git tag v1.0.0 && git push origin v1.0.0`); `.github/workflows/release.yml` builds both installers
and attaches them (plus `WTS-module-1.0.0.zip`) to the Release.

## License and attribution
[WTS Noncommercial License with Attribution 1.0](LICENSE): free to use, modify and share for noncommercial
purposes; every copy or fork must keep the license and state *"Based on WTS. Original idea and base code by
OSden GK init."* For-profit companies must buy a commercial license. This is source-available, not OSI open source.
Not legal advice: have a lawyer review the license before relying on it.

Contributions: see [CONTRIBUTING.md](CONTRIBUTING.md) (contributors grant the Author relicensing rights).
