param(
  [string]$InputDir = "playx/assets/icons",
  [string]$OutputDir = "playx/assets/icons_png",
  [int[]]$Sizes = @(100, 200, 300),
  [string]$Pattern = "level_*.svg"
)

$ErrorActionPreference = "Stop"

function Get-InkscapePath {
  $cmd = Get-Command inkscape -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }

  $candidates = @(
    (Join-Path $env:LOCALAPPDATA "Programs\Inkscape\bin\inkscape.exe"),
    (Join-Path $env:LOCALAPPDATA "Programs\Inkscape\inkscape.exe"),
    "C:\Program Files\Inkscape\bin\inkscape.exe",
    "C:\Program Files\Inkscape\inkscape.exe",
    "C:\Program Files (x86)\Inkscape\bin\inkscape.exe",
    "C:\Program Files (x86)\Inkscape\inkscape.exe"
  )

  foreach ($p in $candidates) {
    if (Test-Path $p) { return $p }
  }

  return $null
}

if (-not (Test-Path $InputDir)) {
  throw "InputDir not found: $InputDir"
}

$inkscape = Get-InkscapePath
if (-not $inkscape) {
  throw "Inkscape not found. Install Inkscape and/or add inkscape to PATH."
}

$svgs = Get-ChildItem -Path $InputDir -Filter $Pattern -File | Sort-Object Name
if ($svgs.Count -eq 0) {
  throw "SVG files not found by pattern '$Pattern' in '$InputDir'"
}

if (-not (Test-Path $OutputDir)) {
  New-Item -ItemType Directory -Path $OutputDir | Out-Null
}

foreach ($size in $Sizes) {
  $sizeDir = Join-Path $OutputDir ("${size}x${size}")
  if (-not (Test-Path $sizeDir)) {
    New-Item -ItemType Directory -Path $sizeDir | Out-Null
  }

  foreach ($svg in $svgs) {
    $outPng = Join-Path $sizeDir ($svg.BaseName + ".png")

    & $inkscape `
      "$($svg.FullName)" `
      --export-type=png `
      --export-filename="$outPng" `
      --export-width=$size `
      --export-height=$size `
      --export-area-page | Out-Null

    if (-not (Test-Path $outPng)) {
      throw "Failed to generate PNG: $outPng"
    }

    Write-Host "OK: $($svg.Name) -> $outPng"
  }
}

Write-Host "Done. PNG files generated in: $OutputDir"
