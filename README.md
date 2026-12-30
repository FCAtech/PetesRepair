# Pete's Repair

Copyright (c) 2026 Harold Neel

Pete's Repair is a single Windows PowerShell 5.1 script, `PetesRepair.ps1`. It cleans and repairs a Windows PC, writes a detailed log and a black-and-blue `results.html` report, and schedules a disk check. After the restart, a one-time logon script trims solid-state drives, checks for Windows updates that failed, and opens the report. A completed run restarts the computer and deletes the script unless a switch says otherwise.

Copy the script before you run it. The default ending deletes the copy that ran.

## Requirements

- Windows, running in Windows PowerShell 5.1
- Administrator rights. The script relaunches itself and shows the UAC prompt when the current process is not elevated.
- Enough free space for DISM and the disk check. The script logs a warning when the system drive has less than 10 GB free.

Help can run without administrator rights. Every repair run elevates first.

## Before you run it

- Save open work. The default ending restarts the computer.
- Every preset mode, and the Custom "Free up space" category, deletes all restore points except the newest one. Use `-SkipRestorePointCleanup` to keep them.
- Disk Cleanup empties the Recycle Bin and removes previous Windows installations.
- Expect the restart to take a while after Extended Full, which runs `chkdsk /f /r`. The `/r` surface scan can take a long time on a large disk.
- Toolkit, Extended Full, and `-ClearSignInData` remove browser cookies and saved sessions. Sites will ask you to sign in again.
- `-ResetBase` runs DISM `/ResetBase`. After that, updates that are already installed can no longer be uninstalled.

## Run it

Start the script from PowerShell. Windows often opens a `.ps1` file in an editor when the file is double-clicked.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1
```

With no mode switch, the script shows a black-and-blue menu. Custom lets you pick categories. Every other mode starts right away.

Pass a mode switch to skip the menu:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Repair
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Full
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Toolkit
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -ExtendedFull
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Custom -Categories Space,WindowsRepair
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Help
```

Use only one mode switch. `-Help` and `-?` print the switch list and exit.

`-WhatIf` shows the planned actions. It does not change the PC, restart, or delete the script.

## Modes

| Mode | What it does | Disk check |
| --- | --- | --- |
| Custom | The categories you pick | Three-stage, or five-stage if chosen |
| Repair | Restore point cleanup, startup update-scan task, print spooler cleanup, Windows Update cache reset, Disk Cleanup, DISM, and SFC | Three-stage (`/f`) |
| Full | Everything in Repair, plus caches for every profile and browser caches | Three-stage (`/f`) |
| Toolkit | Everything in Full, plus component-store cleanup, Windows Search rebuild, WMI check, Group Policy refresh, network reset, and browser cookie and session removal | Three-stage (`/f`) |
| Extended Full | Everything in Toolkit, plus searching, downloading, and installing Windows updates | Five-stage (`/f /r`) |

`-InstallUpdates` adds Windows updates to any mode. Driver updates are included only with `-IncludeDriverUpdates`, and Windows feature updates (version upgrades, including Insider builds) only with `-IncludeFeatureUpdates`. Every mode writes the HTML report.

### Custom

Type numbers to turn categories on or off. `A` selects all, `F` switches between the three-stage and five-stage disk check, `S` opens settings, `R` runs, and `Q` quits.

| `-Categories` name | Menu label | What it includes |
| --- | --- | --- |
| `Space` | Free up space | Old restore points, old update files, Disk Cleanup, profile caches |
| `WindowsRepair` | Run Windows repairs | DISM, SFC, WMI check |
| `UpdateRepair` | Run Windows Update repairs | Update cache reset, old update files, startup update-scan task |
| `Network` | Run network repairs | Winsock and TCP/IP reset, DNS flush |
| `Services` | Run printer, search, and policy repairs | Print queue, Search index rebuild, Group Policy refresh |
| `BrowserCache` | Clear browser caches | Browser caches, keeping sign-ins |
| `BrowserSignIn` | Clear browser sign-ins | Cookies and saved sessions |
| `StoreApps` | Redeploy Store apps | Re-registers installed Microsoft Store apps |
| `Updates` | Install Windows updates | Search, download, and install |
| `DiskCheck` | Check the disk | `chkdsk` at the next restart |

Store app redeployment is available only in Custom mode. It closes an open app before redeploying it, including desktop apps that register a package, and retries once with forced app shutdown if another app is blocking. Packages that already have a newer version installed count as up to date. Retired apps and apps in use by the terminal or program running the script are skipped.

### Repair

