# Hosting the dedicated server on Hetzner

How to run the Arena dedicated server on a rented Linux server, so friends can
connect from anywhere without a public IP at home.

**The server now exists.** For day-to-day work with it (logging in, the `arena`
user, directories, the service, deploying, logs, troubleshooting), see
[server-operations.md](server-operations.md). This document explains the choice
and the original setup.

> Prices and availability checked on 2026-11-29 on hetzner.com. They change often
> (Hetzner raised cloud prices twice in 2026), so check the live site before ordering.

## 1. What we need

The Arena server is one small headless process:

Measured on 2026-11-29 (exported server, lobby open, 3 players connected):
**~80 MB RAM** and **~7 % of one CPU core**.

| Resource | Need |
|---|---|
| CPU | Well under one core (60 physics ticks per second, 3 players) |
| RAM | ~80 MB for the game server, plus ~300 MB for Ubuntu itself |
| Disk | ~150 MB for the build |
| Network | One UDP port (7777), a few KB/s per player |
| OS | Linux x86_64 (Godot exports a native Linux server build) |

**Any entry-level virtual server is plenty.** A physical dedicated server is
far more than this needs.

## 2. Hetzner options

### Cloud servers (virtual, recommended)

Shared vCPU plans, EUR per month excl. VAT, **IPv4 included**, 20 TB traffic in the EU:

| Plan | CPU | RAM | Disk | Price | Notes |
|---|---|---|---|---|---|
| **CPX02** | 1 vCPU (AMD) | 1 GB | 20 GB | **€5.49 (HEL1) – €6.49 (DE)** | ✅ Recommended: enough, and orderable when CX23 isn't |
| CX23 | 2 vCPU (Intel/AMD) | 4 GB | 40 GB | €5.99 | Equally good, more headroom; often unavailable |
| CAX11 | 2 vCPU (Arm) | 4 GB | 40 GB | €6.49 | Needs an Arm64 Linux build |
| CX33 | 4 vCPU | 8 GB | 80 GB | €8.99 | Only if you run several servers |

- **Billed hourly, capped at the monthly price.** A server costs money for every
  hour it *exists*, even powered off. Delete it to stop paying.
- **Free firewall** (Hetzner Cloud Firewall).
- **Locations:** Nuremberg / Falkenstein (Germany) are closest to the Czech Republic
  (~10–15 ms). Helsinki is cheaper for some plans but farther away.

