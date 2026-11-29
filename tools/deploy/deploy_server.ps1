<#
.SYNOPSIS
    Uploads the Linux dedicated server build to the hosted server and restarts it.

.DESCRIPTION
    Takes builds/<version>/arena_server-<version>-linux.x86_64 (made by
    tools/export/export_builds.ps1), uploads it next to the running server,
    swaps it in, restarts the arena service and prints the service log.

    Defaults:
      -Version  application/config/version from project.godot
      -Server   root@<release_server_address from network_local.cfg>

    If your SSH key has a passphrase, SSH asks for it twice (upload, restart).
    See docs/server-operations.md for the server layout.

.EXAMPLE
    .\tools\deploy\deploy_server.ps1

.EXAMPLE
    .\tools\deploy\deploy_server.ps1 -Version 0.2.0 -Server arena
    Deploys 0.2.0 using the "arena" alias from ~/.ssh/config.
#>
param(
    [string]$Version,
    [string]$Server
)

$ErrorActionPreference = "Stop"
$projectDir = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path

if (-not $Version) {
    $match = Select-String -Path (Join-Path $projectDir "project.godot") -Pattern '^config/version="([^"]+)"'
    if (-not $match) { throw "No application/config/version in project.godot; pass -Version." }
    $Version = $match.Matches[0].Groups[1].Value
}

if (-not $Server) {
    $localConfig = Join-Path $projectDir "network_local.cfg"
    $match = if (Test-Path $localConfig) { Select-String -Path $localConfig -Pattern '^\s*release_server_address\s*=\s*"([^"]+)"' }
    if (-not $match) { throw "No release_server_address in network_local.cfg; pass -Server root@<ip>." }
    $Server = "root@" + $match.Matches[0].Groups[1].Value
}

$build = Join-Path $projectDir "builds\$Version\arena_server-$Version-linux.x86_64"
if (-not (Test-Path $build)) {
    throw "Build not found: $build`nExport it first: .\tools\export\export_builds.ps1 -Targets linux-server"
}

Write-Host "Deploying Arena $Version to $Server" -ForegroundColor Cyan
Write-Host "1/2 Uploading $([math]::Round((Get-Item $build).Length / 1MB)) MB..." -ForegroundColor Cyan
scp -o StrictHostKeyChecking=accept-new "$build" "${Server}:/opt/arena/arena_server.x86_64.new"
if ($LASTEXITCODE -ne 0) { throw "Upload failed (scp exit code $LASTEXITCODE)." }

Write-Host "2/2 Swapping in the new build and restarting the service..." -ForegroundColor Cyan
$remote = "set -e; cd /opt/arena; mv arena_server.x86_64.new arena_server.x86_64; chmod +x arena_server.x86_64; chown arena:arena arena_server.x86_64; systemctl restart arena; sleep 3; echo; echo Service: `$(systemctl is-active arena); echo; journalctl -u arena -n 15 --no-pager"
ssh "$Server" $remote
if ($LASTEXITCODE -ne 0) { throw "Restart failed (ssh exit code $LASTEXITCODE)." }

Write-Host "Done: Arena $Version is deployed." -ForegroundColor Green
