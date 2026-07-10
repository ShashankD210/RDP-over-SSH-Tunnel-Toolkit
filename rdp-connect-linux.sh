#!/bin/bash
#
# rdp-connect-linux.sh
# Establishes an SSH tunnel and launches an RDP session over it (Linux)
#
# Requirements (install if missing):
#   sudo apt install openssh-client freerdp2-x11      (Debian/Ubuntu)
#   sudo dnf install openssh-clients freerdp           (Fedora)
#   sudo pacman -S openssh freerdp                     (Arch)
#
# Usage:
#   ./rdp-connect-linux.sh <ssh_user> <remote_host> <rdp_user> [ssh_port] [local_port]
#
# Example:
#   ./rdp-connect-linux.sh admin 192.168.1.50 remoteuser
#   ./rdp-connect-linux.sh admin 192.168.1.50 remoteuser 22 3390
#
set -uo pipefail

SSH_USER="${1:-}"
REMOTE_HOST="${2:-}"
RDP_USER="${3:-}"
SSH_PORT="${4:-22}"
LOCAL_PORT="${5:-3390}"

if [[ -z "$SSH_USER" || -z "$REMOTE_HOST" || -z "$RDP_USER" ]]; then
    echo "Usage: $0 <ssh_user> <remote_host> <rdp_user> [ssh_port] [local_port]"
    exit 1
fi

command -v ssh >/dev/null 2>&1 || { echo "[!] ssh not found. Install openssh-client."; exit 1; }

FREERDP_BIN=""
for candidate in xfreerdp3 xfreerdp; do
    if command -v "$candidate" >/dev/null 2>&1; then
        FREERDP_BIN="$candidate"
        break
    fi
done
if [[ -z "$FREERDP_BIN" ]]; then
    echo "[!] FreeRDP (xfreerdp/xfreerdp3) not found. Install freerdp2-x11 or freerdp package."
    exit 1
fi

TUNNEL_PID=""

cleanup() {
    if [[ -n "$TUNNEL_PID" ]] && kill -0 "$TUNNEL_PID" 2>/dev/null; then
        echo ""
        echo "[*] Closing SSH tunnel (PID: $TUNNEL_PID)..."
        kill "$TUNNEL_PID" 2>/dev/null
        wait "$TUNNEL_PID" 2>/dev/null
    fi
    echo "[*] Done."
}
trap cleanup EXIT INT TERM

echo "[*] Opening SSH tunnel: localhost:${LOCAL_PORT} -> ${REMOTE_HOST}:3389 (via port ${SSH_PORT})"

# Run ssh in the background WITHOUT -f so $! reliably captures its real PID.
ssh -N \
    -p "${SSH_PORT}" \
    -o ExitOnForwardFailure=yes \
    -o ServerAliveInterval=30 \
    -o ServerAliveCountMax=3 \
    -L "${LOCAL_PORT}:localhost:3389" \
    "${SSH_USER}@${REMOTE_HOST}" &
TUNNEL_PID=$!

# Wait for the tunnel to actually come up (max 10s), and confirm ssh is still alive.
TUNNEL_READY=0
for _ in $(seq 1 20); do
    if ! kill -0 "$TUNNEL_PID" 2>/dev/null; then
        echo "[!] SSH process exited early — check credentials, host, or firewall."
        wait "$TUNNEL_PID"
        exit 1
    fi
    if (exec 3<>"/dev/tcp/127.0.0.1/${LOCAL_PORT}") 2>/dev/null; then
        exec 3>&- 3<&-
        TUNNEL_READY=1
        break
    fi
    sleep 0.5
done

if [[ "$TUNNEL_READY" -ne 1 ]]; then
    echo "[!] Tunnel did not come up within 10 seconds."
    exit 1
fi

echo "[*] Tunnel established (PID: ${TUNNEL_PID})"
echo "[*] Launching RDP client (${FREERDP_BIN})..."
"${FREERDP_BIN}" /v:localhost:"${LOCAL_PORT}" /u:"${RDP_USER}" /dynamic-resolution /cert:ignore

RDP_EXIT=$?
if [[ $RDP_EXIT -ne 0 ]]; then
    echo "[!] RDP client exited with code ${RDP_EXIT}."
fi
exit $RDP_EXIT
