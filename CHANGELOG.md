# Changelog

## 1.0.0 (current development, version unchanged until announced)
First public release.
- Autosuggest popup for PowerShell in Windows Terminal (while typing and on Ctrl+Space), details panel.
- Own UI thread (WPF), completions via PowerShell's `CommandCompletion`.
- Windows Terminal theme import, or dark/light mode with a sun/moon toggle in the popup.
- Settings window, provider extension point, optional CMD provider.
- One-line install from GitHub: `irm .../Install.ps1 | iex` (options `-Profile`, `-Ref`, `-Uninstall`).
- Inno Setup installer (per-user, Apps & Features entry) adding the "PowerShell + WTS" Windows Terminal profile.
- Noncommercial license with attribution; commercial license on request.
- File and folder icons in the popup: Nerd Font glyphs by file type (scripts, code, images, archives, documents, ...) when the
  Windows Terminal profile font is a Nerd Font (oh-my-posh fonts), or forced with `icons: "nerd"`; plain letters (D / F) otherwise.
  New `icons` setting (`auto` | `nerd` | `letters`) and a radio option in the settings window.
- The popup now follows the Windows Terminal window when it is moved (`onWindowMove: "follow"`, or `"hide"`), and hides when the
  window is resized or minimized.
- `Tog-WTS` (alias of the new `Switch-WTS`) toggles WTS enabled/disabled in the current tab.
- Second installer: a self-contained .NET 8 installer (`installer/Dotnet`, `WTS-Setup-NET-1.0.0.exe`) next to the Inno Setup one;
  installer sources are now in `installer/Inno` and `installer/Dotnet`; the release workflow builds both.
- About button (info icon) in the popup and `Show-WTSAbout`: describes version 1.0.0, author and licensing.
- `Get-WTSStatus` shows `Icons` and `TerminalFont`.
