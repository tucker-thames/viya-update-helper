<#
.SYNOPSIS
  Download the SAS Viya update-related documentation for one release as PDFs.
  Windows PowerShell port of fetch-release-docs.sh (same docs API, same output).

.EXAMPLE
  .\fetch-release-docs.ps1 -TargetVersion 2026.09
  .\fetch-release-docs.ps1 -TargetVersion 2026.09 -OutputDir C:\temp\docs
  .\fetch-release-docs.ps1 -TargetVersion 2026.09 -CoreOnly
#>
param(
  [Parameter(Mandatory = $true)][string]$TargetVersion,   # e.g. 2026.09 (matched against softwareVersion)
  [string]$OutputDir = "",                                 # default: .\docs-<TargetVersion> in the current folder
  [switch]$CoreOnly                                        # only the four docs the original script fetched
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'   # much faster Invoke-WebRequest downloads in Windows PowerShell 5.1

if (-not $OutputDir) { $OutputDir = Join-Path (Get-Location) "docs-$TargetVersion" }
$Collection = 'sasadmincdc'
$Base = 'https://go.documentation.sas.com'

# Original four, plus extras that the update plan also relies on.
$Core   = @('dplynotes', 'k8sag', 'itopsplan', 'itopsup')
$Extras = @('itopssr',          # System Requirements (Kubernetes support)
            'itopswn',          # What's New in Operations (critical changes)
            'dplyml0phy0dkr',   # Deployment Guide
            'calsrvinf',        # Infrastructure Servers (Postgres storage, pgBackRest)
            'calbr')            # Backup and Restore
$Docsets = if ($CoreOnly) { $Core } else { $Core + $Extras }

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

Write-Host "Resolving doc version code for $Collection $TargetVersion..."
$versions = Invoke-RestMethod -Uri "$Base/api/collections/$Collection/versions"
$versions | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $OutputDir 'versions.json') -Encoding UTF8

$match = $versions | Where-Object { $_.softwareVersion -eq $TargetVersion } | Select-Object -First 1
if (-not $match) {
  Write-Error "Could not find softwareVersion '$TargetVersion' in the $Collection versions list. See $OutputDir\versions.json."
  exit 1
}
$code = $match.version
Write-Host "Target version '$TargetVersion' -> doc version code '$code' (LTS: $($match.lts), supported: $($match.supportedInd))"

foreach ($d in $Docsets) {
  $url = "$Base/api/collections/$Collection/$code/docsets/$d/content/$d.pdf?locale=en"
  $out = Join-Path $OutputDir "$d.pdf"
  Write-Host "Fetching $d -> $out"
  try {
    Invoke-WebRequest -Uri $url -OutFile $out -UseBasicParsing
  } catch {
    Write-Warning "failed to fetch $d (it may not exist for this version) - skipping"
    if (Test-Path $out) { Remove-Item $out -Force }
  }
}

Write-Host ""
Write-Host "Done. PDFs are in $OutputDir"
Get-ChildItem $OutputDir -Filter *.pdf | ForEach-Object { Write-Host ("  {0,-20} {1,10:N0} KB" -f $_.Name, ($_.Length / 1KB)) }
