<#
  QueueWatch: watches the Battleground Queue Pushover beacon pixels in WoW's top-left corner and sends a
  Pushover notification when a battleground queue pops.

  QueueWatch.ps1           watch (Ctrl+C to stop)
  QueueWatch.ps1 -Test     send a test push
  QueueWatch.ps1 -Probe    print what it reads every second (for troubleshooting)

  Windows PowerShell 5.1 compatible. WoW must be on screen (any monitor, any size,
  not minimised and not covered at its top-left corner): it reads screen pixels.
#>
param(
    [switch]$Test,
    [switch]$Probe,
    [string]$Config = (Join-Path $PSScriptRoot 'QueueWatch.config.json')
)
$ErrorActionPreference = 'Stop'

Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class QWNative {
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr hwnd);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr hwnd, IntPtr dc);
    [DllImport("gdi32.dll")]  static extern uint GetPixel(IntPtr dc, int x, int y);
    [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr hwnd, ref POINT p);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(POINT p);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr hwnd, uint flags);

    public static POINT Origin(IntPtr hwnd) { POINT p = new POINT(); ClientToScreen(hwnd, ref p); return p; }

    // True when the screen pixel at (x,y) belongs to the given top-level window.
    public static bool Owns(IntPtr hwnd, int x, int y) {
        POINT p = new POINT(); p.X = x; p.Y = y;
        IntPtr w = WindowFromPoint(p);
        return w != IntPtr.Zero && GetAncestor(w, 2) == hwnd;
    }

    public static uint[] Pixels(int[] xy) {
        IntPtr dc = GetDC(IntPtr.Zero);
        try {
            uint[] r = new uint[xy.Length / 2];
            for (int i = 0; i < r.Length; i++) r[i] = GetPixel(dc, xy[2 * i], xy[2 * i + 1]);
            return r;
        } finally { ReleaseDC(IntPtr.Zero, dc); }
    }
}
'@
[void][QWNative]::SetProcessDPIAware()   # physical pixel coordinates
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# ---- config ---------------------------------------------------------------
if ($Probe -and -not (Test-Path $Config)) { $Config = Join-Path $PSScriptRoot 'QueueWatch.config.example.json' }
if (-not (Test-Path $Config)) {
    Copy-Item (Join-Path $PSScriptRoot 'QueueWatch.config.example.json') $Config
    Write-Host "Created $Config - put your Pushover app token and user key in it, then run again." -ForegroundColor Yellow
    exit 1
}
$cfg = Get-Content $Config -Raw | ConvertFrom-Json
if ((-not $Probe) -and (($cfg.pushoverToken -like 'YOUR_*') -or ($cfg.pushoverUser -like 'YOUR_*'))) {
    Write-Host "Edit $Config first: pushoverToken and pushoverUser are still placeholders." -ForegroundColor Yellow
    exit 1
}
function Get-Setting($name, $default) {
    if ($cfg.PSObject.Properties.Name -contains $name -and $null -ne $cfg.$name) { return $cfg.$name }
    return $default
}
$Priority     = [int](Get-Setting 'priority' 1)
$Sound        = [string](Get-Setting 'sound' '')
$ReminderSec  = [int](Get-Setting 'reminderSeconds' 45)
$NotifyDrop   = [bool](Get-Setting 'notifyOnDrop' $true)
$DropGrace    = [int](Get-Setting 'dropGraceSeconds' 30)
$PollMs       = [int](1000 * [double](Get-Setting 'pollSeconds' 1))
$ProcNames    = @(Get-Setting 'processNames' @('Wow'))

function Write-Log($msg, $color = 'Gray') {
    Write-Host ("[{0:HH:mm:ss}] {1}" -f (Get-Date), $msg) -ForegroundColor $color
}

function Send-Push($title, $message, [int]$prio = $Priority) {
    $body = @{ token = $cfg.pushoverToken; user = $cfg.pushoverUser; title = $title; message = $message; priority = $prio }
    if ($Sound) { $body.sound = $Sound }
    if ($prio -eq 2) { $body.retry = 30; $body.expire = 120 }   # emergency: repeats until acknowledged
    try {
        [void](Invoke-RestMethod -Method Post -Uri 'https://api.pushover.net/1/messages.json' -Body $body -TimeoutSec 15)
        Write-Log "Push sent: $title - $message" Green
    } catch {
        Write-Log "Push FAILED: $($_.Exception.Message)" Red
    }
}

if ($Test) { Send-Push 'QueueWatch test' 'If you can read this, notifications work.'; exit 0 }

# ---- beacon reading -------------------------------------------------------
# Must match Beacon.lua: two 8x8 blocks at the client area's top-left.
$Patterns = @{ '001|110' = 'queued'; '101|011' = 'popped' }

