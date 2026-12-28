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
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint flags);
    [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v);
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
