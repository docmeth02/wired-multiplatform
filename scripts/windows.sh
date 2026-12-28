#!/bin/bash
# Runs the PowerShell commands from stdin on the Windows test machine. local/windows sets WINDOWS_HOST (user@address) and
# WINDOWS_KEY (the SSH key), and is not in the repository.
set -eu
. "$(dirname "$0")/../local/windows"
commands=$( { echo '$ProgressPreference = "SilentlyContinue"; [Console]::OutputEncoding = [Text.Encoding]::UTF8'; cat; } |
	iconv -t UTF-16LE | base64 | tr -d '\n')
exec ssh -i "$WINDOWS_KEY" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=8 -o ServerAliveInterval=20 "$WINDOWS_HOST" \
	"powershell -NoProfile -NonInteractive -OutputFormat Text -EncodedCommand $commands"
