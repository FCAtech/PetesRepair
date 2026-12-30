#Requires -Version 5.1
<#
.SYNOPSIS
    Pete's Repair - Windows cleanup and repair for Windows PowerShell 5.1.

.DESCRIPTION
    Copyright (c) 2026 Harold Neel

    Pete's Repair cleans and repairs a Windows PC. It is one script. If it is
    not already running as administrator, it relaunches itself elevated. Windows
    may still show the UAC prompt, because a normal process cannot become
    administrator without that approval.

    Run the file with no mode switch to choose a mode from the menu:
        Repair   Disk Cleanup, print spooler, Windows Update cache, DISM, SFC
        Full     Repair, every profile cache, browser caches, diagnostics report
        Toolkit  Full, component store, network reset, WMI, Store, Search,
                 Group Policy, and browser cookies and saved sessions

    Pass a mode switch to skip the menu:
        -Repair
        -Full
        -Toolkit

    Every mode schedules chkdsk /f /r on the system drive, restarts in
    15 seconds, and deletes this script. Logs and reports stay in
    C:\ProgramData\PetesRepair. Copy the script before you run it.

.PARAMETER Repair
    Run Repair mode and skip the menu.

.PARAMETER Full
    Run Full mode and skip the menu.

.PARAMETER Toolkit
    Run Toolkit mode and skip the menu.

.PARAMETER ResetBase
    Run DISM /ResetBase. This prevents uninstalling updates that are already installed.

.PARAMETER ClearSignInData
    Remove browser cookies and saved sessions even when the mode is not Toolkit.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Full

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Toolkit -ResetBase
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    # Mode switches skip the menu. Use only one of these.
    [switch]$Repair,
    [switch]$Full,
    [switch]$Toolkit,

    # Optional extras. These can be combined with a mode switch or chosen after the menu.
    [switch]$ResetBase,
    [switch]$ClearSignInData
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Continue'

$script:RepairRoot = Join-Path $env:ProgramData 'PetesRepair'
$script:LogDirectory = Join-Path $script:RepairRoot 'Logs'
$script:ReportDirectory = Join-Path $script:RepairRoot 'Reports'
$script:HelperPath = Join-Path $script:RepairRoot 'Start-WindowsUpdateScan.ps1'
$script:LogFile = $null
$script:TranscriptStarted = $false
$script:StepResults = New-Object System.Collections.Generic.List[object]
$script:RunStarted = Get-Date
$script:SelectedMode = ''
$script:SystemDrive = $env:SystemDrive
$script:FreeBytesBefore = $null
$script:LegacyTaskName = 'Check and Install Windows Updates on Reboot'
$script:UpdateTaskName = 'Pete''s Repair - Check for Windows Updates at Startup'
$script:RepairCmdlet = $null

# Write one line to the console and to the run log.
function Write-RepairLog {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [ValidateSet('INFO', 'WARN', 'ERROR', 'STEP')]
        [string]$Level = 'INFO'
    )

    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    if ($script:LogFile) {
        Add-Content -LiteralPath $script:LogFile -Value $line -Encoding ASCII
    }

    switch ($Level) {
        'ERROR' { Write-Host $line -ForegroundColor Red }
        'WARN'  { Write-Host $line -ForegroundColor Yellow }
        'STEP'  { Write-Host $line -ForegroundColor Cyan }
        default { Write-Host $line }
    }
}

# Record the outcome of one repair step for the summary and the report.
function Add-StepResult {
    param(
        [string]$Name,
        [ValidateSet('OK', 'WARN', 'FAIL', 'SKIP')]
        [string]$Status,
        [string]$Detail
    )

    $script:StepResults.Add([pscustomobject]@{
        Name   = $Name
        Status = $Status
        Detail = $Detail
    }) | Out-Null

    $level = 'INFO'
    if ($Status -eq 'WARN' -or $Status -eq 'SKIP') { $level = 'WARN' }
    if ($Status -eq 'FAIL') { $level = 'ERROR' }
    Write-RepairLog -Message ("{0}: {1} - {2}" -f $Name, $Status, $Detail) -Level $level
}

# Return true when this process already has administrator rights.
function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Rebuild the original switches so the elevated copy runs the same mode.
function Get-RelaunchArgumentList {
    $parts = New-Object System.Collections.Generic.List[string]
    $parts.Add('-NoProfile') | Out-Null
    $parts.Add('-ExecutionPolicy') | Out-Null
    $parts.Add('Bypass') | Out-Null
    $parts.Add('-File') | Out-Null
    $parts.Add(('"{0}"' -f $PSCommandPath)) | Out-Null

    foreach ($key in $PSBoundParameters.Keys) {
        $value = $PSBoundParameters[$key]
        if ($value -is [System.Management.Automation.SwitchParameter]) {
            if ($value.IsPresent) {
                $parts.Add(('-{0}' -f $key)) | Out-Null
            }
        }
        elseif ($key -eq 'Mode' -and [string]::IsNullOrWhiteSpace([string]$value)) {
            continue
        }
        else {
            $parts.Add(('-{0}' -f $key)) | Out-Null
            $parts.Add(('"{0}"' -f $value)) | Out-Null
        }
    }

    # Keep -WhatIf on the elevated copy. Skip it when the bound parameters already included it.
    if ($WhatIfPreference -and -not $PSBoundParameters.ContainsKey('WhatIf')) {
        $parts.Add('-WhatIf') | Out-Null
    }

    return ($parts -join ' ')
}

# Elevate without a script prompt. Windows UAC still appears when needed.
function Request-Elevation {
    # Already elevated: continue in this process.
    if (Test-IsAdministrator) {
        return
    }

    # Relaunch this same file as administrator. The script does not ask first.
    # Windows shows UAC when the current process is not elevated.
    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    try {
        $process = Start-Process -FilePath $powershell -Verb RunAs -ArgumentList (Get-RelaunchArgumentList) -Wait -PassThru
        exit $process.ExitCode
    }
    catch {
        Write-Host 'Windows did not grant administrator rights. The repair did not run.'
        exit 3
    }
}

# Create the log folders and start a transcript for this run.
function Initialize-RepairLogging {
    New-Item -ItemType Directory -Path $script:LogDirectory -Force | Out-Null
    New-Item -ItemType Directory -Path $script:ReportDirectory -Force | Out-Null

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $script:LogFile = Join-Path $script:LogDirectory ("PetesRepair-{0}.log" -f $stamp)
    $transcript = Join-Path $script:LogDirectory ("PetesRepair-{0}-transcript.txt" -f $stamp)

    try {
        Start-Transcript -LiteralPath $transcript -Force | Out-Null
        $script:TranscriptStarted = $true
    }
    catch {
        $script:TranscriptStarted = $false
    }

    Write-RepairLog -Message 'Pete''s Repair started.' -Level 'STEP'
    Write-RepairLog -Message ("Log file: {0}" -f $script:LogFile)
    Write-RepairLog -Message ("PowerShell: {0}" -f $PSVersionTable.PSVersion)
    Write-RepairLog -Message ("User: {0}" -f [Security.Principal.WindowsIdentity]::GetCurrent().Name)
}

