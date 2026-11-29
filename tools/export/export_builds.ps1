<#
.SYNOPSIS
    Exports Arena builds with the game version in their file names.

.DESCRIPTION
    Reads the version from project.godot (application/config/version) and
    exports the chosen presets into builds/<version>/:

        Arena-<version>-windows.exe             Windows client
        Arena-<version>-macos.zip               macOS client (Arena.app inside)
        ArenaServer-<version>-windows.exe       Windows dedicated server
          (+ ArenaServer-<version>-windows.console.exe, shows the log)
        arena_server-<version>-linux.x86_64     Linux dedicated server (Hetzner)

    Debug builds (-DebugBuild) go to builds/<version>-debug/ with "-debug" in
    the names; they connect to 127.0.0.1 instead of the hosted server.

    Godot is found through the GODOT_BIN environment variable or -Godot. Set it
    once (PowerShell):
        [Environment]::SetEnvironmentVariable("GODOT_BIN", "C:\path\to\Godot_v4.7.2-stable_win64_console.exe", "User")

.EXAMPLE
    .\tools\export\export_builds.ps1
    Exports all four builds.

.EXAMPLE
    .\tools\export\export_builds.ps1 -Targets windows,macos
    Exports only the clients.

.EXAMPLE
    .\tools\export\export_builds.ps1 -Targets linux-server
    Exports only the Linux server, e.g. before deploying to Hetzner.
#>
param(
    [ValidateSet("windows", "macos", "windows-server", "linux-server")]
    [string[]]$Targets = @("windows", "macos", "windows-server", "linux-server"),
    [switch]$DebugBuild,
    [string]$Godot = $env:GODOT_BIN
)

$ErrorActionPreference = "Stop"
$projectDir = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path

if (-not $Godot -or -not (Test-Path $Godot)) {
    throw "Godot not found. Set the GODOT_BIN environment variable to the Godot executable (the _console.exe one), or pass -Godot <path>."
}

$versionMatch = Select-String -Path (Join-Path $projectDir "project.godot") -Pattern '^config/version="([^"]+)"'
if (-not $versionMatch) {
    throw "No application/config/version in project.godot. Set it in Project Settings > Application > Config > Version."
}
$version = $versionMatch.Matches[0].Groups[1].Value

$suffix = if ($DebugBuild) { "-debug" } else { "" }
$exportMode = if ($DebugBuild) { "--export-debug" } else { "--export-release" }
$outDir = Join-Path $projectDir "builds\$version$suffix"

$allTargets = [ordered]@{
    "windows"        = @{ Preset = "Windows Desktop"; File = "Arena-$version-windows$suffix.exe"; Client = $true }
    "macos"          = @{ Preset = "macOS"; File = "Arena-$version-macos$suffix.zip"; Client = $true }
    "windows-server" = @{ Preset = "Windows Server"; File = "ArenaServer-$version-windows$suffix.exe"; Client = $false }
    "linux-server"   = @{ Preset = "Linux Server"; File = "arena_server-$version-linux$suffix.x86_64"; Client = $false }
}

# Release clients connect to the hosted server from the git-ignored network_local.cfg.
$exportsClients = $Targets | Where-Object { $allTargets[$_].Client }
if ($exportsClients -and -not $DebugBuild -and -not (Test-Path (Join-Path $projectDir "network_local.cfg"))) {
    Write-Warning "network_local.cfg is missing: release clients will connect to 127.0.0.1. Copy network_local.example.cfg to network_local.cfg and set the server address."
}

New-Item -ItemType Directory -Force -Path $outDir | Out-Null
Write-Host "Exporting Arena $version$suffix to $outDir" -ForegroundColor Cyan

$failed = @()
foreach ($name in $allTargets.Keys) {
    if ($Targets -notcontains $name) { continue }
    $target = $allTargets[$name]
    $outFile = Join-Path $outDir $target.File
    $log = Join-Path $outDir "export-$name.log"
    Write-Host ("  {0,-15} {1}" -f $name, $target.File) -NoNewline

    if (Test-Path $outFile) { Remove-Item $outFile -Force }
    $arguments = @("--headless", "--path", "`"$projectDir`"", $exportMode, "`"$($target.Preset)`"", "`"$outFile`"")
    $process = Start-Process -FilePath $Godot -ArgumentList $arguments -NoNewWindow -Wait -PassThru `
        -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    Get-Content "$log.err" -ErrorAction SilentlyContinue | Add-Content $log
    Remove-Item "$log.err" -ErrorAction SilentlyContinue

    if (Test-Path $outFile) {
        $sizeMb = [math]::Round((Get-Item $outFile).Length / 1MB)
        Write-Host ("  OK ({0} MB)" -f $sizeMb) -ForegroundColor Green
    } else {
        Write-Host "  FAILED (exit code $($process.ExitCode), see $log)" -ForegroundColor Red
        $failed += $name
    }
}

if ($failed) {
    throw "Export failed for: $($failed -join ', ')"
}
Write-Host "Done. Logs: $outDir\export-*.log" -ForegroundColor Cyan
