# Changelog

## 1.0.1 - 2026-12-05 (current development)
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
