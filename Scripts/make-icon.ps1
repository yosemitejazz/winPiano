# Draws the winPiano icon (a flat take on macPiano's) into Assets\: PNGs for the MSIX and winPiano.ico for the .exe.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path $PSScriptRoot
$out = Join-Path $root 'Assets'
New-Item -ItemType Directory -Force $out | Out-Null

function RoundRect([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure(); $p
}

function Draw([int]$size, [bool]$plate) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
    $s = $size / 1024.0
    if ($plate) {
        $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.Point 0, 0), (New-Object System.Drawing.Point 0, $size), ([System.Drawing.Color]::FromArgb(255, 0x7C, 0xA6, 0xEE)), ([System.Drawing.Color]::FromArgb(255, 0x4F, 0x7F, 0xD9))
        $g.FillPath($bg, (RoundRect (24*$s) (24*$s) (976*$s) (976*$s) (220*$s)))
        $ix = 120*$s; $iy = 120*$s; $iw = 784*$s
    } else { $ix = 40*$s; $iy = 40*$s; $iw = 944*$s }
    $body = RoundRect $ix $iy $iw $iw (110*$s)
    $g.FillPath((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 0xF4, 0xF6, 0xFA))), $body)
    # dark panel
    $g.SetClip($body)
    $panelH = $iw * 0.42
    $g.FillRectangle((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 0x2B, 0x2D, 0x33))), $ix, $iy, $iw, $panelH)
    if ($size -ge 48) {
        $font = New-Object System.Drawing.Font 'Segoe UI Semibold', ([float]($iw * 0.15)), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
        $fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment = 'Center'; $fmt.LineAlignment = 'Center'
        $g.DrawString('winPiano', $font, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF $ix, ($iy + $panelH * 0.35), $iw, ($panelH * 0.65)), $fmt)
        $g.FillRectangle((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 0x4C, 0x8D, 0xF6))), ($ix + $iw*0.12), ($iy + $panelH*0.2), ($iw*0.5), [Math]::Max(1, $iw*0.025))
    }
    # keys: 7 whites, blacks after 1, 2, 4, 5, 6
    $ky = $iy + $panelH; $kh = $iw - $panelH; $kw = $iw / 7
    $line = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 0xD0, 0xD4, 0xDC)), ([Math]::Max(1, 6*$s))
    for ($i = 1; $i -lt 7; $i++) { $g.DrawLine($line, ($ix + $kw*$i), $ky, ($ix + $kw*$i), ($iy + $iw)) }
    $black = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 0x24, 0x26, 0x2B))
    foreach ($i in 1, 2, 4, 5, 6) {
        $bw = $kw * 0.62
        $g.FillPath($black, (RoundRect ($ix + $kw*$i - $bw/2) ($ky - 2*$s) $bw ($kh*0.6) ([Math]::Max(1, 14*$s))))
    }
    $g.ResetClip()
    $g.Dispose(); $bmp
}

function SavePng($bmp, $name) { $bmp.Save((Join-Path $out $name), [System.Drawing.Imaging.ImageFormat]::Png) }

# MSIX logos (the plate version, like macPiano's icon)
SavePng (Draw 150 $true) 'Square150x150Logo.png'
SavePng (Draw 300 $true) 'Square150x150Logo.scale-200.png'
SavePng (Draw 44 $true) 'Square44x44Logo.png'
SavePng (Draw 88 $true) 'Square44x44Logo.scale-200.png'
SavePng (Draw 44 $true) 'Square44x44Logo.targetsize-44_altform-unplated.png'
SavePng (Draw 50 $true) 'StoreLogo.png'
SavePng (Draw 1024 $true) 'winPiano-1024.png'

# winPiano.ico: 16, 24, 32, 48, 64, 256 (PNG-compressed entries)
$sizes = 16, 24, 32, 48, 64, 256
$images = foreach ($sz in $sizes) { $ms = New-Object System.IO.MemoryStream; (Draw $sz $true).Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); , $ms.ToArray() }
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
"Icons written to $out"

# Compile the icon into Assets\winPiano.res, which Package.swift links into winPiano.exe.
$rc = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\rc.exe" | Sort-Object FullName | Select-Object -Last 1
Push-Location $out
Set-Content winPiano.rc '1 ICON "winPiano.ico"' -Encoding ascii
& $rc.FullName /nologo /fo winPiano.res winPiano.rc
Pop-Location
