#Requires -Version 5.1
<#
.SYNOPSIS
  Remove dsh-plugin-adoc from a DeepSeek Harness profile.

.DESCRIPTION
  Undoes install.ps1:
    1. drops the adoc-tools insert block from <profile>\cordis.patch.yml
    2. deletes <profile>\node_modules\dsh-plugin-adoc

  A profile that loads the plugin as an npm bundle is left alone and reported,
  because dsh plugin remove owns that installation.

.PARAMETER Profile
  Profile name. Defaults to $env:DSH_PROFILE, then "desktop" when that profile
  exists, then the only profile found under <DSH home>\profiles.

.PARAMETER DshHome
  DSH home directory. Defaults to $env:DSH_HOME, then the parent of
  $env:DSH_PROFILE_DIR, then %USERPROFILE%\.dsh.
#>
[CmdletBinding()]
param(
  [Alias('Profile')]
  [string]$ProfileName,
  [string]$DshHome
)

$ErrorActionPreference = 'Stop'

$PluginName = 'dsh-plugin-adoc'
$RowId = 'adoc-tools'

function Write-Step { param([string]$Text) Write-Host "==> $Text" -ForegroundColor Cyan }
function Write-Ok { param([string]$Text) Write-Host "  [ok] $Text" -ForegroundColor Green }
function Write-Warn2 { param([string]$Text) Write-Host "  [warn] $Text" -ForegroundColor Yellow }
function Stop-Uninstall {
  param([string]$Text)
  Write-Host ''
  Write-Host "[error] $Text" -ForegroundColor Red
  exit 1
}

function Read-TextFile {
  param([string]$Path)
  $bytes = [System.IO.File]::ReadAllBytes($Path)
  $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
  $text = [System.Text.Encoding]::UTF8.GetString($bytes)
  if ($hasBom) { $text = $text.Substring(1) }
  return @{ Text = $text; HasBom = $hasBom }
}

# ------------------------------------------------------------ dsh home ----

if ([string]::IsNullOrWhiteSpace($DshHome)) { $DshHome = $env:DSH_HOME }
if ([string]::IsNullOrWhiteSpace($DshHome) -and -not [string]::IsNullOrWhiteSpace($env:DSH_PROFILE_DIR)) {
  $DshHome = Split-Path -Parent (Split-Path -Parent $env:DSH_PROFILE_DIR)
}
if ([string]::IsNullOrWhiteSpace($DshHome)) { $DshHome = Join-Path $env:USERPROFILE '.dsh' }
$DshHome = [System.IO.Path]::GetFullPath($DshHome)
$profilesRoot = Join-Path $DshHome 'profiles'

if (-not (Test-Path -LiteralPath $profilesRoot)) {
  Stop-Uninstall "No DSH profiles at $profilesRoot."
}

# -------------------------------------------------------------- profile ----

