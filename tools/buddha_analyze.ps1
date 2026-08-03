# Pixel analysis: PNG -> LockBits buffer -> grid / silhouette measure / ASCII art
param(
    [string]$Path,
    [double]$Thr = 0.5,
    [int]$Grid = 8,
    [switch]$ASCII,
    [switch]$Measure
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$bmp = [System.Drawing.Bitmap]::FromFile($Path)
$w = $bmp.Width; $h = $bmp.Height
$rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
$data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$len = $w * $h
$buf = New-Object int[] $len
[System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $buf, 0, $len)
$bmp.UnlockBits($data)
$bmp.Dispose()

function Get-Lum([int]$i) {
    $v = $buf[$i]
    $b = ($v -band 0xFF); $g = (($v -shr 8) -band 0xFF); $r = (($v -shr 16) -band 0xFF)
    return (0.2126 * $r + 0.7152 * $g + 0.0722 * $b) / 255.0
}
$lums = New-Object double[] $len
for ($i = 0; $i -lt $len; $i++) { $lums[$i] = Get-Lum $i }

Write-Host ("FILE: " + $Path + "  " + $w + "x" + $h)
if (-not $ASCII -and -not $Measure) {
    for ($gy = 0; $gy -lt $Grid; $gy++) {
        $row = @()
        for ($gx = 0; $gx -lt $Grid; $gx++) {
            $s = 0.0; $c = 0
            for ($y = [math]::Floor($gy * $h / $Grid); $y -lt [math]::Floor(($gy + 1) * $h / $Grid); $y += 4) {
                for ($x = [math]::Floor($gx * $w / $Grid); $x -lt [math]::Floor(($gx + 1) * $w / $Grid); $x += 4) {
                    $s += $lums[$y * $w + $x]; $c++
                }
            }
            $row += [math]::Round($s / $c, 2)
        }
        Write-Host ("  " + ($row -join " "))
    }
    exit
}

$mask = New-Object bool[] $len
for ($i = 0; $i -lt $len; $i++) { $mask[$i] = $lums[$i] -lt $Thr }
$dark = 0
for ($i = 0; $i -lt $len; $i++) { if ($mask[$i]) { $dark++ } }
Write-Host ("dark pixels: " + $dark + " / " + $len + "  (" + [math]::Round(100.0 * $dark / $len, 2) + "%)")

if ($ASCII) {
    $rowsA = 56; $colsA = 48
    for ($ry = 0; $ry -lt $rowsA; $ry++) {
        $y0 = [math]::Floor($ry * $h / $rowsA); $y1 = [math]::Floor(($ry + 1) * $h / $rowsA)
        $line = ""
        for ($cx = 0; $cx -lt $colsA; $cx++) {
            $x0 = [math]::Floor($cx * $w / $colsA); $x1 = [math]::Floor(($cx + 1) * $w / $colsA)
            $hit = $false
            for ($y = $y0; $y -lt $y1 -and -not $hit; $y += 2) {
                for ($x = $x0; $x -lt $x1; $x += 2) {
                    if ($mask[$y * $w + $x]) { $hit = $true; break }
                }
            }
            if ($hit) { $line += "#" } else { $line += " " }
        }
        Write-Host ("{0,2} {1}" -f ($rowsA - 1 - $ry), $line)
    }
}

if ($Measure) {
    $V = 66.0; $TZ = 29.0
    $vperpix = $V / $h
    $hspan = $V * $w / $h
    $hperpix = $hspan / $w
    $z0 = $TZ - $V / 2.0
    $rows = @()
    for ($y = 0; $y -lt $h; $y++) {
        $mn = -1; $mx = -1
        for ($x = 0; $x -lt $w; $x++) {
            if ($mask[$y * $w + $x]) { if ($mn -lt 0) { $mn = $x }; $mx = $x }
        }
        if ($mn -ge 0) { $rows += , @($y, $mn, $mx) }
    }
    if ($rows.Count -eq 0) { Write-Host "NO SILHOUETTE FOUND"; exit }
    $yb = $rows[0][0]; $yt = $rows[-1][0]
    $H = ($yt - $yb) * $vperpix
    $topZ = $z0 + $yt * $vperpix
    Write-Host ("total height: {0:N2} m   (bottom_z={1:N2}  top_z={2:N2})" -f $H, ($z0 + $yb * $vperpix), $topZ)
    $step = [math]::Max(1, [int](0.3 / $vperpix))
    $prof = @()
    for ($y = $yb; $y -le $yt; $y += $step) {
        $mn = -1; $mx = -1
        for ($x = 0; $x -lt $w; $x++) {
            if ($mask[$y * $w + $x]) { if ($mn -lt 0) { $mn = $x }; $mx = $x }
        }
        if ($mn -ge 0) {
            $wd = ($mx - $mn) * $hperpix
            $prof += , @(($z0 + $y * $vperpix), $wd)
        } else {
            $prof += , @(($z0 + $y * $vperpix), 0.0)
        }
    }
    $maxw = $prof | Sort-Object { $_[1] } -Descending | Select-Object -First 1
    Write-Host ("max width: {0:N2} m  at z={1:N2}  ({2:N0}% of height)" -f $maxw[1], $maxw[0], (100.0 * $maxw[0] / $H))
    $head = $prof | Where-Object { $_[0] -gt ($topZ - 0.30 * $H) } | Sort-Object { $_[1] } | Select-Object -First 1
    Write-Host ("neck: {0:N2} m at z={1:N2}   head+usnisha={2:N2} m = {3:N0}%" -f $head[1], $head[0], ($topZ - $head[0]), (100.0 * ($topZ - $head[0]) / $H))
    $sh = $null
    $below = $prof | Where-Object { $_[0] -gt $head[0] }
    for ($i = 1; $i -lt $below.Count - 1; $i++) {
        if ($below[$i][1] -ge $below[$i - 1][1] -and $below[$i][1] -ge $below[$i + 1][1]) { $sh = $below[$i]; break }
    }
    if ($null -eq $sh) { $sh = $below[0] }
    Write-Host ("shoulder: {0:N2} m at z={1:N2}  ({2:N0}% of maxW)" -f $sh[1], $sh[0], (100.0 * $sh[1] / $maxw[1]))
    $waist = $prof | Where-Object { $_[0] -gt $sh[0] -and $_[0] -lt $maxw[0] } | Sort-Object { $_[1] } | Select-Object -First 1
    Write-Host ("waist: {0:N2} m at z={1:N2}  -> lower body = {2:N0}% of total" -f $waist[1], $waist[0], (100.0 * $waist[0] / $H))
    foreach ($r in $prof) {
        if ($r[0] -gt 0.45 * $H -and $r[0] -lt 0.55 * $H) {
            Write-Host ("  hand-zone z={0:N1} width={1:N1}" -f $r[0], $r[1])
        }
    }
}
