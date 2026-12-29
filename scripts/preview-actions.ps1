# For windows-window.sh with the page Files and WIRED_SECONDS=30: shows a text and a picture in windows of their own.
$main = $process.MainWindowHandle
function Preview($name, $image) {
	Row $name; [Input2]::RightClick(); Start-Sleep -Milliseconds 700
	Press '^(Vorschau|Preview)$' 'MenuItem'; Start-Sleep -Seconds 2
	$window = $desktop.FindAll('Children', $mine) | Where-Object { $_.Current.NativeWindowHandle -ne [int] $main -and $_.Current.Name } | Select-Object -First 1
	if (-not $window) { "no window for $name"; return }
	"window: $($window.Current.Name)"
	$edit = $window.FindFirst('Descendants', (New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::Edit)))
	if ($edit) {
		$b = $edit.Current.BoundingRectangle
		[Input2]::SetCursorPos([int]($b.X + 60), [int]($b.Y + 14)) | Out-Null; [Input2]::Click(); Start-Sleep -Milliseconds 300
		[Input2]::Type('typed'); Start-Sleep -Milliseconds 500
		"text: '$($edit.GetCurrentPattern([Windows.Automation.TextPattern]::Pattern).DocumentRange.GetText(60).Trim())'"
	}
	Shoot $image ([IntPtr] $window.Current.NativeWindowHandle)
	[Windows.Forms.SendKeys]::SendWait('{ESC}'); Start-Sleep -Milliseconds 800
	"windows afterwards: $(@($desktop.FindAll('Children', $mine) | Where-Object { $_.Current.Name }).Count)"
}
Preview 'readme\.txt' 'preview-text'
Row 'Pictures'; [Input2]::DoubleClick(); Start-Sleep -Milliseconds 1200
Preview 'avatar\.png' 'preview-image'
"folders left: $(@(Get-ChildItem $env:TEMP -Directory -Filter 'WiredPreview-*').Count)"
