# Changelog

## 1.0.3 - 2026-12-12
- **License: the name WTS is reserved to the Author (2026-12-13).** `LICENSE` section 7 (was "No trademark rights") now states that the name "WTS" / "WTS : Windows Terminal Smart", the `WTS-` command prefix and the logo belong to the Author; forks, derivatives and similar applications must use another name (or obtain a written license to the name / buy WTS from the Author). Also in `NOTICE`, `COMMERCIAL-LICENSE.md`, README and the About window.
- **Enter runs what you typed; Tab or a double-click completes (2026-12-13).** With the popup open, Enter no longer inserts the highlighted suggestion first: it closes the popup and runs the line as typed. Tab (or a double-click on an item) inserts the highlighted item. The old behaviour is the setting `enterCompletes: true` (Settings window: "Enter inserts the highlighted suggestion").
- **Popup clicks fixed (2026-12-13):** a double-click used `SendKeys.SendWait`, which blocks the popup thread until the terminal has processed the key, while the shell thread was already asking the popup to hide (lag and lost double-clicks since 1.0.2). It now sends the Tab without waiting; a single click draws the highlight first and the description a moment later; a click on an item is no longer discarded when the list was marked stale by fast typing. With `$env:WTS_DEBUG = 1` the duration of each click is written to `%TEMP%\WTS.log` (lines starting `ui click`). Second round (2026-12-13, from the log of a 1.0.3 test): a click on the *letters* of an item was ignored when fuzzy highlighting had split the text into runs (the click source was not a visual, so no item was found) - the item is now found by a hit test; a double-click is now two clicks on the same item within 500 ms (WPF also demanded the same pixel area); the mouse wheel looks up the list's scroll viewer once instead of on every step. `WTS_DEBUG=1` now also logs, per click, whether the terminal is still the foreground window and, per Tab, the popup state (`tab: visible=... clickIndex=...`). Third round (2026-12-13): the non-waiting `SendKeys.Send` turned out not to deliver the Tab at all (single clicks worked, double-clicks did not complete); the Tab is now sent with the Win32 call `keybd_event` (small type `WTSKeys`, compiled by the popup thread when it is idle after start-up; `SendKeys.SendWait` only as a fallback). `WTS_DEBUG=1` logs `tab key sent with ...`.
- **Pasting no longer makes the popup suggest at every pasted character.** While text is pasted (Ctrl+V, right click, Shift+Insert) the popup is hidden and not asked for each character; it comes back with the first key you type after the paste. A paste is recognised by keys already waiting in the input queue or arriving faster than anyone can type, and ends when no character came for 40 ms. Settings: `performance.pastePause` (default on), `pasteGapMs` (12), `pasteHoldMs` (40), check box "Pause the popup while pasting" in the Settings window; `WTS-Perf` counts `Pasted`. Ctrl+V and Shift+Insert are bound to a handler that hides the popup and pastes (`WTS-Disable` restores them).
- Fix: `Install-WTS.ps1` ended with `[ERROR] Argument types do not match` at the end of an update on PowerShell 7.7 (a generic List wrapped in the array operator); `scripts/Test-WTS.ps1` now fails when any script does this, and checks the language catalogs.

