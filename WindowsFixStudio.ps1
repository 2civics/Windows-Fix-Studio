<#PSScriptInfo

.VERSION 1.0.2

.GUID 9c4f2a18-7d31-4b6e-a502-61e9f8c31b40

.AUTHOR waresoft

.COMPANYNAME waresoft

.COPYRIGHT Licensed under the MIT License — Copyright (c) 2026 Danny Wareham (waresoft / 2civics)

.TAGS PowerShell Windows Windows10 Windows11 FluentUI WPF DISM SFC WinSxS Diagnostics Network Recovery Repair SysAdmin

.LICENSEURI https://opensource.org/licenses/MIT

.PROJECTURI https://github.com/2civics/Windows-Fix-Studio

.RELEASENOTES
v1.0.2 
- Now signed with Microsoft Azure Artifact Signing (Authenticode). No functional changes from the previous version.

# Release Notes (v1.0.1)
# - Cleaner category buttons: Category names and command counts now stay neatly separated instead of overlapping on smaller screens.
# - Smoother window resizing: Longer category names now shorten cleanly with "..." when the window is narrowed.
# - Fixed "&" display typo: Corrected "7. Updates & Security" so it displays "&" instead of "&amp;".
v1.0.0 (Initial Release):
- Clean Windows 10 and 11 desktop interface with Light, Dark, and Auto theme support.
- Automated DISM and SFC system repair with live progress, a timer, and restart detection.
- Searchable list of 58 Windows repair, network, disk, and recovery commands across 8 categories, complete with dropdowns and folder pickers for drives, saved Wi-Fi networks, local users, and folders.
- Back and Forward navigation (top buttons, Alt+Left/Right, or mouse side buttons), plus Previous and Next buttons to step through commands inside pop-up windows.
- Live output console with one-click copy and log file saving.

#>

<#
.SYNOPSIS
    Fluent Design GUI combining Windows Fix Cheatsheet Commands with Automated DISM & SFC System Repair.
.DESCRIPTION
    A PowerShell desktop app for Windows 10 and 11 that helps you fix common PC issues without memorizing commands. Run an automated DISM and SFC system repair with live progress, check your PC's health at a glance, or search 58 repair, network, disk, and recovery commands with easy dropdowns, folder pickers, dark mode, and saveable logs.





.PARAMETER Theme
    Initial theme preference: Auto (default), Light, or Dark.
.PARAMETER AutoStartPipeline
    Automatically opens the DISM & SFC Pipeline tab and starts maintenance upon launch.
.PARAMETER HiddenHost
    Internal flag used when re-launching elevated with a hidden console window.
#>

[CmdletBinding()]
param(
    [ValidateSet('Auto', 'Light', 'Dark')]
    [string]$Theme = 'Auto',
    [switch]$AutoStartPipeline,
    [switch]$HiddenHost
)

#region Auto-Elevation (PowerShell 5.1 & 7.x compatible)
$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $IsAdmin) {
    if ([string]::IsNullOrEmpty($PSCommandPath)) {
        Write-Warning "This script must be run as Administrator. Save as a .ps1 file or run from an elevated session."
        return
    }
    $ExePath = $null
    try { $ExePath = (Get-Process -Id $PID -ErrorAction Stop).Path } catch { }
    if ([string]::IsNullOrEmpty($ExePath)) {
        $ExePath = if ($PSVersionTable.PSVersion.Major -ge 6) { "pwsh.exe" } else { Join-Path $PSHOME "powershell.exe" }
    }
    $ArgList = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -Theme $Theme -HiddenHost"
    if ($AutoStartPipeline) { $ArgList += " -AutoStartPipeline" }
    try { Start-Process -FilePath $ExePath -ArgumentList $ArgList -Verb RunAs -WindowStyle Hidden }
    catch { Write-Warning "Elevation was cancelled or failed: $($_.Exception.Message)" }
    exit
}

$script:InitTheme = $Theme
$script:InitAutoStart = [bool]$AutoStartPipeline
$script:InitHiddenHost = [bool]$HiddenHost

