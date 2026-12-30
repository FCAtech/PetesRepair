# Pete's Repair

Copyright (c) 2026 Harold Neel

Pete's Repair is one Windows PowerShell 5.1 script, `PetesRepair.ps1`. It cleans and repairs a Windows PC, then schedules `chkdsk /f /r`, restarts in 15 seconds, and deletes the script. Logs and reports stay in `C:\ProgramData\PetesRepair`.

WSL is not required. Copy the script before you run it, because a completed run deletes it.

## Run it

Start the script from PowerShell. Windows often opens a `.ps1` file in an editor when it is double-clicked.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1
```

With no mode switch, the script shows the menu. Pass one mode switch to skip the menu:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Repair
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Full
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Toolkit
```

If the script is not already elevated, it relaunches itself as administrator. The script does not ask for confirmation first. Windows shows the UAC prompt when the current process is not elevated.

## Modes

| Mode | What it does |
| --- | --- |
| Repair | Disk Cleanup, print spooler cleanup, Windows Update cache reset, DISM, and SFC |
| Full | Repair, plus caches for every profile, browser caches, and a diagnostics report |
| Toolkit | Full, plus component-store cleanup, network reset, WMI check, Store app repair, Search rebuild, Group Policy refresh, and browser cookie and session removal |

Optional switches:

- `-ClearSignInData` removes cookies and saved sessions outside Toolkit.
- `-ResetBase` runs DISM `/ResetBase`. This prevents uninstalling updates that are already installed.
- `-WhatIf` shows the planned actions and leaves the script, the disk check, and the restart unchanged.

## Where results are kept

- Logs: `C:\ProgramData\PetesRepair\Logs`
- Reports: `C:\ProgramData\PetesRepair\Reports`
- Startup scan helper: `C:\ProgramData\PetesRepair\Start-WindowsUpdateScan.ps1`

The startup scan task is named `Pete's Repair - Check for Windows Updates at Startup`. It stays registered after the script deletes itself.
