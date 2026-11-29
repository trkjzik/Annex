<#
  Annex-SpanWindow.ps1 - part of Annex, https://github.com/trkjzik/Annex
  Stretches the World of Warcraft window over all your monitors and removes its border.

  What it does:   finds the WoW window and calls standard Windows functions
                  (GetWindowRect / SetWindowLong / SetWindowPos) - the same thing
                  FancyZones or dragging the window by hand does.
  What it does NOT do: it does not read or write game memory, game files,
                  your account or the network.

  Usage (the game must be in "Windowed" display mode):
     Annex-Span.bat                 stretch WoW - start it before or after the game; it waits
                                    for WoW and for you to enter the world
     Annex-Span.bat -Restore        normal 1280x720 window with border
     Annex-AutoSpan-On.bat          start automatically with Windows and stretch WoW
                                    every time it opens in a normal window
     Annex-AutoSpan-Off.bat         stop that again
#>
param(
    [string]$ProcessName = "Wow*",
    [switch]$Restore,
    [switch]$Watch,
    [switch]$Install,
    [switch]$Uninstall
)

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class AnnexWin {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
"@

# Real pixels even with Windows scaling (125 %, 150 %...)
try { [void][AnnexWin]::SetProcessDpiAwarenessContext([IntPtr](-4)) } catch { [void][AnnexWin]::SetProcessDPIAware() }
Add-Type -AssemblyName System.Windows.Forms

$GWL_STYLE = -16
$CAPTION   = 0x00C00000
$BORDER    = 0x00C00000 -bor 0x00040000 -bor 0x00020000 -bor 0x00010000 -bor 0x00080000  # caption, frame, min, max, sysmenu
$FLAGS     = 0x0020 -bor 0x0004 -bor 0x0040                                              # FRAMECHANGED, NOZORDER, SHOWWINDOW

function Get-WowWindow {
    $p = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue |
         Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } |
         Select-Object -First 1
    if ($p) { return $p.MainWindowHandle }
    return [IntPtr]::Zero
}

function Get-Union {
    $s = [System.Windows.Forms.Screen]::AllScreens
    $x = ($s | ForEach-Object { $_.Bounds.X }      | Measure-Object -Minimum).Minimum
    $y = ($s | ForEach-Object { $_.Bounds.Y }      | Measure-Object -Minimum).Minimum
    $r = ($s | ForEach-Object { $_.Bounds.Right }  | Measure-Object -Maximum).Maximum
    $b = ($s | ForEach-Object { $_.Bounds.Bottom } | Measure-Object -Maximum).Maximum
    return @{ X = $x; Y = $y; W = $r - $x; H = $b - $y }
}

function Invoke-Span([IntPtr]$hwnd) {
    $u = Get-Union
    [void][AnnexWin]::ShowWindow($hwnd, 9)   # SW_RESTORE: leave a maximized state
    $style = [AnnexWin]::GetWindowLong($hwnd, $GWL_STYLE)
    [void][AnnexWin]::SetWindowLong($hwnd, $GWL_STYLE, ($style -band (-bnot $BORDER)))
    [void][AnnexWin]::SetWindowPos($hwnd, [IntPtr]::Zero, $u.X, $u.Y, $u.W, $u.H, $FLAGS)
    return $u
}

# Does the window need stretching? Not when it already covers all monitors, not when it is
# minimized, and not when it fills exactly one monitor without a border (that is
# "Windowed (Fullscreen)" - what Annex's "Monitor 2: OFF" switches to).
function Test-NeedsSpan([IntPtr]$hwnd) {
    if ([AnnexWin]::IsIconic($hwnd)) { return $false }
    $r = New-Object AnnexWin+RECT
    if (-not [AnnexWin]::GetWindowRect($hwnd, [ref]$r)) { return $false }
    $w = $r.Right - $r.Left; $h = $r.Bottom - $r.Top
    $u = Get-Union
    if ($r.Left -eq $u.X -and $r.Top -eq $u.Y -and $w -eq $u.W -and $h -eq $u.H) { return $false }
    $style = [AnnexWin]::GetWindowLong($hwnd, $GWL_STYLE)
    $hasCaption = ($style -band $CAPTION) -ne 0
    if (-not $hasCaption) {
        foreach ($s in [System.Windows.Forms.Screen]::AllScreens) {
            $b = $s.Bounds
            if ($r.Left -eq $b.X -and $r.Top -eq $b.Y -and $w -eq $b.Width -and $h -eq $b.Height) { return $false }
        }
    }
    return $true
}

