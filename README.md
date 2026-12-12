# WTS : Windows Terminal Smart

## Smart Autocomplete / Autocomplete for Terminal (WT), PowerShell, DOS, Git, etc.

**WTS (Windows Terminal Smart) is an autosuggest popup for PowerShell in Windows Terminal.** Type a command and a popup with
completions appears under the cursor (or press **Ctrl+Space**). Navigate with the arrow keys,
insert with Tab or a double-click (Enter runs what you typed). Themed from your Windows Terminal color scheme, or dark/light.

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
- **Smarter ranking:** WTS learns what you pick, per command and per folder (`%APPDATA%\WTS\usage.json`, setting `learning`, `WTS-ClearUsage` forgets it)
- **Fast:** slow lookups (git, catalogs, history, command names, parameter help) run in a background worker and are cached; the popup never waits for them, and typing bursts skip redundant updates. Heavy options are switches, not always-on: `Ctrl+F` / `Ctrl+H` (or the **F** / **H** buttons in the popup footer) turn fuzzy match / history on or off, `Ctrl+Space` asks everything (`WTS-Perf` shows the timings)
- **Fuzzy matching (switch: Ctrl+F or the F button, barred = off):** `gcm` finds `Get-Command`, `gci` finds `Get-ChildItem`; the letters you typed are highlighted in the list (settings `highlightMatch`, provider `FuzzyProvider`)
- **Paste-safe (1.0.3):** while you paste text the popup stays out of the way instead of suggesting at every pasted character
- **Inline parameter help:** after a command and `-` the description panel shows the parameter's type, mandatory, position, pipeline input, allowed values and aliases
- **Aliases explained:** an alias is shown as `ls  ->  Get-ChildItem` and the panel describes the real command (`WTS-Alias` lists them all)
- **Tool providers with descriptions** (`providers/tools/*.txt`, plain text you can extend): **git** (every command and option; branches, tags and remotes from your repository), **npm** (scripts from `package.json`), **docker**, **kubectl**, **dotnet**, **winget**, **gh**, **pip**, the **CMD** built-ins and their switches (`dir /s`, `copy /y`, ...; after `cmd /c`, or turn on `CmdCommandProvider`) and **Windows tools** (`ipconfig`, `ping`, `robocopy`, `netsh`, `ssh`, `curl`, `tar`, `wsl`, ...)
- **History provider** (earlier matching command lines) and your own **snippets** (`"snippets": { "gs": "git status -sb" }` in the settings)
- **Per-profile and per-folder settings** (`overrides`): different behavior for a Windows Terminal profile or inside a folder
- **Export / import** your settings (Settings window buttons, `WTS-ExportSettings`, `WTS-RestoreSettings`)
- The installer checks **PSReadLine, a Nerd Font, Windows Terminal + its theme and PowerShell 7** and offers to install what is missing (Y/N; N keeps WTS working with the minimum requirements); `WTS --check` is a dry run of an update
- Checks on GitHub (`scripts/Test-WTS.ps1`, workflow `ci`) and optional code signing of the installer ([docs/SIGNING.md](docs/SIGNING.md))
- Help inside the popup: type `WTS-` (or `WTS`, or a part such as `Status`) and point at a command to read its description, usage, parameters and examples; after `WTS ` it lists the command line options (`--update`, ...). Provided by `providers/WTSprovider.ps1`

## Requirements
Windows 10/11, Windows Terminal, PowerShell 7 (recommended; module manifest allows 5.1), PSReadLine 2.x.
Optional extras (WTS works without them, with the minimum requirements): PSReadLine 2.2.6 or newer, a Nerd Font (icons instead of letters),
the Windows Terminal color scheme (popup theme), PowerShell 7. `WTS --env` checks them and offers to install what is missing.

