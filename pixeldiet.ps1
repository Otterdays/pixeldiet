#Requires -Version 5.1
<#
.SYNOPSIS
    PixelDiet - make big desktop UIs fit small screens.

.DESCRIPTION
    Launches Electron/Chromium apps at a custom UI scale, sets OpenCode
    Desktop's built-in zoom, and creates persistent desktop shortcuts.
    No admin rights, no registry edits, no background processes.

.PARAMETER Action
    menu (default), list, launch, opencode, shortcut, restore, help, version.

.PARAMETER Target
    App name (opencode, vscode, cursor, discord, slack, spotify, notion,
    obsidian, signal, brave, chrome, edge) or a path to an .exe.

.PARAMETER Scale
    UI scale from 0.5 to 2.0. Also accepts 50-200 or 80%.

.EXAMPLE
    .\pixeldiet.ps1
    .\pixeldiet.ps1 list
    .\pixeldiet.ps1 launch brave -Scale 0.75
    .\pixeldiet.ps1 opencode -Scale 0.67
    .\pixeldiet.ps1 shortcut discord -Scale 0.8
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Action = 'menu',

    [Parameter(Position = 1)]
    [string]$Target,

    [string]$Scale = '0.8',

    [string]$SettingsFile,
    [string]$OutputDir,
    [switch]$DryRun
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:Version = '0.1.0'
$script:OpenCodeZoomLevels = @(0.5, 0.67, 0.75, 0.8, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0)
$script:KnownAppsCache = $null

# ---------------------------------------------------------------------------
# Output
# ---------------------------------------------------------------------------

function Write-Ok {
    param([string]$Text)
    Write-Host "  [ok] $Text" -ForegroundColor Green
}

function Write-Info {
    param([string]$Text)
    Write-Host "  [i]  $Text" -ForegroundColor DarkGray
}

function Write-Warn {
    param([string]$Text)
    Write-Host "  [!]  $Text" -ForegroundColor Yellow
}

function Write-Fail {
    param([string]$Text)
    $lines = $Text -split "`r?`n"
    Write-Host "  [x]  $($lines[0])" -ForegroundColor Red
    for ($i = 1; $i -lt $lines.Count; $i++) {
        Write-Host "       $($lines[$i])" -ForegroundColor Red
    }
}

function Write-Banner {
    Write-Host ''
    Write-Host '   ____   ___  __  __  _____   _       ____    ___   _____   _____' -ForegroundColor Cyan
    Write-Host '  |  _ \ |_ _| \ \/ / | ____| | |     |  _ \  |_ _| | ____| |_   _|' -ForegroundColor Cyan
    Write-Host '  | |_) |  | |   \  /  |  _|   | |     | | | |  | |  |  _|     | |' -ForegroundColor Cyan
    Write-Host '  |  __/   | |   /  \  | |___  | |___  | |_| |  | |  | |___    | |' -ForegroundColor Cyan
    Write-Host '  |_|     |___| /_/\_\ |_____| |_____| |____/  |___| |_____|   |_|' -ForegroundColor Cyan
    Write-Host ("  make big UIs fit small screens  -  v{0}" -f $script:Version) -ForegroundColor DarkGray
    Write-Host ''
}

# ---------------------------------------------------------------------------
# Scales
# ---------------------------------------------------------------------------

function Format-Scale {
    param([double]$Value)
    return $Value.ToString('0.##', [Globalization.CultureInfo]::InvariantCulture)
}

function Get-ScalePercent {
    param([double]$Value)
    return [int][Math]::Round($Value * 100)
}

function ConvertTo-Scale {
    param([string]$Value)
    if ($null -eq $Value) { throw 'Scale is required. Try 0.8, 80, or 80%.' }
    $clean = $Value.Trim().TrimEnd('%').Trim()
    $d = 0.0
    $ok = [double]::TryParse($clean, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)
    if (-not $ok) {
        throw "Scale '$Value' is not a number. Try 0.8, 80, or 80%."
    }
    if ($d -ge 10) { $d = $d / 100.0 }
    if ($d -lt 0.5 -or $d -gt 2.0) {
        throw 'Scale must be between 0.5 and 2.0 (50%-200%).'
    }
    return [Math]::Round($d, 4)
}

