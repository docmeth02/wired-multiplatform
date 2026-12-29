#!/bin/bash
# Puts the client together on the Windows test machine as a folder that needs nothing else, and gets it as a ZIP:
# windows-zip.sh <file.zip>, after windows-libwired.sh. Builds without debugging aids, which takes a while.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
TEPUI=C:/tepui/src SCRATCH=C:/b/wr "$here/windows-swift.sh" -c release --product WiredWindow
"$here/windows.sh" <<'P'
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$folder = 'C:\b\zip\Wired Classic'
if (Test-Path C:\b\zip) { Remove-Item C:\b\zip -Recurse -Force }
New-Item -ItemType Directory $folder | Out-Null
$version = ([xml](Get-Content C:\b\wm\packages\Info.plist)).plist.dict.string
$number = (($version -replace '-.*') + '.0.0').Split('.')[0..3] -join '.'
# Notifications and the Task Manager show the title of the program.
$properties = '-p:Platform=x64', '"-p:AssemblyTitle=Wired Classic"', '"-p:Product=Wired Classic"', '-p:Company=docmeth02', "-p:Version=$version", "-p:FileVersion=$number",
	'-p:IncludeSourceRevisionInInformationalVersion=false', '-p:ApplicationIcon=C:\b\wm\packages\WiredClassic.ico'
cmd /c "dotnet publish C:\tepui\src\Sources\TepWinUI\WinUIHost\TepWinUI.Launcher\TepWinUI.Launcher.csproj -c Release $properties --self-contained true -o `"$folder`" > C:\b\publish.log 2>&1"
if ($LASTEXITCODE) { Get-Content C:\b\publish.log -Tail 20; exit 1 }
Get-ChildItem $folder -Filter *.pdb -Recurse | Remove-Item
# Machine learning, which comes along with the Windows App SDK.
Get-ChildItem $folder -File | Where-Object { $_.Name -match '^(onnxruntime|DirectML|Microsoft\.(ML\.OnnxRuntime|Windows\.AI)\b)' } | Remove-Item
Rename-Item "$folder\TepWinUI.Launcher.exe" 'Wired Classic.exe'
# Windows looks for the resources under the name of the program.
Rename-Item "$folder\TepWinUI.Launcher.pri" 'Wired Classic.pri'
$window = Get-ChildItem C:\b\wr -Recurse -Filter WiredWindow.dll | Select-Object -First 1
Copy-Item (Join-Path $window.DirectoryName '*.dll'), C:\b\wired-build\libwired\libwired.dll, C:\b\wm\wired\WiredMac\Localizable.xcstrings $folder
Copy-Item C:\b\wm\Sources\Texts\*.lproj $folder -Recurse
Copy-Item C:\b\wm\packages\Info.plist $folder
# What the DLLs need of Swift, but not what Windows has.
$runtimes = $env:Path -split ';' | Where-Object { $_ -like '*Swift\Runtimes*' }
Copy-Item ($runtimes | ForEach-Object { "$_\*.dll" }) $folder
@{ appName = 'Wired Classic'; dllName = 'WiredWindow.dll'; entrySymbol = 'wired_window_create_session'; windowTitle = 'Wired Classic'; width = 1100; height = 760 } |
	ConvertTo-Json | Set-Content "$folder\tepui-app.json" -Encoding ASCII
C:\Windows\System32\tar.exe -a -c -f C:\b\zip\wired.zip -C C:\b\zip 'Wired Classic'
"{0} files, {1:N0} MB, ZIP {2:N0} MB" -f @(Get-ChildItem $folder -Recurse -File).Count, ((Get-ChildItem $folder -Recurse -File | Measure-Object Length -Sum).Sum / 1MB), ((Get-Item C:\b\zip\wired.zip).Length / 1MB)
P
"$here/windows-get.sh" C:/b/zip/wired.zip "$1"
