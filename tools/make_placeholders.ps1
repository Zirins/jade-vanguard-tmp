$ErrorActionPreference = "Stop"
Add-Type -Path (Join-Path $PSScriptRoot "PlaceholderArt.cs") -ReferencedAssemblies System.Drawing
$out = Join-Path (Split-Path $PSScriptRoot -Parent) "art\placeholders"
[PlaceholderArt]::Generate($out)
Write-Output "Wrote sheets to $out"
Get-ChildItem $out -Filter *.png | Select-Object Name, Length
