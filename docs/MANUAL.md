# WTS manual

## Install / load
- **Installer:** run `WTS-Setup-1.0.1.exe` (from the GitHub Releases page). Keep "Add the Windows Terminal profile" ticked (recommended).
- **From GitHub, one line:** `irm https://raw.githubusercontent.com/osdenprog/WTS/main/Install-WTS.ps1 | iex`
  (installs, or updates if WTS is already installed; this is the default only through `irm | iex`). With options: `$env:WTS_ARGS = '--profile'` before the line, or
  `& ([scriptblock]::Create((irm <same URL>))) --update`.
- **Manual:** `.\Install-WTS.ps1 --install` (copies the module; run from a file with no option it only shows the help) or load directly:
  `Import-Module <path>\src\WTS\WTS.psd1 -Force -DisableNameChecking; WTS-Enable`
- **Command line:** `Install-WTS.ps1` and, once installed, the alias `WTS`:
  `--update` (compares every installed file with GitHub, GitHub wins: reinstalls from scratch when anything differs, deletes files from older versions, lists updated/new/deleted files),
  `--install`, `--uninstall` (`--purge` also deletes settings),
  `--profile` (enable in every tab), `--ref <branch|tag>`, `--force`, `--quiet`, `--no-progress`, `-V`/`--version`, `-h`/`--help`.
  It shows a progress bar and log lines and writes `%TEMP%\WTS-install.log`.
- **Update details:** `WTS --update` (or the one-line `irm | iex` when WTS is installed) downloads GitHub's current files and compares all of them, not only the version number,
  so changes published under the same version are installed too. If nothing differs it does nothing. Otherwise the old module folder is deleted and WTS is installed from scratch,
  then verified. The end of the run lists `[UPD]` updated, `[NEW]` added and `[DEL]` deleted files (the full list is in `%TEMP%\WTS-install.log`).
  It also deletes leftovers of old versions (old module names `WTautoS`/`WTAutosuggest`, an old `Install.ps1`) and rewrites an existing WTS block in your PowerShell profile
  to `Import-Module WTS -DisableNameChecking` + the current command names. Your settings in `%APPDATA%\WTS` are never touched.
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
`icons: "letters"` always uses letters. Change it in the gear window or in `settings.json`. `WTS-Status` shows the detected `TerminalFont`.

## Moving the terminal window
While the popup is open and you drag the Windows Terminal window, the popup moves with it. If the window is resized or
minimized the popup hides until the next keystroke. Set `onWindowMove` to `hide` to hide it on any move instead.

## Buttons in the popup
- **Eye button:** pauses / resumes suggestions while typing, like the VS Code terminal suggest toggle. Open eye = on; barred (crossed) eye = paused: nothing pops up while you type, but **Ctrl+Space** still opens the popup, and clicking the eye again turns it on. (`WTS-Tog` / `WTS-Disable` switch WTS off completely.) `WTS-Status` shows `Paused`.
- **Help (circled ?):** opens this manual on GitHub (https://github.com/osdenprog/WTS/blob/main/docs/MANUAL.md) in your browser.
- **Info (circled i):** opens About WTS: version, author, license terms, and buttons for GitHub, commercial-license email and the LICENSE file (the popup hides while it is open). Also `WTS-About`.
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
All commands start with `WTS-`.

| Command | Description |
|---|---|
| `WTS-Enable` | turn WTS on in the current tab |
| `WTS-Disable` | turn WTS off in the current tab |
| `WTS-Switch` (alias `WTS-Tog`) | toggle: run once to disable, again to enable |
| `WTS-Status` | show the state (enabled, paused, theme, icons, providers, key, settings file) |
| `WTS-Invoke` (alias `WTS`) | command line: `--update`, `--install`, `--uninstall`, `--purge`, `--profile`, `--ref`, `--force`, `--quiet`, `--no-progress`, `-V/--version`, `-h/--help` |
| `WTS-About` | open the About window (same as the info button) |
| `WTS-Settings` | open the Settings window (same as the gear button) |
| `WTS-PopupTest [-Seconds 5]` | show a sample popup |
| `WTS-CompletionTest [-Line 'Get-Chi']` | print the suggestions for a line, with the provider of each |
| `WTS-GetProvider [-Name n]` | list the enabled providers (or one by name) |
| `WTS-SetProviderEnabled -Name n [-Enable] [-Disable]` | turn a provider on or off (this session) |
| `WTS-RegisterProvider -Name n -GetCompletions {...} [-Enable]` | add your own provider |
| `WTS-UnregisterProvider -Name n` | remove a provider |
| `WTS-GetTerminalTheme` | read the active Windows Terminal color scheme, font and settings path |
| `WTS-ImportSettings` / `WTS-SaveSettings` | reload / save `%APPDATA%\WTS\settings.json` |

`WTS` is not an approved PowerShell verb, so `Import-Module WTS` prints an "unapproved verbs" warning; use `Import-Module WTS -DisableNameChecking`
(the installer, the profile block and the Windows Terminal profile do). Typing a command and letting PowerShell auto-load the module shows no warning.

## Help in the popup (WTS provider)
The provider `WTSProvider` (file `providers/WTSprovider.ps1`, on by default) explains WTS itself while you work in a WTS terminal:
- Type `WTS` or `WTS-` (or a part of a name, for example `Status` or `Provider`): the popup lists the matching WTS commands. Point at one (Up/Down or click) and the
  description panel shows what it does, its usage, parameters, aliases and examples. Enter/Tab inserts the command name.
- Type `WTS ` (or `WTS-Invoke `) and a space: the popup lists the options `--update`, `--install`, `--uninstall`, `--purge`, `--profile`, `--ref`, `--force`, `--quiet`, `--no-progress`, `--version`, `--help`, each with a description.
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

## Uninstall (script install)
Run `WTS --uninstall` (add `--purge` to delete the settings too), or `Install-WTS.ps1 --uninstall`. Or by hand:
Delete `Documents\PowerShell\Modules\WTS` and the `# >>> WTS >>>` block in `Documents\PowerShell\profile.ps1`.
