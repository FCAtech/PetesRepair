# Pete's Repair

Copyright (c) 2026 Harold Neel

Pete's Repair is a single Windows PowerShell 5.1 script, `PetesRepair.ps1`. It cleans and repairs a Windows PC, writes a detailed log and a black-and-blue `results.html` report, and checks again after the restart for Windows updates that failed. A completed run then schedules a disk check, restarts the computer, and deletes the script unless a switch says otherwise.

Copy the script before you run it. The default ending deletes the copy that ran.

## Requirements

- Windows, running in Windows PowerShell 5.1
- Administrator rights. The script relaunches itself and shows the UAC prompt when the current process is not elevated.
- Enough free space for DISM and the disk check. The script warns when the system drive has less than 10 GB free.

Help can run without administrator rights. Every repair run elevates first.

## Before you run it

- Save open work. The default ending restarts the computer.
- Expect the restart to take a while when `chkdsk /f /r` runs. The `/r` surface scan can take a long time on a large or slow disk.
- Toolkit mode, and `-ClearSignInData`, remove browser cookies and saved sessions. Sites will ask you to sign in again.
- `-ResetBase` runs DISM `/ResetBase`. After that, updates that are already installed can no longer be uninstalled.
- A restore point is created first unless `-SkipRestorePoint` is set. Restore-point creation can fail when System Protection is off.

## Run it

Start the script from PowerShell. Windows often opens a `.ps1` file in an editor when the file is double-clicked.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1
```

With no mode switch, the script shows a black-and-blue menu. Choose Repair, Full, or Toolkit. The menu can then change settings that were not passed as switches.

Pass a mode switch to skip the menu and use the defaults for settings that were not passed:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Repair
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Full
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Toolkit
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Help
```

Use only one of `-Repair`, `-Full`, and `-Toolkit`. `-Help` and `-?` print the switch list and exit.

`-WhatIf` shows the planned actions. It does not change the PC, restart, or delete the script.

## Modes

| Mode | What it does |
| --- | --- |
| Repair | Startup update-scan task, Disk Cleanup, print spooler cleanup, Windows Update cache reset, a second Disk Cleanup pass, DISM, and SFC |
| Full | Everything in Repair, plus caches for every profile and browser caches |
| Toolkit | Everything in Full, plus component-store cleanup, Microsoft Store app repair, Windows Search rebuild, WMI check, Group Policy refresh, network reset, and browser cookie and session removal |

Every mode can also search, download, and install Windows updates, unless `-SkipWindowsUpdate` is set. Driver updates are included only with `-IncludeDriverUpdates`. Every mode writes the HTML report.

### Repair

1. Registers the startup task `Pete's Repair - Check for Windows Updates at Startup`.
2. Runs Disk Cleanup for temporary files, the Recycle Bin, thumbnails, memory dumps, previous installations, and similar handlers.
3. Stops the print spooler, clears queued spool files, and starts the spooler again.
4. Stops the update services, renames `SoftwareDistribution` and `catroot2`, starts the services again, and removes the renamed folders.
5. Runs Disk Cleanup again for update cleanup and temporary files.
6. Runs `DISM /Online /Cleanup-Image /CheckHealth` and `/RestoreHealth`.
7. Runs `sfc /scannow`.

### Full

Full mode does the Repair steps, then clears profile and browser caches for the profiles in Profile List. Service profiles get the profile-cache cleanup. Browser cleanup covers Chrome, Edge, Brave, Chromium, Vivaldi, Opera, Opera GX, and Firefox. Cookies and saved sessions stay in place unless Toolkit mode or `-ClearSignInData` is used.

### Toolkit

Toolkit mode does the Full steps, then:

- Analyzes and cleans the component store. `-ResetBase` adds DISM `/ResetBase`.
- Re-registers installed Microsoft Store apps.
- Removes the Windows Search index so Windows rebuilds it.
- Verifies the WMI repository and salvages it when verification reports that it is inconsistent.
- Runs `gpupdate /force`.
- Resets Winsock and TCP/IP and flushes DNS. The restart finishes the network reset.
- Removes browser cookies and saved sessions.

## What a run does

1. Shows the banner and, unless a mode switch was passed, the menu.
2. Records Windows, free space, pending-restart state, and physical disk health.
3. Creates a restore point named `Before Pete's Repair`.
4. Runs the selected mode.
5. Searches, downloads, and installs Windows updates.
6. Writes the log and `results.html`.
7. Schedules the failed-update check and, by default, opens the report at the next logon.
8. Schedules `chkdsk /f /r` on the system drive.
9. Restarts after 15 seconds.
10. Deletes the script if the report was written.

A step that fails is recorded and the run continues. The script exits with code 1 when any recorded step failed.

## Results

| File | Location |
| --- | --- |
| `results.html` | Logged-on user's desktop, or `-DesktopDirectory` |
| `PetesRepair-log.txt` | Same folder as the desktop report |
| `failed-updates.txt` | Same folder, when updates were installed and then checked |
| Timestamped HTML report and log copy | `C:\ProgramData\PetesRepair\Reports` |
| Run log and transcript | `C:\ProgramData\PetesRepair\Logs` |

