# For windows-window.sh with the page Start: opens the settings with the keyboard and saves an image of each page, at the size with
# which the window opens and of a smaller one, as C:\b\settings-<page>.png.
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class Windows3 {
	[DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr w, int x, int y, int width, int height, bool paints);
	[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
}
'@
function Shoot($name) {
	$r = New-Object Screen2+Rect
	[Screen2]::DwmGetWindowAttribute([Windows3]::GetForegroundWindow(), 9, [ref] $r, 16) | Out-Null
	$image = New-Object Drawing.Bitmap ($r.Right - $r.Left), ($r.Bottom - $r.Top)
	[Drawing.Graphics]::FromImage($image).CopyFromScreen($r.Left, $r.Top, 0, 0, $image.Size)
	$image.Save("C:\b\settings-$name.png")
	"settings-${name}: $($image.Width) x $($image.Height)"
}
$main = [Windows3]::GetForegroundWindow()
Add-Type -AssemblyName System.Windows.Forms
[Windows.Forms.SendKeys]::SendWait('^,'); Start-Sleep -Seconds 2
if ([Windows3]::GetForegroundWindow() -eq $main) { 'The settings did not open with the keyboard.' }
else {
	Shoot 'first'
	$settings = [Windows3]::GetForegroundWindow()
	$window = [Windows.Automation.AutomationElement]::FromHandle($settings)
	$items = $window.FindAll('Descendants', (New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::ListItem)))
	"pages: $(@($items | ForEach-Object { $_.Current.Name }) -join ', ')"
	for ($i = 1; $i -lt $items.Count; $i++) {
		$b = $items[$i].Current.BoundingRectangle
		[Input2]::SetCursorPos([int]($b.X + 40), [int]($b.Y + $b.Height / 2)) | Out-Null; [Input2]::Click(); Start-Sleep -Milliseconds 900
		Shoot $i
	}
	[Windows3]::MoveWindow($settings, 60, 60, 620, 460, $true) | Out-Null; Start-Sleep -Milliseconds 900
	Shoot 'small'
}
# Two new bookmarks: the other one is chosen while the cursor is in a field, and one is removed.
$buttonType = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::Button)
$itemType = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::ListItem)
$editType = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::Edit)
function ClickOn($element) {
	if (-not $element) { 'There is nothing to click.'; return }
	$b = $element.Current.BoundingRectangle
	[Input2]::SetCursorPos([int]($b.X + $b.Width / 2), [int]($b.Y + $b.Height / 2)) | Out-Null; [Input2]::Click(); Start-Sleep -Milliseconds 900
}
function Named($names) { $window.FindAll('Descendants', $buttonType) | Where-Object { $names -contains $_.Current.Name } | Sort-Object { $_.Current.BoundingRectangle.Width } | Select-Object -Last 1 }
function Rows { @($window.FindAll('Descendants', $itemType)).Count - $items.Count }
if ($window) {
	[Windows3]::MoveWindow($settings, 60, 60, 1000, 750, $true) | Out-Null; Start-Sleep -Milliseconds 900
	ClickOn $items[1]
	ClickOn (Named 'Add', 'Hinzufügen'); ClickOn (Named 'Add', 'Hinzufügen')
	"bookmarks after adding two: $(Rows)"
	ClickOn $window.FindAll('Descendants', $editType)[2]
	[Windows.Forms.SendKeys]::SendWait('ab')
	ClickOn $window.FindAll('Descendants', $itemType)[$items.Count]
	Shoot 'bookmarks'
	ClickOn (Named 'Remove', 'Entfernen'); Shoot 'remove'
	ClickOn (Named 'Remove', 'Entfernen'); Shoot 'removed'
	"bookmarks after removing one: $(Rows)"
}
# Another folder for downloads.
if ($window) {
	New-Item -ItemType Directory -Force 'C:\b\chosen folder' | Out-Null
	ClickOn $items[4]
	ClickOn ($window.FindAll('Descendants', $buttonType) | Where-Object { $_.Current.Name -match '^(Choose|Auswählen)' } | Select-Object -First 1); Start-Sleep -Seconds 2
	if ([Windows3]::GetForegroundWindow() -eq $settings) { 'No dialog for the folder.' }
	Shoot 'dialog'
	[Windows.Forms.SendKeys]::SendWait('C:\b\chosen folder{ENTER}'); Start-Sleep -Seconds 2
	if ([Windows3]::GetForegroundWindow() -ne $settings) { [Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep -Seconds 2 }
	Shoot 'folder'
}
