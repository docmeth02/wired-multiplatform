#!/bin/bash
# Runs the PowerShell commands from stdin on the desktop of the Windows test machine, where windows can open. What SSH starts
# has no desktop. The user has to be signed in there. windows-desktop.sh [seconds until it is stopped]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../local/windows"
connection=(ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=8 "$WINDOWS_HOST")
# The mark at the beginning makes PowerShell read UTF-8.
{ printf '\xef\xbb\xbf[Console]::OutputEncoding = [Text.Encoding]::UTF8\n'; cat; } | "${connection[@]}" 'C:\msys64\usr\bin\tee.exe C:/b/desktop.ps1 > NUL'
"$here/windows.sh" <<P
Remove-Item C:\\b\\desktop.log -ErrorAction SilentlyContinue
\$action = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument '/c powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File C:\\b\\desktop.ps1 > C:\\b\\desktop.log 2>&1'
\$principal = New-ScheduledTaskPrincipal -UserId "\$env:COMPUTERNAME\\\$env:USERNAME" -LogonType Interactive
Register-ScheduledTask -TaskName wired-desktop -Action \$action -Principal \$principal -Force | Out-Null
Start-ScheduledTask -TaskName wired-desktop
\$end = (Get-Date).AddSeconds(${1:-60})
do { Start-Sleep -Milliseconds 500; \$state = (Get-ScheduledTask -TaskName wired-desktop).State } while (\$state -eq 'Running' -and (Get-Date) -lt \$end)
if (\$state -eq 'Running') { Stop-ScheduledTask -TaskName wired-desktop; 'stopped after ${1:-60} seconds' }
Unregister-ScheduledTask -TaskName wired-desktop -Confirm:\$false
Get-Content C:\\b\\desktop.log -Encoding UTF8
P
