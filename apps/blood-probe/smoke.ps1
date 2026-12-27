# Run from repository root in PowerShell 7 on an interactive Windows desktop.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
if (-not ('BloodSmoke' -as [type])) {
    Add-Type @"
using System;
using System.Runtime.InteropServices;
public class BloodSmoke {
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string cls,string title);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h,out int pid);
    [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr h,int n);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h,uint msg,int w,int l);
}
"@
}
function Get-ProbeElements {
    $el = [System.Windows.Automation.AutomationElement]::FromHandle($h)
    $el.FindAll([System.Windows.Automation.TreeScope]::Descendants,[System.Windows.Automation.Condition]::TrueCondition)
}
function Get-ProbeRect($name) {
    $node = $nodes | Where-Object { $_.Current.Name -like $name } | Select-Object -First 1
    if (!$node) { throw "Missing $name" }
    $node.Current.BoundingRectangle
}
function Invoke-ProbeClick($name) {
    $r = Get-ProbeRect $name
    $x = [int]($r.Left + $r.Width * 0.9 - $origin.Left)
    $y = [int]($r.Top + $r.Height / 2 - $origin.Top)
    $pos = $y * 65536 + $x
    $null = [BloodSmoke]::PostMessage($h,513,1,$pos)
    $null = [BloodSmoke]::PostMessage($h,514,0,$pos)
    Start-Sleep -Milliseconds 200
}
$exe = Get-Item ./target/blood-check/anvil-probe.exe
$watch = [Diagnostics.Stopwatch]::StartNew()
$p = Start-Process $exe.FullName -PassThru -WindowStyle Hidden
try {
    do {
        Start-Sleep -Milliseconds 25
        $h = [BloodSmoke]::FindWindow("BloodUiWindowClass","Anvil Blood probe")
        $ownerId = 0
        $null = [BloodSmoke]::GetWindowThreadProcessId($h,[ref]$ownerId)
        if ($watch.ElapsedMilliseconds -gt 10000 -or $p.HasExited) { throw 'No probe window' }
    } until ($ownerId -eq $p.Id)
    "Window handle after $($watch.ElapsedMilliseconds) ms, binary $($exe.Length) bytes"
    Start-Sleep -Milliseconds 500
    $null = [BloodSmoke]::ShowWindowAsync($h,4)
    Start-Sleep -Seconds 2
    $p.Refresh()
    "Small transcript working set $($p.WorkingSet64) bytes"
    $nodes = Get-ProbeElements
    $origin = $nodes[0].Current.BoundingRectangle
    Invoke-ProbeClick 'Ask Anvil'
    foreach ($ch in 'Hello'.ToCharArray()) { $null = [BloodSmoke]::PostMessage($h,258,[int]$ch,1) }
    Start-Sleep -Milliseconds 200
    Invoke-ProbeClick 'Load 1,000 messages'
    Start-Sleep -Seconds 1
    $p.Refresh()
    "Long transcript working set $($p.WorkingSet64) bytes"
    $nodes = Get-ProbeElements
    $null = Get-ProbeRect 'Message 1000 *'
    $first = Get-ProbeRect 'Message 1 *'
    $pos = [int]($first.Top + 10) * 65536 + [int]($first.Left + 10)
    for ($i=0; $i -lt 12; $i++) {
        $null = [BloodSmoke]::PostMessage($h,522,(-120*65536),$pos)
        Start-Sleep -Milliseconds 30
    }
    Start-Sleep -Milliseconds 800
    $nodes = Get-ProbeElements
    $null = Get-ProbeRect 'Draft: Hello'
    $shift = $first.Top - (Get-ProbeRect 'Message 1 *').Top
    if ($shift -le 0) { throw 'No scrolling' }
    "Draft retained, message 1000 found, scroll displacement $shift px"
} finally {
    if (!$p.HasExited) {
        $null = $p.CloseMainWindow()
        if (!$p.WaitForExit(4000)) { $p.Kill(); throw 'Close timed out' }
    }
}
if ($p.ExitCode -ne 0) { throw "Exit $($p.ExitCode)" }
