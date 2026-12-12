# WTS : Windows Terminal Smart - manual

Smart Autocomplete / Autocomplete for Terminal (WT), PowerShell, DOS, Git, etc.

## Install / load
- **Installer:** run `WTS-Setup-1.0.3.exe` (from the GitHub Releases page). Keep "Add the Windows Terminal profile" ticked (recommended).
- **From GitHub, one line:** `irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install-WTS.ps1 | iex`
  (installs, or updates if WTS is already installed; this is the default only through `irm | iex`). With options: `$env:WTS_ARGS = '--profile'` before the line, or
  `& ([scriptblock]::Create((irm <same URL>))) --update`.
- **Manual:** `.\Install-WTS.ps1 --install` (copies the module; run from a file with no option it only shows the help) or load directly:
  `Import-Module <path>\src\WTS\WTS.psd1 -Force -DisableNameChecking; WTS-Enable`
- **Command line:** `Install-WTS.ps1` and, once installed, the alias `WTS`:
  `--update` (compares every installed file with GitHub, GitHub wins: reinstalls from scratch when anything differs, deletes files from older versions, lists updated/new/deleted files),
  `--check` (dry run of an update: lists UPD/NEW/DEL and changes nothing; alias `--dry-run`),
  `--install`, `--uninstall` (`--purge` also deletes settings),
  `--env` (check the optional extras and offer to install them), `--no-env`, `-y`/`--yes`,
  `--profile` (enable in every tab), `--ref <branch|tag>`, `--force`, `--quiet`, `--no-progress`, `-V`/`--version`, `-h`/`--help`.
  It shows a progress bar and log lines and writes `%TEMP%\WTS-install.log`.
- **Update details:** `WTS --update` (or the one-line `irm | iex` when WTS is installed) downloads GitHub's current files and compares all of them, not only the version number,
  so changes published under the same version are installed too. If nothing differs it does nothing. Otherwise the old module folder is deleted and WTS is installed from scratch,
  then verified. The end of the run lists `[UPD]` updated, `[NEW]` added and `[DEL]` deleted files (the full list is in `%TEMP%\WTS-install.log`).
  It also deletes leftovers of old versions (old module names `WTautoS`/`WTAutosuggest`, an old `Install.ps1`) and rewrites an existing WTS block in your PowerShell profile
  to `Import-Module WTS -DisableNameChecking` + the current command names. Your settings in `%APPDATA%\WTS` are never touched.
- **Optional extras (Y/N):** after an install/update, and on its own with `WTS --env`, the installer checks
  (1) **PSReadLine** (2.2.6 or newer recommended; installed from the PowerShell Gallery for your user),
  (2) a **Nerd Font** (the popup shows icons; CaskaydiaCove Nerd Font is downloaded from the nerd-fonts releases and installed for your user, with a Windows Terminal fragment `wts-font.json` that selects it for the PowerShell profiles; other profiles: set the font face yourself),
  (3) **Windows Terminal** and its settings (the popup follows its color scheme via `useTerminalTheme`; installed with winget if missing),
  (4) **PowerShell 7** (optional; winget).
  For each missing or old item it asks `[y/N]` (Enter = No). On **N** nothing is installed and WTS keeps working with the minimum requirements (letters instead of icons, the dark/light toggle instead of the terminal theme).
  A declined item is remembered in `%APPDATA%\WTS\installer.json` and not asked again by an update; `WTS --env` asks again. Nothing is asked when the output is redirected or with `--quiet`; `--yes` answers Y to everything. `WTS --check` only reports the state.
- After copying new files, **open a new terminal tab** (restart Windows Terminal if the old version stays loaded).
- "Not digitally signed" error: run `Get-ChildItem <folder> -Recurse -File | Unblock-File`, or
  `Set-ExecutionPolicy -Scope Process Bypass`.

## Using it
- Type a command: the popup appears under the cursor.
- **Ctrl+Space** opens it manually (also with an empty or short word).
- **Up/Down** move, **Tab** or a **double-click** inserts the highlighted item, **Enter** runs the line **as typed** (the popup only closes), **Esc** closes. Setting `enterCompletes: true` (Settings window) makes Enter insert the highlighted item first, as before 1.0.3.
- Left/Right/Ctrl+C/Space close the popup.
- Without the popup, Up/Down browse history as usual.