$MainUiScript = {
    param([string]$InitialTheme, [bool]$AutoStartFlag, [bool]$HiddenHostFlag)

    try {
        Set-StrictMode -Version Latest
        $ErrorActionPreference = "Stop"
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

        #region Inline C# Helpers (C# 5.0 syntax for 100% PS 5.1 & PS 7.x compatibility)
        if (-not ("FluentFixStudio.NativeMethods" -as [type])) {
            Add-Type -TypeDefinition @"
using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace FluentFixStudio
{
    [StructLayout(LayoutKind.Sequential)]
    public struct MARGINS { public int cxLeftWidth; public int cxRightWidth; public int cyTopHeight; public int cyBottomHeight; }

    public static class NativeMethods
    {
        public const int DWMWA_USE_IMMERSIVE_DARK_MODE_BEFORE_20H1 = 19;
        public const int DWMWA_USE_IMMERSIVE_DARK_MODE = 20;
        public const int DWMWA_WINDOW_CORNER_PREFERENCE = 33;
        public const int DWMWA_SYSTEMBACKDROP_TYPE = 38;
        public const int DWMWA_MICA_EFFECT = 1029;
        public const int DWMSBT_MAINWINDOW = 2;

        [DllImport("dwmapi.dll", PreserveSig = true)]
        public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
        [DllImport("dwmapi.dll", PreserveSig = true)]
        public static extern int DwmExtendFrameIntoClientArea(IntPtr hwnd, ref MARGINS pMarInset);
        [DllImport("kernel32.dll")]
        public static extern IntPtr GetConsoleWindow();
        [DllImport("kernel32.dll")]
        public static extern uint GetConsoleProcessList(uint[] processList, uint processCount);
        [DllImport("user32.dll")]
        public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

        public const int GWL_STYLE = -16;
        public const int WS_SYSMENU = 0x00080000;
        public const uint SWP_NOMOVE = 0x0002;
        public const uint SWP_NOSIZE = 0x0001;
        public const uint SWP_NOZORDER = 0x0004;
        public const uint SWP_FRAMECHANGED = 0x0020;

        [DllImport("user32.dll", SetLastError = true)]
        public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
        [DllImport("user32.dll", SetLastError = true)]
        public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);
        [DllImport("user32.dll", SetLastError = true)]
        public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

        public static void HideNativeCaptionButtons(IntPtr hwnd)
        {
            if (hwnd == IntPtr.Zero) return;
            int style = GetWindowLong(hwnd, GWL_STYLE);
            SetWindowLong(hwnd, GWL_STYLE, style & ~WS_SYSMENU);
            SetWindowPos(hwnd, IntPtr.Zero, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED);
        }

public static void HideConsoleIfOwned(bool forceIfNotTerminal)
        {
            try
            {
                IntPtr hConsole = GetConsoleWindow();
                if (hConsole != IntPtr.Zero) ShowWindow(hConsole, 0);
            }
            catch { }
        }
    }

    public sealed class ProcessOutputItem
    {
        public bool IsError;
        public string Line;
        public ProcessOutputItem(bool isError, string line) { IsError = isError; Line = line; }
    }

    public sealed class ProcessRunner
    {
        private Process _currentProcess;
        private readonly object _procLock = new object();
        private volatile bool _cancelRequested = false;

        public void RequestCancel()
        {
            _cancelRequested = true;
            lock (_procLock)
            {
                if (_currentProcess != null) { try { if (!_currentProcess.HasExited) _currentProcess.Kill(); } catch { } }
            }
        }
        public bool IsCancelRequested { get { return _cancelRequested; } }
        public void ResetCancel() { _cancelRequested = false; }

        private static void ReadStreamLoop(StreamReader reader, bool isError, ConcurrentQueue<ProcessOutputItem> queue)
        {
            char[] buffer = new char[1024];
            StringBuilder sb = new StringBuilder();
            try
            {
                int read;
                while ((read = reader.Read(buffer, 0, buffer.Length)) > 0)
                {
                    for (int i = 0; i < read; i++)
                    {
                        char c = buffer[i];
                        if (c == '\r' || c == '\n') { if (sb.Length > 0) { queue.Enqueue(new ProcessOutputItem(isError, sb.ToString())); sb.Length = 0; } }
                        else { sb.Append(c); }
                    }
                }
                if (sb.Length > 0) queue.Enqueue(new ProcessOutputItem(isError, sb.ToString()));
            }
            catch { }
        }

        public Process StartProcess(string fileName, string arguments, bool useUnicodeEncoding, ConcurrentQueue<ProcessOutputItem> outputQueue)
        {
            return StartProcess(fileName, arguments, useUnicodeEncoding, outputQueue, null);
        }

        public Process StartProcess(string fileName, string arguments, bool useUnicodeEncoding, ConcurrentQueue<ProcessOutputItem> outputQueue, string standardInputLine)
        {
            ProcessStartInfo psi = new ProcessStartInfo();
            psi.FileName = fileName; psi.Arguments = arguments; psi.UseShellExecute = false;
            psi.CreateNoWindow = true; psi.RedirectStandardOutput = true; psi.RedirectStandardError = true;
            if (!string.IsNullOrEmpty(standardInputLine)) psi.RedirectStandardInput = true;
            if (useUnicodeEncoding) { psi.StandardOutputEncoding = Encoding.Unicode; psi.StandardErrorEncoding = Encoding.Unicode; }

            Process proc = new Process();
            proc.StartInfo = psi;
            lock (_procLock) { if (_cancelRequested) return null; _currentProcess = proc; }
            proc.Start();

            if (!string.IsNullOrEmpty(standardInputLine))
            {
                try { proc.StandardInput.WriteLine(standardInputLine); proc.StandardInput.Flush(); proc.StandardInput.Close(); } catch { }
            }

            Thread outThread = new Thread(delegate() { ReadStreamLoop(proc.StandardOutput, false, outputQueue); });
            outThread.IsBackground = true; outThread.Start();
            Thread errThread = new Thread(delegate() { ReadStreamLoop(proc.StandardError, true, outputQueue); });
            errThread.IsBackground = true; errThread.Start();
            return proc;
        }

        public void ClearCurrentProcess() { lock (_procLock) { _currentProcess = null; } }
    }
}
"@
        }

        if (-not ("FluentFixStudio.FolderPicker" -as [type])) {
            Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

namespace FluentFixStudio
{
    [ComImport, Guid("DC1C5A9C-E88A-4DDE-A5A1-60F82A20AEF7")]
    internal class FileOpenDialogRCW { }

    [ComImport, Guid("42f85136-db7e-439c-85f1-e4075d135fc8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IFileDialog
    {
        [PreserveSig] int Show([In] IntPtr parent);
        void SetFileTypes(uint cFileTypes, IntPtr rgFilterSpec);
        void SetFileTypeIndex(uint iFileType);
        void GetFileTypeIndex(out uint piFileType);
        void Advise(IntPtr pfde, out uint pdwCookie);
        void Unadvise(uint dwCookie);
        void SetOptions(uint fos);
        void GetOptions(out uint fos);
        void SetDefaultFolder(IShellItem psi);
        void SetFolder(IShellItem psi);
        void GetFolder(out IShellItem ppsi);
        void GetCurrentSelection(out IShellItem ppsi);
        void SetFileName([In, MarshalAs(UnmanagedType.LPWStr)] string pszName);
        void GetFileName([MarshalAs(UnmanagedType.LPWStr)] out string pszName);
        void SetTitle([In, MarshalAs(UnmanagedType.LPWStr)] string pszTitle);
        void SetOkButtonLabel([In, MarshalAs(UnmanagedType.LPWStr)] string pszText);
        void SetFileNameLabel([In, MarshalAs(UnmanagedType.LPWStr)] string pszLabel);
        void GetResult(out IShellItem ppsi);
        void AddPlace(IShellItem psi, int alignment);
        void SetDefaultExtension([In, MarshalAs(UnmanagedType.LPWStr)] string pszDefaultExtension);
        void Close(int hr);
        void SetClientGuid(ref Guid guid);
        void ClearClientData();
        void SetFilter(IntPtr pFilter);
    }

    [ComImport, Guid("43826d1e-e718-42ee-bc55-a1e261c37bfe"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IShellItem
    {
        void BindToHandler(IntPtr pbc, ref Guid bhid, ref Guid riid, out IntPtr ppv);
        void GetParent(out IShellItem ppsi);
        void GetDisplayName(uint sigdnName, [MarshalAs(UnmanagedType.LPWStr)] out string ppszName);
        void GetAttributes(uint sfgaoMask, out uint psfgaoAttribs);
        void Compare(IShellItem psi, uint hint, out int piOrder);
    }

    public static class FolderPicker
    {
        public static string PickFolder(IntPtr ownerHwnd, string title)
        {
            IFileDialog dialog = (IFileDialog)(new FileOpenDialogRCW());
            try
            {
                uint options;
                dialog.GetOptions(out options);
                dialog.SetOptions(options | 0x00000020 | 0x00000040);
                if (!string.IsNullOrEmpty(title)) dialog.SetTitle(title);
                if (dialog.Show(ownerHwnd) == 0)
                {
                    IShellItem item;
                    dialog.GetResult(out item);
                    if (item != null)
                    {
                        string path;
                        item.GetDisplayName(0x80058000, out path);
                        Marshal.ReleaseComObject(item);
                        return path;
                    }
                }
                return null;
            }
            finally { Marshal.ReleaseComObject(dialog); }
        }
    }
}
"@
        }
        #endregion

        try {
            [FluentFixStudio.NativeMethods]::HideConsoleIfOwned($HiddenHostFlag)
            if (-not [string]::IsNullOrEmpty($env:WT_SESSION)) {
                $oldTitle = $Host.UI.RawUI.WindowTitle
                $tagTitle = "WFS_HIDE_" + [Guid]::NewGuid().ToString("N")
                $Host.UI.RawUI.WindowTitle = $tagTitle
                Start-Sleep -Milliseconds 60
                $wtProc = Get-Process -Name "WindowsTerminal" -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like "*$tagTitle*" } | Select-Object -First 1
                $Host.UI.RawUI.WindowTitle = $oldTitle
                if ($null -ne $wtProc -and $wtProc.MainWindowHandle -ne [IntPtr]::Zero) {
                    $null = [FluentFixStudio.NativeMethods]::ShowWindow($wtProc.MainWindowHandle, 0)
                }
            }
        } catch { }

        #region Environment, Theme & Dynamic Lookup Helpers
        $OsBuild = [Environment]::OSVersion.Version.Build
        $IsWin11 = ($OsBuild -ge 22000)
        $SupportsMica22H2 = ($OsBuild -ge 22621)
        $PsBadgeText = if ($PSVersionTable.PSVersion.Major -ge 6) { "PS $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)" } else { "PS 5.1" }
        $WinBadgeText = if ($IsWin11) { "Windows 11" } else { "Windows 10" }

        $SystemDir = if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) { Join-Path $env:WINDIR "Sysnative" } else { Join-Path $env:WINDIR "System32" }
        $DismExePath = Join-Path $SystemDir "dism.exe"
        $SfcExePath  = Join-Path $SystemDir "sfc.exe"
        $CmdExePath  = Join-Path $SystemDir "cmd.exe"
        $WinTempGlob = Join-Path $env:WINDIR "Temp\*.*"

        $CurrentPsExe = $null
        try {
            $procPath = (Get-Process -Id $PID -ErrorAction Stop).Path
            if ($procPath -match "(?i)(pwsh|powershell)\.exe$") { $CurrentPsExe = $procPath }
        } catch { }
        if ([string]::IsNullOrEmpty($CurrentPsExe)) {
            if ($PSVersionTable.PSVersion.Major -ge 6) {
                $pwshCandidate = Join-Path $PSHOME "pwsh.exe"
                $CurrentPsExe = if (Test-Path -LiteralPath $pwshCandidate) { $pwshCandidate } else { "pwsh.exe" }
            } else {
                $CurrentPsExe = Join-Path $SystemDir "WindowsPowerShell\v1.0\powershell.exe"
            }
        }

        $script:DriveMediaCache = @{}

        function Format-QuotedPathForCli([string]$RawPath) {
            $p = if ($null -eq $RawPath) { "" } else { $RawPath.Trim().Trim('"') }
            if ([string]::IsNullOrWhiteSpace($p)) { return '""' }
            if ($p -match "^[A-Za-z]:\\$") { return "`"$p\`"" }
            if ($p -match "^[A-Za-z]:$") { return "`"$p\\`"" }
            return "`"$($p.TrimEnd('\'))`""
        }

        function Format-CleanFolderPath([string]$RawPath) {
            $p = if ($null -eq $RawPath) { "" } else { $RawPath.Trim().Trim('"') }
            if ([string]::IsNullOrWhiteSpace($p)) { return "" }
            if ($p -match "^[A-Za-z]:\\$") { return $p }
            if ($p -match "^[A-Za-z]:$") { return "$p\" }
            return $p.TrimEnd('\')
        }

        function Get-DriveMediaType([string]$Drive) {
            $drv = if ([string]::IsNullOrWhiteSpace($Drive)) { $env:SystemDrive } else { $Drive.Trim() }
            if ($drv -match "^[A-Za-z]$") { $drv += ":" }
            $letter = $drv.TrimEnd(':').ToUpperInvariant()
            if ($script:DriveMediaCache.ContainsKey($letter)) { return $script:DriveMediaCache[$letter] }

            $mediaType = "Unspecified"
            try {
                $part = Get-Partition -DriveLetter $letter -ErrorAction Stop | Select-Object -First 1
                if ($null -ne $part) {
                    $disk = $part | Get-Disk -ErrorAction Stop | Select-Object -First 1
                    if ($null -ne $disk) {
                        $phys = @(Get-PhysicalDisk -ErrorAction SilentlyContinue) | Where-Object {
                            ($_.DeviceId -eq [string]$disk.Number) -or
                            (-not [string]::IsNullOrWhiteSpace($disk.UniqueId) -and $_.UniqueId -eq $disk.UniqueId)
                        } | Select-Object -First 1
                        if ($null -ne $phys) {
                            $mt = [string]$phys.MediaType
                            if ($mt -in @("HDD", "SSD")) {
                                $mediaType = $mt
                            } elseif ($null -ne $phys.PSObject.Properties["SpindleSpeed"] -and $null -ne $phys.SpindleSpeed) {
                                if ($phys.SpindleSpeed -eq 0) { $mediaType = "SSD" }
                                elseif ($phys.SpindleSpeed -gt 0) { $mediaType = "HDD" }
                            }
                        }
                    }
                }
            } catch { }

            $script:DriveMediaCache[$letter] = $mediaType
            return $mediaType
        }

        function Get-OptimizeDriveInfo([string]$Drive) {
            $drv = if ([string]::IsNullOrWhiteSpace($Drive)) { $env:SystemDrive } else { $Drive.Trim() }
            if ($drv -match "^[A-Za-z]$") { $drv += ":" }
            $letter = $drv.TrimEnd(':').ToUpperInvariant()
            $mediaType = Get-DriveMediaType $drv

            if ($mediaType -eq "HDD") {
                return [PSCustomObject]@{
                    Drive      = $drv
                    Letter     = $letter
                    MediaType  = "HDD"
                    FilePath   = $CurrentPsExe
                    Arguments  = "-NoLogo -NoProfile -Command `"Optimize-Volume -DriveLetter $letter -Defrag -Verbose`""
                    DisplayCmd = "Optimize-Volume -DriveLetter $letter -Defrag"
                }
            }
            elseif ($mediaType -eq "SSD") {
                return [PSCustomObject]@{
                    Drive      = $drv
                    Letter     = $letter
                    MediaType  = "SSD"
                    FilePath   = $CurrentPsExe
                    Arguments  = "-NoLogo -NoProfile -Command `"Optimize-Volume -DriveLetter $letter -ReTrim -Verbose`""
                    DisplayCmd = "Optimize-Volume -DriveLetter $letter -ReTrim"
                }
            }
            else {
                return [PSCustomObject]@{
                    Drive      = $drv
                    Letter     = $letter
                    MediaType  = "Unspecified"
                    FilePath   = (Join-Path $SystemDir "defrag.exe")
                    Arguments  = "$drv /O"
                    DisplayCmd = "defrag $drv /O"
                }
            }
        }

        function Get-WindowsSystemThemeIsDark {
            try {
                $key = Get-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" -ErrorAction SilentlyContinue
                if ($null -ne $key -and $null -ne $key.PSObject.Properties["AppsUseLightTheme"]) { return ($key.AppsUseLightTheme -eq 0) }
            } catch { }
            return $false
        }

        function Get-WindowsTransparencyEnabled {
            try {
                $key = Get-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" -ErrorAction SilentlyContinue
                if ($null -ne $key -and $null -ne $key.PSObject.Properties["EnableTransparency"]) { return ($key.EnableTransparency -eq 1) }
            } catch { }
            return $true
        }

        function Get-WindowsAccentColors {
            $result = @{
                LightAccent = [System.Windows.Media.Color]::FromRgb(0, 95, 184); LightAccentHover = [System.Windows.Media.Color]::FromRgb(25, 117, 197)
                DarkAccent  = [System.Windows.Media.Color]::FromRgb(96, 205, 255); DarkAccentHover = [System.Windows.Media.Color]::FromRgb(84, 185, 232)
            }
            try {
                $ak = Get-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent" -ErrorAction SilentlyContinue
                if ($null -ne $ak -and $null -ne $ak.PSObject.Properties["AccentPalette"] -and $null -ne $ak.AccentPalette -and $ak.AccentPalette.Length -ge 24) {
                    [byte[]]$pal = $ak.AccentPalette
                    $da = [System.Windows.Media.Color]::FromRgb($pal[4], $pal[5], $pal[6]); $dh = [System.Windows.Media.Color]::FromRgb($pal[8], $pal[9], $pal[10])
                    $la = [System.Windows.Media.Color]::FromRgb($pal[16], $pal[17], $pal[18]); $lh = [System.Windows.Media.Color]::FromRgb($pal[12], $pal[13], $pal[14])
                    if ((0.299 * $da.R + 0.587 * $da.G + 0.114 * $da.B) -ge 95) { $result.DarkAccent = $da; $result.DarkAccentHover = $dh }
                    if ((0.299 * $la.R + 0.587 * $la.G + 0.114 * $la.B) -le 185) { $result.LightAccent = $la; $result.LightAccentHover = $lh }
                }
            } catch { }
            return $result
        }

        function Get-ContrastForeground([System.Windows.Media.Color]$bgColor) {
            if (((0.299 * $bgColor.R + 0.587 * $bgColor.G + 0.114 * $bgColor.B) / 255.0) -gt 0.58) { return [System.Windows.Media.Color]::FromRgb(0, 0, 0) }
            return [System.Windows.Media.Color]::FromRgb(255, 255, 255)
        }

        function New-AppTaskbarIcon {
            try {
                $dv = New-Object System.Windows.Media.DrawingVisual
                $dc = $dv.RenderOpen()
                $grad = New-Object System.Windows.Media.LinearGradientBrush([System.Windows.Media.Color]::FromRgb(0, 120, 212), [System.Windows.Media.Color]::FromRgb(0, 82, 155), 45)
                $dc.DrawRoundedRectangle($grad, $null, (New-Object System.Windows.Rect(4, 4, 56, 56)), 14, 14)
                $pen = New-Object System.Windows.Media.Pen([System.Windows.Media.Brushes]::White, 4.0)
                $pen.StartLineCap = [System.Windows.Media.PenLineCap]::Round; $pen.EndLineCap = [System.Windows.Media.PenLineCap]::Round; $pen.LineJoin = [System.Windows.Media.PenLineJoin]::Round
                $dc.DrawGeometry($null, $pen, [System.Windows.Media.Geometry]::Parse("M 32,13 L 47,19.5 L 47,32 C 47,41.5 40,48 32,51 C 24,48 17,41.5 17,32 L 17,19.5 Z"))
                $dc.DrawGeometry($null, $pen, [System.Windows.Media.Geometry]::Parse("M 25.5,32.5 L 30,37 L 39,27"))
                $dc.Close()
                $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(64, 64, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
                $rtb.Render($dv)
                return [System.Windows.Media.Imaging.BitmapFrame]::Create($rtb)
            } catch { return $null }
        }

        function Format-SizeGb([double]$bytes) {
            if ($bytes -ge 1TB) { return "{0:N2} TB" -f ($bytes / 1TB) }
            return "{0:N1} GB" -f ($bytes / 1GB)
        }

        function Get-SystemDriveChoices {
            $items = New-Object System.Collections.Generic.List[object]
            try {
                $disks = @(Get-CimInstance Win32_LogicalDisk -Filter "DriveType=2 OR DriveType=3" -ErrorAction SilentlyContinue | Sort-Object DeviceID)
                foreach ($d in $disks) {
                    if ([string]::IsNullOrWhiteSpace($d.DeviceID)) { continue }
                    $lbl = if (-not [string]::IsNullOrWhiteSpace($d.VolumeName)) { $d.VolumeName } elseif ($d.DriveType -eq 2) { "Removable Disk" } else { "Local Disk" }
                    $fs  = if (-not [string]::IsNullOrWhiteSpace($d.FileSystem)) { $d.FileSystem } else { "RAW" }
                    $disp = if ($null -ne $d.Size -and $d.Size -gt 0) {
                        "$($d.DeviceID) - $lbl ($fs, $(Format-SizeGb ([double]$d.FreeSpace)) free / $(Format-SizeGb ([double]$d.Size)))"
                    } else { "$($d.DeviceID) - $lbl ($fs)" }
                    $items.Add([PSCustomObject]@{ Display = $disp; Value = [string]$d.DeviceID })
                }
            } catch { }
            if ($items.Count -eq 0) { $items.Add([PSCustomObject]@{ Display = "$($env:SystemDrive) - System Drive"; Value = "$($env:SystemDrive)" }) }
            return $items.ToArray()
        }

        function Get-WifiProfileChoices {
            $prevEap = $ErrorActionPreference
            $ErrorActionPreference = "Continue"
            $items = New-Object System.Collections.Generic.List[object]
            try {
                $netshExe = Join-Path $SystemDir "netsh.exe"
                if (-not (Test-Path -LiteralPath $netshExe)) {
                    $items.Add([PSCustomObject]@{ Display = "(netsh.exe unavailable)"; Value = "" })
                    return $items.ToArray()
                }
                $connectedSsid = ""
                try {
                    $inConn = $false
                    foreach ($ln in @(& $netshExe wlan show interfaces 2>$null)) {
                        $s = [string]$ln
                        if ($s -match "^\s*State\s*:\s*connected\s*$") { $inConn = $true }
                        elseif ($s -match "^\s*State\s*:") { $inConn = $false }
                        elseif ($inConn -and $s -match "^\s*SSID\s*:\s*(.+)$") { $connectedSsid = $Matches[1].Trim(); break }
                    }
                } catch { }

                $profileNames = New-Object System.Collections.Generic.List[string]
                try {
                    foreach ($ln in @(& $netshExe wlan show profiles 2>$null)) {
                        $s = [string]$ln
                        if ($s -match "^\s*All User Profile\s*:\s*(.+)$") {
                            $pName = $Matches[1].Trim()
                            if (-not [string]::IsNullOrWhiteSpace($pName) -and -not $profileNames.Contains($pName)) { $profileNames.Add($pName) }
                        }
                    }
                } catch { }

                foreach ($ssid in $profileNames) {
                    $auth = ""; $cipher = ""; $connMode = ""
                    try {
                        foreach ($dl in @(& $netshExe wlan show profile name="$ssid" 2>$null)) {
                            $ds = [string]$dl
                            if ($ds -match "^\s*Authentication\s*:\s*(.+)$") { $auth = $Matches[1].Trim() }
                            elseif ($ds -match "^\s*Cipher\s*:\s*(.+)$") { $cipher = $Matches[1].Trim() }
                            elseif ($ds -match "^\s*Connection mode\s*:\s*(.+)$") {
                                $cm = $Matches[1].Trim()
                                $connMode = if ($cm -match "automatically") { "Auto-Connect" } elseif ($cm -match "manually") { "Manual" } else { $cm }
                            }
                        }
                    } catch { }
                    $parts = New-Object System.Collections.Generic.List[string]
                    if (-not [string]::IsNullOrWhiteSpace($auth)) {
                        if (-not [string]::IsNullOrWhiteSpace($cipher) -and $cipher -ne "None") { $parts.Add("$auth/$cipher") } else { $parts.Add($auth) }
                    }
                    if (-not [string]::IsNullOrWhiteSpace($connMode)) { $parts.Add($connMode) }
                    if (-not [string]::IsNullOrWhiteSpace($connectedSsid) -and $ssid -eq $connectedSsid) { $parts.Add("Currently Connected") }
                    $descStr = if ($parts.Count -gt 0) { " ($($parts.ToArray() -join ' | '))" } else { " (Saved Wi-Fi Profile)" }
                    $items.Add([PSCustomObject]@{ Display = "$ssid$descStr"; Value = $ssid })
                }
                if ($items.Count -eq 0) { $items.Add([PSCustomObject]@{ Display = "(No saved Wi-Fi profiles found)"; Value = "" }) }
                return $items.ToArray()
            } finally {
                $ErrorActionPreference = $prevEap
            }
        }

        function Get-LocalUserChoices {
            $prevEap = $ErrorActionPreference
            $ErrorActionPreference = "Continue"
            $items = New-Object System.Collections.Generic.List[object]
            $adminNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

            try {
                foreach ($m in @(Get-LocalGroupMember -SID "S-1-5-32-544" -ErrorAction Stop)) {
                    $n = [string]$m.Name
                    if ($n -match "\\([^\\]+)$") { $n = $Matches[1] }
                    $null = $adminNames.Add($n)
                }
            } catch {
                try {
                    $netExe = Join-Path $SystemDir "net.exe"
                    $inMembers = $false
                    foreach ($ln in @(& $netExe localgroup administrators 2>$null)) {
                        $s = [string]$ln
                        if ($s -match "^-{5,}") { $inMembers = $true; continue }
                        if ($inMembers) {
                            if ($s -match "command completed" -or [string]::IsNullOrWhiteSpace($s)) { continue }
                            $n = $s.Trim()
                            if ($n -match "\\([^\\]+)$") { $n = $Matches[1] }
                            $null = $adminNames.Add($n)
                        }
                    }
                } catch { }
            }

            try {
                $users = @(Get-CimInstance Win32_UserAccount -Filter "LocalAccount=True" -ErrorAction Stop | Sort-Object Disabled, Name)
                foreach ($u in $users) {
                    $uname = [string]$u.Name
                    if ([string]::IsNullOrWhiteSpace($uname)) { continue }
                    $stateStr = if ($u.Disabled) { "Disabled" } else { "Enabled" }
                    $roleStr  = if ($adminNames.Contains($uname)) { "Already Admin" } else { "Standard User" }
                    $parts = @($stateStr, $roleStr)
                    if ($null -ne $u.FullName -and -not [string]::IsNullOrWhiteSpace($u.FullName) -and $u.FullName.Trim() -ne $uname) {
                        $parts += $u.FullName.Trim()
                    }
                    $items.Add([PSCustomObject]@{ Display = "$uname ($($parts -join ' | '))"; Value = $uname })
                }
            } catch {
                try {
                    $netExe = Join-Path $SystemDir "net.exe"
                    $inList = $false
                    foreach ($ln in @(& $netExe user 2>$null)) {
                        $s = [string]$ln
                        if ($s -match "^-{5,}") { $inList = $true; continue }
                        if ($inList) {
                            if ($s -match "command completed" -or [string]::IsNullOrWhiteSpace($s)) { continue }
                            foreach ($tok in ($s.Trim() -split "\s{2,}")) {
                                $un = $tok.Trim()
                                if (-not [string]::IsNullOrWhiteSpace($un)) {
                                    $roleStr = if ($adminNames.Contains($un)) { "Already Admin" } else { "Standard User" }
                                    $items.Add([PSCustomObject]@{ Display = "$un ($roleStr)"; Value = $un })
                                }
                            }
                        }
                    }
                } catch { }
            } finally {
                $ErrorActionPreference = $prevEap
            }

            if ($items.Count -eq 0) {
                $items.Add([PSCustomObject]@{ Display = "(No local user accounts found)"; Value = "" })
            }
            return $items.ToArray()
        }

        function Invoke-NativeFolderPicker([string]$title) {
            try {
                $helper = New-Object System.Windows.Interop.WindowInteropHelper($Window)
                return [FluentFixStudio.FolderPicker]::PickFolder($helper.Handle, $title)
            } catch {
                try {
                    $shell = New-Object -ComObject Shell.Application
                    $folder = $shell.BrowseForFolder(0, $title, 0x0010, 0)
                    if ($null -ne $folder) { return $folder.Self.Path }
                } catch { }
            }
            return $null
        }
        #endregion

        #region Complete 58-Command Catalog (All 8 Cheatsheet Categories)
        function New-CmdParam {
            param([string]$Key, [string]$Label, [string]$Default = "", [string]$Hint = "", [object[]]$Choices = $null, [string]$InputType = "Text", [bool]$Required = $true, [string]$DynamicSource = "")
            return [PSCustomObject]@{ Key = $Key; Label = $Label; Default = $Default; Hint = $Hint; Choices = $Choices; InputType = $InputType; Required = $Required; DynamicSource = $DynamicSource }
        }

        function New-CmdItem {
            param([int]$Id, [int]$CatId, [string]$Category, [string]$Title, [string]$Command, [string]$Description, [string]$ExecType, [string]$Badge, [string]$BadgeTone, [bool]$Caution = $false, [string]$CautionNote = "", [object[]]$Params = @())
            return [PSCustomObject]@{ Id = $Id; CatId = $CatId; Category = $Category; Title = $Title; Command = $Command; Description = $Description; ExecType = $ExecType; Badge = $Badge; BadgeTone = $BadgeTone; Caution = $Caution; CautionNote = $CautionNote; Params = $Params }
        }

        $Script:CommandCatalog = @(
            # 1. SYSTEM REPAIR (5)
            (New-CmdItem 1 1 "System Repair" "Repair System Files (SFC)" "sfc /scannow" "Scans integrity of all protected Windows system files and repairs corrupted versions. (Also included in the DISM & SFC Pipeline tab.)" "SFC" "Integrity Scan" "Info"),
            (New-CmdItem 2 1 "System Repair" "Repair Windows Image (DISM)" "DISM /Online /Cleanup-Image /RestoreHealth" "Repairs Windows Component Store (WinSxS) corruption using Windows Update. (For smart ScanHealth -> RestoreHealth -> Cleanup, use the Pipeline tab.)" "DISM" "Image Repair" "Info"),
            (New-CmdItem 3 1 "System Repair" "Scan and Repair Disk Errors" "chkdsk $($env:SystemDrive) /f /r" "Checks the file system and bad sectors on a selected system drive. For active OS drives like $($env:SystemDrive), /f /r schedules a check on next restart." "CLI" "Disk Repair" "Warn" $true "Running chkdsk /f /r on an active volume schedules a full surface scan at next reboot." @(
                (New-CmdParam -Key "Drive" -Label "Select System Drive" -Default $env:SystemDrive -InputType "Choice" -DynamicSource "Drives"),
                (New-CmdParam -Key "Mode" -Label "Check Mode" -Default "Schedule /f /r on reboot" -InputType "Choice" -Choices @("Schedule /f /r on reboot", "Read-only scan now (no /f /r)"))
            )),
            (New-CmdItem 4 1 "System Repair" "Show Detailed System Info" "systeminfo" "Displays comprehensive OS configuration, BIOS, memory, locale, hotfixes, and network card details." "CLI" "Safe Diagnostic" "Ok"),
            (New-CmdItem 5 1 "System Repair" "Force Immediate Restart" "shutdown /r /f /t 0" "Forces all running applications to close and immediately restarts the computer." "Reboot" "Force Reboot" "Danger" $true "WARNING: This will immediately force-restart Windows and close all open applications without saving!"),

            # 2. NETWORK TROUBLESHOOTING (9)
            (New-CmdItem 6 2 "Network Troubleshooting" "Show Full IP Configuration" "ipconfig /all" "Displays complete TCP/IP configuration for all adapters including MAC addresses, DHCP, and DNS servers." "CLI" "Safe Diagnostic" "Ok"),
            (New-CmdItem 7 2 "Network Troubleshooting" "Release IP Address" "ipconfig /release" "Releases the current DHCP-assigned IPv4 address for all adapters." "CLI" "Drops Network" "Warn" $true "Releasing your IP address will temporarily drop network connectivity until you run ipconfig /renew."),
            (New-CmdItem 8 2 "Network Troubleshooting" "Renew IP Address" "ipconfig /renew" "Requests a fresh DHCP lease and IPv4 configuration from your router or DHCP server." "CLI" "Network Action" "Info"),
            (New-CmdItem 9 2 "Network Troubleshooting" "Clear DNS Resolver Cache" "ipconfig /flushdns" "Purges cached DNS name resolution records so Windows queries fresh DNS entries." "CLI" "Safe Cleanup" "Ok"),
            (New-CmdItem 10 2 "Network Troubleshooting" "Reset Winsock Catalog" "netsh winsock reset" "Resets the Windows Sockets API catalog to default state to fix broken network layers or proxy issues." "CLI" "Network Reset" "Warn" $true "Resetting Winsock restores default socket providers. A system restart is recommended afterward."),
            (New-CmdItem 11 2 "Network Troubleshooting" "Reset TCP/IP Stack" "netsh int ip reset" "Rewrites TCP/IP registry keys to clean defaults to resolve IP stack corruption." "CLI" "Network Reset" "Warn" $true "Resetting TCP/IP clears custom static IP settings and restores DHCP defaults. A restart is recommended."),
            (New-CmdItem 12 2 "Network Troubleshooting" "Connectivity Ping Test" "ping 8.8.8.8" "Sends ICMP echo requests to verify IP reachability and round-trip latency." "CLI" "Safe Diagnostic" "Ok" $false "" @((New-CmdParam -Key "Target" -Label "Target IP or Hostname" -Default "8.8.8.8" -Hint "8.8.8.8"))),
            (New-CmdItem 13 2 "Network Troubleshooting" "Trace Network Route" "tracert google.com" "Traces the hop-by-hop path packets take to reach a remote destination." "CLI" "Safe Diagnostic" "Ok" $false "" @((New-CmdParam -Key "Target" -Label "Target Hostname or IP" -Default "google.com" -Hint "google.com"))),
            (New-CmdItem 14 2 "Network Troubleshooting" "DNS Lookup Query" "nslookup google.com" "Queries your default DNS server (or an optional DNS server IP/domain such as 8.8.8.8) to resolve a domain." "CLI" "Safe Diagnostic" "Ok" $false "" @(
                (New-CmdParam -Key "Target" -Label "Domain or Host to Query" -Default "google.com" -Hint "google.com" -Required $true),
                (New-CmdParam -Key "DnsServer" -Label "Optional DNS Server IP or Domain (leave blank for default)" -Default "" -Hint "e.g. 8.8.8.8 or dns.google" -Required $false)
            )),

            # 3. WIFI & FIREWALL (6)
            (New-CmdItem 15 3 "WiFi & Firewall" "List Saved Wi-Fi Profiles" "netsh wlan show profile" "Lists all wireless network profiles currently stored on this Windows machine." "CLI" "Safe Diagnostic" "Ok"),
            (New-CmdItem 16 3 "WiFi & Firewall" "Delete Saved Wi-Fi Profile" "netsh wlan delete profile name=profile" "Removes a saved wireless network profile and its stored credentials from Windows." "CLI" "Modifies Wi-Fi" "Warn" $true "This permanently removes the selected Wi-Fi profile and stored password from Windows." @(
                (New-CmdParam -Key "Profile" -Label "Select Saved Wi-Fi Profile (SSID & Details)" -Default "" -InputType "Choice" -DynamicSource "WifiProfiles")
            )),
            (New-CmdItem 17 3 "WiFi & Firewall" "Show Network Interfaces" "netsh interface show interface" "Displays admin state, connection state, type, and names of all network interfaces." "CLI" "Safe Diagnostic" "Ok"),
            (New-CmdItem 18 3 "WiFi & Firewall" "Open Windows Firewall Console" "wf.msc" "Launches Windows Defender Firewall with Advanced Security management console." "GUI" "GUI Tool" "Info"),
            (New-CmdItem 19 3 "WiFi & Firewall" "Show Firewall Profile Status" "netsh advfirewall show allprofiles" "Displays state, policy, and logging settings for Domain, Private, and Public firewall profiles." "CLI" "Safe Diagnostic" "Ok"),
            (New-CmdItem 20 3 "WiFi & Firewall" "Enable or Disable All Firewall Profiles" "netsh advfirewall set allprofiles state on/off" "Turns Windows Defender Firewall ON or OFF across Domain, Private, and Public profiles." "CLI" "Security Change" "Danger" $true "Changing firewall state affects Domain, Private, and Public profiles. Turning it OFF exposes the system." @(
                (New-CmdParam -Key "State" -Label "Desired Firewall State" -Default "on" -InputType "Choice" -Choices @("on", "off"))
            )),

            # 4. DISK & FILES (7)
            (New-CmdItem 21 4 "Disk & Files" "Launch Disk Cleanup" "cleanmgr" "Opens the classic Windows Disk Cleanup utility to select and remove system/temporary files." "GUI" "GUI Tool" "Info"),
            (New-CmdItem 22 4 "Disk & Files" "Launch Disk Management" "diskmgmt.msc" "Opens Windows Disk Management for inspecting partitions, volumes, and drive letters." "GUI" "GUI Tool" "Info"),
            (New-CmdItem 23 4 "Disk & Files" "Defragment / Optimize Drive" "defrag $($env:SystemDrive)" "Analyzes and optimizes/defragments HDDs or ReTRIMs SSDs for the selected volume." "CLI" "Storage Opt" "Info" $false "" @(
                (New-CmdParam -Key "Drive" -Label "Select System Drive" -Default $env:SystemDrive -InputType "Choice" -DynamicSource "Drives")
            )),
            (New-CmdItem 24 4 "Disk & Files" "Mirror Directory Tree (Robocopy)" "robocopy source destination /E" "Robustly copies directory trees including empty subdirectories (/E) from Source to Destination." "CLI" "File Copy" "Info" $false "" @(
                (New-CmdParam -Key "Source" -Label "Source Folder" -Default "" -InputType "Folder"),
                (New-CmdParam -Key "Destination" -Label "Destination Folder" -Default "" -InputType "Folder")
            )),
            (New-CmdItem 25 4 "Disk & Files" "Copy Directories & Hidden Files (Xcopy)" "xcopy source destination /E /H /C /I" "Copies directories, subdirectories (/E), hidden/system files (/H), continuing on errors (/C)." "CLI" "File Copy" "Info" $false "" @(
                (New-CmdParam -Key "Source" -Label "Source Folder" -Default "" -InputType "Folder"),
                (New-CmdParam -Key "Destination" -Label "Destination Folder" -Default "" -InputType "Folder")
            )),
            (New-CmdItem 26 4 "Disk & Files" "Purge Windows Temp Files" "del /f /s /q $WinTempGlob" "Force-deletes all files inside $env:WINDIR\Temp recursively and quietly." "CLI" "Cleanup" "Warn" $true "This will force-delete all files inside $WinTempGlob (active locked files will be skipped safely)."),
            (New-CmdItem 27 4 "Disk & Files" "Clear Hidden / Read-Only / System Attributes" "attrib -h -r -s /s /d *.*" "Removes Hidden (-h), Read-Only (-r), and System (-s) attributes across files and folders in a selected directory." "CLI" "File Attributes" "Warn" $true "Only run recursive attrib on a specific folder you intend to unhide (never on C:\Windows or C:\)." @(
                (New-CmdParam -Key "TargetDir" -Label "Target Folder" -Default "" -InputType "Folder")
            )),

            # 5. USERS, TOOLS & SERVICES (9)
            (New-CmdItem 28 5 "Users, Tools & Services" "List Local User Accounts" "net user" "Lists all local user accounts configured on this Windows computer." "CLI" "Safe Diagnostic" "Ok"),
            (New-CmdItem 29 5 "Users, Tools & Services" "Create Local User Account" "net user username password /add" "Creates a new local Windows user account with the specified username and password." "CLI" "Account Change" "Warn" $true "This creates a new local Windows user account on this system." @(
                (New-CmdParam -Key "Username" -Label "New Username" -Default ""),
                (New-CmdParam -Key "Password" -Label "Account Password" -Default "" -InputType "Password")
            )),
            (New-CmdItem 30 5 "Users, Tools & Services" "Add User to Administrators Group" "net localgroup administrators username /add" "Grants full local Administrator privileges to an existing user account." "CLI" "Privilege Change" "Danger" $true "SECURITY CAUTION: This grants full unrestricted local Administrator rights to the specified account." @(
                (New-CmdParam -Key "Username" -Label "Select Local User Account" -Default "" -InputType "Choice" -DynamicSource "LocalUsers")
            )),
            (New-CmdItem 31 5 "Users, Tools & Services" "Enable / Disable Built-in Administrator" "net user administrator /active:yes" "Toggles the built-in Windows Administrator account active status (yes or no)." "CLI" "Account Change" "Danger" $true "Enabling the built-in Administrator account exposes an elevated account (ensure a strong password is set)." @(
                (New-CmdParam -Key "Active" -Label "Account Active State" -Default "yes" -InputType "Choice" -Choices @("yes", "no"))
            )),
            (New-CmdItem 32 5 "Users, Tools & Services" "User Accounts Control Panel" "control userpasswords2" "Opens the classic User Accounts dialog (netplwiz / userpasswords2)." "GUI" "GUI Tool" "Info"),
            (New-CmdItem 33 5 "Users, Tools & Services" "System Configuration (msconfig)" "msconfig" "Opens System Configuration for boot options, services, and diagnostic startup." "GUI" "GUI Tool" "Info"),
            (New-CmdItem 34 5 "Users, Tools & Services" "Services Management Console" "services.msc" "Opens the Windows Services console to start, stop, or configure background services." "GUI" "GUI Tool" "Info"),
            (New-CmdItem 35 5 "Users, Tools & Services" "Open Task Manager" "taskmgr" "Opens Windows Task Manager for live CPU, RAM, disk, network, and startup monitoring." "GUI" "GUI Tool" "Info"),
            (New-CmdItem 36 5 "Users, Tools & Services" "Open Event Viewer" "eventvwr" "Opens Windows Event Viewer to inspect System, Application, and Security logs." "GUI" "GUI Tool" "Info"),

            # 6. BOOT & RECOVERY (8)
            (New-CmdItem 37 6 "Boot & Recovery" "Enumerate All Boot Entries (BCD)" "bcdedit /enum all" "Displays all Boot Configuration Data (BCD) store entries and identifiers." "CLI" "Safe Diagnostic" "Ok"),
            (New-CmdItem 38 6 "Boot & Recovery" "Repair Master Boot Record (WinRE)" "bootrec /fixmbr" "Writes a Windows-compatible MBR to the system partition without overwriting the partition table (WinRE tool)." "WinRE" "WinRE Offline" "Warn" $true "bootrec.exe is a Windows Recovery Environment (WinRE) offline tool and is normally absent in live desktop Windows."),
            (New-CmdItem 39 6 "Boot & Recovery" "Repair Boot Sector (WinRE)" "bootrec /fixboot" "Writes a new boot sector to the system partition using Windows boot code (WinRE tool)." "WinRE" "WinRE Offline" "Warn" $true "bootrec.exe is a Windows Recovery Environment (WinRE) offline tool and is normally absent in live desktop Windows."),
            (New-CmdItem 40 6 "Boot & Recovery" "Scan Disks for Windows Installs (WinRE)" "bootrec /scanos" "Scans all disks for Windows installations not currently listed in the BCD store (WinRE tool)." "WinRE" "WinRE Offline" "Warn" $true "bootrec.exe is a Windows Recovery Environment (WinRE) offline tool and is normally absent in live desktop Windows."),
            (New-CmdItem 41 6 "Boot & Recovery" "Rebuild Boot Configuration Data (WinRE)" "bootrec /rebuildbcd" "Scans disks for compatible Windows installations and rebuilds the BCD store (WinRE tool)." "WinRE" "WinRE Offline" "Warn" $true "bootrec.exe is a Windows Recovery Environment (WinRE) offline tool and is normally absent in live desktop Windows."),
            (New-CmdItem 42 6 "Boot & Recovery" "Recreate Boot Files (bcdboot)" "bcdboot $($env:WINDIR)" "Copies critical boot environment files from the Windows directory to the system partition and updates BCD." "CLI" "Boot Repair" "Danger" $true "Modifying boot configuration files can affect how your PC boots. Verify the Windows directory path." @(
                (New-CmdParam -Key "WinPath" -Label "Windows Directory Path" -Default $env:WINDIR -InputType "Folder")
            )),
            (New-CmdItem 43 6 "Boot & Recovery" "Enable Windows Recovery Environment" "reagentc /enable" "Enables the Windows Recovery Environment (WinRE) boot configuration and checks current status." "CLI" "Recovery Config" "Info"),
            (New-CmdItem 44 6 "Boot & Recovery" "Configure Safe Mode Boot Flag" "bcdedit /set {default} safeboot minimal" "Configures Windows to boot into Minimal Safe Mode on next restart (or removes the safeboot flag)." "CLI" "Boot Mode" "Danger" $true "Setting 'safeboot minimal' boots into Safe Mode on EVERY restart until cleared via /deletevalue." @(
                (New-CmdParam -Key "Action" -Label "Safe Mode Boot Action" -Default "Enable Safe Mode (/set {default} safeboot minimal)" -InputType "Choice" -Choices @("Enable Safe Mode (/set {default} safeboot minimal)", "Disable Safe Mode (/deletevalue {default} safeboot)"))
            )),

            # 7. UPDATES & SECURITY (5)
            (New-CmdItem 45 7 "Updates & Security" "Force Update Detection (Legacy)" "wuauclt /detectnow" "Signals the legacy Windows Update agent to check for updates (Windows 10/11 primarily uses usoclient)." "CLI" "Windows Update" "Info"),
            (New-CmdItem 46 7 "Updates & Security" "Scan for Windows Updates (USOClient)" "usoclient startscan" "Triggers Update Session Orchestrator (USO) to scan for available Windows updates in the background." "CLI" "Windows Update" "Info"),
            (New-CmdItem 47 7 "Updates & Security" "Install Downloaded Windows Updates" "usoclient startinstall" "Instructs Update Session Orchestrator to begin installing downloaded Windows updates." "CLI" "Windows Update" "Warn" $true "This triggers installation of pending Windows updates, which may prompt or require a restart."),
            (New-CmdItem 48 7 "Updates & Security" "Launch System Restore Wizard" "rstrui" "Opens System Restore to inspect or roll back Windows to a previous restore point." "GUI" "GUI Tool" "Info"),
            (New-CmdItem 49 7 "Updates & Security" "Open Windows Security Settings" "explorer ms-settings:windowsdefender" "Opens the Windows Security / Microsoft Defender settings page." "GUI" "GUI Tool" "Info"),

            # 8. POWERSHELL ADMIN (9)
            (New-CmdItem 50 8 "PowerShell Admin" "Latest 20 System Event Logs" "Get-EventLog -LogName System -Newest 20" "Retrieves the 20 most recent System event log entries (automatically uses Get-WinEvent on PowerShell 7.x)." "PS" "PowerShell" "Ok"),
            (New-CmdItem 51 8 "PowerShell Admin" "List All Running Services" "Get-Service | Where-Object {`$_.Status -eq 'Running'}" "Enumerates all Windows services currently in the Running state." "PS" "PowerShell" "Ok"),
            (New-CmdItem 52 8 "PowerShell Admin" "Restart Print Spooler Service" "Restart-Service Spooler" "Stops and restarts the Windows Print Spooler service to clear stuck print jobs." "PS" "Service Restart" "Warn" $true "Restarting the Print Spooler service will interrupt any active printing jobs currently in progress."),
            (New-CmdItem 53 8 "PowerShell Admin" "Top 10 Processes by Cumulative CPU" "Get-Process | Sort CPU -Descending | Select -First 10" "Lists the top 10 processes sorted by cumulative processor time." "PS" "PowerShell" "Ok"),
            (New-CmdItem 54 8 "PowerShell Admin" "Show Physical Disks" "Get-Disk" "Displays physical disk numbers, friendly names, partition styles, sizes, and operational health." "PS" "PowerShell" "Ok"),
            (New-CmdItem 55 8 "PowerShell Admin" "Show Network Adapters" "Get-NetAdapter" "Displays basic network adapter properties, status, MAC addresses, and link speeds." "PS" "PowerShell" "Ok"),
            (New-CmdItem 56 8 "PowerShell Admin" "Test Network Connection" "Test-Connection google.com" "Tests ICMP connectivity and measures response latency via PowerShell (4 pings)." "PS" "PowerShell" "Ok" $false "" @((New-CmdParam -Key "Target" -Label "Target Host or IP" -Default "google.com"))),
            (New-CmdItem 57 8 "PowerShell Admin" "List Installed Windows HotFixes" "Get-HotFix" "Lists installed Windows updates and security hotfixes with KB IDs and install dates." "PS" "PowerShell" "Ok"),
            (New-CmdItem 58 8 "PowerShell Admin" "Get Full Computer Hardware & OS Info" "Get-ComputerInfo" "Gathers comprehensive hardware, BIOS, OS, and Windows system properties via PowerShell." "PS" "PowerShell" "Ok")
        )
        #endregion

        #region Fluent Design XAML Definition
        [string]$Xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Windows Fix &amp; Diagnostic Studio"
        Width="1240" Height="820" MinWidth="1020" MinHeight="660"
        WindowStartupLocation="CenterScreen" WindowStyle="SingleBorderWindow" Background="Transparent"
        FontFamily="Segoe UI Variable Text, Segoe UI" UseLayoutRounding="True" SnapsToDevicePixels="True"
        TextOptions.TextFormattingMode="Ideal" TextOptions.TextRenderingMode="ClearType">
    <WindowChrome.WindowChrome>
        <WindowChrome CaptionHeight="48" ResizeBorderThickness="6" GlassFrameThickness="-1" CornerRadius="8" UseAeroCaptionButtons="False"/>
    </WindowChrome.WindowChrome>
    <Window.Resources>
        <SolidColorBrush x:Key="WindowBgBrush" Color="#F3F3F3"/><SolidColorBrush x:Key="SidebarBgBrush" Color="#EBEBED"/>
        <SolidColorBrush x:Key="CardBgBrush" Color="#CCFFFFFF"/><SolidColorBrush x:Key="CardSubtleBgBrush" Color="#66FFFFFF"/>
        <SolidColorBrush x:Key="CardBorderBrush" Color="#1A000000"/><SolidColorBrush x:Key="DividerBrush" Color="#16000000"/>
        <SolidColorBrush x:Key="ControlBgBrush" Color="#C0FFFFFF"/><SolidColorBrush x:Key="ControlHoverBrush" Color="#EBFFFFFF"/>
        <SolidColorBrush x:Key="ControlPressedBrush" Color="#88EBEBEB"/><SolidColorBrush x:Key="ControlBorderBrush" Color="#24000000"/>
        <SolidColorBrush x:Key="SubtleHoverBrush" Color="#10000000"/><SolidColorBrush x:Key="NavActiveBrush" Color="#1D005FB8"/>
        <SolidColorBrush x:Key="TextPrimaryBrush" Color="#1A1A1A"/><SolidColorBrush x:Key="TextSecondaryBrush" Color="#5A5A5A"/>
        <SolidColorBrush x:Key="TextMutedBrush" Color="#888888"/><SolidColorBrush x:Key="AccentBrush" Color="#005FB8"/>
        <SolidColorBrush x:Key="AccentHoverBrush" Color="#1975C5"/><SolidColorBrush x:Key="AccentTextBrush" Color="#FFFFFF"/>
        <SolidColorBrush x:Key="AccentSubtleBgBrush" Color="#1A005FB8"/><SolidColorBrush x:Key="ProgressTrackBrush" Color="#1F000000"/>
        <SolidColorBrush x:Key="LogBgBrush" Color="#CCFAFAFA"/><SolidColorBrush x:Key="SuccessBrush" Color="#0F7B0F"/>
        <SolidColorBrush x:Key="SuccessBgBrush" Color="#1A0F7B0F"/><SolidColorBrush x:Key="WarningBrush" Color="#9D5D00"/>
        <SolidColorBrush x:Key="WarningBgBrush" Color="#1E9D5D00"/><SolidColorBrush x:Key="DangerBrush" Color="#C42B1C"/>
        <SolidColorBrush x:Key="DangerBgBrush" Color="#1EC42B1C"/><SolidColorBrush x:Key="ScrollThumbBrush" Color="#4D808080"/>
        <SolidColorBrush x:Key="ThemeSwitchTrackBrush" Color="#16000000"/><SolidColorBrush x:Key="ThemeSwitchActiveBrush" Color="#FFFFFF"/>
        <SolidColorBrush x:Key="ModalBackdropBrush" Color="#99000000"/><SolidColorBrush x:Key="ModalCardBgBrush" Color="#FFFFFF"/>

        <Style x:Key="FluentPrimaryButton" TargetType="Button">
            <Setter Property="Background" Value="{DynamicResource AccentBrush}"/><Setter Property="Foreground" Value="{DynamicResource AccentTextBrush}"/>
            <Setter Property="BorderThickness" Value="1"/><Setter Property="BorderBrush" Value="#26FFFFFF"/>
            <Setter Property="Padding" Value="16,8"/><Setter Property="FontSize" Value="12.5"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
                <Border x:Name="RootBorder" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                <ControlTemplate.Triggers>
                    <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="RootBorder" Property="Background" Value="{DynamicResource AccentHoverBrush}"/></Trigger>
                    <Trigger Property="IsPressed" Value="True"><Setter TargetName="RootBorder" Property="Opacity" Value="0.88"/></Trigger>
                    <Trigger Property="IsEnabled" Value="False"><Setter TargetName="RootBorder" Property="Opacity" Value="0.45"/></Trigger>
                </ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style x:Key="FluentSecondaryButton" TargetType="Button">
            <Setter Property="Background" Value="{DynamicResource ControlBgBrush}"/><Setter Property="Foreground" Value="{DynamicResource TextPrimaryBrush}"/>
            <Setter Property="BorderThickness" Value="1"/><Setter Property="BorderBrush" Value="{DynamicResource ControlBorderBrush}"/>
            <Setter Property="Padding" Value="13,7"/><Setter Property="FontSize" Value="12.5"/><Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
                <Border x:Name="RootBorder" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                <ControlTemplate.Triggers>
                    <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="RootBorder" Property="Background" Value="{DynamicResource ControlHoverBrush}"/></Trigger>
                    <Trigger Property="IsPressed" Value="True"><Setter TargetName="RootBorder" Property="Background" Value="{DynamicResource ControlPressedBrush}"/></Trigger>
                    <Trigger Property="IsEnabled" Value="False"><Setter TargetName="RootBorder" Property="Opacity" Value="0.4"/></Trigger>
                </ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style x:Key="FluentCautionButton" TargetType="Button">
            <Setter Property="Background" Value="{DynamicResource WarningBgBrush}"/><Setter Property="Foreground" Value="{DynamicResource WarningBrush}"/>
            <Setter Property="BorderThickness" Value="1"/><Setter Property="BorderBrush" Value="{DynamicResource WarningBrush}"/>
            <Setter Property="Padding" Value="13,7"/><Setter Property="FontSize" Value="12.5"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
                <Border x:Name="RootBorder" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                <ControlTemplate.Triggers>
                    <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="RootBorder" Property="Opacity" Value="0.86"/></Trigger>
                    <Trigger Property="IsPressed" Value="True"><Setter TargetName="RootBorder" Property="Opacity" Value="0.72"/></Trigger>
                    <Trigger Property="IsEnabled" Value="False"><Setter TargetName="RootBorder" Property="Opacity" Value="0.4"/></Trigger>
                </ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style x:Key="FluentSubtleButton" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="{DynamicResource TextSecondaryBrush}"/>
            <Setter Property="BorderThickness" Value="0"/><Setter Property="Padding" Value="9,5"/><Setter Property="FontSize" Value="12"/><Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
                <Border x:Name="RootBorder" Background="{TemplateBinding Background}" CornerRadius="5" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                <ControlTemplate.Triggers>
                    <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="RootBorder" Property="Background" Value="{DynamicResource SubtleHoverBrush}"/><Setter Property="Foreground" Value="{DynamicResource TextPrimaryBrush}"/></Trigger>
                    <Trigger Property="IsPressed" Value="True"><Setter TargetName="RootBorder" Property="Opacity" Value="0.75"/></Trigger>
                    <Trigger Property="IsEnabled" Value="False"><Setter TargetName="RootBorder" Property="Opacity" Value="0.32"/></Trigger>
                </ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style TargetType="ComboBox">
            <Setter Property="Foreground" Value="{DynamicResource TextPrimaryBrush}"/><Setter Property="Background" Value="{DynamicResource LogBgBrush}"/>
            <Setter Property="BorderBrush" Value="{DynamicResource ControlBorderBrush}"/><Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontSize" Value="12.5"/><Setter Property="SnapsToDevicePixels" Value="True"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ComboBox">
                <Grid>
                    <ToggleButton x:Name="ToggleButton" Focusable="False" IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}" ClickMode="Press" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}">
                        <ToggleButton.Template><ControlTemplate TargetType="ToggleButton">
                            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6" MinHeight="34">
                                <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="30"/></Grid.ColumnDefinitions>
                                    <TextBlock Grid.Column="1" Text="&#xE70D;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="10" Foreground="{DynamicResource TextSecondaryBrush}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                                </Grid>
                            </Border>
                            <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource AccentBrush}"/></Trigger></ControlTemplate.Triggers>
                        </ControlTemplate></ToggleButton.Template>
                    </ToggleButton>
                    <ContentPresenter x:Name="ContentSite" IsHitTestVisible="False" Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}" ContentTemplateSelector="{TemplateBinding ItemTemplateSelector}" ContentStringFormat="{TemplateBinding SelectionBoxItemStringFormat}" Margin="10,6,32,6" VerticalAlignment="Center" HorizontalAlignment="Left"/>
                    <Popup x:Name="Popup" Placement="Bottom" IsOpen="{TemplateBinding IsDropDownOpen}" AllowsTransparency="True" Focusable="False" PopupAnimation="Slide">
                        <Grid x:Name="DropDown" SnapsToDevicePixels="True" MinWidth="{TemplateBinding ActualWidth}" MaxHeight="260">
                            <Border Background="{DynamicResource ModalCardBgBrush}" BorderThickness="1" BorderBrush="{DynamicResource ControlBorderBrush}" CornerRadius="6" Margin="0,3,0,0" Padding="4">
                                <ScrollViewer SnapsToDevicePixels="True" VerticalScrollBarVisibility="Auto"><StackPanel IsItemsHost="True" KeyboardNavigation.DirectionalNavigation="Contained"/></ScrollViewer>
                            </Border>
                        </Grid>
                    </Popup>
                </Grid>
            </ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style TargetType="ComboBoxItem">
            <Setter Property="Foreground" Value="{DynamicResource TextPrimaryBrush}"/><Setter Property="Background" Value="Transparent"/><Setter Property="Padding" Value="9,6"/><Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ComboBoxItem">
                <Border x:Name="ItemBd" Background="{TemplateBinding Background}" CornerRadius="4" Padding="{TemplateBinding Padding}"><ContentPresenter VerticalAlignment="Center"/></Border>
                <ControlTemplate.Triggers>
                    <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="ItemBd" Property="Background" Value="{DynamicResource AccentSubtleBgBrush}"/></Trigger>
                    <Trigger Property="IsSelected" Value="True"><Setter TargetName="ItemBd" Property="Background" Value="{DynamicResource AccentSubtleBgBrush}"/><Setter Property="Foreground" Value="{DynamicResource AccentBrush}"/><Setter Property="FontWeight" Value="SemiBold"/></Trigger>
                </ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style x:Key="CaptionButtonStyle" TargetType="Button">
            <Setter Property="Width" Value="46"/><Setter Property="Height" Value="34"/><Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="{DynamicResource TextPrimaryBrush}"/>
            <Setter Property="BorderThickness" Value="0"/><Setter Property="FontFamily" Value="Segoe Fluent Icons, Segoe MDL2 Assets"/><Setter Property="FontSize" Value="10"/><Setter Property="WindowChrome.IsHitTestVisibleInChrome" Value="True"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
                <Border x:Name="Bg" Background="{TemplateBinding Background}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bg" Property="Background" Value="{DynamicResource SubtleHoverBrush}"/></Trigger><Trigger Property="IsPressed" Value="True"><Setter TargetName="Bg" Property="Opacity" Value="0.7"/></Trigger></ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style x:Key="CloseCaptionButtonStyle" TargetType="Button" BasedOn="{StaticResource CaptionButtonStyle}">
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
                <Border x:Name="Bg" Background="{TemplateBinding Background}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bg" Property="Background" Value="#C42B1C"/><Setter Property="Foreground" Value="#FFFFFF"/></Trigger><Trigger Property="IsPressed" Value="True"><Setter TargetName="Bg" Property="Background" Value="#A52418"/><Setter Property="Foreground" Value="#FFFFFF"/></Trigger></ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style x:Key="ThemeSegmentRadio" TargetType="RadioButton">
            <Setter Property="Foreground" Value="{DynamicResource TextSecondaryBrush}"/><Setter Property="FontSize" Value="11.5"/><Setter Property="Padding" Value="9,3"/><Setter Property="Cursor" Value="Hand"/><Setter Property="WindowChrome.IsHitTestVisibleInChrome" Value="True"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RadioButton">
                <Border x:Name="Pill" Background="Transparent" CornerRadius="4" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="{DynamicResource TextPrimaryBrush}"/></Trigger><Trigger Property="IsChecked" Value="True"><Setter TargetName="Pill" Property="Background" Value="{DynamicResource ThemeSwitchActiveBrush}"/><Setter Property="Foreground" Value="{DynamicResource TextPrimaryBrush}"/><Setter Property="FontWeight" Value="SemiBold"/></Trigger></ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style x:Key="NavButtonStyle" TargetType="RadioButton">
            <Setter Property="Foreground" Value="{DynamicResource TextSecondaryBrush}"/><Setter Property="Background" Value="Transparent"/><Setter Property="FontSize" Value="13"/><Setter Property="Height" Value="40"/><Setter Property="Margin" Value="10,2"/><Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RadioButton">
                <Border x:Name="Bg" Background="{TemplateBinding Background}" CornerRadius="6" Padding="10,0">
                    <Grid><Border x:Name="Pill" Width="3" Height="18" CornerRadius="1.5" HorizontalAlignment="Left" Background="{DynamicResource AccentBrush}" Visibility="Collapsed" Margin="-4,0,0,0"/><ContentPresenter VerticalAlignment="Center" Margin="8,0,0,0"/></Grid>
                </Border>
                <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bg" Property="Background" Value="{DynamicResource SubtleHoverBrush}"/><Setter Property="Foreground" Value="{DynamicResource TextPrimaryBrush}"/></Trigger><Trigger Property="IsChecked" Value="True"><Setter TargetName="Bg" Property="Background" Value="{DynamicResource NavActiveBrush}"/><Setter TargetName="Pill" Property="Visibility" Value="Visible"/><Setter Property="Foreground" Value="{DynamicResource TextPrimaryBrush}"/><Setter Property="FontWeight" Value="SemiBold"/></Trigger></ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style x:Key="FilterPillStyle" TargetType="RadioButton">
            <Setter Property="Foreground" Value="{DynamicResource TextSecondaryBrush}"/><Setter Property="Background" Value="{DynamicResource CardSubtleBgBrush}"/><Setter Property="BorderBrush" Value="{DynamicResource CardBorderBrush}"/><Setter Property="FontSize" Value="12"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Padding" Value="11,5"/><Setter Property="Margin" Value="0,0,6,6"/><Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RadioButton">
                <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="14" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="{DynamicResource SubtleHoverBrush}"/><Setter Property="Foreground" Value="{DynamicResource TextPrimaryBrush}"/></Trigger><Trigger Property="IsChecked" Value="True"><Setter TargetName="Bd" Property="Background" Value="{DynamicResource AccentSubtleBgBrush}"/><Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource AccentBrush}"/><Setter Property="Foreground" Value="{DynamicResource AccentBrush}"/></Trigger></ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style x:Key="FluentCardStyle" TargetType="Border">
            <Setter Property="Background" Value="{DynamicResource CardBgBrush}"/><Setter Property="BorderBrush" Value="{DynamicResource CardBorderBrush}"/><Setter Property="BorderThickness" Value="1"/><Setter Property="CornerRadius" Value="8"/><Setter Property="Padding" Value="16"/>
        </Style>

        <Style x:Key="FluentProgressBar" TargetType="ProgressBar">
            <Setter Property="Height" Value="6"/><Setter Property="Background" Value="{DynamicResource ProgressTrackBrush}"/><Setter Property="Foreground" Value="{DynamicResource AccentBrush}"/><Setter Property="Minimum" Value="0"/><Setter Property="Maximum" Value="100"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ProgressBar">
                <Grid x:Name="TemplateRoot" SnapsToDevicePixels="True"><Border x:Name="PART_Track" Background="{TemplateBinding Background}" CornerRadius="3" ClipToBounds="True"><Grid>
                    <Border x:Name="PART_Indicator" HorizontalAlignment="Left" Background="{TemplateBinding Foreground}" CornerRadius="3"/>
                    <Border x:Name="IndeterminatePill" Width="140" HorizontalAlignment="Left" Background="{TemplateBinding Foreground}" CornerRadius="3" Visibility="Collapsed"><Border.RenderTransform><TranslateTransform X="-150"/></Border.RenderTransform></Border>
                </Grid></Border></Grid>
                <ControlTemplate.Triggers><Trigger Property="IsIndeterminate" Value="True"><Setter TargetName="PART_Indicator" Property="Visibility" Value="Collapsed"/><Setter TargetName="IndeterminatePill" Property="Visibility" Value="Visible"/><Trigger.EnterActions><BeginStoryboard x:Name="IndeterminateStoryboard"><Storyboard RepeatBehavior="Forever"><DoubleAnimation Storyboard.TargetName="IndeterminatePill" Storyboard.TargetProperty="(UIElement.RenderTransform).(TranslateTransform.X)" From="-150" To="920" Duration="0:0:1.45"><DoubleAnimation.EasingFunction><SineEase EasingMode="EaseInOut"/></DoubleAnimation.EasingFunction></DoubleAnimation></Storyboard></BeginStoryboard></Trigger.EnterActions><Trigger.ExitActions><StopStoryboard BeginStoryboardName="IndeterminateStoryboard"/></Trigger.ExitActions></Trigger></ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style x:Key="FluentMiniProgressBar" TargetType="ProgressBar" BasedOn="{StaticResource FluentProgressBar}"><Setter Property="Height" Value="3"/></Style>

        <Style TargetType="ScrollBar">
            <Setter Property="Width" Value="8"/><Setter Property="Background" Value="Transparent"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar"><Grid Background="Transparent"><Track x:Name="PART_Track" IsDirectionReversed="True"><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="{DynamicResource ScrollThumbBrush}" CornerRadius="3" Margin="2"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></Grid></ControlTemplate></Setter.Value></Setter>
        </Style>

        <Style x:Key="FluentExpanderStyle" TargetType="Expander">
            <Setter Property="Foreground" Value="{DynamicResource TextPrimaryBrush}"/>
            <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Expander">
                <Border Background="{DynamicResource CardBgBrush}" BorderBrush="{DynamicResource CardBorderBrush}" BorderThickness="1" CornerRadius="8">
                    <Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
                        <ToggleButton x:Name="HeaderSite" Grid.Row="0" IsChecked="{Binding IsExpanded, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}" Background="Transparent" BorderThickness="0" Padding="14,9" HorizontalContentAlignment="Stretch" Cursor="Hand">
                            <ToggleButton.Template><ControlTemplate TargetType="ToggleButton">
                                <Border x:Name="HdrBg" Background="Transparent" CornerRadius="8" Padding="{TemplateBinding Padding}"><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><ContentPresenter Grid.Column="0" VerticalAlignment="Center"/><TextBlock x:Name="Chevron" Grid.Column="1" Text="&#xE70D;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" Foreground="{DynamicResource TextSecondaryBrush}" VerticalAlignment="Center" Margin="10,0,2,0" RenderTransformOrigin="0.5,0.5"><TextBlock.RenderTransform><RotateTransform Angle="0"/></TextBlock.RenderTransform></TextBlock></Grid></Border>
                                <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="HdrBg" Property="Background" Value="{DynamicResource SubtleHoverBrush}"/></Trigger><Trigger Property="IsChecked" Value="True"><Setter TargetName="Chevron" Property="RenderTransform"><Setter.Value><RotateTransform Angle="180"/></Setter.Value></Setter></Trigger></ControlTemplate.Triggers>
                            </ControlTemplate></ToggleButton.Template>
                            <ContentPresenter ContentSource="Header"/>
                        </ToggleButton>
                        <ContentPresenter x:Name="ExpandSite" Grid.Row="1" Visibility="Collapsed"/>
                    </Grid>
                </Border>
                <ControlTemplate.Triggers><Trigger Property="IsExpanded" Value="True"><Setter TargetName="ExpandSite" Property="Visibility" Value="Visible"/></Trigger></ControlTemplate.Triggers>
            </ControlTemplate></Setter.Value></Setter>
        </Style>
    </Window.Resources>

    <Border x:Name="RootSurface" Background="{DynamicResource WindowBgBrush}">
        <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="252"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>

            <!-- LEFT SIDEBAR -->
            <Border Grid.Column="0" Background="{DynamicResource SidebarBgBrush}" BorderBrush="{DynamicResource DividerBrush}" BorderThickness="0,0,1,0">
                <Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
                    <StackPanel Grid.Row="0" Margin="16,14,16,14">
                        <StackPanel Orientation="Horizontal">
                            <Border Width="34" Height="34" CornerRadius="8" Background="{DynamicResource AccentBrush}"><TextBlock Text="&#xEA18;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="16" Foreground="{DynamicResource AccentTextBrush}" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                            <StackPanel Margin="10,0,0,0" VerticalAlignment="Center"><TextBlock Text="Windows Fix Studio" FontSize="14" FontWeight="Bold" Foreground="{DynamicResource TextPrimaryBrush}"/><TextBlock x:Name="SidebarEnvText" Text="Windows | PowerShell" FontSize="11" Foreground="{DynamicResource TextMutedBrush}" TextTrimming="CharacterEllipsis" MaxWidth="172"/></StackPanel>
                        </StackPanel>
                        <StackPanel Orientation="Horizontal" Margin="0,12,0,0">
                            <Border Background="{DynamicResource SuccessBgBrush}" CornerRadius="4" Padding="7,2" Margin="0,0,6,0"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE72E;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="10" Foreground="{DynamicResource SuccessBrush}" VerticalAlignment="Center" Margin="0,0,4,0"/><TextBlock Text="Administrator" FontSize="10.5" FontWeight="SemiBold" Foreground="{DynamicResource SuccessBrush}"/></StackPanel></Border>
                            <Border Background="{DynamicResource CardSubtleBgBrush}" BorderBrush="{DynamicResource CardBorderBrush}" BorderThickness="1" CornerRadius="4" Padding="7,2"><TextBlock Text="58 Commands" FontSize="10.5" FontWeight="SemiBold" Foreground="{DynamicResource TextSecondaryBrush}"/></Border>
                        </StackPanel>
                    </StackPanel>

                    <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto">
                        <StackPanel>
                            <TextBlock Text="WORKSPACE" FontSize="10.5" FontWeight="Bold" Foreground="{DynamicResource TextMutedBrush}" Margin="20,4,0,4"/>
                            <RadioButton x:Name="NavOverview" GroupName="MainNav" Style="{StaticResource NavButtonStyle}" IsChecked="True"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE80F;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="14" Foreground="{DynamicResource AccentBrush}" VerticalAlignment="Center" Margin="0,0,11,0"/><TextBlock Text="Overview &amp; Status" VerticalAlignment="Center"/></StackPanel></RadioButton>
                            <RadioButton x:Name="NavPipeline" GroupName="MainNav" Style="{StaticResource NavButtonStyle}"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE90F;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="14" Foreground="{DynamicResource SuccessBrush}" VerticalAlignment="Center" Margin="0,0,11,0"/><TextBlock Text="DISM &amp; SFC Pipeline" VerticalAlignment="Center"/></StackPanel></RadioButton>
                            <RadioButton x:Name="NavCatalog" GroupName="MainNav" Style="{StaticResource NavButtonStyle}"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE71D;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="14" Foreground="{DynamicResource AccentBrush}" VerticalAlignment="Center" Margin="0,0,11,0"/><TextBlock Text="Fix Commands (58)" VerticalAlignment="Center"/></StackPanel></RadioButton>
                            <RadioButton x:Name="NavConsole" GroupName="MainNav" Style="{StaticResource NavButtonStyle}"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE756;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="14" Foreground="{DynamicResource TextSecondaryBrush}" VerticalAlignment="Center" Margin="0,0,11,0"/><TextBlock Text="Execution Console" VerticalAlignment="Center"/></StackPanel></RadioButton>

                            <TextBlock Text="CHEATSHEET CATEGORIES" FontSize="10.5" FontWeight="Bold" Foreground="{DynamicResource TextMutedBrush}" Margin="20,16,0,6"/>
                            <StackPanel Margin="10,0,10,8">
                                <Button x:Name="QuickCat1" Style="{StaticResource FluentSubtleButton}" HorizontalContentAlignment="Left" Padding="10,6" Tag="1"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE90F;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="{DynamicResource AccentBrush}" VerticalAlignment="Center" Margin="0,0,9,0"/><TextBlock Text="1. System Repair (5)" FontSize="12"/></StackPanel></Button>
                                <Button x:Name="QuickCat2" Style="{StaticResource FluentSubtleButton}" HorizontalContentAlignment="Left" Padding="10,6" Tag="2"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE839;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="{DynamicResource AccentBrush}" VerticalAlignment="Center" Margin="0,0,9,0"/><TextBlock Text="2. Network (9)" FontSize="12"/></StackPanel></Button>
                                <Button x:Name="QuickCat3" Style="{StaticResource FluentSubtleButton}" HorizontalContentAlignment="Left" Padding="10,6" Tag="3"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE701;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="{DynamicResource AccentBrush}" VerticalAlignment="Center" Margin="0,0,9,0"/><TextBlock Text="3. WiFi &amp; Firewall (6)" FontSize="12"/></StackPanel></Button>
                                <Button x:Name="QuickCat4" Style="{StaticResource FluentSubtleButton}" HorizontalContentAlignment="Left" Padding="10,6" Tag="4"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xEDA2;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="{DynamicResource AccentBrush}" VerticalAlignment="Center" Margin="0,0,9,0"/><TextBlock Text="4. Disk &amp; Files (7)" FontSize="12"/></StackPanel></Button>
                                <Button x:Name="QuickCat5" Style="{StaticResource FluentSubtleButton}" HorizontalContentAlignment="Left" Padding="10,6" Tag="5"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE77B;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="{DynamicResource AccentBrush}" VerticalAlignment="Center" Margin="0,0,9,0"/><TextBlock Text="5. Users &amp; Tools (9)" FontSize="12"/></StackPanel></Button>
                                <Button x:Name="QuickCat6" Style="{StaticResource FluentSubtleButton}" HorizontalContentAlignment="Left" Padding="10,6" Tag="6"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE7E8;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="{DynamicResource WarningBrush}" VerticalAlignment="Center" Margin="0,0,9,0"/><TextBlock Text="6. Boot &amp; Recovery (8)" FontSize="12"/></StackPanel></Button>
                                <Button x:Name="QuickCat7" Style="{StaticResource FluentSubtleButton}" HorizontalContentAlignment="Left" Padding="10,6" Tag="7"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE895;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="{DynamicResource SuccessBrush}" VerticalAlignment="Center" Margin="0,0,9,0"/><TextBlock Text="7. Updates &amp; Security (5)" FontSize="12"/></StackPanel></Button>
                                <Button x:Name="QuickCat8" Style="{StaticResource FluentSubtleButton}" HorizontalContentAlignment="Left" Padding="10,6" Tag="8"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE943;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="{DynamicResource AccentBrush}" VerticalAlignment="Center" Margin="0,0,9,0"/><TextBlock Text="8. PowerShell Admin (9)" FontSize="12"/></StackPanel></Button>
                            </StackPanel>
                        </StackPanel>
                    </ScrollViewer>

                    <Border Grid.Row="2" BorderBrush="{DynamicResource DividerBrush}" BorderThickness="0,1,0,0" Padding="14,12">
                        <StackPanel>
                            <TextBlock x:Name="SidebarHostText" Text="Host: ..." FontSize="11.5" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}" TextTrimming="CharacterEllipsis"/>
                            <TextBlock x:Name="SidebarOsDetailText" Text="Scanning telemetry..." FontSize="10.5" Foreground="{DynamicResource TextMutedBrush}" Margin="0,2,0,10" TextTrimming="CharacterEllipsis"/>
                            <Button x:Name="BtnRefreshTelemetry" Style="{StaticResource FluentSecondaryButton}" Padding="10,6"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE72C;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" VerticalAlignment="Center" Margin="0,0,7,0"/><TextBlock Text="Refresh Snapshot" FontSize="12"/></StackPanel></Button>
                        </StackPanel>
                    </Border>
                </Grid>
            </Border>

            <!-- RIGHT WORKSPACE -->
            <Grid Grid.Column="1">
                <Grid.RowDefinitions><RowDefinition Height="48"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
                <Grid Grid.Row="0" Margin="14,0,0,0">
                    <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                    <StackPanel Grid.Column="0" Orientation="Horizontal" VerticalAlignment="Center" Margin="0,0,10,0" WindowChrome.IsHitTestVisibleInChrome="True">
                        <Button x:Name="NavBackBtn" Style="{StaticResource FluentSubtleButton}" Width="30" Height="30" Padding="0" IsEnabled="False" ToolTip="Back (Alt+Left)" WindowChrome.IsHitTestVisibleInChrome="True">
                            <TextBlock Text="&#xE72B;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12"/>
                        </Button>
                        <Button x:Name="NavForwardBtn" Style="{StaticResource FluentSubtleButton}" Width="30" Height="30" Padding="0" Margin="2,0,0,0" IsEnabled="False" ToolTip="Forward (Alt+Right)" WindowChrome.IsHitTestVisibleInChrome="True">
                            <TextBlock Text="&#xE72A;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12"/>
                        </Button>
                    </StackPanel>
                    <Grid Grid.Column="1" Margin="0,0,12,0" VerticalAlignment="Center" ClipToBounds="True">
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="Auto"/>
                            <ColumnDefinition Width="*"/>
                        </Grid.ColumnDefinitions>
                        <TextBlock x:Name="HeaderPageTitle" Grid.Column="0" Text="System Overview &amp; Status" FontSize="14.5" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}" VerticalAlignment="Center"/>
                        <TextBlock x:Name="HeaderSubtitle" Grid.Column="1" Text="Read-only health snapshot" FontSize="12" Foreground="{DynamicResource TextMutedBrush}" Margin="12,1,0,0" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" ToolTip="{Binding Text, RelativeSource={RelativeSource Self}}"/>
                    </Grid>
                    <Border x:Name="GlobalStatusPill" Grid.Column="2" Background="{DynamicResource AccentSubtleBgBrush}" CornerRadius="12" Padding="10,4" Margin="0,0,10,0" VerticalAlignment="Center"><TextBlock x:Name="GlobalStatusText" Text="Ready" FontSize="11.5" FontWeight="SemiBold" Foreground="{DynamicResource AccentBrush}"/></Border>
                    <Border Grid.Column="3" Background="{DynamicResource ThemeSwitchTrackBrush}" CornerRadius="6" Padding="3" Margin="0,0,10,0" VerticalAlignment="Center" WindowChrome.IsHitTestVisibleInChrome="True">
                        <StackPanel Orientation="Horizontal">
                            <RadioButton x:Name="ThemeAutoRadio" GroupName="ThemeMode" Style="{StaticResource ThemeSegmentRadio}" IsChecked="True" ToolTip="Follow Windows Dark/Light Mode"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE790;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" VerticalAlignment="Center" Margin="0,0,4,0"/><TextBlock Text="Auto" VerticalAlignment="Center"/></StackPanel></RadioButton>
                            <RadioButton x:Name="ThemeLightRadio" GroupName="ThemeMode" Style="{StaticResource ThemeSegmentRadio}" ToolTip="Force Light Mode"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE706;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" VerticalAlignment="Center" Margin="0,0,4,0"/><TextBlock Text="Light" VerticalAlignment="Center"/></StackPanel></RadioButton>
                            <RadioButton x:Name="ThemeDarkRadio" GroupName="ThemeMode" Style="{StaticResource ThemeSegmentRadio}" ToolTip="Force Dark Mode"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE708;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" VerticalAlignment="Center" Margin="0,0,4,0"/><TextBlock Text="Dark" VerticalAlignment="Center"/></StackPanel></RadioButton>
                        </StackPanel>
                    </Border>
                    <StackPanel Grid.Column="4" Orientation="Horizontal" VerticalAlignment="Top">
                        <Button x:Name="MinButton" Content="&#xE921;" Style="{StaticResource CaptionButtonStyle}" ToolTip="Minimize"/>
                        <Button x:Name="MaxButton" Content="&#xE922;" Style="{StaticResource CaptionButtonStyle}" ToolTip="Maximize"/>
                        <Button x:Name="CloseCaptionButton" Content="&#xE8BB;" Style="{StaticResource CloseCaptionButtonStyle}" ToolTip="Close"/>
                    </StackPanel>
                </Grid>

                <Border x:Name="ToastBanner" Grid.Row="1" Panel.ZIndex="90" VerticalAlignment="Top" HorizontalAlignment="Right" Margin="0,10,22,0" Padding="14,8" CornerRadius="6" Background="{DynamicResource ModalCardBgBrush}" BorderBrush="{DynamicResource AccentBrush}" BorderThickness="1" Visibility="Collapsed">
                    <StackPanel Orientation="Horizontal"><TextBlock Text="&#xE73E;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="{DynamicResource SuccessBrush}" VerticalAlignment="Center" Margin="0,0,7,0"/><TextBlock x:Name="ToastText" Text="Copied" FontSize="12.5" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}"/></StackPanel>
                </Border>

                <!-- VIEW 1: OVERVIEW -->
                <ScrollViewer x:Name="ViewOverview" Grid.Row="1" VerticalScrollBarVisibility="Auto" Padding="22,8,22,18">
                    <StackPanel>
                        <Border Style="{StaticResource FluentCardStyle}" Margin="0,0,0,14" Padding="20,18">
                            <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                                <Border Grid.Column="0" Width="48" Height="48" CornerRadius="24" Background="{DynamicResource AccentSubtleBgBrush}" Margin="0,0,16,0" VerticalAlignment="Center"><TextBlock Text="&#xE90F;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="22" Foreground="{DynamicResource AccentBrush}" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="0,0,16,0">
                                    <TextBlock Text="Automated DISM &amp; SFC System Repair Pipeline" FontFamily="Segoe UI Variable Display, Segoe UI" FontSize="17" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}"/>
                                    <TextBlock Text="Runs /ScanHealth -> conditional /RestoreHealth -> sfc /scannow -> /AnalyzeComponentStore -> conditional /StartComponentCleanup with live progress and restart detection." FontSize="12.5" Foreground="{DynamicResource TextSecondaryBrush}" TextWrapping="Wrap" Margin="0,3,0,0"/>
                                </StackPanel>
                                <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
                                    <Button x:Name="BtnOvRunPipeline" Style="{StaticResource FluentPrimaryButton}" Margin="0,0,8,0"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE768;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" VerticalAlignment="Center" Margin="0,0,7,0"/><TextBlock Text="Run DISM &amp; SFC"/></StackPanel></Button>
                                    <Button x:Name="BtnOvBrowseCmds" Style="{StaticResource FluentSecondaryButton}" Content="Browse All 58 Commands"/>
                                </StackPanel>
                            </Grid>
                        </Border>

                        <Grid Margin="0,0,0,14">
                            <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="12"/><ColumnDefinition Width="*"/><ColumnDefinition Width="12"/><ColumnDefinition Width="*"/><ColumnDefinition Width="12"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                            <Border Grid.Column="0" Style="{StaticResource FluentCardStyle}" Padding="16,14"><StackPanel><StackPanel Orientation="Horizontal" Margin="0,0,0,6"><TextBlock Text="&#xE950;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="14" Foreground="{DynamicResource AccentBrush}" Margin="0,0,7,0"/><TextBlock Text="CPU &amp; Memory" FontSize="12" Foreground="{DynamicResource TextMutedBrush}"/></StackPanel><TextBlock x:Name="OvKpiCpuRam" Text="-- / --" FontSize="21" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}"/><TextBlock x:Name="OvKpiCpuRamSub" Text="Sampling..." FontSize="11.5" Foreground="{DynamicResource TextSecondaryBrush}" Margin="0,3,0,0" TextTrimming="CharacterEllipsis"/></StackPanel></Border>
                            <Border Grid.Column="2" Style="{StaticResource FluentCardStyle}" Padding="16,14"><StackPanel><StackPanel Orientation="Horizontal" Margin="0,0,0,6"><TextBlock Text="&#xEDA2;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="14" Foreground="{DynamicResource AccentBrush}" Margin="0,0,7,0"/><TextBlock Text="System Drive Free" FontSize="12" Foreground="{DynamicResource TextMutedBrush}"/></StackPanel><TextBlock x:Name="OvKpiDisk" Text="-- GB" FontSize="21" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}"/><TextBlock x:Name="OvKpiDiskSub" Text="Checking..." FontSize="11.5" Foreground="{DynamicResource TextSecondaryBrush}" Margin="0,3,0,0" TextTrimming="CharacterEllipsis"/></StackPanel></Border>
                            <Border Grid.Column="4" Style="{StaticResource FluentCardStyle}" Padding="16,14"><StackPanel><StackPanel Orientation="Horizontal" Margin="0,0,0,6"><TextBlock Text="&#xE839;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="14" Foreground="{DynamicResource AccentBrush}" Margin="0,0,7,0"/><TextBlock Text="Network &amp; DNS" FontSize="12" Foreground="{DynamicResource TextMutedBrush}"/></StackPanel><TextBlock x:Name="OvKpiNet" Text="Checking..." FontSize="21" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}"/><TextBlock x:Name="OvKpiNetSub" Text="Checking adapter..." FontSize="11.5" Foreground="{DynamicResource TextSecondaryBrush}" Margin="0,3,0,0" TextTrimming="CharacterEllipsis"/></StackPanel></Border>
                            <Border Grid.Column="6" Style="{StaticResource FluentCardStyle}" Padding="16,14"><StackPanel><StackPanel Orientation="Horizontal" Margin="0,0,0,6"><TextBlock Text="&#xE72E;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="14" Foreground="{DynamicResource SuccessBrush}" Margin="0,0,7,0"/><TextBlock Text="Security &amp; Reboot" FontSize="12" Foreground="{DynamicResource TextMutedBrush}"/></StackPanel><TextBlock x:Name="OvKpiSec" Text="Checking..." FontSize="21" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}"/><TextBlock x:Name="OvKpiSecSub" Text="Auditing flags..." FontSize="11.5" Foreground="{DynamicResource TextSecondaryBrush}" Margin="0,3,0,0" TextTrimming="CharacterEllipsis"/></StackPanel></Border>
                        </Grid>

                        <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="360"/><ColumnDefinition Width="14"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                            <Border Grid.Column="0" Style="{StaticResource FluentCardStyle}"><StackPanel><TextBlock Text="System &amp; Host Snapshot" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}" Margin="0,0,0,10"/><StackPanel x:Name="OvSysIdentityPanel"/></StackPanel></Border>
                            <Border Grid.Column="2" Style="{StaticResource FluentCardStyle}"><StackPanel><Grid Margin="0,0,0,10"><TextBlock Text="Windows Fix Cheatsheet Categories (Click to Open)" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}"/><TextBlock Text="58 Extracted Commands" FontSize="11.5" Foreground="{DynamicResource AccentBrush}" FontWeight="SemiBold" HorizontalAlignment="Right" VerticalAlignment="Center"/></Grid><UniformGrid x:Name="OvCategoryGrid" Columns="2"/></StackPanel></Border>
                        </Grid>
                    </StackPanel>
                </ScrollViewer>

                <!-- VIEW 2: DISM & SFC PIPELINE -->
                <Grid x:Name="ViewPipeline" Grid.Row="1" Margin="22,8,22,12" Visibility="Collapsed">
                    <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
                    <Border Grid.Row="0" Style="{StaticResource FluentCardStyle}" Padding="18,16" Margin="0,0,0,12">
                        <Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
                            <Grid Grid.Row="0" Margin="0,0,0,14"><Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                                <Border x:Name="HeroIconBadge" Grid.Column="0" Width="44" Height="44" CornerRadius="22" Background="{DynamicResource AccentSubtleBgBrush}" Margin="0,0,14,0" VerticalAlignment="Center">
                                    <Grid>
                                        <TextBlock x:Name="HeroIconGlyph" Text="&#xE90F;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="20" Foreground="{DynamicResource AccentBrush}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                                        <Path x:Name="HeroSpinner" Width="40" Height="40" Stroke="{DynamicResource AccentBrush}" StrokeThickness="2.5" StrokeStartLineCap="Round" StrokeEndLineCap="Round" Visibility="Collapsed" Data="M 20,2 A 18,18 0 0 1 38,20" RenderTransformOrigin="0.5,0.5">
                                            <Path.RenderTransform><RotateTransform Angle="0"/></Path.RenderTransform>
                                            <Path.Triggers><EventTrigger RoutedEvent="FrameworkElement.Loaded"><BeginStoryboard><Storyboard RepeatBehavior="Forever"><DoubleAnimation Storyboard.TargetName="HeroSpinner" Storyboard.TargetProperty="(UIElement.RenderTransform).(RotateTransform.Angle)" From="0" To="360" Duration="0:0:1.0"/></Storyboard></BeginStoryboard></EventTrigger></Path.Triggers>
                                        </Path>
                                    </Grid>
                                </Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center">
                                    <TextBlock x:Name="HeroTitle" Text="Ready for Component Store &amp; SFC Maintenance" FontFamily="Segoe UI Variable Display, Segoe UI" FontSize="17.5" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}" TextTrimming="CharacterEllipsis"/>
                                    <TextBlock x:Name="HeroSubtitle" Text="Scans WinSxS health, verifies protected files with SFC, and cleans up superseded components if needed." FontSize="12.5" Foreground="{DynamicResource TextSecondaryBrush}" Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
                                </StackPanel>
                                <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center" Margin="14,0,0,0">
                                    <Border Background="{DynamicResource CardSubtleBgBrush}" BorderBrush="{DynamicResource CardBorderBrush}" BorderThickness="1" CornerRadius="5" Padding="9,4" Margin="0,0,12,0" VerticalAlignment="Center"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE916;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" Foreground="{DynamicResource TextSecondaryBrush}" VerticalAlignment="Center" Margin="0,0,5,0"/><TextBlock x:Name="ElapsedText" Text="00:00" FontFamily="Cascadia Mono, Consolas" FontSize="12" Foreground="{DynamicResource TextPrimaryBrush}" VerticalAlignment="Center"/></StackPanel></Border>
                                    <TextBlock x:Name="HeroPercentText" Text="0%" FontFamily="Segoe UI Variable Display, Segoe UI" FontSize="22" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}" MinWidth="64" TextAlignment="Right" VerticalAlignment="Center"/>
                                </StackPanel>
                            </Grid>
                            <ProgressBar x:Name="MainProgressBar" Grid.Row="1" Style="{StaticResource FluentProgressBar}" Value="0" Maximum="100" Margin="0,0,0,10"/>
                            <Grid Grid.Row="2"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                                <StackPanel Grid.Column="0" Orientation="Horizontal" VerticalAlignment="Center"><TextBlock Text="&#xE756;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" Foreground="{DynamicResource TextMutedBrush}" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock x:Name="ActiveCommandText" Text="Idle - click Start Maintenance to begin" FontFamily="Cascadia Mono, Consolas" FontSize="11.5" Foreground="{DynamicResource TextSecondaryBrush}" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/></StackPanel>
                                <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center" Margin="12,0,0,0"><TextBlock x:Name="OverallStepLabel" Text="Step 0 of 3" FontSize="11.5" Foreground="{DynamicResource TextSecondaryBrush}" VerticalAlignment="Center" Margin="0,0,8,0"/><Ellipse x:Name="Dot1" Width="7" Height="7" Fill="{DynamicResource ProgressTrackBrush}" Margin="0,0,4,0"/><Ellipse x:Name="Dot2" Width="7" Height="7" Fill="{DynamicResource ProgressTrackBrush}" Margin="0,0,4,0"/><Ellipse x:Name="Dot3" Width="7" Height="7" Fill="{DynamicResource ProgressTrackBrush}"/></StackPanel>
                            </Grid>
                        </Grid>
                    </Border>

                    <StackPanel Grid.Row="1" Margin="0,0,0,12">
                        <Border x:Name="Step1Card" Background="{DynamicResource CardBgBrush}" BorderBrush="{DynamicResource CardBorderBrush}" BorderThickness="1" CornerRadius="8" ClipToBounds="True" Margin="0,0,0,8"><Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
                            <Grid Grid.Row="0" Margin="16,12"><Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                                <Border x:Name="Step1IconBg" Grid.Column="0" Width="34" Height="34" CornerRadius="6" Background="{DynamicResource CardSubtleBgBrush}" Margin="0,0,12,0"><TextBlock x:Name="Step1Icon" Text="&#xE9F5;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Foreground="{DynamicResource TextSecondaryBrush}" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center"><TextBlock Text="1. Component Store Health (DISM)" FontSize="13.5" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}"/><TextBlock x:Name="Step1Sub" Text="Runs /ScanHealth - triggers /RestoreHealth only if corruption is detected" FontSize="12" Foreground="{DynamicResource TextSecondaryBrush}" Margin="0,1,0,0" TextTrimming="CharacterEllipsis"/></StackPanel>
                                <TextBlock x:Name="Step1Pct" Grid.Column="2" Text="" FontFamily="Cascadia Mono, Consolas" FontSize="12" Foreground="{DynamicResource AccentBrush}" FontWeight="SemiBold" VerticalAlignment="Center" Margin="10,0,10,0"/>
                                <Border x:Name="Step1Badge" Grid.Column="3" Background="{DynamicResource CardSubtleBgBrush}" CornerRadius="4" Padding="9,4" VerticalAlignment="Center"><TextBlock x:Name="Step1BadgeText" Text="Pending" FontSize="11.5" FontWeight="SemiBold" Foreground="{DynamicResource TextSecondaryBrush}"/></Border>
                            </Grid><ProgressBar x:Name="Step1Progress" Grid.Row="1" Style="{StaticResource FluentMiniProgressBar}" Value="0" Visibility="Collapsed"/></Grid></Border>

                        <Border x:Name="Step2Card" Background="{DynamicResource CardBgBrush}" BorderBrush="{DynamicResource CardBorderBrush}" BorderThickness="1" CornerRadius="8" ClipToBounds="True" Margin="0,0,0,8"><Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
                            <Grid Grid.Row="0" Margin="16,12"><Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                                <Border x:Name="Step2IconBg" Grid.Column="0" Width="34" Height="34" CornerRadius="6" Background="{DynamicResource CardSubtleBgBrush}" Margin="0,0,12,0"><TextBlock x:Name="Step2Icon" Text="&#xE770;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Foreground="{DynamicResource TextSecondaryBrush}" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center"><TextBlock Text="2. System File Checker (SFC)" FontSize="13.5" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}"/><TextBlock x:Name="Step2Sub" Text="Runs sfc /scannow - verifies and repairs protected Windows system files" FontSize="12" Foreground="{DynamicResource TextSecondaryBrush}" Margin="0,1,0,0" TextTrimming="CharacterEllipsis"/></StackPanel>
                                <TextBlock x:Name="Step2Pct" Grid.Column="2" Text="" FontFamily="Cascadia Mono, Consolas" FontSize="12" Foreground="{DynamicResource AccentBrush}" FontWeight="SemiBold" VerticalAlignment="Center" Margin="10,0,10,0"/>
                                <Border x:Name="Step2Badge" Grid.Column="3" Background="{DynamicResource CardSubtleBgBrush}" CornerRadius="4" Padding="9,4" VerticalAlignment="Center"><TextBlock x:Name="Step2BadgeText" Text="Pending" FontSize="11.5" FontWeight="SemiBold" Foreground="{DynamicResource TextSecondaryBrush}"/></Border>
                            </Grid><ProgressBar x:Name="Step2Progress" Grid.Row="1" Style="{StaticResource FluentMiniProgressBar}" Value="0" Visibility="Collapsed"/></Grid></Border>

                        <Border x:Name="Step3Card" Background="{DynamicResource CardBgBrush}" BorderBrush="{DynamicResource CardBorderBrush}" BorderThickness="1" CornerRadius="8" ClipToBounds="True"><Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
                            <Grid Grid.Row="0" Margin="16,12"><Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                                <Border x:Name="Step3IconBg" Grid.Column="0" Width="34" Height="34" CornerRadius="6" Background="{DynamicResource CardSubtleBgBrush}" Margin="0,0,12,0"><TextBlock x:Name="Step3Icon" Text="&#xE74D;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="15" Foreground="{DynamicResource TextSecondaryBrush}" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center"><TextBlock Text="3. Component Store Cleanup (DISM)" FontSize="13.5" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}"/><TextBlock x:Name="Step3Sub" Text="Runs /AnalyzeComponentStore - triggers /StartComponentCleanup if recommended" FontSize="12" Foreground="{DynamicResource TextSecondaryBrush}" Margin="0,1,0,0" TextTrimming="CharacterEllipsis"/></StackPanel>
                                <TextBlock x:Name="Step3Pct" Grid.Column="2" Text="" FontFamily="Cascadia Mono, Consolas" FontSize="12" Foreground="{DynamicResource AccentBrush}" FontWeight="SemiBold" VerticalAlignment="Center" Margin="10,0,10,0"/>
                                <Border x:Name="Step3Badge" Grid.Column="3" Background="{DynamicResource CardSubtleBgBrush}" CornerRadius="4" Padding="9,4" VerticalAlignment="Center"><TextBlock x:Name="Step3BadgeText" Text="Pending" FontSize="11.5" FontWeight="SemiBold" Foreground="{DynamicResource TextSecondaryBrush}"/></Border>
                            </Grid><ProgressBar x:Name="Step3Progress" Grid.Row="1" Style="{StaticResource FluentMiniProgressBar}" Value="0" Visibility="Collapsed"/></Grid></Border>
                    </StackPanel>

                    <Expander x:Name="PipelineOutputExpander" Grid.Row="2" Style="{StaticResource FluentExpanderStyle}" IsExpanded="True" VerticalAlignment="Stretch">
                        <Expander.Header><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                            <StackPanel Grid.Column="0" Orientation="Horizontal" VerticalAlignment="Center"><TextBlock Text="&#xE756;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="13" Foreground="{DynamicResource TextSecondaryBrush}" VerticalAlignment="Center" Margin="0,0,8,0"/><TextBlock Text="Pipeline Command Output" FontSize="13" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}" VerticalAlignment="Center"/><Border Background="{DynamicResource CardSubtleBgBrush}" CornerRadius="4" Padding="6,1" Margin="8,0,0,0" VerticalAlignment="Center"><TextBlock x:Name="PipelineLogCountText" Text="0 lines" FontSize="11" Foreground="{DynamicResource TextSecondaryBrush}"/></Border></StackPanel>
                            <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
                                <Button x:Name="PipelineCopyLogButton" Style="{StaticResource FluentSubtleButton}" Margin="0,0,4,0"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE8C8;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" VerticalAlignment="Center" Margin="0,0,5,0"/><TextBlock x:Name="PipelineCopyLogLabel" Text="Copy" VerticalAlignment="Center"/></StackPanel></Button>
                                <Button x:Name="PipelineSaveLogButton" Style="{StaticResource FluentSubtleButton}"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE74E;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" VerticalAlignment="Center" Margin="0,0,5,0"/><TextBlock Text="Save Log" VerticalAlignment="Center"/></StackPanel></Button>
                            </StackPanel>
                        </Grid></Expander.Header>
                        <Border Margin="12,0,12,12" Background="{DynamicResource LogBgBrush}" BorderBrush="{DynamicResource CardBorderBrush}" BorderThickness="1" CornerRadius="6">
                            <TextBox x:Name="PipelineLogTextBox" IsReadOnly="True" Background="Transparent" BorderThickness="0" Foreground="{DynamicResource TextPrimaryBrush}" FontFamily="Cascadia Mono, Consolas" FontSize="11.5" Padding="10,8" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"/>
                        </Border>
                    </Expander>

                    <Grid Grid.Row="3" Margin="0,12,0,0"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                        <StackPanel Grid.Column="0" Orientation="Horizontal" VerticalAlignment="Center">
                            <Border x:Name="FooterNoticeBadge" Visibility="Collapsed" Background="{DynamicResource WarningBgBrush}" CornerRadius="5" Padding="10,5"><StackPanel Orientation="Horizontal"><TextBlock x:Name="FooterNoticeIcon" Text="&#xE7BA;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="{DynamicResource WarningBrush}" VerticalAlignment="Center" Margin="0,0,7,0"/><TextBlock x:Name="FooterNoticeText" Text="Repairs were applied - please restart your PC." FontSize="12" FontWeight="SemiBold" Foreground="{DynamicResource WarningBrush}" VerticalAlignment="Center"/></StackPanel></Border>
                            <Button x:Name="RestartPcButton" Visibility="Collapsed" Style="{StaticResource FluentSecondaryButton}" Margin="8,0,0,0" Padding="12,5"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE777;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="Restart PC" VerticalAlignment="Center"/></StackPanel></Button>
                        </StackPanel>
                        <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                            <Button x:Name="PipelineCancelButton" Style="{StaticResource FluentSecondaryButton}" Margin="0,0,8,0" Visibility="Collapsed"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE711;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="Cancel Pipeline" VerticalAlignment="Center"/></StackPanel></Button>
                            <Button x:Name="PipelineStartButton" Style="{StaticResource FluentPrimaryButton}"><StackPanel Orientation="Horizontal"><TextBlock x:Name="PipelineStartIcon" Text="&#xE768;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" VerticalAlignment="Center" Margin="0,0,7,0"/><TextBlock x:Name="PipelineStartText" Text="Start Maintenance" VerticalAlignment="Center"/></StackPanel></Button>
                        </StackPanel>
                    </Grid>
                </Grid>

                <!-- VIEW 3: COMMAND CHEATSHEET CATALOG -->
                <Grid x:Name="ViewCatalog" Grid.Row="1" Margin="22,8,22,12" Visibility="Collapsed">
                    <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
                    <Border Grid.Row="0" Style="{StaticResource FluentCardStyle}" Padding="16,14" Margin="0,0,0,12">
                        <StackPanel>
                            <Grid Margin="0,0,0,10"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                                <Border Grid.Column="0" Background="{DynamicResource LogBgBrush}" BorderBrush="{DynamicResource ControlBorderBrush}" BorderThickness="1" CornerRadius="6" Padding="10,6">
                                    <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                                        <TextBlock Grid.Column="0" Text="&#xE721;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="{DynamicResource TextMutedBrush}" VerticalAlignment="Center" Margin="0,0,8,0"/>
                                        <TextBox x:Name="CatalogSearchBox" Grid.Column="1" Background="Transparent" BorderThickness="0" Foreground="{DynamicResource TextPrimaryBrush}" CaretBrush="{DynamicResource TextPrimaryBrush}" FontSize="12.5" VerticalContentAlignment="Center"/>
                                        <TextBlock x:Name="CatalogSearchPlaceholder" Grid.Column="1" Text="Search 58 commands (e.g. sfc, winsock, robocopy, bcdedit, Get-Disk)..." FontSize="12.5" Foreground="{DynamicResource TextMutedBrush}" IsHitTestVisible="False" VerticalAlignment="Center"/>
                                        <Button x:Name="BtnClearSearch" Grid.Column="2" Style="{StaticResource FluentSubtleButton}" Padding="6,2" Visibility="Collapsed"><TextBlock Text="&#xE711;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="10"/></Button>
                                    </Grid>
                                </Border>
                                <TextBlock x:Name="CatalogMatchCount" Grid.Column="1" Text="Showing 58 of 58" FontSize="12" FontWeight="SemiBold" Foreground="{DynamicResource AccentBrush}" VerticalAlignment="Center" Margin="14,0,0,0"/>
                            </Grid>
                            <WrapPanel>
                                <RadioButton x:Name="CatFilter0" Style="{StaticResource FilterPillStyle}" GroupName="CatFilter" Content="All (58)" Tag="0" IsChecked="True"/>
                                <RadioButton x:Name="CatFilter1" Style="{StaticResource FilterPillStyle}" GroupName="CatFilter" Content="1. System Repair (5)" Tag="1"/>
                                <RadioButton x:Name="CatFilter2" Style="{StaticResource FilterPillStyle}" GroupName="CatFilter" Content="2. Network (9)" Tag="2"/>
                                <RadioButton x:Name="CatFilter3" Style="{StaticResource FilterPillStyle}" GroupName="CatFilter" Content="3. WiFi &amp; Firewall (6)" Tag="3"/>
                                <RadioButton x:Name="CatFilter4" Style="{StaticResource FilterPillStyle}" GroupName="CatFilter" Content="4. Disk &amp; Files (7)" Tag="4"/>
                                <RadioButton x:Name="CatFilter5" Style="{StaticResource FilterPillStyle}" GroupName="CatFilter" Content="5. Users &amp; Tools (9)" Tag="5"/>
                                <RadioButton x:Name="CatFilter6" Style="{StaticResource FilterPillStyle}" GroupName="CatFilter" Content="6. Boot &amp; Recovery (8)" Tag="6"/>
                                <RadioButton x:Name="CatFilter7" Style="{StaticResource FilterPillStyle}" GroupName="CatFilter" Content="7. Updates &amp; Security (5)" Tag="7"/>
                                <RadioButton x:Name="CatFilter8" Style="{StaticResource FilterPillStyle}" GroupName="CatFilter" Content="8. PowerShell Admin (9)" Tag="8"/>
                            </WrapPanel>
                        </StackPanel>
                    </Border>
                    <ScrollViewer x:Name="CatalogScroller" Grid.Row="1" VerticalScrollBarVisibility="Auto"><StackPanel x:Name="PanelCatalogCards" Margin="0,0,6,0"/></ScrollViewer>
                </Grid>

                <!-- VIEW 4: EXECUTION CONSOLE -->
                <Grid x:Name="ViewConsole" Grid.Row="1" Margin="22,8,22,12" Visibility="Collapsed">
                    <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
                    <Border Grid.Row="0" Style="{StaticResource FluentCardStyle}" Padding="16,12" Margin="0,0,0,12">
                        <Grid>
                            <StackPanel Orientation="Horizontal" VerticalAlignment="Center"><TextBlock Text="Real-Time Execution Transcript" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}" VerticalAlignment="Center"/><Border Background="{DynamicResource CardSubtleBgBrush}" CornerRadius="4" Padding="7,2" Margin="10,0,0,0" VerticalAlignment="Center"><TextBlock x:Name="ConsoleLineCount" Text="0 lines" FontSize="11.5" Foreground="{DynamicResource TextSecondaryBrush}"/></Border></StackPanel>
                            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                                <Button x:Name="BtnCopyConsole" Style="{StaticResource FluentSecondaryButton}" Margin="0,0,8,0"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE8C8;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="Copy Log"/></StackPanel></Button>
                                <Button x:Name="BtnSaveConsole" Style="{StaticResource FluentSecondaryButton}" Margin="0,0,8,0"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE74E;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="Save Log"/></StackPanel></Button>
                                <Button x:Name="BtnClearConsole" Style="{StaticResource FluentSecondaryButton}" Content="Clear"/>
                            </StackPanel>
                        </Grid>
                    </Border>
                    <Border Grid.Row="1" Background="{DynamicResource LogBgBrush}" BorderBrush="{DynamicResource CardBorderBrush}" BorderThickness="1" CornerRadius="8" Padding="12">
                        <TextBox x:Name="ConsoleTextBox" IsReadOnly="True" Background="Transparent" BorderThickness="0" Foreground="{DynamicResource TextPrimaryBrush}" FontFamily="Cascadia Mono, Consolas" FontSize="12" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"/>
                    </Border>
                </Grid>

                <!-- BOTTOM LIVE BAR -->
                <Border Grid.Row="2" BorderBrush="{DynamicResource DividerBrush}" BorderThickness="0,1,0,0" Padding="20,9">
                    <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                        <Border Grid.Column="0" Background="{DynamicResource AccentSubtleBgBrush}" CornerRadius="4" Padding="7,2" Margin="0,0,10,0" VerticalAlignment="Center"><TextBlock Text="LATEST" FontSize="10.5" FontWeight="Bold" Foreground="{DynamicResource AccentBrush}"/></Border>
                        <TextBlock x:Name="BottomLatestLog" Grid.Column="1" Text="Ready. Pick any command from the 58-command cheatsheet or run the DISM &amp; SFC Pipeline." FontFamily="Cascadia Mono, Consolas" FontSize="11.5" Foreground="{DynamicResource TextSecondaryBrush}" TextTrimming="CharacterEllipsis" VerticalAlignment="Center"/>
                        <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center" Margin="12,0,0,0">
                            <Button x:Name="BottomCancelBtn" Style="{StaticResource FluentCautionButton}" Padding="10,4" Margin="0,0,8,0" Visibility="Collapsed"><StackPanel Orientation="Horizontal"><TextBlock Text="&#xE711;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="10" VerticalAlignment="Center" Margin="0,0,5,0"/><TextBlock Text="Stop Process" FontSize="11.5"/></StackPanel></Button>
                            <Button x:Name="BottomOpenConsoleBtn" Style="{StaticResource FluentSubtleButton}" Content="Open Console"/>
                        </StackPanel>
                    </Grid>
                </Border>
            </Grid>

            <!-- FLUENT MODAL OVERLAY -->
            <Grid x:Name="ModalOverlay" Grid.ColumnSpan="2" Background="{DynamicResource ModalBackdropBrush}" Visibility="Collapsed">
                <Border Background="{DynamicResource ModalCardBgBrush}" BorderBrush="{DynamicResource CardBorderBrush}" BorderThickness="1" CornerRadius="12" Width="570" Padding="24,22" HorizontalAlignment="Center" VerticalAlignment="Center">
                    <StackPanel>
                        <Grid Margin="0,0,0,12">
                            <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                            <Border x:Name="ModalIconBadge" Grid.Column="0" Width="36" Height="36" CornerRadius="8" Background="{DynamicResource AccentSubtleBgBrush}" Margin="0,0,12,0" VerticalAlignment="Top"><TextBlock x:Name="ModalIconGlyph" Text="&#xE713;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="16" Foreground="{DynamicResource AccentBrush}" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                            <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="0,0,8,0"><TextBlock x:Name="ModalTitle" Text="Configure Command" FontSize="16.5" FontWeight="SemiBold" Foreground="{DynamicResource TextPrimaryBrush}" TextWrapping="Wrap"/><TextBlock x:Name="ModalSubtitle" Text="" FontSize="12" Foreground="{DynamicResource TextMutedBrush}" TextWrapping="Wrap"/></StackPanel>
                            <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Top">
                                <Button x:Name="ModalPrevBtn" Style="{StaticResource FluentSubtleButton}" Width="28" Height="28" Padding="0" ToolTip="Previous visible command"><TextBlock Text="&#xE76B;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="10"/></Button>
                                <Button x:Name="ModalNextBtn" Style="{StaticResource FluentSubtleButton}" Width="28" Height="28" Padding="0" Margin="2,0,0,0" ToolTip="Next visible command"><TextBlock Text="&#xE76C;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="10"/></Button>
                            </StackPanel>
                        </Grid>
                        <ScrollViewer MaxHeight="380" VerticalScrollBarVisibility="Auto">
                            <StackPanel>
                                <Border x:Name="ModalCautionBox" Background="{DynamicResource WarningBgBrush}" BorderBrush="{DynamicResource WarningBrush}" BorderThickness="1" CornerRadius="6" Padding="12,9" Margin="0,0,0,14" Visibility="Collapsed"><TextBlock x:Name="ModalCautionText" Text="" FontSize="12" Foreground="{DynamicResource WarningBrush}" TextWrapping="Wrap"/></Border>
                                <StackPanel x:Name="ModalParamsPanel" Margin="0,0,0,10"/>
                            </StackPanel>
                        </ScrollViewer>
                        <TextBlock Text="COMMAND TO EXECUTE" FontSize="10.5" FontWeight="Bold" Foreground="{DynamicResource TextMutedBrush}" Margin="0,2,0,5"/>
                        <Border Background="{DynamicResource LogBgBrush}" BorderBrush="{DynamicResource CardBorderBrush}" BorderThickness="1" CornerRadius="6" Padding="10,8" Margin="0,0,0,18"><TextBlock x:Name="ModalCommandPreview" Text="" FontFamily="Cascadia Mono, Consolas" FontSize="12" Foreground="{DynamicResource TextPrimaryBrush}" TextWrapping="Wrap"/></Border>
                        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                            <Button x:Name="ModalSecondaryActionBtn" Style="{StaticResource FluentSecondaryButton}" Content="Copy Command" Margin="0,0,8,0" Visibility="Collapsed"/>
                            <Button x:Name="ModalCancelBtn" Style="{StaticResource FluentSecondaryButton}" Content="Cancel" MinWidth="90" Margin="0,0,8,0"/>
                            <Button x:Name="ModalConfirmBtn" Style="{StaticResource FluentPrimaryButton}" Content="Execute" MinWidth="120"/>
                        </StackPanel>
                    </StackPanel>
                </Border>
            </Grid>
        </Grid>
    </Border>
