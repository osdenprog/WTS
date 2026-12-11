# Code signing the WTS installer (optional)

Windows SmartScreen warns about unsigned downloads ("Windows protected your PC"). Signing `WTS-Setup-<version>.exe`
with a code-signing certificate removes the "unknown publisher" part of that warning (a brand-new certificate may still
need some downloads before SmartScreen fully trusts it; an EV certificate is trusted at once). Signing is **optional**:
without a certificate everything works as before and the installer is simply unsigned.

The release workflow (`.github/workflows/release.yml`) signs the installer automatically **when two repository secrets exist**.
If they do not exist the signing step is skipped.

## What you need
- A code-signing certificate from a certificate authority (OV or EV), exported as a `.pfx` file with a password.
  (The certificate must be issued to you or your organization; WTS cannot create a trusted one.)

## Set it up (once)
1. Convert the certificate to base64 (PowerShell):
   ```powershell
   [Convert]::ToBase64String([IO.File]::ReadAllBytes('C:\path\wts-signing.pfx')) | Set-Clipboard
   ```
2. On GitHub: **Settings > Secrets and variables > Actions > New repository secret**:
   - `WTS_SIGN_PFX_BASE64` - the base64 text from step 1
   - `WTS_SIGN_PFX_PASSWORD` - the password of the `.pfx`
3. Push a version tag (`git tag v1.0.2 && git push origin v1.0.2`). The workflow builds the installer, signs it with
   `signtool` (SHA-256, timestamp from `timestamp.digicert.com`), verifies the signature and attaches it to the Release.

## Sign by hand
```bat
signtool sign /f wts-signing.pfx /p PASSWORD /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /d "WTS" installer\NSIS\dist\WTS-Setup-1.0.2.exe
signtool verify /pa installer\NSIS\dist\WTS-Setup-1.0.2.exe
```

## Notes
- The PowerShell files are not signed: `Install-WTS.ps1` and the module are downloaded as plain text from GitHub and
  compared file by file (`WTS --update`); signing them would change their content. If your company enforces the
  `AllSigned` execution policy, sign the module files with your own certificate (`Set-AuthenticodeSignature`) after installing.
- Never commit the `.pfx` file or its password to the repository; only use the GitHub secrets.
- Do not use a certificate that is not yours. Signing makes the installer claim a publisher identity.