# Use -Repair, -Full, or -Toolkit when present. Otherwise show the menu.
function Select-RepairMode {
    # A mode switch skips the menu. -Full, -Repair, and -Toolkit are case-insensitive.
    $chosen = @()
    if ($Repair) { $chosen += 'Repair' }
    if ($Full) { $chosen += 'Full' }
    if ($Toolkit) { $chosen += 'Toolkit' }

    if ($chosen.Count -gt 1) {
        Write-RepairLog -Message 'Use only one mode switch: -Repair, -Full, or -Toolkit.' -Level 'ERROR'
        exit 2
    }
    if ($chosen.Count -eq 1) {
        $script:SelectedMode = $chosen[0]
        return
    }

    # No mode switch was passed, so ask which repair to run.
    Write-Host ''
    Write-Host 'Pete''s Repair'
    Write-Host '1  Repair   Disk cleanup, print spooler, Windows Update, DISM, and SFC'
    Write-Host '2  Full     Repair, plus every profile cache, browser caches, and a diagnostics report'
    Write-Host '3  Toolkit  Full, plus component store, network, WMI, Store, Search, policy, and sign-in data'
    Write-Host 'Q  Quit'
    Write-Host ''
    Write-Host 'Every mode schedules chkdsk /f /r, restarts in 15 seconds, and deletes this script.'
    Write-Host 'Copy the script first if you want to keep it.'
    Write-Host 'To skip this menu next time, start the script with -Repair, -Full, or -Toolkit.'
    Write-Host ''

    while ($true) {
        $choice = Read-Host 'Choose a mode'
        switch -Regex ($choice.Trim()) {
            '^(1|Repair)$'  { $script:SelectedMode = 'Repair'; return }
            '^(2|Full)$'    { $script:SelectedMode = 'Full'; return }
            '^(3|Toolkit)$' { $script:SelectedMode = 'Toolkit'; return }
            '^(Q|Quit)$'    {
                Write-Host 'Cancelled. The script was left in place.'
                exit 2
            }
            default { Write-Host 'Enter 1, 2, 3, or Q.' }
        }
    }
}

# Read free space on the system drive.
function Get-SystemDriveFreeBytes {
    $driveName = $script:SystemDrive.TrimEnd(':')
    $drive = Get-PSDrive -Name $driveName -ErrorAction SilentlyContinue
    if ($null -eq $drive) {
        return $null
    }
    return [int64]$drive.Free
}

# Format a byte count for the log.
function Format-ByteSize {
    param([Nullable[int64]]$Bytes)

    if ($null -eq $Bytes) {
        return 'unknown'
    }

    $value = [double]$Bytes
    if ($value -ge 1GB) {
        return ('{0:N1} GB' -f ($value / 1GB))
    }
    if ($value -ge 1MB) {
        return ('{0:N1} MB' -f ($value / 1MB))
    }
    return ('{0:N0} bytes' -f $value)
}

# Collect reasons Windows already expects a restart.
function Test-PendingReboot {
    $reasons = New-Object System.Collections.Generic.List[string]

    $cbs = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
    if (Test-Path -LiteralPath $cbs) {
        $reasons.Add('Component Based Servicing') | Out-Null
    }

    $wu = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    if (Test-Path -LiteralPath $wu) {
        $reasons.Add('Windows Update') | Out-Null
    }

    $session = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'
    $pending = Get-ItemProperty -LiteralPath $session -Name 'PendingFileRenameOperations' -ErrorAction SilentlyContinue
    if ($null -ne $pending -and $null -ne $pending.PendingFileRenameOperations) {
        $reasons.Add('Pending file rename') | Out-Null
    }

    return $reasons
}

# Record Windows version, free space, pending restart, and disk health.
function Invoke-Preflight {
    Write-RepairLog -Message 'Running preflight checks.' -Level 'STEP'

    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    Write-RepairLog -Message ("Windows: {0} ({1})" -f $os.Caption, $os.Version)
    Write-RepairLog -Message ("Computer: {0}" -f $env:COMPUTERNAME)

    $script:FreeBytesBefore = Get-SystemDriveFreeBytes
    Write-RepairLog -Message ("Free space on {0}: {1}" -f $script:SystemDrive, (Format-ByteSize $script:FreeBytesBefore))
    if ($null -ne $script:FreeBytesBefore -and $script:FreeBytesBefore -lt 10GB) {
        Write-RepairLog -Message 'Less than 10 GB is free. DISM and chkdsk may fail or take longer.' -Level 'WARN'
    }

    $pending = @(Test-PendingReboot)
    if ($pending.Count -gt 0) {
        Write-RepairLog -Message ("A restart is already pending: {0}" -f ($pending -join ', ')) -Level 'WARN'
    }
    else {
        Write-RepairLog -Message 'No pending restart was detected.'
    }

    try {
        $disks = @(Get-PhysicalDisk -ErrorAction Stop)
        foreach ($disk in $disks) {
            $health = [string]$disk.HealthStatus
            $line = 'Disk {0}: {1}, health {2}' -f $disk.FriendlyName, $disk.MediaType, $health
            if ($health -and $health -ne 'Healthy') {
                Write-RepairLog -Message $line -Level 'WARN'
            }
            else {
                Write-RepairLog -Message $line
            }
        }
    }
    catch {
        Write-RepairLog -Message 'Physical disk health could not be read.' -Level 'WARN'
    }
}

