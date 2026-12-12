# Builds winPiano for x64 and ARM64 and makes, in dist\:
#   winPiano-<version>-<arch>.zip   portable: unzip and run winPiano.exe
#   winPiano-<version>-<arch>.msix  signed with the certificate in -Pfx (see Scripts\make-cert.ps1)
param(
    [string[]]$Arch = @('x64', 'arm64'),
    [string]$Pfx = "$PSScriptRoot\..\..\winPiano-signing\winPiano.pfx",
    [string]$PfxPassword = $env:WINPIANO_PFX_PASSWORD
)
$ErrorActionPreference = 'Stop'
$root = Resolve-Path "$PSScriptRoot\.."
$version = (Select-String -Path "$root\Sources\WinPianoCore\Version.swift" -Pattern 'version = "([^"]+)"').Matches[0].Groups[1].Value
$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null

if (-not $env:SDKROOT) { $env:SDKROOT = [Environment]::GetEnvironmentVariable('SDKROOT', 'User') }
$makeappx = (Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\makeappx.exe" | Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1).FullName
$signtool = Join-Path (Split-Path $makeappx) "signtool.exe"
$vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -property installationPath
$crtRoot = Get-ChildItem "$vs\VC\Redist\MSVC\14.*" -Directory | Sort-Object Name | Select-Object -Last 1

foreach ($a in $Arch) {
    $triple = @{ x64 = 'x86_64-unknown-windows-msvc'; arm64 = 'aarch64-unknown-windows-msvc' }[$a]
    Write-Host "== $($a): building"
    Push-Location $root
    # Through cmd so swift's warnings on stderr don't count as PowerShell errors.
    $flags = "-c release --build-system native --triple $triple --static-swift-stdlib --scratch-path .build-$a"
    cmd /c "swift build $flags 2>&1" | Out-Host
    if ($LASTEXITCODE) { throw "swift build failed for $a" }
    $bin = (cmd /c "swift build $flags --show-bin-path 2>nul" | Select-Object -Last 1).Trim()
    Pop-Location

    $stage = Join-Path $dist "stage-$a"
    Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force $stage | Out-Null
    Copy-Item "$bin\winPiano.exe" $stage
    Get-ChildItem $bin -Directory -Filter '*.resources' | Copy-Item -Destination $stage -Recurse
    Copy-Item "$root\Vendor\WindowsAppSDK\$a\*.dll" $stage
    Copy-Item "$root\Vendor\FluidSynth\$a\*.dll" $stage
    Copy-Item "$root\Vendor\GeneralUser-GS\GeneralUser-GS.sf2" $stage
    Copy-Item "$root\Assets\winPiano.png", "$root\Assets\kofi-dark.png", "$root\Assets\kofi-light.png" $stage
    Copy-Item "$crtRoot\$a\Microsoft.VC143.CRT\*.dll" $stage
    Copy-Item "$root\LICENSE", "$root\THIRD-PARTY-NOTICES.md" $stage
    New-Item -ItemType Directory -Force "$stage\Licenses" | Out-Null
    Copy-Item "$root\Vendor\FluidSynth\LICENSE.txt" "$stage\Licenses\FluidSynth-LGPL-2.1.txt"
    Copy-Item "$root\Packaging\Licenses\*" "$stage\Licenses"
    Copy-Item "$root\Vendor\GeneralUser-GS\LICENSE.txt" "$stage\Licenses\GeneralUser-GS.txt"

    # Portable zip
    $zip = Join-Path $dist "winPiano-$version-$a.zip"
    Remove-Item $zip -ErrorAction SilentlyContinue
    Compress-Archive -Path "$stage\*" -DestinationPath $zip
    Write-Host "   $zip"

    # MSIX
    $pkg = Join-Path $dist "msix-$a"
    Remove-Item -Recurse -Force $pkg -ErrorAction SilentlyContinue
    Copy-Item $stage $pkg -Recurse
    New-Item -ItemType Directory -Force "$pkg\Assets" | Out-Null
    Copy-Item "$root\Assets\Square150x150Logo.png", "$root\Assets\Square44x44Logo.png", "$root\Assets\StoreLogo.png" "$pkg\Assets"
    (Get-Content "$root\Packaging\AppxManifest.xml" -Raw).Replace('$VERSION$', $version).Replace('$ARCH$', $a) |
        Set-Content "$pkg\AppxManifest.xml" -Encoding utf8
    $msix = Join-Path $dist "winPiano-$version-$a.msix"
    & $makeappx pack /o /d $pkg /p $msix /nv | Out-Null
    if ($LASTEXITCODE) { throw "makeappx failed for $a" }
    if (Test-Path $Pfx) {
        & $signtool sign /q /fd SHA256 /f $Pfx /p $PfxPassword $msix
        if ($LASTEXITCODE) { throw "signtool failed for $a" }
    } else { Write-Warning "No certificate at $Pfx; $msix is unsigned." }
    Write-Host "   $msix"
}
