#Requires -Version 5.1
<#
.SYNOPSIS
  Build the release zip for dsh-plugin-adoc.

.DESCRIPTION
  Stages the runtime files plus install.ps1 / uninstall.ps1 and writes
    dist\dsh-plugin-adoc-<version>.zip
    dist\dsh-plugin-adoc.zip            (fixed name for the release asset)
  The zip is what the README's "download zip, run the script" route uses.
#>
[CmdletBinding()]
param(
  [string]$OutDir
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($OutDir)) { $OutDir = Join-Path $root 'dist' }
$manifest = ConvertFrom-Json ([System.IO.File]::ReadAllText((Join-Path $root 'package.json')))
$version = [string]$manifest.version

$items = @(
  'package.json', 'index.js', 'client.js', 'client.template.js',
  'cordis.patch.yml', 'icon.svg',
  'install.ps1', 'uninstall.ps1',
  'README.md', 'README.en.md', 'LICENSE',
  'vendor', 'locale', 'scripts', 'examples', 'docs'
)

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$stage = Join-Path $OutDir 'stage'
Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path $stage -Force | Out-Null

foreach ($item in $items) {
  $source = Join-Path $root $item
  if (-not (Test-Path -LiteralPath $source)) { throw "missing $item" }
  Copy-Item -LiteralPath $source -Destination (Join-Path $stage $item) -Recurse -Force
}

# The release zip ships the build script, not this packer.
Remove-Item -LiteralPath (Join-Path $stage 'scripts\pack.ps1') -Force -ErrorAction SilentlyContinue

$versioned = Join-Path $OutDir "dsh-plugin-adoc-$version.zip"
$latest = Join-Path $OutDir 'dsh-plugin-adoc.zip'
Remove-Item -LiteralPath $versioned, $latest -Force -ErrorAction SilentlyContinue

# Build the archive by hand: Compress-Archive on PowerShell 5.1 stores entry
# names with backslashes, which non-Windows unzip tools take literally.
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$stream = [System.IO.File]::Open($versioned, [System.IO.FileMode]::Create)
$archive = New-Object System.IO.Compression.ZipArchive($stream, [System.IO.Compression.ZipArchiveMode]::Create)
try {
  $baseLength = $stage.Length + 1
  foreach ($file in (Get-ChildItem -LiteralPath $stage -Recurse -File -Force)) {
    $entryName = $file.FullName.Substring($baseLength).Replace('\', '/')
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
      $archive, $file.FullName, $entryName, [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
  }
}
finally {
  $archive.Dispose()
  $stream.Dispose()
}

Copy-Item -LiteralPath $versioned -Destination $latest
Remove-Item -LiteralPath $stage -Recurse -Force

Write-Host ("  [ok] {0} ({1:N0} KB)" -f $versioned, ((Get-Item -LiteralPath $versioned).Length / 1KB))
Write-Host ("  [ok] {0}" -f $latest)