## Icons
Files and folders show `F` / `D` letters by default. If the font of your Windows Terminal profile is a Nerd Font
(for example the fonts oh-my-posh recommends: "CaskaydiaCove Nerd Font", "MesloLGS NF"), `icons: "auto"` switches to Nerd Font glyphs
chosen by file type. `icons: "nerd"` forces glyphs (uses an installed Nerd Font if the profile font is not one);
`icons: "letters"` always uses letters. Change it in the gear window or in `settings.json`. `WTS-Status` shows the detected `TerminalFont`.

## Speed and the Fuzzy / History switches (1.0.2)
- **Keys:** just type = automatic providers (PowerShell completion, WTS help, tools such as git/npm/docker, snippets). `Ctrl+F` **switches fuzzy matching on/off**, `Ctrl+H` **switches history on/off** (the **F** and **H** buttons at the left of the popup footer show the state: accent colored = on, dim and barred = off; click them to switch too), `Ctrl+Space` = every provider once. The switch applies to the current tab; the start state comes from the `providers` setting (`auto` = on at start, `manual` = off at start, `off` = never; Settings window: On / Switch / Never). Change the keys with `keyBindings.fuzzy` / `keyBindings.history` (`""` = no key). Ctrl+H is `BackwardDeleteChar` in plain PSReadLine; WTS restores the original when you run `WTS-Disable`.
- **Modes:** each provider is `auto` (asked on every key press), `manual` (asked on request) or `off`: Settings window, `providers` in settings.json, or `WTS-SetProviderEnabled -Name X -Mode manual` (this session). Version 1.0.3 files that had fuzzy/history `true` are treated as `manual`; write `"auto"` to keep them automatic.
- **Background worker:** the first seconds after `WTS-Enable` the tool help (git, npm ...) and the fuzzy list are still being prepared in the background; they appear by themselves. `WTS-Refresh` re-reads aliases, command names, history and git refs (for example after installing a module). Parameter help and alias syntax text of a command show up from the second key press on that command.
- **Slow computer?** Keep the F / H switches off when you do not need them, keep `skipWhileTyping` and `cache` on, and check `WTS-Perf`: stage `key` should be a few ms to about 30 ms; a provider that is slow is switched to on-request automatically (`performance.slowProviderMs`, 0 = never). `"performance": { "backgroundWorker": false }` runs the same jobs synchronously (compatibility mode; slower).
- **Not seeing the popup while typing very fast** is intended: with keys waiting, the update is skipped and the last key of the burst shows it.
- **Pasting (1.0.3):** while text is pasted (Ctrl+V, right click, Shift+Insert) the popup stays hidden and is not asked for every pasted character; it comes back with the first key you type after the paste. A paste is recognised by keys already waiting in the input queue or by keys arriving faster than anyone can type (`performance.pasteGapMs`, 12 ms) and ends when no character came for `performance.pasteHoldMs` (40 ms). Off: Settings window ("Pause the popup while pasting") or `"pastePause": false`. `WTS-Perf` counts the characters as `Pasted`.

