# Pete's Repair

Copyright (c) 2026 Harold Neel

Pete's Repair is one Windows PowerShell 5.1 script, `PetesRepair.ps1`. It cleans and repairs a Windows PC, writes a detailed log and a black-and-blue `results.html` report, and schedules that report to open the next time the user logs on. A completed run then schedules the disk check, restarts, and deletes the script unless a switch says otherwise.

Copy the script before you run it.

## Run it

Start the script from PowerShell. Windows often opens a `.ps1` file in an editor when it is double-clicked.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1
```

With no mode switch, the script shows a black-and-blue menu. The menu can also change settings that were not passed as switches. Pass a mode switch to skip the menu:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Full
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Help
```

If the script is not already elevated, it relaunches itself as administrator. Windows shows the UAC prompt when the current process is not elevated.

## Modes

| Mode | What it does |
| --- | --- |
| Repair | Disk Cleanup, print spooler cleanup, Windows Update cache reset, DISM, and SFC |
| Full | Repair, plus caches for every profile and browser caches |
| Toolkit | Full, plus component-store cleanup, network reset, WMI check, Store app repair, Search rebuild, Group Policy refresh, and browser cookie and session removal |

Every mode can also search, download, and install Windows updates, and every mode writes the HTML report.

## Results

- Desktop report: `results.html`
- Desktop log: `PetesRepair-log.txt`
- Saved copies: `C:\ProgramData\PetesRepair\Reports`
- Run logs: `C:\ProgramData\PetesRepair\Logs`

The report includes Disk Cleanup space, direct-delete space, cleanup by profile, total space cleaned, Windows updates found, downloaded, and installed, step results, locked files, and errors. A scheduled task named `Pete's Repair - Open Results` checks for failed Windows updates after the restart, writes each failed KB on its own line in the report and in `failed-updates.txt`, and opens the desktop report at the next logon. If the restart is skipped, that check runs before the script exits.

## Switches

Run `-Help` for the full list. The main switches are:

- `-Repair`, `-Full`, `-Toolkit`
- `-LogDirectory`, `-ReportDirectory`, `-DesktopDirectory`, `-ResultsFileName`
- `-StartupPauseSeconds`, `-RebootDelaySeconds`
- `-SkipReboot`, `-SkipChkdsk`, `-ChkdskFixOnly`, `-KeepScript`
- `-SkipRestorePoint`, `-SkipDiskCleanup`, `-SkipSpooler`, `-SkipUpdateReset`, `-SkipDism`, `-SkipSfc`
- `-SkipProfileCleanup`, `-SkipBrowserCache`, `-SkipWindowsUpdate`, `-IncludeDriverUpdates`
- `-SkipUpdateScanTask`, `-SkipOpenReportOnLogon`, `-SkipOldUpdateFolderRemoval`
- `-ClearSignInData`, `-ResetBase`, `-WhatIf`
