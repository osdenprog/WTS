# WTS architecture

## Why two threads
`PSReadLine` runs the line editor on the shell thread and blocks it between keystrokes. A WPF window
created on that thread has no message loop and never paints. WTS runs the popup in a separate STA
runspace with a WPF `Dispatcher` and talks to it through delegates stored in a synchronized hashtable (`$sync`).
All completion logic stays in the shell runspace, inside key handlers (no timers or background events).

## Files
| File | Role |
|---|---|
| `WTS.psm1` / `.psd1` | Module loader and manifest (dot-sources the files below, exports commands) |
| `core/Settings.ps1` | Defaults, dark/light palettes, load/save of `%APPDATA%\WTS\settings.json` |
| `core/TerminalTheme.ps1` | Reads Windows Terminal `settings.json` (JSONC), finds the profile via `WT_PROFILE_ID`, derives popup colors from its scheme |
| `core/Engine.ps1` | PSReadLine key handlers, candidate collection, insert, Enable/Disable, status |
| `providers/ProviderRegistry.ps1` | Provider registry + the PowerShell provider (`CommandCompletion.CompleteInput`) |
| `providers/CmdProvider.ps1` | Optional CMD command provider (off by default) |
| `providers/WTSprovider.ps1` | `WTSProvider` (on by default): help for the `WTS-` commands and the `WTS` options. Catalog in `Get-WTSHelpCatalog`; the help text goes into `Tooltip`, which the description panel shows. Score 1.5 so it wins the de-duplication against the plain PowerShell item |
| `ui/OverlayWindow.ps1` | Shell-side host: starts/stops the UI runspace, maps the console cursor to screen coordinates, sends Show/Hide/Select |
| `ui/UiThread.ps1` | UI runspace: builds the popup, non-activating window styles, theme switching, footer buttons (eye pause toggle, help, about, gear, sun/moon); the eye state lives in `$sync.Paused` and is read by the shell side (`Test-WTSPaused`) |
| `core/Cli.ps1` | `WTS-Invoke` / alias `WTS`: runs `Install-WTS.ps1` (`WTS --update`, `--version`, ...) |
| `core/Engine.ps1` (also) | `WTS-Switch` / alias `WTS-Tog` toggle `WTS-Enable` / `WTS-Disable` |
| `ui/AboutWindow.ps1` | About window: version (from `WTS.psd1` via `$sync.Version`), author, license summary |
| `ui/SettingsWindow.ps1` | Settings window (runs on the UI thread, themed like the popup) |
| `Diagnostic.ps1` | Self-check script |

## Flow of one keystroke
1. A printable-key handler inserts the character, then calls `Update-WTSPopup`.
2. `Update-WTSPopup` reads `GetBufferState`, asks every enabled provider for candidates, de-duplicates and sorts them.
3. `Get-WTSAnchor` estimates the cursor's screen position (Windows Terminal exposes no cell metrics, so it uses the window client rect, `position.chromeTop`/`padding`, and the console size).
4. `Show-WTSPopup` sends the items and anchor to the UI thread; the UI thread positions the window with `SetWindowPos` (topmost, no activation) and keeps it on-screen.
5. Up/Down/Enter/Tab/Esc handlers act on the popup only while it is open; otherwise they call the normal PSReadLine functions.

## Icons and window tracking
`ui/UiThread.ps1` picks the glyph per item: a Nerd Font codepoint chosen by kind and file extension when the profile font
(read from the Windows Terminal `settings.json` by `WTS-GetTerminalTheme`) is a Nerd Font or `icons` is `nerd`, otherwise a letter.
A 60 ms dispatcher timer compares the terminal window rectangle with the one captured when the popup was shown: a pure move shifts
the popup by the same offset with `SetWindowPos`; a size change or minimize hides it; losing foreground hides it.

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
`Install-WTS.ps1` is a command-line tool (options `--update`, `--install`, `--uninstall`, `--purge`, `--profile`, `--ref`, `--force`,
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
With no option: run from a file (`$PSCommandPath` set) it shows the help, through `irm | iex` it installs or updates. A copy of the script is placed in the module folder; `core/Cli.ps1` exports `WTS-Invoke` with the alias `WTS`, which runs that copy
(the module is auto-loaded when `WTS` is typed). Log file: `%TEMP%\WTS-install.log`.

## Windows installer
One installer exists: NSIS. It is per-user, installs to `%LOCALAPPDATA%\Programs\WTS`, shows the license, optionally writes the
Windows Terminal profile fragment, and registers an uninstall entry.

- `installer/NSIS/WTS.nsi`: NSIS 3 script (Modern UI 2): license, components page (module required, Windows Terminal profile optional), directory page,
  per-user install, Apps & Features entry in `HKCU`, uninstaller that offers to delete `%APPDATA%\WTS`; the profile fragment is written with `FileWrite`
  (backslashes in the module path become `/` so no JSON escaping is needed).
- The NSIS script does a clean install over an older version: it deletes `$INSTDIR\WTS` (only if it holds `WTS.psd1`) and `docs\*.md`, the old `Install.ps1` and leftovers of the removed Inno/.NET installers, then copies the module (`File /r src\WTS`, so new files such as `providers/WTSprovider.ps1` are included automatically) plus `Install-WTS.ps1`.
- `installer/NSIS/build-installer.bat`: builds `installer\NSIS\dist\WTS-Setup-1.0.1.exe`.

`.github/workflows/release.yml` builds it on GitHub Actions for tags `v*`.