## 1.0.2 - 2026-12-08
- **Speed (reworked after the first 1.0.2 test, goal: as fast as 1.0.1 or faster).** The 1.0.2 features did their work inside the key press, and PSReadLine waits for the key handler, so typing felt slow. Now:
  - A **background worker** (one low-priority runspace, `core/Worker.ps1` + `core/WorkerJobs.ps1`) parses the tool catalog, builds the list of command names, reads the history file, asks git for branches/tags/remotes and builds parameter help and syntax text. The key handler only reads finished results from memory (a result that is not ready yet is simply skipped for that key press). Switch off with `performance.backgroundWorker: false` (same jobs, run synchronously).
  - **Skip while typing:** when more keys are already waiting the popup update is skipped; the last key of the burst updates it (`performance.skipWhileTyping`). Self-adjusting on slow computers.
  - **Cache:** while you keep typing the same word, the previous PowerShell completion result is narrowed in memory instead of asking PowerShell again (`performance.cache`); git refs are re-read only when the repository changed (HEAD / refs time stamps); npm scripts, WTS help catalog, aliases and descriptions are cached.
  - **Fuzzy and history are switches:** `Ctrl+F` / `Ctrl+H` (`keyBindings.fuzzy` / `keyBindings.history`) switch fuzzy matching / history on (asked on every key) or off for the current tab, and the two **F** / **H** buttons in the popup footer (left group, separate from the mode/about/help/eye/gear icons; the letter is barred and dim when off, accent colored when on) do the same by click. `Ctrl+Space` asks all providers. The switch is per tab; the start state is the `providers` setting (Settings window: On / Switch / Never). Fuzzy scoring is capped (40 names per tier, 100 in total, native sort) so that it stays quick when it is on. A provider now has a mode: `auto` (every key press), `manual` (on request) or `off` (`providers` in settings.json; `true`/`false` still work). Defaults: fuzzy and history `manual`; settings files from before this change that had them `true` are migrated to `manual` (set `"auto"` to get the old behaviour back). Fuzzy matching now uses the in-memory name list (one regex pass) instead of a wildcard completion; `Ctrl+H` on an empty prompt lists the latest history lines and also finds lines that merely contain the text.
  - Cheaper key path: no `Get-Command`, AST parsing, `Sort-Object`/`Add-Member` per item or git calls while typing; usage boost is computed inline; settings are checked every 3 s; housekeeping (alias snapshot, history, git refs) runs when you press Enter.
  - **Slow-provider guard:** an automatic provider that takes more than `performance.slowProviderMs` (60) ms four times in a row is switched to on-request.
  - New commands: `WTS-Perf` (time per provider/stage, skipped keys, cache hits) and `WTS-Refresh`; `WTS-SetProviderEnabled -Mode auto|manual|off`; `WTS-CompletionTest -All`; the Settings window has the provider modes, the two keys and the performance options. `WTS-RegisterProvider` got `-Mode`, `-Context` and `-Exclusive` (providers that apply only in a given context; used by the planned language providers).
  - Fix: the enrich step failed with "Argument types do not match" on PowerShell 7.7 (a generic List passed to `@()`), which stopped the popup from appearing; plain arrays are used now.
  - Safety: skipping while typing happens only when the last update was slow and never more than twice in a row; `WTS-Status` shows `LastLog` (the last internal error/notice, also without `WTS_DEBUG`).
  - Compiled modules (C++/Rust): not needed for this fix; see the answer in `docs/ARCHITECTURE.md` (Performance architecture).
