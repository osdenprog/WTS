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
- Third installer: NSIS (`installer/NSIS/WTS.nsi`, `WTS-Setup-NSIS-1.0.1.exe`); the release workflow builds all three.
- `Install-WTS.ps1` run from a file with no option shows the help (use `--install` to install); through `irm | iex` it installs (or updates).
- `Install.ps1` is now `Install-WTS.ps1`, a real command line tool with options `--update` (checks the version first; also automatic with
  `irm ... | iex` when WTS is already installed), `--install`, `--uninstall` (`--purge`), `--profile`, `--ref`, `--force`, `--quiet`,
  `--no-progress`, `-V`/`--version`, `-h`/`--help`, log lines, a progress bar and a log file.
- New command `WTS` (alias of `Invoke-WTS`) runs the same tool from any terminal once WTS is installed: `WTS --update`, `WTS --version`.

## 1.0.0
First public release.
- Autosuggest popup for PowerShell in Windows Terminal (while typing and on Ctrl+Space), details panel.
- Own UI thread (WPF), completions via PowerShell's `CommandCompletion`.
- Windows Terminal theme import, or dark/light mode with a sun/moon toggle in the popup.
- Settings window, provider extension point, optional CMD provider.
- One-line install from GitHub: `irm .../Install.ps1 | iex` (options `-Profile`, `-Ref`, `-Uninstall`).
- Inno Setup installer (per-user, Apps & Features entry) adding the "PowerShell + WTS" Windows Terminal profile.
- Noncommercial license with attribution; commercial license on request.
- File and folder icons in the popup: Nerd Font glyphs by file type when the Windows Terminal profile font is a Nerd Font
  (oh-my-posh fonts), or forced with `icons: "nerd"`; plain letters (D / F) otherwise. `icons` setting (`auto` | `nerd` | `letters`).
- The popup follows the Windows Terminal window when it is moved (`onWindowMove: "follow"`, or `"hide"`), and hides when the
  window is resized or minimized.
- `Get-WTSStatus` shows `Icons` and `TerminalFont`.
- About button (info icon) in the popup and `Show-WTSAbout`: version, author and licensing.
- `Tog-WTS` (alias of the new `Switch-WTS`) toggles WTS enabled/disabled in the current tab.
- Second installer: a self-contained .NET 8 installer (`installer/Dotnet`) next to the Inno Setup one;
  installer sources are in `installer/Inno` and `installer/Dotnet`; the release workflow builds both.
