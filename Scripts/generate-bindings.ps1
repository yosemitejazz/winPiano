# Generates the Swift/WinRT projections (CWinRT, WindowsFoundation, UWP, WinAppSDK, WinUI)
# into Sources/ from the NuGet packages listed in projections.json.
# Usage: powershell -ExecutionPolicy Bypass -File Scripts\generate-bindings.ps1
$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
$Config = Get-Content "$PSScriptRoot\projections.json" -Raw | ConvertFrom-Json
$Packages = Join-Path $Root '.packages'
New-Item -ItemType Directory -Force $Packages | Out-Null

function Get-Package($Id, $Version) {
    $Dir = Join-Path $Packages "$Id.$Version"
    if (Test-Path $Dir) { return $Dir }
    $Lower = $Id.ToLower()
    $Zip = "$Dir.zip"
    Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/$Lower/$Version/$Lower.$Version.nupkg" -OutFile $Zip
    Expand-Archive $Zip $Dir -Force
    Remove-Item $Zip
    return $Dir
}

$Tool = Join-Path (Get-Package 'TheBrowserCompany.SwiftWinRT' $Config.'swift-winrt') 'bin\swiftwinrt.exe'
$Out = Join-Path $Root '.generated'
if (Test-Path $Out) { Remove-Item $Out -Recurse -Force }

$Rsp = "-output $Out`n"
foreach ($P in $Config.packages) {
    $Dir = Get-Package $P.id $P.version
    foreach ($Sub in $P.winmd) {
        Get-ChildItem (Join-Path $Dir $Sub) -Filter *.winmd -Recurse | ForEach-Object { $Rsp += "-input $($_.FullName)`n" }
    }
}
$Config.include | ForEach-Object { $Rsp += "-include $_`n" }
$Config.exclude | ForEach-Object { $Rsp += "-exclude $_`n" }
$RspFile = Join-Path $Packages 'swift-winrt.rsp'
$Rsp | Out-File $RspFile -Encoding ascii

& $Tool "@$RspFile"
if ($LASTEXITCODE -ne 0) { throw "swiftwinrt failed ($LASTEXITCODE)" }

# Copy each generated module into Sources/<Module>/Generated (CWinRT is copied whole).
foreach ($M in Get-ChildItem "$Out\Sources" -Directory) {
    $Dest = if ($M.Name -eq 'CWinRT') { "$Root\Sources\CWinRT" } else { "$Root\Sources\$($M.Name)\Generated" }
    if (Test-Path $Dest) { Remove-Item $Dest -Recurse -Force }
    New-Item -ItemType Directory -Force (Split-Path $Dest) | Out-Null
    Copy-Item $M.FullName $Dest -Recurse
}
Write-Host 'Bindings generated.'
