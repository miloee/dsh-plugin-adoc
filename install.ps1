#Requires -Version 5.1
<#
.SYNOPSIS
  Install dsh-plugin-adoc into a DeepSeek Harness profile.

.DESCRIPTION
  One command, no git / node / npm needed:
    1. copies the plugin next to this script into
       <profile>\node_modules\dsh-plugin-adoc
    2. adds the loader row to <profile>\cordis.patch.yml
    3. checks that the copied bundle looks complete

  Running it again is safe: files are refreshed and the loader row is never
  duplicated. Fully quit DeepSeek Harness and start it again afterwards.

.PARAMETER Profile
  Profile name. Defaults to $env:DSH_PROFILE, then "desktop" when that profile
  exists, then the only profile found under <DSH home>\profiles.

.PARAMETER DshHome
  DSH home directory. Defaults to $env:DSH_HOME, then the parent of
  $env:DSH_PROFILE_DIR, then %USERPROFILE%\.dsh.

.PARAMETER Source
  Directory holding the plugin files. Defaults to this script's directory.
#>
[CmdletBinding()]
param(
  [Alias('Profile')]
  [string]$ProfileName,
  [string]$DshHome,
  [string]$Source
)

$ErrorActionPreference = 'Stop'

$PluginName = 'dsh-plugin-adoc'
$RowId = 'adoc-tools'

function Write-Step { param([string]$Text) Write-Host "==> $Text" -ForegroundColor Cyan }
function Write-Ok { param([string]$Text) Write-Host "  [ok] $Text" -ForegroundColor Green }
function Write-Warn2 { param([string]$Text) Write-Host "  [warn] $Text" -ForegroundColor Yellow }
function Stop-Install {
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

function Write-TextFile {
  param([string]$Path, [string]$Text, [bool]$HasBom)
  [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($HasBom)))
}

# ---------------------------------------------------------------- source ----

if ([string]::IsNullOrWhiteSpace($Source)) { $Source = $PSScriptRoot }
try { $Source = (Resolve-Path -LiteralPath $Source -ErrorAction Stop).ProviderPath }
catch { Stop-Install "Plugin directory not found: $Source" }

$sourceManifest = Join-Path $Source 'package.json'
if (-not (Test-Path -LiteralPath $sourceManifest)) {
  Stop-Install "This is not the plugin directory (no package.json): $Source`nExtract the release zip first, then run install.ps1 from inside it."
}
$manifest = ConvertFrom-Json ([System.IO.File]::ReadAllText($sourceManifest))
if ($manifest.name -ne $PluginName) {
  Stop-Install "package.json in $Source is '$($manifest.name)', expected '$PluginName'."
}
$version = [string]$manifest.version

# ------------------------------------------------------------ dsh home ----

if ([string]::IsNullOrWhiteSpace($DshHome)) { $DshHome = $env:DSH_HOME }
if ([string]::IsNullOrWhiteSpace($DshHome) -and -not [string]::IsNullOrWhiteSpace($env:DSH_PROFILE_DIR)) {
  $DshHome = Split-Path -Parent (Split-Path -Parent $env:DSH_PROFILE_DIR)
}
if ([string]::IsNullOrWhiteSpace($DshHome)) { $DshHome = Join-Path $env:USERPROFILE '.dsh' }
$DshHome = [System.IO.Path]::GetFullPath($DshHome)
$profilesRoot = Join-Path $DshHome 'profiles'

Write-Step "$PluginName $version -> DSH home $DshHome"
Write-Ok "source: $Source"

if (-not (Test-Path -LiteralPath $profilesRoot)) {
  Stop-Install "No DSH profiles at $profilesRoot.`nInstall DeepSeek Harness and start it once, or pass -DshHome <dir>."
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
  Stop-Install "Cannot pick a profile. Found: $($names -join ', '). Pass -Profile <name>."
}

$profileDir = Join-Path $profilesRoot $ProfileName
if (-not (Test-Path -LiteralPath $profileDir)) {
  Stop-Install "Profile directory does not exist: $profileDir`nAvailable: $((@(Get-ChildItem -LiteralPath $profilesRoot -Directory -ErrorAction SilentlyContinue) | ForEach-Object { $_.Name }) -join ', ')"
}
Write-Ok "profile: $ProfileName ($profileDir)"

$profileManifestPath = Join-Path $profileDir 'package.json'
if (-not (Test-Path -LiteralPath $profileManifestPath)) {
  Write-Warn2 "This profile has no package.json yet - start DeepSeek Harness once to initialise it."
}

# Refuse to mix the two install routes (npm bundle vs. copied files).
if (Test-Path -LiteralPath $profileManifestPath) {
  try {
    $profileManifest = ConvertFrom-Json ([System.IO.File]::ReadAllText($profileManifestPath))
    $bundles = @()
    if ($profileManifest.dsh -and $profileManifest.dsh.profile -and $profileManifest.dsh.profile.bundles) {
      $bundles = @($profileManifest.dsh.profile.bundles)
    }
    if ($bundles -contains $PluginName) {
      Write-Warn2 "This profile already loads '$PluginName' as a bundle (installed with dsh plugin add)."
      Write-Host ''
      Write-Host "Nothing to do. Remove it with: dsh plugin remove $PluginName" -ForegroundColor Yellow
      exit 0
    }
  }
  catch {
    Write-Warn2 "Could not read $profileManifestPath, continuing anyway."
  }
}