## Smarter suggestions (1.0.2)
- **Learning** (`learning`, default on): every inserted suggestion is counted per command (`git|checkout`) and per folder in `%APPDATA%\WTS\usage.json`. Items you pick often rank higher (a boost that grows slowly and is capped, so exact prefix matches still win). `WTS-ClearUsage` deletes the counts; `"learning": false` stops it.
- **Fuzzy matching** (provider `FuzzyProvider`, **switch: `Ctrl+F` or the F button**): finds commands when you type only some of their letters, in order. at the start of a command the letters may be spread over the name: `gcm` finds `Get-Command`, `gci` finds `Get-ChildItem`. Fuzzy results always rank below real prefix matches. On by default at start: Settings or `WTS-SetProviderEnabled -Name FuzzyProvider -Mode auto`.
- **Highlighting** (`highlightMatch`, default on): the letters you typed are drawn bold in the accent color in the list.
- **Parameter help:** after a command and `-`, the description panel of a parameter shows its type, whether it is mandatory, its position, pipeline input, allowed values and aliases.
- **Aliases:** an alias is listed as `ls  ->  Get-ChildItem`; the panel says what it stands for, describes the real command, lists the other aliases of it and its syntax. `WTS-Alias [-Name g*]` lists the aliases of the session.
- **History** (provider `HistoryProvider`, **switch: `Ctrl+H` or the H button**): earlier command lines that start with what you typed (from the PSReadLine history file), then lines that contain it; on an empty prompt `Ctrl+H` lists the latest lines. Picking one replaces the whole line. On by default at start: `WTS-SetProviderEnabled -Name HistoryProvider -Mode auto`. The press that switches it on also shows lines that merely contain the text.
- **Snippets** (provider `SnippetProvider`, on): in `settings.json`, `"snippets": { "gs": "git status -sb", "dps": { "text": "docker ps -a", "description": "All containers" } }`. Type the name at the start of a command; picking it replaces the name with the text.
- **Per-profile and per-folder settings** (`overrides`): a list of entries `{ "profile": "name or guid pattern", "folder": "C:\\work\\*", "settings": { ... } }`. An entry with only `profile` is applied when the Windows Terminal profile matches (`-like` pattern against the profile name or GUID); an entry with `folder` is applied while the current folder matches. Folder overrides change shell-side keys only (`enabled`, `autoTrigger`, `minInputChars`, `maxItems`, `learning`, `providers` ...), not the look of the popup. Example: `{ "folder": "C:\\Windows\\*", "settings": { "autoTrigger": false } }`.
- **Export / import:** the Settings window has **Export...** and **Import...**; or `WTS-ExportSettings [-Path file.json] [-IncludeUsage]` and `WTS-RestoreSettings -Path file.json` (the current file is kept as `settings.json.bak`).

## Tool providers: git, npm, docker, ... (1.0.2)
Provider `ToolProvider` (on) knows commands, sub-commands and options with descriptions. Type the tool name, a space, and the next word (Ctrl+Space shows the list at once); inside the list point at an item to read what it does in the description panel (with its usage line).
- **git** - every command (and multi-word ones such as `remote add`, `stash pop`, `worktree list`) with its options; branches, tags and remotes of the current repository (`git checkout`, `merge`, `rebase`, `push origin`, ...), read from git itself (cached for a few seconds, only inside a git folder).
- **npm** - commands and options; `npm run ` lists the scripts of the nearest `package.json` with their command.
- **docker**, **kubectl** (alias `k`), **dotnet**, **winget**, **gh**, **pip** - commands, sub-commands and options.
- **CMD built-ins** (`dir`, `copy`, `del`, `xcopy`, `set`, `start`, ... and their `/switches`): suggested after `cmd /c ` or `cmd /k `, or everywhere when `CmdCommandProvider` is turned on (`WTS-SetProviderEnabled -Name CmdCommandProvider -Enable`); its tooltips now carry descriptions.
- **Windows tools** - `ipconfig`, `ping`, `netstat`, `tasklist`, `taskkill`, `robocopy`, `sfc`, `dism`, `chkdsk`, `schtasks`, `shutdown`, `net`, `sc`, `reg`, `netsh`, `powercfg`, `ssh`, `curl`, `tar`, `wsl`, ... with their switches.
- **Add your own:** the knowledge is plain text in `providers\tools\*.txt` (format in `providers\tools\README.txt`: `tool NAME | description`, `cmd NAME | description | usage`, `opt -x, --long | description`). `providers\tools\powershell.txt` holds the one-line descriptions of PowerShell cmdlets used for the alias help. Open a new terminal tab after editing.
- Turn it off in Settings or with `WTS-SetProviderEnabled -Name ToolProvider -Disable`.

## Moving the terminal window
While the popup is open and you drag the Windows Terminal window, the popup moves with it. If the window is resized or
minimized the popup hides until the next keystroke. Set `onWindowMove` to `hide` to hide it on any move instead.

