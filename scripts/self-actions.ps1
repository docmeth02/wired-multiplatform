# For windows-window.sh with the page Chat, WIRED_OTHER=2 and WIRED_SECONDS=60: what somebody else sees of the user, whose nick,
# status and topic change, and a private chat with them. other-user.py prints what it sees.
function Keys($keys) { [Windows.Forms.SendKeys]::SendWait($keys); Start-Sleep -Milliseconds 700 }
Start-Sleep -Seconds 4
Press '^(Mehr|More)$' 'Button'; Press '^(Thema|Topic)' 'MenuItem'; Start-Sleep -Milliseconds 900
[Input2]::Select(); [Input2]::Type('Friday at 20:00 🐧', 30); Start-Sleep -Milliseconds 400; Shoot 'topic'
Press '^(Thema setzen|Set Topic)$' 'Button'; Start-Sleep -Milliseconds 900
"the topic is shown: $(Shown 'Friday at 20:00')"
Row 'Bea'; [Input2]::RightClick(); Start-Sleep -Milliseconds 800
Press '^(Privaten Chat beginnen|Start Private Chat)$' 'MenuItem'; Start-Sleep -Milliseconds 1500
"in the private chat: $(Shown 'Just the two of us')"
$field = Named '' 'Edit'; if ($field) { $b = $field.Current.BoundingRectangle; [Input2]::MoveTo([int]($b.X + 60), [int]($b.Y + $b.Height / 2)); [Input2]::Click(); Start-Sleep -Milliseconds 300 }
[Input2]::Type('Only for you', 30); [Input2]::Enter(); Start-Sleep -Milliseconds 1200
"the answer is there: $(Shown 'You said: Only for you')"; Shoot 'private'
GoTo '^Alex$' 'Text'
$own = $desktop.FindAll('Children', $mine) | ForEach-Object { $_.FindAll('Descendants', $everything) } | Where-Object { $_.Current.Name -match '^Alex' -and -not $_.Current.IsOffscreen } | Sort-Object { $_.Current.BoundingRectangle.Y } | Select-Object -Last 1
$b = $own.Current.BoundingRectangle; [Input2]::MoveTo([int]($b.X + 20), [int]($b.Y + $b.Height / 2)); [Input2]::Click(); Start-Sleep -Milliseconds 2000; Shoot 'profile'
$nick = Named '^(Spitzname|Nick)' 'Edit'
if ($nick) {
	$b = $nick.Current.BoundingRectangle; [Input2]::MoveTo([int]($b.X + 30), [int]($b.Y + $b.Height / 2)); [Input2]::Click(); Start-Sleep -Milliseconds 300
	[Input2]::Select(); [Input2]::Type('Alexandra', 40); Keys '{TAB}'; [Input2]::Type('On holiday', 40); Keys '{TAB}'; Start-Sleep -Seconds 2
} else { 'no field for the nick' }
"the new nick is in the window: $(Shown '^Alexandra')"; Shoot 'own'
