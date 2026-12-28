# Posts input to, or captures, the main window of one process.
param([int]$ProcessId, [string]$Action, [string]$Value = '')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class Win {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
    [DllImport("user32.dll")] public static extern bool ScreenToClient(IntPtr h, ref POINT p);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint msg, IntPtr w, string l);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint flags);
    [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, IntPtr pid);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint from, uint to, bool attach);
    [DllImport("user32.dll")] public static extern bool GetKeyboardState(byte[] state);
    [DllImport("user32.dll")] public static extern bool SetKeyboardState(byte[] state);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
}
"@
[void][Win]::SetProcessDpiAwarenessContext([IntPtr](-4))
$handle = (Get-Process -Id $ProcessId).MainWindowHandle
if ($handle -eq 0) { throw 'No window' }
$scale = [Win]::GetDpiForWindow($handle) / 96.0
function Send([uint32]$msg, [long]$w, [long]$l) { [void][Win]::PostMessage($handle, $msg, [IntPtr]$w, [IntPtr]$l) }
switch ($Action) {
    'click' {
        $x, $y = $Value.Split(',') | ForEach-Object { [int]([double]$_ * $scale) }
        $pos = ($y -shl 16) -bor $x
        Send 0x200 0 $pos
        Send 0x201 1 $pos
        Send 0x202 0 $pos
    }
    'type' { foreach ($c in $Value.ToCharArray()) { Send 0x102 ([int]$c) 1 } }
    'wheel' {
        # x,y,notches: positive notches scroll towards the top.
        $x, $y, $notches = $Value.Split(',')
        $point = New-Object Win+POINT
        $point.X = [int]([double]$x * $scale); $point.Y = [int]([double]$y * $scale)
        [void][Win]::ClientToScreen($handle, [ref]$point)
        Send 0x200 0 (([int]([double]$y * $scale) -shl 16) -bor [int]([double]$x * $scale))
        Send 0x20A ([long](120 * [int]$notches) -shl 16) (($point.Y -shl 16) -bor ($point.X -band 0xFFFF))
    }
    'enter' { Send 0x100 0x0D 1; Send 0x101 0x0D 0xC0000001L }
    { $_ -in 'invoke','click-name','click-prefix','expect','uia-tree' } {
        Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
        $root = [System.Windows.Automation.AutomationElement]::FromHandle($handle)
        $condition = [System.Windows.Automation.Condition]::TrueCondition
        $descendants = [System.Windows.Automation.TreeScope]::Descendants
        if ($Action -in 'invoke','click-name','expect') {
            $condition = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::NameProperty), $Value
        }
        $elements = $root.FindAll($descendants, $condition)
        if ($Action -eq 'uia-tree') {
            foreach ($element in $elements) {
                $name = $element.Current.Name
                if ($name) { "$($element.Current.ControlType.ProgrammaticName) $name" }
            }
            break
        }
        if ($elements.Count -eq 0) { throw "Missing UI Automation element '$Value'" }
        if ($Action -eq 'expect') { break }
        $invoked = $false
        foreach ($element in $elements) {
            if ($Action -eq 'click-prefix' -and -not $element.Current.Name.StartsWith($Value, [StringComparison]::Ordinal)) { continue }
            $pattern = $null
            if ($element.Current.IsEnabled -and $element.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$pattern)) {
                if ($Action -eq 'invoke') {
                    $pattern.Invoke()
                } else {
                    $box = $element.Current.BoundingRectangle
                    if ($box.IsEmpty) { continue }
                    $point = New-Object Win+POINT
                    $point.X = [int]($box.Left + $box.Width / 2)
                    $point.Y = [int]($box.Top + $box.Height / 2)
                    if (-not [Win]::ScreenToClient($handle, [ref]$point)) { continue }
                    $client = New-Object Win+RECT
                    [void][Win]::GetClientRect($handle, [ref]$client)
                    if ($point.X -lt 0 -or $point.X -ge $client.Right -or $point.Y -lt 0 -or $point.Y -ge $client.Bottom) { continue }
                    $pos = ($point.Y -shl 16) -bor $point.X
                    Send 0x200 0 $pos
                    Send 0x201 1 $pos
                    Send 0x202 0 $pos
                }
                $invoked = $true
                break
            }
        }
        if (-not $invoked) { throw "No invokable UI Automation element '$Value'" }
    }
    'key' {
        # "ctrl+shift+a", "escape", "tab" and so on. Modifier state is set only on
        # the target window's input queue, never injected globally.
        $names = @{ escape = 0x1B; tab = 0x09; enter = 0x0D; backspace = 0x08; up = 0x26; down = 0x28; left = 0x25; right = 0x27; home = 0x24; end = 0x23; delete = 0x2E }
        $parts = $Value.ToLower().Split('+')
        $last = $parts[$parts.Length - 1]
        $vk = if ($names.ContainsKey($last)) { $names[$last] } else { [int][char]$last.ToUpper() }
        $target = [Win]::GetWindowThreadProcessId($handle, [IntPtr]::Zero)
        $mine = [Win]::GetCurrentThreadId()
        [void][Win]::AttachThreadInput($mine, $target, $true)
        $state = New-Object byte[] 256
        [void][Win]::GetKeyboardState($state)
        if ($parts -contains 'ctrl') { $state[0x11] = 0x80; $state[0xA2] = 0x80 }
        if ($parts -contains 'shift') { $state[0x10] = 0x80; $state[0xA0] = 0x80 }
        [void][Win]::SetKeyboardState($state)
        Send 0x100 $vk 1
        Send 0x101 $vk 0xC0000001L
        Start-Sleep -Milliseconds 300
        foreach ($i in 0x10, 0x11, 0xA0, 0xA2) { $state[$i] = 0 }
        [void][Win]::SetKeyboardState($state)
        [void][Win]::AttachThreadInput($mine, $target, $false)
    }
    'resize' {
        $w, $h = $Value.Split(',') | ForEach-Object { [int]([double]$_ * $scale) }
        $outer = New-Object Win+RECT; $client = New-Object Win+RECT
        [void][Win]::GetWindowRect($handle, [ref]$outer)
        [void][Win]::GetClientRect($handle, [ref]$client)
        $w += ($outer.Right - $outer.Left) - $client.Right
        $h += ($outer.Bottom - $outer.Top) - $client.Bottom
        [void][Win]::SetWindowPos($handle, [IntPtr]::Zero, 0, 0, $w, $h, 0x0016)
    }
    'dialog' {
        # "<dialog title>|<path>": fills the file name of this app's own file dialog.
        $title, $path = $Value.Split('|')
        Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
        $root = [System.Windows.Automation.AutomationElement]::RootElement
        $byTitle = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::NameProperty), $title
        $dialog = $null
        foreach ($i in 1..40) {
            $dialog = $root.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $byTitle)
            if ($dialog) { break }
            Start-Sleep -Milliseconds 250
        }
        if (-not $dialog) { throw "No dialog titled $title" }
        $box = [IntPtr]$dialog.Current.NativeWindowHandle
        $edit = $dialog.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) |
            Where-Object { $_.Current.ClassName -eq 'Edit' -and $_.Current.AutomationId -in '1148', '1001' } | Select-Object -First 1
        if (-not $edit) { throw 'No file name box' }
        [void][Win]::SendMessage([IntPtr]$edit.Current.NativeWindowHandle, 0x0C, [IntPtr]::Zero, $path)
        Start-Sleep -Milliseconds 300
        [void][Win]::PostMessage($box, 0x111, [IntPtr]1, [IntPtr]::Zero)
    }
    'close' { Send 0x10 0 0 }
    'shot' {
        $rect = New-Object Win+RECT
        [void][Win]::GetClientRect($handle, [ref]$rect)
        $bitmap = New-Object System.Drawing.Bitmap ($rect.Right, $rect.Bottom)
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        $dc = $graphics.GetHdc()
        [void][Win]::PrintWindow($handle, $dc, 3)
        $graphics.ReleaseHdc($dc)
        $bitmap.Save($Value, [System.Drawing.Imaging.ImageFormat]::Png)
        $graphics.Dispose()
        $bitmap.Dispose()
        "shot $($rect.Right)x$($rect.Bottom) scale $scale"
    }
    default { throw "Unknown action $Action" }
}