⚠️ **Availability:** on 2026-11-29 every shared cloud plan on hetzner.com showed
*"This product is currently unavailable. Please check back later."* Check the
Cloud Console when ordering; availability can differ per location and changes
over time. If nothing is available, see [Alternatives](#10-alternatives).

### Dedicated servers (physical, not recommended for this)

A whole physical machine, managed through the Hetzner Robot panel. The cheapest
are used machines in the **Server Auction**, with prices around €40–80+ per month
depending on the day. That's 10× the cost for capacity we don't use, plus monthly
contracts and slower setup. Worth it later only for many simultaneous matches.

## 3. Recommended plan

1. **Cloud server CPX02 (or CX23 if available), Ubuntu 24.04, location Nuremberg
   or Falkenstein:** ~€6/month, or a few cents if you create it only for a test
   evening and delete it afterwards. Helsinki is €1 cheaper but adds ~20–30 ms of ping.
2. **Linux build:** export a Linux x86_64 dedicated server build of Arena.
3. **systemd** keeps the server running: it starts on boot and restarts after a crash.
4. **Hetzner Cloud Firewall:** allow only SSH (TCP 22) and the game (UDP 7777).
5. **Exported clients** (Windows, macOS) connect to the server's public IP; editor
   runs keep using 127.0.0.1.

## 4. Prepare the project (once)

These are project changes. They can be done in this repo before ordering the server.

1. **Install the Linux export templates.** Only Windows and macOS templates are
   installed right now. In Godot: **Editor → Manage Export Templates → Download and
   Install** (for 4.7.2).
2. **Add a "Linux Server" export preset:** platform Linux, *Export as dedicated
   server* (strip visuals), architecture x86_64, output
   `builds/linux-server/arena_server.x86_64`.
3. **Point release builds at the server, without putting the IP in git.** Copy
   `network_local.example.cfg` to `network_local.cfg` in the project folder and
   set `release_server_address` to the server's IP. The file is git-ignored, and
   the Windows Desktop and macOS presets pack it into exported clients.
   - Editor runs and debug exports keep `127.0.0.1`.
   - Release exports (Export Project with *Export With Debug* unticked) use the
     Hetzner IP.
   - Any client can still override it: `--address=…`.

## 5. Create the server on Hetzner

### 5.1 Account
1. Sign up at <https://accounts.hetzner.com/signUp> and complete verification
   (Hetzner may ask for ID or a payment check for new accounts).
2. Open the **Cloud Console** (<https://console.hetzner.cloud>) and create a
   project, e.g. `arena`.

### 5.2 SSH key (on your Windows PC)

```powershell
ssh-keygen -t ed25519 -C "arena-server"
```

Press Enter for the default path (`C:\Users\<you>\.ssh\id_ed25519`) and choose a
passphrase. Then print the **public** key and copy it:

```powershell
Get-Content $env:USERPROFILE\.ssh\id_ed25519.pub
```

In the Cloud Console: **Security → SSH keys → Add SSH key**, and paste it.

### 5.3 Firewall
**Firewalls → Create firewall**, name `arena`. Inbound rules:

| Protocol | Port | Source | Why |
|---|---|---|---|
| TCP | 22 | Your home IP (or Any while testing) | SSH |
| UDP | 7777 | Any | Game traffic |

Leave outbound open (the default).

### 5.4 Server
**Servers → Add server**:
- **Location:** Nuremberg or Falkenstein
- **Image:** Ubuntu 24.04
- **Type:** Shared vCPU → x86 (AMD) → **CPX02** (or Intel/AMD → CX23 if available)
- **Networking:** Public IPv4 + IPv6
- **SSH key:** the one from 5.2
- **Firewall:** `arena`
- **Name:** `arena-1`

Create it, then note its **IPv4 address** (below: `SERVER_IP`).

## 6. Set up the server (once)

(Hetzner's *Cloud config* field could do this automatically, but only when the
server is created; it can't be applied to an existing server. Doing it by hand
as below gives the same result.)

Connect from PowerShell:

```powershell
ssh root@SERVER_IP
```

On the server:

```bash
# Updates, and automatic security updates
apt update && apt upgrade -y
apt install -y unattended-upgrades
dpkg-reconfigure -f noninteractive unattended-upgrades

# A user without login rights that runs the game server
useradd --system --create-home --shell /usr/sbin/nologin arena
mkdir -p /opt/arena
chown arena:arena /opt/arena

# Key-only SSH (Hetzner already disables passwords when an SSH key is set; make sure)
sed -i 's/^#\?PasswordAuthentication .*/PasswordAuthentication no/' /etc/ssh/sshd_config
systemctl restart ssh
```

Create the service, `/etc/systemd/system/arena.service`:

```bash
cat > /etc/systemd/system/arena.service <<'EOF'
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
EOF
systemctl daemon-reload
systemctl enable arena
```

Port and player limit can be changed by adding options to `ExecStart`, e.g.
`--port=7777 --max-players=3`.

## 7. Deploy and update the server

On your PC, in the project folder:

1. Export the Linux server with the versioned export script (see
   [server-operations.md → Versioned builds](server-operations.md#versioned-builds)):
   `.\tools\export\export_builds.ps1 -Targets linux-server`. This writes
   `builds/<version>/arena_server-<version>-linux.x86_64`.
2. Upload it and restart the service:

```powershell
$v = "0.1.0"
scp "builds/$v/arena_server-$v-linux.x86_64" root@SERVER_IP:/opt/arena/arena_server.x86_64
ssh root@SERVER_IP "chmod +x /opt/arena/arena_server.x86_64 && chown arena:arena /opt/arena/* && systemctl restart arena"
```

3. Check it's running and watch the log:

```powershell
ssh root@SERVER_IP "systemctl status arena --no-pager"
ssh root@SERVER_IP "journalctl -u arena -f"
```

You should see `[Network] Server listening on port 7777`.

**Versions must match.** Clients with a different game or protocol version are
refused. After changing the game, export and upload the server **and** send
friends new clients. Bump the version (Project Settings → Application → Config →
Version) for each build you share.

## 8. Clients and testing

1. Export the clients in **release** mode so they use the Hetzner address:
   `.\tools\export\export_builds.ps1 -Targets windows,macos` →
   `Arena-<version>-windows.exe` and `Arena-<version>-macos.zip` in `builds/<version>/`.
2. **macOS:** the app isn't signed. Friends unzip it, then right-click
   `Arena.app` → **Open** the first time, or run `xattr -cr Arena.app`.
3. Start the game: the connection screen should go through *Connecting →
   Looking for a lobby → Creating / Joining* into the arena. The overlay shows the
   ping (expect ~10–40 ms within Central Europe).
4. Without re-exporting, any client can be pointed elsewhere: `Arena.exe --address=SERVER_IP`.

### Troubleshooting
| Symptom | Check |
|---|---|
| "The server did not answer" | `systemctl status arena`; firewall allows **UDP** 7777; client uses the right IP (`--address=`) |
| "Version mismatch" | Server and client exported from the same version |
| "The server is full" | Max 3 players by default (`--max-players=` in the service) |
| Service keeps restarting | `journalctl -u arena -n 100` for the error |

## 9. Costs and cleanup

- CPX02 ≈ **€6.49/month + VAT** in Germany (€5.49 in Helsinki) while the server exists. For occasional test
  evenings, create it before and **delete** it after; it's billed hourly
  (~€0.01/hour).
- To keep the setup between sessions cheaply: take a **snapshot**
  (€0.0143/GB/month, roughly €0.10–0.60/month here), delete the server, and create a
  new server from the snapshot next time. Note that the **IP changes** then,
  unless you pay for a Primary IP to keep it.
- Powering a server off doesn't stop billing; only deleting it does.

## 10. Alternatives

If Hetzner cloud plans stay unavailable, the steps above work the same on any
provider that offers an Ubuntu VPS with a public IPv4 and lets you open a UDP
port. Only section 5 (creating the server) differs. Compare a small EU-hosted
plan (1–2 vCPU, 1–2 GB RAM) from providers such as OVHcloud, netcup,
DigitalOcean, Vultr or Linode/Akamai, and check that they allow UDP game traffic.

## Later: Steam

With Steam (Steam Datagram Relay / Steam lobbies), players won't need to know
an IP, and friends can join through invites. The dedicated server can stay on
Hetzner, registered with Steam's game-server API. The `NetworkTransport` and
`LobbyService` layers in `multiplayer/` are where that plugs in.
