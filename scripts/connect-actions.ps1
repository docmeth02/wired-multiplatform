# For windows-window.sh with the page Start: fills in the start page and connects, once with a wrong name.
function Fill($texts) {
	$fields = Find 'Edit'
	"fields: $(@($fields).Count)"
	for ($i = 0; $i -lt $texts.Count; $i++) {
		$b = $fields[$i].Current.BoundingRectangle
		[Input2]::SetCursorPos([int]($b.X + 40), [int]($b.Y + $b.Height / 2)) | Out-Null
		[Input2]::Click(); Start-Sleep -Milliseconds 200
		[Input2]::Select(); [Input2]::Type($texts[$i]); Start-Sleep -Milliseconds 200
	}
	[Input2]::Enter()
}
Fill @('unknown.invalid')
Start-Sleep -Seconds 4
"message: $((Find 'Text' | ForEach-Object { $_.Current.Name }) -join ' | ')"
[Input2]::Enter(); Start-Sleep -Seconds 1
Fill @($address, 'admin', 'secret')
Start-Sleep -Seconds 4
"afterwards: $((Find 'Text' | ForEach-Object { $_.Current.Name }) -join ' | ')"