- **Learning:** WTS remembers which suggestions you pick, per command and per folder (`%APPDATA%\WTS\usage.json`), and ranks them higher next time. Setting `learning`; new command `WTS-ClearUsage`.
- **Fuzzy matching:** `FuzzyProvider` finds `Get-Command` from `gcm`, `Get-ChildItem` from `gci`, ranked below real prefix matches; the typed letters are highlighted in the list (setting `highlightMatch`); both can be turned off.
- **Inline parameter help:** after a command and `-` the description panel shows type, mandatory, position, pipeline input, allowed values and aliases of the parameter.
- **Aliases elaborated:** an alias is shown as `ls  ->  Get-ChildItem` with a new Alias icon; the description panel says what it stands for, describes the native command, lists its other aliases and syntax. New command `WTS-Alias`.
- **Tool provider with descriptions** (`providers/ToolProvider.ps1`, catalogs `providers/tools/*.txt`, format in `providers/tools/README.txt`): **git** (all commands and options, branches / tags / remotes of the repository), **npm** (scripts from `package.json`), **docker**, **kubectl** (alias `k`), **dotnet**, **winget**, **gh**, **pip**, the **CMD** built-ins with their switches (after `cmd /c`, or with `CmdCommandProvider`; its tooltips now have descriptions), **Windows tools** (ipconfig, ping, robocopy, netsh, ssh, curl, tar, wsl, ...) and one-line descriptions for the PowerShell cmdlets.
- **History provider** (earlier matching command lines) and **snippets** (settings `snippets`, `SnippetProvider`).
- **Per-profile and per-folder settings:** the settings key `overrides` (`profile` and/or `folder` pattern + `settings`); new key `providers` turns each provider on or off at start.
- **Export / import settings:** Export... / Import... buttons in the Settings window; commands `WTS-ExportSettings [-Path] [-IncludeUsage]` and `WTS-RestoreSettings -Path` (the old file is kept as `settings.json.bak`). The Settings window also has checkboxes for learning, highlighting, fuzzy, history, tool help and snippets.
- **Installer environment check:** after an install/update (and with `WTS --env`) `Install-WTS.ps1` checks PSReadLine, a Nerd Font, Windows Terminal with its theme and PowerShell 7, and offers to install or update what is missing with a `[y/N]` question (default N: WTS keeps working with the minimum requirements); per-user installs without administrator rights; declined items are remembered (`%APPDATA%\WTS\installer.json`). New options `--env`, `--no-env`, `-y`/`--yes`.
- **`WTS --check`** (alias `--dry-run`): shows what `--update` would change (UPD / NEW / DEL, profile block, leftovers) and the state of the optional extras, without changing anything.
- **GitHub checks:** `scripts/Test-WTS.ps1` (syntax parse, ASCII-only, JSON, manifest exports, popup help vs installer options, tool catalogs, version consistency, optional PSScriptAnalyzer), workflow `ci` on every push, and the release workflow runs the checks before it builds the installer.
- **Code signing (optional):** the release workflow signs the installer with `signtool` when the secrets `WTS_SIGN_PFX_BASE64` and `WTS_SIGN_PFX_PASSWORD` exist; see `docs/SIGNING.md`.
- Product name and search keywords: **WTS : Windows Terminal Smart** - "Smart Autocomplete / Autocomplete for Terminal (WT), PowerShell, DOS, Git, etc." in the README, manual, architecture page, About window, installer, module manifest (Description and Tags) and release docs. Roadmap: context-bound language providers for C# and Python (planned, see `docs/ARCHITECTURE.md`).
- Popup help (`WTSprovider.ps1`), README, MANUAL, ARCHITECTURE, installer help and the NSIS / release workflow files were updated; the version is 1.0.2 everywhere (installer `WTS-Setup-1.0.2.exe`).

## 1.0.1 - 2026-12-05 to 2026-12-06
- Font size now applies to the whole popup (list, description panel, footer, width), not only the list.
- Zoom: hold Ctrl and scroll the mouse wheel over the popup to change the font size; on/off in Settings (`zoomOnWheel`, saved to `fontSize`).
- Description panel: full text (no cut-off), scrollable with the wheel (no visible scrollbar), selectable by mouse drag
  (double-click word, triple-click all; the highlight is drawn by WTS itself), right-click copies the selection or everything.
- The wheel also scrolls the suggestion list.
- Items in the list can be clicked to select them (the description follows; Enter/Tab insert the clicked item); double-click inserts.
- New option `resizable`: resize the popup with the mouse from edges and corners (size remembered in `popupSize`, double-click an edge to reset),
  plus a splitter between the list and the description to make one side wider than the other (`detailSplit`, double-click to reset).
