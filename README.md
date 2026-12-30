# Pete's Repair

Copyright (c) 2026 Harold Neel

Pete's Repair is one Windows PowerShell 5.1 script, `PetesRepair.ps1`. It cleans and repairs a Windows PC, writes a detailed log and a black-and-blue `results.html` report, and schedules a one-time logon script that trims solid-state drives and opens the report. A completed run then restarts and deletes the script unless a switch says otherwise.

Copy the script before you run it.

## Run it

Start the script from PowerShell. Windows often opens a `.ps1` file in an editor when it is double-clicked.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1
```

With no mode switch, the script shows a black-and-blue Matrix menu under an ASCII banner of a 1980s computer on the fritz. Pass a mode switch to skip it:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -ExtendedFull
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Custom -Categories Space,WindowsRepair -SkipReboot -KeepScript
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Help
```

If the script is not already elevated, it relaunches itself as administrator. Windows shows the UAC prompt when the current process is not elevated.

## Modes

| Mode | What it does | Disk check |
| --- | --- | --- |
| Custom | Lets you pick categories and change settings | Three-stage, or five-stage if chosen |
| Repair | Disk Cleanup, print spooler cleanup, Windows Update cache reset, DISM, and SFC | Three-stage (`/f`) |
| Full | Repair, plus caches for every profile and browser caches | Three-stage (`/f`) |
| Toolkit | Full, plus component-store cleanup, network reset, WMI check, Search rebuild, Group Policy refresh, and browser cookie and session removal | Three-stage (`/f`) |
| Extended Full | Toolkit, plus downloading and installing Windows updates | Five-stage (`/f /r`) |

Every mode except Custom starts as soon as it is chosen.

Custom categories for `-Categories`: `Space`, `WindowsRepair`, `UpdateRepair`, `Network`, `Services`, `BrowserCache`, `BrowserSignIn`, `StoreApps`, `Updates`, `DiskCheck`. Store app redeployment is available only in Custom mode.

## How a run works

- The screen shows each process and the space it saved, in blue on black. Details and warnings go to the log.
- DISM, SFC, and Windows Update show a live progress bar.
- Disk Cleanup runs once and the script waits up to 10 minutes for it.
- Only the newest restore point is kept. That is the new one when Windows creates it, or the newest existing one otherwise.
- Temp and cache files that are in use are skipped without being logged.
- All cleanup finishes before Windows updates start. The network reset runs after updates.

## Results

- Desktop report: `results.html`
- Desktop log: `PetesRepair-log.txt`
- Saved copies: `C:\ProgramData\PetesRepair\Reports`
- Run logs: `C:\ProgramData\PetesRepair\Logs`

At the next logon, a scheduled task named `Pete's Repair - Open Results` runs TRIM on every NTFS or ReFS partition of each solid-state drive, opens the report, and then deletes itself and its script. TRIM results are added to the run log.

## Switches

Run `-Help` for the full list and what each switch does.