$self = $MyInvocation.MyCommand.Path
$startup = [Environment]::GetFolderPath("Startup")
$lnk = Join-Path $startup "Annex AutoSpan.lnk"
$watchArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$self`" -Watch"

function Stop-Watchers {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -like "*Annex-SpanWindow.ps1*-Watch*" -and $_.ProcessId -ne $PID } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}

# ---- install / uninstall the automatic mode ------------------------------
if ($Install) {
    $sh = New-Object -ComObject WScript.Shell
    $s = $sh.CreateShortcut($lnk)
    $s.TargetPath = "powershell.exe"
    $s.Arguments = $watchArgs
    $s.WorkingDirectory = Split-Path $self
    $s.WindowStyle = 7
    $s.Description = "Annex: stretch the WoW window over both monitors"
    $s.Save()
    Stop-Watchers
    Start-Process powershell.exe -ArgumentList $watchArgs -WindowStyle Hidden
    Write-Host "AutoSpan is ON. It starts with Windows and stretches WoW whenever it opens in a window." -ForegroundColor Green
    Write-Host "Do not move this folder - the Windows startup shortcut points here:"
    Write-Host "  $self"
    exit 0
}
if ($Uninstall) {
    if (Test-Path $lnk) { Remove-Item $lnk -Force }
    Stop-Watchers
    Write-Host "AutoSpan is OFF." -ForegroundColor Yellow
    exit 0
}

# ---- background mode -----------------------------------------------------
if ($Watch) {
    $created = $false
    $mutex = [System.Threading.Mutex]::new($true, "Local\AnnexAutoSpan", [ref]$created)
    if (-not $created) { exit 0 }            # already running
    $seen = @{}
    while ($true) {
        $h = Get-WowWindow
        if ($h -ne [IntPtr]::Zero) {
            if (-not $seen.ContainsKey($h)) {
                $seen[$h] = $true
                Start-Sleep -Seconds 5       # let the game finish creating its window
            }
            if (Test-NeedsSpan $h) {
                Start-Sleep -Seconds 2       # e.g. right after "Monitor 2: ON" in game
                if (Test-NeedsSpan $h) { [void](Invoke-Span $h) }
            }
        } else {
            $seen = @{}
        }
        Start-Sleep -Seconds 3
    }
}

# ---- one-time mode -------------------------------------------------------
# Can be started before the game: it waits for WoW, then - while the game shows
# login / character select on one monitor - waits until you enter the world
# (Annex then switches the game to a normal window) and only then stretches it.
$hwnd = [IntPtr]::Zero
for ($i = 0; $i -lt 90 -and $hwnd -eq [IntPtr]::Zero; $i++) {
    $hwnd = Get-WowWindow
    if ($hwnd -eq [IntPtr]::Zero) {
        if ($i -eq 0) { Write-Host "Waiting for the WoW window..." }
        Start-Sleep -Seconds 2
    }
}
if ($hwnd -eq [IntPtr]::Zero) {
    Write-Host "WoW window not found. Start the game in Windowed mode first." -ForegroundColor Red
    exit 1
}
Start-Sleep -Seconds 1

if (-not $Restore) {
    $u0 = Get-Union
    $r0 = New-Object AnnexWin+RECT
    [void][AnnexWin]::GetWindowRect($hwnd, [ref]$r0)
    if ($r0.Left -eq $u0.X -and $r0.Top -eq $u0.Y -and ($r0.Right - $r0.Left) -eq $u0.W -and ($r0.Bottom - $r0.Top) -eq $u0.H) {
        Write-Host "The WoW window already covers both monitors - nothing to do." -ForegroundColor Green
        exit 0
    }
    $waited = $false
    for ($i = 0; $i -lt 600; $i++) {             # up to 20 minutes
        $h = Get-WowWindow
        if ($h -eq [IntPtr]::Zero) { Write-Host "WoW was closed." -ForegroundColor Yellow; exit 1 }
        $hwnd = $h
        if (Test-NeedsSpan $hwnd) {
            if ($waited) { Start-Sleep -Seconds 2 }   # let the game finish switching to a window
            if (Test-NeedsSpan $hwnd) { break }
        }
        if (-not $waited) {
            Write-Host "Waiting until you enter the world (login and character select stay on one monitor)..."
            $waited = $true
        }
        Start-Sleep -Seconds 2
    }
    if (-not (Test-NeedsSpan $hwnd)) {
        Write-Host "Timed out - run Annex-Span.bat again once you are in the world." -ForegroundColor Yellow
        exit 1
    }
}

if ($Restore) {
    $style = [AnnexWin]::GetWindowLong($hwnd, $GWL_STYLE)
    [void][AnnexWin]::SetWindowLong($hwnd, $GWL_STYLE, ($style -bor $BORDER))
    [void][AnnexWin]::SetWindowPos($hwnd, [IntPtr]::Zero, 100, 100, 1280, 720, $FLAGS)
    Write-Host "Window restored to 1280x720 with border."
    exit 0
}

$u = Invoke-Span $hwnd
Write-Host ("WoW window: {0}x{1} at ({2},{3})" -f $u.W, $u.H, $u.X, $u.Y) -ForegroundColor Green

# Suggest Annex settings
$screens = [System.Windows.Forms.Screen]::AllScreens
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
    $rel = $short.Bounds.Y - $u.Y
    $align = "Top"; $offset = $rel
    if ($rel -eq 0) { $offset = 0 }
    elseif ($rel -eq ($u.H - $short.Bounds.Height)) { $align = "Bottom"; $offset = 0 }
    elseif ($rel -eq [math]::Floor(($u.H - $short.Bounds.Height) / 2)) { $align = "Center"; $offset = 0 }
    Write-Host ""
    Write-Host "Suggested Annex settings (/annex):" -ForegroundColor Cyan
    Write-Host ("  Main {0}x{1}, Second {2}x{3}" -f $main.Bounds.Width, $main.Bounds.Height, $sec.Bounds.Width, $sec.Bounds.Height)
    Write-Host ("  Second monitor side: {0}" -f $side)
    Write-Host ("  Vertical alignment:  {0}" -f $align)
    Write-Host ("  Y offset (px):       {0}" -f $offset)
} else {
    Write-Host ("{0} monitors found - Annex supports exactly 2." -f $screens.Count) -ForegroundColor Yellow
}