## Install
**Installer (recommended):** download `WTS-Setup-1.0.3.exe` from the [Releases](https://github.com/osdenprog/WTS/releases) page and run it (standard Windows installer; per-user, no admin rights; listed in Settings > Apps and Control Panel > Programs and Features). Then open a new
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
| `--check` (or `--dry-run`) | dry run: shows what `--update` would change (`UPD` / `NEW` / `DEL`, profile block, leftovers) and the state of the optional extras, changes nothing |
| `--install` | (re)install: old files are removed first (settings are kept) |
| `--uninstall` | remove the module and the profile block (settings kept) |
| `--purge` | with `--uninstall`: also delete `%APPDATA%\WTS` |
| `--profile` | enable WTS in every PowerShell tab (adds a marked block to your profile) |
| `--env` | check the optional extras (PSReadLine, Nerd Font, Windows Terminal + theme, PowerShell 7) and offer to install or update what is missing (`[y/N]`, default N); alone it does only this check |
| `--no-env` | skip that check after an install/update |
| `-y`, `--yes` | answer Y to every question of the extras check |
| `--ref <name>` | GitHub branch, tag or commit to use (default `main`), e.g. `--ref v1.0.3` |
| `--force` | reinstall even if all files are identical to GitHub |
| `--quiet`, `--no-progress` | print errors only / hide the progress bar |
| `-V`, `--version` | show the installed version |
| `-h`, `--help` | usage, options and examples |

```powershell
WTS --update              # update
WTS --check               # see what an update would change, without changing anything
WTS --env                 # check PSReadLine / Nerd Font / terminal theme and offer to install them
WTS --version             # show the installed version
WTS --uninstall --purge   # remove WTS and its settings
```
**What an install or update does:** GitHub is always the master (one direction, GitHub to your computer). The installed module folder is compared file by file
with the downloaded files; if anything differs, the old folder is deleted completely and WTS is installed from scratch, then every file is checked again.
At the end the files are listed as `[UPD]` updated, `[NEW]` added, `[DEL]` deleted. It also removes leftovers of old versions (the old module names
`WTautoS` / `WTAutosuggest`, an old `Install.ps1` next to an installer-based install) and rewrites an existing WTS startup block in your PowerShell profile
to the current text (`Import-Module WTS -DisableNameChecking`, new `WTS-` command names). It warns about other copies of WTS in `PSModulePath` and about your own
`Import-Module WTS` lines outside the WTS block.

**Optional extras (Y/N):** after an install/update (and with `WTS --env`) the installer looks at PSReadLine (2.2.6 or newer recommended), a Nerd Font, Windows Terminal with
its settings (the popup follows its color scheme) and PowerShell 7. For anything missing or old it asks `[y/N]` (Enter = No): PSReadLine from the PowerShell Gallery for your user,
the CaskaydiaCove Nerd Font for your user (no administrator rights; a Windows Terminal fragment sets it for the PowerShell profiles), Windows Terminal and PowerShell 7 with winget.
On **N** nothing is installed and WTS keeps working as before with the minimum requirements (letters instead of icons, dark/light toggle instead of the terminal theme).
A declined item is not asked again by an update; `WTS --env` asks again. Nothing is asked when the output is redirected or with `--quiet`; `--yes` answers Y.

Messages are shown as `[INFO]`, `[OK]`, `[WARN]`, `[ERROR]`, `[UPD]`, `[NEW]`, `[DEL]` with a progress bar (like Julia's package manager) while downloading,
extracting and installing; everything is also written to `%TEMP%\WTS-install.log`. Exit codes: 0 ok, 1 error, 2 bad option.
The command installs for the current user only (no administrator rights).

If Windows says the script is not digitally signed: `Get-ChildItem . -Recurse -File | Unblock-File`
or `Set-ExecutionPolicy -Scope Process Bypass`.

## Manual (short)
| Action | How |
|---|---|
| Show suggestions | type, or **Ctrl+Space** |
| Navigate / insert / close | **Up/Down**, **Tab** or double-click (insert), **Enter** (run as typed), **Esc** |
| Settings | gear button in the popup |
| Pause / resume suggestions | eye button in the popup (barred eye = paused; Ctrl+Space still works) |
| Fuzzy match / history on or off | **F** / **H** buttons at the left of the popup footer (barred = off) or Ctrl+F / Ctrl+H (this tab only; start state in Settings) |
| Help (manual on GitHub) | `?` button in the popup |
| About (version, author, license) | info button in the popup, or `WTS-About` |
| Click / scroll / copy | click an item to select it, double-click to insert; wheel scrolls the list or the description (no scrollbar); drag in the description to select, right-click copies the selection (or all) |
| Resize the popup | Settings > "Allow resizing", then drag edges/corners; drag the bar between list and description to change their widths; double-click to reset |
| Zoom the popup | **Ctrl + mouse wheel** over the popup (on/off in Settings) |
| Icons | gear > File/folder icons (Auto / Nerd Font / Letters) |
| Fuzzy / learning / providers | gear: Learn from my choices, Highlight, Fuzzy matching, History, Tool help, Snippets |
| Export / import settings | gear > Export... / Import..., or `WTS-ExportSettings`, `WTS-RestoreSettings -Path file.json` |
| Snippets | `"snippets": { "gs": "git status -sb" }` in `%APPDATA%\WTS\settings.json`, then type `gs` |
| Forget what WTS learned | `WTS-ClearUsage` |
| Aliases of this session | `WTS-Alias` |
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
    Note over Prov: PowerShell, WTS, Tool (git, npm, docker ...), Fuzzy, History, Snippet, CMD (opt-in)
    Prov-->>KH: candidates, learned usage added to Score, de-duplicated by InsertText, sorted by Score
    KH->>KH: enrich: alias target, parameter help, matched letters
    KH->>UI: Show(items, anchor) via Dispatcher
    User->>KH: Up / Down
    KH->>UI: Select(index)
    UI-->>KH: click (ClickIndex in $sync)
    User->>KH: Enter or Tab
    KH->>KH: insert the chosen text
    KH->>UI: Hide
```

Key files: `core/Engine.ps1` (key handlers, orchestration), `core/Settings.ps1` + `core/TerminalTheme.ps1`
(settings, overrides, WT theme import), `core/Usage.ps1` (learning), `core/Enrich.ps1` (aliases, parameter help, highlight),
`providers/*` (completion sources; `providers/tools/*.txt` are the plain-text tool catalogs), `ui/*` (popup and settings).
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
| `WTS-GetProvider`, `WTS-SetProviderEnabled [-Mode auto/manual/off]`, `WTS-RegisterProvider`, `WTS-UnregisterProvider` | completion providers |
| `WTS-Perf [-Reset]`, `WTS-Refresh` | where the time goes (per provider / stage) / re-read aliases, command names, history and git refs in the background |
| `WTS-GetTerminalTheme` | read the active Windows Terminal color scheme |
| `WTS-ImportSettings`, `WTS-SaveSettings` | reload / save `%APPDATA%\WTS\settings.json` |
| `WTS-ExportSettings [-Path] [-IncludeUsage]`, `WTS-RestoreSettings -Path` | export your settings (and learned usage) to a file / restore them (the old ones are kept as `.bak`) |
| `WTS-ClearUsage` | forget what WTS learned from your choices |
| `WTS-Alias [-Name]` | list the aliases of this session with the real command and its description |

`WTS` is not an approved PowerShell verb, so `Import-Module` prints a warning about "unapproved verbs" unless you add `-DisableNameChecking`
(the installer, the profile block and the Windows Terminal profile already do). Auto-loading by typing a command name needs no switch.

## Installer
The installer is built with [NSIS 3](https://nsis.sourceforge.io/Download). It is per-user (no administrator rights), shows a license page,
adds the optional Windows Terminal profile **PowerShell + WTS**, and registers WTS in Windows Settings > Apps and Control Panel > Programs and Features so it can be uninstalled.

- Source: `installer/NSIS/WTS.nsi`
- Output: `WTS-Setup-1.0.3.exe`
- Build locally (Windows, NSIS installed): `installer\NSIS\build-installer.bat`
- Silent install: `WTS-Setup-1.0.3.exe /S`
- Installing over an older version is a clean install: the old module folder and docs are deleted first (so files that are gone in the new version do not stay), as are leftovers of the removed Inno/.NET installers and an old `Install.ps1`. It also installs `Install-WTS.ps1` inside the module folder so the `WTS` command (`WTS --help`, `--version`) works. Updating an installer-based install is done by running the newer `WTS-Setup-1.0.3.exe`.

On GitHub: push a tag (`git tag v1.0.3 && git push origin v1.0.3`); `.github/workflows/release.yml` builds the installer
and attaches it (plus `WTS-module-1.0.3.zip`) to the Release.

## Tool catalogs, checks and signing
- **Add a tool:** the knowledge for git, npm, docker, ... is plain text in `src/WTS/providers/tools/*.txt` (format: `providers/tools/README.txt`: `tool`, `cmd` and `opt` lines). Add a file or a line, open a new terminal tab.
- **Checks:** `pwsh -File scripts/Test-WTS.ps1 [-Analyzer]` parses every script, checks ASCII-only, that no script wraps a generic List in `@( )` (fails on PowerShell 7.7), JSON, the manifest exports, the popup help against the installer options, the tool catalogs and that the version is the same everywhere. The workflow `ci` runs it on every push; `release` runs it before building the installer.
- **Code signing (optional):** with the secrets `WTS_SIGN_PFX_BASE64` and `WTS_SIGN_PFX_PASSWORD` the release workflow signs the installer; see [docs/SIGNING.md](docs/SIGNING.md).

## Keywords
WTS, Windows Terminal Smart, Windows Terminal autocomplete, smart autocomplete for terminal, PowerShell autocomplete, PowerShell autosuggest, PSReadLine popup, IntelliSense for PowerShell,
CMD / DOS command completion, Git autocomplete, npm, docker, kubectl, winget, dotnet, gh, pip completion, command-line completion for Windows Terminal (WT).

## License and attribution
[WTS Noncommercial License with Attribution 1.0](LICENSE): free to use, modify and share for noncommercial
purposes; every copy or fork must keep the license and state *"Based on WTS. Original idea and base code by
OSden GK init."* For-profit companies must buy a commercial license. This is source-available, not OSI open source.
**The name WTS** ("WTS : Windows Terminal Smart", the `WTS-` command prefix and the logo) belongs to the Author ([LICENSE](LICENSE) section 7): a fork, derivative or similar application must use another name, or buy the name / the application from the Author (see [COMMERCIAL-LICENSE.md](COMMERCIAL-LICENSE.md)).
Not legal advice: have a lawyer review the license before relying on it.

Contributions: see [CONTRIBUTING.md](CONTRIBUTING.md) (contributors grant the Author relicensing rights).
