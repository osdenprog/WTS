# WTS - Copyright (c) 2026 OSden GK init. Original idea and base code by OSden GK init.
# Noncommercial license with attribution - see LICENSE and NOTICE in the project root.
# Creates payload\payload.zip (module + license + docs) that is embedded into the .NET installer.
$ErrorActionPreference = 'Stop'
$here  = $PSScriptRoot
$root  = (Resolve-Path (Join-Path $here '..\..')).Path
$stage = Join-Path $here 'payload\stage'
$zip   = Join-Path $here 'payload\payload.zip'
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Path $stage, (Join-Path $stage 'docs') -Force | Out-Null
Copy-Item (Join-Path $root 'src\WTS') (Join-Path $stage 'WTS') -Recurse
foreach ($f in 'LICENSE', 'NOTICE', 'COMMERCIAL-LICENSE.md', 'README.md') { Copy-Item (Join-Path $root $f) $stage }
foreach ($f in 'MANUAL.md', 'ARCHITECTURE.md') { Copy-Item (Join-Path $root "docs\$f") (Join-Path $stage 'docs') }
if (Test-Path $zip) { Remove-Item $zip -Force }
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory($stage, $zip)
Remove-Item $stage -Recurse -Force
Write-Host "Created $zip"