</Window>
"@
        #endregion

        $Window = [System.Windows.Markup.XamlReader]::Parse($Xaml)
        $AppIcon = New-AppTaskbarIcon
        if ($null -ne $AppIcon) { $Window.Icon = $AppIcon }

        $Controls = @{}
        $ControlNames = @(
            "RootSurface","SidebarEnvText","SidebarHostText","SidebarOsDetailText","BtnRefreshTelemetry",
            "NavBackBtn","NavForwardBtn",
            "NavOverview","NavPipeline","NavCatalog","NavConsole","QuickCat1","QuickCat2","QuickCat3","QuickCat4","QuickCat5","QuickCat6","QuickCat7","QuickCat8",
            "HeaderPageTitle","HeaderSubtitle","GlobalStatusPill","GlobalStatusText","ThemeAutoRadio","ThemeLightRadio","ThemeDarkRadio",
            "MinButton","MaxButton","CloseCaptionButton","ToastBanner","ToastText","ViewOverview","BtnOvRunPipeline","BtnOvBrowseCmds",
            "OvKpiCpuRam","OvKpiCpuRamSub","OvKpiDisk","OvKpiDiskSub","OvKpiNet","OvKpiNetSub","OvKpiSec","OvKpiSecSub","OvSysIdentityPanel","OvCategoryGrid",
            "ViewPipeline","HeroIconBadge","HeroIconGlyph","HeroSpinner","HeroTitle","HeroSubtitle","ElapsedText","HeroPercentText","MainProgressBar","ActiveCommandText","OverallStepLabel","Dot1","Dot2","Dot3",
            "Step1Card","Step1IconBg","Step1Icon","Step1Sub","Step1Pct","Step1Badge","Step1BadgeText","Step1Progress",
            "Step2Card","Step2IconBg","Step2Icon","Step2Sub","Step2Pct","Step2Badge","Step2BadgeText","Step2Progress",
            "Step3Card","Step3IconBg","Step3Icon","Step3Sub","Step3Pct","Step3Badge","Step3BadgeText","Step3Progress",
            "PipelineLogCountText","PipelineCopyLogButton","PipelineCopyLogLabel","PipelineSaveLogButton","PipelineLogTextBox",
            "FooterNoticeBadge","FooterNoticeIcon","FooterNoticeText","RestartPcButton","PipelineCancelButton","PipelineStartButton","PipelineStartIcon","PipelineStartText",
            "ViewCatalog","CatalogSearchBox","CatalogSearchPlaceholder","BtnClearSearch","CatalogMatchCount","CatalogScroller","PanelCatalogCards",
            "CatFilter0","CatFilter1","CatFilter2","CatFilter3","CatFilter4","CatFilter5","CatFilter6","CatFilter7","CatFilter8",
            "ViewConsole","ConsoleLineCount","BtnCopyConsole","BtnSaveConsole","BtnClearConsole","ConsoleTextBox","BottomLatestLog","BottomCancelBtn","BottomOpenConsoleBtn",
            "ModalOverlay","ModalIconBadge","ModalIconGlyph","ModalTitle","ModalSubtitle","ModalPrevBtn","ModalNextBtn","ModalCautionBox","ModalCautionText","ModalParamsPanel","ModalCommandPreview","ModalSecondaryActionBtn","ModalCancelBtn","ModalConfirmBtn"
        )
        foreach ($name in $ControlNames) { $Controls[$name] = $Window.FindName($name) }
        $Controls["SidebarEnvText"].Text = "$WinBadgeText | $PsBadgeText"
        $Controls["SidebarHostText"].Text = "Host: $env:COMPUTERNAME"

        #region Theme & DWM Mica Engine
        $script:ThemePreference = $InitialTheme; $script:MicaActive = $false; $script:IsDarkTheme = $false
        $script:StepStates = @{ 1 = "Pending"; 2 = "Pending"; 3 = "Pending" }

        function Set-BrushResource([string]$key, [System.Windows.Media.Color]$color) {
            if ($Window.Resources.Contains($key)) {
                $existing = $Window.Resources[$key]
                if ($existing -is [System.Windows.Media.SolidColorBrush] -and -not $existing.IsFrozen) { $existing.Color = $color; return }
            }
            $Window.Resources[$key] = [System.Windows.Media.SolidColorBrush]::new($color)
        }

        function Apply-DwmAttributes {
            param([bool]$UseDark)
            $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($Window)).Handle
            [FluentFixStudio.NativeMethods]::HideNativeCaptionButtons($hwnd)
            if ($hwnd -eq [IntPtr]::Zero) { return }
            $darkVal = if ($UseDark) { 1 } else { 0 }
            $hr = [FluentFixStudio.NativeMethods]::DwmSetWindowAttribute($hwnd, [FluentFixStudio.NativeMethods]::DWMWA_USE_IMMERSIVE_DARK_MODE, [ref]$darkVal, 4)
            if ($hr -ne 0) { $null = [FluentFixStudio.NativeMethods]::DwmSetWindowAttribute($hwnd, [FluentFixStudio.NativeMethods]::DWMWA_USE_IMMERSIVE_DARK_MODE_BEFORE_20H1, [ref]$darkVal, 4) }
            if ($IsWin11) { $corner = 2; $null = [FluentFixStudio.NativeMethods]::DwmSetWindowAttribute($hwnd, [FluentFixStudio.NativeMethods]::DWMWA_WINDOW_CORNER_PREFERENCE, [ref]$corner, 4) }
        }

        function Update-StepDotsAndActiveBrushes {
            $dots = @($null, $Controls["Dot1"], $Controls["Dot2"], $Controls["Dot3"])
            for ($i = 1; $i -le 3; $i++) {
                $bk = switch ($script:StepStates[$i]) { "Running" { "AccentBrush" } "Success" { "SuccessBrush" } "Warning" { "WarningBrush" } "Error" { "DangerBrush" } default { "ProgressTrackBrush" } }
                $dots[$i].SetResourceReference([System.Windows.Shapes.Shape]::FillProperty, $bk)
            }
        }

        function Apply-Theme {
            $useDark = switch ($script:ThemePreference) { "Dark" { $true } "Light" { $false } default { Get-WindowsSystemThemeIsDark } }
            $script:IsDarkTheme = $useDark
            $accents = Get-WindowsAccentColors
            if ($useDark) {
                $accent = $accents.DarkAccent; $accentHover = $accents.DarkAccentHover; $accentText = Get-ContrastForeground $accent
                $accentSubtle = [System.Windows.Media.Color]::FromArgb(36, $accent.R, $accent.G, $accent.B)
                if ($script:MicaActive) {
                    Set-BrushResource "WindowBgBrush" ([System.Windows.Media.Color]::FromArgb(1,0,0,0)); Set-BrushResource "SidebarBgBrush" ([System.Windows.Media.Color]::FromArgb(45,16,16,18))
                    Set-BrushResource "CardBgBrush" ([System.Windows.Media.Color]::FromArgb(18,255,255,255)); Set-BrushResource "LogBgBrush" ([System.Windows.Media.Color]::FromArgb(110,14,14,16))
                } else {
                    Set-BrushResource "WindowBgBrush" ([System.Windows.Media.Color]::FromRgb(28,28,30)); Set-BrushResource "SidebarBgBrush" ([System.Windows.Media.Color]::FromRgb(22,22,25))
                    Set-BrushResource "CardBgBrush" ([System.Windows.Media.Color]::FromRgb(40,40,44)); Set-BrushResource "LogBgBrush" ([System.Windows.Media.Color]::FromRgb(20,20,23))
                }
                Set-BrushResource "CardSubtleBgBrush" ([System.Windows.Media.Color]::FromArgb(16,255,255,255)); Set-BrushResource "CardBorderBrush" ([System.Windows.Media.Color]::FromArgb(26,255,255,255))
                Set-BrushResource "DividerBrush" ([System.Windows.Media.Color]::FromArgb(22,255,255,255)); Set-BrushResource "ControlBgBrush" ([System.Windows.Media.Color]::FromArgb(22,255,255,255))
                Set-BrushResource "ControlHoverBrush" ([System.Windows.Media.Color]::FromArgb(34,255,255,255)); Set-BrushResource "ControlPressedBrush" ([System.Windows.Media.Color]::FromArgb(14,255,255,255))
                Set-BrushResource "ControlBorderBrush" ([System.Windows.Media.Color]::FromArgb(30,255,255,255)); Set-BrushResource "SubtleHoverBrush" ([System.Windows.Media.Color]::FromArgb(18,255,255,255))
                Set-BrushResource "NavActiveBrush" ([System.Windows.Media.Color]::FromArgb(38,$accent.R,$accent.G,$accent.B)); Set-BrushResource "TextPrimaryBrush" ([System.Windows.Media.Color]::FromRgb(255,255,255))
                Set-BrushResource "TextSecondaryBrush" ([System.Windows.Media.Color]::FromArgb(196,255,255,255)); Set-BrushResource "TextMutedBrush" ([System.Windows.Media.Color]::FromArgb(135,255,255,255))
                Set-BrushResource "AccentBrush" $accent; Set-BrushResource "AccentHoverBrush" $accentHover; Set-BrushResource "AccentTextBrush" $accentText; Set-BrushResource "AccentSubtleBgBrush" $accentSubtle
                Set-BrushResource "ProgressTrackBrush" ([System.Windows.Media.Color]::FromArgb(44,255,255,255)); Set-BrushResource "SuccessBrush" ([System.Windows.Media.Color]::FromRgb(108,203,95))
                Set-BrushResource "SuccessBgBrush" ([System.Windows.Media.Color]::FromArgb(34,108,203,95)); Set-BrushResource "WarningBrush" ([System.Windows.Media.Color]::FromRgb(252,225,0))
                Set-BrushResource "WarningBgBrush" ([System.Windows.Media.Color]::FromArgb(32,252,225,0)); Set-BrushResource "DangerBrush" ([System.Windows.Media.Color]::FromRgb(255,153,164))
                Set-BrushResource "DangerBgBrush" ([System.Windows.Media.Color]::FromArgb(34,255,153,164)); Set-BrushResource "ScrollThumbBrush" ([System.Windows.Media.Color]::FromArgb(90,200,200,200))
                Set-BrushResource "ThemeSwitchTrackBrush" ([System.Windows.Media.Color]::FromArgb(20,255,255,255)); Set-BrushResource "ThemeSwitchActiveBrush" ([System.Windows.Media.Color]::FromArgb(38,255,255,255))
                Set-BrushResource "ModalBackdropBrush" ([System.Windows.Media.Color]::FromArgb(175,8,10,14)); Set-BrushResource "ModalCardBgBrush" ([System.Windows.Media.Color]::FromRgb(38,39,44))
            } else {
                $accent = $accents.LightAccent; $accentHover = $accents.LightAccentHover; $accentText = Get-ContrastForeground $accent
                $accentSubtle = [System.Windows.Media.Color]::FromArgb(26, $accent.R, $accent.G, $accent.B)
                if ($script:MicaActive) {
                    Set-BrushResource "WindowBgBrush" ([System.Windows.Media.Color]::FromArgb(1,255,255,255)); Set-BrushResource "SidebarBgBrush" ([System.Windows.Media.Color]::FromArgb(110,235,235,238))
                    Set-BrushResource "CardBgBrush" ([System.Windows.Media.Color]::FromArgb(196,255,255,255)); Set-BrushResource "LogBgBrush" ([System.Windows.Media.Color]::FromArgb(208,250,250,250))
                } else {
                    Set-BrushResource "WindowBgBrush" ([System.Windows.Media.Color]::FromRgb(243,243,245)); Set-BrushResource "SidebarBgBrush" ([System.Windows.Media.Color]::FromRgb(234,235,239))
                    Set-BrushResource "CardBgBrush" ([System.Windows.Media.Color]::FromRgb(255,255,255)); Set-BrushResource "LogBgBrush" ([System.Windows.Media.Color]::FromRgb(249,250,251))
                }
                Set-BrushResource "CardSubtleBgBrush" ([System.Windows.Media.Color]::FromArgb(14,0,0,0)); Set-BrushResource "CardBorderBrush" ([System.Windows.Media.Color]::FromArgb(22,0,0,0))
                Set-BrushResource "DividerBrush" ([System.Windows.Media.Color]::FromArgb(20,0,0,0)); Set-BrushResource "ControlBgBrush" ([System.Windows.Media.Color]::FromArgb(210,255,255,255))
                Set-BrushResource "ControlHoverBrush" ([System.Windows.Media.Color]::FromArgb(245,255,255,255)); Set-BrushResource "ControlPressedBrush" ([System.Windows.Media.Color]::FromArgb(185,238,238,242))
                Set-BrushResource "ControlBorderBrush" ([System.Windows.Media.Color]::FromArgb(32,0,0,0)); Set-BrushResource "SubtleHoverBrush" ([System.Windows.Media.Color]::FromArgb(14,0,0,0))
                Set-BrushResource "NavActiveBrush" ([System.Windows.Media.Color]::FromArgb(28,$accent.R,$accent.G,$accent.B)); Set-BrushResource "TextPrimaryBrush" ([System.Windows.Media.Color]::FromRgb(24,24,27))
                Set-BrushResource "TextSecondaryBrush" ([System.Windows.Media.Color]::FromRgb(86,86,94)); Set-BrushResource "TextMutedBrush" ([System.Windows.Media.Color]::FromRgb(132,132,140))
                Set-BrushResource "AccentBrush" $accent; Set-BrushResource "AccentHoverBrush" $accentHover; Set-BrushResource "AccentTextBrush" $accentText; Set-BrushResource "AccentSubtleBgBrush" $accentSubtle
                Set-BrushResource "ProgressTrackBrush" ([System.Windows.Media.Color]::FromArgb(30,0,0,0)); Set-BrushResource "SuccessBrush" ([System.Windows.Media.Color]::FromRgb(15,123,15))
                Set-BrushResource "SuccessBgBrush" ([System.Windows.Media.Color]::FromArgb(24,15,123,15)); Set-BrushResource "WarningBrush" ([System.Windows.Media.Color]::FromRgb(157,93,0))
                Set-BrushResource "WarningBgBrush" ([System.Windows.Media.Color]::FromArgb(28,157,93,0)); Set-BrushResource "DangerBrush" ([System.Windows.Media.Color]::FromRgb(196,43,28))
                Set-BrushResource "DangerBgBrush" ([System.Windows.Media.Color]::FromArgb(24,196,43,28)); Set-BrushResource "ScrollThumbBrush" ([System.Windows.Media.Color]::FromArgb(95,110,110,110))
                Set-BrushResource "ThemeSwitchTrackBrush" ([System.Windows.Media.Color]::FromArgb(18,0,0,0)); Set-BrushResource "ThemeSwitchActiveBrush" ([System.Windows.Media.Color]::FromRgb(255,255,255))
                Set-BrushResource "ModalBackdropBrush" ([System.Windows.Media.Color]::FromArgb(125,15,23,42)); Set-BrushResource "ModalCardBgBrush" ([System.Windows.Media.Color]::FromRgb(255,255,255))
            }
            Apply-DwmAttributes -UseDark:$useDark
            Update-StepDotsAndActiveBrushes
        }

        function Initialize-WindowBackdrop {
            $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($Window)).Handle
            $hwndSource = [System.Windows.Interop.HwndSource]::FromHwnd($hwnd)
            $transEnabled = Get-WindowsTransparencyEnabled
            if ($SupportsMica22H2 -and $transEnabled -and $null -ne $hwndSource) {
                $hwndSource.CompositionTarget.BackgroundColor = [System.Windows.Media.Colors]::Transparent
                $m = New-Object FluentFixStudio.MARGINS; $m.cxLeftWidth = -1; $m.cxRightWidth = -1; $m.cyTopHeight = -1; $m.cyBottomHeight = -1
                $null = [FluentFixStudio.NativeMethods]::DwmExtendFrameIntoClientArea($hwnd, [ref]$m)
                $b = [FluentFixStudio.NativeMethods]::DWMSBT_MAINWINDOW
                $script:MicaActive = (([FluentFixStudio.NativeMethods]::DwmSetWindowAttribute($hwnd, [FluentFixStudio.NativeMethods]::DWMWA_SYSTEMBACKDROP_TYPE, [ref]$b, 4)) -eq 0)
            } elseif ($IsWin11 -and $transEnabled -and $null -ne $hwndSource) {
                $hwndSource.CompositionTarget.BackgroundColor = [System.Windows.Media.Colors]::Transparent
                $m = New-Object FluentFixStudio.MARGINS; $m.cxLeftWidth = -1; $m.cxRightWidth = -1; $m.cyTopHeight = -1; $m.cyBottomHeight = -1
                $null = [FluentFixStudio.NativeMethods]::DwmExtendFrameIntoClientArea($hwnd, [ref]$m)
                $mo = 1
                $script:MicaActive = (([FluentFixStudio.NativeMethods]::DwmSetWindowAttribute($hwnd, [FluentFixStudio.NativeMethods]::DWMWA_MICA_EFFECT, [ref]$mo, 4)) -eq 0)
            } else { $script:MicaActive = $false }
            if ($null -ne $hwndSource) {
                $hwndSource.AddHook([System.Windows.Interop.HwndSourceHook]{
                    param([IntPtr]$h, [int]$msg, [IntPtr]$wParam, [IntPtr]$lParam, [ref]$handled)
                    if (($msg -eq 0x001A -or $msg -eq 0x0320) -and $script:ThemePreference -eq "Auto") { Apply-Theme }
                    return [IntPtr]::Zero
                })
            }
        }
        #endregion

        #region Shared UI State, Logging, Navigation History & Toast
        $script:AllLogLines = New-Object System.Collections.Generic.List[string]; $script:PipelineLogLines = New-Object System.Collections.Generic.List[string]
        $script:AllLogDirty = $false; $script:PipelineLogDirty = $false; $script:Stopwatch = New-Object System.Diagnostics.Stopwatch
        $script:ActiveJobMode = "Idle"; $script:ActiveCmdId = 0; $script:CopiedResetAt = [DateTime]::MinValue
        $script:SelectedCatFilter = 0; $script:SearchFilterText = ""; $script:CatalogCardUI = @{}

        $script:NavHistory = New-Object System.Collections.Generic.List[object]
        $script:NavHistoryIndex = -1
        $script:IsHistoryNavigating = $false
        $script:CatLabelMap = @{
            0 = "All"; 1 = "System Repair"; 2 = "Network"; 3 = "WiFi & Firewall"; 4 = "Disk & Files"
            5 = "Users & Tools"; 6 = "Boot & Recovery"; 7 = "Updates & Security"; 8 = "PowerShell Admin"
        }

        function Format-NavTargetLabel([object]$state) {
            if ($null -eq $state) { return "" }
            switch ($state.View) {
                "Overview" { return "Overview & Status" }
                "Pipeline" { return "DISM & SFC Pipeline" }
                "Console"  { return "Execution Console" }
                "Catalog"  { return "Fix Commands ($($script:CatLabelMap[[int]$state.CatId]))" }
                default    { return $state.View }
            }
        }

        function Update-NavHistoryButtons {
            $canBack = ($script:NavHistoryIndex -gt 0)
            $canFwd  = ($script:NavHistoryIndex -ge 0 -and $script:NavHistoryIndex -lt ($script:NavHistory.Count - 1))
            $Controls["NavBackBtn"].IsEnabled = $canBack
            $Controls["NavForwardBtn"].IsEnabled = $canFwd
            $Controls["NavBackBtn"].ToolTip = if ($canBack) { "Back to $(Format-NavTargetLabel $script:NavHistory[$script:NavHistoryIndex - 1]) (Alt+Left)" } else { "Back (Alt+Left)" }
            $Controls["NavForwardBtn"].ToolTip = if ($canFwd) { "Forward to $(Format-NavTargetLabel $script:NavHistory[$script:NavHistoryIndex + 1]) (Alt+Right)" } else { "Forward (Alt+Right)" }
        }

        $script:ToastTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:ToastTimer.Interval = [TimeSpan]::FromSeconds(2.5)
        $script:ToastTimer.Add_Tick({ $Controls["ToastBanner"].Visibility = "Collapsed"; $script:ToastTimer.Stop() })

        function Show-Toast([string]$msg) { $Controls["ToastText"].Text = $msg; $Controls["ToastBanner"].Visibility = "Visible"; $script:ToastTimer.Stop(); $script:ToastTimer.Start() }

        function Add-ConsoleLog([string]$msg, [bool]$toPipeline = $false) {
            $line = "[$((Get-Date).ToString('HH:mm:ss'))] $msg"
            $script:AllLogLines.Add($line); $script:AllLogDirty = $true; $Controls["BottomLatestLog"].Text = $line
            if ($toPipeline) { $script:PipelineLogLines.Add($line); $script:PipelineLogDirty = $true }
        }

        function Set-GlobalStatus([string]$text, [string]$tone = "Info") {
            $Controls["GlobalStatusText"].Text = $text
            $bgKey = switch ($tone) { "Ok" { "SuccessBgBrush" } "Warn" { "WarningBgBrush" } "Danger" { "DangerBgBrush" } default { "AccentSubtleBgBrush" } }
            $fgKey = switch ($tone) { "Ok" { "SuccessBrush" } "Warn" { "WarningBrush" } "Danger" { "DangerBrush" } default { "AccentBrush" } }
            $Controls["GlobalStatusPill"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, $bgKey)
            $Controls["GlobalStatusText"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $fgKey)
        }

        function Set-BusyButtons([bool]$busy) {
            $Controls["PipelineStartButton"].IsEnabled = -not $busy; $Controls["BtnOvRunPipeline"].IsEnabled = -not $busy
            $Controls["BottomCancelBtn"].Visibility = if ($busy) { "Visible" } else { "Collapsed" }
            foreach ($k in $script:CatalogCardUI.Keys) { $script:CatalogCardUI[$k].RunBtn.IsEnabled = -not $busy }
        }
        #endregion

        #region Overview & Catalog Card Builders
        function New-KVRow([string]$key, [string]$val) {
            $g = New-Object System.Windows.Controls.Grid; $g.Margin = New-Object System.Windows.Thickness(0, 0, 0, 7)
            $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = New-Object System.Windows.GridLength(128)
            $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
            $g.ColumnDefinitions.Add($c1); $g.ColumnDefinitions.Add($c2)
            $t1 = New-Object System.Windows.Controls.TextBlock; $t1.Text = $key; $t1.FontSize = 12; $t1.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextMutedBrush"); [System.Windows.Controls.Grid]::SetColumn($t1, 0)
            $t2 = New-Object System.Windows.Controls.TextBlock; $t2.Text = $val; $t2.FontSize = 12; $t2.TextWrapping = "Wrap"; $t2.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextPrimaryBrush"); [System.Windows.Controls.Grid]::SetColumn($t2, 1)
            $g.Children.Add($t1) | Out-Null; $g.Children.Add($t2) | Out-Null
            return $g
        }

        foreach ($cm in @(
    @{ Id=1; Name="1. System Repair";    Count="5 cmds"; Glyph=([string][char]0xE90F) },
    @{ Id=2; Name="2. Network";          Count="9 cmds"; Glyph=([string][char]0xE839) },
    @{ Id=3; Name="3. WiFi & Firewall";  Count="6 cmds"; Glyph=([string][char]0xE701) },
    @{ Id=4; Name="4. Disk & Files";     Count="7 cmds"; Glyph=([string][char]0xEDA2) },
    @{ Id=5; Name="5. Users & Tools";    Count="9 cmds"; Glyph=([string][char]0xE77B) },
    @{ Id=6; Name="6. Boot & Recovery";  Count="8 cmds"; Glyph=([string][char]0xE7E8) },
    @{ Id=7; Name="7. Updates & Security"; Count="5 cmds"; Glyph=([string][char]0xE895) },
    @{ Id=8; Name="8. PowerShell Admin"; Count="9 cmds"; Glyph=([string][char]0xE943) }
)) {
    $tb = New-Object System.Windows.Controls.Button
    $tb.Style = $Window.Resources["FluentSecondaryButton"]
    $tb.Margin = New-Object System.Windows.Thickness(4)
    $tb.Padding = New-Object System.Windows.Thickness(12,10,12,10)
    $tb.HorizontalContentAlignment = "Stretch"
    $tb.Tag = $cm.Id

    # Define two columns so the title and command count never collide
    $g = New-Object System.Windows.Controls.Grid
    $colLeft = New-Object System.Windows.Controls.ColumnDefinition
    $colLeft.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colRight = New-Object System.Windows.Controls.ColumnDefinition
    $colRight.Width = [System.Windows.GridLength]::Auto
    $g.ColumnDefinitions.Add($colLeft)
    $g.ColumnDefinitions.Add($colRight)

    # Use a Grid for the left side so TextTrimming works properly
    $lf = New-Object System.Windows.Controls.Grid
    $icCol = New-Object System.Windows.Controls.ColumnDefinition
    $icCol.Width = [System.Windows.GridLength]::Auto
    $lbCol = New-Object System.Windows.Controls.ColumnDefinition
    $lbCol.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $lf.ColumnDefinitions.Add($icCol)
    $lf.ColumnDefinitions.Add($lbCol)
    [System.Windows.Controls.Grid]::SetColumn($lf, 0)

    $ic = New-Object System.Windows.Controls.TextBlock
    $ic.Text = $cm.Glyph
    $ic.FontFamily = New-Object System.Windows.Media.FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets")
    $ic.FontSize = 14
    $ic.VerticalAlignment = "Center"
    $ic.Margin = New-Object System.Windows.Thickness(0,0,9,0)
    $ic.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "AccentBrush")
    [System.Windows.Controls.Grid]::SetColumn($ic, 0)

    $lb = New-Object System.Windows.Controls.TextBlock
    $lb.Text = $cm.Name
    $lb.FontFamily = New-Object System.Windows.Media.FontFamily("Segoe UI")
    $lb.FontSize = 12.5
    $lb.FontWeight = "SemiBold"
    $lb.VerticalAlignment = "Center"
    $lb.TextTrimming = "CharacterEllipsis"
    $lb.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextPrimaryBrush")
    [System.Windows.Controls.Grid]::SetColumn($lb, 1)

    $lf.Children.Add($ic) | Out-Null
    $lf.Children.Add($lb) | Out-Null

    $cn = New-Object System.Windows.Controls.TextBlock
    $cn.Text = $cm.Count
    $cn.FontFamily = New-Object System.Windows.Media.FontFamily("Segoe UI")
    $cn.FontSize = 11.5
    $cn.Margin = New-Object System.Windows.Thickness(10,0,0,0)
    $cn.HorizontalAlignment = "Right"
    $cn.VerticalAlignment = "Center"
    $cn.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextMutedBrush")
    [System.Windows.Controls.Grid]::SetColumn($cn, 1)

    $g.Children.Add($lf) | Out-Null
    $g.Children.Add($cn) | Out-Null
    $tb.Content = $g

    $tb.Add_Click({ param($s, $e); Open-CatalogCategory ([int]$s.Tag) $true })
    $Controls["OvCategoryGrid"].Children.Add($tb) | Out-Null
}

        function Set-CatalogCardStatus([int]$cmdId, [string]$statusText, [string]$tone) {
            if (-not $script:CatalogCardUI.ContainsKey($cmdId)) { return }
            $ui = $script:CatalogCardUI[$cmdId]; $ui.StatusTxt.Text = $statusText
            $bgKey = switch ($tone) { "Ok" { "SuccessBgBrush" } "Warn" { "WarningBgBrush" } "Danger" { "DangerBgBrush" } "Info" { "AccentSubtleBgBrush" } default { "CardSubtleBgBrush" } }
            $fgKey = switch ($tone) { "Ok" { "SuccessBrush" } "Warn" { "WarningBrush" } "Danger" { "DangerBrush" } "Info" { "AccentBrush" } default { "TextSecondaryBrush" } }
            $ui.StatusPill.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, $bgKey)
            $ui.StatusTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $fgKey)
        }

        foreach ($cmd in $Script:CommandCatalog) {
            $card = New-Object System.Windows.Controls.Border; $card.BorderThickness = New-Object System.Windows.Thickness(1); $card.CornerRadius = New-Object System.Windows.CornerRadius(8); $card.Padding = New-Object System.Windows.Thickness(16,13,16,13); $card.Margin = New-Object System.Windows.Thickness(0,0,0,9)
            $card.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "CardBgBrush"); $card.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, "CardBorderBrush")
            $grid = New-Object System.Windows.Controls.Grid
            $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
            $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::Auto
            $grid.ColumnDefinitions.Add($c0); $grid.ColumnDefinitions.Add($c1)

            $leftStack = New-Object System.Windows.Controls.StackPanel; $leftStack.Margin = New-Object System.Windows.Thickness(0,0,16,0)
            $topRow = New-Object System.Windows.Controls.WrapPanel; $topRow.Orientation = "Horizontal"

            $numPill = New-Object System.Windows.Controls.Border; $numPill.CornerRadius = New-Object System.Windows.CornerRadius(5); $numPill.Padding = New-Object System.Windows.Thickness(7,2,7,2); $numPill.Margin = New-Object System.Windows.Thickness(0,0,8,2); $numPill.VerticalAlignment = "Center"; $numPill.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "AccentSubtleBgBrush")
            $numTxt = New-Object System.Windows.Controls.TextBlock; $numTxt.Text = ("{0:D2}" -f $cmd.Id); $numTxt.FontSize = 11; $numTxt.FontWeight = "Bold"; $numTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "AccentBrush"); $numPill.Child = $numTxt

            $catPill = New-Object System.Windows.Controls.Border; $catPill.CornerRadius = New-Object System.Windows.CornerRadius(5); $catPill.BorderThickness = New-Object System.Windows.Thickness(1); $catPill.Padding = New-Object System.Windows.Thickness(7,2,7,2); $catPill.Margin = New-Object System.Windows.Thickness(0,0,9,2); $catPill.VerticalAlignment = "Center"; $catPill.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "CardSubtleBgBrush"); $catPill.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, "CardBorderBrush")
            $catTxt = New-Object System.Windows.Controls.TextBlock; $catTxt.Text = $cmd.Category; $catTxt.FontSize = 10.5; $catTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextSecondaryBrush"); $catPill.Child = $catTxt

            $titleTxt = New-Object System.Windows.Controls.TextBlock; $titleTxt.Text = $cmd.Title; $titleTxt.FontSize = 13.5; $titleTxt.FontWeight = "SemiBold"; $titleTxt.VerticalAlignment = "Center"; $titleTxt.Margin = New-Object System.Windows.Thickness(0,0,0,2); $titleTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextPrimaryBrush")

            $typePill = New-Object System.Windows.Controls.Border; $typePill.CornerRadius = New-Object System.Windows.CornerRadius(10); $typePill.Padding = New-Object System.Windows.Thickness(8,2,8,2); $typePill.Margin = New-Object System.Windows.Thickness(9,0,0,2); $typePill.VerticalAlignment = "Center"
            $tBg = switch ($cmd.BadgeTone) { "Ok" { "SuccessBgBrush" } "Warn" { "WarningBgBrush" } "Danger" { "DangerBgBrush" } default { "AccentSubtleBgBrush" } }
            $tFg = switch ($cmd.BadgeTone) { "Ok" { "SuccessBrush" } "Warn" { "WarningBrush" } "Danger" { "DangerBrush" } default { "AccentBrush" } }
            $typePill.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, $tBg)
            $typeTxt = New-Object System.Windows.Controls.TextBlock; $typeTxt.Text = $cmd.Badge; $typeTxt.FontSize = 10.5; $typeTxt.FontWeight = "SemiBold"; $typeTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $tFg); $typePill.Child = $typeTxt

            $topRow.Children.Add($numPill) | Out-Null; $topRow.Children.Add($catPill) | Out-Null; $topRow.Children.Add($titleTxt) | Out-Null; $topRow.Children.Add($typePill) | Out-Null

            $descTxt = New-Object System.Windows.Controls.TextBlock; $descTxt.Text = $cmd.Description; $descTxt.FontSize = 12; $descTxt.TextWrapping = "Wrap"; $descTxt.Margin = New-Object System.Windows.Thickness(0,4,0,8); $descTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextSecondaryBrush")

            $cmdBar = New-Object System.Windows.Controls.Border; $cmdBar.CornerRadius = New-Object System.Windows.CornerRadius(5); $cmdBar.BorderThickness = New-Object System.Windows.Thickness(1); $cmdBar.Padding = New-Object System.Windows.Thickness(10,5,6,5)
            $cmdBar.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "LogBgBrush"); $cmdBar.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, "CardBorderBrush")
            $cmdBarGrid = New-Object System.Windows.Controls.Grid
            $cc0 = New-Object System.Windows.Controls.ColumnDefinition; $cc0.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
            $cc1 = New-Object System.Windows.Controls.ColumnDefinition; $cc1.Width = [System.Windows.GridLength]::Auto
            $cmdBarGrid.ColumnDefinitions.Add($cc0); $cmdBarGrid.ColumnDefinitions.Add($cc1)

            $cmdText = New-Object System.Windows.Controls.TextBlock; $cmdText.Text = $cmd.Command; $cmdText.FontFamily = New-Object System.Windows.Media.FontFamily("Cascadia Mono, Consolas"); $cmdText.FontSize = 11.8; $cmdText.TextTrimming = "CharacterEllipsis"; $cmdText.VerticalAlignment = "Center"; $cmdText.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextPrimaryBrush"); [System.Windows.Controls.Grid]::SetColumn($cmdText, 0)

            $copyBtn = New-Object System.Windows.Controls.Button; $copyBtn.Style = $Window.Resources["FluentSubtleButton"]; $copyBtn.Padding = New-Object System.Windows.Thickness(7,2,7,2); $copyBtn.ToolTip = "Copy command syntax"; $copyBtn.Tag = $cmd.Command
            $cp = New-Object System.Windows.Controls.StackPanel; $cp.Orientation = "Horizontal"
            $ci = New-Object System.Windows.Controls.TextBlock; $ci.Text = [string][char]0xE8C8; $ci.FontFamily = New-Object System.Windows.Media.FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets"); $ci.FontSize = 10.5; $ci.VerticalAlignment = "Center"; $ci.Margin = New-Object System.Windows.Thickness(0,0,4,0)
            $cl = New-Object System.Windows.Controls.TextBlock; $cl.Text = "Copy"; $cl.FontSize = 11
            $cp.Children.Add($ci) | Out-Null; $cp.Children.Add($cl) | Out-Null; $copyBtn.Content = $cp
            $copyBtn.Add_Click({ param($s, $e); try { [System.Windows.Clipboard]::SetText([string]$s.Tag); Show-Toast "Copied: $($s.Tag)" } catch { } })
            [System.Windows.Controls.Grid]::SetColumn($copyBtn, 1)
            $cmdBarGrid.Children.Add($cmdText) | Out-Null; $cmdBarGrid.Children.Add($copyBtn) | Out-Null; $cmdBar.Child = $cmdBarGrid

            $leftStack.Children.Add($topRow) | Out-Null; $leftStack.Children.Add($descTxt) | Out-Null; $leftStack.Children.Add($cmdBar) | Out-Null

            $rightStack = New-Object System.Windows.Controls.StackPanel; $rightStack.Orientation = "Horizontal"; $rightStack.VerticalAlignment = "Center"
            $statusPill = New-Object System.Windows.Controls.Border; $statusPill.CornerRadius = New-Object System.Windows.CornerRadius(10); $statusPill.Padding = New-Object System.Windows.Thickness(9,4,9,4); $statusPill.Margin = New-Object System.Windows.Thickness(0,0,10,0); $statusPill.VerticalAlignment = "Center"; $statusPill.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "CardSubtleBgBrush")
            $statusTxt = New-Object System.Windows.Controls.TextBlock; $statusTxt.Text = "Ready"; $statusTxt.FontSize = 11; $statusTxt.FontWeight = "SemiBold"; $statusTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextSecondaryBrush"); $statusPill.Child = $statusTxt

            $runBtn = New-Object System.Windows.Controls.Button; $runBtn.MinWidth = 96; $runBtn.Tag = $cmd.Id
            $runBtn.Style = if ($cmd.Caution) { $Window.Resources["FluentCautionButton"] } else { $Window.Resources["FluentSecondaryButton"] }
            $runBtn.Content = if ($cmd.ExecType -eq "GUI") { "Launch" } elseif (@($cmd.Params).Count -gt 0) { "Configure" } else { "Run" }
            $runBtn.Add_Click({ param($s, $e); Invoke-CatalogCardAction ([int]$s.Tag) })

            $rightStack.Children.Add($statusPill) | Out-Null; $rightStack.Children.Add($runBtn) | Out-Null
            [System.Windows.Controls.Grid]::SetColumn($leftStack, 0); [System.Windows.Controls.Grid]::SetColumn($rightStack, 1)
            $grid.Children.Add($leftStack) | Out-Null; $grid.Children.Add($rightStack) | Out-Null; $card.Child = $grid
            $Controls["PanelCatalogCards"].Children.Add($card) | Out-Null
            $script:CatalogCardUI[$cmd.Id] = [PSCustomObject]@{ Meta = $cmd; Card = $card; StatusPill = $statusPill; StatusTxt = $statusTxt; RunBtn = $runBtn; CmdText = $cmdText; CopyBtn = $copyBtn }
        }

        function Set-CatalogCardCommand([int]$cmdId, [string]$newCmd) {
            if (-not $script:CatalogCardUI.ContainsKey($cmdId)) { return }
            $ui = $script:CatalogCardUI[$cmdId]
            $ui.Meta.Command = $newCmd
            $ui.CmdText.Text = $newCmd
            $ui.CopyBtn.Tag  = $newCmd
        }

        function Initialize-DefragDefaultCommand {
            if (-not $script:CatalogCardUI.ContainsKey(23)) { return }
            $cmd23 = $script:CatalogCardUI[23].Meta
            $drives = @(Get-SystemDriveChoices)
            $defaultDrive = ""
            if (@($cmd23.Params).Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($cmd23.Params[0].Default)) {
                $match = $drives | Where-Object { $_.Value -eq $cmd23.Params[0].Default } | Select-Object -First 1
                if ($null -ne $match) { $defaultDrive = [string]$match.Value }
            }
            if ([string]::IsNullOrWhiteSpace($defaultDrive) -and $drives.Count -gt 0) {
                $defaultDrive = [string]$drives[0].Value
            }
            if ([string]::IsNullOrWhiteSpace($defaultDrive)) { $defaultDrive = $env:SystemDrive }

            $opt = Get-OptimizeDriveInfo $defaultDrive
            Set-CatalogCardCommand 23 $opt.DisplayCmd
            if (@($cmd23.Params).Count -gt 0) { $cmd23.Params[0].Default = $opt.Drive }
        }

        function Update-CatalogFilter {
            $q = $script:SearchFilterText.Trim().ToLowerInvariant(); $cat = $script:SelectedCatFilter; $visible = 0
            foreach ($cmd in $Script:CommandCatalog) {
                $ui = $script:CatalogCardUI[$cmd.Id]
                $matchCat = ($cat -eq 0) -or ($cmd.CatId -eq $cat)
                $matchSearch = ($q.Length -eq 0) -or ("$($cmd.Title) $($cmd.Command) $($cmd.Description) $($cmd.Category)".ToLowerInvariant().Contains($q))
                if ($matchCat -and $matchSearch) { $ui.Card.Visibility = "Visible"; $visible++ } else { $ui.Card.Visibility = "Collapsed" }
            }
            $Controls["CatalogMatchCount"].Text = "Showing $visible of $($Script:CommandCatalog.Count)"
        }

        function Get-VisibleCatalogCommandIds {
            $ids = New-Object System.Collections.Generic.List[int]
            foreach ($cmd in $Script:CommandCatalog) {
                if ($script:CatalogCardUI[$cmd.Id].Card.Visibility -eq "Visible") { $ids.Add([int]$cmd.Id) }
            }
            if ($ids.Count -eq 0) {
                foreach ($cmd in $Script:CommandCatalog) { $ids.Add([int]$cmd.Id) }
            }
            return $ids.ToArray()
        }
        #endregion

        #region Pipeline UI Helpers
        function Set-HeroState {
            param([string]$State, [string]$Title, [string]$Subtitle)
            $Controls["HeroTitle"].Text = $Title; $Controls["HeroSubtitle"].Text = $Subtitle
            $Controls["HeroSpinner"].Visibility = if ($State -eq "Running") { "Visible" } else { "Collapsed" }
            switch ($State) {
                "Running"   { $Controls["HeroIconGlyph"].Text = [string][char]0xE90F; $Controls["HeroIconBadge"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "AccentSubtleBgBrush"); $Controls["HeroIconGlyph"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "AccentBrush") }
                "Success"   { $Controls["HeroIconGlyph"].Text = [string][char]0xE73E; $Controls["HeroIconBadge"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "SuccessBgBrush"); $Controls["HeroIconGlyph"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "SuccessBrush") }
                "Warning"   { $Controls["HeroIconGlyph"].Text = [string][char]0xE7BA; $Controls["HeroIconBadge"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "WarningBgBrush"); $Controls["HeroIconGlyph"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "WarningBrush") }
                "Error"     { $Controls["HeroIconGlyph"].Text = [string][char]0xEA39; $Controls["HeroIconBadge"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "DangerBgBrush"); $Controls["HeroIconGlyph"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "DangerBrush") }
                "Cancelled" { $Controls["HeroIconGlyph"].Text = [string][char]0xE711; $Controls["HeroIconBadge"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "CardSubtleBgBrush"); $Controls["HeroIconGlyph"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextSecondaryBrush") }
                default     { $Controls["HeroIconGlyph"].Text = [string][char]0xE90F; $Controls["HeroIconBadge"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "AccentSubtleBgBrush"); $Controls["HeroIconGlyph"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "AccentBrush") }
            }
        }

        function Set-StepCardState {
            param([int]$Step, [string]$State, [string]$BadgeText, [string]$SubText)
            $script:StepStates[$Step] = $State
            $card = $Controls["Step${Step}Card"]; $iconBg = $Controls["Step${Step}IconBg"]; $icon = $Controls["Step${Step}Icon"]
            $sub = $Controls["Step${Step}Sub"]; $pct = $Controls["Step${Step}Pct"]; $badge = $Controls["Step${Step}Badge"]; $badgeTxt = $Controls["Step${Step}BadgeText"]; $prog = $Controls["Step${Step}Progress"]
            if (-not [string]::IsNullOrEmpty($SubText)) { $sub.Text = $SubText }
            if (-not [string]::IsNullOrEmpty($BadgeText)) { $badgeTxt.Text = $BadgeText }
            $defaultIcons = @{ 1 = ([string][char]0xE9F5); 2 = ([string][char]0xE770); 3 = ([string][char]0xE74D) }
            switch ($State) {
                "Running"   { $card.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty,"AccentBrush"); $iconBg.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"AccentSubtleBgBrush"); $icon.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"AccentBrush"); $icon.Text=$defaultIcons[$Step]; $badge.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"AccentSubtleBgBrush"); $badgeTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"AccentBrush"); $prog.Visibility="Visible"; $prog.IsIndeterminate=$true; $pct.Text="..." }
                "Success"   { $card.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty,"CardBorderBrush"); $iconBg.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"SuccessBgBrush"); $icon.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"SuccessBrush"); $icon.Text=[string][char]0xE73E; $badge.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"SuccessBgBrush"); $badgeTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"SuccessBrush"); $prog.IsIndeterminate=$false; $prog.Value=100; $prog.Visibility="Collapsed"; $pct.Text="" }
                "Warning"   { $card.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty,"CardBorderBrush"); $iconBg.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"WarningBgBrush"); $icon.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"WarningBrush"); $icon.Text=[string][char]0xE7BA; $badge.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"WarningBgBrush"); $badgeTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"WarningBrush"); $prog.IsIndeterminate=$false; $prog.Visibility="Collapsed"; $pct.Text="" }
                "Error"     { $card.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty,"CardBorderBrush"); $iconBg.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"DangerBgBrush"); $icon.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"DangerBrush"); $icon.Text=[string][char]0xEA39; $badge.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"DangerBgBrush"); $badgeTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"DangerBrush"); $prog.IsIndeterminate=$false; $prog.Visibility="Collapsed"; $pct.Text="" }
                "Cancelled" { $card.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty,"CardBorderBrush"); $iconBg.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"CardSubtleBgBrush"); $icon.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"TextMutedBrush"); $icon.Text=$defaultIcons[$Step]; $badge.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"CardSubtleBgBrush"); $badgeTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"TextMutedBrush"); $prog.IsIndeterminate=$false; $prog.Visibility="Collapsed"; $pct.Text="" }
                default     { $card.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty,"CardBorderBrush"); $iconBg.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"CardSubtleBgBrush"); $icon.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"TextSecondaryBrush"); $icon.Text=$defaultIcons[$Step]; $badge.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"CardSubtleBgBrush"); $badgeTxt.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"TextSecondaryBrush"); $prog.IsIndeterminate=$false; $prog.Value=0; $prog.Visibility="Collapsed"; $pct.Text="" }
            }
            Update-StepDotsAndActiveBrushes
        }

        function Set-LiveProgress([int]$Step, [double]$Percent, [bool]$IsIndeterminate) {
            $mainBar = $Controls["MainProgressBar"]
            if ($IsIndeterminate) {
                $mainBar.IsIndeterminate = $true; $Controls["HeroPercentText"].Text = "..."
                if ($Step -ge 1 -and $Step -le 3) { $Controls["Step${Step}Progress"].IsIndeterminate = $true; $Controls["Step${Step}Pct"].Text = "..." }
            } else {
                $c = [Math]::Max(0.0, [Math]::Min(100.0, $Percent))
                $mainBar.IsIndeterminate = $false; $mainBar.Value = $c
                $fmt = if (($c % 1) -eq 0) { "{0:0}%" -f $c } else { "{0:0.0}%" -f $c }
                $Controls["HeroPercentText"].Text = $fmt
                if ($Step -ge 1 -and $Step -le 3) { $Controls["Step${Step}Progress"].IsIndeterminate = $false; $Controls["Step${Step}Progress"].Value = $c; $Controls["Step${Step}Pct"].Text = $fmt }
            }
        }
        #endregion

