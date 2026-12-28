# For windows-window.sh with the page Start: connects and saves a bookmark, disconnects, and connects with the bookmark and
# its saved password. Then it quits, so there is no image.
function Press($name) {
	# What a question asks comes before the page.
	$found = Find 'Button' | Where-Object { $_.Current.Name -match $name } | Select-Object -First 1
	if (-not $found) { $found = Find 'Text' | Where-Object { $_.Current.Name -match $name } | Select-Object -First 1 }
	if (-not $found) { "nothing called $name among: $((Find 'Button' | ForEach-Object { $_.Current.Name }) -join ' | ')"; return }
	$b = $found.Current.BoundingRectangle
	[Input2]::SetCursorPos([int]($b.X + $b.Width / 2), [int]($b.Y + $b.Height / 2)) | Out-Null
	[Input2]::Click(); Start-Sleep -Milliseconds 1200
}
function Remove-Passwords {
	(cmdkey /list) -match 'wired-window-test' | ForEach-Object { cmdkey "/delete:$(($_ -split 'target=')[-1])" | Out-Null }
}
function Shown { (Find 'Text' | ForEach-Object { $_.Current.Name } | Select-Object -First 14) -join ' | ' }
Remove-Passwords
$fields = Find 'Edit'
$texts = @($address, 'admin', 'secret')
for ($i = 0; $i -lt 3; $i++) {
	$b = $fields[$i].Current.BoundingRectangle
	[Input2]::SetCursorPos([int]($b.X + 40), [int]($b.Y + $b.Height / 2)) | Out-Null
	[Input2]::Click(); Start-Sleep -Milliseconds 200
	[Input2]::Type($texts[$i]); Start-Sleep -Milliseconds 200
}
Press '^(Als Lesezeichen sichern|Save as bookmark)$'
Press '^(Verbinden|Connect)$'
Start-Sleep -Seconds 3
"connected: $(Shown)"
"passwords saved: $(@((cmdkey /list) -match 'wired-window-test').Count)"
Press '^(Trennen|Disconnect)'
Start-Sleep -Milliseconds 500
"question: $(Shown)"
Press '^(Trennen|Disconnect)$'
Start-Sleep -Seconds 1
"disconnected: $(Shown)"
Press '^Test Server$'
Press '^(Verbinden|Connect)$'
Start-Sleep -Seconds 3
"with the bookmark: $(Shown)"
$process.CloseMainWindow() | Out-Null
Start-Sleep -Seconds 1
"on closing: $(Shown)"
Press '^(Beenden|Quit)$'
Start-Sleep -Seconds 1
$process.Refresh()
"ended: $($process.HasExited)"
Remove-Passwords
"passwords left: $(@((cmdkey /list) -match 'wired-window-test').Count)"
