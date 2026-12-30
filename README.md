# Pete's Repair

Pete's Repair is a Windows PowerShell 5.1 repair script. It replaces the earlier `Generic Repair 4.2.4` batch file.

WSL is not required. The script runs in Windows PowerShell, which is included with Windows. Double-click `GenericRepair.cmd`, or start the `.ps1` file from PowerShell, and accept the administrator prompt.

Copy the script before you run it. After a completed run, the script schedules a disk check, restarts the computer in 15 seconds, and deletes `GenericRepair.ps1` and `GenericRepair.cmd`. Logs and reports stay in `C:\ProgramData\GenericRepair`.

## Modes

If you start the script with no mode, it asks you to choose one.

| Mode | What it does |
| --- | --- |
| Repair | Disk Cleanup, print spooler cleanup, Windows Update cache reset, DISM, and SFC |
| Full | Repair, plus caches for every profile, browser caches, and a diagnostics report |
| Toolkit | Full, plus component-store cleanup, network reset, WMI check, Store app repair, Search rebuild, Group Policy refresh, and browser cookie and session removal |

Every mode ends the same way:

1. Schedule `chkdsk /f /r` on the system drive. A surface scan can take a long time on a large disk.
2. Restart in 15 seconds.
3. Delete the script.

## What each mode changes

Repair follows the original batch flow and fixes the parts that failed quietly:

- Disk Cleanup flags are set only on cleanup handlers that exist on that PC, and the script waits for Disk Cleanup to finish.
- The print spooler queue is cleared, and the spooler is started again.
- BITS, Windows Update, Cryptographic Services, and Delivery Optimization are stopped. `SoftwareDistribution` and `catroot2` are renamed, then the services are started again.
- DISM checks and restores the component store, then SFC scans system files.
- A startup task starts a Windows Update scan with a method that works on current Windows.
- The run writes a log. A restore point is created when System Restore can create one.

Full adds:

- Temp files, Windows caches, thumbnails, crash dumps, and shader caches for every real profile, including profiles that are not under `C:\Users`
- Browser cache folders for Edge, Chrome, Brave, Chromium, Vivaldi, Opera, and Firefox
- `C:\Windows\Temp`, Delivery Optimization cache, and Windows Error Reporting leftovers
- A diagnostics report with free space, pending restart state, step results, and recent disk, file-system, bugcheck, and Windows Update events

Browser cleanup leaves bookmarks, passwords, history, and downloads in place. Locked files, such as a cache held by an open browser, are skipped and counted in the log.

Toolkit adds repairs that change more of the PC:

- DISM component-store analysis and cleanup
- Winsock reset, TCP/IP reset, and DNS flush
- WMI repository verification, with salvage only if the repository is inconsistent
- Re-registration of installed Microsoft Store apps
- Windows Search index rebuild
- `gpupdate /force`
- Browser cookies and saved sessions, which signs those browsers out of websites

`DISM /ResetBase` stays off unless you pass `-ResetBase`. ResetBase prevents uninstalling updates that are already installed.

## Run it

```bat
GenericRepair.cmd
```

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\GenericRepair.ps1
```

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\GenericRepair.ps1 -Mode Full -Unattended
```

Optional switches:

- `-Mode Repair`, `-Mode Full`, or `-Mode Toolkit`
- `-Unattended` runs without the mode menu. `-Mode` is required.
- `-ClearSignInData` removes cookies and saved sessions outside Toolkit.
- `-ResetBase` runs DISM `/ResetBase`.
- `-WhatIf` shows the planned actions and leaves the script, the disk check, and the restart unchanged.

## Where results are kept

- Logs: `C:\ProgramData\GenericRepair\Logs`
- Reports: `C:\ProgramData\GenericRepair\Reports`
- Startup scan helper: `C:\ProgramData\GenericRepair\Start-WindowsUpdateScan.ps1`

The startup scan task is named `Generic Repair - Check for Windows Updates at Startup`. It stays registered after the script deletes itself.

## Requirements

- Windows with Windows PowerShell 5.1
- Administrator rights, requested by the script if needed
- Enough free disk space for DISM and the later `chkdsk /f /r` restart

PowerShell 7 is not required.
