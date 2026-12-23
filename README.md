# Windows Fix Studio

[![PowerShell 5.1 & 7.x](https://img.shields.io/badge/PowerShell-5.1%20%7C%207.x-5391FE?style=flat-square&logo=powershell&logoColor=white)](https://github.com/2civics/Windows-Fix-Studio)
[![PowerShell Gallery](https://img.shields.io/powershellgallery/v/WindowsFixStudio?style=flat-square&label=PSGallery&color=0078D4)](https://www.powershellgallery.com/packages/WindowsFixStudio/)
[![Zero Dependencies](https://img.shields.io/badge/Dependencies-None-10B981?style=flat-square)](#requirements)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)


A clean desktop app built in PowerShell for Windows 10 and Windows 11 that lets you check your PC's health, run automated system repairs, and execute 58 common Windows troubleshooting commands without memorizing syntax or digging through old admin tools.

- **GitHub Repository:** https://github.com/2civics/Windows-Fix-Studio
- **PowerShell Gallery:** https://www.powershellgallery.com/packages/WindowsFixStudio/

---

<img width="1240" height="820" alt="Screenshot 2026-12-08 060643" src="https://github.com/user-attachments/assets/ba6bb4bd-329a-4619-b409-6eb85f65f3e7" />

---

## Features

- **System Overview & Health Snapshot:** View live CPU and RAM usage, free space on your system drive, network and internet latency, Microsoft Defender status, pending reboot flags, hardware details, and uptime on one screen.
- **Automated DISM & SFC Repair Pipeline:** Runs a smart 3-step repair sequence with a live timer, progress bars, and automatic restart detection:
  1. Checks Windows Component Store health (`DISM /ScanHealth`) and only runs `/RestoreHealth` if corruption is actually found.
  2. Scans and repairs protected Windows system files (`sfc /scannow`).
  3. Checks for reclaimable update files (`DISM /AnalyzeComponentStore`) and only runs `/StartComponentCleanup` if Windows recommends it.
- **58 Windows Fix Commands Across 8 Categories:** Search by keyword or filter by category across **System Repair**, **Network**, **Wi-Fi & Firewall**, **Disk & Files**, **Users & Tools**, **Boot & Recovery**, **Updates & Security**, and **PowerShell Admin**.
- **Smart Input Pop-Ups:** Commands that need parameters give you dropdowns populated from your PC (local drives, saved Wi-Fi networks, local user accounts) and native Windows folder pickers, plus a live preview of the exact command before it runs.
- **Light, Dark & Auto Themes:** Automatically follows your Windows Light/Dark mode and system accent color (with Mica transparency on Windows 11), or lets you force Light or Dark mode from the top bar.
- **Live Output Console:** View timestamped output from every command you run and copy or save logs as `.log` or `.txt` files.
- **Zero External Dependencies:** Single-file script compatible with both Windows PowerShell 5.1 and PowerShell 7.x.

---

## Release Notes

### What's New in v1.0.2

- **Code signing:** Now signed with Microsoft Azure Artifact Signing (Authenticode).
- **No functional changes:** Same code and behavior as the previous version—this patch bump is strictly to ship the signed release.

### v1.0.1 Bug Fixes

- **Cleaner category buttons:** Category names and command counts now stay neatly separated instead of overlapping on smaller screens.
- **Smoother window resizing:** Longer category names now cleanly shorten with "..." when the window is narrowed.
- **Fixed "&" display typo:** Corrected **7. Updates & Security** so it displays "&" instead of `&amp;`.

### v1.0.0 (Initial Release)

- Clean Windows 10 and 11 desktop interface with Light, Dark, and Auto theme support.
- Automated DISM and SFC system repair with live progress, a timer, and restart detection.
- Searchable list of 58 Windows repair, network, disk, and recovery commands across 8 categories, complete with dropdowns and folder pickers for drives, saved Wi-Fi networks, local users, and folders.
- Back and Forward navigation (top buttons, Alt+Left/Right, or mouse side buttons), plus Previous and Next buttons to step through commands inside pop-up windows.
- Live output console with one-click copy and log file saving.

---

## Requirements

- **OS:** Windows 10 or Windows 11
- **PowerShell:** Windows PowerShell 5.1 (built into Windows) or PowerShell 7.x
- **Privileges:** Administrator rights (the script automatically requests UAC elevation and hides the background console window on launch)

---

## Installation

### Option 1: Install from PowerShell Gallery (Recommended)

Open PowerShell and run:

```powershell
Install-Script -Name WindowsFixStudio -Scope CurrentUser
```

Once installed, launch it anytime by typing:

```powershell
WindowsFixStudio
```

To update to a newer version later:

```powershell
Update-Script -Name WindowsFixStudio
```

### Option 2: Download from GitHub

1. Go to https://github.com/2civics/Windows-Fix-Studio and download `WindowsFixStudio.ps1` (or clone the repository).
2. Right-click `WindowsFixStudio.ps1` and select **Run with PowerShell**, or run it from a PowerShell terminal:

```powershell
.\WindowsFixStudio.ps1
```
## Installation (Windows Installer & Executable)

Download the latest Windows installer (`*-Setup-*.exe`) from the **[Latest Release](https://github.com/2civics/Windows-Fix-Studio/releases/latest)** page.

- **Native `.exe` launcher:** Installs a standard Windows executable with Start Menu (and optional Desktop) shortcuts—no manual script execution required.
- **Automatic PowerShell 7.x setup:** Requires **PowerShell 7.x**. If it isn't installed on your PC, the installer will prompt to download and install it for you automatically (via `winget` or the official PowerShell GitHub release).
- **Open-source transparency:** The installer also places the original `.ps1` source script (along with `LICENSE` and `README.md`) inside the installation directory (`%LOCALAPPDATA%\Programs\<AppName>`), so you can inspect, audit, or run the script directly anytime.
---

## Creating a Desktop Shortcut

Because this script requests Administrator access and runs a graphical window, creating a desktop shortcut saves you from opening a terminal every time.

### Option 1: Use PowerShell Desktop Shortcut Creator (Recommended)

If you want a quick GUI way to turn this (or any `.ps1` script) into a proper Windows desktop shortcut with a hidden console window and custom icon, use my companion tool:

- **PowerShell Desktop Shortcut Creator:** https://github.com/2civics/PowerShell-Desktop-Shortcut-Creator

### Option 2: Create a Shortcut via PowerShell

If you installed the script from the PowerShell Gallery, run these commands in PowerShell to place a **Windows Fix Studio** shortcut directly on your Desktop:

```powershell
$ScriptPath = Join-Path (Get-InstalledScript -Name WindowsFixStudio).InstalledLocation "WindowsFixStudio.ps1"
$DesktopPath = [Environment]::GetFolderPath("Desktop")
$WshShell = New-Object -ComObject WScript.Shell
$Shortcut = $WshShell.CreateShortcut("$DesktopPath\Windows Fix Studio.lnk")
$Shortcut.TargetPath = "powershell.exe"
$Shortcut.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$ScriptPath`""
$Shortcut.WorkingDirectory = Split-Path $ScriptPath
$Shortcut.Description = "Windows Fix & Diagnostic Studio"
$Shortcut.IconLocation = "powershell.exe,0"
$Shortcut.Save()
```

*(If you downloaded `WindowsFixStudio.ps1` manually instead of using `Install-Script`, replace the first line with `$ScriptPath = "C:\Path\To\WindowsFixStudio.ps1"`.)*

---

## Command-Line Switches

You can pass optional parameters when launching the script from a terminal or inside a shortcut's target arguments:

| Switch | Values | Description |
| :--- | :--- | :--- |
| `-Theme` | `Auto`, `Light`, `Dark` | Sets the starting color theme. Defaults to `Auto` (matches your Windows system theme). |
| `-AutoStartPipeline` | Switch (`$true` / `$false`) | Opens straight to the **DISM & SFC Pipeline** tab and starts system maintenance immediately on launch. |
| `-HiddenHost` | Switch (Internal) | Used automatically when the script relaunches itself as Administrator to hide the background console window. You do not need to pass this manually. |

### Examples

```powershell
# Launch in Dark mode
WindowsFixStudio -Theme Dark

# Launch and immediately start the DISM & SFC repair pipeline
WindowsFixStudio -AutoStartPipeline
```

---

## Keyboard & Mouse Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `Ctrl + F` | Jumps directly to the **Fix Commands** view and focuses the search box. |
| `Alt + Left Arrow` or **Mouse Back** | Goes back to the previous tab or command category (or closes an open pop-up). |
| `Alt + Right Arrow` or **Mouse Forward** | Goes forward in your navigation history. |
| `Esc` | Closes the active command pop-up window. |

---

## Tips & Tricks

- **Step Through Commands Without Closing Pop-Ups:** When you open a command configuration window, use the `<` and `>` arrow buttons in the top-right corner of the pop-up to step through the previous and next commands in your current filter or search results.
- **Copy Commands Without Running Them:** Every command card—and every pop-up preview box—has a **Copy** button if you just want to paste a command into your own terminal or script.
- **Smart Drive Optimization:** Command `#23` (**Defragment / Optimize Drive**) automatically checks whether the drive you pick is an SSD or a hard drive, running `Optimize-Volume -ReTrim` for SSDs and `Optimize-Volume -Defrag` for HDDs.
- **Automatic PowerShell 7 Compatibility:** Command `#50` (**Latest 20 System Event Logs**) automatically switches from `Get-EventLog` (PowerShell 5.1) to `Get-WinEvent` when you run the studio in PowerShell 7.x.
- **One-Click Maintenance Shortcut:** Duplicate your desktop shortcut and add `-AutoStartPipeline` to the end of its Target arguments if you want a dedicated shortcut that runs DISM and SFC maintenance right away.

---

## Troubleshooting

- **"Running scripts is disabled on this system" error:**
  Windows blocks local `.ps1` scripts by default on some PCs. Run this once in PowerShell to allow scripts you download or install:
  ```powershell
  Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
  ```
- **Script warns that it must be saved as a `.ps1` file:**
  If you pasted the code into PowerShell ISE or an unsaved VS Code tab, save it to disk as `WindowsFixStudio.ps1` first so it can relaunch itself with Administrator privileges.
- **`bootrec` commands say they are unavailable in live Windows:**
  Commands `#38` through `#41` (`bootrec /fixmbr`, `/fixboot`, `/scanos`, `/rebuildbcd`) only exist offline inside the **Windows Recovery Environment (WinRE)** when your PC fails to boot. Inside the pop-up, you can either copy the command for WinRE use or click **Run `reagentc /info`** to verify that your Windows Recovery Environment is enabled.
- **Mica transparency effect isn't visible:**
  Mica requires Windows 11 with **Transparency effects** turned on under **Settings > Personalization > Colors**. On Windows 10 or when transparency is disabled, the app automatically switches to clean solid Light and Dark surfaces.
- **App fails to start or closes immediately:**
  Check `%TEMP%\WindowsFixStudio-Error.log` for the exact PowerShell error message and stack trace.

---

## License

Licensed under the [MIT License](LICENSE) — Copyright (c) 2026 Danny Wareham (`waresoft` / `2civics`).