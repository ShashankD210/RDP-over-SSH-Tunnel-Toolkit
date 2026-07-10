# RDP-over-SSH-Tunnel Toolkit

Cross-platform scripts to connect to a remote desktop via RDP, tunneled
securely through SSH so port 3389 is never exposed to the internet.

**Use only on machines you own or are explicitly authorized to access.**

For full setup instructions (server prep, security hardening,
troubleshooting), see **`IMPLEMENTATION_GUIDE.md`**.

## Files

| File | Platform | Requirements |
|---|---|---|
| `rdp-connect-linux.sh` | Linux | `openssh-client`, `freerdp2-x11` (xfreerdp) |
| `rdp-connect-macos.sh` | macOS | `brew install freerdp` (ssh is built in) |
| `rdp-connect-windows.ps1` + `.bat` | Windows | OpenSSH Client (Windows optional feature), mstsc.exe (built in) |
| `IMPLEMENTATION_GUIDE.md` | — | Full step-by-step setup and troubleshooting |

## Fixes in this version

Earlier drafts of these scripts had a fragile PID-tracking bug: the SSH
tunnel was started with `-f` (self-backgrounding) and then re-located
afterward with `pgrep`, which could match the wrong process or nothing
at all, causing the tunnel to leak or cleanup to silently no-op. This
version:
- Runs SSH in the background **without** `-f` and captures its real PID
  directly via `$!` (PowerShell: via `Start-Process -PassThru`).
- **Polls the local tunnel port** until it actually accepts connections
  (up to 10s) instead of assuming it's ready, and fails fast with a clear
  message if the SSH process dies early (bad credentials, wrong host,
  blocked port, etc).
- Cleans up the tunnel process reliably via a proper `trap`
  (Linux/macOS) / `finally` (Windows) block, including on Ctrl+C.

## Quick usage

> **Note:** downloaded files usually lose their executable bit. Always run
> `chmod +x <script>.sh` after downloading, before running it — the
> commands below already include this step.

### Linux
```bash
chmod +x rdp-connect-linux.sh
./rdp-connect-linux.sh <ssh_user> <remote_host> <rdp_user> [ssh_port] [local_port]
# example:
./rdp-connect-linux.sh admin 192.168.1.50 remoteuser
```

### macOS
```bash
chmod +x rdp-connect-macos.sh
./rdp-connect-macos.sh <ssh_user> <remote_host> <rdp_user> [ssh_port] [local_port]
```

### Windows
Option 1 — double-click `rdp-connect-windows.bat` after editing the
variables at the top of the file (SSH_USER, REMOTE_HOST, RDP_USER, etc).

Option 2 — run directly from PowerShell:
```powershell
.\rdp-connect-windows.ps1 -SshUser admin -RemoteHost 192.168.1.50 -RdpUser remoteuser
```

## What each script does

1. Opens an SSH connection to the remote host with local port forwarding
   (`-L localport:localhost:3389`), so RDP traffic travels inside the
   encrypted SSH channel.
2. Waits until the local tunnel port is actually accepting connections.
3. Launches the local RDP client pointed at `localhost:<local_port>`
   instead of the remote IP directly.
4. On exit (or Ctrl+C), closes the SSH tunnel process cleanly.

## Notes

- Default local tunnel port is `3390` (adjustable) to avoid clashing with
  any local RDP service.
- For frequent/always-on access, consider a WireGuard-based persistent
  tunnel instead of per-session SSH tunneling — see
  `IMPLEMENTATION_GUIDE.md` Section 6.
- The Windows script uses `mstsc.exe` (built-in) since it needs no extra
  install; swap in FreeRDP for Windows if you'd rather use a fully
  open-source client end-to-end on every platform.