# Create a restore point before the repair changes the PC.
function New-RepairRestorePoint {
    if (-not $script:RepairCmdlet.ShouldProcess($env:COMPUTERNAME, 'Create a restore point')) {
        Add-StepResult -Name 'Restore point' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    try {
        Checkpoint-Computer -Description 'Before Pete''s Repair' -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
        Add-StepResult -Name 'Restore point' -Status 'OK' -Detail 'Restore point created.'
    }
    catch {
        Add-StepResult -Name 'Restore point' -Status 'WARN' -Detail $_.Exception.Message
    }
}

# Write the startup scan helper that remains after this script deletes itself.
function Write-UpdateScanHelper {
    $helper = @'
$ErrorActionPreference = "Continue"
$logDir = Join-Path $env:ProgramData "PetesRepair\Logs"
if (-not (Test-Path -LiteralPath $logDir)) {
    New-Item -ItemType Directory -Path $logDir -Force | Out-Null
}
$log = Join-Path $logDir "UpdateScan.log"
function Write-ScanLog([string]$Message) {
    $line = "{0} {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
    Add-Content -LiteralPath $log -Value $line -Encoding ASCII
}
try {
    $autoUpdate = New-Object -ComObject Microsoft.Update.AutoUpdate
    $autoUpdate.DetectNow()
    Write-ScanLog "Windows Update scan started."
}
catch {
    Write-ScanLog ("DetectNow failed: {0}" -f $_.Exception.Message)
    $uso = Join-Path $env:SystemRoot "System32\UsoClient.exe"
    if (Test-Path -LiteralPath $uso) {
        Start-Process -FilePath $uso -ArgumentList "StartScan" -WindowStyle Hidden
        Write-ScanLog "Started UsoClient StartScan."
    }
    else {
        Write-ScanLog "No Windows Update scan command was available."
    }
}
'@
    Set-Content -LiteralPath $script:HelperPath -Value $helper -Encoding ASCII
}

# Replace the old wuauclt startup task with a scan that works on current Windows.
function Register-UpdateScanTask {
    if (-not $script:RepairCmdlet.ShouldProcess($script:UpdateTaskName, 'Replace the startup Windows Update scan task')) {
        Add-StepResult -Name 'Update scan task' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    try {
        Write-UpdateScanHelper
        Unregister-ScheduledTask -TaskName $script:LegacyTaskName -Confirm:$false -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $script:UpdateTaskName -Confirm:$false -ErrorAction SilentlyContinue

        $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $argument = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $script:HelperPath
        $action = New-ScheduledTaskAction -Execute $powershell -Argument $argument
        $trigger = New-ScheduledTaskTrigger -AtStartup
        $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
        Register-ScheduledTask -TaskName $script:UpdateTaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
        Add-StepResult -Name 'Update scan task' -Status 'OK' -Detail 'Startup scan task registered as SYSTEM.'
    }
    catch {
        Add-StepResult -Name 'Update scan task' -Status 'WARN' -Detail $_.Exception.Message
    }
}

# Remove leftover Disk Cleanup StateFlags0001 values before setting new ones.
function Clear-DiskCleanupFlags {
    $volumeCaches = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches'
    if (-not (Test-Path -LiteralPath $volumeCaches)) {
        return
    }

    Get-ChildItem -LiteralPath $volumeCaches -ErrorAction SilentlyContinue | ForEach-Object {
        Remove-ItemProperty -LiteralPath $_.PSPath -Name 'StateFlags0001' -ErrorAction SilentlyContinue
    }
}

# Mark the Disk Cleanup handlers that exist on this PC.
function Set-DiskCleanupFlags {
    param([string[]]$Handlers)

    $volumeCaches = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches'
    $setCount = 0
    foreach ($handler in $Handlers) {
        $path = Join-Path $volumeCaches $handler
        if (Test-Path -LiteralPath $path) {
            New-ItemProperty -LiteralPath $path -Name 'StateFlags0001' -PropertyType DWord -Value 2 -Force | Out-Null
            $setCount++
        }
        else {
            Write-RepairLog -Message ("Disk Cleanup handler not present: {0}" -f $handler)
        }
    }
    return $setCount
}

# Wait for cleanmgr to exit. Do not kill it.
function Wait-DiskCleanup {
    $deadline = (Get-Date).AddMinutes(60)
    Start-Sleep -Seconds 3
    while ((Get-Date) -lt $deadline) {
        $running = @(Get-Process -Name 'cleanmgr' -ErrorAction SilentlyContinue)
        if ($running.Count -eq 0) {
            return $true
        }
        Start-Sleep -Seconds 5
    }
    return $false
}

# Run Disk Cleanup for the selected handlers and wait for it to finish.
function Invoke-DiskCleanup {
    param(
        [string]$Label,
        [string[]]$Handlers
    )

    if (-not $script:RepairCmdlet.ShouldProcess('Disk Cleanup', $Label)) {
        Add-StepResult -Name $Label -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    try {
        Clear-DiskCleanupFlags
        $setCount = Set-DiskCleanupFlags -Handlers $Handlers
        if ($setCount -eq 0) {
            Add-StepResult -Name $Label -Status 'WARN' -Detail 'No matching Disk Cleanup handlers were found.'
            return
        }

        $cleanmgr = Join-Path $env:SystemRoot 'System32\cleanmgr.exe'
        $process = Start-Process -FilePath $cleanmgr -ArgumentList '/sagerun:1' -PassThru -WindowStyle Hidden
        if ($null -ne $process) {
            $process.WaitForExit()
        }
        $finished = Wait-DiskCleanup
        if ($finished) {
            Add-StepResult -Name $Label -Status 'OK' -Detail ("Disk Cleanup finished for {0} handlers." -f $setCount)
        }
        else {
            Add-StepResult -Name $Label -Status 'WARN' -Detail 'Disk Cleanup was still running after 60 minutes. The script continued without stopping it.'
        }
    }
    catch {
        Add-StepResult -Name $Label -Status 'FAIL' -Detail $_.Exception.Message
    }
}

# Stop a service and wait until it reports Stopped.
function Stop-RepairService {
    param([string]$Name)

    $service = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if ($null -eq $service) {
        Write-RepairLog -Message ("Service not installed: {0}" -f $Name)
        return $true
    }

    if ($service.Status -eq 'Stopped') {
        return $true
    }

    try {
        Stop-Service -Name $Name -Force -ErrorAction Stop
        $service.WaitForStatus('Stopped', [TimeSpan]::FromSeconds(60))
        return $true
    }
    catch {
        Write-RepairLog -Message ("Could not stop {0}: {1}" -f $Name, $_.Exception.Message) -Level 'WARN'
        return $false
    }
}

# Start a service and wait until it reports Running.
function Start-RepairService {
    param([string]$Name)

    $service = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if ($null -eq $service) {
        return $true
    }

    try {
        if ($service.Status -ne 'Running') {
            Start-Service -Name $Name -ErrorAction Stop
            $service.WaitForStatus('Running', [TimeSpan]::FromSeconds(60))
        }
        return $true
    }
    catch {
        Write-RepairLog -Message ("Could not start {0}: {1}" -f $Name, $_.Exception.Message) -Level 'WARN'
        return $false
    }
}

# Rename a locked cache folder so Windows can recreate it.
function Rename-RepairFolder {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        Write-RepairLog -Message ("Folder not present: {0}" -f $Path)
        return $true
    }

    $parent = Split-Path -Path $Path -Parent
    $leaf = Split-Path -Path $Path -Leaf
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $newName = '{0}.old-{1}' -f $leaf, $stamp
    try {
        Rename-Item -LiteralPath $Path -NewName $newName -ErrorAction Stop
        Write-RepairLog -Message ("Renamed {0} to {1}" -f $Path, (Join-Path $parent $newName))
        return $true
    }
    catch {
        Write-RepairLog -Message ("Could not rename {0}: {1}" -f $Path, $_.Exception.Message) -Level 'WARN'
        return $false
    }
}

# Stop the spooler, delete queued jobs, and start the spooler again.
function Clear-PrintSpooler {
    if (-not $script:RepairCmdlet.ShouldProcess('Print Spooler', 'Stop the spooler, clear queued jobs, and start it again')) {
        Add-StepResult -Name 'Print spooler' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $stopped = Stop-RepairService -Name 'Spooler'
    $queue = Join-Path $env:SystemRoot 'System32\spool\PRINTERS'
    $removed = 0
    $failed = 0
    if (Test-Path -LiteralPath $queue) {
        Get-ChildItem -LiteralPath $queue -Force -ErrorAction SilentlyContinue | ForEach-Object {
            try {
                Remove-Item -LiteralPath $_.FullName -Force -Recurse -ErrorAction Stop
                $removed++
            }
            catch {
                $failed++
            }
        }
    }

    $started = Start-RepairService -Name 'Spooler'
    if ($stopped -and $started -and $failed -eq 0) {
        Add-StepResult -Name 'Print spooler' -Status 'OK' -Detail ("Removed {0} queued spool files." -f $removed)
    }
    elseif ($started) {
        Add-StepResult -Name 'Print spooler' -Status 'WARN' -Detail ("Removed {0} spool files. {1} files were locked or the service stop was incomplete." -f $removed, $failed)
    }
    else {
        Add-StepResult -Name 'Print spooler' -Status 'FAIL' -Detail 'The spooler did not start again.'
    }
}

# Stop update services, rename the update caches, and start the services again.
function Reset-WindowsUpdateCache {
    if (-not $script:RepairCmdlet.ShouldProcess('Windows Update', 'Stop update services and rename SoftwareDistribution and catroot2')) {
        Add-StepResult -Name 'Windows Update reset' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $services = @('bits', 'wuauserv', 'cryptsvc', 'dosvc')
    $stopOk = $true
    foreach ($name in $services) {
        if (-not (Stop-RepairService -Name $name)) {
            $stopOk = $false
        }
    }

    $softwareDistribution = Join-Path $env:SystemRoot 'SoftwareDistribution'
    $catroot = Join-Path $env:SystemRoot 'System32\catroot2'
    $renamedSd = Rename-RepairFolder -Path $softwareDistribution
    $renamedCat = Rename-RepairFolder -Path $catroot

    $startOk = $true
    foreach ($name in @('cryptsvc', 'bits', 'wuauserv', 'dosvc')) {
        if (-not (Start-RepairService -Name $name)) {
            $startOk = $false
        }
    }

    if ($stopOk -and $renamedSd -and $renamedCat -and $startOk) {
        Add-StepResult -Name 'Windows Update reset' -Status 'OK' -Detail 'Update services were reset and the cache folders were renamed.'
    }
    elseif ($startOk) {
        Add-StepResult -Name 'Windows Update reset' -Status 'WARN' -Detail 'Update services are running. One or more cache folders could not be fully reset.'
    }
    else {
        Add-StepResult -Name 'Windows Update reset' -Status 'FAIL' -Detail 'One or more update services did not start again.'
    }
}

# Run a Windows program, log its output, and record the exit code.
function Invoke-NativeCommand {
    param(
        [string]$FilePath,
        [string[]]$ArgumentList,
        [string]$Name,
        [int[]]$SuccessCodes = @(0)
    )

    Write-RepairLog -Message ("Starting {0}." -f $Name) -Level 'STEP'
    $output = & $FilePath @ArgumentList 2>&1
    $code = $LASTEXITCODE
    if ($null -eq $code) { $code = 0 }

    foreach ($line in @($output)) {
        $text = [string]$line
        if (-not [string]::IsNullOrWhiteSpace($text)) {
            Write-RepairLog -Message $text
        }
    }

    if ($SuccessCodes -contains $code) {
        Add-StepResult -Name $Name -Status 'OK' -Detail ("Exit code {0}." -f $code)
        return $code
    }

    Add-StepResult -Name $Name -Status 'FAIL' -Detail ("Exit code {0}." -f $code)
    return $code
}

# Check the component store, then repair it with DISM RestoreHealth.
function Invoke-ComponentRepair {
    if (-not $script:RepairCmdlet.ShouldProcess('Windows component store', 'Run DISM CheckHealth and RestoreHealth')) {
        Add-StepResult -Name 'DISM' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $dism = Join-Path $env:SystemRoot 'System32\dism.exe'
    Invoke-NativeCommand -FilePath $dism -ArgumentList @('/Online', '/Cleanup-Image', '/CheckHealth') -Name 'DISM CheckHealth' -SuccessCodes @(0, 3010) | Out-Null
    $restore = Invoke-NativeCommand -FilePath $dism -ArgumentList @('/Online', '/Cleanup-Image', '/RestoreHealth') -Name 'DISM RestoreHealth' -SuccessCodes @(0, 3010)

    if ($restore -ne 0 -and $restore -ne 3010) {
        $dismLog = Join-Path $env:SystemRoot 'Logs\DISM\dism.log'
        $cbsLog = Join-Path $env:SystemRoot 'Logs\CBS\CBS.log'
        Write-RepairLog -Message ("DISM log: {0}" -f $dismLog) -Level 'WARN'
        Write-RepairLog -Message ("CBS log: {0}" -f $cbsLog) -Level 'WARN'
    }
}

# Scan and repair protected system files with SFC.
function Invoke-SystemFileCheck {
    if (-not $script:RepairCmdlet.ShouldProcess('System files', 'Run sfc /scannow')) {
        Add-StepResult -Name 'SFC' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $sfc = Join-Path $env:SystemRoot 'System32\sfc.exe'
    Write-RepairLog -Message 'Starting SFC.' -Level 'STEP'
    $output = & $sfc /scannow 2>&1
    $code = $LASTEXITCODE
    $text = (@($output) | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
    foreach ($line in @($output)) {
        $lineText = [string]$line
        if (-not [string]::IsNullOrWhiteSpace($lineText)) {
            Write-RepairLog -Message $lineText
        }
    }

    if ($text -match 'did not find any integrity violations') {
        Add-StepResult -Name 'SFC' -Status 'OK' -Detail 'No integrity violations were found.'
    }
    elseif ($text -match 'successfully repaired') {
        Add-StepResult -Name 'SFC' -Status 'OK' -Detail 'SFC repaired system files.'
    }
    elseif ($text -match 'found corrupt files but was unable to fix') {
        Add-StepResult -Name 'SFC' -Status 'FAIL' -Detail 'SFC found corrupt files and could not repair all of them. See CBS.log.'
    }
    elseif ($code -eq 0) {
        Add-StepResult -Name 'SFC' -Status 'OK' -Detail 'SFC finished with exit code 0.'
    }
    else {
        Add-StepResult -Name 'SFC' -Status 'WARN' -Detail ("SFC finished with exit code {0}." -f $code)
    }
}

# Find real user profiles and service profiles from ProfileList.
function Get-RepairProfiles {
    $profiles = New-Object System.Collections.Generic.List[object]
    $listPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
    $skipNames = @('Default', 'Default User', 'Public', 'All Users', 'defaultuser0')

    foreach ($key in @(Get-ChildItem -LiteralPath $listPath -ErrorAction SilentlyContinue)) {
        $sid = $key.PSChildName
        $props = Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction SilentlyContinue
        if ($null -eq $props) {
            continue
        }

        $imagePath = $null
        if ($props.PSObject.Properties['ProfileImagePath']) {
            $imagePath = [string]$props.ProfileImagePath
        }
        if ([string]::IsNullOrWhiteSpace($imagePath)) {
            continue
        }

        $path = [Environment]::ExpandEnvironmentVariables($imagePath)
        $leaf = Split-Path -Path $path -Leaf
        $isUserSid = $sid -like 'S-1-5-21-*'
        $isServiceSid = @('S-1-5-18', 'S-1-5-19', 'S-1-5-20') -contains $sid

        if ($skipNames -contains $leaf) {
            continue
        }
        if (-not ($isUserSid -or $isServiceSid)) {
            continue
        }
        if (-not (Test-Path -LiteralPath $path)) {
            continue
        }

        $profiles.Add([pscustomobject]@{
            Sid       = $sid
            Path      = $path
            Name      = $leaf
            IsService = $isServiceSid
        }) | Out-Null
    }

    return $profiles
}

# Delete folder contents and skip junctions so cleanup stays inside the folder.
function Remove-DirectoryContents {
    param([string]$Path)

    $removed = 0
    $failed = 0
    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{ Removed = 0; Failed = 0; Missing = $true }
    }

    foreach ($item in @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue)) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            continue
        }
        try {
            Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop
            $removed++
        }
        catch {
            $failed++
        }
    }

    return [pscustomobject]@{ Removed = $removed; Failed = $failed; Missing = $false }
}

# Delete files that match one name pattern.
function Remove-MatchingFiles {
    param(
        [string]$Path,
        [string]$Filter
    )

    $removed = 0
    $failed = 0
    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{ Removed = 0; Failed = 0 }
    }

    Get-ChildItem -LiteralPath $Path -Filter $Filter -Force -ErrorAction SilentlyContinue | ForEach-Object {
        try {
            Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop
            $removed++
        }
        catch {
            $failed++
        }
    }

    return [pscustomobject]@{ Removed = $removed; Failed = $failed }
}

# Clear temp, Windows cache, dumps, shader caches, and thumbnail caches for one profile.
function Clear-OneProfileCache {
    param($UserProfile)

    $localAppData = Join-Path $UserProfile.Path 'AppData\Local'
    $targets = @(
        (Join-Path $localAppData 'Temp'),
        (Join-Path $localAppData 'Microsoft\Windows\INetCache'),
        (Join-Path $localAppData 'CrashDumps'),
        (Join-Path $localAppData 'D3DSCache'),
        (Join-Path $localAppData 'NVIDIA\DXCache'),
        (Join-Path $localAppData 'NVIDIA\GLCache'),
        (Join-Path $localAppData 'AMD\DxCache'),
        (Join-Path $localAppData 'AMD\DxcCache')
    )

    $removed = 0
    $failed = 0
    foreach ($target in $targets) {
        $result = Remove-DirectoryContents -Path $target
        $removed += $result.Removed
        $failed += $result.Failed
    }

    $explorer = Join-Path $localAppData 'Microsoft\Windows\Explorer'
    foreach ($filter in @('thumbcache_*.db', 'iconcache_*.db')) {
        $result = Remove-MatchingFiles -Path $explorer -Filter $filter
        $removed += $result.Removed
        $failed += $result.Failed
    }

    return [pscustomobject]@{ Removed = $removed; Failed = $failed }
}

# Return the Chromium-family browser data folders for one profile.
function Get-ChromiumUserDataRoots {
    param([string]$LocalAppData)

    return @(
        (Join-Path $LocalAppData 'Google\Chrome\User Data'),
        (Join-Path $LocalAppData 'Microsoft\Edge\User Data'),
        (Join-Path $LocalAppData 'BraveSoftware\Brave-Browser\User Data'),
        (Join-Path $LocalAppData 'Chromium\User Data'),
        (Join-Path $LocalAppData 'Vivaldi\User Data')
    )
}

# Return browser profile folders such as Default and Profile 1.
function Get-BrowserProfileDirectories {
    param([string]$UserDataRoot)

    $found = New-Object System.Collections.Generic.List[string]
    if (-not (Test-Path -LiteralPath $UserDataRoot)) {
        return $found
    }

    Get-ChildItem -LiteralPath $UserDataRoot -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
        $cache = Join-Path $_.FullName 'Cache'
        $codeCache = Join-Path $_.FullName 'Code Cache'
        $prefs = Join-Path $_.FullName 'Preferences'
        if ((Test-Path -LiteralPath $cache) -or (Test-Path -LiteralPath $codeCache) -or (Test-Path -LiteralPath $prefs)) {
            $found.Add($_.FullName) | Out-Null
        }
    }

    return $found
}

# Clear browser cache folders and leave bookmarks, passwords, history, and downloads.
function Clear-BrowserCaches {
    param($UserProfile)

    $localAppData = Join-Path $UserProfile.Path 'AppData\Local'
    $roaming = Join-Path $UserProfile.Path 'AppData\Roaming'
    $removed = 0
    $failed = 0

    foreach ($root in (Get-ChromiumUserDataRoots -LocalAppData $localAppData)) {
        foreach ($browserProfile in (Get-BrowserProfileDirectories -UserDataRoot $root)) {
            foreach ($relative in @('Cache', 'Code Cache', 'GPUCache', 'Cache\Cache_Data', 'Service Worker\CacheStorage')) {
                $result = Remove-DirectoryContents -Path (Join-Path $browserProfile $relative)
                $removed += $result.Removed
                $failed += $result.Failed
            }
        }
    }

    $operaRoots = @(
        (Join-Path $roaming 'Opera Software\Opera Stable'),
        (Join-Path $roaming 'Opera Software\Opera GX Stable')
    )
    foreach ($opera in $operaRoots) {
        foreach ($relative in @('Cache', 'Code Cache', 'GPUCache')) {
            $result = Remove-DirectoryContents -Path (Join-Path $opera $relative)
            $removed += $result.Removed
            $failed += $result.Failed
        }
    }

    $firefoxProfiles = Join-Path $localAppData 'Mozilla\Firefox\Profiles'
    if (Test-Path -LiteralPath $firefoxProfiles) {
        Get-ChildItem -LiteralPath $firefoxProfiles -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
            $result = Remove-DirectoryContents -Path (Join-Path $_.FullName 'cache2')
            $removed += $result.Removed
            $failed += $result.Failed
        }
    }

    return [pscustomobject]@{ Removed = $removed; Failed = $failed }
}

