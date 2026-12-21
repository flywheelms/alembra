# Installs or updates the Alembra Local Model Gateway for this user on
# Windows, and starts it when you sign in (a scheduled task). No
# administrator rights needed. (Linux and macOS: install.sh.)
#
#   irm https://alembra.org/local-model-gateway/install.ps1 | iex
#   & ([scriptblock]::Create((irm https://alembra.org/local-model-gateway/install.ps1))) -Uninstall
#
# Options:
#   -Uninstall    stop it and remove the Local Model Gateway
#                 (its settings, such as this computer's id, are kept)
#   -NoService    install only; start it yourself
#
# Environment:
#   ALEMBRA_LMG_PORT          port to listen on (default 4001, the app's default URL)
#   ALEMBRA_LMG_DOWNLOAD_URL  the archive to install, a URL or a file
#                             (default: the latest release)
#
# It listens on 127.0.0.1 only: nothing else on your network can reach it.

param([switch]$Uninstall, [switch]$NoService)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue' # Invoke-WebRequest is much faster without it.

$Repo = 'flywheelms/alembra'
$Name = 'alembra-local-model-gateway'
$Task = 'Alembra Local Model Gateway'
$Port = if ($env:ALEMBRA_LMG_PORT) { [int]$env:ALEMBRA_LMG_PORT } else { 4001 }
# The program; its settings, such as this computer's id, are kept in
# %APPDATA%\alembra\local-model-gateway.
$Dest = Join-Path $env:LOCALAPPDATA 'Alembra\local-model-gateway'
$Program = Join-Path $Dest "$Name.exe"
$Page = 'https://alembra.org/local-model-gateway/'

# Stops with [Message]. Never `exit`: run with `irm ... | iex`, that would
# close the user's PowerShell window. Run as a file, it exits with code 1.
function Fail([string]$Message) {
    throw "Error: $Message"
}

# Stops the scheduled task and any copy of the program running from $Dest.
function Stop-Gateway {
    Stop-ScheduledTask -TaskName $Task -ErrorAction SilentlyContinue
    Get-Process -Name $Name -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and $_.Path.StartsWith($Dest, [StringComparison]::OrdinalIgnoreCase) } |
        Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 500
}

function Test-Answers {
    try {
        Invoke-WebRequest -UseBasicParsing -TimeoutSec 2 "http://127.0.0.1:$Port/api/v1/device" | Out-Null
        return $true
    } catch {
        return $false
    }
}

# Copies [Source], a URL or a file, to [Target].
function Get-Download([string]$Source, [string]$Target) {
    if (Test-Path -LiteralPath $Source) {
        Copy-Item -LiteralPath $Source -Destination $Target
    } else {
        Invoke-WebRequest -UseBasicParsing $Source -OutFile $Target
    }
}

if ($Uninstall) {
    Stop-Gateway
    Unregister-ScheduledTask -TaskName $Task -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $Dest -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host 'The Local Model Gateway is removed.'
    return
}

# x64 Windows, or Windows on Arm, which runs x64 programs.
if ($env:PROCESSOR_ARCHITECTURE -notin @('AMD64', 'ARM64')) {
    Fail "$($env:PROCESSOR_ARCHITECTURE) is not supported; the Local Model Gateway is built for 64-bit Windows. See $Page"
}

$archive = "$Name-windows-x64.zip"
$url = if ($env:ALEMBRA_LMG_DOWNLOAD_URL) { $env:ALEMBRA_LMG_DOWNLOAD_URL } else { "https://github.com/$Repo/releases/latest/download/$archive" }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString())
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    Write-Host 'Downloading the Local Model Gateway...'
    try { Get-Download $url (Join-Path $tmp $archive) } catch { Fail "could not download $url" }
    try { Get-Download "$url.sha256" (Join-Path $tmp "$archive.sha256") } catch { Fail "could not download the checksum $url.sha256" }

    $expected = ((Get-Content -Raw (Join-Path $tmp "$archive.sha256")) -split '\s+')[0].ToLowerInvariant()
    $actual = (Get-FileHash -Algorithm SHA256 (Join-Path $tmp $archive)).Hash.ToLowerInvariant()
    if (-not $expected -or $expected -ne $actual) { Fail 'the download does not match its checksum; nothing was changed' }

    Expand-Archive -LiteralPath (Join-Path $tmp $archive) -DestinationPath (Join-Path $tmp 'unpacked')
    $unpacked = Join-Path $tmp "unpacked\$Name"
    $new = Join-Path $unpacked "$Name.exe"
    if (-not (Test-Path -LiteralPath $new)) { Fail "the archive has no $Name.exe program" }
    # It is a windowed program, so its output is read through a file.
    $out = Join-Path $tmp 'version.txt'
    $p = Start-Process -FilePath $new -ArgumentList '--version' -Wait -PassThru -NoNewWindow -RedirectStandardOutput $out
    $version = if (Test-Path $out) { (Get-Content -Raw $out).Trim() } else { '' }
    if ($p.ExitCode -ne 0 -or -not $version) { Fail 'the downloaded program does not run on this computer' }

    # Replace the old copy only now, with it stopped.
    Stop-Gateway
    New-Item -ItemType Directory -Force -Path (Split-Path $Dest) | Out-Null
    if (Test-Path -LiteralPath $Dest) { Remove-Item -LiteralPath $Dest -Recurse -Force }
    Move-Item -LiteralPath $unpacked -Destination $Dest
    Write-Host "Installed version $version in $Dest"
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

if ($NoService) {
    Write-Host "Start it with: & `"$Program`" --port $Port"
    return
}

# Starts when this user signs in, without a window, and again if it stops.
$action = New-ScheduledTaskAction -Execute $Program -Argument "--port $Port" -WorkingDirectory $Dest
$trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskName $Task -Action $action -Trigger $trigger -Settings $settings -Principal $principal `
    -Description "Lets Alembra use the Ollama models on this computer. $Page" -Force | Out-Null
Start-ScheduledTask -TaskName $Task

for ($i = 0; $i -lt 30; $i++) {
    if (Test-Answers) {
        Write-Host "The Local Model Gateway is running at http://127.0.0.1:$Port and starts when you sign in."
        Write-Host 'In Alembra, open the Local Device Doctor and choose Re-check.'
        return
    }
    Start-Sleep -Seconds 1
}
$log = Join-Path $env:APPDATA 'alembra\local-model-gateway\local-model-gateway.log'
Fail "it is installed but did not answer at http://127.0.0.1:$Port. See: $log"
