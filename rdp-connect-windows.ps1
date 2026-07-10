#
# rdp-connect-windows.ps1
# Establishes an SSH tunnel and launches an RDP session over it (Windows)
#
# Requirements:
#   - OpenSSH Client (built into Windows 10/11; enable via:
#       Settings > Apps > Optional Features > Add "OpenSSH Client")
#   - mstsc.exe (built into Windows, used as the RDP client)
#
# Usage (run from PowerShell):
#   .\rdp-connect-windows.ps1 -SshUser admin -RemoteHost 192.168.1.50 -RdpUser remoteuser
#
# Optional parameters:
#   -SshPort 22 -LocalPort 3390
#
param(
    [Parameter(Mandatory=$true)][string]$SshUser,
    [Parameter(Mandatory=$true)][string]$RemoteHost,
    [Parameter(Mandatory=$true)][string]$RdpUser,
    [int]$SshPort = 22,
    [int]$LocalPort = 3390
)

$ErrorActionPreference = "Stop"

function Test-CommandExists {
    param([string]$Name)
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Test-PortOpen {
    param([string]$TargetHost, [int]$Port, [int]$TimeoutMs = 500)
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $result = $client.BeginConnect($TargetHost, $Port, $null, $null)
        $success = $result.AsyncWaitHandle.WaitOne($TimeoutMs)
        if ($success -and $client.Connected) {
            $client.Close()
            return $true
        }
        $client.Close()
        return $false
    } catch {
        return $false
    }
}

if (-not (Test-CommandExists "ssh")) {
    Write-Host "[!] ssh.exe not found. Enable OpenSSH Client via:" -ForegroundColor Red
    Write-Host "    Settings > Apps > Optional Features > Add a feature > OpenSSH Client"
    exit 1
}

if (-not (Test-CommandExists "mstsc")) {
    Write-Host "[!] mstsc.exe not found. This should be built into Windows — check your installation." -ForegroundColor Red
    exit 1
}

Write-Host "[*] Opening SSH tunnel: localhost:$LocalPort -> ${RemoteHost}:3389 (via port $SshPort)"

$sshArgs = @(
    "-N",
    "-p", $SshPort,
    "-o", "ExitOnForwardFailure=yes",
    "-o", "ServerAliveInterval=30",
    "-o", "ServerAliveCountMax=3",
    "-L", "${LocalPort}:localhost:3389",
    "${SshUser}@${RemoteHost}"
)

$tunnelProcess = Start-Process -FilePath "ssh" -ArgumentList $sshArgs -PassThru -WindowStyle Hidden

# Poll for tunnel readiness (max ~10 seconds) instead of a blind sleep.
$tunnelReady = $false
for ($i = 0; $i -lt 20; $i++) {
    if ($tunnelProcess.HasExited) {
        Write-Host "[!] SSH tunnel process exited early (exit code $($tunnelProcess.ExitCode)). Check credentials/host/firewall." -ForegroundColor Red
        exit 1
    }
    if (Test-PortOpen -TargetHost "127.0.0.1" -Port $LocalPort) {
        $tunnelReady = $true
        break
    }
    Start-Sleep -Milliseconds 500
}

if (-not $tunnelReady) {
    Write-Host "[!] Tunnel did not come up within 10 seconds." -ForegroundColor Red
    if (-not $tunnelProcess.HasExited) { Stop-Process -Id $tunnelProcess.Id -Force }
    exit 1
}

Write-Host "[*] Tunnel established (PID: $($tunnelProcess.Id))"

try {
    Write-Host "[*] Launching RDP client (mstsc)..."
    Write-Host "[*] Connect to: localhost:$LocalPort  |  User: $RdpUser"

    # mstsc does not reliably accept an inline username across all Windows
    # versions for security reasons, so it opens pointed at the tunneled
    # address; enter credentials ($RdpUser and password) when prompted.
    Start-Process "mstsc.exe" -ArgumentList "/v:localhost:$LocalPort" -Wait
}
finally {
    Write-Host "[*] Closing SSH tunnel..."
    if (-not $tunnelProcess.HasExited) {
        Stop-Process -Id $tunnelProcess.Id -Force
    }
    Write-Host "[*] Done."
}
