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
| `ui/OverlayWindow.ps1` | Shell-side host: starts/stops the UI runspace, maps the console cursor to screen coordinates, sends Show/Hide/Select |
| `ui/UiThread.ps1` | UI runspace: builds the popup, non-activating window styles, theme switching, gear and sun/moon buttons |
| `core/Engine.ps1` (also) | `Switch-WTS` / alias `Tog-WTS` toggle `Enable-WTS` / `Disable-WTS` |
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
(read from the Windows Terminal `settings.json` by `Get-WTSTerminalTheme`) is a Nerd Font or `icons` is `nerd`, otherwise a letter.
A 60 ms dispatcher timer compares the terminal window rectangle with the one captured when the popup was shown: a pure move shifts
the popup by the same offset with `SetWindowPos`; a size change or minimize hides it; losing foreground hides it.

## Settings and theme
`settings.json` (user file overrides the one in the module) is re-read when it changes. With `useTerminalTheme` the
colors come from the active WT scheme; otherwise from the `popupTheme` palette (`dark`/`light`). Only colors
that differ from the palette are written back to disk.

## Windows Terminal integration
No plugin API exists. The installer writes a profile fragment to
`%LOCALAPPDATA%\Microsoft\Windows Terminal\Fragments\WTS\wts.json` defining "PowerShell + WTS"
(`pwsh -NoExit -Command "Import-Module ...; Enable-WTS"`). Optionally it adds a marked block to the PowerShell 7
profile to enable WTS in every WT tab. It registers an Apps & features entry for uninstall.

## Extending: add a completion provider
```powershell
Register-WTSProvider -Name 'MyProvider' -Enable -GetCompletions {
    param($line, $cursor)          # do not name parameters $input or $matches
    [pscustomobject]@{ Display='foo'; InsertText='foo'; ReplacementIndex=0; ReplacementLength=$cursor
                       Tooltip='My item'; Kind='Command'; Score=1.0; Provider='MyProvider' }
}
```
Candidates are de-duplicated by `InsertText`, sorted by `Score` then provider order, and capped by `maxItems`.

## Install script
`Install.ps1` works from a local copy or via `irm ... | iex`: when no local module folder is found it downloads
`https://github.com/osdenprog/WTS/archive/<ref>.zip`, copies `WTS` to `Documents\PowerShell\Modules`, optionally adds a marked
profile block (`-Profile`), and can remove both (`-Uninstall`).

## Windows installers
Two installers exist; both are per-user, install to `%LOCALAPPDATA%\Programs\WTS`, show the license, optionally write the
Windows Terminal profile fragment, and register an uninstall entry. Install only one.

- `installer/Inno/WTS.iss`: Inno Setup 6 script. The fragment is written in `[Code]`; Inno creates the Apps & Features entry and
  an uninstall step offers to delete `%APPDATA%\WTS`.
- `installer/Dotnet/`: C# WinForms project (`WTS.Setup.csproj`, `Program.cs`, `app.manifest`). `build-payload.ps1` zips the module,
  license and docs into `payload/payload.zip`, which is embedded in the exe. `Installer.Install` extracts it (with a zip-slip guard),
  copies the exe as `WTS-Setup.exe` (the uninstaller), writes the fragment as JSON and creates
  `HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\WTS`. `/uninstall` copies itself to `%TEMP%` and runs `/uninstall-run`
  there (an exe cannot delete itself), which removes the folder, fragment and registry keys. Published self-contained, single file.

`.github/workflows/release.yml` builds both on GitHub Actions for tags `v*`.