function Get-ChannelCode([uint32]$c) {
    if ($c -eq [uint32]::MaxValue) { return '???' }
    $s = ''
    foreach ($v in @(($c -band 0xFF), (($c -shr 8) -band 0xFF), (($c -shr 16) -band 0xFF))) {
        if ($v -ge 190) { $s += '1' } elseif ($v -le 70) { $s += '0' } else { $s += '?' }
    }
    return $s
}

function Get-WowWindow {
    foreach ($p in Get-Process -Name $ProcNames -ErrorAction SilentlyContinue) {
        if ($p.MainWindowHandle -ne [IntPtr]::Zero) { return $p.MainWindowHandle }
    }
    return [IntPtr]::Zero
}

# Returns: nowow | hidden (minimised / covered) | queued | popped | none
function Read-Beacon {
    $h = Get-WowWindow
    if ($h -eq [IntPtr]::Zero) { return @{ State = 'nowow' } }
    if ([QWNative]::IsIconic($h)) { return @{ State = 'hidden'; Why = 'minimised' } }
    $o = [QWNative]::Origin($h)
    $x1 = $o.X + 4; $x2 = $o.X + 12; $y = $o.Y + 4
    if (-not ([QWNative]::Owns($h, $x1, $y) -and [QWNative]::Owns($h, $x2, $y))) {
        return @{ State = 'hidden'; Why = 'covered' }
    }
    $px = [QWNative]::Pixels(@($x1, $y, $x2, $y))
    $key = (Get-ChannelCode $px[0]) + '|' + (Get-ChannelCode $px[1])
    $state = $Patterns[$key]; if (-not $state) { $state = 'none' }
    return @{ State = $state; Key = $key; At = "$x1,$y"; Raw = ('{0:X6} {1:X6}' -f $px[0], $px[1]) }
}

if ($Probe) {
    Write-Log 'Probe mode, Ctrl+C to stop. Use /bgqp test in game to fake a pop.'
    while ($true) {
        $r = Read-Beacon
        Write-Log ("{0,-7} key={1} at={2} raw(BGR)={3} {4}" -f $r.State, $r.Key, $r.At, $r.Raw, $r.Why)
        Start-Sleep -Milliseconds 1000
    }
}

# ---- watch loop -----------------------------------------------------------
Write-Log "Watching for battleground queue pops (priority $Priority). Ctrl+C to stop." Cyan
$stable = 'none'; $candidate = $null; $count = 0
$poppedAt = $null; $reminded = $false; $dropAt = $null; $lastSeen = $null

while ($true) {
    $r = Read-Beacon
    $s = $r.State

    if ($s -eq 'nowow') {
        if ($stable -eq 'queued' -or $stable -eq 'popped') {
            Write-Log 'WoW closed while queued.' Yellow
            if ($NotifyDrop) { Send-Push 'WoW closed' 'WoW exited while you were in a battleground queue.' 0 }
        }
        if ($lastSeen -ne 'nowow') { Write-Log 'Waiting for WoW...' }
        $stable = 'none'; $dropAt = $null; $poppedAt = $null
    } elseif ($s -eq 'hidden') {
        if ($lastSeen -ne 'hidden') { Write-Log "WoW is $($r.Why); can't see the beacon." DarkYellow }
    } else {
        if ($s -eq $candidate) { $count++ } else { $candidate = $s; $count = 1 }
        if ($count -ge 2 -and $s -ne $stable) {
            Write-Log "State: $stable -> $s"
            if ($s -eq 'popped') {
                $poppedAt = Get-Date; $reminded = $false
                Send-Push 'Battleground ready!' 'Your queue popped - you have about 90 seconds to enter.'
            }
            if ($s -eq 'none' -and $stable -eq 'queued') { $dropAt = Get-Date }
            if ($s -ne 'popped') { $poppedAt = $null }
            if ($s -ne 'none') { $dropAt = $null }
            $stable = $s
        }
    }
    $lastSeen = $s

    if ($poppedAt -and -not $reminded -and $ReminderSec -gt 0 -and $Priority -lt 2 -and
        ((Get-Date) - $poppedAt).TotalSeconds -ge $ReminderSec) {
        $reminded = $true
        Send-Push 'Battleground still waiting' 'The Enter button is still up - it expires soon.'
    }
    if ($dropAt -and ((Get-Date) - $dropAt).TotalSeconds -ge $DropGrace) {
        $dropAt = $null
        Write-Log 'Queue gone without a pop (left queue, disconnect or crash?).' Yellow
        if ($NotifyDrop) { Send-Push 'Queue dropped' 'You are no longer in the battleground queue (disconnect?).' 0 }
    }

    $host.UI.RawUI.WindowTitle = "QueueWatch - $stable"
    Start-Sleep -Milliseconds $PollMs
}