- Popup footer: new eye button (pause/resume automatic suggestions; barred eye when paused, Ctrl+Space still opens the popup), new help button (opens the manual on GitHub), larger drawn info icon.
- The only Windows installer is now NSIS (`installer/NSIS/WTS.nsi`, output `WTS-Setup-1.0.1.exe`); the release workflow builds it. The Inno Setup and .NET installers (and their folders) were removed.
- Modern progress bar in `Install-WTS.ps1` (green label, thin blue/gray line, percent with one decimal, like Julia's package manager).
- `Install-WTS.ps1` run from a file with no option shows the help (use `--install` to install); through `irm | iex` it installs (or updates).
- `Install.ps1` is now `Install-WTS.ps1`, a real command line tool with options `--update` (compares every file with GitHub, see below; also automatic with
  `irm ... | iex` when WTS is already installed), `--install`, `--uninstall` (`--purge`), `--profile`, `--ref`, `--force`, `--quiet`,
  `--no-progress`, `-V`/`--version`, `-h`/`--help`, log lines, a progress bar and a log file.
- New command `WTS` (alias of `WTS-Invoke`) runs the same tool from any terminal once WTS is installed: `WTS --update`, `WTS --version`.

- All commands now start with `WTS-`. Renamed: `Invoke-WTS` -> `WTS-Invoke`, `Enable-WTS` -> `WTS-Enable`, `Disable-WTS` -> `WTS-Disable`,
  `Tog-WTS` -> `WTS-Tog`, `Switch-WTS` -> `WTS-Switch`, `Get-WTSStatus` -> `WTS-Status`, `Show-WTSAbout` -> `WTS-About`,
  `Show-WTSSettingsWindow` -> `WTS-Settings`, `Test-WTSPopup` -> `WTS-PopupTest`, `Test-WTSCompletion` -> `WTS-CompletionTest`,
  `Get-WTSProvider` -> `WTS-GetProvider`, `Set-WTSProviderEnabled` -> `WTS-SetProviderEnabled`, `Register-WTSProvider` -> `WTS-RegisterProvider`,
  `Get-WTSTerminalTheme` -> `WTS-GetTerminalTheme`; also `Unregister-WTSProvider` -> `WTS-UnregisterProvider`, `Import-WTSSettings` -> `WTS-ImportSettings`,
  `Save-WTSSettings` -> `WTS-SaveSettings`. The alias `WTS` is unchanged. The old names no longer exist.
- Because `WTS` is not an approved verb, `Import-Module` warns unless `-DisableNameChecking` is given; the installer, the profile block and the Windows Terminal profile pass it.
- New provider `providers/WTSprovider.ps1` (`WTSProvider`, on by default): type `WTS-` (or `WTS`, or part of a command name) and the popup lists the WTS commands with
  description, usage, parameters and examples in the description panel; after `WTS ` it lists the command line options (`--update`, ...) with descriptions.

- `Install-WTS.ps1` / `WTS --update` now compares every file with GitHub instead of only the version number (changes published under the same version are installed):
  GitHub is the master; if anything differs the installed copy is deleted completely and installed from scratch (files from older versions disappear), then verified.
  The end of the run lists the updated (`[UPD]`), new (`[NEW]`) and deleted (`[DEL]`) files; nothing is touched when all files are identical.
- The installer removes leftovers of old versions (old module names `WTautoS`/`WTAutosuggest`, an old `Install.ps1`) and warns about other WTS copies in `PSModulePath`.
- An existing WTS block in the PowerShell profile (also from older versions) is rewritten on every install/update to `Import-Module WTS -DisableNameChecking` and the new `WTS-` command names.

- NSIS installer: installing over an older version is now a clean install (old module folder and docs deleted first, plus leftovers of the removed Inno/.NET installers and an old `Install.ps1`), and `Install-WTS.ps1` is installed in the module folder so the `WTS` command works.

- README and `docs/ARCHITECTURE.md`: the ASCII architecture drawing is replaced by Mermaid diagrams (thread model, keystroke sequence, file map) that GitHub renders as graphics.

## 1.0.0
First public release.
- Autosuggest popup for PowerShell in Windows Terminal (while typing and on Ctrl+Space), details panel.
- Own UI thread (WPF), completions via PowerShell's `CommandCompletion`.
- Windows Terminal theme import, or dark/light mode with a sun/moon toggle in the popup.
- Settings window, provider extension point, optional CMD provider.
- One-line install from GitHub: `irm .../Install.ps1 | iex` (options `-Profile`, `-Ref`, `-Uninstall`).
- Noncommercial license with attribution; commercial license on request.
- File and folder icons in the popup: Nerd Font glyphs by file type when the Windows Terminal profile font is a Nerd Font
  (oh-my-posh fonts), or forced with `icons: "nerd"`; plain letters (D / F) otherwise. `icons` setting (`auto` | `nerd` | `letters`).
- The popup follows the Windows Terminal window when it is moved (`onWindowMove: "follow"`, or `"hide"`), and hides when the
  window is resized or minimized.
- `WTS-Status` shows `Icons` and `TerminalFont`.
- About button (info icon) in the popup and `WTS-About`: version, author and licensing.
- `WTS-Tog` (alias of the new `WTS-Switch`) toggles WTS enabled/disabled in the current tab.