## Buttons in the popup
- **Eye button:** pauses / resumes suggestions while typing, like the VS Code terminal suggest toggle. Open eye = on; barred (crossed) eye = paused: nothing pops up while you type, but **Ctrl+Space** still opens the popup, and clicking the eye again turns it on. (`WTS-Tog` / `WTS-Disable` switch WTS off completely.) `WTS-Status` shows `Paused`.
- **F and H buttons** (left group of the footer, apart from the icons on the right): **F** = fuzzy matching, **H** = history. Accent-colored letter = on (asked on every key); dim barred letter = off. Click a letter or press `Ctrl+F` / `Ctrl+H` to switch it for the current tab (a click is applied at your next key press or Up/Down). When there is nothing to list, Ctrl+F / Ctrl+H show a one-line note `Fuzzy match: ON/OFF` so the press is not silent.
- **Help (circled ?):** opens this manual on GitHub (https://github.com/osdenprog/WTS/blob/main/docs/MANUAL.md) in your browser.
- **Info (circled i):** opens About WTS: version, author, license terms, and buttons for GitHub, commercial-license email and the LICENSE file (the popup hides while it is open). Also `WTS-About`.
- **Click:** click an item in the list to select it (the description updates); double-click inserts it (sends Tab to the terminal). Tab inserts the clicked item too; Enter runs the line as typed.
- **Resize (optional):** enable "Allow resizing the popup with the mouse" in Settings (`resizable`), then drag any edge or corner. The size is remembered in `popupSize`; double-click an edge to return to automatic size. A splitter between the list and the description lets you make either side wider (`detailSplit`, double-click it to reset).
- **Scrolling:** the mouse wheel over the list scrolls it (the selection stays with the keyboard); over the description panel it scrolls the full text.
- **Copying descriptions:** drag the mouse over the description text to select it (double-click selects a word, triple-click everything) and right-click to copy it (with nothing selected, right-click copies the whole description; the footer shows "Copied to clipboard"). Ctrl+C is not used because the keyboard stays in the terminal.
- **Zoom:** hold **Ctrl** and scroll the mouse wheel over the popup. The font size of the whole popup (list, details, footer, width) changes and is saved to `fontSize`. Turn off with `zoomOnWheel: false` or the Settings checkbox.
- **Gear:** opens Settings (the popup hides while it is open).
- **Sun/moon:** switches dark/light. Visible only when "Use Windows Terminal theme" is off.

## Settings
`%APPDATA%\WTS\settings.json` (edited by the Settings window). Main keys:
`enabled`, `autoTrigger`, `enterCompletes` (default false: Enter runs the line as typed, Tab / double-click completes), `useTerminalTheme`, `popupTheme` (`dark`/`light`), `minInputChars`, `maxItems`,
`learning`, `highlightMatch`, `providers` (map name -> `"auto"` / `"manual"` / `"off"`, or true/false: `PowerShellCommandProvider`, `WTSProvider`, `ToolProvider`, `FuzzyProvider`, `HistoryProvider`, `SnippetProvider`, `CmdCommandProvider`), `performance` (`backgroundWorker`, `skipWhileTyping`, `cache`, `slowProviderMs`), `snippets`, `overrides`,
`showDetailsPanel`, `zoomOnWheel`, `resizable`, `popupSize`, `detailSplit`, `icons` (`auto`/`nerd`/`letters`), `onWindowMove` (`follow`/`hide`), `fontFamily`, `fontSize`, `keyBindings.open` / `.fuzzy` / `.history`, `position.width/maxHeight/chromeTop/padding/offsetX/offsetY`,
and optional `colors` overrides. If the popup sits too high or low, adjust `position.chromeTop` and `position.padding`.

## Commands
All commands start with `WTS-`.

| Command | Description |
|---|---|
| `WTS-Enable` | turn WTS on in the current tab |
| `WTS-Disable` | turn WTS off in the current tab |
| `WTS-Switch` (alias `WTS-Tog`) | toggle: run once to disable, again to enable |
| `WTS-Status` | show the state (enabled, paused, theme, icons, providers, key, settings file) |
| `WTS-Invoke` (alias `WTS`) | command line: `--update`, `--check`, `--install`, `--uninstall`, `--purge`, `--profile`, `--env`, `--no-env`, `--yes`, `--ref`, `--force`, `--quiet`, `--no-progress`, `-V/--version`, `-h/--help` |
| `WTS-About` | open the About window (same as the info button) |
| `WTS-Settings` | open the Settings window (same as the gear button) |
| `WTS-PopupTest [-Seconds 5]` | show a sample popup |
| `WTS-CompletionTest [-Line 'Get-Chi'] [-All]` | print the suggestions for a line, with the provider of each (`-All` includes the on-request providers) |
| `WTS-GetProvider [-Name n]` | list the enabled providers with their mode (or one by name) |
| `WTS-SetProviderEnabled -Name n [-Mode auto\|manual\|off] [-Enable] [-Disable]` | set the mode of a provider (this session) |
| `WTS-RegisterProvider -Name n -GetCompletions {...} [-Enable] [-Mode m] [-Context {...}] [-Exclusive]` | add your own provider |
| `WTS-Perf [-Reset]` | where the time of a suggestion goes (per provider and stage), skipped keys, cache hits |
| `WTS-Refresh` | re-read aliases, command names, history and git refs in the background |
| `WTS-UnregisterProvider -Name n` | remove a provider |
| `WTS-GetTerminalTheme` | read the active Windows Terminal color scheme, font and settings path |
| `WTS-ImportSettings` / `WTS-SaveSettings` | reload / save `%APPDATA%\WTS\settings.json` |
| `WTS-ExportSettings [-Path f] [-IncludeUsage]` | export settings (and learned usage) to a file |
| `WTS-RestoreSettings -Path f` | restore settings from such a file (the old ones are kept as `.bak`) |
| `WTS-ClearUsage` | forget what WTS learned from your choices |
| `WTS-Alias [-Name pattern]` | list the aliases of this session with the real command and its description |

`WTS` is not an approved PowerShell verb, so `Import-Module WTS` prints an "unapproved verbs" warning; use `Import-Module WTS -DisableNameChecking`
(the installer, the profile block and the Windows Terminal profile do). Typing a command and letting PowerShell auto-load the module shows no warning.

## Help in the popup (WTS provider)
The provider `WTSProvider` (file `providers/WTSprovider.ps1`, on by default) explains WTS itself while you work in a WTS terminal:
- Type `WTS` or `WTS-` (or a part of a name, for example `Status` or `Provider`): the popup lists the matching WTS commands. Point at one (Up/Down or click) and the
  description panel shows what it does, its usage, parameters, aliases and examples. Enter/Tab inserts the command name.
- Type `WTS ` (or `WTS-Invoke `) and a space: the popup lists the options `--check`, `--update`, `--install`, `--uninstall`, `--purge`, `--profile`, `--env`, `--no-env`, `--yes`, `--ref`, `--force`, `--quiet`, `--no-progress`, `--version`, `--help`, each with a description.
- Turn it off with `WTS-SetProviderEnabled -Name WTSProvider -Disable`. To document another WTS command, add a line to `Get-WTSHelpCatalog` in that file.

## Activate / deactivate in Windows Terminal
- **Activate:** open the profile **PowerShell + WTS** (or set it as default: Settings > Startup > Default profile).
- **Deactivate:** Settings > Profiles > PowerShell + WTS > *Hide profile from dropdown*; or use another profile; or `WTS-Disable` (or `WTS-Tog` to toggle).
- **Remove:** Windows Settings > Apps > WTS > Uninstall (or Control Panel > Programs and Features).

## Troubleshooting
1. `WTS-Status`: `UiRunning` must be `True`; `UseTerminalTheme`/`PopupTheme` show the theme state.
2. Run `Diagnostic.ps1` in a Windows Terminal PowerShell tab.
3. `$env:WTS_DEBUG=1`, reproduce, read `%TEMP%\WTS.log`.
4. Nothing appears: you are probably running an old copy. Close the tab, open a new one, import again.

## Checks and code signing (for contributors)
`pwsh -File scripts/Test-WTS.ps1 [-Analyzer]` runs the static checks (syntax, ASCII-only scripts, no generic List inside the array operator (fails on PowerShell 7.7), JSON, manifest exports, help catalog and installer options, tool catalogs, version everywhere, PSScriptAnalyzer errors). GitHub runs it in the workflow `ci` on every push and in `release` before the installer is built. The release workflow can sign the installer when the secrets `WTS_SIGN_PFX_BASE64` / `WTS_SIGN_PFX_PASSWORD` exist: see [SIGNING.md](SIGNING.md).

## Uninstall (script install)
Run `WTS --uninstall` (add `--purge` to delete the settings too), or `Install-WTS.ps1 --uninstall`. Or by hand:
Delete `Documents\PowerShell\Modules\WTS` and the `# >>> WTS >>>` block in `Documents\PowerShell\profile.ps1`.
