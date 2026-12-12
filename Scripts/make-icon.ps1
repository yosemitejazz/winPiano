# Scales Assets\winPiano-source.png (the app icon, 256 x 256) into the MSIX logos, winPiano.png (shown in
# Settings > About) and winPiano.ico for the .exe, then compiles winPiano.res.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path $PSScriptRoot
$out = Join-Path $root 'Assets'
$source = [System.Drawing.Image]::FromFile((Join-Path $out 'winPiano-source.png'))

function Draw([int]$size) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
    $g.DrawImage($source, 0, 0, $size, $size)
    $g.Dispose(); $bmp
}

function SavePng($bmp, $name) { $bmp.Save((Join-Path $out $name), [System.Drawing.Imaging.ImageFormat]::Png) }

SavePng (Draw 150) 'Square150x150Logo.png'
SavePng (Draw 256) 'Square150x150Logo.scale-200.png'
SavePng (Draw 44) 'Square44x44Logo.png'
SavePng (Draw 88) 'Square44x44Logo.scale-200.png'
SavePng (Draw 44) 'Square44x44Logo.targetsize-44_altform-unplated.png'
SavePng (Draw 50) 'StoreLogo.png'
SavePng (Draw 256) 'winPiano.png'

# winPiano.ico: 16, 24, 32, 48, 64, 256 (PNG-compressed entries)
$sizes = 16, 24, 32, 48, 64, 256
$images = foreach ($sz in $sizes) { $ms = New-Object System.IO.MemoryStream; (Draw $sz).Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); , $ms.ToArray() }
$fs = [System.IO.File]::Create((Join-Path $out 'winPiano.ico'))
$w = New-Object System.IO.BinaryWriter $fs
$w.Write([UInt16]0); $w.Write([UInt16]1); $w.Write([UInt16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $sz = $sizes[$i]; $b = if ($sz -ge 256) { 0 } else { $sz }
    $w.Write([byte]$b); $w.Write([byte]$b); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([UInt16]1); $w.Write([UInt16]32); $w.Write([UInt32]$images[$i].Length); $w.Write([UInt32]$offset)
    $offset += $images[$i].Length
}
foreach ($img in $images) { $w.Write($img) }
$w.Close()
$source.Dispose()
"Icons written to $out"

# Compile the icon into Assets\winPiano.res, which Package.swift links into winPiano.exe.
$rc = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\rc.exe" | Sort-Object FullName | Select-Object -Last 1
Push-Location $out
Set-Content winPiano.rc '1 ICON "winPiano.ico"' -Encoding ascii
& $rc.FullName /nologo /fo winPiano.res winPiano.rc
Pop-Location
