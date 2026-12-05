# WTS manual

## Install / load
- **Installer:** run `WTS-Setup-1.0.1.exe` (from the GitHub Releases page). Keep "Add the Windows Terminal profile" ticked (recommended).
- **From GitHub, one line:** `irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install-WTS.ps1 | iex`
  (installs, or updates if WTS is already installed; this is the default only through `irm | iex`). With options: `$env:WTS_ARGS = '--profile'` before the line, or
  `& ([scriptblock]::Create((irm <same URL>))) --update`.
- **Manual:** `.\Install-WTS.ps1 --install` (copies the module; run from a file with no option it only shows the help) or load directly:
  `Import-Module <path>\src\WTS\WTS.psd1 -Force; Enable-WTS`
- **Command line:** `Install-WTS.ps1` and, once installed, the alias `WTS`:
  `--update` (checks the version, updates if newer), `--install`, `--uninstall` (`--purge` also deletes settings),
  `--profile` (enable in every tab), `--ref <branch|tag>`, `--force`, `--quiet`, `--no-progress`, `-V`/`--version`, `-h`/`--help`.
  It shows a progress bar and log lines and writes `%TEMP%\WTS-install.log`.
- After copying new files, **open a new terminal tab** (restart Windows Terminal if the old version stays loaded).
- "Not digitally signed" error: run `Get-ChildItem <folder> -Recurse -File | Unblock-File`, or
  `Set-ExecutionPolicy -Scope Process Bypass`.

## Using it
- Type a command: the popup appears under the cursor.
- **Ctrl+Space** opens it manually (also with an empty or short word).
- **Up/Down** move, **Enter** or **Tab** insert, **Esc** closes. Enter runs the line when the highlighted item is already what you typed.
- Left/Right/Ctrl+C/Space close the popup.
- Without the popup, Up/Down browse history as usual.

## Icons
Files and folders show `F` / `D` letters by default. If the font of your Windows Terminal profile is a Nerd Font
(for example the fonts oh-my-posh recommends: "CaskaydiaCove Nerd Font", "MesloLGS NF"), `icons: "auto"` switches to Nerd Font glyphs
chosen by file type. `icons: "nerd"` forces glyphs (uses an installed Nerd Font if the profile font is not one);
`icons: "letters"` always uses letters. Change it in the gear window or in `settings.json`. `Get-WTSStatus` shows the detected `TerminalFont`.

## Moving the terminal window
While the popup is open and you drag the Windows Terminal window, the popup moves with it. If the window is resized or
minimized the popup hides until the next keystroke. Set `onWindowMove` to `hide` to hide it on any move instead.

## Buttons in the popup
- **Eye button:** pauses / resumes suggestions while typing, like the VS Code terminal suggest toggle. Open eye = on; barred (crossed) eye = paused: nothing pops up while you type, but **Ctrl+Space** still opens the popup, and clicking the eye again turns it on. (`Tog-WTS` / `Disable-WTS` switch WTS off completely.) `Get-WTSStatus` shows `Paused`.
- **Help (circled ?):** opens this manual on GitHub (https://github.com/osdenprog/WTS/blob/main/docs/MANUAL.md) in your browser.
- **Info (circled i):** opens About WTS: version, author, license terms, and buttons for GitHub, commercial-license email and the LICENSE file (the popup hides while it is open). Also `Show-WTSAbout`.
- **Click:** click an item in the list to select it (the description updates); double-click inserts it (sends Tab to the terminal). Enter/Tab insert the clicked item too.
- **Resize (optional):** enable "Allow resizing the popup with the mouse" in Settings (`resizable`), then drag any edge or corner. The size is remembered in `popupSize`; double-click an edge to return to automatic size. A splitter between the list and the description lets you make either side wider (`detailSplit`, double-click it to reset).
- **Scrolling:** the mouse wheel over the list scrolls it (the selection stays with the keyboard); over the description panel it scrolls the full text.
- **Copying descriptions:** drag the mouse over the description text to select it (double-click selects a word, triple-click everything) and right-click to copy it (with nothing selected, right-click copies the whole description; the footer shows "Copied to clipboard"). Ctrl+C is not used because the keyboard stays in the terminal.
- **Zoom:** hold **Ctrl** and scroll the mouse wheel over the popup. The font size of the whole popup (list, details, footer, width) changes and is saved to `fontSize`. Turn off with `zoomOnWheel: false` or the Settings checkbox.
- **Gear:** opens Settings (the popup hides while it is open).
- **Sun/moon:** switches dark/light. Visible only when "Use Windows Terminal theme" is off.

## Settings
`%APPDATA%\WTS\settings.json` (edited by the Settings window). Main keys:
`enabled`, `autoTrigger`, `useTerminalTheme`, `popupTheme` (`dark`/`light`), `minInputChars`, `maxItems`,
`showDetailsPanel`, `zoomOnWheel`, `resizable`, `popupSize`, `detailSplit`, `icons` (`auto`/`nerd`/`letters`), `onWindowMove` (`follow`/`hide`), `fontFamily`, `fontSize`, `keyBindings.open`, `position.width/maxHeight/chromeTop/padding/offsetX/offsetY`,
and optional `colors` overrides. If the popup sits too high or low, adjust `position.chromeTop` and `position.padding`.

## Commands
`WTS` (alias of `Invoke-WTS`: install/update/uninstall command line), `Enable-WTS`, `Disable-WTS`, `Tog-WTS` (alias of `Switch-WTS`; toggles WTS on/off in the current tab: run it once to disable, again to enable), `Get-WTSStatus`, `Show-WTSAbout`, `Show-WTSSettingsWindow`, `Test-WTSPopup`,
`Test-WTSCompletion -Line 'Get-Chi'`, `Get-WTSProvider`, `Set-WTSProviderEnabled -Name CmdCommandProvider -Enable`,
`Register-WTSProvider`, `Get-WTSTerminalTheme`.

## Activate / deactivate in Windows Terminal
- **Activate:** open the profile **PowerShell + WTS** (or set it as default: Settings > Startup > Default profile).
- **Deactivate:** Settings > Profiles > PowerShell + WTS > *Hide profile from dropdown*; or use another profile; or `Disable-WTS` (or `Tog-WTS` to toggle).
- **Remove:** Windows Settings > Apps > WTS > Uninstall (or Control Panel > Programs and Features).

## Troubleshooting
1. `Get-WTSStatus`: `UiRunning` must be `True`; `UseTerminalTheme`/`PopupTheme` show the theme state.
2. Run `Diagnostic.ps1` in a Windows Terminal PowerShell tab.
3. `$env:WTS_DEBUG=1`, reproduce, read `%TEMP%\WTS.log`.
4. Nothing appears: you are probably running an old copy. Close the tab, open a new one, import again.

## Uninstall (script install)
Run `WTS --uninstall` (add `--purge` to delete the settings too), or `Install-WTS.ps1 --uninstall`. Or by hand:
Delete `Documents\PowerShell\Modules\WTS` and the `# >>> WTS >>>` block in `Documents\PowerShell\profile.ps1`.