# Delete one file or folder when it exists.
function Remove-FileIfPresent {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{ Removed = 0; Failed = 0 }
    }

    try {
        Remove-Item -LiteralPath $Path -Force -Recurse -ErrorAction Stop
        return [pscustomobject]@{ Removed = 1; Failed = 0 }
    }
    catch {
        return [pscustomobject]@{ Removed = 0; Failed = 1 }
    }
}

# Remove cookies and saved sessions. This signs the browsers out of websites.
function Clear-BrowserSignInData {
    param($UserProfile)

    $localAppData = Join-Path $UserProfile.Path 'AppData\Local'
    $roaming = Join-Path $UserProfile.Path 'AppData\Roaming'
    $removed = 0
    $failed = 0

    $chromiumFiles = @(
        'Cookies',
        'Cookies-journal',
        'Network\Cookies',
        'Network\Cookies-journal',
        'Sessions',
        'Session Storage',
        'Current Session',
        'Current Tabs',
        'Last Session',
        'Last Tabs'
    )

    foreach ($root in (Get-ChromiumUserDataRoots -LocalAppData $localAppData)) {
        foreach ($browserProfile in (Get-BrowserProfileDirectories -UserDataRoot $root)) {
            foreach ($relative in $chromiumFiles) {
                $result = Remove-FileIfPresent -Path (Join-Path $browserProfile $relative)
                $removed += $result.Removed
                $failed += $result.Failed
            }
        }
    }

    foreach ($opera in @((Join-Path $roaming 'Opera Software\Opera Stable'), (Join-Path $roaming 'Opera Software\Opera GX Stable'))) {
        foreach ($relative in $chromiumFiles) {
            $result = Remove-FileIfPresent -Path (Join-Path $opera $relative)
            $removed += $result.Removed
            $failed += $result.Failed
        }
    }

    $firefoxProfiles = Join-Path $roaming 'Mozilla\Firefox\Profiles'
    $firefoxLocal = Join-Path $localAppData 'Mozilla\Firefox\Profiles'
    foreach ($firefoxRoot in @($firefoxProfiles, $firefoxLocal)) {
        if (-not (Test-Path -LiteralPath $firefoxRoot)) { continue }
        Get-ChildItem -LiteralPath $firefoxRoot -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
            foreach ($relative in @('cookies.sqlite', 'cookies.sqlite-wal', 'sessionstore.jsonlz4', 'sessionstore-backups')) {
                $result = Remove-FileIfPresent -Path (Join-Path $_.FullName $relative)
                $removed += $result.Removed
                $failed += $result.Failed
            }
        }
    }

    return [pscustomobject]@{ Removed = $removed; Failed = $failed }
}