# ---------------------------------------------------------------------------
# Known apps
# ---------------------------------------------------------------------------

function New-KnownApp {
    param(
        [string]$Key,
        [string]$Name,
        [string]$Kind,
        [string]$Process,
        [string[]]$Paths,
        [string]$Note
    )
    return [pscustomobject]@{
        Key     = $Key
        Name    = $Name
        Kind    = $Kind
        Process = $Process
        Paths   = $Paths
        Note    = $Note
    }
}

function Get-KnownApps {
    if ($null -ne $script:KnownAppsCache) { return ,$script:KnownAppsCache }

    $local = $env:LOCALAPPDATA
    $roaming = $env:APPDATA
    $pf = [Environment]::GetFolderPath('ProgramFiles')
    $pf86 = [Environment]::GetFolderPath('ProgramFilesX86')

    $discordPaths = @()
    $discordRoot = Join-Path $local 'Discord'
    if (Test-Path -LiteralPath $discordRoot) {
        $discordDirs = @(Get-ChildItem -LiteralPath $discordRoot -Directory -Filter 'app-*' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
        if ($discordDirs.Count -gt 0) {
            $discordPaths = @((Join-Path $discordDirs[0].FullName 'Discord.exe'))
        }
    }

    $apps = [ordered]@{}
    $apps['opencode'] = New-KnownApp 'opencode' 'OpenCode Desktop' 'opencode' 'OpenCode' @(
        (Join-Path $local 'Programs\@opencode-aidesktop\OpenCode.exe')
    ) 'built-in zoom'
    $apps['vscode'] = New-KnownApp 'vscode' 'VS Code' 'chromium' 'Code' @(
        (Join-Path $local 'Programs\Microsoft VS Code\Code.exe')
        (Join-Path $pf 'Microsoft VS Code\Code.exe')
    ) 'launch flag'
    $apps['cursor'] = New-KnownApp 'cursor' 'Cursor' 'chromium' 'Cursor' @(
        (Join-Path $local 'Programs\cursor\Cursor.exe')
        (Join-Path $pf 'Cursor\Cursor.exe')
    ) 'launch flag'
    $apps['discord'] = New-KnownApp 'discord' 'Discord' 'chromium' 'Discord' $discordPaths 'launch flag'
    $apps['slack'] = New-KnownApp 'slack' 'Slack' 'chromium' 'slack' @(
        (Join-Path $local 'slack\slack.exe')
    ) 'launch flag'
    $apps['spotify'] = New-KnownApp 'spotify' 'Spotify' 'chromium' 'Spotify' @(
        (Join-Path $roaming 'Spotify\Spotify.exe')
    ) 'launch flag'
    $apps['notion'] = New-KnownApp 'notion' 'Notion' 'chromium' 'Notion' @(
        (Join-Path $local 'Programs\Notion\Notion.exe')
    ) 'launch flag'
    $apps['obsidian'] = New-KnownApp 'obsidian' 'Obsidian' 'chromium' 'Obsidian' @(
        (Join-Path $local 'Obsidian\Obsidian.exe')
    ) 'launch flag'
    $apps['signal'] = New-KnownApp 'signal' 'Signal' 'chromium' 'Signal' @(
        (Join-Path $local 'Programs\signal-desktop\Signal.exe')
    ) 'launch flag'
    $apps['brave'] = New-KnownApp 'brave' 'Brave' 'chromium' 'brave' @(
        (Join-Path $pf 'BraveSoftware\Brave-Browser\Application\brave.exe')
        (Join-Path $pf86 'BraveSoftware\Brave-Browser\Application\brave.exe')
    ) 'launch flag'
    $apps['chrome'] = New-KnownApp 'chrome' 'Chrome' 'chromium' 'chrome' @(
        (Join-Path $pf 'Google\Chrome\Application\chrome.exe')
        (Join-Path $pf86 'Google\Chrome\Application\chrome.exe')
    ) 'launch flag'
    $apps['edge'] = New-KnownApp 'edge' 'Edge' 'chromium' 'msedge' @(
        (Join-Path $pf86 'Microsoft\Edge\Application\msedge.exe')
        (Join-Path $pf 'Microsoft\Edge\Application\msedge.exe')
    ) 'launch flag'

    $script:KnownAppsCache = $apps
    return ,$script:KnownAppsCache
}

function Get-AppPath {
    param($App)
    foreach ($p in $App.Paths) {
        if ($p -and (Test-Path -LiteralPath $p -PathType Leaf)) { return $p }
    }
    return $null
}

function Get-FoundApps {
    $result = @()
    $apps = Get-KnownApps
    foreach ($key in $apps.Keys) {
        $app = $apps[$key]
        $path = Get-AppPath $app
        if ($path) {
            $result += [pscustomobject]@{ App = $app; Path = $path }
        }
    }
    return $result
}

function Resolve-App {
    param([Parameter(Mandatory)][string]$Name)
    $trimmed = $Name.Trim().Trim('"')
    $apps = Get-KnownApps
    $key = $trimmed.ToLowerInvariant()
    if ($apps.Contains($key)) {
        $app = $apps[$key]
        return [pscustomobject]@{
            Key     = $app.Key
            Name    = $app.Name
            Kind    = $app.Kind
            Process = $app.Process
            Path    = (Get-AppPath $app)
            Note    = $app.Note
        }
    }
    if (Test-Path -LiteralPath $trimmed -PathType Leaf) {
        $full = (Resolve-Path -LiteralPath $trimmed).Path
        if ([IO.Path]::GetExtension($full).ToLowerInvariant() -ne '.exe') {
            throw "Not an .exe: $full"
        }
        $base = [IO.Path]::GetFileNameWithoutExtension($full)
        return [pscustomobject]@{
            Key     = 'custom'
            Name    = $base
            Kind    = 'chromium'
            Process = $base
            Path    = $full
            Note    = 'launch flag'
        }
    }
    throw "Unknown app '$Name'. Run '.\pixeldiet.ps1 list' to see detected apps, or pass a full path to an .exe."
}

# ---------------------------------------------------------------------------
# OpenCode Desktop settings
# ---------------------------------------------------------------------------

function Get-DefaultOpenCodeSettingsPath {
    return (Join-Path $env:APPDATA 'ai.opencode.desktop\opencode.settings')
}

function Get-OpenCodeSettingsPath {
    if ($SettingsFile) { return $SettingsFile }
    return (Get-DefaultOpenCodeSettingsPath)
}

function Test-OpenCodeRunning {
    return [bool](Get-Process -Name 'OpenCode' -ErrorAction SilentlyContinue)
}

function Get-NearestZoom {
    param([double]$Value)
    $best = $script:OpenCodeZoomLevels[0]
    foreach ($z in $script:OpenCodeZoomLevels) {
        $dz = [Math]::Abs($z - $Value)
        $db = [Math]::Abs($best - $Value)
        if ($dz -lt $db -or ($dz -eq $db -and $z -lt $best)) { $best = $z }
    }
    return [double]$best
}

function Set-OpenCodeZoom {
    param(
        [double]$Zoom,
        [Parameter(Mandatory)][string]$Path,
        [switch]$DryRun,
        [switch]$AllowRunning
    )
    $defaultPath = Get-DefaultOpenCodeSettingsPath
    if (-not $DryRun -and -not $AllowRunning -and ($Path -eq $defaultPath) -and (Test-OpenCodeRunning)) {
        throw ("OpenCode Desktop is running. Quit it completely, then run this again.`n" +
               "OpenCode keeps settings in memory and can overwrite the file when it exits.`n" +
               "In a hurry? Press Ctrl+- inside OpenCode to zoom out right now.")
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw ("OpenCode settings not found: $Path`n" +
               "Start OpenCode Desktop once so it creates the file, then try again.")
    }

    $raw = [IO.File]::ReadAllText($Path)
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $value = Format-Scale $Zoom
    $pattern = '("zoomLevel"\s*:\s*)([0-9]+(?:\.[0-9]+)?)'
    $m = [regex]::Match($raw, $pattern)
    $old = $null

    if ($m.Success) {
        $old = [double]::Parse($m.Groups[2].Value, $inv)
        if ([Math]::Abs($old - $Zoom) -lt 0.0001) {
            return [pscustomobject]@{ Changed = $false; Old = $old; New = $Zoom; Path = $Path }
        }
        $newRaw = $raw.Substring(0, $m.Index) + $m.Groups[1].Value + $value + $raw.Substring($m.Index + $m.Length)
    } else {
        $last = $raw.LastIndexOf('}')
        if ($last -lt 0) { throw "OpenCode settings do not look like JSON: $Path" }
        $nl = "`n"
        if ($raw.Contains("`r`n")) { $nl = "`r`n" }
        $before = $raw.Substring(0, $last).TrimEnd()
        $hasProps = -not ($before -match '^\s*\{\s*$')
        $needsComma = ($hasProps -and -not $before.EndsWith(','))
        $sep = ''
        if ($needsComma) { $sep = ',' }
        $newRaw = $before + $sep + $nl + "`t`"zoomLevel`": $value" + $nl + $raw.Substring($last)
    }

    try {
        $null = $newRaw | ConvertFrom-Json
    } catch {
        throw "Refusing to write: the result would not be valid JSON ($Path)."
    }

    if (-not $DryRun) {
        $backup = "$Path.pixeldiet.bak"
        if (-not (Test-Path -LiteralPath $backup)) {
            Copy-Item -LiteralPath $Path -Destination $backup
        }
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [IO.File]::WriteAllText($Path, $newRaw, $utf8NoBom)
    }
    return [pscustomobject]@{ Changed = $true; Old = $old; New = $Zoom; Path = $Path }
}

function Set-OpenCodeScale {
    param([double]$UiScale, [switch]$DryRun, [switch]$NoHint)
    $zoom = Get-NearestZoom $UiScale
    $path = Get-OpenCodeSettingsPath
    $customFile = [bool]$SettingsFile
    $result = Set-OpenCodeZoom -Zoom $zoom -Path $path -DryRun:$DryRun -AllowRunning:$customFile

    $oldText = 'unset'
    if ($null -ne $result.Old) { $oldText = Format-Scale ([double]$result.Old) }
    $newText = Format-Scale $zoom

    if ($result.Changed) {
        if ($DryRun) { Write-Info "Would set OpenCode zoomLevel: $oldText -> $newText" }
        else { Write-Ok "OpenCode zoomLevel: $oldText -> $newText" }
    } else {
        Write-Ok "OpenCode zoomLevel is already $newText."
    }

    if (-not $NoHint) {
        if ($DryRun -and -not $customFile -and (Test-OpenCodeRunning)) {
            Write-Warn 'OpenCode is running. Quit it before applying this.'
        }
        Write-Info 'OpenCode applies zoom at startup. Restart it to see the change.'
    }
    return $result
}

function Restore-OpenCode {
    param([string]$Path, [switch]$DryRun, [switch]$AllowRunning)
    $defaultPath = Get-DefaultOpenCodeSettingsPath
    if (-not $DryRun -and -not $AllowRunning -and ($Path -eq $defaultPath) -and (Test-OpenCodeRunning)) {
        throw ("OpenCode Desktop is running. Quit it completely, then restore.`n" +
               "OpenCode keeps settings in memory and can overwrite the file when it exits.")
    }
    $backup = "$Path.pixeldiet.bak"
    if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) {
        throw "No PixelDiet backup found at $backup"
    }
    if ($DryRun) {
        Write-Info "Would restore OpenCode settings from $backup"
        return
    }
    Copy-Item -LiteralPath $backup -Destination $Path -Force
    Write-Ok "Restored OpenCode settings from $backup"
    Write-Info 'Restart OpenCode Desktop to apply.'
}

