# For windows-window.sh with WIRED_OTHER and the page Messages: opens the conversation with somebody else and writes back.
Start-Sleep -Seconds 3
$row = Find 'ListItem' | Where-Object { $_.Current.Name -match 'Bea' -or $_.FindAll('Descendants', [Windows.Automation.Condition]::TrueCondition).Current.Name -match '^Bea$' } | Select-Object -First 1
if (-not $row) { 'no conversation'; Find 'Text' | ForEach-Object { "    '$($_.Current.Name)'" } }
else {
	$r = $row.Current.BoundingRectangle
	[Input2]::SetCursorPos([int]($r.X + $r.Width / 2), [int]($r.Y + $r.Height / 2)) | Out-Null; [Input2]::Click(); Start-Sleep -Milliseconds 800
	$field = Find 'Edit' | Select-Object -Last 1
	"field: '$($field.Current.Name)'"
	$r = $field.Current.BoundingRectangle
	[Input2]::SetCursorPos([int]($r.X + 60), [int]($r.Y + $r.Height / 2)) | Out-Null; [Input2]::Click(); Start-Sleep -Milliseconds 300
	[Input2]::Type("Gr$([char]0xFC)$([char]0xDF)e $([char]::ConvertFromUtf32(0x1F427))"); [Input2]::Enter(); Start-Sleep -Milliseconds 1500
	Find 'Text' | ForEach-Object { $_.Current.Name } | Where-Object { $_ -match 'Gr.+e|You wrote' } | ForEach-Object { "shown: '$_'" }
}