# Clear caches for every profile, plus Windows temp and error-report leftovers.
function Clear-AllProfileCaches {
    param([switch]$IncludeSignInData)

    if (-not $script:RepairCmdlet.ShouldProcess('User profiles', 'Clear profile caches and browser caches')) {
        Add-StepResult -Name 'Profile caches' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $profiles = @(Get-RepairProfiles)
    Write-RepairLog -Message ("Profiles found: {0}" -f $profiles.Count) -Level 'STEP'
    $removed = 0
    $failed = 0

    foreach ($userProfile in $profiles) {
        Write-RepairLog -Message ("Clearing caches for {0} ({1})" -f $userProfile.Name, $userProfile.Path)
        $cache = Clear-OneProfileCache -UserProfile $userProfile
        $removed += $cache.Removed
        $failed += $cache.Failed

        if (-not $userProfile.IsService) {
            $browser = Clear-BrowserCaches -UserProfile $userProfile
            $removed += $browser.Removed
            $failed += $browser.Failed

            if ($IncludeSignInData) {
                $signIn = Clear-BrowserSignInData -UserProfile $userProfile
                $removed += $signIn.Removed
                $failed += $signIn.Failed
            }
        }
    }

    $windowsTemp = Remove-DirectoryContents -Path (Join-Path $env:SystemRoot 'Temp')
    $removed += $windowsTemp.Removed
    $failed += $windowsTemp.Failed

    try {
        if (Get-Command -Name 'Delete-DeliveryOptimizationCache' -ErrorAction SilentlyContinue) {
            Delete-DeliveryOptimizationCache -Force -ErrorAction Stop
            Write-RepairLog -Message 'Delivery Optimization cache cleared.'
        }
    }
    catch {
        Write-RepairLog -Message ("Delivery Optimization cache was not cleared: {0}" -f $_.Exception.Message) -Level 'WARN'
        $failed++
    }

    $werRoots = @(
        (Join-Path $env:ProgramData 'Microsoft\Windows\WER\ReportArchive'),
        (Join-Path $env:ProgramData 'Microsoft\Windows\WER\ReportQueue'),
        (Join-Path $env:ProgramData 'Microsoft\Windows\WER\Temp')
    )
    foreach ($wer in $werRoots) {
        $result = Remove-DirectoryContents -Path $wer
        $removed += $result.Removed
        $failed += $result.Failed
    }

    $detail = 'Cleared {0} cache items across {1} profiles. {2} items were in use or locked.' -f $removed, $profiles.Count, $failed
    if ($IncludeSignInData) {
        $detail = $detail + ' Browser cookies and saved sessions were included.'
    }
    if ($failed -gt 0) {
        Add-StepResult -Name 'Profile caches' -Status 'WARN' -Detail $detail
    }
    else {
        Add-StepResult -Name 'Profile caches' -Status 'OK' -Detail $detail
    }
}

# Collect recent disk, file-system, bugcheck, and Windows Update events.
function Get-RecentRepairEvents {
    $start = (Get-Date).AddDays(-7)
    $queries = @(
        @{ LogName = 'System'; ProviderName = 'disk'; Id = @(7, 51, 153) },
        @{ LogName = 'System'; ProviderName = 'Ntfs'; Id = @(55, 98, 130, 140) },
        @{ LogName = 'System'; Id = @(1001) },
        @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WindowsUpdateClient'; Level = @(2, 3) }
    )

    $events = New-Object System.Collections.Generic.List[object]
    foreach ($query in $queries) {
        $filter = @{
            LogName   = $query.LogName
            StartTime = $start
        }
        if ($query.ContainsKey('ProviderName')) { $filter.ProviderName = $query.ProviderName }
        if ($query.ContainsKey('Id')) { $filter.Id = $query.Id }
        if ($query.ContainsKey('Level')) { $filter.Level = $query.Level }

        try {
            Get-WinEvent -FilterHashtable $filter -MaxEvents 15 -ErrorAction Stop | ForEach-Object {
                $events.Add($_) | Out-Null
            }
        }
        catch {
            # No events for this filter is normal.
        }
    }

    return $events
}

# Save a text report for Full and Toolkit runs.
function Write-DiagnosticsReport {
    param([string]$Phase)

    if ($script:SelectedMode -eq 'Repair') {
        return $null
    }

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $path = Join-Path $script:ReportDirectory ("PetesRepair-{0}-{1}.txt" -f $Phase, $stamp)
    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    $freeNow = Get-SystemDriveFreeBytes
    $pending = @(Test-PendingReboot)
    $lines = New-Object System.Collections.Generic.List[string]

    $lines.Add('Pete''s Repair diagnostics') | Out-Null
    $lines.Add(('Phase: {0}' -f $Phase)) | Out-Null
    $lines.Add(('Generated: {0}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))) | Out-Null
    $lines.Add(('Mode: {0}' -f $script:SelectedMode)) | Out-Null
    $lines.Add(('Computer: {0}' -f $env:COMPUTERNAME)) | Out-Null
    $lines.Add(('Windows: {0} ({1})' -f $os.Caption, $os.Version)) | Out-Null
    $lines.Add(('Last boot: {0}' -f $os.LastBootUpTime)) | Out-Null
    $lines.Add(('Free space before: {0}' -f (Format-ByteSize $script:FreeBytesBefore))) | Out-Null
    $lines.Add(('Free space now: {0}' -f (Format-ByteSize $freeNow))) | Out-Null
    if ($pending.Count -gt 0) {
        $lines.Add(('Pending restart: {0}' -f ($pending -join ', '))) | Out-Null
    }
    else {
        $lines.Add('Pending restart: none detected') | Out-Null
    }

    $lines.Add('') | Out-Null
    $lines.Add('Step results') | Out-Null
    foreach ($step in $script:StepResults) {
        $lines.Add(('{0}: {1} - {2}' -f $step.Status, $step.Name, $step.Detail)) | Out-Null
    }

    $lines.Add('') | Out-Null
    $lines.Add('Recent disk, file system, bugcheck, and Windows Update events from the last 7 days') | Out-Null
    $events = @(Get-RecentRepairEvents)
    if ($events.Count -eq 0) {
        $lines.Add('No matching events were found.') | Out-Null
    }
    else {
        foreach ($event in ($events | Sort-Object TimeCreated -Descending)) {
            $message = ([string]$event.Message -replace '\s+', ' ').Trim()
            if ($message.Length -gt 240) {
                $message = $message.Substring(0, 240) + '...'
            }
            $lines.Add(('{0} {1} {2}: {3}' -f $event.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'), $event.ProviderName, $event.Id, $message)) | Out-Null
        }
    }

    $lines.Add('') | Out-Null
    $lines.Add(('DISM log: {0}' -f (Join-Path $env:SystemRoot 'Logs\DISM\dism.log'))) | Out-Null
    $lines.Add(('CBS log: {0}' -f (Join-Path $env:SystemRoot 'Logs\CBS\CBS.log'))) | Out-Null
    $lines.Add(('Run log: {0}' -f $script:LogFile)) | Out-Null

    Set-Content -LiteralPath $path -Value $lines -Encoding ASCII
    Write-RepairLog -Message ("Diagnostics report: {0}" -f $path)
    return $path
}

# Analyze and clean the component store. ResetBase runs only when requested.
function Invoke-ComponentStoreCleanup {
    if (-not $script:RepairCmdlet.ShouldProcess('Component store', 'Analyze and clean up superseded components')) {
        Add-StepResult -Name 'Component store cleanup' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $dism = Join-Path $env:SystemRoot 'System32\dism.exe'
    Invoke-NativeCommand -FilePath $dism -ArgumentList @('/Online', '/Cleanup-Image', '/AnalyzeComponentStore') -Name 'DISM AnalyzeComponentStore' -SuccessCodes @(0, 3010) | Out-Null
    Invoke-NativeCommand -FilePath $dism -ArgumentList @('/Online', '/Cleanup-Image', '/StartComponentCleanup') -Name 'DISM StartComponentCleanup' -SuccessCodes @(0, 3010) | Out-Null

    if ($ResetBase) {
        Invoke-NativeCommand -FilePath $dism -ArgumentList @('/Online', '/Cleanup-Image', '/StartComponentCleanup', '/ResetBase') -Name 'DISM ResetBase' -SuccessCodes @(0, 3010) | Out-Null
    }
}

# Reset Winsock and TCP/IP and flush DNS. The restart finishes the reset.
function Invoke-NetworkReset {
    if (-not $script:RepairCmdlet.ShouldProcess('Network stack', 'Reset Winsock and TCP/IP, then flush DNS')) {
        Add-StepResult -Name 'Network reset' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $netsh = Join-Path $env:SystemRoot 'System32\netsh.exe'
    $ipconfig = Join-Path $env:SystemRoot 'System32\ipconfig.exe'
    $winsock = Invoke-NativeCommand -FilePath $netsh -ArgumentList @('winsock', 'reset') -Name 'Winsock reset' -SuccessCodes @(0)
    $tcp = Invoke-NativeCommand -FilePath $netsh -ArgumentList @('int', 'ip', 'reset') -Name 'TCP/IP reset' -SuccessCodes @(0)
    $dns = Invoke-NativeCommand -FilePath $ipconfig -ArgumentList @('/flushdns') -Name 'DNS flush' -SuccessCodes @(0)

    if ($winsock -eq 0 -and $tcp -eq 0 -and $dns -eq 0) {
        Write-RepairLog -Message 'Network reset will finish during the restart.'
    }
}

# Verify the WMI repository and salvage it only when verification fails.
function Invoke-WmiRepair {
    if (-not $script:RepairCmdlet.ShouldProcess('WMI repository', 'Verify the repository and salvage it if verification fails')) {
        Add-StepResult -Name 'WMI' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $winmgmt = Join-Path $env:SystemRoot 'System32\wbem\winmgmt.exe'
    Write-RepairLog -Message 'Verifying the WMI repository.' -Level 'STEP'
    $verifyOutput = & $winmgmt /verifyrepository 2>&1
    $verifyText = (@($verifyOutput) | ForEach-Object { [string]$_ }) -join ' '
    Write-RepairLog -Message $verifyText

    if ($verifyText -match '\binconsistent\b') {
        Write-RepairLog -Message 'WMI repository is inconsistent. Starting salvage.' -Level 'WARN'
        $salvageOutput = & $winmgmt /salvagerepository 2>&1
        $salvageText = (@($salvageOutput) | ForEach-Object { [string]$_ }) -join ' '
        Write-RepairLog -Message $salvageText
        if ($LASTEXITCODE -eq 0) {
            Add-StepResult -Name 'WMI' -Status 'WARN' -Detail 'Repository was inconsistent and salvage was requested.'
        }
        else {
            Add-StepResult -Name 'WMI' -Status 'FAIL' -Detail $salvageText
        }
    }
    elseif ($verifyText -match '\bconsistent\b' -or $LASTEXITCODE -eq 0) {
        Add-StepResult -Name 'WMI' -Status 'OK' -Detail 'WMI repository is consistent.'
    }
    else {
        Add-StepResult -Name 'WMI' -Status 'WARN' -Detail $verifyText
    }
}

# Re-register installed Microsoft Store apps.
function Invoke-StoreRepair {
    if (-not $script:RepairCmdlet.ShouldProcess('Microsoft Store apps', 'Re-register installed Store apps')) {
        Add-StepResult -Name 'Store repair' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    if (-not (Get-Command -Name 'Get-AppxPackage' -ErrorAction SilentlyContinue)) {
        Add-StepResult -Name 'Store repair' -Status 'SKIP' -Detail 'Appx commands are not available on this Windows edition.'
        return
    }

    $ok = 0
    $failed = 0
    $packages = @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue)
    foreach ($package in $packages) {
        if ([string]::IsNullOrWhiteSpace([string]$package.InstallLocation)) {
            continue
        }
        $manifest = Join-Path $package.InstallLocation 'AppXManifest.xml'
        if (-not (Test-Path -LiteralPath $manifest)) {
            continue
        }
        try {
            Add-AppxPackage -DisableDevelopmentMode -Register $manifest -ErrorAction Stop
            $ok++
        }
        catch {
            $failed++
        }
    }

    if ($ok -eq 0 -and $failed -eq 0) {
        Add-StepResult -Name 'Store repair' -Status 'WARN' -Detail 'No Store packages were re-registered.'
    }
    elseif ($failed -gt 0) {
        Add-StepResult -Name 'Store repair' -Status 'WARN' -Detail ("Re-registered {0} packages. {1} packages could not be re-registered." -f $ok, $failed)
    }
    else {
        Add-StepResult -Name 'Store repair' -Status 'OK' -Detail ("Re-registered {0} packages." -f $ok)
    }
}

# Remove the Windows Search index so it rebuilds.
function Invoke-SearchRebuild {
    if (-not $script:RepairCmdlet.ShouldProcess('Windows Search', 'Rebuild the search index')) {
        Add-StepResult -Name 'Search rebuild' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $service = Get-Service -Name 'WSearch' -ErrorAction SilentlyContinue
    if ($null -eq $service) {
        Add-StepResult -Name 'Search rebuild' -Status 'SKIP' -Detail 'Windows Search is not installed.'
        return
    }

    $stopped = Stop-RepairService -Name 'WSearch'
    $index = Join-Path $env:ProgramData 'Microsoft\Search\Data\Applications\Windows\Windows.edb'
    $removed = $true
    if (Test-Path -LiteralPath $index) {
        try {
            Remove-Item -LiteralPath $index -Force -ErrorAction Stop
        }
        catch {
            $removed = $false
            Write-RepairLog -Message ("Could not delete the search index: {0}" -f $_.Exception.Message) -Level 'WARN'
        }
    }

    $started = Start-RepairService -Name 'WSearch'
    if ($stopped -and $removed -and $started) {
        Add-StepResult -Name 'Search rebuild' -Status 'OK' -Detail 'Search index was removed. Windows will rebuild it.'
    }
    elseif ($started) {
        Add-StepResult -Name 'Search rebuild' -Status 'WARN' -Detail 'Windows Search is running. The index file could not be fully removed.'
    }
    else {
        Add-StepResult -Name 'Search rebuild' -Status 'FAIL' -Detail 'Windows Search did not start again.'
    }
}

# Refresh Group Policy.
function Invoke-PolicyRefresh {
    if (-not $script:RepairCmdlet.ShouldProcess('Group Policy', 'Run gpupdate /force')) {
        Add-StepResult -Name 'Group Policy refresh' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $gpupdate = Join-Path $env:SystemRoot 'System32\gpupdate.exe'
    Invoke-NativeCommand -FilePath $gpupdate -ArgumentList @('/force') -Name 'Group Policy refresh' -SuccessCodes @(0) | Out-Null
}

# Schedule chkdsk /f /r on the system drive for the coming restart.
function Start-SystemDiskCheck {
    if (-not $script:RepairCmdlet.ShouldProcess($script:SystemDrive, 'Schedule chkdsk /f /r')) {
        Add-StepResult -Name 'CHKDSK' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    Write-RepairLog -Message ("Scheduling chkdsk /f /r on {0}." -f $script:SystemDrive) -Level 'STEP'
    $command = 'echo Y| chkdsk {0} /f /r' -f $script:SystemDrive
    $output = & cmd.exe /c $command 2>&1
    foreach ($line in @($output)) {
        $text = [string]$line
        if (-not [string]::IsNullOrWhiteSpace($text)) {
            Write-RepairLog -Message $text
        }
    }

    $joined = (@($output) | ForEach-Object { [string]$_ }) -join ' '
    if ($joined -match 'scheduled|next time the system restarts|cannot run because the volume is in use') {
        Add-StepResult -Name 'CHKDSK' -Status 'OK' -Detail 'chkdsk /f /r is scheduled for the restart.'
    }
    elseif ($LASTEXITCODE -eq 0) {
        Add-StepResult -Name 'CHKDSK' -Status 'OK' -Detail 'chkdsk finished.'
    }
    else {
        Add-StepResult -Name 'CHKDSK' -Status 'WARN' -Detail 'chkdsk did not clearly report that the scan was scheduled. The restart will still occur.'
    }
}

# Print the step results and free-space change.
function Write-RunSummary {
    Write-Host ''
    Write-RepairLog -Message 'Repair summary' -Level 'STEP'
    foreach ($step in $script:StepResults) {
        Write-RepairLog -Message ('{0}: {1} - {2}' -f $step.Status, $step.Name, $step.Detail)
    }

    $freeAfter = Get-SystemDriveFreeBytes
    Write-RepairLog -Message ('Free space before: {0}' -f (Format-ByteSize $script:FreeBytesBefore))
    Write-RepairLog -Message ('Free space after: {0}' -f (Format-ByteSize $freeAfter))
    Write-RepairLog -Message ('Elapsed: {0}' -f ((Get-Date) - $script:RunStarted))
}

# Delete this script after the run, matching the original batch file.
function Remove-RepairScript {
    if ($WhatIfPreference) {
        Write-RepairLog -Message 'WhatIf: the script would be deleted after the run.'
        return
    }

    # Delete only this script. Logs, reports, and the startup scan helper stay in ProgramData.
    if ($PSCommandPath) {
        try {
            Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction Stop
            Write-RepairLog -Message ("Deleted {0}" -f $PSCommandPath)
        }
        catch {
            Write-RepairLog -Message ("Could not delete {0}: {1}" -f $PSCommandPath, $_.Exception.Message) -Level 'WARN'
        }
    }
}

# Restart in 15 seconds.
function Start-RepairRestart {
    if ($WhatIfPreference) {
        Write-RepairLog -Message 'WhatIf: the computer would restart in 15 seconds.'
        return
    }

    Write-RepairLog -Message 'Restarting in 15 seconds.' -Level 'STEP'
    $shutdown = Join-Path $env:SystemRoot 'System32\shutdown.exe'
    & $shutdown /r /t 15 /c "Pete's Repair finished. Restarting in 15 seconds."
}

# Run the original repair flow: update task, cleanup, spooler, Windows Update, DISM, SFC.
function Invoke-RepairMode {
    $firstHandlers = @(
        'Active Setup Temp Folders',
        'Downloaded Program Files',
        'Internet Cache Files',
        'Memory Dump Files',
        'Old ChkDsk Files',
        'Previous Installations',
        'Recycle Bin',
        'Service Pack Cleanup',
        'System error memory dump files',
        'System error minidump files',
        'Temporary Files',
        'Temporary Setup Files',
        'Thumbnail Cache',
        'Upgrade Discarded Files'
    )
    $secondHandlers = @(
        'Update Cleanup',
        'Temporary Files'
    )

    Register-UpdateScanTask
    Invoke-DiskCleanup -Label 'Disk cleanup' -Handlers $firstHandlers
    Clear-PrintSpooler
    Reset-WindowsUpdateCache
    Invoke-DiskCleanup -Label 'Update cleanup' -Handlers $secondHandlers
    Invoke-ComponentRepair
    Invoke-SystemFileCheck
}

# Add profile caches, browser caches, and sign-in cleanup when Toolkit or -ClearSignInData is set.
function Invoke-FullExtras {
    $includeSignIn = $ClearSignInData -or ($script:SelectedMode -eq 'Toolkit')
    Clear-AllProfileCaches -IncludeSignInData:$includeSignIn
}

# Run the extra Toolkit repairs after Full mode.
function Invoke-ToolkitExtras {
    Invoke-ComponentStoreCleanup
    Invoke-StoreRepair
    Invoke-SearchRebuild
    Invoke-WmiRepair
    Invoke-PolicyRefresh
    Invoke-NetworkReset
}

# --- main ---
# Refuse to run anywhere except Windows. Elevation happens before any repair step.

if ($env:OS -ne 'Windows_NT') {
    Write-Host 'This script runs on Windows in Windows PowerShell 5.1.'
    exit 1
}

Request-Elevation
$script:RepairCmdlet = $PSCmdlet
Initialize-RepairLogging

try {
    Select-RepairMode
    Write-RepairLog -Message ("Mode: {0}" -f $script:SelectedMode) -Level 'STEP'

    Invoke-Preflight
    New-RepairRestorePoint
    Invoke-RepairMode

    if ($script:SelectedMode -eq 'Full' -or $script:SelectedMode -eq 'Toolkit') {
        Invoke-FullExtras
        Write-DiagnosticsReport -Phase 'after-cleanup' | Out-Null
    }
    elseif ($ClearSignInData) {
        Clear-AllProfileCaches -IncludeSignInData
    }

    if ($script:SelectedMode -eq 'Toolkit') {
        Invoke-ToolkitExtras
    }
    elseif ($ResetBase) {
        Invoke-ComponentStoreCleanup
    }

    if ($script:SelectedMode -eq 'Full' -or $script:SelectedMode -eq 'Toolkit') {
        Write-DiagnosticsReport -Phase 'final' | Out-Null
    }

    Write-RunSummary
    Start-SystemDiskCheck
    Start-RepairRestart
    Remove-RepairScript

    $failed = @($script:StepResults | Where-Object { $_.Status -eq 'FAIL' })
    if ($failed.Count -gt 0) {
        exit 1
    }
    exit 0
}
catch {
    Write-RepairLog -Message $_.Exception.Message -Level 'ERROR'
    exit 1
}
finally {
    if ($script:TranscriptStarted) {
        try { Stop-Transcript | Out-Null } catch { }
    }
}
