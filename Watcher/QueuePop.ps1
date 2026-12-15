<#
  QueuePop watcher: reads the QueuePop addon's colour code in WoW's top-left corner and
  sends a notification to your phone (or anything else) when a battleground queue pops.

  QueuePop.ps1                     watch (Ctrl+C to stop)
  QueuePop.ps1 -Test               send a test notification to every enabled service
  QueuePop.ps1 -Probe              print what it reads every second (troubleshooting)
  QueuePop.ps1 -FindTelegramChat   list chat ids your Telegram bot has seen

  Services: Pushover, ntfy, Telegram, Discord webhook, and a generic JSON webhook
  (Gotify, Home Assistant, etc.). Enable any mix of them in QueuePop.config.json.

  Windows PowerShell 5.1 compatible. WoW must be on screen (any monitor, any size,
  not minimised and not covered at its top-left corner): it reads screen pixels.
  It never sends input to the game.
#>
param(
    [switch]$Test,
    [switch]$Probe,
    [switch]$FindTelegramChat,
    [string]$Config = (Join-Path $PSScriptRoot 'QueuePop.config.json')
)
$ErrorActionPreference = 'Stop'

Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class QPNative {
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
[void][QPNative]::SetProcessDPIAware()   # physical pixel coordinates
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Write-Log($msg, $color = 'Gray') {
    Write-Host ("[{0:HH:mm:ss}] {1}" -f (Get-Date), $msg) -ForegroundColor $color
}

# ---- config ---------------------------------------------------------------
$Example = Join-Path $PSScriptRoot 'QueuePop.config.example.json'
if ($Probe -and -not (Test-Path $Config)) { $Config = $Example }
if (-not (Test-Path $Config)) {
    Copy-Item $Example $Config
    Write-Host "Created $Config" -ForegroundColor Yellow
    Write-Host 'Turn on at least one service in it ("enabled": true) and fill in its keys, then run again.' -ForegroundColor Yellow
    exit 1
}
$cfg = Get-Content $Config -Raw | ConvertFrom-Json

function Get-Prop($obj, $name, $default) {
    if ($null -ne $obj -and $obj.PSObject.Properties.Name -contains $name -and $null -ne $obj.$name -and "$($obj.$name)" -ne '') {
        return $obj.$name
    }
    return $default
}

# Older configs (QueueWatch / Battleground Queue Pushover) had Pushover keys at the top level.
if (-not (Get-Prop $cfg 'services' $null) -and (Get-Prop $cfg 'pushoverToken' $null)) {
    $cfg | Add-Member -NotePropertyName services -NotePropertyValue ([pscustomobject]@{
        pushover = [pscustomobject]@{
            enabled = $true; token = $cfg.pushoverToken; user = $cfg.pushoverUser
            priority = (Get-Prop $cfg 'priority' 1); sound = (Get-Prop $cfg 'sound' '')
        }
    })
}

$ReminderSec = [int](Get-Prop $cfg 'reminderSeconds' 45)
$NotifyDrop  = [bool](Get-Prop $cfg 'notifyOnDrop' $true)
$DropGrace   = [int](Get-Prop $cfg 'dropGraceSeconds' 30)
$PollMs      = [int](1000 * [double](Get-Prop $cfg 'pollSeconds' 1))
$ProcNames   = @(Get-Prop $cfg 'processNames' @('Wow'))

# ---- notification services ------------------------------------------------
# Each service: required config fields and a sender. $a = alert:
#   Title, Message, Urgent (pop / reminder / test) and Kind (pop, reminder, drop, test).
function ConvertTo-JsonBody($obj) { [Text.Encoding]::UTF8.GetBytes(($obj | ConvertTo-Json -Compress -Depth 5)) }
$JsonType = 'application/json; charset=utf-8'

$Services = [ordered]@{
    pushover = @{
        Required = @('token', 'user')
        Send = {
            param($c, $a)
            $prio = 0
            if ($a.Urgent) { $prio = [int](Get-Prop $c 'priority' 1) }
            if ($a.Kind -eq 'reminder' -and $prio -gt 1) { $prio = 1 }
            $body = @{ token = $c.token; user = $c.user; title = $a.Title; message = $a.Message; priority = $prio }
            $snd = Get-Prop $c 'sound' ''
            if ($snd) { $body.sound = $snd }
            if ($prio -eq 2) { $body.retry = 30; $body.expire = 120 }   # emergency: repeats until acknowledged
            [void](Invoke-RestMethod -Method Post -Uri 'https://api.pushover.net/1/messages.json' -Body $body -TimeoutSec 15)
        }
    }
    ntfy = @{
        Required = @('topic')
        Send = {
            param($c, $a)
            $server = ([string](Get-Prop $c 'server' 'https://ntfy.sh')).TrimEnd('/')
            $prio = 3
            if ($a.Urgent) { $prio = [int](Get-Prop $c 'priority' 5) }
            $h = @{ Title = $a.Title; Priority = "$prio"; Tags = 'crossed_swords' }
            $tok = Get-Prop $c 'token' ''
            if ($tok) { $h.Authorization = "Bearer $tok" }
            [void](Invoke-RestMethod -Method Post -Uri "$server/$($c.topic)" -Headers $h -Body ([Text.Encoding]::UTF8.GetBytes($a.Message)) -ContentType 'text/plain; charset=utf-8' -TimeoutSec 15)
        }
    }
    telegram = @{
        Required = @('botToken', 'chatId')
        Send = {
            param($c, $a)
            $body = @{ chat_id = "$($c.chatId)"; text = "$($a.Title)`n$($a.Message)"; disable_notification = (-not $a.Urgent) }
            [void](Invoke-RestMethod -Method Post -Uri "https://api.telegram.org/bot$($c.botToken)/sendMessage" -Body (ConvertTo-JsonBody $body) -ContentType $JsonType -TimeoutSec 15)
        }
    }
    discord = @{
        Required = @('webhookUrl')
        Send = {
            param($c, $a)
            $text = "**$($a.Title)**`n$($a.Message)"
            $mention = Get-Prop $c 'mention' ''
            if ($a.Urgent -and $mention) { $text = "$mention $text" }
            $body = @{ username = 'QueuePop'; content = $text }
            [void](Invoke-RestMethod -Method Post -Uri $c.webhookUrl -Body (ConvertTo-JsonBody $body) -ContentType $JsonType -TimeoutSec 15)
        }
    }
    webhook = @{
        Required = @('url')
        Send = {
            param($c, $a)
            # Field names fit Gotify's /message endpoint as-is; other receivers can map them.
            $prio = 4
            if ($a.Urgent) { $prio = 8 }
            $body = @{ title = $a.Title; message = $a.Message; priority = $prio; event = $a.Kind }
            [void](Invoke-RestMethod -Method Post -Uri $c.url -Body (ConvertTo-JsonBody $body) -ContentType $JsonType -TimeoutSec 15)
        }
    }
}

# Enabled services whose required fields are filled in (not empty, not a YOUR_... placeholder).
$Active = @()
$svcCfg = Get-Prop $cfg 'services' $null
foreach ($name in $Services.Keys) {
    $c = Get-Prop $svcCfg $name $null
    if (-not $c -or -not [bool](Get-Prop $c 'enabled' $false)) { continue }
    $missing = @($Services[$name].Required | Where-Object { $v = Get-Prop $c $_ ''; (-not $v) -or ("$v" -like 'YOUR_*') })
    if ($missing.Count) { Write-Log "$name is enabled but $($missing -join ', ') is not filled in; skipping it." Yellow; continue }
    $Active += @{ Name = $name; Cfg = $c; Send = $Services[$name].Send }
}

if ($FindTelegramChat) {
    $tg = Get-Prop $svcCfg 'telegram' $null
    $tok = Get-Prop $tg 'botToken' ''
    if (-not $tok -or $tok -like 'YOUR_*') { Write-Host 'Put your bot token in services.telegram.botToken first.' -ForegroundColor Yellow; exit 1 }
    $u = Invoke-RestMethod -Uri "https://api.telegram.org/bot$tok/getUpdates" -TimeoutSec 15
    $chats = @($u.result | ForEach-Object { if ($_.message) { $_.message.chat } elseif ($_.channel_post) { $_.channel_post.chat } } | Sort-Object id -Unique)
    if (-not $chats.Count) { Write-Host 'No chats yet: send your bot any message in Telegram, then run this again.' -ForegroundColor Yellow; exit 1 }
    foreach ($ch in $chats) { Write-Host ("chatId {0}  ({1} {2}{3})" -f $ch.id, $ch.type, $ch.first_name, $ch.title) }
    exit 0
}

if (-not $Probe -and -not $Active.Count) {
    Write-Host "No notification service is ready in $Config." -ForegroundColor Yellow
    Write-Host 'Set "enabled": true on at least one service and fill in its keys.' -ForegroundColor Yellow
    exit 1
}

function Send-Alert($kind, $title, $message) {
    $a = @{ Kind = $kind; Title = $title; Message = $message; Urgent = ($kind -ne 'drop') }
    foreach ($s in $Active) {
        try {
            & $s.Send $s.Cfg $a
            Write-Log "Sent via $($s.Name): $title" Green
        } catch {
            $detail = $_.Exception.Message
            if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $detail += ' ' + $_.ErrorDetails.Message }
            Write-Log "$($s.Name) FAILED: $detail" Red
        }
    }
}

