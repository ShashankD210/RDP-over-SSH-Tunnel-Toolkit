#!/bin/bash
#
# rdp-connect-macos.sh
# Establishes an SSH tunnel and launches an RDP session over it (macOS)
#
# Requirements (install if missing):
#   brew install freerdp
#   (ssh is built into macOS already)
#
# Usage:
#   ./rdp-connect-macos.sh <ssh_user> <remote_host> <rdp_user> [ssh_port] [local_port]
#
# Example:
#   ./rdp-connect-macos.sh admin 192.168.1.50 remoteuser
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

command -v ssh >/dev/null 2>&1 || { echo "[!] ssh not found (unexpected on macOS)."; exit 1; }

FREERDP_BIN=""
for candidate in xfreerdp3 xfreerdp /opt/homebrew/bin/xfreerdp3 /opt/homebrew/bin/xfreerdp /usr/local/bin/xfreerdp3 /usr/local/bin/xfreerdp; do
    if command -v "$candidate" >/dev/null 2>&1; then
        FREERDP_BIN="$candidate"
        break
    fi
done
if [[ -z "$FREERDP_BIN" ]]; then
    echo "[!] FreeRDP not found. Install with: brew install freerdp"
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

ssh -N \
    -p "${SSH_PORT}" \
    -o ExitOnForwardFailure=yes \
    -o ServerAliveInterval=30 \
    -o ServerAliveCountMax=3 \
    -L "${LOCAL_PORT}:localhost:3389" \
    "${SSH_USER}@${REMOTE_HOST}" &
TUNNEL_PID=$!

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
