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

.PARAMETER AllowRoot
  Extra root this script may delete inside. Profiles outside the standard
  locations are refused unless their root is listed here.

.PARAMETER WhatIf
  Print every change the script would make, delete nothing.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
  [Alias('Profile')]
  [string]$ProfileName,
  [string]$DshHome,
  [string]$AllowRoot
)

$ErrorActionPreference = 'Stop'

$PluginName = 'dsh-plugin-adoc'
$RowId = 'adoc-tools'

# -------------------------------------------------------- safety guards ----
# Same guards as install.ps1: no delete may reach a path that is not a
# recognised plugin package directory inside an explicitly allowed root.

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

function Get-AbsPath {
  param([string]$Path)
  return [System.IO.Path]::GetFullPath($Path).TrimEnd('\', '/')
}

function Test-PathInside {
  param([string]$Candidate, [string]$Root)
  $c = Get-AbsPath $Candidate
  $r = Get-AbsPath $Root
  return ($c -ieq $r) -or $c.StartsWith($r + '\', [System.StringComparison]::OrdinalIgnoreCase) -or $c.StartsWith($r + '/', [System.StringComparison]::OrdinalIgnoreCase)
}

function Assert-PluginPath {
  param([string]$Target, [string[]]$AllowedRoots)
  $abs = Get-AbsPath $Target
  $inside = $false
  foreach ($root in $AllowedRoots) {
    if ((Test-PathInside $abs $root) -and -not ([string]::IsNullOrWhiteSpace($root))) { $inside = $true; break }
  }
  if (-not $inside) {
    Stop-Uninstall "Refusing to touch $abs : not inside any allowed root ($($AllowedRoots -join '; '))."
  }
  if ((Split-Path -Leaf $abs) -ne $PluginName) {
    Stop-Uninstall "Refusing to touch $abs : leaf is '$(Split-Path -Leaf $abs)', expected '$PluginName'."
  }
  return $abs
}

function Remove-PluginDirectory {
  param([string]$Target, [string[]]$AllowedRoots)
  $abs = Assert-PluginPath -Target $Target -AllowedRoots $AllowedRoots
  $manifestInTarget = Join-Path $abs 'package.json'
  if (-not (Test-Path -LiteralPath $manifestInTarget -PathType Leaf)) {
    Stop-Uninstall "Refusing to delete $abs : no package.json inside, this is not a plugin package."
  }
  try {
    $nameInTarget = [string](ConvertFrom-Json ([System.IO.File]::ReadAllText($manifestInTarget))).name
  }
  catch {
    Stop-Uninstall "Refusing to delete $abs : package.json cannot be parsed."
  }
  if ($nameInTarget -ne $PluginName) {
    Stop-Uninstall "Refusing to delete $abs : package.json name is '$nameInTarget', expected '$PluginName'."
  }
  if ($PSCmdlet.ShouldProcess($abs, "Delete plugin directory")) {
    Write-Host "  [rm ] $abs"
    Remove-Item -LiteralPath $abs -Recurse -Force
    Write-Ok "deleted node_modules\$PluginName"
  }
}

function Remove-PluginJunction {
  param([string]$Target, [string[]]$AllowedRoots)
  $abs = Assert-PluginPath -Target $Target -AllowedRoots $AllowedRoots
  if ($PSCmdlet.ShouldProcess($abs, "Remove junction (link only)")) {
    Write-Host "  [rm ] junction $abs"
    & cmd /c rmdir "`"$abs`""
    if ($LASTEXITCODE -ne 0) { Stop-Uninstall "Could not remove the junction $abs" }
  }
}

# ------------------------------------------------------------ dsh home ----

if ([string]::IsNullOrWhiteSpace($DshHome)) { $DshHome = $env:DSH_HOME }
if ([string]::IsNullOrWhiteSpace($DshHome) -and -not [string]::IsNullOrWhiteSpace($env:DSH_PROFILE_DIR)) {
  $DshHome = Split-Path -Parent (Split-Path -Parent $env:DSH_PROFILE_DIR)
}
if ([string]::IsNullOrWhiteSpace($DshHome)) { $DshHome = Join-Path $env:USERPROFILE '.dsh' }
$DshHome = Get-AbsPath $DshHome
$profilesRoot = Join-Path $DshHome 'profiles'

$allowedRoots = @(
  (Join-Path $env:USERPROFILE '.dsh'),
  $DshHome,
  $env:DSH_HOME,
  $env:DSH_PROFILE_DIR,
  $(if (-not [string]::IsNullOrWhiteSpace($env:DSH_PROFILE_DIR)) { Split-Path -Parent $env:DSH_PROFILE_DIR } else { '' }),
  $AllowRoot
) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { Get-AbsPath $_ } | Select-Object -Unique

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

# A profile name must be a single folder name; refuse separators so the name
# cannot climb out of the profiles root.
if ($ProfileName -match '[\\/:]' -or $ProfileName -eq '.' -or $ProfileName -eq '..') {
  Stop-Uninstall "Invalid profile name '$ProfileName'. Pass a single folder name."
}

$profileDir = Join-Path $profilesRoot $ProfileName
if (-not (Test-Path -LiteralPath $profileDir)) {
  Stop-Uninstall "Profile directory does not exist: $profileDir"
}
$profileDir = Get-AbsPath $profileDir

$insideAllowed = $false
foreach ($root in $allowedRoots) { if (Test-PathInside $profileDir $root) { $insideAllowed = $true; break } }
if (-not $insideAllowed) {
  Stop-Uninstall "Refusing to touch profile $profileDir : it is outside every allowed root ($($allowedRoots -join '; ')). Pass -AllowRoot <dir> if this is intentional."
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

    if ($PSCmdlet.ShouldProcess($patchPath, "Remove loader row (backup first)")) {
      $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
      $backup = "$patchPath.bak-adoc-$stamp"
      Copy-Item -LiteralPath $patchPath -Destination $backup
      [System.IO.File]::WriteAllText($patchPath, $text, (New-Object System.Text.UTF8Encoding($patch.HasBom)))
      Write-Ok "removed $removedRows insert block(s) from cordis.patch.yml (backup: $backup)"
    }
    else {
      Write-Host "  [dry] would remove $removedRows insert block(s) from $patchPath" -ForegroundColor DarkGray
    }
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
  Remove-PluginJunction -Target $target -AllowedRoots $allowedRoots
  Write-Ok "removed junction node_modules\$PluginName (link only, files kept at $linkTarget)"
}
else {
  Remove-PluginDirectory -Target $target -AllowedRoots $allowedRoots
}

$running = @(Get-Process -Name 'DeepSeek Harness' -ErrorAction SilentlyContinue)
if ($running.Count -gt 0) {
  Write-Warn2 "DeepSeek Harness is running - fully quit it before the change takes effect."
}

Write-Host ''
Write-Host "Removed $PluginName from profile '$ProfileName'."
Write-Host "Fully quit DeepSeek Harness and start it again."
exit 0
