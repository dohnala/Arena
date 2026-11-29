# Arena server: operations runbook

Everything needed to work with the live Arena dedicated server on Hetzner:
logging in, where things are, how the service runs, deploying, logs and
troubleshooting. For why this setup was chosen and how it was created, see
[hosting-hetzner.md](hosting-hetzner.md).

> The server's IP address is not stored in this repo. It's in the Hetzner Cloud
> Console (server `arena-ubuntu-1gb` → IPv4), in your local, git-ignored
> `network_local.cfg` (see [Clients](#clients)), and in the `arena` SSH alias
> below once you set it up.

## Quick reference

Run in PowerShell in the project folder. Replace `SERVER_IP` with the server's
IPv4, or use `arena` instead of `root@SERVER_IP` once the
[SSH shortcut](#shortcut-ssh-arena) is set up.

| Task | Command |
|---|---|
| **Export all builds** (Windows + macOS clients, Windows + Linux servers) | `.\tools\export\export_builds.ps1` |
| Export only the Linux server | `.\tools\export\export_builds.ps1 -Targets linux-server` |
| **Deploy the server to Hetzner** (upload, swap in, restart, show log) | `.\tools\deploy\deploy_server.ps1` |
| **Restart the server** | `ssh root@SERVER_IP systemctl restart arena` |
| Is it running? | `ssh root@SERVER_IP systemctl status arena --no-pager` |
| **View the log live** (Ctrl+C stops watching, the server keeps running) | `ssh -t root@SERVER_IP journalctl -u arena -f` |
| Last 100 log lines | `ssh root@SERVER_IP journalctl -u arena -n 100 --no-pager` |
| Log since a time | `ssh root@SERVER_IP journalctl -u arena --since 17:00 --no-pager` |

- **Builds land in `builds/<version>/`** (see [Versioned builds](#versioned-builds));
  the export script needs the `GODOT_BIN` environment variable once.
- **Deploying exports nothing:** run the export first. The deploy script reads the
  version from the project and the server address from `network_local.cfg`.
- **Every SSH command asks for your key passphrase** (deploying asks twice). Type
  it within about 2 minutes, or the server closes the connection ("Connection
  closed by … port 22"). To type it only once per Windows session, load the key
  into the SSH agent. Enabling the agent needs an administrator PowerShell, once:

  ```powershell
  Get-Service ssh-agent | Set-Service -StartupType Automatic; Start-Service ssh-agent
  ```

  Then, in a normal PowerShell, each time after logging in to Windows:

  ```powershell
  ssh-add $env:USERPROFILE\.ssh\id_rsa
  ```

## Server facts

| | |
|---|---|
| Provider | Hetzner Cloud, project `arena`, server `arena-ubuntu-1gb` |
| Plan | CPX02: 1 vCPU (AMD, x86_64), 1 GB RAM, 20 GB disk |
| OS | Ubuntu 24.04 |
| Network | Public IPv4 + IPv6, no private network |
| Firewall | Hetzner Cloud Firewall `arena`: inbound TCP 22 (SSH), UDP 7777 (game), ICMP |
| Billing | Hourly, capped at the monthly price; billed while the server **exists**, even powered off |
| Game port | UDP 7777 |
| Max players | 3 (project setting `arena/network/max_players`) |
| Lobbies | One lobby per server process. The first player creates it; it closes when the last player leaves. The empty arena then **stays loaded** until the next lobby replaces it. Unloading it right away caused a Godot `tree_exiting` error on Linux (see `multiplayer/server/dedicated_server.gd`). |

## Logging in

You log in as `root` with your SSH key (`C:\Users\dohna\.ssh\id_rsa`). Password
login is disabled.

```powershell
ssh root@SERVER_IP
```

### Shortcut: `ssh arena`

Add this to `C:\Users\dohna\.ssh\config` (create the file if it doesn't exist),
with the real IP in place of `SERVER_IP`:

```
Host arena
    HostName SERVER_IP
    User root
    IdentityFile ~/.ssh/id_rsa
```

After that, `ssh arena` logs in, and `scp file arena:/opt/arena/` copies files.
All commands below use this alias.

If the server is ever recreated, it gets a new IP and a new host key: update
`HostName`, and remove the old entry with `ssh-keygen -R SERVER_IP` if SSH warns
about a changed host identification.

## What's on the server

| Item | Value | Notes |
|---|---|---|
| Service user | `arena` | System user, no password, no login shell. The game runs as this user, not as root. |
| Game directory | `/opt/arena` | Owned by `arena`. Holds the server build. |
| Server binary | `/opt/arena/arena_server.x86_64` | Linux x86_64 dedicated-server export of the project. |
| Service | `arena.service` | `/etc/systemd/system/arena.service` |
| Godot logs | `/home/arena/.local/share/godot/app_userdata/Arena/logs/` | `godot.log` plus older rotated logs. |
| Service logs | systemd journal | `journalctl -u arena` (same output as the console). |
| Updates | `unattended-upgrades` | Ubuntu security updates install automatically. |

### The service

`/etc/systemd/system/arena.service`:

```ini
[Unit]
Description=Arena dedicated game server
After=network-online.target
Wants=network-online.target

[Service]
User=arena
Group=arena
WorkingDirectory=/opt/arena
ExecStart=/opt/arena/arena_server.x86_64 --headless
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
```

- **Enabled:** starts automatically when the server boots.
- **`Restart=always`:** if the game server crashes or exits, systemd starts it
  again after 3 seconds.
- **Options:** add them to `ExecStart`, e.g.
  `ExecStart=/opt/arena/arena_server.x86_64 --headless --port=7777 --max-players=3`.
  Afterwards run `systemctl daemon-reload && systemctl restart arena`.

## Everyday commands

Run on the server (`ssh arena` first), or from your PC by prefixing
`ssh arena "…"`.

| Task | Command |
|---|---|
| Is it running? | `systemctl status arena --no-pager` |
| Follow the log live | `journalctl -u arena -f` (Ctrl+C to stop watching) |
| Last 100 log lines | `journalctl -u arena -n 100 --no-pager` |
| Log since today | `journalctl -u arena --since today --no-pager` |
| Restart | `systemctl restart arena` |
| Stop | `systemctl stop arena` |
| Start | `systemctl start arena` |
| Don't start on boot | `systemctl disable arena` (`enable` to undo) |
| Is the port open? | `ss -ulpn \| grep 7777` |
| Memory / CPU | `top -p $(pidof arena_server.x86_64)` (q to quit) |
| Disk space | `df -h /` |
| Reboot the machine | `reboot` |

A healthy start in the log looks like:

```
[App] Starting as dedicated server
[Network] Server listening on port 7777 via ENet (max 3 players)
[Server] Ready. ...
```

## Versioned builds

`tools/export/export_builds.ps1` exports builds with the game version
(Project Settings → Application → Config → Version) in their names, into
`builds/<version>/`:

| File | What |
|---|---|
| `Arena-<version>-windows.exe` | Windows client (send to friends) |
| `Arena-<version>-macos.zip` | macOS client (send to friends) |
| `ArenaServer-<version>-windows.exe` | Windows dedicated server (+ `.console.exe` to see the log) |
| `arena_server-<version>-linux.x86_64` | Linux dedicated server (Hetzner) |

The version also appears in the Windows file properties (Details tab), in the
macOS app info, on the connection screen, and as the first log line
(`[App] Arena v0.1.0 · protocol 1, starting as …`).

**One-time setup:** tell the script where Godot is, then open a new terminal:

```powershell
[Environment]::SetEnvironmentVariable("GODOT_BIN", "C:\Users\dohna\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe", "User")
```

**Usage** (in the project folder):

```powershell
.\tools\export\export_builds.ps1
```

Exports all four builds. To export only some, add `-Targets`:
`-Targets windows,macos` for the clients, `-Targets linux-server` for the
server. `-DebugBuild` makes debug builds in `builds/<version>-debug/`; those
connect to 127.0.0.1.

## Deploying a new server build

On your PC, in the project folder:

1. **Bump the version** for each build you share: Project Settings → Application →
   Config → Version (e.g. `0.1.0` → `0.2.0`). Clients and server must have the
   same game version and protocol version (`GameInfo.PROTOCOL_VERSION`), or
   clients are refused with "Version mismatch".
2. **Export** the server (and the clients for your friends):

   ```powershell
   .\tools\export\export_builds.ps1
   ```
3. **Upload and restart:**

   ```powershell
   .\tools\deploy\deploy_server.ps1
   ```

   It uploads `builds/<version>/arena_server-<version>-linux.x86_64` (version
   from project.godot) to `root@<release_server_address from network_local.cfg>`,
   swaps it in, restarts the service and prints the status and log. Your SSH key
   passphrase is asked twice (upload, restart). Options: `-Version 0.2.0`,
   `-Server arena` (an SSH alias) or `-Server root@<ip>`.

   On the server the file is always called `arena_server.x86_64`, so the service
   doesn't change. It's uploaded under a temporary name and renamed afterwards, so
   the running server is never replaced by a half-uploaded file.

   The same by hand:

   ```powershell
   $v = "0.1.0"
   scp "builds/$v/arena_server-$v-linux.x86_64" arena:/opt/arena/arena_server.x86_64.new
   ssh arena "cd /opt/arena && mv arena_server.x86_64.new arena_server.x86_64 && chmod +x arena_server.x86_64 && chown arena:arena arena_server.x86_64 && systemctl restart arena"
   ```
4. **Check** the version that's running:
   `ssh arena "journalctl -u arena -n 20 --no-pager"`. The first line after the
   restart shows `[App] Arena v<version> · protocol <n>, starting as dedicated server`.
   (Builds before the `flush_stdout_on_print` setting was enabled, i.e. the first
   0.1.0 deploy, show their log lines only late or when the service stops.)

Restarting disconnects everyone playing: their games return to the connection
screen and reconnect automatically.

## Clients

- Exported **release** clients connect to `release_server_address` from
  `network_local.cfg` in the project folder. The file is git-ignored (template:
  `network_local.example.cfg`), and the Windows Desktop and macOS export presets
  pack it into the client. Editor runs and debug exports use `127.0.0.1`.
- **On a new computer or a fresh clone,** the file is missing: copy the example
  and fill in the IP before exporting clients. Without it, release clients try
  `127.0.0.1`.
- Any client can be pointed at another address: `Arena.exe --address=SERVER_IP`,
  or on macOS `open Arena.app --args --address=SERVER_IP`.
- **macOS:** the app isn't signed. The first time, right-click `Arena.app` →
  **Open**, or run `xattr -cr Arena.app`.

## Troubleshooting

| Symptom | What to check |
|---|---|
| Client: "the server did not answer" | `systemctl status arena`; Hetzner firewall allows **UDP** 7777; client uses the right IP (`--address=`); `ss -ulpn \| grep 7777` |
| Client: "Version mismatch" | Server and clients exported from the same game and protocol version |
| Client: "The server is full" | Max 3 players; a crashed client counts until it times out (3–8 s) |
| Service keeps restarting | `journalctl -u arena -n 100 --no-pager` for the error |
| `status=203/EXEC` in the log | Binary missing or not executable: `ls -l /opt/arena`, `chmod +x` |
| SSH: "REMOTE HOST IDENTIFICATION HAS CHANGED" | Server was recreated: `ssh-keygen -R SERVER_IP` |
| SSH: "Permission denied (publickey)" | The `id_rsa.pub` key isn't on the server (only added at creation, or via `~/.ssh/authorized_keys`) |

## Costs and shutting down

- **Pausing to save money:** in the Hetzner console, take a **snapshot**, then
  **delete** the server. Next time, create a server from the snapshot: everything
  above (user, directory, service, build) is already there. The IPv4 address
  changes, so update `~/.ssh/config` and `network_local.cfg`, then re-export
  the clients.
- **Powering off** in the console does **not** stop billing.
- **Deleting for good:** delete the server, firewall and snapshots in the
  Hetzner console.

## How the server was set up

Run once as root after creating the server (Ubuntu 24.04). Kept here so the
setup can be repeated on a new server:

```bash
apt update && apt upgrade -y && apt install -y unattended-upgrades

useradd --system --create-home --shell /usr/sbin/nologin arena
mkdir -p /opt/arena
chown arena:arena /opt/arena

# then create /etc/systemd/system/arena.service (see "The service" above) and:
systemctl daemon-reload
systemctl enable arena
```
