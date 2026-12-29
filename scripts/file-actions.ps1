# For windows-window.sh with the page Files and WIRED_SECONDS=60: opens a folder, uses the menu, and creates, uploads, downloads
# and deletes files.
$downloads = (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path
$before = @(Get-ChildItem $downloads -Force | ForEach-Object { $_.FullName })
Row 'Audio'; [Input2]::DoubleClick(); Start-Sleep -Milliseconds 1200
"folder is open: $(Shown '^birds\.mp3$')"; Shoot 'opened'
Press '^(Zurück|Back)$'
"back again: $(Shown '^readme\.txt$')"
Row 'Audio'; [Input2]::RightClick(); Start-Sleep -Milliseconds 900; Shoot 'menu'
"menu: $(($desktop.FindAll('Children', $mine) | ForEach-Object { $_.FindAll('Descendants', $everything) } | Where-Object { $_.Current.ControlType.ProgrammaticName -match 'MenuItem' -and $_.Current.BoundingRectangle.Y -gt 150 } | ForEach-Object { $_.Current.Name }) -join ', ')"
Press '^(Herunterladen|Download)$' 'MenuItem'
Press '^(Neuer Ordner|New Folder)$' 'Button'; Shoot 'new-folder'
[Input2]::Select(); [Input2]::Type('Neue Uploads'); [Input2]::Enter(); Start-Sleep -Milliseconds 1200
"new folder is there: $(Shown '^Neue Uploads$')"
Set-Content C:\b\upload-test.txt 'uploaded'
Press '^(Hochladen|Upload)$' 'Button'; Start-Sleep -Seconds 2
[Input2]::Type('C:\b\upload-test.txt'); [Input2]::Enter(); Start-Sleep -Seconds 2
"uploaded file is there: $(Shown '^upload-test\.txt$')"; Shoot 'uploaded'
Row 'upload-test\.txt'; [Input2]::RightClick(); Start-Sleep -Milliseconds 900
Press '^(Löschen|Delete)' 'MenuItem'; Shoot 'delete'
Press '^(Löschen|Delete)$' 'Button'
"deleted file is gone: $(-not (Shown '^upload-test\.txt$'))"
Press '^(Übertragungen|Transfers)' 'Text|ListItem|Button|TreeItem|Group'
for ($i = 0; $i -lt 60 -and -not (Named '^(Fertig|Finished)' 'Text'); $i++) { Start-Sleep -Milliseconds 500 }
Start-Sleep -Milliseconds 500; Shoot 'transfers'
$shell = New-Object -ComObject Shell.Application
$open = $shell.Windows().Count
GoTo '^Audio$' 'Text'; [Input2]::RightClick(); Start-Sleep -Milliseconds 900; Shoot 'transfer-menu'
Press '^(Im Ordner zeigen|Show in Folder)$' 'MenuItem'; Start-Sleep -Seconds 2
"windows of Explorer: $open before, $($shell.Windows().Count) after, selected: $(@($shell.Windows() | ForEach-Object { $_.Document.SelectedItems() } | ForEach-Object { $_.Name }) -join ', ')"
@($shell.Windows()) | Select-Object -Last ($shell.Windows().Count - $open) | ForEach-Object { $_.Quit() }
$new = @(Get-ChildItem $downloads -Force | Where-Object { $before -notcontains $_.FullName })
"downloaded: $(($new | ForEach-Object { "$($_.Name) with $(@(Get-ChildItem $_.FullName -Recurse -File).Count) files" }) -join ', ')"
$new | Remove-Item -Recurse -Force
Remove-Item C:\b\upload-test.txt
