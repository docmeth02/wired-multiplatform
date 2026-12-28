# For windows-window.sh with the page Chat: closes the window while it is connected and confirms the question.
$window = [Windows.Automation.AutomationElement]::FromHandle($process.MainWindowHandle)
$window.GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern).Close(); Start-Sleep -Seconds 2
if ($process.HasExited) { 'It quit without asking.' }
else {
	$type = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::Button)
	$button = $window.FindAll('Descendants', $type) | Where-Object { 'Quit', 'Beenden' -contains $_.Current.Name } | Select-Object -First 1
	if (-not $button) { 'There is no question.' }
	else {
		$b = $button.Current.BoundingRectangle
		[Input2]::SetCursorPos([int]($b.X + $b.Width / 2), [int]($b.Y + $b.Height / 2)) | Out-Null; [Input2]::Click()
		"quit after the question: $($process.WaitForExit(5000))"
	}
}
