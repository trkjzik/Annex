<#
  Annex-SpanWindow.ps1 - part of Annex, https://github.com/trkjzik/Annex
  Stretches the World of Warcraft window over all your monitors and removes its border.

  What it does:   finds the WoW window and calls two standard Windows functions
                  (SetWindowLong / SetWindowPos) - the same thing FancyZones or
                  dragging the window by hand does.
  What it does NOT do: it does not read or write game memory, game files,
                  your account or the network. It runs once and exits.

  Usage (game must be running in "Windowed" display mode):
     Annex-Span.bat            -> stretch WoW over all monitors
     Annex-Span.bat -Restore   -> give WoW a normal 1280x720 window with border back
#>
param(
    [string]$ProcessName = "Wow*",
    [switch]$Restore
)

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class AnnexWin {
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
}
"@

# Real pixels even with Windows scaling (125 %, 150 %...)
try { [void][AnnexWin]::SetProcessDpiAwarenessContext([IntPtr](-4)) } catch { [void][AnnexWin]::SetProcessDPIAware() }
Add-Type -AssemblyName System.Windows.Forms

# Wait up to 3 minutes for the game window (so you can start this before WoW)
$proc = $null
for ($i = 0; $i -lt 90 -and -not $proc; $i++) {
    $proc = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue |
            Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } |
            Select-Object -First 1
    if (-not $proc) {
        if ($i -eq 0) { Write-Host "Waiting for the WoW window..." }
        Start-Sleep -Seconds 2
    }
}
if (-not $proc) {
    Write-Host "WoW window not found. Start the game in Windowed mode first." -ForegroundColor Red
    exit 1
}
Start-Sleep -Seconds 1
$hwnd = $proc.MainWindowHandle
Write-Host ("Found: {0}.exe (PID {1})" -f $proc.ProcessName, $proc.Id)

$GWL_STYLE = -16
$BORDER = 0x00C00000 -bor 0x00040000 -bor 0x00020000 -bor 0x00010000 -bor 0x00080000  # caption, thick frame, min, max, sysmenu
$FLAGS  = 0x0020 -bor 0x0004 -bor 0x0040                                              # FRAMECHANGED, NOZORDER, SHOWWINDOW

$style = [AnnexWin]::GetWindowLong($hwnd, $GWL_STYLE)

if ($Restore) {
    [void][AnnexWin]::SetWindowLong($hwnd, $GWL_STYLE, ($style -bor $BORDER))
    [void][AnnexWin]::SetWindowPos($hwnd, [IntPtr]::Zero, 100, 100, 1280, 720, $FLAGS)
    Write-Host "Window restored to 1280x720 with border."
    exit 0
}

$screens = [System.Windows.Forms.Screen]::AllScreens
$minX = ($screens | ForEach-Object { $_.Bounds.X }      | Measure-Object -Minimum).Minimum
$minY = ($screens | ForEach-Object { $_.Bounds.Y }      | Measure-Object -Minimum).Minimum
$maxX = ($screens | ForEach-Object { $_.Bounds.Right }  | Measure-Object -Maximum).Maximum
$maxY = ($screens | ForEach-Object { $_.Bounds.Bottom } | Measure-Object -Maximum).Maximum
$w = $maxX - $minX
$h = $maxY - $minY

[void][AnnexWin]::ShowWindow($hwnd, 9)   # SW_RESTORE: leave maximized / fullscreen-windowed state
$style = [AnnexWin]::GetWindowLong($hwnd, $GWL_STYLE)
[void][AnnexWin]::SetWindowLong($hwnd, $GWL_STYLE, ($style -band (-bnot $BORDER)))
[void][AnnexWin]::SetWindowPos($hwnd, [IntPtr]::Zero, $minX, $minY, $w, $h, $FLAGS)
Write-Host ("WoW window: {0}x{1} at ({2},{3})" -f $w, $h, $minX, $minY) -ForegroundColor Green

# Suggest Annex settings
Write-Host ""
foreach ($s in $screens) {
    $tag = if ($s.Primary) { "primary" } else { "" }
    Write-Host ("Monitor {0}: {1}x{2} at ({3},{4}) {5}" -f $s.DeviceName, $s.Bounds.Width, $s.Bounds.Height, $s.Bounds.X, $s.Bounds.Y, $tag)
}
if ($screens.Count -eq 2) {
    $main = $screens | Where-Object { $_.Primary } | Select-Object -First 1
    $sec  = $screens | Where-Object { -not $_.Primary } | Select-Object -First 1
    $side = if ($sec.Bounds.X -ge $main.Bounds.X) { "Right" } else { "Left" }
    $short = if ($main.Bounds.Height -ge $sec.Bounds.Height) { $sec } else { $main }
    $rel = $short.Bounds.Y - $minY
    $align = "Top"; $offset = $rel
    if ($rel -eq 0) { $align = "Top"; $offset = 0 }
    elseif ($rel -eq ($h - $short.Bounds.Height)) { $align = "Bottom"; $offset = 0 }
    elseif ($rel -eq [math]::Floor(($h - $short.Bounds.Height) / 2)) { $align = "Center"; $offset = 0 }
    Write-Host ""
    Write-Host "Suggested Annex settings (/annex):" -ForegroundColor Cyan
    Write-Host ("  Main {0}x{1}, Second {2}x{3}" -f $main.Bounds.Width, $main.Bounds.Height, $sec.Bounds.Width, $sec.Bounds.Height)
    Write-Host ("  Second monitor side: {0}" -f $side)
    Write-Host ("  Vertical alignment:  {0}" -f $align)
    Write-Host ("  Y offset (px):       {0}" -f $offset)
    if ($short -eq $main) { Write-Host "  (Y offset applies to the second monitor - if the MAIN one is shorter, use alignment only.)" }
} else {
    Write-Host ("{0} monitors found - Annex supports exactly 2." -f $screens.Count) -ForegroundColor Yellow
}