if ([string]::IsNullOrWhiteSpace($ProfileName)) {
  if (-not [string]::IsNullOrWhiteSpace($env:DSH_PROFILE)) {
    $ProfileName = $env:DSH_PROFILE
  }
  elseif (Test-Path -LiteralPath (Join-Path $profilesRoot 'desktop')) {
    $ProfileName = 'desktop'
  }
  else {
    $found = @(Get-ChildItem -LiteralPath $profilesRoot -Directory -ErrorAction SilentlyContinue)
    if ($found.Count -eq 1) { $ProfileName = $found[0].Name }
  }
}
if ([string]::IsNullOrWhiteSpace($ProfileName)) {
  $names = @(Get-ChildItem -LiteralPath $profilesRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
  Stop-Uninstall "Cannot pick a profile. Found: $($names -join ', '). Pass -Profile <name>."
}

$profileDir = Join-Path $profilesRoot $ProfileName
if (-not (Test-Path -LiteralPath $profileDir)) {
  Stop-Uninstall "Profile directory does not exist: $profileDir"
}
Write-Step "Removing $PluginName from profile '$ProfileName'"

$profileManifestPath = Join-Path $profileDir 'package.json'
if (Test-Path -LiteralPath $profileManifestPath) {
  try {
    $profileManifest = ConvertFrom-Json ([System.IO.File]::ReadAllText($profileManifestPath))
    $bundles = @()
    if ($profileManifest.dsh -and $profileManifest.dsh.profile -and $profileManifest.dsh.profile.bundles) {
      $bundles = @($profileManifest.dsh.profile.bundles)
    }
    if ($bundles -contains $PluginName) {
      Write-Warn2 "'$PluginName' is registered as a bundle (installed with dsh plugin add), not by install.ps1."
      Write-Host ''
      Write-Host "Remove it with: dsh plugin remove $PluginName" -ForegroundColor Yellow
      exit 0
    }
  }
  catch {
    Write-Warn2 "Could not read $profileManifestPath, continuing anyway."
  }
}

# ---------------------------------------------------------------- patch ----

$patchPath = Join-Path $profileDir 'cordis.patch.yml'
if (Test-Path -LiteralPath $patchPath) {
  $patch = Read-TextFile $patchPath
  $lines = @($patch.Text -split "`r?`n")
  $kept = New-Object System.Collections.Generic.List[string]
  $removedRows = 0
  $i = 0

  while ($i -lt $lines.Count) {
    $line = $lines[$i]
    $head = [regex]::Match($line, '^(\s*)-\s*insert:\s*$')
    if ($head.Success) {
      $indent = $head.Groups[1].Value.Length
      $j = $i + 1
      $hasName = $false
      while ($j -lt $lines.Count) {
        $candidate = $lines[$j]
        if ($candidate.Trim().Length -eq 0) { $j++; continue }
        $lead = $candidate.Length - $candidate.TrimStart().Length
        if ($lead -le $indent) { break }
        if ($candidate -match "(?m)^\s*name:\s*[`"']?$([regex]::Escape($PluginName))[`"']?\s*$") { $hasName = $true }
        $j++
      }
      if ($hasName) {
        $removedRows++
        if ($kept.Count -gt 0 -and $kept[$kept.Count - 1] -match '^#\s*AsciiDoc preview') {
          $kept.RemoveAt($kept.Count - 1)
        }
        $i = $j
        continue
      }
    }
    $kept.Add($line)
    $i++
  }

  if ($removedRows -eq 0) {
    Write-Ok "No $PluginName insert block in cordis.patch.yml"
  }
  else {
    $newline = "`n"
    if ($patch.Text.Contains("`r`n")) { $newline = "`r`n" }
    $text = ($kept -join $newline)
    # Drop the marker comment install.ps1 writes in front of the row, even when
    # an earlier run left an orphan one behind.
    if ($text -notmatch [regex]::Escape($PluginName)) {
      $text = [regex]::Replace($text, '(?m)^#\s*AsciiDoc preview[^\r\n]*(?:\r?\n)?', '')
    }
    $text = [regex]::Replace($text, "(\r?\n){3,}", "`$1`$1")
    if ($text.Length -gt 0 -and -not $text.EndsWith($newline)) { $text += $newline }

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backup = "$patchPath.bak-adoc-$stamp"
    Copy-Item -LiteralPath $patchPath -Destination $backup
    [System.IO.File]::WriteAllText($patchPath, $text, (New-Object System.Text.UTF8Encoding($patch.HasBom)))
    Write-Ok "removed $removedRows insert block(s) from cordis.patch.yml (backup: $backup)"
  }
}
else {
  Write-Ok "No cordis.patch.yml in the profile"
}

# ---------------------------------------------------------------- files ----

$target = Join-Path (Join-Path $profileDir 'node_modules') $PluginName
$existing = Get-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue
if (-not $existing) {
  Write-Ok "No copied package at $target"
}
elseif ($existing.LinkType) {
  $linkTarget = $existing.Target
  if ($linkTarget -is [array]) { $linkTarget = $linkTarget[0] }
  & cmd /c rmdir "`"$target`""
  if ($LASTEXITCODE -ne 0) { Stop-Uninstall "Could not remove the junction $target" }
  Write-Ok "removed junction node_modules\$PluginName (link only, files kept at $linkTarget)"
}
else {
  Remove-Item -LiteralPath $target -Recurse -Force
  Write-Ok "deleted node_modules\$PluginName"
}

$running = @(Get-Process -Name 'DeepSeek Harness' -ErrorAction SilentlyContinue)
if ($running.Count -gt 0) {
  Write-Warn2 "DeepSeek Harness is running - fully quit it before the change takes effect."
}

Write-Host ''
Write-Host "Removed $PluginName from profile '$ProfileName'."
Write-Host "Fully quit DeepSeek Harness and start it again."
exit 0