# ---------------------------------------------------------------- files ----

$nodeModules = Join-Path $profileDir 'node_modules'
$target = Join-Path $nodeModules $PluginName

if (-not (Test-Path -LiteralPath $nodeModules)) {
  New-Item -ItemType Directory -Path $nodeModules -Force | Out-Null
}

$copyNeeded = $true
$existing = Get-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue
if ($existing -and $existing.LinkType) {
  $linkTarget = $existing.Target
  if ($linkTarget -is [array]) { $linkTarget = $linkTarget[0] }
  $linkedManifest = if ($linkTarget) { Join-Path $linkTarget 'package.json' } else { '' }
  $linkedName = ''
  if ($linkedManifest -and (Test-Path -LiteralPath $linkedManifest)) {
    $linkedName = [string](ConvertFrom-Json ([System.IO.File]::ReadAllText($linkedManifest))).name
  }
  if ($linkedName -eq $PluginName) {
    Write-Warn2 "node_modules\$PluginName is a junction to $linkTarget; leaving the link in place."
    $copyNeeded = $false
  }
  else {
    Stop-Install "node_modules\$PluginName is a junction to '$linkTarget', which is not a $PluginName package.`nRemove it first: cmd /c rmdir `"$target`""
  }
}
elseif ($existing) {
  Write-Step "Replacing the previous copy at $target"
  Remove-Item -LiteralPath $target -Recurse -Force
}

if ($copyNeeded) {
  $robocopy = Join-Path $env:SystemRoot 'System32\robocopy.exe'
  if (-not (Test-Path -LiteralPath $robocopy)) { Stop-Install "robocopy.exe not found; cannot copy the plugin files." }

  $roboArgs = @(
    $Source, $target,
    '/E', '/COPY:DAT', '/DCOPY:DAT',
    '/XD', '.git', 'node_modules', 'dist', '.acl-recovery',
    '/NFL', '/NDL', '/NJH', '/NJS', '/NP', '/R:1', '/W:1'
  )
  & $robocopy @roboArgs | Out-Null
  $roboCode = $LASTEXITCODE
  if ($roboCode -ge 8) { Stop-Install "Copying the plugin files failed (robocopy exit code $roboCode)." }
  Write-Ok "files copied to $target"
}

$copiedManifest = Join-Path $target 'package.json'
if (-not (Test-Path -LiteralPath $copiedManifest)) { Stop-Install "Copy failed: $copiedManifest is missing." }
$clientBytes = 0
$clientPath = Join-Path $target 'client.js'
if (Test-Path -LiteralPath $clientPath) { $clientBytes = (Get-Item -LiteralPath $clientPath).Length }
if ($clientBytes -lt 1000000) {
  Write-Warn2 "client.js is only $clientBytes bytes - the copy may be incomplete."
}
else {
  Write-Ok ("client.js present ({0:N0} bytes)" -f $clientBytes)
}

# ---------------------------------------------------------------- patch ----

$patchPath = Join-Path $profileDir 'cordis.patch.yml'
$rowPattern = "(?m)^\s*name:\s*[`"']?$([regex]::Escape($PluginName))[`"']?\s*$"

if (Test-Path -LiteralPath $patchPath) {
  $patch = Read-TextFile $patchPath
  $text = $patch.Text
  $hasBom = $patch.HasBom
}
else {
  $text = ''
  $hasBom = $false
}

if ($text -match $rowPattern) {
  Write-Ok "cordis.patch.yml already mounts $PluginName (row not duplicated)"
}
else {
  if ($text.Contains("`r`n")) { $nl = "`r`n" } else { $nl = "`n" }
  if ($text.Length -gt 0 -and -not $text.EndsWith($nl)) { $text += $nl }
  if ($text.Length -gt 0 -and -not $text.EndsWith($nl + $nl)) { $text += $nl }

  $text += "# AsciiDoc preview: render .adoc files in the right sidebar.$nl"
  $text += "- insert:$nl"
  $text += "    - id: $RowId$nl"
  $text += "      name: `"$PluginName`"$nl"

  if (Test-Path -LiteralPath $patchPath) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backup = "$patchPath.bak-adoc-$stamp"
    Copy-Item -LiteralPath $patchPath -Destination $backup
    Write-Ok "backup: $backup"
  }
  Write-TextFile -Path $patchPath -Text $text -HasBom $hasBom
  Write-Ok "cordis.patch.yml now mounts $PluginName (row id: $RowId)"
}

# --------------------------------------------------------------- verify ----

$check = Read-TextFile $patchPath
if ($check.Text -notmatch $rowPattern) {
  Stop-Install "Verification failed: the loader row is not in $patchPath."
}

$running = @(Get-Process -Name 'DeepSeek Harness' -ErrorAction SilentlyContinue)
if ($running.Count -gt 0) {
  Write-Warn2 "DeepSeek Harness is running - fully quit it (not a page refresh) before the new plugin loads."
}

if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
  Write-Warn2 "WSL not found: the adoc_render tool (HTML generation) will not work. Browser-side preview is unaffected."
}

Write-Host ''
Write-Host "Installed $PluginName $version into profile '$ProfileName'." -ForegroundColor Green
Write-Host "Next: fully quit DeepSeek Harness and start it again, then open any .adoc file."
exit 0
