@echo off
REM rdp-connect-windows.bat
REM Double-clickable launcher for rdp-connect-windows.ps1
REM
REM Edit the values below, then just double-click this file to connect.
REM (For a shared/team copy, don't hardcode real passwords here —
REM  this only sets the username/host; RDP password is entered in the
REM  mstsc prompt, and SSH auth should use keys, not a password.)

set SSH_USER=admin
set REMOTE_HOST=192.168.1.50
set RDP_USER=remoteuser
set SSH_PORT=22
set LOCAL_PORT=3390

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0rdp-connect-windows.ps1" ^
    -SshUser "%SSH_USER%" ^
    -RemoteHost "%REMOTE_HOST%" ^
    -RdpUser "%RDP_USER%" ^
    -SshPort %SSH_PORT% ^
    -LocalPort %LOCAL_PORT%

pause
