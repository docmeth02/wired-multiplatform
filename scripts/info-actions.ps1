# For windows-window.sh with the page Files and WIRED_SECONDS=50: columns, several selected files, a new name and comment, and
# the search.
# The window has to see the key before the click, and the click before the key is up again.
function Hold($key, $step) { [Input2]::Down($key); Start-Sleep -Milliseconds 100; try { & $step; Start-Sleep -Milliseconds 100 } finally { [Input2]::Up($key) } }
function Field($pattern) { Named $pattern 'Edit' }
Row 'Audio'; [Input2]::Click(); Start-Sleep -Milliseconds 300
Hold 16 { Row 'Incoming'; [Input2]::Click() }; Start-Sleep -Milliseconds 300
Hold 17 { Row 'readme\.txt'; [Input2]::Click(); Start-Sleep -Milliseconds 200; Row 'Drop Box'; [Input2]::Click() }; Start-Sleep -Milliseconds 600
"four files are selected: $(@($desktop.FindAll('Children', $mine) | ForEach-Object { $_.FindAll('Descendants', $everything) } | Where-Object { $_.Current.Name -match '^4 (Objekte|items)$' }).Count -eq 1)"; Shoot 'several'
Row 'readme\.txt'; [Input2]::Click(); Start-Sleep -Milliseconds 900
$name = Field '^(Name)$'; if ($name) { GoTo '^(Name)$' 'Edit'; [Input2]::Click(); Start-Sleep -Milliseconds 300; [Input2]::Select(); [Input2]::Type('lies mich.txt') }
GoTo '^(Kommentar|Comment)$' 'Edit'; [Input2]::Click(); Start-Sleep -Milliseconds 300; [Input2]::Type('Ein Kommentar'); Start-Sleep -Milliseconds 400; Shoot 'edit'
Press '^(Sichern|Save|Speichern)$' 'Button'; Start-Sleep -Milliseconds 900
"renamed: $(Shown '^lies mich\.txt$')"; Shoot 'saved'
Press '^(Spalten|Columns|Als Spalten|as Columns)$' 'Button|RadioButton|ListItem'; Start-Sleep -Milliseconds 700
Row 'Audio'; [Input2]::Click(); Start-Sleep -Milliseconds 1200
Row 'Field Recordings'; [Input2]::Click(); Start-Sleep -Milliseconds 1200
"third column: $(Shown '^Recording 1\.txt$')"; Shoot 'columns'
Press '^(Suchen|Suche|Search)' 'Text|ListItem|TreeItem|Group'
[Input2]::Type('recording 1'); [Input2]::Enter(); Start-Sleep -Seconds 2; Shoot 'search'
"found: $((Named '\d+ (Ergebnis|Treffer|result|Objekte|items)' 'Text').Current.Name)"
