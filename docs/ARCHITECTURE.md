# WTS : Windows Terminal Smart - architecture

Smart Autocomplete / Autocomplete for Terminal (WT), PowerShell, DOS, Git, etc.

## Why two threads
`PSReadLine` runs the line editor on the shell thread and blocks it between keystrokes. A WPF window
created on that thread has no message loop and never paints. WTS runs the popup in a separate STA
runspace with a WPF `Dispatcher` and talks to it through delegates stored in a synchronized hashtable (`$sync`).
All completion logic stays in the shell runspace, inside key handlers (no timers or background events).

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

## Files
| File | Role |
|---|---|
| `WTS.psm1` / `.psd1` | Module loader and manifest (dot-sources the files below, exports commands) |
| `core/Settings.ps1` | Defaults, dark/light palettes, load/save of `%APPDATA%\WTS\settings.json`; per-profile / per-folder `overrides` (`Update-WTSFolderSettings`); provider on/off map (`Set-WTSProviderMap`); `WTS-ExportSettings` / `WTS-RestoreSettings` |
| `core/TerminalTheme.ps1` | Reads Windows Terminal `settings.json` (JSONC), finds the profile via `WT_PROFILE_ID`, derives popup colors from its scheme |
| `core/Engine.ps1` | PSReadLine key handlers, candidate collection (native parallel-array sort, no per-item cmdlets), skip-while-typing, provider switches (Ctrl+F / Ctrl+H toggle fuzzy / history, `Sync-WTSToggleRequests` applies the footer F / H clicks) and Ctrl+Space, housekeeping on Enter, insert, Enable/Disable, status |
| `core/Worker.ps1` | Background worker: one low-priority runspace + `BlockingCollection` job queue (`Send-WTSJob`), shared results in a synchronized hashtable (`$script:WTS.Shared`), `WTS-Refresh`; synchronous fallback when `performance.backgroundWorker` is false |
| `core/WorkerJobs.ps1` | The jobs the worker runs (`catalog`, `names`, `history`, `git`, `paramtips`, `syntax`); module-state free, so the same text runs in the worker runspace |
| `core/Catalog.ps1` | Pure parser of `providers/tools/*.txt` (also run by the worker) |
| `core/Perf.ps1` | Stopwatch counters per provider / stage, slow-provider guard, `WTS-Perf` |
| `providers/ProviderRegistry.ps1` | Provider registry (modes auto / manual / off, optional `-Context` / `-Exclusive`) + the PowerShell provider (`CommandCompletion.CompleteInput`, with an in-memory narrowing cache while you type the same word) |
| `core/Usage.ps1` | Learning: counts of inserted items per command and per folder in `%APPDATA%\WTS\usage.json`; `Get-WTSUsageBoost` adds to `Score`; `WTS-ClearUsage` |
| `core/Enrich.ps1` | Final touches on the few items that are shown: alias -> real command (Kind `Alias`) with its description, parameter help (`Get-WTSParameterTip`: table built by the worker job `paramtips`) and alias syntax (job `syntax`) - dictionary lookups only, `Match` indexes for highlighting; `WTS-Alias` |
| `providers/ToolProvider.ps1` | `ToolProvider`: reads the catalogs in `providers/tools/*.txt` (`Import-WTSToolCatalog`) and suggests tools, sub-commands and options with descriptions; dynamic git branches / tags / remotes (`Get-WTSGitInfo` reads what the worker's `git` job found; a refresh is queued only when the repository time stamps changed) and npm scripts (5 s cache). Never parses or runs git on the key path |
| `providers/tools/*.txt` | Plain-text catalogs: git, npm, gh, docker, kubectl, dotnet, winget, pip, cmd (CMD built-ins, flag `cmd`), windows (native tools), powershell (cmdlet descriptions for the alias help); format in `providers/tools/README.txt` |
| `providers/FuzzyProvider.ps1` | Switch (Ctrl+F / F button). Letters-in-order matching over the worker's in-memory command-name list (three regex passes over one text block), ranked by a small scoring function (Score 0.4-0.9, below prefix matches) |
| `providers/HistoryProvider.ps1` | Switch (Ctrl+H / H button). Earlier command lines (the worker reads the PSReadLine history file when it changes) that start with / contain the typed text |
| `providers/SnippetProvider.ps1` | The user's `snippets` from the settings |
| `providers/CmdProvider.ps1` | Optional CMD command provider (off by default); descriptions come from the tool catalog |
| `providers/WTSprovider.ps1` | `WTSProvider` (on by default): help for the `WTS-` commands and the `WTS` options. Catalog in `Get-WTSHelpCatalog`; the help text goes into `Tooltip`, which the description panel shows. Score 1.5 so it wins the de-duplication against the plain PowerShell item |
| `ui/OverlayWindow.ps1` | Shell-side host: starts/stops the UI runspace, maps the console cursor to screen coordinates, sends Show/Hide/Select |
| `ui/UiThread.ps1` | UI runspace: builds the popup, non-activating window styles, theme switching, footer buttons (eye pause toggle, help, about, gear, sun/moon); the eye state lives in `$sync.Paused` and is read by the shell side (`Test-WTSPaused`) |
| `core/Cli.ps1` | `WTS-Invoke` / alias `WTS`: runs `Install-WTS.ps1` (`WTS --update`, `--version`, ...) |
| `core/Engine.ps1` (also) | `WTS-Switch` / alias `WTS-Tog` toggle `WTS-Enable` / `WTS-Disable` |
| `ui/AboutWindow.ps1` | About window: version (from `WTS.psd1` via `$sync.Version`), author, license summary |
| `ui/SettingsWindow.ps1` | Settings window (runs on the UI thread, themed like the popup); options for learning, highlight and providers; Export / Import buttons |
| `scripts/Test-WTS.ps1` | Static checks used by the workflows `ci` and `release` (syntax, ASCII, no generic List inside the array operator (PowerShell 7.7), JSON, exports, help catalog, installer options, tool catalogs, version) |
| `.github/workflows/ci.yml`, `release.yml` | Checks on every push; installer build (after the checks) with optional signing (`docs/SIGNING.md`) |
| `Diagnostic.ps1` | Self-check script |

## File map

```mermaid
flowchart LR
    PSM["WTS.psm1 / WTS.psd1<br/>loads the files<br/>exports the WTS- commands"]
    subgraph CORE["core"]
        direction TB
        ENG["Engine.ps1<br/>key handlers<br/>WTS-Enable / WTS-Disable"]
        SETT["Settings.ps1"]
        THEME["TerminalTheme.ps1"]
        CLI["Cli.ps1<br/>WTS-Invoke (alias WTS)"]
        USE["Usage.ps1<br/>learning"]
        ENR["Enrich.ps1<br/>aliases, parameter help, highlight"]
        SETT --> THEME
    end
    subgraph PROVS["providers"]
        direction TB
        REG["ProviderRegistry.ps1<br/>PowerShell provider"]
        WTSP["WTSprovider.ps1<br/>help for the WTS- commands"]
        TOOLP["ToolProvider.ps1 + tools/*.txt<br/>git, npm, docker, ..."]
        EXTRA["FuzzyProvider / HistoryProvider<br/>SnippetProvider"]
        CMDP["CmdProvider.ps1<br/>(opt-in)"]
    end
    subgraph UIF["ui"]
        direction TB
        OV["OverlayWindow.ps1<br/>shell side"]
        UIT["UiThread.ps1<br/>popup"]
        SW["SettingsWindow.ps1<br/>AboutWindow.ps1"]
        OV --> UIT --> SW
    end
    INST["Install-WTS.ps1<br/>install / update / uninstall"]
    PSM --> CORE
    ENG -- "asks every enabled provider" --> PROVS
    ENG -- "boost, then enrich" --> USE
    ENG --> ENR
    ENG -- "Show / Hide / Select" --> OV
    CLI -. "runs" .-> INST
```

## Performance architecture (1.0.2)
**Threads, honestly:** three things run concurrently - the shell thread (PSReadLine + the key handlers; everything the popup needs to decide is computed here), the WPF UI thread (draws the popup, handles clicks) and **one** background worker runspace (BelowNormal priority; a job queue for git refs, tool catalogs, command names, history file, parameter help, alias syntax). There is no pool of workers and no parallel loop (`ForEach-Object -Parallel`, `Start-ThreadJob`): the jobs are I/O-bound or tiny, runspace start-up costs more than they save, and results for the *current* key must exist before the next key anyway. Fuzzy scoring and history lookup run on the shell thread, in memory, with capped work (switchable with Ctrl+F / Ctrl+H).
PSReadLine runs a key handler on the shell thread and draws the typed character only after the handler returns, so **the handler time is the typing latency**. Rules that follow:
1. The key path does only in-memory work: the PowerShell completion (the 1.0.1 baseline, narrowed from a cache while typing the same word), dictionary lookups, a native sort. No `Get-Command`, AST parsing, process start, file read or `Sort-Object`/`Add-Member` per item.
2. Anything slow is a **job** for the background worker (`Send-WTSJob`): the key handler asks, returns, and reads the result when it is there (`$script:WTS.Shared`). A missing result means "nothing from that provider for this key press", never a wait.
3. Optional work is a **switch** (provider mode `manual`/`off` until you press Ctrl+F / Ctrl+H or click the F / H buttons; Ctrl+Space asks everything once), not on every key. When a switch is on, its work is capped (fuzzy: 40 names per tier, 100 in total; history: last 600 lines, 4 hits).
4. If keys are already waiting (`[Console]::KeyAvailable`) the update is skipped; a skipped popup is marked stale and closed by the next Up/Down/Enter/Tab so a stale list is never used.
5. Housekeeping (alias snapshot, history, git refs) happens on Enter, when you wait for the command anyway.
6. Everything is measured (`WTS-Perf`); an automatic provider that is slow four times in a row is switched to on-request.

```mermaid
flowchart LR
    K["key press<br/>(shell thread)"] --> H["key handler<br/>in-memory only"]
    H --> P["popup (WPF thread)"]
    H -- "Send-WTSJob (returns at once)" --> Q["job queue"]
    Q --> W["background worker<br/>catalog, names, history,<br/>git, parameter help"]
    W -- "results" --> S["shared memory<br/>($script:WTS.Shared)"]
    S -. "read only" .-> H
```

**Would compiled modules (C++ / Rust) make it faster?** Not for this problem. The time was not spent in slow algorithms but in (a) blocking the PSReadLine thread with work that does not have to be there and (b) PowerShell overhead per call (cmdlets, `Get-Command`, AST, process starts), which a compiled DLL would still pay at every call from the script (the call boundary, marshalling, a DLL per architecture x64/ARM64 for Windows PowerShell 5.1 and 7, antivirus false positives on unsigned native code, a toolchain on the build machine). Threads and caches remove the cost; native code would only speed up the part that is already about a millisecond. A compiled helper becomes worthwhile when there is a **big index to search** (for example tens of thousands of file names or a full-text index of man pages) or when work should live in a separate long-running process (a small daemon that the shell talks to over a named pipe). The cheapest first step then is C# (compiled into a .NET assembly in CI, loaded with `Add-Type -Path`; no extra runtime on Windows PowerShell 5.1), Rust only for a separate daemon. The worker job interface (`Send-WTSJob` / `$script:WTS.Shared`) is the place where such a helper would plug in without touching the key handlers.

## Flow of one keystroke
0. (1.0.2) If more keys are already waiting, the update is skipped (see Performance architecture).
1. A printable-key handler inserts the character, then calls `Update-WTSPopup`.
2. `Update-WTSPopup` first applies the folder overrides (`Update-WTSFolderSettings`), reads `GetBufferState`, asks the providers that apply (mode auto, plus the on-request ones that were requested) for candidates, adds the learned usage boost to the sort keys, sorts them (native parallel-array sort) and de-duplicates, cuts to `maxItems`, then `Update-WTSItemInfo` (core/Enrich.ps1) enriches only those few items (alias target and description, parameter help, `Match` positions for highlighting). When an item is inserted, `Complete-WTSSelected` calls `Add-WTSUsage`.
3. `Get-WTSAnchor` estimates the cursor's screen position (Windows Terminal exposes no cell metrics, so it uses the window client rect, `position.chromeTop`/`padding`, and the console size).
4. `Show-WTSPopup` sends the items and anchor to the UI thread; the UI thread positions the window with `SetWindowPos` (topmost, no activation) and keeps it on-screen.
5. Up/Down/Enter/Tab/Esc handlers act on the popup only while it is open; otherwise they call the normal PSReadLine functions.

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

## Icons and window tracking
`ui/UiThread.ps1` picks the glyph per item: a Nerd Font codepoint chosen by kind and file extension when the profile font
(read from the Windows Terminal `settings.json` by `WTS-GetTerminalTheme`) is a Nerd Font or `icons` is `nerd`, otherwise a letter.
A 60 ms dispatcher timer compares the terminal window rectangle with the one captured when the popup was shown: a pure move shifts
the popup by the same offset with `SetWindowPos`; a size change or minimize hides it; losing foreground hides it.

## Tool catalogs
`providers/tools/*.txt` are parsed once per session (`Import-WTSToolCatalog`, warmed up by `WTS-Enable`) into tool objects with commands (`Cmds`, `CmdList`) and options (global `Opts`, per command `Opts`). Line types: `tool NAME | description | flags`, `cmd NAME | description | usage` (several words allowed), `opt names | description` (indented = belongs to the last `cmd`). Flag `cmd` marks a CMD built-in (offered after `cmd /c` or when `CmdCommandProvider` is on); `alias=` gives other names; an option starting with `/` makes the tool "slash style". `Get-WTSToolCompletions` finds the longest matching command from the typed words, then offers options (word starts with `-` or `/`), dynamic values (git refs, npm scripts) or the next sub-command words. `powershell.txt` only maps cmdlet names to descriptions for the alias help. Descriptions are static text, so no `Get-Help` or process start is needed except the git calls.

## Learning, overrides and settings flow
`Usage.ps1` keeps two hashtables (`cmd`: `"<command>|<inserted text>"`, `dir`: `"<folder>|<inserted text>"`), saved every 10 picks and on `WTS-Disable` / module removal, pruned at 3000 keys. Boost = `min(0.9, 0.25 * ln(1 + n))` with `n = cmdCount + 2 * dirCount`. `WTS-ImportSettings` builds the settings (defaults, user file, terminal theme), applies the overrides that match the Windows Terminal profile (`Get-WTSProfileName`) and keeps the ones with a `folder` in `FolderRules`; `Update-WTSFolderSettings` re-evaluates them when the current folder changes. `BaseJson` (what the Settings window and the exporter write) never contains the applied overrides.

## Settings and theme
`settings.json` (user file overrides the one in the module) is re-read when it changes. With `useTerminalTheme` the
colors come from the active WT scheme; otherwise from the `popupTheme` palette (`dark`/`light`). Only colors
that differ from the palette are written back to disk.

## Windows Terminal integration
No plugin API exists. The installer writes a profile fragment to
`%LOCALAPPDATA%\Microsoft\Windows Terminal\Fragments\WTS\wts.json` defining "PowerShell + WTS"
(`pwsh -NoExit -Command "Import-Module ... -DisableNameChecking; WTS-Enable"`). Optionally it adds a marked block to the PowerShell 7
profile to enable WTS in every WT tab. It registers an Apps & features entry for uninstall.

## Extending: add a completion provider
```powershell
WTS-RegisterProvider -Name 'MyProvider' -Enable -GetCompletions {
    param($line, $cursor)          # do not name parameters $input or $matches
    [pscustomobject]@{ Display='foo'; InsertText='foo'; ReplacementIndex=0; ReplacementLength=$cursor
                       Tooltip='My item'; Kind='Command'; Score=1.0; Provider='MyProvider' }
}
```
Candidates are de-duplicated by `InsertText`, sorted by `Score` then provider order, and capped by `maxItems`.

## Install script (`Install-WTS.ps1`) and the `WTS` command
`Install-WTS.ps1` is a command-line tool (options `--update`, `--check`, `--install`, `--uninstall`, `--purge`, `--profile`, `--env`, `--no-env`, `--yes`, `--ref`, `--force`,
`--quiet`, `--no-progress`, `-V/--version`, `-h/--help`; also `-name` and `/name`). It is wrapped in one function, parses
`$args` itself (so `--option` works, and so does `irm ... | iex` with `$env:WTS_ARGS`), and sets `$LASTEXITCODE` instead of calling `exit`.
Source: a local clone/release folder if present (unless `--ref` is given), otherwise it downloads
`https://github.com/osdenprog/WTS/archive/<ref>.zip` with `HttpClient` (progress bar), extracts it with a zip-slip guard and copies the module to
`Documents\PowerShell\Modules\WTS` (Windows PowerShell 5.1: `WindowsPowerShell\Modules\WTS`), after removing the old files.
`--update` (and `irm | iex` when WTS is installed) downloads the archive, builds a manifest (SHA-256 per file, text files without carriage returns) of the
downloaded module + `Install-WTS.ps1` and of each installed copy (`Get-Manifest`, `Compare-Manifest`). GitHub is the master: the result is
"changed", "new", "only local" (to be deleted) and "identical". If all are identical nothing happens (unless `--force`); otherwise `Sync-Module` deletes the
installed folder and copies everything from scratch, re-hashes it to verify, and `Show-Report` prints `[UPD]`/`[NEW]`/`[DEL]` lines. `Remove-Legacy` deletes the old
module folders `WTautoS`/`WTAutosuggest` and an old `Install.ps1` of an installer-based install. `Update-ProfileBlocks` rewrites every WTS block in the profiles
(the markers of this and older versions) with the current text, so the profile always has `Import-Module WTS -DisableNameChecking`. `Show-Leftovers` only warns (other copies in `PSModulePath`,
own `Import-Module WTS` lines outside the block); PSModulePath folders are never deleted automatically because a development checkout may be listed there.
`--check` runs the same download and comparison but only prints the lists (`Show-Check`). After an install/update `Invoke-EnvCheck` inspects PSReadLine (`Get-Module -ListAvailable`), a Nerd Font (font registry entries, HKCU and HKLM), Windows Terminal and its `settings.json`, and `pwsh.exe`; for each missing item `Read-YesNo` asks `[y/N]` (default N; `--yes` answers Y; no question when the output or input is redirected or with `--quiet`). Installs are per user: `Install-Module PSReadLine -Scope CurrentUser`, the CaskaydiaCove Nerd Font zip from the nerd-fonts release unpacked to `%LOCALAPPDATA%\Microsoft\Windows\Fonts` with `HKCU` font registry entries plus a Windows Terminal fragment (`wts-font.json`), winget for Windows Terminal / PowerShell 7. Declined items are stored in `%APPDATA%\WTS\installer.json`. A failure never stops the install: WTS keeps working with the minimum requirements.
With no option: run from a file (`$PSCommandPath` set) it shows the help, through `irm | iex` it installs or updates. A copy of the script is placed in the module folder; `core/Cli.ps1` exports `WTS-Invoke` with the alias `WTS`, which runs that copy
(the module is auto-loaded when `WTS` is typed). Log file: `%TEMP%\WTS-install.log`.

## Roadmap: language-specific providers (planned, not implemented)
Providers for C# (`csi.exe`, `dotnet`), Python (`python.exe`) and other languages are planned. Rules agreed so far:
- A language provider is **context bound**: it is active only inside its own environment (Python suggestions only in a Python command or session, C# suggestions only in a C# interactive session) and returns nothing everywhere else, so it never mixes with the normal PowerShell, git or CMD suggestions.
- Each language provider ships with its own full manual (a `docs/` page and help entries in the popup, like `WTSprovider.ps1` does for WTS itself); a new language is added as a provider file plus a manual.
- Design question to settle first: WTS works through PSReadLine key handlers, which are active at the PowerShell prompt only. While `python.exe` or `csi.exe` owns the console (their own REPL), PSReadLine is not running, so in-REPL suggestions need another mechanism (for example a startup hook of the interpreter, or a console input layer). Until then a language provider can already help at the PowerShell prompt, for example in `python -m <module>` / `python script.py <file>` / `dotnet csi` command lines, using a context check such as "the command word is `python`".
- Planned shape: a provider gets an optional context test (which command word or session it belongs to) next to `GetCompletions`; `WTS-RegisterProvider` would take it as a parameter.

## Windows installer
One installer exists: NSIS. It is per-user, installs to `%LOCALAPPDATA%\Programs\WTS`, shows the license, optionally writes the
Windows Terminal profile fragment, and registers an uninstall entry.

- `installer/NSIS/WTS.nsi`: NSIS 3 script (Modern UI 2): license, components page (module required, Windows Terminal profile optional), directory page,
  per-user install, Apps & Features entry in `HKCU`, uninstaller that offers to delete `%APPDATA%\WTS`; the profile fragment is written with `FileWrite`
  (backslashes in the module path become `/` so no JSON escaping is needed).
- The NSIS script does a clean install over an older version: it deletes `$INSTDIR\WTS` (only if it holds `WTS.psd1`) and `docs\*.md`, the old `Install.ps1` and leftovers of the removed Inno/.NET installers, then copies the module (`File /r src\WTS`, so new files such as `providers/WTSprovider.ps1` are included automatically) plus `Install-WTS.ps1`.
- `installer/NSIS/build-installer.bat`: builds `installer\NSIS\dist\WTS-Setup-1.0.2.exe`.

`.github/workflows/release.yml` builds it on GitHub Actions for tags `v*`.