if ($Test) {
    Send-Alert 'test' 'QueuePop test' 'If you can read this, notifications work.'
    exit 0
}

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
    if ([QPNative]::IsIconic($h)) { return @{ State = 'hidden'; Why = 'minimised' } }
    $o = [QPNative]::Origin($h)
    $x1 = $o.X + 4; $x2 = $o.X + 12; $y = $o.Y + 4
    if (-not ([QPNative]::Owns($h, $x1, $y) -and [QPNative]::Owns($h, $x2, $y))) {
        return @{ State = 'hidden'; Why = 'covered' }
    }
    $px = [QPNative]::Pixels(@($x1, $y, $x2, $y))
    $key = (Get-ChannelCode $px[0]) + '|' + (Get-ChannelCode $px[1])
    $state = $Patterns[$key]; if (-not $state) { $state = 'none' }
    return @{ State = $state; Key = $key; At = "$x1,$y"; Raw = ('{0:X6} {1:X6}' -f $px[0], $px[1]) }
}

if ($Probe) {
    Write-Log 'Probe mode, Ctrl+C to stop. Use /qpop test in game to fake a pop.'
    while ($true) {
        $r = Read-Beacon
        Write-Log ("{0,-7} key={1} at={2} raw(BGR)={3} {4}" -f $r.State, $r.Key, $r.At, $r.Raw, $r.Why)
        Start-Sleep -Milliseconds 1000
    }
}