1. Deletes restore points older than the newest one.
2. Registers the startup task `Pete's Repair - Check for Windows Updates at Startup`.
3. Stops the print spooler, clears queued spool files, and starts the spooler again.
4. Stops the update services, renames `SoftwareDistribution` and `catroot2`, starts the services again, and removes the renamed folders.
5. Runs Disk Cleanup once for temporary files, the Recycle Bin, thumbnails, memory dumps, previous installations, old updates, and similar items. The script waits up to 10 minutes.
6. Runs `DISM /Online /Cleanup-Image /CheckHealth` and `/RestoreHealth`. If DISM cannot find repair files, run again with `-DismSource` pointing at matching Windows installation media, for example `-DismSource WIM:D:\sources\install.wim:1`. DISM then repairs from that source only.
7. Runs `sfc /scannow`.

### Full

Full mode does the Repair steps and also clears profile and browser caches for the profiles in the Profile List. The built-in service profiles get the profile-cache cleanup and appear together as "System profile" in the report. Browser cleanup covers Chrome, Edge, Brave, Chromium, Vivaldi, Opera, Opera GX, and Firefox. Cookies and saved sessions stay in place unless `-ClearSignInData` is used.

### Toolkit

Toolkit mode does the Full steps and also:

- Removes browser cookies and saved sessions.
- Analyzes and cleans the component store. `-ResetBase` adds DISM `/ResetBase`. Cleanup is skipped when DISM could not repair the component store, or when the analysis finds nothing to reclaim and `-ResetBase` is off.
- Removes the Windows Search index so Windows rebuilds it.
- Verifies the WMI repository and salvages it when verification reports that it is inconsistent.
- Runs `gpupdate /force`.
- Resets Winsock and TCP/IP and flushes DNS. The restart finishes the network reset.

### Extended Full

Extended Full does the Toolkit steps, installs Windows updates before the network reset, and schedules the five-stage disk check.

## What a run does

1. Shows the banner and, unless a mode switch was passed, the menu.
2. Records Windows, free space, pending-restart state, and physical disk health.
3. Creates a restore point named `Before Pete's Repair`. Windows allows one restore point per 24 hours by default, so a recent one is reused.
4. Runs the cleanup jobs, then the repairs.
5. Installs Windows updates when the mode includes them.
6. Resets the network when the mode includes it.
7. Schedules `chkdsk` on the system drive.
8. Writes the log and `results.html`, and schedules the logon task.
9. Restarts after 15 seconds.
10. Deletes the script if the report was written.

The screen shows each process and the space it saved. DISM, SFC, and Windows Update show a live progress bar. Commands run hidden, and their details and warnings go to the log. Failed commands show the Windows error code in hex and the reason the command gave. Temp and cache files that are in use are skipped without being logged.

A step that fails is recorded and the run continues. The script exits with code 1 when any recorded step failed.

## Results

| File | Location |
| --- | --- |
| `results.html` | Logged-on user's desktop, or `-DesktopDirectory` |
| `PetesRepair-log.txt` | Same folder as the desktop report |
| `failed-updates.txt` | Same folder, when updates were installed and then checked |
| Timestamped HTML report and log copy | `C:\ProgramData\PetesRepair\Reports` |
| Run log | `C:\ProgramData\PetesRepair\Logs` |

The report lists space saved by Disk Cleanup, direct deletes, and old restore points, total space cleaned, cleanup by profile, Windows updates found, downloaded, installed, and failed, step results, locked files, errors, and recent disk, file-system, bugcheck, and Windows Update events. The CSS is inside the HTML file.

`-ResultsFileName` changes the desktop report name. `-LogDirectory` and `-ReportDirectory` change the ProgramData folders.

## After the restart

At the next logon, the task `Pete's Repair - Open Results` runs a hidden script that:

1. Runs TRIM on every NTFS or ReFS partition of each solid-state drive.
2. Checks for failed Windows updates, when the run installed updates.
3. Opens the desktop report.
4. Deletes itself and the task.

Some updates only finish, or only fail, after Windows restarts. The check reads Windows Update history and writes each failed KB on its own line in `results.html` and in `failed-updates.txt`. If an update has no KB number, its title is used. If none failed, both files say that no Windows updates failed. If Windows Update history cannot be read, the check falls back to the install result recorded during the repair.

If `-SkipReboot` is set, the same check runs before the script exits, because there will be no restart to wait for.

The startup task `Pete's Repair - Check for Windows Updates at Startup` stays registered and starts a Windows Update scan as SYSTEM. The older task `Check and Install Windows Updates on Reboot` is removed when that startup task is replaced.

## Switches

