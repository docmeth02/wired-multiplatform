# For windows-window.sh with the page Chat, 300 lines and WIRED_SECONDS=30: searches in the chat and saves it in both formats.
function Keys($keys) { [Windows.Forms.SendKeys]::SendWait($keys); Start-Sleep -Milliseconds 700 }
function Result { $found = Named '^\d+ (von|of) \d+$' 'Text'; if ($found) { $found.Current.Name } else { 'no result' } }
Keys '^f'; [Input2]::Type('LINE 12', 60); Start-Sleep -Milliseconds 900
"found: $(Result), its line is shown: $(Shown '^Line 129 ')"
Shoot 'find'
Keys '{ENTER}'; "after Return: $(Result)"
Keys '^g'; "after Ctrl+G: $(Result)"
Keys '^g'; "after another, from the beginning: $(Result), its line is shown: $(Shown '^Line 12 ')"
Shoot 'find-first'
Keys '^+g'; "after Ctrl+Shift+G: $(Result)"
Keys '{ESC}'; "closed: $((Result) -eq 'no result')"

function Save($format, $path) {
	Remove-Item $path -ErrorAction SilentlyContinue
	Press '^(Mehr|More)$' 'Button'; Press $format 'MenuItem'; Start-Sleep -Milliseconds 1500
	Shoot 'save'
	Keys '^a'; [Input2]::Type($path, 20); Start-Sleep -Milliseconds 300; Keys '{ENTER}'; Start-Sleep -Milliseconds 1200
	"$path is there: $(Test-Path $path)"
}
Save '^(Einfacher Text|Plain Text)' 'C:\b\saved.txt'
Save 'RTF' 'C:\b\saved.rtf'
if (Test-Path 'C:\b\saved.rtf') {
	$box = New-Object Windows.Forms.RichTextBox
	$box.LoadFile('C:\b\saved.rtf')
	$plain = [IO.File]::ReadAllText('C:\b\saved.txt').Replace("`r", '').TrimEnd()
	# The box puts links in brackets.
	"the same text in both: $(($box.Text -replace '<(https://[^>]*)>', '$1').TrimEnd() -eq $plain), $($box.Lines.Count) lines"
	$at = $box.Text.IndexOf('Line 129'); $box.Select($at - 4, 1)
	"name: bold $($box.SelectionFont.Bold), color $($box.SelectionColor.Name), font $($box.SelectionFont.Name) $($box.SelectionFont.Size)"
	$box.Text.Substring($at - 24, 60)
}