# ---- watch loop -----------------------------------------------------------
Write-Log ("Watching for queue pops. Sending via: {0}. Ctrl+C to stop." -f (($Active | ForEach-Object { $_.Name }) -join ', ')) Cyan
$stable = 'none'; $candidate = $null; $count = 0
$poppedAt = $null; $reminded = $false; $dropAt = $null; $lastSeen = $null

while ($true) {
    $r = Read-Beacon
    $s = $r.State

    if ($s -eq 'nowow') {
        if ($stable -eq 'queued' -or $stable -eq 'popped') {
            Write-Log 'WoW closed while queued.' Yellow
            if ($NotifyDrop) { Send-Alert 'drop' 'WoW closed' 'WoW exited while you were in a battleground queue.' }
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
                Send-Alert 'pop' 'Queue popped!' 'Your battleground is ready - you have about 90 seconds to enter.'
            }
            if ($s -eq 'none' -and $stable -eq 'queued') { $dropAt = Get-Date }
            if ($s -ne 'popped') { $poppedAt = $null }
            if ($s -ne 'none') { $dropAt = $null }
            $stable = $s
        }
    }
    $lastSeen = $s

    if ($poppedAt -and -not $reminded -and $ReminderSec -gt 0 -and
        ((Get-Date) - $poppedAt).TotalSeconds -ge $ReminderSec) {
        $reminded = $true
        Send-Alert 'reminder' 'Queue still waiting' 'The Enter button is still up - it expires soon.'
    }
    if ($dropAt -and ((Get-Date) - $dropAt).TotalSeconds -ge $DropGrace) {
        $dropAt = $null
        Write-Log 'Queue gone without a pop (left queue, disconnect or crash?).' Yellow
        if ($NotifyDrop) { Send-Alert 'drop' 'Queue dropped' 'You are no longer in the battleground queue (disconnect?).' }
    }

    $host.UI.RawUI.WindowTitle = "QueuePop - $stable"
    Start-Sleep -Milliseconds $PollMs
}