# ---------------------------------------------------------------------------
# Launching and shortcuts
# ---------------------------------------------------------------------------

function Start-ScaledApp {
    param([pscustomobject]$App, [double]$UiScale, [switch]$DryRun)
    if (-not $App.Path) {
        throw "$($App.Name) was not found on this PC. Run '.\pixeldiet.ps1 list' to see what is installed."
    }

    if ($App.Kind -eq 'opencode') {
        if ((Test-OpenCodeRunning) -and -not $DryRun) {
            throw ("OpenCode Desktop is running. Quit it completely first so the new zoom can apply.`n" +
                   "In a hurry? Press Ctrl+- inside OpenCode to zoom out right now.")
        }
        $null = Set-OpenCodeScale -UiScale $UiScale -DryRun:$DryRun -NoHint
        if ($DryRun) {
            Write-Info "Would launch: $($App.Path)"
            return
        }
        Start-Process -FilePath $App.Path | Out-Null
        $zoom = Get-NearestZoom $UiScale
        Write-Ok "Launched $($App.Name) at $(Get-ScalePercent $zoom)% zoom."
        return
    }

    if (Get-Process -Name $App.Process -ErrorAction SilentlyContinue) {
        Write-Warn "$($App.Name) is already running. Quit it fully first, or the scale flag may be ignored."
    }

    $argString = "--force-device-scale-factor=$(Format-Scale $UiScale)"
    if ($DryRun) {
        Write-Info ("Would run: {0} {1}" -f $App.Path, $argString)
        return
    }
    Start-Process -FilePath $App.Path -ArgumentList $argString | Out-Null
    Write-Ok "Launched $($App.Name) at $(Get-ScalePercent $UiScale)% UI scale."
}

