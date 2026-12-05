# Contributing to WTS

Contributions are welcome: bug reports, fixes, new completion providers, docs.

1. Open an issue first for larger changes.
2. Fork, branch, and keep changes focused. Test in a fresh Windows Terminal PowerShell 7 tab
   (`Import-Module .\src\WTS\WTS.psd1 -Force -DisableNameChecking; WTS-Enable`, then `.\src\WTS\Diagnostic.ps1`).
3. Keep the copyright header and attribution lines in every file.
4. By submitting a pull request you agree to `LICENSE` section 6: your contribution is licensed
   under the project license and you grant the Author the right to relicense it, including in
   commercial licenses.

Adding a completion provider: see "Extending" in `docs/ARCHITECTURE.md`.