The report lists Disk Cleanup space, direct-delete space, cleanup by profile, total space cleaned, Windows updates found, downloaded, and installed, step results, locked files, errors, and recent disk, file-system, bugcheck, and Windows Update events. The CSS is inside the HTML file.

`-ResultsFileName` changes the desktop report name. `-LogDirectory` and `-ReportDirectory` change the ProgramData folders.

## After the restart

Some updates only finish, or only fail, after Windows restarts. When updates were installed and the computer is going to restart, Pete's Repair writes `C:\ProgramData\PetesRepair\Check-FailedUpdates.ps1` and a manifest of the updates from that run.

At the next logon, the task `Pete's Repair - Open Results` runs that checker. The checker reads Windows Update history and writes each failed KB on its own line in `results.html` and in `failed-updates.txt`. If an update has no KB number, the checker writes the update title. If none failed, both files say that no Windows updates failed. The task then opens the desktop report, unless `-SkipOpenReportOnLogon` is set.

If `-SkipReboot` is set, the same check runs before the script exits, because there will be no restart to wait for.

If Windows Update history cannot be read, the checker falls back to the install result recorded during the repair.

The startup task `Pete's Repair - Check for Windows Updates at Startup` stays registered and starts a Windows Update scan as SYSTEM. The older task `Check and Install Windows Updates on Reboot` is removed when that startup task is replaced.

## Switches

| Switch | What it does |
| --- | --- |
| `-Help`, `-?` | Show help and exit |
| `-Repair` | Run Repair mode and skip the menu |
| `-Full` | Run Full mode and skip the menu |
| `-Toolkit` | Run Toolkit mode and skip the menu |
| `-ResetBase` | Run DISM `/ResetBase`. Installed updates can no longer be uninstalled |
| `-ClearSignInData` | Remove browser cookies and saved sessions even when the mode is not Toolkit |
| `-IncludeDriverUpdates` | Include driver updates in the download and install pass |
| `-LogDirectory <path>` | Folder for the run log and transcript. Default: `C:\ProgramData\PetesRepair\Logs` |
| `-ReportDirectory <path>` | Folder for the timestamped report and log copy. Default: `C:\ProgramData\PetesRepair\Reports` |
| `-DesktopDirectory <path>` | Folder for the desktop report and log. Default: the logged-on user's desktop |
| `-ResultsFileName <name>` | Desktop report file name. Default: `results.html` |
| `-StartupPauseSeconds <n>` | Seconds to show the banner. Default: 5. Use 0 to skip the pause |
| `-RebootDelaySeconds <n>` | Seconds before the restart. Default: 15 |
| `-SkipReboot` | Do not restart when the run finishes |
| `-SkipChkdsk` | Do not schedule a disk check |
| `-ChkdskFixOnly` | Schedule `chkdsk /f` without the `/r` surface scan |
| `-KeepScript` | Leave this script on disk after the run |
| `-SkipRestorePoint` | Do not create a restore point |
| `-SkipDiskCleanup` | Skip Disk Cleanup |
| `-SkipSpooler` | Skip print spooler cleanup |
| `-SkipUpdateReset` | Skip the Windows Update cache reset |
| `-SkipDism` | Skip DISM CheckHealth and RestoreHealth |
| `-SkipSfc` | Skip `sfc /scannow` |
| `-SkipProfileCleanup` | Skip profile cache cleanup |
| `-SkipBrowserCache` | Skip browser cache cleanup |
| `-SkipWindowsUpdate` | Skip Windows Update search, download, and install |
| `-SkipUpdateScanTask` | Do not register the startup Windows Update scan task |
| `-SkipOpenReportOnLogon` | Do not open the HTML report at the next logon |
| `-SkipOldUpdateFolderRemoval` | Leave the renamed `SoftwareDistribution` and `catroot2` folders on disk |
| `-WhatIf` | Show planned actions without changing the PC |

When a mode switch is used, an omitted skip switch means that step still runs. The menu asks about the settings that were not passed on the command line.

## Examples

Repair one PC, keep the script, and do not restart:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Full -KeepScript -SkipReboot
```

Run Toolkit, write logs to another drive, and leave the renamed update folders in place:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Toolkit -LogDirectory D:\RepairLogs -SkipOldUpdateFolderRemoval
```

Preview the run without changing the PC:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Repair -WhatIf
```

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | The run finished and no recorded step failed |
| 1 | A recorded step failed, the report path failed, or the script hit an unhandled error |
| 2 | The run was cancelled, or more than one mode switch was passed |
| 3 | Windows did not grant administrator rights |

The script is left on disk when the report was not written, when `-KeepScript` is set, or when `-WhatIf` is used.

## Files the script leaves behind

These stay after `PetesRepair.ps1` deletes itself:

- `C:\ProgramData\PetesRepair\Logs`
- `C:\ProgramData\PetesRepair\Reports`
- `C:\ProgramData\PetesRepair\Start-WindowsUpdateScan.ps1`
- `C:\ProgramData\PetesRepair\Check-FailedUpdates.ps1`, when updates were installed
- `C:\ProgramData\PetesRepair\update-check.json`, when updates were installed
- The startup update-scan task
- The logon task that checks failed updates and opens the report