function New-AppShortcut {
    param([pscustomobject]$App, [double]$UiScale, [string]$Dir, [switch]$DryRun)
    if (-not $App.Path) {
        throw "$($App.Name) was not found on this PC."
    }
    if ($App.Kind -eq 'opencode') {
        throw "OpenCode keeps its zoom in its settings, not in a shortcut. Use '.\pixeldiet.ps1 opencode -Scale $(Format-Scale $UiScale)' instead."
    }

    $s = Format-Scale $UiScale
    $pct = Get-ScalePercent $UiScale
    $argString = "--force-device-scale-factor=$s"
    if (-not $Dir) { $Dir = [Environment]::GetFolderPath('Desktop') }
    $lnkPath = Join-Path $Dir "PixelDiet - $($App.Name) ($pct%).lnk"

    if ($DryRun) {
        Write-Info "Would create shortcut: $lnkPath"
        Write-Info "  target: $($App.Path) $argString"
        return
    }
    if (-not (Test-Path -LiteralPath $Dir)) {
        $null = New-Item -ItemType Directory -Path $Dir -Force
    }
    $ws = New-Object -ComObject WScript.Shell
    $sc = $ws.CreateShortcut($lnkPath)
    $sc.TargetPath = $App.Path
    $sc.Arguments = $argString
    $sc.WorkingDirectory = Split-Path -Parent $App.Path
    $sc.IconLocation = "$($App.Path),0"
    $sc.Description = "Launch $($App.Name) at $pct% UI scale (PixelDiet)"
    $sc.Save()
    Write-Ok "Created shortcut: $lnkPath"
}

