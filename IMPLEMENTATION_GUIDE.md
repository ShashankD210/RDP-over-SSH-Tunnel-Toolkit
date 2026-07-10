# Implementation Guide — Secure RDP Access via SSH Tunnel

This guide walks through the full setup end-to-end: preparing the remote
machine, preparing your local machine, and using the connection scripts.

**Only use this on machines you own or are explicitly authorized to
administer remotely.** Unauthorized remote access to another person's
computer is illegal in most jurisdictions.

---

## 1. Architecture

```
[Your Laptop]  --encrypted SSH tunnel-->  [Remote Laptop]
   RDP client         (port 22)              RDP server (127.0.0.1:3389)
  (localhost:3390)                        never exposed externally
```

RDP itself never touches the open internet — only SSH (port 22) needs to
be reachable, and RDP traffic rides inside that encrypted channel.

---

## 2. Prepare the REMOTE machine (the one being accessed)

### 2a. If the remote machine is Linux

Install and enable an RDP server:
```bash
sudo apt update
sudo apt install xrdp xorgxrdp -y
sudo systemctl enable --now xrdp
sudo systemctl status xrdp   # confirm it's running
```

Make sure an SSH server is installed and running:
```bash
sudo apt install openssh-server -y
sudo systemctl enable --now ssh
```

### 2b. If the remote machine is Windows

1. Settings > System > Remote Desktop > turn **On**.
2. Enable the OpenSSH Server optional feature:
   Settings > Apps > Optional Features > Add a feature > **OpenSSH Server**.
3. Start and enable it:
   ```powershell
   Start-Service sshd
   Set-Service -Name sshd -StartupType Automatic
   ```

### 2c. Lock down SSH access (recommended, both OS)

Use key-based authentication instead of passwords:
```bash
# On your local machine, generate a key if you don't have one:
ssh-keygen -t ed25519

# Copy the public key to the remote machine:
ssh-copy-id user@remote-host
```

On the remote machine, edit the SSH config
(`/etc/ssh/sshd_config` on Linux, `C:\ProgramData\ssh\sshd_config` on Windows)
and set:
```
PasswordAuthentication no
PermitRootLogin no
```
Restart the SSH service after editing.

### 2d. Add brute-force protection (Linux remote only)

```bash
sudo apt install fail2ban -y
```

`/etc/fail2ban/jail.local`:
```ini
[DEFAULT]
bantime  = 1h
findtime = 10m
maxretry = 4
backend  = systemd

[sshd]
enabled = true
port    = ssh
filter  = sshd
logpath = /var/log/auth.log

[xrdp]
enabled  = true
port     = 3389
filter   = xrdp
logpath  = /var/log/xrdp.log
```

`/etc/fail2ban/filter.d/xrdp.conf`:
```ini
[Definition]
failregex = .*connection from <HOST> not allowed
            .*Login .* failed .* from <HOST>
ignoreregex =
```
Check `/var/log/xrdp.log` after a deliberate failed login to confirm the
regex actually matches your xrdp version's log format, then:
```bash
sudo systemctl enable --now fail2ban
sudo fail2ban-client status
```

### 2e. Router / firewall

Only forward **SSH (port 22)** from your router to the remote machine.
Do **not** forward port 3389 — that's the entire point of tunneling.

---

## 3. Prepare YOUR machine (the one you're connecting from)

Install the dependencies for your OS, then download the matching script
from the toolkit.

### Linux
```bash
sudo apt install openssh-client freerdp2-x11 -y   # Debian/Ubuntu
# or: sudo dnf install openssh-clients freerdp -y  # Fedora
# or: sudo pacman -S openssh freerdp                # Arch
chmod +x rdp-connect-linux.sh
```

### macOS
```bash
brew install freerdp
chmod +x rdp-connect-macos.sh
```
(ssh is already built into macOS)

### Windows
1. Enable OpenSSH Client:
   Settings > Apps > Optional Features > Add a feature > **OpenSSH Client**.
2. `mstsc.exe` is already built in — no install needed.
3. Use `rdp-connect-windows.ps1` directly, or edit and double-click
   `rdp-connect-windows.bat`.

---

## 4. First connection — test it

Before relying on this daily, test from a network different from the
remote machine's LAN (e.g. your phone's hotspot) to confirm your router's
port forwarding actually works from outside.

### Linux / macOS
```bash
./rdp-connect-linux.sh admin 203.0.113.10 remoteuser
# or on macOS:
./rdp-connect-macos.sh admin 203.0.113.10 remoteuser
```

### Windows
```powershell
.\rdp-connect-windows.ps1 -SshUser admin -RemoteHost 203.0.113.10 -RdpUser remoteuser
```

Expected flow:
1. Script opens the SSH tunnel and waits until `localhost:3390` responds.
2. RDP client launches automatically, pointed at `localhost:3390`.
3. Enter your RDP username/password when prompted (on Linux, the script
   passes `/u:` automatically to `xfreerdp`; on Windows, `mstsc` will
   prompt you).
4. When you close the RDP window, the script closes the SSH tunnel and
   exits cleanly.

---

## 5. Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| "Tunnel did not come up within 10 seconds" | SSH auth failed, wrong host/port, or firewall blocking 22 | Test `ssh user@host` manually first, outside the script |
| "SSH process exited early" | Bad credentials, host key mismatch, or SSH service down on remote | Check remote's SSH service status; run `ssh -v` for verbose logs |
| RDP client connects but shows black screen / immediately disconnects | xrdp session type mismatch (e.g. Wayland) | On the remote, check `/etc/xrdp/startwm.sh` points to a supported X11 session (XFCE recommended) |
| "xfreerdp not found" | FreeRDP not installed | Install per Section 3 for your OS |
| Windows: "mstsc.exe not found" | Unusual/stripped Windows install | Reinstall/repair Windows features; mstsc ships with all standard editions |
| Connection works on LAN but not remotely | Router isn't forwarding port 22, or ISP uses CGNAT | Confirm port forwarding; if CGNAT, consider a reverse SSH tunnel or a VPS relay |

---

## 6. Optional: persistent access instead of per-session tunneling

If you connect often, consider:
- **WireGuard** — a lightweight always-on VPN between the two machines,
  so RDP is reachable over a stable private IP without opening a new SSH
  tunnel each time.
- **systemd service (Linux/macOS)** — wraps the SSH tunnel as a
  background service that auto-reconnects if it drops, so the tunnel is
  always available without running the script manually.

Both of these were covered in the earlier setup steps of this
conversation and can be layered on top of this toolkit.

---

## 7. Security checklist

- [ ] Only port 22 (SSH) is exposed externally — never 3389 directly
- [ ] SSH uses key-based auth only (`PasswordAuthentication no`)
- [ ] Root login over SSH disabled
- [ ] fail2ban active on the remote machine
- [ ] RDP account uses a strong, unique password
- [ ] You have explicit authorization to access this machine remotely