#region Background Worker Sync & Scripts
        $Sync = [hashtable]::Synchronized(@{
            UiQueue = (New-Object "System.Collections.Concurrent.ConcurrentQueue[hashtable]")
            Runner  = (New-Object FluentFixStudio.ProcessRunner)
            DismPath = $DismExePath; SfcPath = $SfcExePath; CmdPath = $CmdExePath; SystemDir = $SystemDir
            WorkerPs = $null; WorkerHandle = $null; TelPs = $null; TelHandle = $null
        })

        $TelemetryWorkerScript = {
            param($Sync)
            try {
                $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
                $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
                $cpu = @(Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue); $pCpu = $cpu | Select-Object -First 1
                $osClean = ($os.Caption -replace "^Microsoft\s+", "").Trim()
                $cv = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction SilentlyContinue
                $dispVer = if ($cv -and $cv.PSObject.Properties["DisplayVersion"]) { [string]$cv.DisplayVersion } elseif ($cv -and $cv.PSObject.Properties["ReleaseId"]) { [string]$cv.ReleaseId } else { "" }
                $ubr = if ($cv -and $cv.PSObject.Properties["UBR"]) { ".$($cv.UBR)" } else { "" }
                $uptime = (Get-Date) - $os.LastBootUpTime
                $cpuLoads = @($cpu | Where-Object { $null -ne $_.LoadPercentage } | ForEach-Object { $_.LoadPercentage })
                $cpuLoad  = if ($cpuLoads.Count -gt 0) { [math]::Round(($cpuLoads | Measure-Object -Average).Average, 0) } else { 0 }
                $totalMem = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1); $freeMem = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
                $usedMem  = [math]::Round($totalMem - $freeMem, 1); $ramPct = if ($totalMem -gt 0) { [math]::Round(($usedMem / $totalMem) * 100, 0) } else { 0 }
                $vol = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$($env:SystemDrive)'" -ErrorAction SilentlyContinue
                $diskFreeGb = if ($vol -and $vol.Size -gt 0) { [math]::Round($vol.FreeSpace / 1GB, 1) } else { 0 }
                $diskTotGb  = if ($vol -and $vol.Size -gt 0) { [math]::Round($vol.Size / 1GB, 1) } else { 0 }
                $diskPct    = if ($vol -and $vol.Size -gt 0) { [math]::Round(($vol.FreeSpace / $vol.Size) * 100, 1) } else { 0 }
                $nic = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq "Up" -and $_.HardwareInterface } | Select-Object -First 1
                $ip4 = if ($nic) { (Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1).IPAddress } else { "Disconnected" }
                $pingOk = $false; $pingMs = $null
                try { $p = New-Object System.Net.NetworkInformation.Ping; $r = $p.Send("1.1.1.1", 1500); if ($r -and $r.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) { $pingOk = $true; $pingMs = $r.RoundtripTime }; $p.Dispose() } catch { }
                $rebPending = (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending") -or (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired")
                $defOn = $false; try { $mp = Get-MpComputerStatus -ErrorAction Stop; $defOn = [bool]$mp.RealTimeProtectionEnabled } catch { }
                $Sync.UiQueue.Enqueue(@{
                    Type="Telemetry"; OsClean=$osClean; DispVer=$dispVer; BuildFull="$($os.BuildNumber)$ubr"; Arch=[string]$os.OSArchitecture
                    HwModel="$($cs.Manufacturer) $($cs.Model)".Trim(); CpuName=if($pCpu){($pCpu.Name -replace "\s+"," ").Trim()}else{"Unknown CPU"}
                    Uptime="$($uptime.Days)d $($uptime.Hours)h $($uptime.Minutes)m"; CpuRamVal="$cpuLoad% / $ramPct%"; CpuRamSub="$usedMem GB / $totalMem GB RAM"
                    DiskVal="$diskFreeGb GB"; DiskSub="$diskPct% free of $diskTotGb GB ($($env:SystemDrive))"
                    NetVal=if($pingOk){"Online (${pingMs}ms)"}elseif($nic){"Local Only"}else{"Offline"}; NetSub=if($nic){"$($nic.Name) ($ip4)"}else{"No active hardware adapter"}
                    SecVal=if($defOn){"Defender Active"}else{"Check Security"}; SecSub=if($rebPending){"Pending Reboot Detected"}else{"No Pending Reboot"}
                })
            } catch { $Sync.UiQueue.Enqueue(@{ Type="TelemetryErr"; Message=$_.Exception.Message }) }
        }

        $PipelineWorkerScript = {
            param($Sync)
            function Send-Ui([hashtable]$Payload) { $Sync.UiQueue.Enqueue($Payload) }
            function Wait-CancellableMs([int]$Milliseconds) {
                $elapsed = 0
                while ($elapsed -lt $Milliseconds) { if ($Sync.Runner.IsCancelRequested) { throw (New-Object System.OperationCanceledException) }; Start-Sleep -Milliseconds 100; $elapsed += 100 }
            }
            function Invoke-StreamedCommand {
                param([int]$Step, [string]$FilePath, [string]$Arguments, [bool]$IsUnicode, [string]$DisplayCmd)
                Send-Ui @{ Type = "PipeCommand"; Text = $DisplayCmd }; Send-Ui @{ Type = "PipeProgress"; Step = $Step; Percent = 0.0; Indeterminate = $true }; Send-Ui @{ Type = "PipeLog"; Text = ">> $DisplayCmd" }
                $procQueue = New-Object "System.Collections.Concurrent.ConcurrentQueue[FluentFixStudio.ProcessOutputItem]"
                $proc = $Sync.Runner.StartProcess($FilePath, $Arguments, $IsUnicode, $procQueue)
                if ($null -eq $proc) { return @{ ExitCode = -1; OutputText = ""; Cancelled = $true } }
                $collected = New-Object System.Collections.Generic.List[string]; $lastLoggedPct = -1
                $drainQueue = {
                    $item = $null
                    while ($procQueue.TryDequeue([ref]$item)) {
                        $line = $item.Line; if ([string]::IsNullOrWhiteSpace($line)) { continue }; $trimmed = $line.Trim()
                        if ($trimmed -match "(\d+(?:[.,]\d+)?)\s*%") {
                            $numStr = $Matches[1].Replace(",", "."); [double]$pct = 0.0
                            if ([double]::TryParse($numStr, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$pct)) {
                                Send-Ui @{ Type = "PipeProgress"; Step = $Step; Percent = $pct; Indeterminate = $false }
                                if ($trimmed -match "^\[[=\s\d.,%]+?\]$") { continue }
                                if ($trimmed -match "^Verification\s+\d+\s*%\s*complete") {
                                    $m = [int][Math]::Floor($pct)
                                    if (($m -eq 100 -or ($m % 25 -eq 0 -and $m -gt 0)) -and $m -ne $lastLoggedPct) { $lastLoggedPct = $m; Send-Ui @{ Type = "PipeLog"; Text = $trimmed } }
                                    $collected.Add($trimmed); continue
                                }
                            }
                        }
                        $collected.Add($trimmed); if ($item.IsError) { Send-Ui @{ Type = "PipeLog"; Text = "[stderr] $trimmed" } } else { Send-Ui @{ Type = "PipeLog"; Text = $trimmed } }
                    }
                }
                while (-not $proc.HasExited) { & $drainQueue; Start-Sleep -Milliseconds 60 }
                $proc.WaitForExit(); Start-Sleep -Milliseconds 80; & $drainQueue
                $exitCode = $proc.ExitCode; $Sync.Runner.ClearCurrentProcess()
                return @{ ExitCode = $exitCode; OutputText = ($collected -join "`n"); Cancelled = $Sync.Runner.IsCancelRequested }
            }

            $needsRestart = $false; $hasWarnings = $false; $sfcSummary = "Verification completed"
            try {
                # STEP 1
                Send-Ui @{ Type="PipeStepHeader"; Step=1; HeroTitle="Scanning Component Store Health..."; HeroSub="Running DISM /ScanHealth to inspect WinSxS integrity." }
                Send-Ui @{ Type="PipeStep"; Step=1; State="Running"; Badge="Scanning"; Sub="Phase 1a: Running DISM /Online /Cleanup-Image /ScanHealth..." }
                Send-Ui @{ Type="PipeLog"; Text="============================================================" }; Send-Ui @{ Type="PipeLog"; Text="[1/3] Step 1a: Scanning Component Store Health (DISM /ScanHealth)" }
                $resScan = Invoke-StreamedCommand -Step 1 -FilePath $Sync.DismPath -Arguments "/English /Online /Cleanup-Image /ScanHealth" -IsUnicode $false -DisplayCmd "dism.exe /English /Online /Cleanup-Image /ScanHealth"
                if ($resScan.Cancelled) { throw (New-Object System.OperationCanceledException) }
                Send-Ui @{ Type="PipeProgress"; Step=1; Percent=100.0; Indeterminate=$false }

                if ($resScan.OutputText -match "No component store corruption detected") {
                    Send-Ui @{ Type="PipeLog"; Text="[+] ScanHealth complete (100%). Component store is healthy - skipping RestoreHealth." }
                    Send-Ui @{ Type="PipeStep"; Step=1; State="Success"; Badge="Healthy"; Sub="ScanHealth complete: No corruption detected - RestoreHealth skipped" }
                } else {
                    Send-Ui @{ Type="PipeLog"; Text="[!] ScanHealth complete (100%). Corruption or issues detected." }
                    Send-Ui @{ Type="PipeLog"; Text="[!] Transitioning to Step 1b: Beginning DISM /RestoreHealth..." }
                    Send-Ui @{ Type="PipeStepHeader"; Step=1; HeroTitle="ScanHealth Complete - Starting Restore..."; HeroSub="Corruption detected in component store. Preparing DISM /RestoreHealth..." }
                    Send-Ui @{ Type="PipeStep"; Step=1; State="Running"; Badge="Issues Found"; Sub="ScanHealth complete (100%) - issues found, starting RestoreHealth..." }
                    Send-Ui @{ Type="PipeProgress"; Step=1; Percent=100.0; Indeterminate=$false }
                    Wait-CancellableMs 1500
                    Send-Ui @{ Type="PipeStepHeader"; Step=1; HeroTitle="Restoring Component Store..."; HeroSub="Running DISM /RestoreHealth to repair WinSxS (this may take several minutes)." }
                    Send-Ui @{ Type="PipeStep"; Step=1; State="Running"; Badge="Repairing"; Sub="Phase 1b: ScanHealth complete -> Running DISM /RestoreHealth..." }
                    $resRestore = Invoke-StreamedCommand -Step 1 -FilePath $Sync.DismPath -Arguments "/English /Online /Cleanup-Image /RestoreHealth" -IsUnicode $false -DisplayCmd "dism.exe /English /Online /Cleanup-Image /RestoreHealth"
                    if ($resRestore.Cancelled) { throw (New-Object System.OperationCanceledException) }
                    Send-Ui @{ Type="PipeProgress"; Step=1; Percent=100.0; Indeterminate=$false }
                    if ($resRestore.ExitCode -ne 0) {
                        $hasWarnings = $true; Send-Ui @{ Type="PipeLog"; Text="[!] Warning: DISM RestoreHealth encountered an error (Code: $($resRestore.ExitCode))." }
                        Send-Ui @{ Type="PipeStep"; Step=1; State="Warning"; Badge="Code $($resRestore.ExitCode)"; Sub="RestoreHealth returned exit code $($resRestore.ExitCode) - see log" }
                    } else {
                        $needsRestart = $true; Send-Ui @{ Type="PipeLog"; Text="[+] Component Store repair completed successfully." }
                        Send-Ui @{ Type="PipeStep"; Step=1; State="Success"; Badge="Repaired"; Sub="Component Store repaired successfully (Exit Code 0)" }
                    }
                }

                # STEP 2
                Send-Ui @{ Type="PipeStepHeader"; Step=2; HeroTitle="Running System File Checker..."; HeroSub="Verifying and repairing protected Windows system files via sfc /scannow." }
                Send-Ui @{ Type="PipeStep"; Step=2; State="Running"; Badge="Verifying"; Sub="Running sfc.exe /scannow..." }
                Send-Ui @{ Type="PipeLog"; Text="============================================================" }; Send-Ui @{ Type="PipeLog"; Text="[2/3] Step 2: Running System File Checker (SFC)" }
                $resSfc = Invoke-StreamedCommand -Step 2 -FilePath $Sync.SfcPath -Arguments "/scannow" -IsUnicode $true -DisplayCmd "sfc.exe /scannow"
                if ($resSfc.Cancelled) { throw (New-Object System.OperationCanceledException) }
                Send-Ui @{ Type="PipeProgress"; Step=2; Percent=100.0; Indeterminate=$false }
                if ($resSfc.ExitCode -ne 0) {
                    $hasWarnings = $true; $sfcSummary = "SFC exited with code $($resSfc.ExitCode)"; Send-Ui @{ Type="PipeLog"; Text="[!] Warning: SFC encountered an issue (Code: $($resSfc.ExitCode))." }
                    Send-Ui @{ Type="PipeStep"; Step=2; State="Warning"; Badge="Code $($resSfc.ExitCode)"; Sub="SFC finished with exit code $($resSfc.ExitCode) - check CBS.log" }
                } else {
                    if ($resSfc.OutputText -match "successfully repaired them") { $needsRestart=$true; $sfcSummary="Corrupt files found and repaired"; Send-Ui @{ Type="PipeLog"; Text="[+] SFC found corrupt files and successfully repaired them." }; Send-Ui @{ Type="PipeStep"; Step=2; State="Success"; Badge="Repaired"; Sub="Corrupt system files found and successfully repaired" } }
                    elseif ($resSfc.OutputText -match "unable to fix some") { $hasWarnings=$true; $needsRestart=$true; $sfcSummary="Some corrupt files could not be repaired"; Send-Ui @{ Type="PipeLog"; Text="[!] SFC found corrupt files but was unable to fix some. Review CBS.log." }; Send-Ui @{ Type="PipeStep"; Step=2; State="Warning"; Badge="Partial"; Sub="Unable to fix some files - check CBS.log" } }
                    elseif ($resSfc.OutputText -match "did not find any integrity violations") { $sfcSummary="No integrity violations found"; Send-Ui @{ Type="PipeLog"; Text="[+] Windows Resource Protection did not find any integrity violations." }; Send-Ui @{ Type="PipeStep"; Step=2; State="Success"; Badge="Clean"; Sub="No integrity violations detected" } }
                    else { Send-Ui @{ Type="PipeLog"; Text="[+] System File Checker completed successfully." }; Send-Ui @{ Type="PipeStep"; Step=2; State="Success"; Badge="Done"; Sub="System File Checker completed (Exit Code 0)" } }
                }

                # STEP 3
                Send-Ui @{ Type="PipeStepHeader"; Step=3; HeroTitle="Analyzing Component Store..."; HeroSub="Checking WinSxS for reclaimable packages via DISM /AnalyzeComponentStore." }
                Send-Ui @{ Type="PipeStep"; Step=3; State="Running"; Badge="Analyzing"; Sub="Phase 3a: Running DISM /AnalyzeComponentStore..." }
                Send-Ui @{ Type="PipeLog"; Text="============================================================" }; Send-Ui @{ Type="PipeLog"; Text="[3/3] Step 3a: Analyzing Component Store for Cleanup (DISM /AnalyzeComponentStore)" }
                $resAnalyze = Invoke-StreamedCommand -Step 3 -FilePath $Sync.DismPath -Arguments "/English /Online /Cleanup-Image /AnalyzeComponentStore" -IsUnicode $false -DisplayCmd "dism.exe /English /Online /Cleanup-Image /AnalyzeComponentStore"
                if ($resAnalyze.Cancelled) { throw (New-Object System.OperationCanceledException) }
                Send-Ui @{ Type="PipeProgress"; Step=3; Percent=100.0; Indeterminate=$false }
                $reclaimableInfo = ""; if ($resAnalyze.OutputText -match "Number of Reclaimable Packages\s*:\s*(\d+)") { $reclaimableInfo = " ($($Matches[1]) reclaimable packages)" }

                if ($resAnalyze.OutputText -match "Cleanup Recommended\s*:\s*Yes") {
                    Send-Ui @{ Type="PipeLog"; Text="[+] Analysis complete (100%)$reclaimableInfo. Cleanup is recommended." }
                    Send-Ui @{ Type="PipeLog"; Text="[!] Transitioning to Step 3b: Beginning DISM /StartComponentCleanup..." }
                    Send-Ui @{ Type="PipeStepHeader"; Step=3; HeroTitle="Analysis Complete - Starting Cleanup..."; HeroSub="Cleanup recommended$reclaimableInfo. Preparing DISM /StartComponentCleanup..." }
                    Send-Ui @{ Type="PipeStep"; Step=3; State="Running"; Badge="Cleanup Needed"; Sub="Analysis complete (100%)$reclaimableInfo - starting cleanup..." }
                    Send-Ui @{ Type="PipeProgress"; Step=3; Percent=100.0; Indeterminate=$false }
                    Wait-CancellableMs 1500
                    Send-Ui @{ Type="PipeStepHeader"; Step=3; HeroTitle="Cleaning Up Component Store..."; HeroSub="Running DISM /StartComponentCleanup$reclaimableInfo." }
                    Send-Ui @{ Type="PipeStep"; Step=3; State="Running"; Badge="Cleaning"; Sub="Phase 3b: Analysis complete -> Running /StartComponentCleanup$reclaimableInfo..." }
                    $resClean = Invoke-StreamedCommand -Step 3 -FilePath $Sync.DismPath -Arguments "/English /Online /Cleanup-Image /StartComponentCleanup" -IsUnicode $false -DisplayCmd "dism.exe /English /Online /Cleanup-Image /StartComponentCleanup"
                    if ($resClean.Cancelled) { throw (New-Object System.OperationCanceledException) }
                    Send-Ui @{ Type="PipeProgress"; Step=3; Percent=100.0; Indeterminate=$false }
                    if ($resClean.ExitCode -ne 0) {
                        $hasWarnings = $true; Send-Ui @{ Type="PipeLog"; Text="[!] Warning: Component cleanup encountered an error (Code: $($resClean.ExitCode))." }
                        Send-Ui @{ Type="PipeStep"; Step=3; State="Warning"; Badge="Code $($resClean.ExitCode)"; Sub="Cleanup returned exit code $($resClean.ExitCode) - see log" }
                    } else {
                        Send-Ui @{ Type="PipeLog"; Text="[+] Component Store cleanup completed successfully." }
                        Send-Ui @{ Type="PipeStep"; Step=3; State="Success"; Badge="Cleaned"; Sub="Superseded components cleaned up successfully" }
                    }
                } else {
                    Send-Ui @{ Type="PipeLog"; Text="[+] Analysis complete (100%)$reclaimableInfo. Cleanup is not required - skipping cleanup." }
                    Send-Ui @{ Type="PipeStep"; Step=3; State="Success"; Badge="Skipped"; Sub="Analysis complete: Cleanup not required$reclaimableInfo" }
                }
                Send-Ui @{ Type="PipeLog"; Text="============================================================" }; Send-Ui @{ Type="PipeLog"; Text="MAINTENANCE COMPLETE - SFC: $sfcSummary" }
                Send-Ui @{ Type="PipeCompleted"; NeedsRestart=$needsRestart; HasWarnings=$hasWarnings; SfcSummary=$sfcSummary }
            }
            catch [System.OperationCanceledException] { Send-Ui @{ Type="PipeLog"; Text="[!] Maintenance cancelled by user." }; Send-Ui @{ Type="PipeCancelled" } }
            catch { Send-Ui @{ Type="PipeLog"; Text="[ERROR] $($_.Exception.Message)" }; Send-Ui @{ Type="PipeFailed"; ErrorMessage=$_.Exception.Message } }
        }

        $CommandWorkerScript = {
            param($Sync, [hashtable]$Spec)
            function Send-CmdUi([hashtable]$Payload) { $Sync.UiQueue.Enqueue($Payload) }
            try {
                $cmdId = [int]$Spec.CmdId
                Send-CmdUi @{ Type="CmdLog"; Text="============================================================" }
                Send-CmdUi @{ Type="CmdLog"; Text=">> [$($Spec.Category)] $($Spec.DisplayCmd)" }
                if ($Spec.Mode -eq "PowerShell") {
                    $psText = [string]$Spec.ScriptText
                    if ($cmdId -eq 50 -and -not (Get-Command Get-EventLog -ErrorAction SilentlyContinue)) {
                        Send-CmdUi @{ Type="CmdLog"; Text="[Info] PowerShell 7.x detected (Get-EventLog is PS 5.1 only). Running Get-WinEvent equivalent..." }
                        $psText = "Get-WinEvent -LogName System -MaxEvents 20 | Select-Object TimeCreated, LevelDisplayName, ProviderName, Id, Message | Format-Table -AutoSize"
                    }
                    $sb = [scriptblock]::Create($psText)
                    $outLines = @((& $sb 2>&1 | Out-String -Width 140) -split "\r?\n")
                    if ($Sync.Runner.IsCancelRequested) {
                        Send-CmdUi @{ Type="CmdLog"; Text="[!] Command cancelled by user." }
                        Send-CmdUi @{ Type="CmdCompleted"; CmdId=$cmdId; ExitCode=-1; Cancelled=$true }; return
                    }
                    $nonEmpty = 0; foreach ($ln in $outLines) { if (-not [string]::IsNullOrWhiteSpace($ln)) { Send-CmdUi @{ Type="CmdLog"; Text=$ln.TrimEnd() }; $nonEmpty++ } }
                    if ($nonEmpty -eq 0) { Send-CmdUi @{ Type="CmdLog"; Text="[+] PowerShell command completed with no output (Exit OK)." } }
                    Send-CmdUi @{ Type="CmdCompleted"; CmdId=$cmdId; ExitCode=0; Cancelled=$false }; return
                }
                $procQueue = New-Object "System.Collections.Concurrent.ConcurrentQueue[FluentFixStudio.ProcessOutputItem]"
                $proc = $Sync.Runner.StartProcess($Spec.FilePath, $Spec.Arguments, [bool]$Spec.IsUnicode, $procQueue, $Spec.StdinLine)
                if ($null -eq $proc) { Send-CmdUi @{ Type="CmdCompleted"; CmdId=$cmdId; ExitCode=-1; Cancelled=$true }; return }
                $drain = {
                    $item = $null
                    while ($procQueue.TryDequeue([ref]$item)) {
                        $line = $item.Line; if ([string]::IsNullOrWhiteSpace($line)) { continue }; $trimmed = $line.TrimEnd()
                        if ($trimmed -match "^\[[=\s\d.,%]+?\]$") { continue }
                        if ($item.IsError) { Send-CmdUi @{ Type="CmdLog"; Text="[stderr] $trimmed" } } else { Send-CmdUi @{ Type="CmdLog"; Text=$trimmed } }
                    }
                }
                while (-not $proc.HasExited) { & $drain; Start-Sleep -Milliseconds 60 }
                $proc.WaitForExit(); Start-Sleep -Milliseconds 80; & $drain
                $exitCode = $proc.ExitCode; $Sync.Runner.ClearCurrentProcess()
                if ($Sync.Runner.IsCancelRequested) { Send-CmdUi @{ Type="CmdLog"; Text="[!] Command cancelled by user." }; Send-CmdUi @{ Type="CmdCompleted"; CmdId=$cmdId; ExitCode=$exitCode; Cancelled=$true } }
                else {
                    if ($cmdId -eq 43) {
                        Send-CmdUi @{ Type="CmdLog"; Text="[Info] Verifying WinRE status (reagentc /info)..." }
                        $reInfo = (& (Join-Path $Sync.SystemDir "reagentc.exe") /info 2>&1) -join "`n"
                        foreach ($rl in ($reInfo -split "\r?\n")) { if (-not [string]::IsNullOrWhiteSpace($rl)) { Send-CmdUi @{ Type="CmdLog"; Text=$rl.TrimEnd() } } }
                    }
                    Send-CmdUi @{ Type="CmdLog"; Text="[+] Process finished with Exit Code $exitCode." }
                    Send-CmdUi @{ Type="CmdCompleted"; CmdId=$cmdId; ExitCode=$exitCode; Cancelled=$false }
                }
            } catch { Send-CmdUi @{ Type="CmdLog"; Text="[ERROR] $($_.Exception.Message)" }; Send-CmdUi @{ Type="CmdFailed"; CmdId=$Spec.CmdId; Message=$_.Exception.Message } }
        }
        #endregion

        #region Worker Lifecycle & Job Starters
        function Cleanup-Worker { if ($null -ne $Sync.WorkerPs) { try { if ($null -ne $Sync.WorkerHandle) { $null = $Sync.WorkerPs.EndInvoke($Sync.WorkerHandle) } } catch { }; try { $Sync.WorkerPs.Dispose() } catch { }; $Sync.WorkerPs=$null; $Sync.WorkerHandle=$null } }
        function Cleanup-TelemetryWorker { if ($null -ne $Sync.TelPs) { try { if ($null -ne $Sync.TelHandle) { $null = $Sync.TelPs.EndInvoke($Sync.TelHandle) } } catch { }; try { $Sync.TelPs.Dispose() } catch { }; $Sync.TelPs=$null; $Sync.TelHandle=$null } }

        function Start-TelemetryRefresh {
            if ($null -ne $Sync.TelPs) { return }
            $Controls["HeaderSubtitle"].Text = "Refreshing live system snapshot..."
            $ps = [powershell]::Create(); $null = $ps.AddScript($TelemetryWorkerScript).AddArgument($Sync)
            $Sync.TelPs = $ps; $Sync.TelHandle = $ps.BeginInvoke()
        }

        function Start-PipelineMaintenance {
            if ($script:ActiveJobMode -ne "Idle") { return }
            $script:ActiveJobMode = "Pipeline"; $Sync.Runner.ResetCancel(); $script:PipelineLogLines.Clear()
            $Controls["PipelineLogTextBox"].Clear(); $Controls["PipelineLogCountText"].Text = "0 lines"
            $Controls["FooterNoticeBadge"].Visibility = "Collapsed"; $Controls["RestartPcButton"].Visibility = "Collapsed"
            Set-BusyButtons $true; $Controls["PipelineStartButton"].Visibility = "Collapsed"; $Controls["PipelineCancelButton"].Visibility = "Visible"; $Controls["PipelineCancelButton"].IsEnabled = $true
            Set-GlobalStatus "Running DISM & SFC Pipeline" "Info"
            Set-StepCardState -Step 1 -State "Pending" -BadgeText "Pending" -SubText "Runs /ScanHealth - triggers /RestoreHealth only if corruption is detected"
            Set-StepCardState -Step 2 -State "Pending" -BadgeText "Pending" -SubText "Runs sfc /scannow - verifies and repairs protected Windows system files"
            Set-StepCardState -Step 3 -State "Pending" -BadgeText "Pending" -SubText "Runs /AnalyzeComponentStore - triggers /StartComponentCleanup if recommended"
            Set-HeroState -State "Running" -Title "Starting Automated Maintenance..." -Subtitle "Initializing DISM & SFC diagnostics..."
            Set-LiveProgress -Step 0 -Percent 0 -IsIndeterminate $true; $Controls["OverallStepLabel"].Text = "Step 1 of 3"
            $script:Stopwatch.Reset(); $script:Stopwatch.Start()
            $ps = [powershell]::Create(); $null = $ps.AddScript($PipelineWorkerScript).AddArgument($Sync)
            $Sync.WorkerPs = $ps; $Sync.WorkerHandle = $ps.BeginInvoke()
        }

        function Start-CommandExecution([hashtable]$spec) {
            if ($script:ActiveJobMode -ne "Idle") { return }
            $script:ActiveJobMode = "Command"; $script:ActiveCmdId = [int]$spec.CmdId; $Sync.Runner.ResetCancel()
            Set-BusyButtons $true; Set-CatalogCardStatus $script:ActiveCmdId "Running..." "Info"; Set-GlobalStatus "Running: $($spec.ShortTitle)" "Info"
            $ps = [powershell]::Create(); $null = $ps.AddScript($CommandWorkerScript).AddArgument($Sync).AddArgument($spec)
            $Sync.WorkerPs = $ps; $Sync.WorkerHandle = $ps.BeginInvoke()
        }
        #endregion

        #region Modal Dialog & Command Spec Builder
        $script:ModalState = $null

        function Close-Modal { $script:ModalState = $null; $Controls["ModalOverlay"].Visibility = "Collapsed"; $Controls["ModalParamsPanel"].Children.Clear() }

        function Read-ModalParamValues {
            $vals = @{}; if ($null -eq $script:ModalState) { return $vals }
            foreach ($pk in $script:ModalState.ParamControls.Keys) {
                $c = $script:ModalState.ParamControls[$pk]
                if ($c -is [System.Windows.Controls.ComboBox]) {
                    if (-not [string]::IsNullOrEmpty($c.SelectedValuePath)) { $vals[$pk] = if ($null -ne $c.SelectedValue) { [string]$c.SelectedValue } else { "" } }
                    else { $vals[$pk] = if ($null -ne $c.SelectedItem) { [string]$c.SelectedItem } else { "" } }
                } elseif ($c -is [System.Windows.Controls.PasswordBox]) { $vals[$pk] = $c.Password }
                else { $vals[$pk] = $c.Text }
            }
            return $vals
        }

        function Update-ModalPreview {
            if ($null -eq $script:ModalState -or $script:ModalState.IsWinRE -or $script:ModalState.IsGui) { return }
            $vals = Read-ModalParamValues
            $spec = Build-CommandSpec $script:ModalState.Cmd $vals
            $Controls["ModalCommandPreview"].Text = $spec.DisplayCmd
        }

        function Update-ModalNavButtons {
            if ($null -eq $script:ModalState) {
                $Controls["ModalPrevBtn"].IsEnabled = $false; $Controls["ModalNextBtn"].IsEnabled = $false; return
            }
            $ids = @(Get-VisibleCatalogCommandIds)
            $idx = [Array]::IndexOf($ids, [int]$script:ModalState.Cmd.Id)
            $Controls["ModalPrevBtn"].IsEnabled = ($idx -gt 0)
            $Controls["ModalNextBtn"].IsEnabled = ($idx -ge 0 -and $idx -lt ($ids.Count - 1))
        }

        function Step-ModalCommand([int]$delta) {
            if ($null -eq $script:ModalState) { return }
            $ids = @(Get-VisibleCatalogCommandIds)
            $idx = [Array]::IndexOf($ids, [int]$script:ModalState.Cmd.Id)
            if ($idx -lt 0) { return }
            $nextIdx = $idx + $delta
            if ($nextIdx -lt 0 -or $nextIdx -ge $ids.Count) { return }
            Invoke-CatalogCardAction $ids[$nextIdx] $true
        }

        $Controls["ModalPrevBtn"].Add_Click({ Step-ModalCommand -1 })
        $Controls["ModalNextBtn"].Add_Click({ Step-ModalCommand 1 })
        $Controls["ModalCancelBtn"].Add_Click({ Close-Modal })
        $Controls["ModalSecondaryActionBtn"].Add_Click({
            if ($null -eq $script:ModalState) { return }
            $t = if ($script:ModalState.IsWinRE -or $script:ModalState.IsGui) { $script:ModalState.Cmd.Command } else { $Controls["ModalCommandPreview"].Text }
            try { [System.Windows.Clipboard]::SetText($t) } catch { }
            if ($script:ModalState.IsWinRE) { Show-Toast "Copied '$t' for WinRE"; Close-Modal }
            else { Show-Toast "Copied: $t" }
        })
        $Controls["ModalConfirmBtn"].Add_Click({
            if ($null -eq $script:ModalState) { return }
            $ms = $script:ModalState
            if ($ms.IsGui) {
                $co = $ms.Cmd; Close-Modal; Launch-GuiTool $co; return
            }
            if ($ms.IsWinRE) {
                $co = $ms.Cmd; Close-Modal
                Start-CommandExecution @{ CmdId=$co.Id; Category=$co.Category; ShortTitle="reagentc /info"; Mode="Process"; FilePath=(Join-Path $Sync.SystemDir "reagentc.exe"); Arguments="/info"; IsUnicode=$false; StdinLine=$null; ScriptText=""; DisplayCmd="reagentc /info (WinRE status check)" }
                return
            }
            $vals = Read-ModalParamValues
            foreach ($p in $ms.Cmd.Params) {
                $v = if ($vals.ContainsKey($p.Key)) { [string]$vals[$p.Key] } else { "" }
                if ($p.Required -and [string]::IsNullOrWhiteSpace($v)) {
                    [System.Windows.MessageBox]::Show("Please provide or select a valid value for '$($p.Label)'.", "Input Required", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Information) | Out-Null
                    return
                }
            }
            $finalSpec = Build-CommandSpec $ms.Cmd $vals
            if ([int]$ms.Cmd.Id -eq 23) {
                Set-CatalogCardCommand 23 $finalSpec.DisplayCmd
                if ($vals.ContainsKey("Drive") -and -not [string]::IsNullOrWhiteSpace($vals["Drive"])) {
                    $ms.Cmd.Params[0].Default = $vals["Drive"]
                }
            }
            Close-Modal; Start-CommandExecution $finalSpec
        })

        function Build-CommandSpec([object]$cmd, [hashtable]$pVals) {
            $id = [int]$cmd.Id; $sys = $Sync.SystemDir
            $spec = @{ CmdId=$id; Category=$cmd.Category; ShortTitle=$cmd.Title; Mode="Process"; FilePath=""; Arguments=""; IsUnicode=$false; StdinLine=$null; ScriptText=""; DisplayCmd=$cmd.Command }
            switch ($id) {
                1  { $spec.FilePath=$Sync.SfcPath;  $spec.Arguments="/scannow"; $spec.IsUnicode=$true; $spec.DisplayCmd="sfc.exe /scannow" }
                2  { $spec.FilePath=$Sync.DismPath; $spec.Arguments="/English /Online /Cleanup-Image /RestoreHealth"; $spec.DisplayCmd="dism.exe /English /Online /Cleanup-Image /RestoreHealth" }
                3  { $drv=$pVals["Drive"].Trim(); if($drv -match "^[A-Za-z]$"){$drv+=":"}; if([string]::IsNullOrWhiteSpace($drv)){$drv=$env:SystemDrive}; $spec.FilePath=Join-Path $sys "chkdsk.exe"; if($pVals["Mode"] -like "Read-only*"){$spec.Arguments="$drv"; $spec.DisplayCmd="chkdsk.exe $drv"}else{$spec.Arguments="$drv /f /r"; $spec.StdinLine="Y"; $spec.DisplayCmd="chkdsk.exe $drv /f /r (auto-answer Y to schedule on reboot)"} }
                4  { $spec.FilePath=Join-Path $sys "systeminfo.exe"; $spec.DisplayCmd="systeminfo.exe" }
                5  { $spec.FilePath=Join-Path $sys "shutdown.exe"; $spec.Arguments="/r /f /t 0"; $spec.DisplayCmd="shutdown.exe /r /f /t 0" }
                6  { $spec.FilePath=Join-Path $sys "ipconfig.exe"; $spec.Arguments="/all"; $spec.DisplayCmd="ipconfig.exe /all" }
                7  { $spec.FilePath=Join-Path $sys "ipconfig.exe"; $spec.Arguments="/release"; $spec.DisplayCmd="ipconfig.exe /release" }
                8  { $spec.FilePath=Join-Path $sys "ipconfig.exe"; $spec.Arguments="/renew"; $spec.DisplayCmd="ipconfig.exe /renew" }
                9  { $spec.FilePath=Join-Path $sys "ipconfig.exe"; $spec.Arguments="/flushdns"; $spec.DisplayCmd="ipconfig.exe /flushdns" }
                10 { $spec.FilePath=Join-Path $sys "netsh.exe"; $spec.Arguments="winsock reset"; $spec.DisplayCmd="netsh winsock reset" }
                11 { $spec.FilePath=Join-Path $sys "netsh.exe"; $spec.Arguments="int ip reset"; $spec.DisplayCmd="netsh int ip reset" }
                12 { $t=$pVals["Target"].Trim(); $spec.FilePath=Join-Path $sys "ping.exe"; $spec.Arguments="$t"; $spec.DisplayCmd="ping $t" }
                13 { $t=$pVals["Target"].Trim(); $spec.FilePath=Join-Path $sys "tracert.exe"; $spec.Arguments="$t"; $spec.DisplayCmd="tracert $t" }
                14 { $t=$pVals["Target"].Trim(); $srv=if($pVals.ContainsKey("DnsServer") -and $null -ne $pVals["DnsServer"]){$pVals["DnsServer"].Trim()}else{""}; $spec.FilePath=Join-Path $sys "nslookup.exe"; if([string]::IsNullOrWhiteSpace($srv)){$spec.Arguments="$t"; $spec.DisplayCmd="nslookup $t"}else{$spec.Arguments="$t $srv"; $spec.DisplayCmd="nslookup $t $srv"} }
                15 { $spec.FilePath=Join-Path $sys "netsh.exe"; $spec.Arguments="wlan show profile"; $spec.DisplayCmd="netsh wlan show profile" }
                16 { $p=$pVals["Profile"].Trim(); $spec.FilePath=Join-Path $sys "netsh.exe"; if([string]::IsNullOrWhiteSpace($p)){$spec.Arguments="wlan show profiles"; $spec.DisplayCmd="(No saved Wi-Fi profile selected)"}else{$spec.Arguments="wlan delete profile name=`"$p`""; $spec.DisplayCmd="netsh wlan delete profile name=`"$p`""} }
                17 { $spec.FilePath=Join-Path $sys "netsh.exe"; $spec.Arguments="interface show interface"; $spec.DisplayCmd="netsh interface show interface" }
                19 { $spec.FilePath=Join-Path $sys "netsh.exe"; $spec.Arguments="advfirewall show allprofiles"; $spec.DisplayCmd="netsh advfirewall show allprofiles" }
                20 { $st=$pVals["State"].Trim(); $spec.FilePath=Join-Path $sys "netsh.exe"; $spec.Arguments="advfirewall set allprofiles state $st"; $spec.DisplayCmd="netsh advfirewall set allprofiles state $st" }
                23 {
                    $drv = if ($pVals.ContainsKey("Drive")) { [string]$pVals["Drive"] } else { $env:SystemDrive }
                    $opt = Get-OptimizeDriveInfo $drv
                    $spec.FilePath   = $opt.FilePath
                    $spec.Arguments  = $opt.Arguments
                    $spec.DisplayCmd = $opt.DisplayCmd
                }
                24 { $sq=Format-QuotedPathForCli $pVals["Source"]; $dq=Format-QuotedPathForCli $pVals["Destination"]; $spec.FilePath=Join-Path $sys "robocopy.exe"; $spec.Arguments="$sq $dq /E"; $spec.DisplayCmd="robocopy $sq $dq /E" }
                25 { $sq=Format-QuotedPathForCli $pVals["Source"]; $dq=Format-QuotedPathForCli $pVals["Destination"]; $spec.FilePath=Join-Path $sys "xcopy.exe"; $spec.Arguments="$sq $dq /E /H /C /I"; $spec.DisplayCmd="xcopy $sq $dq /E /H /C /I" }
                26 { $spec.FilePath=$Sync.CmdPath; $spec.Arguments="/c del /f /s /q `"$WinTempGlob`""; $spec.DisplayCmd="del /f /s /q $WinTempGlob" }
                27 { $dir=Format-CleanFolderPath $pVals["TargetDir"]; $spec.FilePath=$Sync.CmdPath; $spec.Arguments="/c cd /d `"$dir`" && attrib -h -r -s /s /d *.*"; $spec.DisplayCmd="attrib -h -r -s /s /d *.* (inside `"$dir`")" }
                28 { $spec.FilePath=Join-Path $sys "net.exe"; $spec.Arguments="user"; $spec.DisplayCmd="net user" }
                29 { $u=$pVals["Username"].Trim(); $pw=if($null -ne $pVals["Password"]){$pVals["Password"].Replace('"','\"')}else{""}; $spec.FilePath=Join-Path $sys "net.exe"; $spec.Arguments="user `"$u`" `"$pw`" /add"; $spec.DisplayCmd="net user `"$u`" ******** /add" }
                30 { $u=$pVals["Username"].Trim(); $spec.FilePath=Join-Path $sys "net.exe"; $spec.Arguments="localgroup administrators `"$u`" /add"; $spec.DisplayCmd="net localgroup administrators `"$u`" /add" }
                31 { $a=$pVals["Active"].Trim(); $spec.FilePath=Join-Path $sys "net.exe"; $spec.Arguments="user administrator /active:$a"; $spec.DisplayCmd="net user administrator /active:$a" }
                37 { $spec.FilePath=Join-Path $sys "bcdedit.exe"; $spec.Arguments="/enum all"; $spec.DisplayCmd="bcdedit /enum all" }
                { $_ -in 38,39,40,41 } { $arg=switch($id){38{"/fixmbr"}39{"/fixboot"}40{"/scanos"}41{"/rebuildbcd"}}; $spec.FilePath=Join-Path $sys "bootrec.exe"; $spec.Arguments=$arg; $spec.DisplayCmd="bootrec $arg" }
                42 { $wq=Format-QuotedPathForCli $pVals["WinPath"]; $spec.FilePath=Join-Path $sys "bcdboot.exe"; $spec.Arguments="$wq"; $spec.DisplayCmd="bcdboot $wq" }
                43 { $spec.FilePath=Join-Path $sys "reagentc.exe"; $spec.Arguments="/enable"; $spec.DisplayCmd="reagentc /enable" }
                44 { $spec.FilePath=Join-Path $sys "bcdedit.exe"; if($pVals["Action"] -like "Disable*"){$spec.Arguments="/deletevalue {default} safeboot"; $spec.DisplayCmd="bcdedit /deletevalue {default} safeboot"}else{$spec.Arguments="/set {default} safeboot minimal"; $spec.DisplayCmd="bcdedit /set {default} safeboot minimal"} }
                45 { $spec.FilePath=Join-Path $sys "wuauclt.exe"; $spec.Arguments="/detectnow"; $spec.DisplayCmd="wuauclt /detectnow" }
                46 { $spec.FilePath=Join-Path $sys "usoclient.exe"; $spec.Arguments="startscan"; $spec.DisplayCmd="usoclient startscan" }
                47 { $spec.FilePath=Join-Path $sys "usoclient.exe"; $spec.Arguments="startinstall"; $spec.DisplayCmd="usoclient startinstall" }
                50 { $spec.Mode="PowerShell"; $spec.ScriptText="Get-EventLog -LogName System -Newest 20 | Select-Object TimeGenerated, EntryType, Source, EventID, Message | Format-Table -AutoSize" }
                51 { $spec.Mode="PowerShell"; $spec.ScriptText="Get-Service | Where-Object { `$_.Status -eq 'Running' } | Select-Object Status, Name, DisplayName | Format-Table -AutoSize" }
                52 { $spec.Mode="PowerShell"; $spec.ScriptText="Restart-Service -Name Spooler -Force -PassThru | Format-Table Status, Name, DisplayName -AutoSize" }
                53 { $spec.Mode="PowerShell"; $spec.ScriptText="Get-Process | Sort-Object CPU -Descending | Select-Object -First 10 Name, Id, CPU, @{N='MemMB';E={[math]::Round(`$_.WorkingSet64/1MB,1)}} | Format-Table -AutoSize" }
                54 { $spec.Mode="PowerShell"; $spec.ScriptText="Get-Disk | Select-Object Number, FriendlyName, PartitionStyle, @{N='SizeGB';E={[math]::Round(`$_.Size/1GB,1)}}, OperationalStatus, HealthStatus | Format-Table -AutoSize" }
                55 { $spec.Mode="PowerShell"; $spec.ScriptText="Get-NetAdapter | Select-Object Name, InterfaceDescription, Status, MacAddress, LinkSpeed | Format-Table -AutoSize" }
                56 { $t=$pVals["Target"].Trim(); $spec.Mode="PowerShell"; $spec.ScriptText="Test-Connection -ComputerName '$($t.Replace("'","''"))' -Count 4 | Format-Table -AutoSize"; $spec.DisplayCmd="Test-Connection $t -Count 4" }
                57 { $spec.Mode="PowerShell"; $spec.ScriptText="Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object HotFixID, Description, InstalledBy, InstalledOn | Format-Table -AutoSize" }
                58 { $spec.Mode="PowerShell"; $spec.ScriptText="Get-ComputerInfo | Select-Object OsName, OsVersion, OsBuildNumber, CsManufacturer, CsModel, CsTotalPhysicalMemory, TimeZone | Format-List" }
            }
            return $spec
        }

        function Launch-GuiTool([object]$cmd) {
            try {
                switch ([int]$cmd.Id) {
                    18 { Start-Process -FilePath (Join-Path $Sync.SystemDir "mmc.exe") -ArgumentList (Join-Path $Sync.SystemDir "wf.msc") }
                    21 { Start-Process -FilePath (Join-Path $Sync.SystemDir "cleanmgr.exe") }
                    22 { Start-Process -FilePath (Join-Path $Sync.SystemDir "mmc.exe") -ArgumentList (Join-Path $Sync.SystemDir "diskmgmt.msc") }
                    32 { Start-Process -FilePath (Join-Path $Sync.SystemDir "control.exe") -ArgumentList "userpasswords2" }
                    33 { Start-Process -FilePath (Join-Path $Sync.SystemDir "msconfig.exe") }
                    34 { Start-Process -FilePath (Join-Path $Sync.SystemDir "mmc.exe") -ArgumentList (Join-Path $Sync.SystemDir "services.msc") }
                    35 { Start-Process -FilePath (Join-Path $Sync.SystemDir "taskmgr.exe") }
                    36 { Start-Process -FilePath (Join-Path $Sync.SystemDir "mmc.exe") -ArgumentList (Join-Path $Sync.SystemDir "eventvwr.msc") }
                    48 { Start-Process -FilePath (Join-Path $Sync.SystemDir "rstrui.exe") }
                    49 { Start-Process -FilePath "explorer.exe" -ArgumentList "ms-settings:windowsdefender" }
                }
                Add-ConsoleLog "[GUI] Launched: $($cmd.Command) ($($cmd.Title))" $false; Set-CatalogCardStatus $cmd.Id "Launched" "Ok"; Show-Toast "Launched $($cmd.Command)"
            } catch { Add-ConsoleLog "[ERROR] Failed to launch $($cmd.Command): $($_.Exception.Message)" $false; Set-CatalogCardStatus $cmd.Id "Error" "Danger" }
        }

        function Invoke-CatalogCardAction([int]$cmdId, [bool]$forceModal = $false) {
            $cmd = $Script:CommandCatalog | Where-Object { $_.Id -eq $cmdId } | Select-Object -First 1
            if ($null -eq $cmd) { return }
            if ($cmd.ExecType -eq "GUI") {
                if (-not $forceModal) { Launch-GuiTool $cmd; return }
                $Controls["ModalTitle"].Text = $cmd.Title; $Controls["ModalSubtitle"].Text = "$($cmd.Category) | $($cmd.Description)"
                $Controls["ModalCautionBox"].Visibility = "Collapsed"
                $Controls["ModalIconBadge"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "AccentSubtleBgBrush")
                $Controls["ModalIconGlyph"].Text = [string][char]0xE8A7; $Controls["ModalIconGlyph"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "AccentBrush")
                $Controls["ModalParamsPanel"].Children.Clear(); $Controls["ModalCommandPreview"].Text = $cmd.Command
                $Controls["ModalSecondaryActionBtn"].Content = "Copy Command"; $Controls["ModalSecondaryActionBtn"].Visibility = "Visible"
                $Controls["ModalConfirmBtn"].Content = "Launch Tool"; $Controls["ModalConfirmBtn"].Style = $Window.Resources["FluentPrimaryButton"]
                $script:ModalState = @{ Cmd = $cmd; ParamControls = @{}; IsWinRE = $false; IsGui = $true }
                Update-ModalNavButtons
                $Controls["ModalOverlay"].Visibility = "Visible"; return
            }

            if ($cmd.ExecType -eq "WinRE") {
                if (-not (Test-Path -LiteralPath (Join-Path $Sync.SystemDir "bootrec.exe"))) {
                    $Controls["ModalTitle"].Text = $cmd.Title; $Controls["ModalSubtitle"].Text = "Windows Recovery Environment (WinRE) Offline Tool"
                    $Controls["ModalCautionBox"].Visibility = "Visible"
                    $Controls["ModalCautionText"].Text = "bootrec.exe is not present in a live Windows desktop session. It is only available when booted into Windows Recovery Environment (Troubleshoot -> Advanced Options -> Command Prompt). You can check WinRE readiness with 'reagentc /info' or copy the command for WinRE."
                    $Controls["ModalIconBadge"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "WarningBgBrush")
                    $Controls["ModalIconGlyph"].Text = [string][char]0xE7BA; $Controls["ModalIconGlyph"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "WarningBrush")
                    $Controls["ModalParamsPanel"].Children.Clear(); $Controls["ModalCommandPreview"].Text = $cmd.Command
                    $Controls["ModalSecondaryActionBtn"].Content = "Copy for WinRE"; $Controls["ModalSecondaryActionBtn"].Visibility = "Visible"
                    $Controls["ModalConfirmBtn"].Content = "Run reagentc /info"; $Controls["ModalConfirmBtn"].Style = $Window.Resources["FluentPrimaryButton"]
                    $script:ModalState = @{ Cmd = $cmd; ParamControls = @{}; IsWinRE = $true; IsGui = $false }
                    Update-ModalNavButtons
                    $Controls["ModalOverlay"].Visibility = "Visible"; return
                }
            }

            if (-not $forceModal -and @($cmd.Params).Count -eq 0 -and -not $cmd.Caution) { Start-CommandExecution (Build-CommandSpec $cmd @{}); return }

            $Controls["ModalTitle"].Text = $cmd.Title; $Controls["ModalSubtitle"].Text = "$($cmd.Category) | $($cmd.Description)"
            $Controls["ModalSecondaryActionBtn"].Content = "Copy Command"
            $Controls["ModalSecondaryActionBtn"].Visibility = "Visible"
            if ($cmd.Caution) {
                $Controls["ModalCautionBox"].Visibility = "Visible"; $Controls["ModalCautionText"].Text = $cmd.CautionNote
                $Controls["ModalIconBadge"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "WarningBgBrush")
                $Controls["ModalIconGlyph"].Text = [string][char]0xE7BA; $Controls["ModalIconGlyph"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "WarningBrush")
                $Controls["ModalConfirmBtn"].Style = $Window.Resources["FluentCautionButton"]; $Controls["ModalConfirmBtn"].Content = "Confirm & Execute"
            } else {
                $Controls["ModalCautionBox"].Visibility = "Collapsed"
                $Controls["ModalIconBadge"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "AccentSubtleBgBrush")
                $Controls["ModalIconGlyph"].Text = [string][char]0xE713; $Controls["ModalIconGlyph"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "AccentBrush")
                $Controls["ModalConfirmBtn"].Style = $Window.Resources["FluentPrimaryButton"]; $Controls["ModalConfirmBtn"].Content = "Execute Command"
            }

            $Controls["ModalParamsPanel"].Children.Clear(); $paramControls = @{}
            $Window.Cursor = [System.Windows.Input.Cursors]::Wait
            try {
                foreach ($p in $cmd.Params) {
                    $lbl = New-Object System.Windows.Controls.TextBlock; $lbl.Text = $p.Label; $lbl.FontSize = 12; $lbl.FontWeight = "SemiBold"; $lbl.Margin = New-Object System.Windows.Thickness(0,0,0,4); $lbl.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "TextSecondaryBrush")
                    $Controls["ModalParamsPanel"].Children.Add($lbl) | Out-Null

                    $choiceList = $null; $isObjList = $false
                    if ($p.DynamicSource -eq "Drives") { $choiceList = @(Get-SystemDriveChoices); $isObjList = $true }
                    elseif ($p.DynamicSource -eq "WifiProfiles") { $choiceList = @(Get-WifiProfileChoices); $isObjList = $true }
                    elseif ($p.DynamicSource -eq "LocalUsers") { $choiceList = @(Get-LocalUserChoices); $isObjList = $true }
                    elseif ($null -ne $p.Choices -and @($p.Choices).Count -gt 0) { $choiceList = @($p.Choices) }

                    if ($null -ne $choiceList) {
                        $cb = New-Object System.Windows.Controls.ComboBox; $cb.Margin = New-Object System.Windows.Thickness(0,0,0,10)
                        if ($isObjList) {
                            $cb.DisplayMemberPath = "Display"; $cb.SelectedValuePath = "Value"
                            foreach ($ch in $choiceList) { $null = $cb.Items.Add($ch) }
                            if (-not [string]::IsNullOrEmpty($p.Default)) { $cb.SelectedValue = $p.Default }
                            if ($null -eq $cb.SelectedItem -and $cb.Items.Count -gt 0) { $cb.SelectedIndex = 0 }
                        } else {
                            foreach ($ch in $choiceList) { $null = $cb.Items.Add($ch) }
                            $cb.SelectedItem = $p.Default
                            if ($null -eq $cb.SelectedItem -and $cb.Items.Count -gt 0) { $cb.SelectedIndex = 0 }
                        }
                        $cb.Add_SelectionChanged({ Update-ModalPreview })
                        $Controls["ModalParamsPanel"].Children.Add($cb) | Out-Null; $paramControls[$p.Key] = $cb
                    } elseif ($p.InputType -eq "Password") {
                        $pb = New-Object System.Windows.Controls.PasswordBox; $pb.Margin = New-Object System.Windows.Thickness(0,0,0,10); $pb.Padding = New-Object System.Windows.Thickness(8,6,8,6); $pb.FontSize = 12.5
                        $pb.SetResourceReference([System.Windows.Controls.PasswordBox]::BackgroundProperty, "LogBgBrush"); $pb.SetResourceReference([System.Windows.Controls.PasswordBox]::ForegroundProperty, "TextPrimaryBrush"); $pb.SetResourceReference([System.Windows.Controls.PasswordBox]::BorderBrushProperty, "ControlBorderBrush")
                        $pb.Add_PasswordChanged({ Update-ModalPreview }); $Controls["ModalParamsPanel"].Children.Add($pb) | Out-Null; $paramControls[$p.Key] = $pb
                    } elseif ($p.InputType -eq "Folder") {
                        $rg = New-Object System.Windows.Controls.Grid; $rg.Margin = New-Object System.Windows.Thickness(0,0,0,10)
                        $rc0 = New-Object System.Windows.Controls.ColumnDefinition; $rc0.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
                        $rc1 = New-Object System.Windows.Controls.ColumnDefinition; $rc1.Width = [System.Windows.GridLength]::Auto
                        $rg.ColumnDefinitions.Add($rc0); $rg.ColumnDefinitions.Add($rc1)
                        $tb = New-Object System.Windows.Controls.TextBox; $tb.Text = $p.Default; $tb.Padding = New-Object System.Windows.Thickness(8,6,8,6); $tb.FontSize = 12.5
                        $tb.SetResourceReference([System.Windows.Controls.TextBox]::BackgroundProperty, "LogBgBrush"); $tb.SetResourceReference([System.Windows.Controls.TextBox]::ForegroundProperty, "TextPrimaryBrush"); $tb.SetResourceReference([System.Windows.Controls.TextBox]::CaretBrushProperty, "TextPrimaryBrush"); $tb.SetResourceReference([System.Windows.Controls.TextBox]::BorderBrushProperty, "ControlBorderBrush")
                        $tb.Add_TextChanged({ Update-ModalPreview }); [System.Windows.Controls.Grid]::SetColumn($tb, 0)
                        $bb = New-Object System.Windows.Controls.Button; $bb.Style = $Window.Resources["FluentSecondaryButton"]; $bb.Content = "Browse..."; $bb.Margin = New-Object System.Windows.Thickness(8,0,0,0); $bb.Padding = New-Object System.Windows.Thickness(12,6,12,6)
                        $bb.Tag = @{ Box = $tb; Title = $p.Label }
                        $bb.Add_Click({ param($s, $e); $picked = Invoke-NativeFolderPicker "Select $($s.Tag.Title)"; if (-not [string]::IsNullOrWhiteSpace($picked)) { $s.Tag.Box.Text = $picked } })
                        [System.Windows.Controls.Grid]::SetColumn($bb, 1)
                        $rg.Children.Add($tb) | Out-Null; $rg.Children.Add($bb) | Out-Null
                        $Controls["ModalParamsPanel"].Children.Add($rg) | Out-Null; $paramControls[$p.Key] = $tb
                    } else {
                        $tb = New-Object System.Windows.Controls.TextBox; $tb.Text = $p.Default; $tb.Margin = New-Object System.Windows.Thickness(0,0,0,10); $tb.Padding = New-Object System.Windows.Thickness(8,6,8,6); $tb.FontSize = 12.5
                        if (-not [string]::IsNullOrEmpty($p.Hint)) { $tb.ToolTip = $p.Hint }
                        $tb.SetResourceReference([System.Windows.Controls.TextBox]::BackgroundProperty, "LogBgBrush"); $tb.SetResourceReference([System.Windows.Controls.TextBox]::ForegroundProperty, "TextPrimaryBrush"); $tb.SetResourceReference([System.Windows.Controls.TextBox]::CaretBrushProperty, "TextPrimaryBrush"); $tb.SetResourceReference([System.Windows.Controls.TextBox]::BorderBrushProperty, "ControlBorderBrush")
                        $tb.Add_TextChanged({ Update-ModalPreview }); $Controls["ModalParamsPanel"].Children.Add($tb) | Out-Null; $paramControls[$p.Key] = $tb
                    }
                }
            } finally { $Window.Cursor = $null }

            $script:ModalState = @{ Cmd = $cmd; ParamControls = $paramControls; IsWinRE = $false; IsGui = $false }
            Update-ModalPreview
            Update-ModalNavButtons
            $Controls["ModalOverlay"].Visibility = "Visible"
        }
        #endregion

        #region UI Dispatcher Timer
        $UiTimer = New-Object System.Windows.Threading.DispatcherTimer
        $UiTimer.Interval = [TimeSpan]::FromMilliseconds(50)
        $UiTimer.Add_Tick({
            if ($script:ActiveJobMode -eq "Pipeline") { $el = $script:Stopwatch.Elapsed; $Controls["ElapsedText"].Text = "{0:00}:{1:00}" -f [int]$el.TotalMinutes, $el.Seconds }
            if ($script:CopiedResetAt -ne [DateTime]::MinValue -and [DateTime]::UtcNow -ge $script:CopiedResetAt) { $script:CopiedResetAt = [DateTime]::MinValue; $Controls["PipelineCopyLogLabel"].Text = "Copy" }

            $msg = $null; $processed = 0
            while ($processed -lt 60 -and $Sync.UiQueue.TryDequeue([ref]$msg)) {
                $processed++
                switch ($msg.Type) {
                    "Telemetry" {
                        Cleanup-TelemetryWorker
                        $ver = if ([string]::IsNullOrEmpty($msg.DispVer)) { "" } else { " $($msg.DispVer)" }
                        $Controls["SidebarOsDetailText"].Text = "$($msg.OsClean)$ver ($($msg.BuildFull))"
                        $Controls["HeaderSubtitle"].Text = "$($env:COMPUTERNAME) | $($msg.OsClean)$ver | Build $($msg.BuildFull)"
                        $Controls["OvKpiCpuRam"].Text = $msg.CpuRamVal; $Controls["OvKpiCpuRamSub"].Text = $msg.CpuRamSub
                        $Controls["OvKpiDisk"].Text = $msg.DiskVal; $Controls["OvKpiDiskSub"].Text = $msg.DiskSub
                        $Controls["OvKpiNet"].Text = $msg.NetVal; $Controls["OvKpiNetSub"].Text = $msg.NetSub
                        $Controls["OvKpiSec"].Text = $msg.SecVal; $Controls["OvKpiSecSub"].Text = $msg.SecSub
                        $Controls["OvSysIdentityPanel"].Children.Clear()
                        $Controls["OvSysIdentityPanel"].Children.Add((New-KVRow "Hardware" $msg.HwModel)) | Out-Null
                        $Controls["OvSysIdentityPanel"].Children.Add((New-KVRow "Operating System" "$($msg.OsClean)$ver")) | Out-Null
                        $Controls["OvSysIdentityPanel"].Children.Add((New-KVRow "Build & Arch" "$($msg.BuildFull) ($($msg.Arch))")) | Out-Null
                        $Controls["OvSysIdentityPanel"].Children.Add((New-KVRow "Processor" $msg.CpuName)) | Out-Null
                        $Controls["OvSysIdentityPanel"].Children.Add((New-KVRow "System Uptime" $msg.Uptime)) | Out-Null
                        $Controls["OvSysIdentityPanel"].Children.Add((New-KVRow "PowerShell Host" $PsBadgeText)) | Out-Null
                    }
                    "TelemetryErr"   { Cleanup-TelemetryWorker; $Controls["HeaderSubtitle"].Text = "Snapshot error: $($msg.Message)" }
                    "PipeCommand"    { $Controls["ActiveCommandText"].Text = $msg.Text }
                    "PipeStepHeader" { $Controls["OverallStepLabel"].Text = "Step $($msg.Step) of 3"; Set-HeroState -State "Running" -Title $msg.HeroTitle -Subtitle $msg.HeroSub }
                    "PipeStep"       { Set-StepCardState -Step $msg.Step -State $msg.State -BadgeText $msg.Badge -SubText $msg.Sub }
                    "PipeProgress"   { Set-LiveProgress -Step $msg.Step -Percent $msg.Percent -IsIndeterminate $msg.Indeterminate }
                    "PipeLog"        { Add-ConsoleLog $msg.Text $true }
                    "PipeCompleted" {
                        $script:ActiveJobMode = "Idle"; $script:Stopwatch.Stop(); Cleanup-Worker; Set-BusyButtons $false
                        $Controls["MainProgressBar"].IsIndeterminate = $false; $Controls["MainProgressBar"].Value = 100; $Controls["HeroPercentText"].Text = "100%"
                        $Controls["ActiveCommandText"].Text = "Finished in $($Controls['ElapsedText'].Text) | SFC: $($msg.SfcSummary)"
                        if ($msg.HasWarnings) { Set-HeroState -State "Warning" -Title "Maintenance Completed with Warnings" -Subtitle "SFC: $($msg.SfcSummary). Review command output below."; Set-GlobalStatus "Pipeline Finished (Warnings)" "Warn" }
                        else { Set-HeroState -State "Success" -Title "System Maintenance Complete" -Subtitle "All stages completed cleanly - SFC: $($msg.SfcSummary)."; Set-GlobalStatus "Pipeline Complete" "Ok" }
                        if ($msg.NeedsRestart) {
                            $Controls["FooterNoticeBadge"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"WarningBgBrush"); $Controls["FooterNoticeIcon"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"WarningBrush"); $Controls["FooterNoticeText"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"WarningBrush")
                            $Controls["FooterNoticeIcon"].Text=[string][char]0xE7BA; $Controls["FooterNoticeText"].Text="Repairs were applied - please restart your PC."; $Controls["FooterNoticeBadge"].Visibility="Visible"; $Controls["RestartPcButton"].Visibility="Visible"
                        } else {
                            $Controls["FooterNoticeBadge"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty,"SuccessBgBrush"); $Controls["FooterNoticeIcon"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"SuccessBrush"); $Controls["FooterNoticeText"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty,"SuccessBrush")
                            $Controls["FooterNoticeIcon"].Text=[string][char]0xE73E; $Controls["FooterNoticeText"].Text="System healthy - no restart required."; $Controls["FooterNoticeBadge"].Visibility="Visible"
                        }
                        $Controls["PipelineCancelButton"].Visibility = "Collapsed"; $Controls["PipelineStartButton"].Visibility = "Visible"; $Controls["PipelineStartIcon"].Text = [string][char]0xE72C; $Controls["PipelineStartText"].Text = "Run Again"
                    }
                    "PipeCancelled" {
                        $script:ActiveJobMode = "Idle"; $script:Stopwatch.Stop(); Cleanup-Worker; Set-BusyButtons $false
                        for ($i = 1; $i -le 3; $i++) { if ($script:StepStates[$i] -eq "Running") { Set-StepCardState -Step $i -State "Cancelled" -BadgeText "Cancelled" -SubText "Cancelled by user" } }
                        $Controls["MainProgressBar"].IsIndeterminate = $false; $Controls["MainProgressBar"].Value = 0; $Controls["HeroPercentText"].Text = "0%"; $Controls["ActiveCommandText"].Text = "Operation cancelled by user"
                        Set-HeroState -State "Cancelled" -Title "Maintenance Cancelled" -Subtitle "The active operation was stopped."; Set-GlobalStatus "Cancelled" "Warn"
                        $Controls["PipelineCancelButton"].Visibility = "Collapsed"; $Controls["PipelineStartButton"].Visibility = "Visible"; $Controls["PipelineStartIcon"].Text = [string][char]0xE768; $Controls["PipelineStartText"].Text = "Start Maintenance"
                    }
                    "PipeFailed" {
                        $script:ActiveJobMode = "Idle"; $script:Stopwatch.Stop(); Cleanup-Worker; Set-BusyButtons $false
                        $Controls["MainProgressBar"].IsIndeterminate = $false; $Controls["ActiveCommandText"].Text = "Error: $($msg.ErrorMessage)"
                        Set-HeroState -State "Error" -Title "Maintenance Failed" -Subtitle $msg.ErrorMessage; Set-GlobalStatus "Pipeline Error" "Danger"
                        $Controls["PipelineCancelButton"].Visibility = "Collapsed"; $Controls["PipelineStartButton"].Visibility = "Visible"
                    }
                    "CmdLog" { Add-ConsoleLog $msg.Text $false }
                    "CmdCompleted" {
                        $script:ActiveJobMode = "Idle"; Cleanup-Worker; Set-BusyButtons $false
                        $isSuccess = ($msg.ExitCode -eq 0) -or ($msg.CmdId -eq 24 -and $msg.ExitCode -ge 0 -and $msg.ExitCode -lt 8)
                        if ($msg.Cancelled) { Set-CatalogCardStatus $msg.CmdId "Cancelled" "Warn"; Set-GlobalStatus "Cancelled" "Warn" }
                        elseif ($isSuccess) { Set-CatalogCardStatus $msg.CmdId "Done" "Ok"; Set-GlobalStatus "Ready" "Ok" }
                        else { Set-CatalogCardStatus $msg.CmdId "Code $($msg.ExitCode)" "Warn"; Set-GlobalStatus "Finished (Code $($msg.ExitCode))" "Warn" }
                    }
                    "CmdFailed" { $script:ActiveJobMode = "Idle"; Cleanup-Worker; Set-BusyButtons $false; Set-CatalogCardStatus $msg.CmdId "Failed" "Danger"; Set-GlobalStatus "Command Failed" "Danger" }
                }
            }

            if ($script:AllLogDirty) { $script:AllLogDirty = $false; $Controls["ConsoleTextBox"].Text = ($script:AllLogLines -join "`r`n"); $Controls["ConsoleTextBox"].ScrollToEnd(); $Controls["ConsoleLineCount"].Text = "$($script:AllLogLines.Count) lines" }
            if ($script:PipelineLogDirty) { $script:PipelineLogDirty = $false; $Controls["PipelineLogTextBox"].Text = ($script:PipelineLogLines -join "`r`n"); $Controls["PipelineLogTextBox"].ScrollToEnd(); $Controls["PipelineLogCountText"].Text = "$($script:PipelineLogLines.Count) lines" }
        })
        #endregion

        #region Navigation, Event Wiring & Lifecycle
        function Switch-View([string]$viewName) {
            $Controls["ViewOverview"].Visibility = "Collapsed"; $Controls["ViewPipeline"].Visibility = "Collapsed"; $Controls["ViewCatalog"].Visibility = "Collapsed"; $Controls["ViewConsole"].Visibility = "Collapsed"
            switch ($viewName) {
                "Overview" { $Controls["ViewOverview"].Visibility = "Visible"; $Controls["HeaderPageTitle"].Text = "System Overview & Status" }
                "Pipeline" { $Controls["ViewPipeline"].Visibility = "Visible"; $Controls["HeaderPageTitle"].Text = "DISM & SFC Repair Pipeline" }
                "Catalog"  { $Controls["ViewCatalog"].Visibility  = "Visible"; $Controls["HeaderPageTitle"].Text = "Windows Fix Commands (All 58)" }
                "Console"  { $Controls["ViewConsole"].Visibility  = "Visible"; $Controls["HeaderPageTitle"].Text = "Execution Console" }
            }
        }

        function Navigate-ToState {
            param([string]$View, [int]$CatId = $script:SelectedCatFilter, [bool]$RecordHistory = $true)
            $script:IsHistoryNavigating = $true
            try {
                $script:SelectedCatFilter = $CatId
                Switch-View $View
                switch ($View) {
                    "Overview" { $Controls["NavOverview"].IsChecked = $true }
                    "Pipeline" { $Controls["NavPipeline"].IsChecked = $true }
                    "Catalog"  { $Controls["NavCatalog"].IsChecked  = $true }
                    "Console"  { $Controls["NavConsole"].IsChecked  = $true }
                }
                $fm = @{ 0=$Controls["CatFilter0"];1=$Controls["CatFilter1"];2=$Controls["CatFilter2"];3=$Controls["CatFilter3"];4=$Controls["CatFilter4"];5=$Controls["CatFilter5"];6=$Controls["CatFilter6"];7=$Controls["CatFilter7"];8=$Controls["CatFilter8"] }
                if ($fm.ContainsKey($CatId)) { $fm[$CatId].IsChecked = $true }
                if ($View -eq "Catalog") { Update-CatalogFilter; $Controls["CatalogScroller"].ScrollToTop() }

                if ($RecordHistory) {
                    $cur = if ($script:NavHistoryIndex -ge 0) { $script:NavHistory[$script:NavHistoryIndex] } else { $null }
                    $isSame = ($null -ne $cur) -and ($cur.View -eq $View) -and (($View -ne "Catalog") -or ($cur.CatId -eq $CatId))
                    if (-not $isSame) {
                        if ($script:NavHistoryIndex -lt ($script:NavHistory.Count - 1)) {
                            $removeCount = $script:NavHistory.Count - 1 - $script:NavHistoryIndex
                            $script:NavHistory.RemoveRange($script:NavHistoryIndex + 1, $removeCount)
                        }
                        $script:NavHistory.Add([PSCustomObject]@{ View = $View; CatId = $CatId })
                        $script:NavHistoryIndex = $script:NavHistory.Count - 1
                    }
                }
                Update-NavHistoryButtons
            } finally {
                $script:IsHistoryNavigating = $false
            }
        }

        function Invoke-NavBack {
            if ($Controls["ModalOverlay"].Visibility -eq "Visible") { Close-Modal; return }
            if ($script:NavHistoryIndex -gt 0) {
                $script:NavHistoryIndex--
                $t = $script:NavHistory[$script:NavHistoryIndex]
                Navigate-ToState -View $t.View -CatId $t.CatId -RecordHistory $false
            }
        }

        function Invoke-NavForward {
            if ($Controls["ModalOverlay"].Visibility -eq "Visible") { return }
            if ($script:NavHistoryIndex -lt ($script:NavHistory.Count - 1)) {
                $script:NavHistoryIndex++
                $t = $script:NavHistory[$script:NavHistoryIndex]
                Navigate-ToState -View $t.View -CatId $t.CatId -RecordHistory $false
            }
        }

        function Open-CatalogCategory([int]$catId, [bool]$clearSearch = $false) {
            if ($clearSearch -and -not [string]::IsNullOrEmpty($Controls["CatalogSearchBox"].Text)) {
                $Controls["CatalogSearchBox"].Clear()
            }
            Navigate-ToState -View "Catalog" -CatId $catId -RecordHistory $true
        }

        $Controls["NavBackBtn"].Add_Click({ Invoke-NavBack })
        $Controls["NavForwardBtn"].Add_Click({ Invoke-NavForward })

        $Controls["NavOverview"].Add_Checked({ if (-not $script:IsHistoryNavigating) { Navigate-ToState -View "Overview" -RecordHistory $true } })
        $Controls["NavPipeline"].Add_Checked({ if (-not $script:IsHistoryNavigating) { Navigate-ToState -View "Pipeline" -RecordHistory $true } })
        $Controls["NavCatalog"].Add_Checked({  if (-not $script:IsHistoryNavigating) { Navigate-ToState -View "Catalog"  -RecordHistory $true } })
        $Controls["NavConsole"].Add_Checked({  if (-not $script:IsHistoryNavigating) { Navigate-ToState -View "Console"  -RecordHistory $true } })
        $Controls["BottomOpenConsoleBtn"].Add_Click({ Navigate-ToState -View "Console" -RecordHistory $true })
        $Controls["BtnOvBrowseCmds"].Add_Click({ Open-CatalogCategory 0 $false })
        $Controls["BtnOvRunPipeline"].Add_Click({ Navigate-ToState -View "Pipeline" -RecordHistory $true; Start-PipelineMaintenance })
        $Controls["BtnRefreshTelemetry"].Add_Click({ Start-TelemetryRefresh })

        foreach ($qb in @($Controls["QuickCat1"],$Controls["QuickCat2"],$Controls["QuickCat3"],$Controls["QuickCat4"],$Controls["QuickCat5"],$Controls["QuickCat6"],$Controls["QuickCat7"],$Controls["QuickCat8"])) {
            $qb.Add_Click({ param($s,$e); Open-CatalogCategory ([int]$s.Tag) $true })
        }
        foreach ($cf in @($Controls["CatFilter0"],$Controls["CatFilter1"],$Controls["CatFilter2"],$Controls["CatFilter3"],$Controls["CatFilter4"],$Controls["CatFilter5"],$Controls["CatFilter6"],$Controls["CatFilter7"],$Controls["CatFilter8"])) {
            $cf.Add_Checked({ param($s,$e); if (-not $script:IsHistoryNavigating) { Navigate-ToState -View "Catalog" -CatId ([int]$s.Tag) -RecordHistory $true } })
        }
        $Controls["CatalogSearchBox"].Add_TextChanged({
            $script:SearchFilterText = $Controls["CatalogSearchBox"].Text; $hasTxt = -not [string]::IsNullOrEmpty($script:SearchFilterText)
            $Controls["CatalogSearchPlaceholder"].Visibility = if ($hasTxt) { "Collapsed" } else { "Visible" }
            $Controls["BtnClearSearch"].Visibility = if ($hasTxt) { "Visible" } else { "Collapsed" }
            Update-CatalogFilter
        })
        $Controls["BtnClearSearch"].Add_Click({ $Controls["CatalogSearchBox"].Clear() })

        $Window.Add_PreviewMouseDown({
            param($s, $e)
            if ($e.ChangedButton -eq [System.Windows.Input.MouseButton]::XButton1) { $e.Handled = $true; Invoke-NavBack }
            elseif ($e.ChangedButton -eq [System.Windows.Input.MouseButton]::XButton2) { $e.Handled = $true; Invoke-NavForward }
        })

        $Window.Add_PreviewKeyDown({
            param($s, $e)
            $mods = [System.Windows.Input.Keyboard]::Modifiers
            $key  = if ($e.Key -eq [System.Windows.Input.Key]::System) { $e.SystemKey } else { $e.Key }
            if ($key -eq [System.Windows.Input.Key]::Escape -and $Controls["ModalOverlay"].Visibility -eq "Visible") {
                $e.Handled = $true; Close-Modal
            } elseif (($key -eq [System.Windows.Input.Key]::BrowserBack) -or ($mods -eq [System.Windows.Input.ModifierKeys]::Alt -and $key -eq [System.Windows.Input.Key]::Left)) {
                $e.Handled = $true; Invoke-NavBack
            } elseif (($key -eq [System.Windows.Input.Key]::BrowserForward) -or ($mods -eq [System.Windows.Input.ModifierKeys]::Alt -and $key -eq [System.Windows.Input.Key]::Right)) {
                $e.Handled = $true; Invoke-NavForward
            } elseif ($mods -eq [System.Windows.Input.ModifierKeys]::Control -and $key -eq [System.Windows.Input.Key]::F) {
                $e.Handled = $true
                if ($Controls["ModalOverlay"].Visibility -eq "Visible") { Close-Modal }
                Navigate-ToState -View "Catalog" -CatId $script:SelectedCatFilter -RecordHistory $true
                $Controls["CatalogSearchBox"].Focus() | Out-Null
            }
        })

        switch ($InitialTheme) { "Dark" { $Controls["ThemeDarkRadio"].IsChecked = $true } "Light" { $Controls["ThemeLightRadio"].IsChecked = $true } default { $Controls["ThemeAutoRadio"].IsChecked = $true } }
        $Controls["ThemeAutoRadio"].Add_Checked({ $script:ThemePreference="Auto"; Apply-Theme })
        $Controls["ThemeLightRadio"].Add_Checked({ $script:ThemePreference="Light"; Apply-Theme })
        $Controls["ThemeDarkRadio"].Add_Checked({ $script:ThemePreference="Dark"; Apply-Theme })

        $Controls["MinButton"].Add_Click({ $Window.WindowState = [System.Windows.WindowState]::Minimized })
        $Controls["MaxButton"].Add_Click({ if ($Window.WindowState -eq [System.Windows.WindowState]::Maximized) { $Window.WindowState = [System.Windows.WindowState]::Normal } else { $Window.WindowState = [System.Windows.WindowState]::Maximized } })
        $Window.Add_StateChanged({
            if ($Window.WindowState -eq [System.Windows.WindowState]::Maximized) { $Controls["MaxButton"].Content = [string][char]0xE923; $Controls["RootSurface"].Margin = New-Object System.Windows.Thickness(7) }
            else { $Controls["MaxButton"].Content = [string][char]0xE922; $Controls["RootSurface"].Margin = New-Object System.Windows.Thickness(0) }
        })

        $Window.Add_SourceInitialized({ Initialize-WindowBackdrop; Apply-Theme })
        $Window.Add_Loaded({
            Initialize-DefragDefaultCommand
            Navigate-ToState -View "Overview" -CatId 0 -RecordHistory $true
            $UiTimer.Start()
            Start-TelemetryRefresh
            if ($AutoStartFlag) { Navigate-ToState -View "Pipeline" -RecordHistory $true; Start-PipelineMaintenance }
        })

        $Controls["CloseCaptionButton"].Add_Click({
            if ($script:ActiveJobMode -ne "Idle") {
                $res = [System.Windows.MessageBox]::Show("An operation is currently running. Closing now will cancel the active process. Continue?", "Cancel Active Operation?", [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]::Warning)
                if ($res -ne [System.Windows.MessageBoxResult]::Yes) { return }
                $Sync.Runner.RequestCancel()
            }
            $UiTimer.Stop(); Cleanup-Worker; Cleanup-TelemetryWorker; $Window.Close()
        })
        $Window.Add_Closing({ if ($script:ActiveJobMode -ne "Idle") { $Sync.Runner.RequestCancel() }; $UiTimer.Stop(); Cleanup-Worker; Cleanup-TelemetryWorker })

        $Controls["PipelineStartButton"].Add_Click({ Start-PipelineMaintenance })
        $CancelAction = { $Sync.Runner.RequestCancel(); $Controls["PipelineCancelButton"].IsEnabled = $false; $Controls["ActiveCommandText"].Text = "Stopping active process..."; $Controls["BottomLatestLog"].Text = "Stopping active process..." }
        $Controls["PipelineCancelButton"].Add_Click($CancelAction); $Controls["BottomCancelBtn"].Add_Click($CancelAction)

        $Controls["PipelineCopyLogButton"].Add_Click({
            try { [System.Windows.Clipboard]::SetText($(if($script:PipelineLogLines.Count -gt 0){$script:PipelineLogLines -join "`r`n"}else{"No pipeline output recorded yet."})); $Controls["PipelineCopyLogLabel"].Text = "Copied!"; $script:CopiedResetAt = [DateTime]::UtcNow.AddSeconds(2) } catch { }
        })
        $Controls["PipelineSaveLogButton"].Add_Click({
            $d = New-Object Microsoft.Win32.SaveFileDialog; $d.Filter = "Log files (*.log;*.txt)|*.log;*.txt|All files (*.*)|*.*"; $d.FileName = "WinSxS-Pipeline-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
            if ($d.ShowDialog() -eq $true) { ($script:PipelineLogLines -join "`r`n") | Set-Content -Path $d.FileName -Encoding UTF8 }
        })
        $Controls["BtnCopyConsole"].Add_Click({
            try { [System.Windows.Clipboard]::SetText($(if($script:AllLogLines.Count -gt 0){$script:AllLogLines -join "`r`n"}else{"No console output recorded yet."})); Show-Toast "Execution console copied to clipboard" } catch { }
        })
        $Controls["BtnSaveConsole"].Add_Click({
            $d = New-Object Microsoft.Win32.SaveFileDialog; $d.Filter = "Log files (*.log;*.txt)|*.log;*.txt|All files (*.*)|*.*"; $d.FileName = "WindowsFixStudio-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
            if ($d.ShowDialog() -eq $true) { ($script:AllLogLines -join "`r`n") | Set-Content -Path $d.FileName -Encoding UTF8 }
        })
        $Controls["BtnClearConsole"].Add_Click({ $script:AllLogLines.Clear(); $Controls["ConsoleTextBox"].Clear(); $Controls["ConsoleLineCount"].Text = "0 lines" })
        $Controls["RestartPcButton"].Add_Click({
            $r = [System.Windows.MessageBox]::Show("Restart your computer now to finish applying system repairs?", "Restart Computer", [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]::Question)
            if ($r -eq [System.Windows.MessageBoxResult]::Yes) { Restart-Computer -Force }
        })
        #endregion

        $null = $Window.ShowDialog()
    }

    catch {
        $errMsg = "Startup Error:`r`n$($_.Exception.Message)`r`n`r`n$($_.ScriptStackTrace)"
        try { $errMsg | Set-Content -Path (Join-Path $env:TEMP "WindowsFixStudio-Error.log") -Encoding UTF8 } catch { }
        try { Add-Type -AssemblyName PresentationFramework -ErrorAction SilentlyContinue; [System.Windows.MessageBox]::Show($errMsg, "Windows Fix Studio - Error", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error) | Out-Null } catch { Write-Error $errMsg }
    }
}

if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -eq [System.Threading.ApartmentState]::STA) {
    & $MainUiScript $script:InitTheme $script:InitAutoStart $script:InitHiddenHost
} else {
    $staThread = New-Object System.Threading.Thread([System.Threading.ParameterizedThreadStart]{ param($arg); & $arg.Script $arg.Theme $arg.AutoStart $arg.HiddenHost })
    $staThread.SetApartmentState([System.Windows.ApartmentState]::STA)
    $staThread.Start(@{ Script = $MainUiScript; Theme = $script:InitTheme; AutoStart = $script:InitAutoStart; HiddenHost = $script:InitHiddenHost })
    $staThread.Join()
}


# SIG # Begin signature block
# MII9HAYJKoZIhvcNAQcCoII9DTCCPQkCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCDIr5nbseUNTNk8
# 6WWBnXq9tZLwdUnsi7kuyTvZ9Td3UqCCId4wggXMMIIDtKADAgECAhBUmNLR1FsZ
# lUgTecgRwIeZMA0GCSqGSIb3DQEBDAUAMHcxCzAJBgNVBAYTAlVTMR4wHAYDVQQK
# ExVNaWNyb3NvZnQgQ29ycG9yYXRpb24xSDBGBgNVBAMTP01pY3Jvc29mdCBJZGVu
# dGl0eSBWZXJpZmljYXRpb24gUm9vdCBDZXJ0aWZpY2F0ZSBBdXRob3JpdHkgMjAy
# MDAeFw0yMDA0MTYxODM2MTZaFw00NTA0MTYxODQ0NDBaMHcxCzAJBgNVBAYTAlVT
# MR4wHAYDVQQKExVNaWNyb3NvZnQgQ29ycG9yYXRpb24xSDBGBgNVBAMTP01pY3Jv
# c29mdCBJZGVudGl0eSBWZXJpZmljYXRpb24gUm9vdCBDZXJ0aWZpY2F0ZSBBdXRo
# b3JpdHkgMjAyMDCCAiIwDQYJKoZIhvcNAQEBBQADggIPADCCAgoCggIBALORKgeD
# Bmf9np3gx8C3pOZCBH8Ppttf+9Va10Wg+3cL8IDzpm1aTXlT2KCGhFdFIMeiVPvH
# or+Kx24186IVxC9O40qFlkkN/76Z2BT2vCcH7kKbK/ULkgbk/WkTZaiRcvKYhOuD
# PQ7k13ESSCHLDe32R0m3m/nJxxe2hE//uKya13NnSYXjhr03QNAlhtTetcJtYmrV
# qXi8LW9J+eVsFBT9FMfTZRY33stuvF4pjf1imxUs1gXmuYkyM6Nix9fWUmcIxC70
# ViueC4fM7Ke0pqrrBc0ZV6U6CwQnHJFnni1iLS8evtrAIMsEGcoz+4m+mOJyoHI1
# vnnhnINv5G0Xb5DzPQCGdTiO0OBJmrvb0/gwytVXiGhNctO/bX9x2P29Da6SZEi3
# W295JrXNm5UhhNHvDzI9e1eM80UHTHzgXhgONXaLbZ7LNnSrBfjgc10yVpRnlyUK
# xjU9lJfnwUSLgP3B+PR0GeUw9gb7IVc+BhyLaxWGJ0l7gpPKWeh1R+g/OPTHU3mg
# trTiXFHvvV84wRPmeAyVWi7FQFkozA8kwOy6CXcjmTimthzax7ogttc32H83rwjj
# O3HbbnMbfZlysOSGM1l0tRYAe1BtxoYT2v3EOYI9JACaYNq6lMAFUSw0rFCZE4e7
# swWAsk0wAly4JoNdtGNz764jlU9gKL431VulAgMBAAGjVDBSMA4GA1UdDwEB/wQE
# AwIBhjAPBgNVHRMBAf8EBTADAQH/MB0GA1UdDgQWBBTIftJqhSobyhmYBAcnz1AQ
# T2ioojAQBgkrBgEEAYI3FQEEAwIBADANBgkqhkiG9w0BAQwFAAOCAgEAr2rd5hnn
# LZRDGU7L6VCVZKUDkQKL4jaAOxWiUsIWGbZqWl10QzD0m/9gdAmxIR6QFm3FJI9c
# Zohj9E/MffISTEAQiwGf2qnIrvKVG8+dBetJPnSgaFvlVixlHIJ+U9pW2UYXeZJF
# xBA2CFIpF8svpvJ+1Gkkih6PsHMNzBxKq7Kq7aeRYwFkIqgyuH4yKLNncy2RtNwx
# AQv3Rwqm8ddK7VZgxCwIo3tAsLx0J1KH1r6I3TeKiW5niB31yV2g/rarOoDXGpc8
# FzYiQR6sTdWD5jw4vU8w6VSp07YEwzJ2YbuwGMUrGLPAgNW3lbBeUU0i/OxYqujY
# lLSlLu2S3ucYfCFX3VVj979tzR/SpncocMfiWzpbCNJbTsgAlrPhgzavhgplXHT2
# 6ux6anSg8Evu75SjrFDyh+3XOjCDyft9V77l4/hByuVkrrOj7FjshZrM77nq81YY
# uVxzmq/FdxeDWds3GhhyVKVB0rYjdaNDmuV3fJZ5t0GNv+zcgKCf0Xd1WF81E+Al
# GmcLfc4l+gcK5GEh2NQc5QfGNpn0ltDGFf5Ozdeui53bFv0ExpK91IjmqaOqu/dk
# ODtfzAzQNb50GQOmxapMomE2gj4d8yu8l13bS3g7LfU772Aj6PXsCyM2la+YZr9T
# 03u4aUoqlmZpxJTG9F9urJh4iIAGXKKy7aIwggacMIIEhKADAgECAhMzAA5QoBzA
# 6RqoUzgTAAAADlCgMA0GCSqGSIb3DQEBDAUAMFoxCzAJBgNVBAYTAlVTMR4wHAYD
# VQQKExVNaWNyb3NvZnQgQ29ycG9yYXRpb24xKzApBgNVBAMTIk1pY3Jvc29mdCBJ
# RCBWZXJpZmllZCBDUyBFT0MgQ0EgMDMwHhcNMjYxMjIzMDA0NTU1WhcNMjYxMjI2
# MDA0NTU1WjBdMQswCQYDVQQGEwJVUzELMAkGA1UECBMCcGExETAPBgNVBAcTCEFu
# bnZpbGxlMRYwFAYDVQQKEw1EYW5ueSBXYXJlaGFtMRYwFAYDVQQDEw1EYW5ueSBX
# YXJlaGFtMIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAiTAUMp6jgfJZ
# t2Obo1DtszAzjKqmTTOAUBiJdsKbK7j9/Ke3Li4xUsdYWAvYZJqHvZvd70caa1pY
# Fnk/4t4mVFeEhLrFSkLA3y9t/tiwFHsvaChOSsIEKo/u888ELANwjYVb24NMh2n5
# NR+zqrz3z91axyZiB0MBnRhM+Q2LegC9mzVTmyhKOMbQQTkObM/0sLxqeK+668xz
# H7FCepttVPUIBVYlo1G9EXzz0LeX9u0PhJLwQsLcshjBzP+Lw8+0jhvCCJAHXLnL
# Of21IGsDIqtgxLf0Nhj++QFGRcj601PbXzUhFINxS8GaUjxPZc7Nd0wwmVu6voe5
# Q9KotGxQkz3Amg93bL4qDwDfGQFF60z8ZuxXrLaC4t9D/OkCppisVSAAFgQfpR2N
# KfHzVzHHTwN7dqhyDACcsMIB67DBFq3q4ymAXBD75yF5bhGmZWZVVXuraRUrVJxU
# uq2mDExwiedKbVQysvoDVLlo3xLr/+3qYDNJertIjGZEaqX1YGe1AgMBAAGjggHW
# MIIB0jAMBgNVHRMBAf8EAjAAMA4GA1UdDwEB/wQEAwIHgDA9BgNVHSUENjA0Bgor
# BgEEAYI3YQEABggrBgEFBQcDAwYcKwYBBAGCN2GCzMacVYPZpoJ1g5y2qSaCwfeU
# ZjAdBgNVHQ4EFgQU2wDWOZDbuEbBZaIuOqdy9w88onUwHwYDVR0jBBgwFoAUa16l
# NMMFxWJKIVqOq3NgYtSsY4UwZwYDVR0fBGAwXjBcoFqgWIZWaHR0cDovL3d3dy5t
# aWNyb3NvZnQuY29tL3BraW9wcy9jcmwvTWljcm9zb2Z0JTIwSUQlMjBWZXJpZmll
# ZCUyMENTJTIwRU9DJTIwQ0ElMjAwMy5jcmwwdAYIKwYBBQUHAQEEaDBmMGQGCCsG
# AQUFBzAChlhodHRwOi8vd3d3Lm1pY3Jvc29mdC5jb20vcGtpb3BzL2NlcnRzL01p
# Y3Jvc29mdCUyMElEJTIwVmVyaWZpZWQlMjBDUyUyMEVPQyUyMENBJTIwMDMuY3J0
# MFQGA1UdIARNMEswSQYEVR0gADBBMD8GCCsGAQUFBwIBFjNodHRwOi8vd3d3Lm1p
# Y3Jvc29mdC5jb20vcGtpb3BzL0RvY3MvUmVwb3NpdG9yeS5odG0wDQYJKoZIhvcN
# AQEMBQADggIBAC1kWY+lIQpI/hIsKkaJzsOqKLeXlASV3k0M48MwgzmSh5/vGU09
# RYMtqQI+t2mmcJr9166c4MOUD8IwHIxSGh+lvsT4K+eap81ExdG+Y/z/y2N33aAO
# C3s1rI2rSydMBjwDjF92uG/bDB1gYfXgQxWKosjfH14on3shIHZ14hB7+7+1+xTS
# Jevda7AmaVDpzwSyn9oeBw0wWj+7TibguPG2Ug5Zoy15/H2x3v3lIiuIz0SpFUaR
# YLKSID1ywn7FlPUP7rUrjoJkn3SI3RvBieZRgvgYIW29dSeWCOiDhiYyef35NSrU
# J28o15bfSXYDMd1stp3z2CjbfsuoJ4YyZTqd/Se/sazINYlIncVsj81uRgrpAMn8
# joNmPAXlPC+fV57wMLanoqssN+V8JMUougxZ4O2yqfsjBBwXF1IULm4Eg4B2V8DU
# WSrKlnVdHMHZFPgbFEo/7372AqjfU37/L0uvEZThEPbe5m1d/Hnz2C1g5oLf8pUx
# cpyMd57cN4v5XcyMQDxtbujlVr2lCXm2CUFydhWJjBsnK8dHtOy9zS+oL+66UKZt
# 8mvTafxOwrQ605P1C3jmkoqUbqFWOgb/ooUAP22nDnD1us9z6F/GWrNKQk/D/D5+
# fznpMk10LnIN076UhamQdPL8eLKtOwoFL5bboMuTGCU2nxkpMvNM3hR6MIIGnDCC
# BISgAwIBAgITMwAOUKAcwOkaqFM4EwAAAA5QoDANBgkqhkiG9w0BAQwFADBaMQsw
# CQYDVQQGEwJVUzEeMBwGA1UEChMVTWljcm9zb2Z0IENvcnBvcmF0aW9uMSswKQYD
# VQQDEyJNaWNyb3NvZnQgSUQgVmVyaWZpZWQgQ1MgRU9DIENBIDAzMB4XDTI2MTIy
# MzAwNDU1NVoXDTI2MTIyNjAwNDU1NVowXTELMAkGA1UEBhMCVVMxCzAJBgNVBAgT
# AnBhMREwDwYDVQQHEwhBbm52aWxsZTEWMBQGA1UEChMNRGFubnkgV2FyZWhhbTEW
# MBQGA1UEAxMNRGFubnkgV2FyZWhhbTCCAaIwDQYJKoZIhvcNAQEBBQADggGPADCC
# AYoCggGBAIkwFDKeo4HyWbdjm6NQ7bMwM4yqpk0zgFAYiXbCmyu4/fynty4uMVLH
# WFgL2GSah72b3e9HGmtaWBZ5P+LeJlRXhIS6xUpCwN8vbf7YsBR7L2goTkrCBCqP
# 7vPPBCwDcI2FW9uDTIdp+TUfs6q898/dWscmYgdDAZ0YTPkNi3oAvZs1U5soSjjG
# 0EE5DmzP9LC8anivuuvMcx+xQnqbbVT1CAVWJaNRvRF889C3l/btD4SS8ELC3LIY
# wcz/i8PPtI4bwgiQB1y5yzn9tSBrAyKrYMS39DYY/vkBRkXI+tNT2181IRSDcUvB
# mlI8T2XOzXdMMJlbur6HuUPSqLRsUJM9wJoPd2y+Kg8A3xkBRetM/GbsV6y2guLf
# Q/zpAqaYrFUgABYEH6UdjSnx81cxx08De3aocgwAnLDCAeuwwRat6uMpgFwQ++ch
# eW4RpmVmVVV7q2kVK1ScVLqtpgxMcInnSm1UMrL6A1S5aN8S6//t6mAzSXq7SIxm
# RGql9WBntQIDAQABo4IB1jCCAdIwDAYDVR0TAQH/BAIwADAOBgNVHQ8BAf8EBAMC
# B4AwPQYDVR0lBDYwNAYKKwYBBAGCN2EBAAYIKwYBBQUHAwMGHCsGAQQBgjdhgszG
# nFWD2aaCdYOctqkmgsH3lGYwHQYDVR0OBBYEFNsA1jmQ27hGwWWiLjqncvcPPKJ1
# MB8GA1UdIwQYMBaAFGtepTTDBcViSiFajqtzYGLUrGOFMGcGA1UdHwRgMF4wXKBa
# oFiGVmh0dHA6Ly93d3cubWljcm9zb2Z0LmNvbS9wa2lvcHMvY3JsL01pY3Jvc29m
# dCUyMElEJTIwVmVyaWZpZWQlMjBDUyUyMEVPQyUyMENBJTIwMDMuY3JsMHQGCCsG
# AQUFBwEBBGgwZjBkBggrBgEFBQcwAoZYaHR0cDovL3d3dy5taWNyb3NvZnQuY29t
# L3BraW9wcy9jZXJ0cy9NaWNyb3NvZnQlMjBJRCUyMFZlcmlmaWVkJTIwQ1MlMjBF
# T0MlMjBDQSUyMDAzLmNydDBUBgNVHSAETTBLMEkGBFUdIAAwQTA/BggrBgEFBQcC
# ARYzaHR0cDovL3d3dy5taWNyb3NvZnQuY29tL3BraW9wcy9Eb2NzL1JlcG9zaXRv
# cnkuaHRtMA0GCSqGSIb3DQEBDAUAA4ICAQAtZFmPpSEKSP4SLCpGic7Dqii3l5QE
# ld5NDOPDMIM5koef7xlNPUWDLakCPrdppnCa/deunODDlA/CMByMUhofpb7E+Cvn
# mqfNRMXRvmP8/8tjd92gDgt7NayNq0snTAY8A4xfdrhv2wwdYGH14EMViqLI3x9e
# KJ97ISB2deIQe/u/tfsU0iXr3WuwJmlQ6c8Esp/aHgcNMFo/u04m4LjxtlIOWaMt
# efx9sd795SIriM9EqRVGkWCykiA9csJ+xZT1D+61K46CZJ90iN0bwYnmUYL4GCFt
# vXUnlgjog4YmMnn9+TUq1CdvKNeW30l2AzHdbLad89go237LqCeGMmU6nf0nv7Gs
# yDWJSJ3FbI/NbkYK6QDJ/I6DZjwF5Twvn1ee8DC2p6KrLDflfCTFKLoMWeDtsqn7
# IwQcFxdSFC5uBIOAdlfA1FkqypZ1XRzB2RT4GxRKP+9+9gKo31N+/y9LrxGU4RD2
# 3uZtXfx589gtYOaC3/KVMXKcjHee3DeL+V3MjEA8bW7o5Va9pQl5tglBcnYViYwb
# JyvHR7Tsvc0vqC/uulCmbfJr02n8TsK0OtOT9Qt45pKKlG6hVjoG/6KFAD9tpw5w
# 9brPc+hfxlqzSkJPw/w+fn856TJNdC5yDdO+lIWpkHTy/HiyrTsKBS+W26DLkxgl
# Np8ZKTLzTN4UejCCBygwggUQoAMCAQICEzMAAAAVBT5uGY6TKdkAAAAAABUwDQYJ
# KoZIhvcNAQEMBQAwYzELMAkGA1UEBhMCVVMxHjAcBgNVBAoTFU1pY3Jvc29mdCBD
# b3Jwb3JhdGlvbjE0MDIGA1UEAxMrTWljcm9zb2Z0IElEIFZlcmlmaWVkIENvZGUg
# U2lnbmluZyBQQ0EgMjAyMTAeFw0yNjAzMjYxODExMjhaFw0zMTAzMjYxODExMjha
# MFoxCzAJBgNVBAYTAlVTMR4wHAYDVQQKExVNaWNyb3NvZnQgQ29ycG9yYXRpb24x
# KzApBgNVBAMTIk1pY3Jvc29mdCBJRCBWZXJpZmllZCBDUyBFT0MgQ0EgMDMwggIi
# MA0GCSqGSIb3DQEBAQUAA4ICDwAwggIKAoICAQDg9Ms9AqovDnMePvMOe+KybhCd
# 8+lokzYORlS3kBVXseecbyGwBcsenlm5bLtMGPjiIFLzBQF+ghlVV/U29q5GcdeE
# EBCHTTGhL2koIrLc4UrliMRcbv9mOMtR/l7/xAmv0Fx4BJHn1dHt37fvrBqXmKjK
# fGf5DpyO/+hnV7TEreMtS19iO+bjZ/9Hnpg3PCk0e7YSbRTFkx97FZwRWpC4s3Ne
# pRfRXQh/WMAj7JmsYeVZohi4TF5yW2JMrJZqwHcyzJZYtD2Hlno5ZEJkdiZcEaxH
# OobmwO06Z1J9c23ps9PGIhGaq1sKLEAz9Doc5rLkYWGteDrscKhAp2kIc/oYlH9I
# j6BkOqqgWINEkEtC8ZNG1Mak+h3o65aj0iQKmdxW7IZaHO5cuyoMi+KtYfXeIIg3
# sVIbS2EL8kUtsDGdEqNqAq/isqTi1jXqLe6iKp1ni1SPdvPW9G03CTsYF68b/yuI
# QRwbdoBCXemMNJCS0dorCRY4b2WAAy4ng7SANcEgrBgZf535+QfLU5hGzrKjIpbM
# abauWb5FKWUKkMsPcXFkXRWO4noKPm4KWlFypqOpbJ/KONVReIlxHQRegAOBzIhR
# B7gr9IDQ1sc2MgOgQ+xVGW4oq4HD0mfAiwiyLskZrkaQ7JoanYjBNcR9RS26YxAV
# bcBtLitFTzCIEg5ZdQIDAQABo4IB3DCCAdgwDgYDVR0PAQH/BAQDAgGGMBAGCSsG
# AQQBgjcVAQQDAgEAMB0GA1UdDgQWBBRrXqU0wwXFYkohWo6rc2Bi1KxjhTBUBgNV
# HSAETTBLMEkGBFUdIAAwQTA/BggrBgEFBQcCARYzaHR0cDovL3d3dy5taWNyb3Nv
# ZnQuY29tL3BraW9wcy9Eb2NzL1JlcG9zaXRvcnkuaHRtMBkGCSsGAQQBgjcUAgQM
# HgoAUwB1AGIAQwBBMBIGA1UdEwEB/wQIMAYBAf8CAQAwHwYDVR0jBBgwFoAU2UEp
# sA8PY2zvadf1zSmepEhqMOYwcAYDVR0fBGkwZzBloGOgYYZfaHR0cDovL3d3dy5t
# aWNyb3NvZnQuY29tL3BraW9wcy9jcmwvTWljcm9zb2Z0JTIwSUQlMjBWZXJpZmll
# ZCUyMENvZGUlMjBTaWduaW5nJTIwUENBJTIwMjAyMS5jcmwwfQYIKwYBBQUHAQEE
# cTBvMG0GCCsGAQUFBzAChmFodHRwOi8vd3d3Lm1pY3Jvc29mdC5jb20vcGtpb3Bz
# L2NlcnRzL01pY3Jvc29mdCUyMElEJTIwVmVyaWZpZWQlMjBDb2RlJTIwU2lnbmlu
# ZyUyMFBDQSUyMDIwMjEuY3J0MA0GCSqGSIb3DQEBDAUAA4ICAQBdbiI8zwXLX8gl
# JEh/8Q22UMCUhWBO46Z9FPhwOR3mdlqRVLkYOon/MczUwrjDhx3X99SPH5PSflkG
# oTvnO9ZWHM5YFVYpO7NYuB+mfVSGAGZwiGOASWk0i2B7vn9nElJJmoiXxugfH5Yd
# BsrUgTt0AFNXkzmqTgk+S1Hxb1u/0HCqEHVZPk2A/6eJXYbtpRM5Fcz00jisUl9B
# RZgSebODV85bBzOveqyC3f0PnHCxRJNhMb8xP/sB/VI7pf2rheSV7zqUSv8vn/fI
# MblXeaVIlpqoq8SP9BJMjE/CoVXJxnkZQRM1Fa7kN9yztvReOhxSgPgpZx/Xl/jk
# wyEFVJTBfBp3sTgfIc/pmqv2ehtakL2AEj78EmOPQohxJT3wyX+P78GA25tLpAvz
# j3RMMHd8z18ZuuVi+60MAzGpOASH1L8Nlr3fZRZnQO+pyye2DCvYmHaIfdUgYJqn
# 7noxxGVv89+RaETh1tgCDvwNpFCSG7vl5A4ako+2fx409r9TWjXC7Oif1IQ5ZJzB
# 4Rf8GvBiHYjvMmHpledp1FGRLdSRFVpC3/OKpZY6avIqZp7+8pP/WQP903DdgrvA
# T6W4xPOBxXPa4tGksN3SuqJaiFYHSNyeBufn8iseujW4IbBSbHD4BPqbF3qZ+7nG
# 9d/d/G2/Lx4kH9cCmBfmsZdSkHmukDCCB54wggWGoAMCAQICEzMAAAAHh6M0o3ul
# jhwAAAAAAAcwDQYJKoZIhvcNAQEMBQAwdzELMAkGA1UEBhMCVVMxHjAcBgNVBAoT
# FU1pY3Jvc29mdCBDb3Jwb3JhdGlvbjFIMEYGA1UEAxM/TWljcm9zb2Z0IElkZW50
# aXR5IFZlcmlmaWNhdGlvbiBSb290IENlcnRpZmljYXRlIEF1dGhvcml0eSAyMDIw
# MB4XDTIxMDQwMTIwMDUyMFoXDTM2MDQwMTIwMTUyMFowYzELMAkGA1UEBhMCVVMx
# HjAcBgNVBAoTFU1pY3Jvc29mdCBDb3Jwb3JhdGlvbjE0MDIGA1UEAxMrTWljcm9z
# b2Z0IElEIFZlcmlmaWVkIENvZGUgU2lnbmluZyBQQ0EgMjAyMTCCAiIwDQYJKoZI
# hvcNAQEBBQADggIPADCCAgoCggIBALLwwK8ZiCji3VR6TElsaQhVCbRS/3pK+MHr
# JSj3Zxd3KU3rlfL3qrZilYKJNqztA9OQacr1AwoNcHbKBLbsQAhBnIB34zxf52bD
# pIO3NJlfIaTE/xrweLoQ71lzCHkD7A4As1Bs076Iu+mA6cQzsYYH/Cbl1icwQ6C6
# 5rU4V9NQhNUwgrx9rGQ//h890Q8JdjLLw0nV+ayQ2Fbkd242o9kH82RZsH3HEyqj
# AB5a8+Ae2nPIPc8sZU6ZE7iRrRZywRmrKDp5+TcmJX9MRff241UaOBs4NmHOyke8
# oU1TYrkxh+YeHgfWo5tTgkoSMoayqoDpHOLJs+qG8Tvh8SnifW2Jj3+ii11TS8/F
# GngEaNAWrbyfNrC69oKpRQXY9bGH6jn9NEJv9weFxhTwyvx9OJLXmRGbAUXN1U9n
# f4lXezky6Uh/cgjkVd6CGUAf0K+Jw+GE/5VpIVbcNr9rNE50Sbmy/4RTCEGvOq3G
# hjITbCa4crCzTTHgYYjHs1NbOc6brH+eKpWLtr+bGecy9CrwQyx7S/BfYJ+ozst7
# +yZtG2wR461uckFu0t+gCwLdN0A6cFtSRtR8bvxVFyWwTtgMMFRuBa3vmUOTnfKL
# sLefRaQcVTgRnzeLzdpt32cdYKp+dhr2ogc+qM6K4CBI5/j4VFyC4QFeUP2YAidL
# tvpXRRo3AgMBAAGjggI1MIICMTAOBgNVHQ8BAf8EBAMCAYYwEAYJKwYBBAGCNxUB
# BAMCAQAwHQYDVR0OBBYEFNlBKbAPD2Ns72nX9c0pnqRIajDmMFQGA1UdIARNMEsw
# SQYEVR0gADBBMD8GCCsGAQUFBwIBFjNodHRwOi8vd3d3Lm1pY3Jvc29mdC5jb20v
# cGtpb3BzL0RvY3MvUmVwb3NpdG9yeS5odG0wGQYJKwYBBAGCNxQCBAweCgBTAHUA
# YgBDAEEwDwYDVR0TAQH/BAUwAwEB/zAfBgNVHSMEGDAWgBTIftJqhSobyhmYBAcn
# z1AQT2ioojCBhAYDVR0fBH0wezB5oHegdYZzaHR0cDovL3d3dy5taWNyb3NvZnQu
# Y29tL3BraW9wcy9jcmwvTWljcm9zb2Z0JTIwSWRlbnRpdHklMjBWZXJpZmljYXRp
# b24lMjBSb290JTIwQ2VydGlmaWNhdGUlMjBBdXRob3JpdHklMjAyMDIwLmNybDCB
# wwYIKwYBBQUHAQEEgbYwgbMwgYEGCCsGAQUFBzAChnVodHRwOi8vd3d3Lm1pY3Jv
# c29mdC5jb20vcGtpb3BzL2NlcnRzL01pY3Jvc29mdCUyMElkZW50aXR5JTIwVmVy
# aWZpY2F0aW9uJTIwUm9vdCUyMENlcnRpZmljYXRlJTIwQXV0aG9yaXR5JTIwMjAy
# MC5jcnQwLQYIKwYBBQUHMAGGIWh0dHA6Ly9vbmVvY3NwLm1pY3Jvc29mdC5jb20v
# b2NzcDANBgkqhkiG9w0BAQwFAAOCAgEAfyUqnv7Uq+rdZgrbVyNMul5skONbhls5
# fccPlmIbzi+OwVdPQ4H55v7VOInnmezQEeW4LqK0wja+fBznANbXLB0KrdMCbHQp
# bLvG6UA/Xv2pfpVIE1CRFfNF4XKO8XYEa3oW8oVH+KZHgIQRIwAbyFKQ9iyj4aOW
# eAzwk+f9E5StNp5T8FG7/VEURIVWArbAzPt9ThVN3w1fAZkF7+YU9kbq1bCR2YD+
# MtunSQ1Rft6XG7b4e0ejRA7mB2IoX5hNh3UEauY0byxNRG+fT2MCEhQl9g2i2fs6
# VOG19CNep7SquKaBjhWmirYyANb0RJSLWjinMLXNOAga10n8i9jqeprzSMU5ODmr
# MCJE12xS/NWShg/tuLjAsKP6SzYZ+1Ry358ZTFcx0FS/mx2vSoU8s8HRvy+rnXqy
# UJ9HBqS0DErVLjQwK8VtsBdekBmdTbQVoCgPCqr+PDPB3xajYnzevs7eidBsM71P
# INK2BoE2UfMwxCCX3mccFgx6UsQeRSdVVVNSyALQe6PT12418xon2iDGE81OGCre
# LzDcMAZnrUAx4XQLUz6ZTl65yPUiOh3k7Yww94lDf+8oG2oZmDh5O1Qe38E+M3vh
# KwmzIeoB1dVLlz4i3IpaDcR+iuGjH2TdaC1ZOmBXiCRKJLj4DT2uhJ04ji+tHD6n
# 58vhavFIrmcxghqUMIIakAIBATBxMFoxCzAJBgNVBAYTAlVTMR4wHAYDVQQKExVN
# aWNyb3NvZnQgQ29ycG9yYXRpb24xKzApBgNVBAMTIk1pY3Jvc29mdCBJRCBWZXJp
# ZmllZCBDUyBFT0MgQ0EgMDMCEzMADlCgHMDpGqhTOBMAAAAOUKAwDQYJYIZIAWUD
# BAIBBQCgXjAQBgorBgEEAYI3AgEMMQIwADAZBgkqhkiG9w0BCQMxDAYKKwYBBAGC
# NwIBBDAvBgkqhkiG9w0BCQQxIgQg8Kiamr0fDO3qfZB3plFVVfRr4gbf2WeaqStK
# KQ4dk/8wDQYJKoZIhvcNAQEBBQAEggGAPHHUyzB/tDCrGKPBhxYBHdVvSgTSyErP
# aRTkPlw3H9vlyes4zspKiEjj2yrmUJmPf+M9oBfpETJpwm8PnONIBj8mw+PCz9pY
# HxcF85/XruxeakIge5OQA0ultakJ2VYCJir2C3FXwmbki/63zgacuxdceRfoikZw
# nrZAp1pdu8y7oFx2pSNZf2KeZeDqfpu0W2g2ullg+Tc18YWiTpCcc4k2MNJ/WTYE
# lNBFCG/oKVMSlB2Yol+i9yWfA2o53DDKqSJEEIxndclQAdP2Ln/Z7lcAaKmHAO+p
# LnAaCxefmnx66ego5tsMK2PJU3BGiiv1UUKpbC79UfTYyEiYBZMQw10CUAlRtVBk
# GGjcItxwM9JbR71SxVdMCbQAUwgYn7P3lcgxXSMT/KREd+F1/BqnRW0OvoV7Rz98
# n6dNgveX5kJTRdI/yWVOjmss7eLGE7ZRjW/bgmYfBAh3lgAt4noZnKekBbx48HOO
# nMKx5tA1I+EJTAyJ7QXxn8oxtBzTdlp8oYIYFDCCGBAGCisGAQQBgjcDAwExghgA
# MIIX/AYJKoZIhvcNAQcCoIIX7TCCF+kCAQMxDzANBglghkgBZQMEAgEFADCCAWIG
# CyqGSIb3DQEJEAEEoIIBUQSCAU0wggFJAgEBBgorBgEEAYRZCgMBMDEwDQYJYIZI
# AWUDBAIBBQAEIJpCxyUZdSDCxe83O3L/8oNWFSoywSnB96Wu/hfmtkVnAgZrJPFd
# k5IYEzIwMjYxMjIzMTA1NzA2LjUwM1owBIACAfSggeGkgd4wgdsxCzAJBgNVBAYT
# AlVTMRMwEQYDVQQIEwpXYXNoaW5ndG9uMRAwDgYDVQQHEwdSZWRtb25kMR4wHAYD
# VQQKExVNaWNyb3NvZnQgQ29ycG9yYXRpb24xJTAjBgNVBAsTHE1pY3Jvc29mdCBB
# bWVyaWNhIE9wZXJhdGlvbnMxJzAlBgNVBAsTHm5TaGllbGQgVFNTIEVTTjo3ODAw
# LTA1RTAtRDk0NzE1MDMGA1UEAxMsTWljcm9zb2Z0IFB1YmxpYyBSU0EgVGltZSBT
# dGFtcGluZyBBdXRob3JpdHmggg8hMIIHgjCCBWqgAwIBAgITMwAAAAXlzw//Zi7J
# hwAAAAAABTANBgkqhkiG9w0BAQwFADB3MQswCQYDVQQGEwJVUzEeMBwGA1UEChMV
# TWljcm9zb2Z0IENvcnBvcmF0aW9uMUgwRgYDVQQDEz9NaWNyb3NvZnQgSWRlbnRp
# dHkgVmVyaWZpY2F0aW9uIFJvb3QgQ2VydGlmaWNhdGUgQXV0aG9yaXR5IDIwMjAw
# HhcNMjAxMTE5MjAzMjMxWhcNMzUxMTE5MjA0MjMxWjBhMQswCQYDVQQGEwJVUzEe
# MBwGA1UEChMVTWljcm9zb2Z0IENvcnBvcmF0aW9uMTIwMAYDVQQDEylNaWNyb3Nv
# ZnQgUHVibGljIFJTQSBUaW1lc3RhbXBpbmcgQ0EgMjAyMDCCAiIwDQYJKoZIhvcN
# AQEBBQADggIPADCCAgoCggIBAJ5851Jj/eDFnwV9Y7UGIqMcHtfnlzPREwW9ZUZH
# d5HBXXBvf7KrQ5cMSqFSHGqg2/qJhYqOQxwuEQXG8kB41wsDJP5d0zmLYKAY8Zxv
# 3lYkuLDsfMuIEqvGYOPURAH+Ybl4SJEESnt0MbPEoKdNihwM5xGv0rGofJ1qOYST
# Ncc55EbBT7uq3wx3mXhtVmtcCEr5ZKTkKKE1CxZvNPWdGWJUPC6e4uRfWHIhZcgC
# sJ+sozf5EeH5KrlFnxpjKKTavwfFP6XaGZGWUG8TZaiTogRoAlqcevbiqioUz1Yt
# 4FRK53P6ovnUfANjIgM9JDdJ4e0qiDRm5sOTiEQtBLGd9Vhd1MadxoGcHrRCsS5r
# O9yhv2fjJHrmlQ0EIXmp4DhDBieKUGR+eZ4CNE3ctW4uvSDQVeSp9h1SaPV8UWEf
# yTxgGjOsRpeexIveR1MPTVf7gt8hY64XNPO6iyUGsEgt8c2PxF87E+CO7A28TpjN
# q5eLiiunhKbq0XbjkNoU5JhtYUrlmAbpxRjb9tSreDdtACpm3rkpxp7AQndnI0Sh
# u/fk1/rE3oWsDqMX3jjv40e8KN5YsJBnczyWB4JyeeFMW3JBfdeAKhzohFe8U5w9
# WuvcP1E8cIxLoKSDzCCBOu0hWdjzKNu8Y5SwB1lt5dQhABYyzR3dxEO/T1K/BVF3
# rV69AgMBAAGjggIbMIICFzAOBgNVHQ8BAf8EBAMCAYYwEAYJKwYBBAGCNxUBBAMC
# AQAwHQYDVR0OBBYEFGtpKDo1L0hjQM972K9J6T7ZPdshMFQGA1UdIARNMEswSQYE
# VR0gADBBMD8GCCsGAQUFBwIBFjNodHRwOi8vd3d3Lm1pY3Jvc29mdC5jb20vcGtp
# b3BzL0RvY3MvUmVwb3NpdG9yeS5odG0wEwYDVR0lBAwwCgYIKwYBBQUHAwgwGQYJ
# KwYBBAGCNxQCBAweCgBTAHUAYgBDAEEwDwYDVR0TAQH/BAUwAwEB/zAfBgNVHSME
# GDAWgBTIftJqhSobyhmYBAcnz1AQT2ioojCBhAYDVR0fBH0wezB5oHegdYZzaHR0
# cDovL3d3dy5taWNyb3NvZnQuY29tL3BraW9wcy9jcmwvTWljcm9zb2Z0JTIwSWRl
# bnRpdHklMjBWZXJpZmljYXRpb24lMjBSb290JTIwQ2VydGlmaWNhdGUlMjBBdXRo
# b3JpdHklMjAyMDIwLmNybDCBlAYIKwYBBQUHAQEEgYcwgYQwgYEGCCsGAQUFBzAC
# hnVodHRwOi8vd3d3Lm1pY3Jvc29mdC5jb20vcGtpb3BzL2NlcnRzL01pY3Jvc29m
# dCUyMElkZW50aXR5JTIwVmVyaWZpY2F0aW9uJTIwUm9vdCUyMENlcnRpZmljYXRl
# JTIwQXV0aG9yaXR5JTIwMjAyMC5jcnQwDQYJKoZIhvcNAQEMBQADggIBAF+Idsd+
# bbVaFXXnTHho+k7h2ESZJRWluLE0Oa/pO+4ge/XEizXvhs0Y7+KVYyb4nHlugBes
# nFqBGEdC2IWmtKMyS1OWIviwpnK3aL5JedwzbeBF7POyg6IGG/XhhJ3UqWeWTO+C
# zb1c2NP5zyEh89F72u9UIw+IfvM9lzDmc2O2END7MPnrcjWdQnrLn1Ntday7JSyr
# DvBdmgbNnCKNZPmhzoa8PccOiQljjTW6GePe5sGFuRHzdFt8y+bN2neF7Zu8hTO1
# I64XNGqst8S+w+RUdie8fXC1jKu3m9KGIqF4aldrYBamyh3g4nJPj/LR2CBaLyD+
# 2BuGZCVmoNR/dSpRCxlot0i79dKOChmoONqbMI8m04uLaEHAv4qwKHQ1vBzbV/nG
# 89LDKbRSSvijmwJwxRxLLpMQ/u4xXxFfR4f/gksSkbJp7oqLwliDm/h+w0aJ/U5c
# cnYhYb7vPKNMN+SZDWycU5ODIRfyoGl59BsXR/HpRGtiJquOYGmvA/pk5vC1lcnb
# eMrcWD/26ozePQ/TWfNXKBOmkFpvPE8CH+EeGGWzqTCjdAsno2jzTeNSxlx3glDG
# Jgcdz5D/AAxw9Sdgq/+rY7jjgs7X6fqPTXPmaCAJKVHAP19oEjJIBwD1LyHbaEgB
# xFCogYSOiUIr0Xqcr1nJfiWG2GwYe6ZoAF1bMIIHlzCCBX+gAwIBAgITMwAAAF4u
# EW4cdpzvBQAAAAAAXjANBgkqhkiG9w0BAQwFADBhMQswCQYDVQQGEwJVUzEeMBwG
# A1UEChMVTWljcm9zb2Z0IENvcnBvcmF0aW9uMTIwMAYDVQQDEylNaWNyb3NvZnQg
# UHVibGljIFJTQSBUaW1lc3RhbXBpbmcgQ0EgMjAyMDAeFw0yNjA5MTcxODU3MjNa
# Fw0yNzA5MTQxODU3MjNaMIHbMQswCQYDVQQGEwJVUzETMBEGA1UECBMKV2FzaGlu
# Z3RvbjEQMA4GA1UEBxMHUmVkbW9uZDEeMBwGA1UEChMVTWljcm9zb2Z0IENvcnBv
# cmF0aW9uMSUwIwYDVQQLExxNaWNyb3NvZnQgQW1lcmljYSBPcGVyYXRpb25zMScw
# JQYDVQQLEx5uU2hpZWxkIFRTUyBFU046NzgwMC0wNUUwLUQ5NDcxNTAzBgNVBAMT
# LE1pY3Jvc29mdCBQdWJsaWMgUlNBIFRpbWUgU3RhbXBpbmcgQXV0aG9yaXR5MIIC
# IjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEA1gvOf5GJOt6tgiCImsal0qsT
# NpZZxdPZ0BgboTfVpGX4ciReP1lrOqGv3R6XiKgHqxckp2pqnNRJ6/emfINX3idx
# iueutOYRMa6Geywf+XhIfuDbLOBvWivVAwJgqXq9exjpo4PnjaF0SrAaKu+ECf5k
# L/i0h5pOWIQIHCI3XJVf835ZChkmLvuAvIQ4OalAHaFYrKF8PNmqmc4Lfr6MY0t1
# BcKCtTkuVIlKP6VMjJ8d2vuVZnIT3FaTLJQizcABC1OAb3ZR8MPQACDYfgUOuV+5
# V796DMO7ySpL4OVoMdVcH7mGP5LU+cY4b0OXBUlWRRQDw6F1DuLjFIkrwgOtnUqw
# LmVePfmd9XyVr3JNArx2YUOVhg51wZ0KJml1fsnsfFkhlqo/hx2NCfzvO/2n7Ifl
# uieMVTmlAiIn1mFLZ0Rgdgw9YknK7zPdeWIv8N0GBmK8d4yn05XopzMnAfSt7xXV
# ejk2atcXdGtVBi0IoJHNr/aJ65G3Q9iSWhoxqfMwbprR31qHGEO2ITXVpCFeuWX9
# 1pmYeEGJ5Jwz3t5hPh76TQresBX3od9TqxW0ZeKnku8ndzv48EMyQlh9CX/L+loz
# meFb3BIQgBPyBh0Y9GorOiVh1qb0a+y3xeYdeRBuXq5RswLHADdTYJ4328iHkq9q
# X7t0FmxDjouziOGmQGUCAwEAAaOCAcswggHHMB0GA1UdDgQWBBSQn4797VyQVkhb
# Kvv62rAV6ylG7jAfBgNVHSMEGDAWgBRraSg6NS9IY0DPe9ivSek+2T3bITBsBgNV
# HR8EZTBjMGGgX6BdhltodHRwOi8vd3d3Lm1pY3Jvc29mdC5jb20vcGtpb3BzL2Ny
# bC9NaWNyb3NvZnQlMjBQdWJsaWMlMjBSU0ElMjBUaW1lc3RhbXBpbmclMjBDQSUy
# MDIwMjAuY3JsMHkGCCsGAQUFBwEBBG0wazBpBggrBgEFBQcwAoZdaHR0cDovL3d3
# dy5taWNyb3NvZnQuY29tL3BraW9wcy9jZXJ0cy9NaWNyb3NvZnQlMjBQdWJsaWMl
# MjBSU0ElMjBUaW1lc3RhbXBpbmclMjBDQSUyMDIwMjAuY3J0MAwGA1UdEwEB/wQC
# MAAwFgYDVR0lAQH/BAwwCgYIKwYBBQUHAwgwDgYDVR0PAQH/BAQDAgeAMGYGA1Ud
# IARfMF0wUQYMKwYBBAGCN0yDfQEBMEEwPwYIKwYBBQUHAgEWM2h0dHA6Ly93d3cu
# bWljcm9zb2Z0LmNvbS9wa2lvcHMvRG9jcy9SZXBvc2l0b3J5Lmh0bTAIBgZngQwB
# BAIwDQYJKoZIhvcNAQEMBQADggIBAEW79lPhy+PiUzaKdluIb+ZnLCWQ+h0AoCTe
# h+n+4F78DPqCYIArlLet6k2O0e35wmkYZPVYMgmSsLQeHNyBNRHEFaIe7Aut0CvA
# +UipCAcY1XQq7pjVSOyq5cEy5Pl9NVq+nCqEM6AN00OnGJu+w3gi5joBLYGG0lCj
# nLbc6KzpFTPN3JRsR0OqXxDy4b4qOQ8df2YGB1yzMfYYKO87kY40T5KlUUNQL9CJ
# KPQto93WYQ8EFhI+hqHq7G9y9NwF/7BjizZu7bhbJoX4C9ybfA/sIjfCSBhulWYg
# 0zsEfRzug5MyWb/lZlc1+V6FuA8PifWDqU15Mi18URV/uPtpb+R6jMbvOgG871Hc
# RZjpsln52amTLf/U526cRCxp5Meyjgw01DQ4NYE14od3w8RYR6KE3hbG585OW70n
# mW5RDwc7UWZV0KUvTv7ppgNZn5E5OyyDO/hA16DcnfGvVJ1Hs6i7eXoIIUvgAfqJ
# OSM3UXBH2rrskV+arneJqIRYnsGjdcKmhMz5ZpA8yOLEkDhfHX4bq7ToR6lM2Lpk
# mOLc5b0oHahBl1aippN69lGno6jINvbE+FC0pH0gOu22wMfpbQTSVbufWyKGy9EA
# jDfPK/p/DwPsbGaQ/RVa2RILLNcFtpHRFhccSBSCdVjBdTABr5hy51fHAn7XomWu
# ecLu9IMDMYIHRjCCB0ICAQEweDBhMQswCQYDVQQGEwJVUzEeMBwGA1UEChMVTWlj
# cm9zb2Z0IENvcnBvcmF0aW9uMTIwMAYDVQQDEylNaWNyb3NvZnQgUHVibGljIFJT
# QSBUaW1lc3RhbXBpbmcgQ0EgMjAyMAITMwAAAF4uEW4cdpzvBQAAAAAAXjANBglg
# hkgBZQMEAgEFAKCCBJ8wEQYLKoZIhvcNAQkQAg8xAgUAMBoGCSqGSIb3DQEJAzEN
# BgsqhkiG9w0BCRABBDAcBgkqhkiG9w0BCQUxDxcNMjYxMjIzMTA1NzA2WjAvBgkq
# hkiG9w0BCQQxIgQgZ2VULSpLXCjzKUXMXPOC8ne9hYn0EIedTOWlcTgAoTkwgbkG
# CyqGSIb3DQEJEAIvMYGpMIGmMIGjMIGgBCDZ9WbMO4dGDK2ZdHltUvszCHQIaqqi
# z7eQNuZeUFfuozB8MGWkYzBhMQswCQYDVQQGEwJVUzEeMBwGA1UEChMVTWljcm9z
# b2Z0IENvcnBvcmF0aW9uMTIwMAYDVQQDEylNaWNyb3NvZnQgUHVibGljIFJTQSBU
# aW1lc3RhbXBpbmcgQ0EgMjAyMAITMwAAAF4uEW4cdpzvBQAAAAAAXjCCA2EGCyqG
# SIb3DQEJEAISMYIDUDCCA0yhggNIMIIDRDCCAiwCAQEwggEJoYHhpIHeMIHbMQsw
# CQYDVQQGEwJVUzETMBEGA1UECBMKV2FzaGluZ3RvbjEQMA4GA1UEBxMHUmVkbW9u
# ZDEeMBwGA1UEChMVTWljcm9zb2Z0IENvcnBvcmF0aW9uMSUwIwYDVQQLExxNaWNy
# b3NvZnQgQW1lcmljYSBPcGVyYXRpb25zMScwJQYDVQQLEx5uU2hpZWxkIFRTUyBF
# U046NzgwMC0wNUUwLUQ5NDcxNTAzBgNVBAMTLE1pY3Jvc29mdCBQdWJsaWMgUlNB
# IFRpbWUgU3RhbXBpbmcgQXV0aG9yaXR5oiMKAQEwBwYFKw4DAhoDFQDerh3ZsDx8
# cNiNdj8L5q428f/oBaBnMGWkYzBhMQswCQYDVQQGEwJVUzEeMBwGA1UEChMVTWlj
# cm9zb2Z0IENvcnBvcmF0aW9uMTIwMAYDVQQDEylNaWNyb3NvZnQgUHVibGljIFJT
# QSBUaW1lc3RhbXBpbmcgQ0EgMjAyMDANBgkqhkiG9w0BAQsFAAIFAO7WB04wIhgP
# MjAyNjEyMjMwODM5NDJaGA8yMDI2MTIyNDA4Mzk0MlowdzA9BgorBgEEAYRZCgQB
# MS8wLTAKAgUA7tYHTgIBADAKAgEAAgIU5wIB/zAHAgEAAgISOzAKAgUA7tdYzgIB
# ADA2BgorBgEEAYRZCgQCMSgwJjAMBgorBgEEAYRZCgMCoAowCAIBAAIDB6EgoQow
# CAIBAAIDAYagMA0GCSqGSIb3DQEBCwUAA4IBAQAWepi2pPR1D+LVWIj2fLJ+XimQ
# UmUKUwzaWYG44PAyz0LhaPxDA8MyMlDd/FL45Bu3gdUG3A8IghZUtFYhDOhiof8K
# fZZsfSacrIHgpaKZ+cSXVk7BLfoEigXirx+3h/ot6nZ616VB2clPqeGVMCKOPEo6
# kciXsskbFlrbVhw9DKiw1anSQzyVlhO0/3W70G0Fuk2z69yGTzdCPgsTKyJqj5k9
# ICHOUWd8gnmHpP/MWUy0xk80Kz09YWFYBrHCgjRy/xe84eQb/kSs62YFsRt/mTqK
# i7yEQ9ryvl14aBePgBZWhBg9OqQ7y4DAHipdGQAijZ2d4JczveJtb8TWbQ7gMA0G
# CSqGSIb3DQEBAQUABIICAIkCwYx48Xw/XgRA9n37Pt1PE/JLgTS/nrpZTRoKa/5v
# A0GJ2xV4BAqBIIIpOXZ7n3ixu4mrMdznaYTiEBE3E9CGuc0wKSx+/9XBy//8Yj9N
# f90fr42QxhBBCmYr6zvrH8mvJn7J9vaottW0Rwz2ddYAO5JR6LUEY0D+K15OslI9
# NCL8krU8XnsbSrFbLjpkLNX0U/61t6OWYwAvqnK6GvAZeU0q7yDpbbhClA1T0Sb7
# 2WuEYTfpwpeY0mwHBV+r/a0u58ku8g92Lhu8oEVGRU5AemUaUC2tfGPugpI3Obj4
# 5XFYKHSz4HQrlFTvcdT22YUjF1DfX3vAWIQ+LZjU4t3zDaGR/GpXIKw8hL4A+nm9
# G0+4nlNAcCGVhelGdn000BgO6xWg87IJjTdpsR0U/1F+sU1MksTXxT5Iq3H22Mjf
# AbqwBnAptlEvKs6DDAHFXQJyP0IRquFnjT2XNoi8BmMA21Wcu6hay17AN56oxfJl
# nizaeFbnFiPzf3W/WscogiyUI837VpE3gMeB4H2i8Rl7hmodunNUMI7xkYxS+AUW
# ETqaXjXttsogRQCupZg/ouYY1W8rYPSHCx4uxAdITvpTjHIaOAZqUJQSCdM7mlL4
# 1A4YXwyu4nSwlOYPjMq14iY1HJu1FsFnLPZ/NUIPo6uGijkaYY0yEq56QjMgAUvA
# SIG # End signature block

