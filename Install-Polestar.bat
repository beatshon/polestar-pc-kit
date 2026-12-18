@echo off
rem Polestar installer for Windows (PC cafe). Double-click to run.
rem Downloads the latest official Polestar release from GitHub and copies it into the WoW AddOns folder.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$env:PSBAT='%~f0'; $f=$env:PSBAT; $s=[IO.File]::ReadAllText($f); iex ($s.Substring($s.LastIndexOf('#PS1START')+9))"
set RC=%errorlevel%
echo.
pause
exit /b %RC%
#PS1START
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Windows.Forms
$repo = 'Polestar-Guides/polestar'
$work = Join-Path $env:TEMP 'polestar-install'
if (Test-Path $work) { Remove-Item $work -Recurse -Force }
New-Item $work -ItemType Directory | Out-Null

# 1. Locate World of Warcraft
$roots = @()
foreach ($d in (Get-PSDrive -PSProvider FileSystem).Root) {
  foreach ($p in 'Program Files (x86)\World of Warcraft','Program Files\World of Warcraft','World of Warcraft','Games\World of Warcraft','Blizzard\World of Warcraft') {
    $c = Join-Path $d $p
    if (Test-Path $c) { $roots += $c }
  }
}
if (-not $roots) {
  Write-Host 'World of Warcraft folder not found. Pick it in the window.'
  $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
  $dlg.Description = 'Select the World of Warcraft folder'
  if ($dlg.ShowDialog() -ne 'OK') { throw 'Cancelled.' }
  $roots = @($dlg.SelectedPath)
}
$root = $roots[0]

# 2. Find AddOns folders (one per game client)
$addons = @(Get-ChildItem $root -Directory -ErrorAction SilentlyContinue |
  ForEach-Object { Join-Path $_.FullName 'Interface\AddOns' } | Where-Object { Test-Path $_ })
if (-not $addons) { throw "No Interface\AddOns folder under $root. Launch the game once, then run again." }
if ($addons.Count -gt 1) {
  Write-Host 'Several game clients found:'
  for ($i=0; $i -lt $addons.Count; $i++) { Write-Host "  [$($i+1)] $($addons[$i])" }
  $n = [int](Read-Host 'Number to install into (the WoW Forever client)')
  $target = $addons[$n-1]
} else { $target = $addons[0] }
Write-Host "Install target: $target"

# 3. Download latest official release and verify SHA256
$rel = Invoke-RestMethod "https://api.github.com/repos/$repo/releases/latest" -Headers @{'User-Agent'='polestar-pc-kit'}
$zipAsset = $rel.assets | Where-Object { $_.name -like 'Polestar-*.zip' } | Select-Object -First 1
$sumAsset = $rel.assets | Where-Object { $_.name -eq 'SHA256SUMS' } | Select-Object -First 1
Write-Host "Downloading $($zipAsset.name) ..."
$zip = Join-Path $work $zipAsset.name
Invoke-WebRequest $zipAsset.browser_download_url -OutFile $zip -UseBasicParsing
if ($sumAsset) {
  $sf = Join-Path $work 'SHA256SUMS'
  Invoke-WebRequest $sumAsset.browser_download_url -OutFile $sf -UseBasicParsing
  $line = (Get-Content $sf) | Where-Object { $_ -match [regex]::Escape($zipAsset.name) } | Select-Object -First 1
  if (-not $line) { throw 'SHA256 line for the zip not found in SHA256SUMS.' }
  $want = ($line.Trim() -split '\s+')[0].ToLower()
  $got = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
  if ($want -and $want -ne $got) { throw 'SHA256 mismatch. Download is corrupted.' }
  Write-Host 'SHA256 verified.'
}

# 4. Extract and copy
$ex = Join-Path $work 'x'
Expand-Archive $zip -DestinationPath $ex -Force
$top = Get-ChildItem $ex -Directory
if ($top.Count -eq 1 -and -not (Test-Path (Join-Path $top[0].FullName '*.toc'))) {
  if ((Get-ChildItem $top[0].FullName -Directory | Where-Object { Test-Path (Join-Path $_.FullName '*.toc') })) { $ex = $top[0].FullName }
}
foreach ($d in Get-ChildItem $ex -Directory) {
  $dest = Join-Path $target $d.Name
  if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
  Copy-Item $d.FullName $dest -Recurse
  Write-Host "Installed: $($d.Name)"
}

# 5. Optional settings restore: polestar-settings.zip placed next to this file is extracted into WTF
$settings = Join-Path (Split-Path $env:PSBAT -Parent) 'polestar-settings.zip'
$wtf = Join-Path (Split-Path (Split-Path $target -Parent) -Parent) 'WTF'
if ((Test-Path $settings) -and (Test-Path $wtf)) {
  Expand-Archive $settings -DestinationPath $wtf -Force
  Write-Host 'Settings restored into WTF.'
}
Remove-Item $work -Recurse -Force
Write-Host "Done. Polestar $($rel.tag_name) installed."
