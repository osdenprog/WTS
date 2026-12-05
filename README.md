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
- Mouse: click an item to select it (double-click inserts it), wheel scrolls the list and the description, drag in the description to select text, right-click copies it
- Optional mouse resizing of the popup (edges and corners) and a splitter to make the list or the description wider; off by default
- Zoom: hold Ctrl and scroll the mouse wheel over the popup (can be turned off in Settings); the font size of the whole popup changes
- About window (info button in the popup): version, author, license summary
- Settings window (gear button in the popup); provider system for adding your own completions
- Three Windows installers (Inno Setup, .NET and NSIS) that add a **"PowerShell + WTS"** profile to Windows Terminal
- `Tog-WTS` toggles WTS on/off in the current tab

## Requirements
Windows 10/11, Windows Terminal, PowerShell 7 (recommended; module manifest allows 5.1), PSReadLine 2.x.

## Install
**Installer (recommended):** download `WTS-Setup-1.0.1.exe` (Inno Setup) or `WTS-Setup-NET-1.0.1.exe` (.NET) from the [Releases](https://github.com/osdenprog/WTS/releases) page and run it (standard Windows installer; per-user, no admin rights; listed in Settings > Apps and Control Panel > Programs and Features). Use only one of the two. Then open a new
Windows Terminal tab and pick **PowerShell + WTS** in the dropdown.

**One-line install from GitHub (PowerShell):**
```powershell
irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install-WTS.ps1 | iex
```
Through `irm … | iex` the default action is to install WTS, or to **update** it automatically when it is already installed. Piping into `iex` cannot take
arguments, so set them first or use a script block:
```powershell
$env:WTS_ARGS = '--profile'; irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install-WTS.ps1 | iex
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install-WTS.ps1))) --update
```
Piping a script into `iex` runs it with your rights: read [Install-WTS.ps1](Install-WTS.ps1) first if you want to check it.

**Manual (from a clone or the release folder):**
```powershell
git clone https://github.com/osdenprog/WTS.git; cd WTS
.\Install-WTS.ps1 --install   # run from a file, the default is the help; --install copies the module (add --profile to auto-enable in every tab)
# or without installing:
Import-Module .\src\WTS\WTS.psd1 -Force; Enable-WTS
```

### Command line: `Install-WTS.ps1` and the `WTS` alias
Once installed, the short command **`WTS`** runs the same tool (`WTS --help`). Options can be written `--name`, `-name` or `/name`.

| Option | What it does |
|---|---|
| `--update` | update to the newest version; checks the installed and the online version first (nothing to do if current) |
| `--install` | (re)install: old files are removed first (settings are kept) |
| `--uninstall` | remove the module and the profile block (settings kept) |
| `--purge` | with `--uninstall`: also delete `%APPDATA%\WTS` |
| `--profile` | enable WTS in every PowerShell tab (adds a marked block to your profile) |
| `--ref <name>` | GitHub branch, tag or commit to use (default `main`), e.g. `--ref v1.0.1` |
| `--force` | install/update even if already current |
| `--quiet`, `--no-progress` | print errors only / hide the progress bar |
| `-V`, `--version` | show the installed version |
| `-h`, `--help` | usage, options and examples |

```powershell
WTS --update              # update
WTS --version             # show the installed version
WTS --uninstall --purge   # remove WTS and its settings
```
Messages are shown as `[INFO]`, `[OK]`, `[WARN]`, `[ERROR]` with a progress bar (like Julia's package manager) while downloading,
extracting and installing; everything is also written to `%TEMP%\WTS-install.log`. Exit codes: 0 ok, 1 error, 2 bad option.
The command installs for the current user only (no administrator rights).

If Windows says the script is not digitally signed: `Get-ChildItem . -Recurse -File | Unblock-File`
or `Set-ExecutionPolicy -Scope Process Bypass`.

## Manual (short)
| Action | How |
|---|---|
| Show suggestions | type, or **Ctrl+Space** |
| Navigate / insert / close | **Up/Down**, **Enter** or **Tab**, **Esc** |
| Settings | gear button in the popup |
| Pause / resume suggestions | eye button in the popup (barred eye = paused; Ctrl+Space still works) |
| Help (manual on GitHub) | `?` button in the popup |
| About (version, author, license) | info button in the popup, or `Show-WTSAbout` |
| Click / scroll / copy | click an item to select it, double-click to insert; wheel scrolls the list or the description (no scrollbar); drag in the description to select, right-click copies the selection (or all) |
| Resize the popup | Settings > "Allow resizing", then drag edges/corners; drag the bar between list and description to change their widths; double-click to reset |
| Zoom the popup | **Ctrl + mouse wheel** over the popup (on/off in Settings) |
| Icons | gear > File/folder icons (Auto / Nerd Font / Letters) |
| Dark/light | sun/moon button (only when "Use Windows Terminal theme" is off) |
| Turn off in a tab | `Disable-WTS` |
| Toggle on/off in a tab | `WTS` (alias of `Invoke-WTS`) | the install/update/uninstall command line, see above |
| `Tog-WTS` (alias of `Switch-WTS`) |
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
All three installers are per-user (no administrator rights), show a license page, add the optional Windows Terminal profile
**PowerShell + WTS**, and register WTS in Windows Settings > Apps and Control Panel > Programs and Features so it can be uninstalled.
Install only one of them.


| | Inno Setup installer | .NET installer | NSIS installer |
|---|---|---|---|
| Source | `installer/Inno/WTS.iss` | `installer/Dotnet/` (C#, WinForms, .NET 8) | `installer/NSIS/WTS.nsi` |
| Output | `WTS-Setup-1.0.1.exe` | `WTS-Setup-NET-1.0.1.exe` (self-contained, no .NET runtime needed) | `WTS-Setup-NSIS-1.0.1.exe` |
| Build tool | [Inno Setup 6](https://jrsoftware.org/isinfo.php) | [.NET 8 SDK](https://dotnet.microsoft.com/download) | [NSIS 3](https://nsis.sourceforge.io/Download) |
| Build locally (Windows) | `installer\Inno\build-installer.bat` | `installer\Dotnet\build-installer.bat` | `installer\NSIS\build-installer.bat` |
| Silent install / uninstall | `WTS-Setup-1.0.1.exe /VERYSILENT` | `WTS-Setup-NET-1.0.1.exe /S` (add `/noprofile` to skip the profile); `/uninstall /S` | `WTS-Setup-NSIS-1.0.1.exe /S` |

On GitHub: push a tag (`git tag v1.0.1 && git push origin v1.0.1`); `.github/workflows/release.yml` builds all three installers
and attaches them (plus `WTS-module-1.0.1.zip`) to the Release.

## License and attribution
[WTS Noncommercial License with Attribution 1.0](LICENSE): free to use, modify and share for noncommercial
purposes; every copy or fork must keep the license and state *"Based on WTS. Original idea and base code by
OSden GK init."* For-profit companies must buy a commercial license. This is source-available, not OSI open source.
Not legal advice: have a lawyer review the license before relying on it.

Contributions: see [CONTRIBUTING.md](CONTRIBUTING.md) (contributors grant the Author relicensing rights).
