# The part of windows-zip.sh that runs on the Windows test machine: puts a program and everything that it needs into C:\b\zip.
param([string] $name, [string] $dll, [string] $icon, [string] $scratch, [string] $sources)
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$isServer = $name -like '*Server'
$folder = "C:\b\zip\$name"
$folder, 'C:\b\zip\wired.zip' | Where-Object { Test-Path $_ } | Remove-Item -Recurse -Force
New-Item -ItemType Directory $folder | Out-Null
$version = ([xml](Get-Content "$sources\packages\Info.plist")).plist.dict.string
$number = (($version -replace '-.*') + '.0.0').Split('.')[0..3] -join '.'
# Notifications and the Task Manager show the title of the program.
$properties = '-p:Platform=x64', "`"-p:AssemblyTitle=$name`"", "`"-p:Product=$name`"", '-p:Company=docmeth02', "-p:Version=$version", "-p:FileVersion=$number",
	'-p:IncludeSourceRevisionInInformationalVersion=false', "-p:ApplicationIcon=$sources\packages\$icon.ico"
cmd /c "dotnet publish C:\tepui\src\Sources\TepWinUI\WinUIHost\TepWinUI.Launcher\TepWinUI.Launcher.csproj -c Release $properties --self-contained true -o `"$folder`" > C:\b\publish.log 2>&1"
if ($LASTEXITCODE) { Get-Content C:\b\publish.log -Tail 20; exit 1 }
Get-ChildItem $folder -Filter *.pdb -Recurse | Remove-Item
# Machine learning, which comes along with the Windows App SDK.
Get-ChildItem $folder -File | Where-Object { $_.Name -match '^(onnxruntime|DirectML|Microsoft\.(ML\.OnnxRuntime|Windows\.AI)\b)' } | Remove-Item
Rename-Item "$folder\TepWinUI.Launcher.exe" "$name.exe"
# Windows looks for the resources under the name of the program.
Rename-Item "$folder\TepWinUI.Launcher.pri" "$name.pri"
$window = Get-ChildItem $scratch -Recurse -Filter $dll | Select-Object -First 1
Copy-Item (Join-Path $window.DirectoryName '*.dll'), "$sources\packages\Info.plist" $folder
$settings = @{ appName = $name; dllName = $dll; entrySymbol = 'wired_window_create_session'; windowTitle = $name; width = 1100; height = 760 }
if ($isServer) {
	Copy-Item C:\b\server-build\libwired\libwired.dll, C:\b\server-build\wired\wired.exe, C:\b\agent\wired-server-agent.exe $folder
	Copy-Item "$sources\wired\WiredServer\Localizable.xcstrings", "$sources\packages\com.zanka.WiredClassicServer.png" $folder
	Copy-Item "$sources\Sources\Server\Texts\*.lproj" $folder -Recurse
	Copy-Item C:\b\server\wired\run "$folder\Defaults" -Recurse
	New-Item -ItemType Directory -Force "$folder\Defaults\etc" | Out-Null
	Copy-Item C:\b\server-build\wired\etc\wired.conf "$folder\Defaults\etc"
	$settings += @{ singleInstance = $true }
	$settings.entrySymbol = 'wired_server_window_create_session'; $settings.width = 1040; $settings.height = 700
} else {
	Copy-Item C:\b\wired-build\libwired\libwired.dll, "$sources\wired\WiredMac\Localizable.xcstrings" $folder
	Copy-Item "$sources\Sources\Texts\*.lproj" $folder -Recurse
}
# What the DLLs need of Swift, but not what Windows has.
$runtimes = $env:Path -split ';' | Where-Object { $_ -like '*Swift\Runtimes*' }
Copy-Item ($runtimes | ForEach-Object { "$_\*.dll" }) $folder
$settings | ConvertTo-Json | Set-Content "$folder\tepui-app.json" -Encoding ASCII
C:\Windows\System32\tar.exe -a -c -f C:\b\zip\wired.zip -C C:\b\zip $name
"{0} files, {1:N0} MB, ZIP {2:N0} MB" -f @(Get-ChildItem $folder -Recurse -File).Count, ((Get-ChildItem $folder -Recurse -File | Measure-Object Length -Sum).Sum / 1MB), ((Get-Item C:\b\zip\wired.zip).Length / 1MB)
