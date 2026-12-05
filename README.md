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
- A Windows installer (NSIS) that adds a **"PowerShell + WTS"** profile to Windows Terminal
- All commands start with `WTS-` (`WTS-Enable`, `WTS-Status`, ...); `WTS-Tog` toggles WTS on/off in the current tab
- Help inside the popup: type `WTS-` (or `WTS`, or a part such as `Status`) and point at a command to read its description, usage, parameters and examples; after `WTS ` it lists the command line options (`--update`, ...). Provided by `providers/WTSprovider.ps1`

## Requirements
Windows 10/11, Windows Terminal, PowerShell 7 (recommended; module manifest allows 5.1), PSReadLine 2.x.

## Install
**Installer (recommended):** download `WTS-Setup-1.0.1.exe` from the [Releases](https://github.com/osdenprog/WTS/releases) page and run it (standard Windows installer; per-user, no admin rights; listed in Settings > Apps and Control Panel > Programs and Features). Then open a new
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
Import-Module .\src\WTS\WTS.psd1 -Force -DisableNameChecking; WTS-Enable
```

### Command line: `Install-WTS.ps1` and the `WTS` alias
Once installed, the short command **`WTS`** runs the same tool (`WTS --help`). Options can be written `--name`, `-name` or `/name`.

| Option | What it does |
|---|---|
| `--update` | sync the installed copy with GitHub: compares **every file** (changes published under the same version count too), reinstalls from scratch when anything differs, deletes files that are not in GitHub any more, and lists what was updated / new / deleted; nothing is touched when all files are identical |
| `--install` | (re)install: old files are removed first (settings are kept) |
| `--uninstall` | remove the module and the profile block (settings kept) |
| `--purge` | with `--uninstall`: also delete `%APPDATA%\WTS` |
| `--profile` | enable WTS in every PowerShell tab (adds a marked block to your profile) |
| `--ref <name>` | GitHub branch, tag or commit to use (default `main`), e.g. `--ref v1.0.1` |
| `--force` | reinstall even if all files are identical to GitHub |
| `--quiet`, `--no-progress` | print errors only / hide the progress bar |
| `-V`, `--version` | show the installed version |
| `-h`, `--help` | usage, options and examples |

```powershell
WTS --update              # update
WTS --version             # show the installed version
WTS --uninstall --purge   # remove WTS and its settings
```
**What an install or update does:** GitHub is always the master (one direction, GitHub to your computer). The installed module folder is compared file by file
with the downloaded files; if anything differs, the old folder is deleted completely and WTS is installed from scratch, then every file is checked again.
At the end the files are listed as `[UPD]` updated, `[NEW]` added, `[DEL]` deleted. It also removes leftovers of old versions (the old module names
`WTautoS` / `WTAutosuggest`, an old `Install.ps1` next to an installer-based install) and rewrites an existing WTS startup block in your PowerShell profile
to the current text (`Import-Module WTS -DisableNameChecking`, new `WTS-` command names). It warns about other copies of WTS in `PSModulePath` and about your own
`Import-Module WTS` lines outside the WTS block.

Messages are shown as `[INFO]`, `[OK]`, `[WARN]`, `[ERROR]`, `[UPD]`, `[NEW]`, `[DEL]` with a progress bar (like Julia's package manager) while downloading,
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
| About (version, author, license) | info button in the popup, or `WTS-About` |
| Click / scroll / copy | click an item to select it, double-click to insert; wheel scrolls the list or the description (no scrollbar); drag in the description to select, right-click copies the selection (or all) |
| Resize the popup | Settings > "Allow resizing", then drag edges/corners; drag the bar between list and description to change their widths; double-click to reset |
| Zoom the popup | **Ctrl + mouse wheel** over the popup (on/off in Settings) |
| Icons | gear > File/folder icons (Auto / Nerd Font / Letters) |
| Dark/light | sun/moon button (only when "Use Windows Terminal theme" is off) |
| Turn off in a tab | `WTS-Disable` |
| Toggle on/off in a tab | `WTS-Tog` (alias of `WTS-Switch`) |
| Install / update / uninstall / version | `WTS` (alias of `WTS-Invoke`), see above |
| Help for WTS commands | type `WTS-` in the terminal and point at a command in the popup |
| Turn off for good | hide the profile in WT Settings > Profiles, or uninstall |
| Status / debug | `WTS-Status`, `$env:WTS_DEBUG=1` then `%TEMP%\WTS.log` |

Full manual: [docs/MANUAL.md](docs/MANUAL.md).

## Architecture (summary)
PSReadLine blocks the shell thread while waiting for keys, so a window created there would never paint.
WTS therefore splits into two parts:

```mermaid
flowchart LR
    subgraph SHELL["Windows Terminal tab (pwsh) - shell thread"]
        direction TB
        KH["PSReadLine key handlers<br/>(Engine.ps1)"]
        BUF["read the line<br/>(GetBufferState)"]
        PROV["providers<br/>(CompleteInput, WTSProvider, ...)"]
        INS["insert the chosen text"]
        KH --> BUF --> PROV --> INS
    end
    subgraph UI["WTS UI thread - own STA runspace"]
        direction TB
        POP["WPF popup<br/>non-activating, topmost<br/>(UiThread.ps1)"]
        WIN["Settings and About windows"]
        POP --- WIN
    end
    KH -- "Dispatcher: Show / Hide / Select" --> POP
    POP -. "click, selection, paused<br/>(via the synchronized $sync table)" .-> KH
```

One keystroke, step by step:

```mermaid
sequenceDiagram
    actor User
    participant KH as Key handler (Engine.ps1)
    participant Prov as Providers
    participant UI as WPF popup (UI thread)

    User->>KH: types a character
    KH->>Prov: GetCompletions(line, cursor)
    Note over Prov: PowerShellCommandProvider, WTSProvider, CmdCommandProvider (opt-in)
    Prov-->>KH: candidates, de-duplicated by InsertText and sorted by Score
    KH->>UI: Show(items, anchor) via Dispatcher
    User->>KH: Up / Down
    KH->>UI: Select(index)
    UI-->>KH: click (ClickIndex in $sync)
    User->>KH: Enter or Tab
    KH->>KH: insert the chosen text
    KH->>UI: Hide
```

Key files: `core/Engine.ps1` (key handlers, orchestration), `core/Settings.ps1` + `core/TerminalTheme.ps1`
(settings, WT theme import), `providers/*` (completion sources), `ui/*` (popup and settings).
Details and more diagrams (file map, keystroke flow): [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Commands
Every command starts with `WTS-`. In a terminal where WTS is enabled the popup explains each of them while you type (see "Help in the popup" in the [manual](docs/MANUAL.md)).

| Command | What it does |
|---|---|
| `WTS-Enable` / `WTS-Disable` | turn WTS on / off in the current tab |
| `WTS-Switch`, alias `WTS-Tog` | toggles WTS each time you run it: enabled -> disabled -> enabled |
| `WTS-Status` | state, theme, icons, font, providers |
| `WTS-Invoke`, alias `WTS` | command line: `WTS --update`, `--uninstall`, `--version`, `--help`, ... |
| `WTS-About` / `WTS-Settings` | open the About / Settings window |
| `WTS-PopupTest [-Seconds n]`, `WTS-CompletionTest [-Line 'Get-Chi']` | diagnostics |
| `WTS-GetProvider`, `WTS-SetProviderEnabled`, `WTS-RegisterProvider`, `WTS-UnregisterProvider` | completion providers |
| `WTS-GetTerminalTheme` | read the active Windows Terminal color scheme |
| `WTS-ImportSettings`, `WTS-SaveSettings` | reload / save `%APPDATA%\WTS\settings.json` |

`WTS` is not an approved PowerShell verb, so `Import-Module` prints a warning about "unapproved verbs" unless you add `-DisableNameChecking`
(the installer, the profile block and the Windows Terminal profile already do). Auto-loading by typing a command name needs no switch.

## Installer
The installer is built with [NSIS 3](https://nsis.sourceforge.io/Download). It is per-user (no administrator rights), shows a license page,
adds the optional Windows Terminal profile **PowerShell + WTS**, and registers WTS in Windows Settings > Apps and Control Panel > Programs and Features so it can be uninstalled.

- Source: `installer/NSIS/WTS.nsi`
- Output: `WTS-Setup-1.0.1.exe`
- Build locally (Windows, NSIS installed): `installer\NSIS\build-installer.bat`
- Silent install: `WTS-Setup-1.0.1.exe /S`
- Installing over an older version is a clean install: the old module folder and docs are deleted first (so files that are gone in the new version do not stay), as are leftovers of the removed Inno/.NET installers and an old `Install.ps1`. It also installs `Install-WTS.ps1` inside the module folder so the `WTS` command (`WTS --help`, `--version`) works. Updating an installer-based install is done by running the newer `WTS-Setup-1.0.1.exe`.

On GitHub: push a tag (`git tag v1.0.1 && git push origin v1.0.1`); `.github/workflows/release.yml` builds the installer
and attaches it (plus `WTS-module-1.0.1.zip`) to the Release.

## License and attribution
[WTS Noncommercial License with Attribution 1.0](LICENSE): free to use, modify and share for noncommercial
purposes; every copy or fork must keep the license and state *"Based on WTS. Original idea and base code by
OSden GK init."* For-profit companies must buy a commercial license. This is source-available, not OSI open source.
Not legal advice: have a lawyer review the license before relying on it.

Contributions: see [CONTRIBUTING.md](CONTRIBUTING.md) (contributors grant the Author relicensing rights).