| Switch | What it does |
| --- | --- |
| `-Help`, `-?` | Show this help and exit. -? also shows help |
| `-Custom` | Run Custom mode with the categories in -Categories. Without -Categories, the category picker opens |
| `-Categories <list>` | Categories for Custom mode, comma separated: Space, WindowsRepair, UpdateRepair, Network, Services, BrowserCache, BrowserSignIn, StoreApps, Updates, DiskCheck |
| `-Repair` | Run Repair mode: disk cleanup, print spooler, update cache reset, DISM, SFC |
| `-Full` | Run Full mode: Repair plus every profile cache and browser cache |
| `-Toolkit` | Run Toolkit mode: Full plus component store, network, WMI, Search, policy, and sign-in cleanup |
| `-ExtendedFull` | Run Extended Full mode: Toolkit plus Windows updates and the five-stage disk check |
| `-InstallUpdates` | Search, download, and install Windows updates in any mode |
| `-IncludeDriverUpdates` | Include driver updates when installing Windows updates |
| `-IncludeFeatureUpdates` | Also install Windows feature updates, which upgrade the Windows version and take much longer |
| `-DismSource <text>` | Repair source for DISM, such as `WIM:D:\sources\install.wim:1`. Default: Windows Update |
| `-ResetBase` | Run DISM /ResetBase. Installed updates can no longer be uninstalled |
| `-ClearSignInData` | Remove browser cookies and saved sessions in any mode |
| `-LogDirectory <text>` | Folder for the run log. Default: `C:\ProgramData\PetesRepair\Logs` |
| `-ReportDirectory <text>` | Folder for the timestamped report and log copy. Default: `C:\ProgramData\PetesRepair\Reports` |
| `-DesktopDirectory <text>` | Folder for results.html and the desktop log. Default: the logged-on user's desktop |
| `-ResultsFileName <text>` | Desktop report file name. Default: results.html |
| `-TextColor <text>` | Console text color on the black background. Default: Cyan, a high-visibility blue |
| `-StartupPauseSeconds <n>` | Banner pause in seconds. Default: 5. Use 0 to skip |
| `-RebootDelaySeconds <n>` | Restart delay in seconds. Default: 15 |
| `-SkipReboot` | Do not restart when the run finishes |
| `-SkipChkdsk` | Do not schedule a disk check |
| `-ChkdskFixOnly` | Force the three-stage disk check (chkdsk /f) |
| `-ChkdskFullScan` | Force the five-stage disk check (chkdsk /f /r) |
| `-KeepScript` | Leave this script on disk after the run |
| `-SkipRestorePoint` | Do not create a restore point |
| `-SkipRestorePointCleanup` | Do not delete restore points older than the newest one |
| `-SkipDiskCleanup` | Skip Disk Cleanup |
| `-SkipSpooler` | Skip print spooler cleanup |
| `-SkipUpdateReset` | Skip the Windows Update cache reset |
| `-SkipOldUpdateFolderRemoval` | Leave renamed update cache folders on disk |
| `-SkipDism` | Skip DISM CheckHealth and RestoreHealth |
| `-SkipSfc` | Skip sfc /scannow |
| `-SkipProfileCleanup` | Skip profile cache cleanup |
| `-SkipBrowserCache` | Skip browser cache cleanup |
| `-SkipComponentCleanup` | Skip DISM component store cleanup |
| `-SkipWmi` | Skip the WMI check |
| `-SkipSearchRebuild` | Skip the Windows Search rebuild |
| `-SkipPolicyRefresh` | Skip the Group Policy refresh |
| `-SkipNetworkReset` | Skip the network reset |
| `-SkipWindowsUpdate` | Skip searching, downloading, and installing Windows updates |
| `-SkipUpdateScanTask` | Do not register the startup Windows Update scan task |
| `-SkipOpenReportOnLogon` | Do not open the HTML report at the next logon |
| `-SkipFailedUpdateCheck` | Do not check for failed Windows updates after the restart |
| `-SkipTrim` | Do not run TRIM on solid-state drives at the next logon |
| `-WhatIf` | Show planned actions without changing the PC |

The settings in Custom mode only ask about values that were not passed on the command line.

## Examples

Repair one PC, keep the script, and do not restart:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Full -KeepScript -SkipReboot
```

Free up space and run network repairs only:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Custom -Categories Space,Network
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
| 1 | A recorded step failed, or the script hit an unhandled error |
| 2 | The run was cancelled, more than one mode switch was passed, or a category name was unknown |
| 3 | Windows did not grant administrator rights |

The script is left on disk when the report was not written, when `-KeepScript` is set, or when `-WhatIf` is used.

## Files the script leaves behind

These stay after `PetesRepair.ps1` deletes itself:

- `C:\ProgramData\PetesRepair\Logs`
- `C:\ProgramData\PetesRepair\Reports`
- `C:\ProgramData\PetesRepair\Tasks\Start-WindowsUpdateScan.ps1` and the startup update-scan task
- `C:\ProgramData\PetesRepair\Tasks\Complete-Repair.ps1` and the logon task, until the next logon