# ---------------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------------

function Invoke-List {
    $apps = Get-KnownApps
    Write-Host ''
    Write-Host "  PixelDiet $($script:Version) - apps on this PC" -ForegroundColor White
    Write-Host ''
    Write-Host ("  {0,-18} {1,-8} {2,-14} {3}" -f 'APP', 'STATUS', 'SCALES VIA', 'PATH') -ForegroundColor DarkGray
    foreach ($key in $apps.Keys) {
        $app = $apps[$key]
        $path = Get-AppPath $app
        $found = $null -ne $path
        $status = 'missing'
        $statusColor = 'DarkGray'
        if ($found) {
            $status = 'found'
            $statusColor = 'Green'
        }
        $mechanism = 'launch flag'
        if ($app.Kind -eq 'opencode') { $mechanism = 'built-in zoom' }
        Write-Host ("  {0,-18} " -f $app.Name) -NoNewline -ForegroundColor White
        Write-Host ("{0,-8} " -f $status) -NoNewline -ForegroundColor $statusColor
        Write-Host ("{0,-14} " -f $mechanism) -NoNewline -ForegroundColor DarkGray
        $shown = '-'
        if ($found) { $shown = $path }
        Write-Host $shown -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Host '  Launch at a smaller scale:' -ForegroundColor Gray
    Write-Host '    .\pixeldiet.ps1 launch <app> -Scale 0.8' -ForegroundColor DarkGray
    Write-Host '    .\pixeldiet.ps1 launch "C:\Path\App.exe" -Scale 0.8' -ForegroundColor DarkGray
    Write-Host ''
    Write-Host '  OpenCode Desktop has built-in zoom steps: 90 80 75 67 50%' -ForegroundColor DarkGray
    Write-Host '    .\pixeldiet.ps1 opencode -Scale 0.67   (quit OpenCode first)' -ForegroundColor DarkGray
    Write-Host ''
}

function Invoke-Help {
    Write-Banner
    $text = @'
  USAGE
    .\pixeldiet.ps1 [command] [app|path] [options]

  COMMANDS
    menu                  Interactive picker (default)
    list                  Show detected apps and how each one scales
    launch <app|path>     Launch an Electron/Chromium app at a custom scale
    opencode              Set OpenCode Desktop's built-in zoom (quit it first)
    shortcut <app|path>   Create a desktop shortcut with the scale baked in
    restore opencode      Restore OpenCode settings from PixelDiet's backup
    help                  Show this help
    version               Show the version

  OPTIONS
    -Scale <n>            UI scale: 0.5-2.0, 50-200, or 80% (default 0.8)
    -DryRun               Show what would happen; change nothing
    -OutputDir <path>     Where shortcuts go (default: Desktop)
    -SettingsFile <path>  Advanced: use a different OpenCode settings file

  EXAMPLES
    .\pixeldiet.ps1
    .\pixeldiet.ps1 list
    .\pixeldiet.ps1 launch brave -Scale 0.75
    .\pixeldiet.ps1 opencode -Scale 0.67
    .\pixeldiet.ps1 shortcut discord -Scale 0.8

  OpenCode's built-in zoom steps: 90 80 75 67 50%
'@
    foreach ($line in ($text -split "`r?`n")) {
        if ($line -match '^  [A-Z ]+$') {
            Write-Host $line -ForegroundColor Cyan
        } elseif ($line -match '^\s{4}\S') {
            Write-Host $line -ForegroundColor Gray
        } else {
            Write-Host $line -ForegroundColor DarkGray
        }
    }
    Write-Host ''
}

function Show-Menu {
    Write-Banner
    $found = @(Get-FoundApps)
    if ($found.Count -eq 0) {
        Write-Warn 'No known apps detected on this PC.'
        Write-Host ''
        Write-Host '  You can still launch any Electron/Chromium .exe:' -ForegroundColor Gray
        Write-Host '    .\pixeldiet.ps1 launch "C:\Path\App.exe" -Scale 0.8' -ForegroundColor DarkGray
        Write-Host ''
        return
    }

    Write-Host '  Pick an app' -ForegroundColor White
    Write-Host ''
    for ($i = 0; $i -lt $found.Count; $i++) {
        $item = $found[$i].App
        Write-Host ("  {0}  " -f ($i + 1)) -NoNewline -ForegroundColor Cyan
        Write-Host ("{0,-18}" -f $item.Name) -NoNewline -ForegroundColor White
        Write-Host $item.Note -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Host '  Type a number, or a path to any Electron/Chromium .exe.' -ForegroundColor DarkGray
    Write-Host ''
    $choice = (Read-Host '  App').Trim()
    if (-not $choice) { Write-Info 'Cancelled.'; return }

    $app = $null
    if ($choice -match '^\d+$') {
        $n = [int]$choice
        if ($n -lt 1 -or $n -gt $found.Count) {
            Write-Warn "Pick a number from 1 to $($found.Count)."
            return
        }
        $app = $found[$n - 1].App
    } else {
        $app = Resolve-App $choice
    }

    Write-Host ''
    Write-Host '  Pick a scale' -ForegroundColor White
    Write-Host ''
    Write-Host '  1  90%  ' -NoNewline -ForegroundColor Cyan; Write-Host 'a little more room' -ForegroundColor Gray
    Write-Host '  2  80%  ' -NoNewline -ForegroundColor Cyan; Write-Host 'recommended for 720p' -ForegroundColor Gray
    Write-Host '  3  75%  ' -NoNewline -ForegroundColor Cyan; Write-Host 'small but sharp' -ForegroundColor Gray
    Write-Host '  4  67%  ' -NoNewline -ForegroundColor Cyan; Write-Host 'tiny' -ForegroundColor Gray
    Write-Host '  5  50%  ' -NoNewline -ForegroundColor Cyan; Write-Host 'microscope' -ForegroundColor Gray
    Write-Host ''
    $scaleText = (Read-Host '  Scale (1-5, or type one like 0.8) [2]').Trim()
    $uiScale = 0.8
    switch ($scaleText) {
        ''  { $uiScale = 0.8 }
        '1' { $uiScale = 0.9 }
        '2' { $uiScale = 0.8 }
        '3' { $uiScale = 0.75 }
        '4' { $uiScale = 0.67 }
        '5' { $uiScale = 0.5 }
        default { $uiScale = ConvertTo-Scale $scaleText }
    }
    Write-Host ''

    if ($app.Kind -eq 'opencode') {
        if (Test-OpenCodeRunning) {
            Write-Warn 'OpenCode Desktop is running. Quit it first, then run PixelDiet again.'
            Write-Host ''
            Write-Host '  In a hurry? Press Ctrl+- inside OpenCode to zoom out right now.' -ForegroundColor DarkGray
            Write-Host ''
            return
        }
        $launch = (Read-Host '  Launch OpenCode Desktop now? [Y/n]').Trim()
        $doLaunch = -not ($launch -match '^(n|no)$')
        $null = Set-OpenCodeScale -UiScale $uiScale -NoHint:$doLaunch
        if ($doLaunch) {
            Start-Process -FilePath $app.Path | Out-Null
            $zoom = Get-NearestZoom $uiScale
            Write-Ok "Launched $($app.Name) at $(Get-ScalePercent $zoom)% zoom."
        } else {
            Write-Info 'Start OpenCode when you are ready; the zoom is saved.'
        }
        Write-Host ''
        return
    }

    $launch = (Read-Host '  Launch now? [Y/n]').Trim()
    if ($launch -notmatch '^(n|no)$') {
        Start-ScaledApp -App $app -UiScale $uiScale
    }
    Write-Host ''
    $mk = (Read-Host '  Create a desktop shortcut? [y/N]').Trim()
    if ($mk -match '^(y|yes)$') {
        New-AppShortcut -App $app -UiScale $uiScale -Dir $OutputDir
    }
    Write-Host ''
}

function Invoke-Main {
    $act = $Action.Trim().ToLowerInvariant()
    switch ($act) {
        'menu' { Show-Menu; return }
        'list' { Invoke-List; return }
        'launch' {
            if (-not $Target) { throw 'launch needs an app or path. Example: .\pixeldiet.ps1 launch brave -Scale 0.75' }
            $app = Resolve-App $Target
            $s = ConvertTo-Scale $Scale
            Start-ScaledApp -App $app -UiScale $s -DryRun:$DryRun
            return
        }
        'opencode' {
            $s = ConvertTo-Scale $Scale
            $null = Set-OpenCodeScale -UiScale $s -DryRun:$DryRun
            return
        }
        'shortcut' {
            if (-not $Target) { throw 'shortcut needs an app or path. Example: .\pixeldiet.ps1 shortcut discord -Scale 0.8' }
            $app = Resolve-App $Target
            $s = ConvertTo-Scale $Scale
            New-AppShortcut -App $app -UiScale $s -Dir $OutputDir -DryRun:$DryRun
            return
        }
        'restore' {
            $what = 'opencode'
            if ($Target) { $what = $Target.Trim().ToLowerInvariant() }
            if ($what -ne 'opencode') { throw "Only 'restore opencode' is supported." }
            $path = Get-OpenCodeSettingsPath
            $customFile = [bool]$SettingsFile
            Restore-OpenCode -Path $path -DryRun:$DryRun -AllowRunning:$customFile
            return
        }
        'help' { Invoke-Help; return }
        'version' { Write-Host "PixelDiet $($script:Version)" -ForegroundColor Cyan; return }
        default { throw "Unknown command '$Action'. Run '.\pixeldiet.ps1 help' for usage." }
    }
}

try {
    Invoke-Main
    exit 0
} catch {
    Write-Host ''
    Write-Fail $_.Exception.Message
    Write-Host ''
    exit 1
}
