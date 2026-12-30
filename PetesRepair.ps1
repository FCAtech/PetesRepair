#Requires -Version 5.1
<#
.SYNOPSIS
    Pete's Repair - Windows cleanup and repair for Windows PowerShell 5.1.

.DESCRIPTION
    Copyright (c) 2026 Harold Neel

    Pete's Repair cleans and repairs a Windows PC. It elevates itself, runs the
    selected mode, writes a detailed log and a black-and-blue results.html report,
    and schedules that report to open the next time the user logs on.

    With no mode switch, a blue-on-black menu asks for the mode and any setting
    that was not passed as a switch. A mode switch skips the menu and uses
    defaults for settings that were not passed.

    Modes:
        Repair   Disk Cleanup, print spooler, Windows Update cache, DISM, SFC
        Full     Repair, every profile cache, browser caches
        Toolkit  Full, component store, network reset, WMI, Store, Search,
                 Group Policy, and browser cookies and saved sessions

    Every mode can also search, download, and install Windows updates.
    The default ending schedules chkdsk /f /r, restarts, and deletes this script.
    Copy the script before you run it.

.PARAMETER Help
    Show this help and exit. -? also shows help.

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

.PARAMETER IncludeDriverUpdates
    Include driver updates in the Windows Update download and install pass.

.PARAMETER LogDirectory
    Folder for the run log and transcript. Default: C:\ProgramData\PetesRepair\Logs

.PARAMETER ReportDirectory
    Folder for the timestamped HTML report and log copy. Default: C:\ProgramData\PetesRepair\Reports

.PARAMETER DesktopDirectory
    Folder that receives results.html and the desktop log copy. Default: the logged-on user's desktop.

.PARAMETER ResultsFileName
    Desktop report file name. Default: results.html

.PARAMETER StartupPauseSeconds
    Seconds to show the copyright banner before work starts. Default: 5. Use 0 to skip the pause.

.PARAMETER RebootDelaySeconds
    Seconds before the restart. Default: 15.

.PARAMETER SkipReboot
    Do not restart when the run finishes.

.PARAMETER SkipChkdsk
    Do not schedule a disk check.

.PARAMETER ChkdskFixOnly
    Schedule chkdsk /f without the /r surface scan.

.PARAMETER KeepScript
    Leave this script on disk after the run.

.PARAMETER SkipRestorePoint
    Do not create a restore point.

.PARAMETER SkipDiskCleanup
    Skip Disk Cleanup.

.PARAMETER SkipSpooler
    Skip print spooler cleanup.

.PARAMETER SkipUpdateReset
    Skip the Windows Update cache reset.

.PARAMETER SkipDism
    Skip DISM CheckHealth and RestoreHealth.

.PARAMETER SkipSfc
    Skip sfc /scannow.

.PARAMETER SkipProfileCleanup
    Skip profile cache cleanup.

.PARAMETER SkipBrowserCache
    Skip browser cache cleanup.

.PARAMETER SkipWindowsUpdate
    Skip searching, downloading, and installing Windows updates.

.PARAMETER SkipUpdateScanTask
    Do not register the startup Windows Update scan task.

.PARAMETER SkipOpenReportOnLogon
    Do not schedule results.html to open at the next logon.

.PARAMETER SkipOldUpdateFolderRemoval
    Leave renamed SoftwareDistribution and catroot2 folders on disk.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Full

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Toolkit -LogDirectory D:\RepairLogs -KeepScript -SkipReboot

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Help
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    # Show help and exit.
    [Alias('?')]
    [switch]$Help,

    # Mode switches skip the menu. Use only one of these.
    [switch]$Repair,
    [switch]$Full,
    [switch]$Toolkit,

    # Optional repair extras.
    [switch]$ResetBase,
    [switch]$ClearSignInData,
    [switch]$IncludeDriverUpdates,

    # Output locations.
    [string]$LogDirectory,
    [string]$ReportDirectory,
    [string]$DesktopDirectory,
    [string]$ResultsFileName = 'results.html',

    # Timing.
    [int]$StartupPauseSeconds = 5,
    [int]$RebootDelaySeconds = 15,

    # Ending and step switches. Omitted switches use the defaults, or the menu when no mode switch was passed.
    [switch]$SkipReboot,
    [switch]$SkipChkdsk,
    [switch]$ChkdskFixOnly,
    [switch]$KeepScript,
    [switch]$SkipRestorePoint,
    [switch]$SkipDiskCleanup,
    [switch]$SkipSpooler,
    [switch]$SkipUpdateReset,
    [switch]$SkipDism,
    [switch]$SkipSfc,
    [switch]$SkipProfileCleanup,
    [switch]$SkipBrowserCache,
    [switch]$SkipWindowsUpdate,
    [switch]$SkipUpdateScanTask,
    [switch]$SkipOpenReportOnLogon,
    [switch]$SkipOldUpdateFolderRemoval
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Continue'

$script:Version = '5.0'
$script:Copyright = 'Copyright (c) 2026 Harold Neel'
$programDataRoot = $env:ProgramData
if ([string]::IsNullOrWhiteSpace($programDataRoot)) {
    $programDataRoot = '.'
}
$script:RepairRoot = Join-Path $programDataRoot 'PetesRepair'
$script:LogDirectory = Join-Path $script:RepairRoot 'Logs'
$script:ReportDirectory = Join-Path $script:RepairRoot 'Reports'
$script:HelperPath = Join-Path $script:RepairRoot 'Start-WindowsUpdateScan.ps1'
$script:UpdateCheckPath = Join-Path $script:RepairRoot 'Check-FailedUpdates.ps1'
$script:UpdateManifestPath = Join-Path $script:RepairRoot 'update-check.json'
$script:LogFile = $null
$script:TranscriptFile = $null
$script:TranscriptStarted = $false
$script:StepResults = New-Object System.Collections.Generic.List[object]
$script:ErrorRecords = New-Object System.Collections.Generic.List[object]
$script:RunStarted = Get-Date
$script:StepStarted = Get-Date
$script:SelectedMode = ''
$script:SystemDrive = $env:SystemDrive
$script:FreeBytesBefore = $null
$script:FreeBytesAfter = $null
$script:LegacyTaskName = 'Check and Install Windows Updates on Reboot'
$script:UpdateTaskName = 'Pete''s Repair - Check for Windows Updates at Startup'
$script:ReportTaskName = 'Pete''s Repair - Open Results'
$script:RepairCmdlet = $null
$script:ReportWritten = $false
$script:DesktopHtml = $null
$script:DesktopLog = $null
$script:ReportHtml = $null
$script:FailedUpdateList = $null
$script:MenuDriven = $false
$script:ThemeSaved = $false
$script:OriginalForegroundColor = $null
$script:OriginalBackgroundColor = $null
$script:OriginalWindowTitle = $null

# Measured cleanup totals used by the log and the HTML report.
$script:Stats = @{
    DiskCleanupBytes   = [int64]0
    DirectDeleteBytes  = [int64]0
    ProfileBytes       = @{}
    ProfilesCleaned    = New-Object System.Collections.Generic.List[string]
    BrowsersFound      = New-Object System.Collections.Generic.List[string]
    LockedItems        = New-Object System.Collections.Generic.List[string]
    UpdatesFound       = 0
    UpdatesDownloaded  = 0
    UpdatesInstalled   = 0
    UpdatesFailed      = 0
    UpdateTitles       = New-Object System.Collections.Generic.List[string]
    UpdateAttempts     = New-Object System.Collections.Generic.List[object]
    DiskHealth         = New-Object System.Collections.Generic.List[string]
    PendingReboot      = New-Object System.Collections.Generic.List[string]
    WindowsCaption     = ''
    WindowsVersion     = ''
}

# Resolved run settings. Switches and the menu both write here.
$script:Settings = @{
    LogDirectory                 = $script:LogDirectory
    ReportDirectory              = $script:ReportDirectory
    DesktopDirectory             = ''
    ResultsFileName              = 'results.html'
    StartupPauseSeconds          = 5
    RebootDelaySeconds           = 15
    SkipReboot                   = $false
    SkipChkdsk                   = $false
    ChkdskFixOnly                = $false
    KeepScript                   = $false
    SkipRestorePoint             = $false
    SkipDiskCleanup              = $false
    SkipSpooler                  = $false
    SkipUpdateReset              = $false
    SkipDism                     = $false
    SkipSfc                      = $false
    SkipProfileCleanup           = $false
    SkipBrowserCache             = $false
    SkipWindowsUpdate            = $false
    SkipUpdateScanTask           = $false
    SkipOpenReportOnLogon        = $false
    SkipOldUpdateFolderRemoval   = $false
    ResetBase                    = $false
    ClearSignInData              = $false
    IncludeDriverUpdates         = $false
}

# Write one line to the console and to the run log.
function Write-RepairLog {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [ValidateSet('INFO', 'WARN', 'ERROR', 'STEP')]
        [string]$Level = 'INFO'
    )

    if ($Level -eq 'STEP') {
        $script:StepStarted = Get-Date
    }

    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    if ($script:LogFile) {
        Add-Content -LiteralPath $script:LogFile -Value $line -Encoding ASCII
    }

    switch ($Level) {
        'ERROR' { Write-Host $line -ForegroundColor Red }
        'WARN'  { Write-Host $line -ForegroundColor Yellow }
        'STEP'  { Write-Host $line -ForegroundColor Cyan }
        default { Write-Host $line -ForegroundColor Cyan }
    }
}

# Record an exception with its type and script stack so the log can be sent back for repair.
function Write-RepairError {
    param(
        [string]$Context,
        [System.Management.Automation.ErrorRecord]$ErrorRecord
    )

    $message = $ErrorRecord.Exception.Message
    $typeName = $ErrorRecord.Exception.GetType().FullName
    $stack = [string]$ErrorRecord.ScriptStackTrace
    Write-RepairLog -Message ("{0}: {1}: {2}" -f $Context, $typeName, $message) -Level 'ERROR'
    if (-not [string]::IsNullOrWhiteSpace($stack)) {
        Write-RepairLog -Message ("Stack: {0}" -f $stack) -Level 'ERROR'
    }
    $script:ErrorRecords.Add([pscustomobject]@{
        Context = $Context
        Type    = $typeName
        Message = $message
        Stack   = $stack
    }) | Out-Null
}

# Record the outcome of one repair step for the summary and the report.
function Add-StepResult {
    param(
        [string]$Name,
        [ValidateSet('OK', 'WARN', 'FAIL', 'SKIP')]
        [string]$Status,
        [string]$Detail
    )

    $duration = (Get-Date) - $script:StepStarted
    $script:StepResults.Add([pscustomobject]@{
        Name     = $Name
        Status   = $Status
        Detail   = $Detail
        Duration = $duration
    }) | Out-Null

    $level = 'INFO'
    if ($Status -eq 'WARN' -or $Status -eq 'SKIP') { $level = 'WARN' }
    if ($Status -eq 'FAIL') { $level = 'ERROR' }
    Write-RepairLog -Message ("{0}: {1} - {2} ({3:N1}s)" -f $Name, $Status, $Detail, $duration.TotalSeconds) -Level $level
}

# Return true when this process already has administrator rights.
function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Print every switch and what it does.
function Show-RepairHelp {
    $helpText = @"
Pete's Repair $($script:Version)
$($script:Copyright)

Run with no mode switch to use the blue-on-black menu.
Pass a mode switch to skip the menu.

  -Help                         Show this help and exit. -? also shows help.
  -Repair                       Run Repair mode and skip the menu.
  -Full                         Run Full mode and skip the menu.
  -Toolkit                      Run Toolkit mode and skip the menu.
  -ResetBase                    Run DISM /ResetBase. Installed updates can no longer be uninstalled.
  -ClearSignInData              Remove browser cookies and saved sessions outside Toolkit.
  -IncludeDriverUpdates         Download and install driver updates too.
  -LogDirectory <path>          Folder for the run log and transcript.
  -ReportDirectory <path>       Folder for the timestamped HTML report and log copy.
  -DesktopDirectory <path>      Folder for results.html and the desktop log copy.
  -ResultsFileName <name>       Desktop report file name. Default: results.html
  -StartupPauseSeconds <n>      Banner pause in seconds. Default: 5. Use 0 to skip.
  -RebootDelaySeconds <n>       Restart delay in seconds. Default: 15.
  -SkipReboot                   Do not restart when the run finishes.
  -SkipChkdsk                   Do not schedule a disk check.
  -ChkdskFixOnly                Schedule chkdsk /f without the /r surface scan.
  -KeepScript                   Leave this script on disk after the run.
  -SkipRestorePoint             Do not create a restore point.
  -SkipDiskCleanup              Skip Disk Cleanup.
  -SkipSpooler                  Skip print spooler cleanup.
  -SkipUpdateReset              Skip the Windows Update cache reset.
  -SkipDism                     Skip DISM CheckHealth and RestoreHealth.
  -SkipSfc                      Skip sfc /scannow.
  -SkipProfileCleanup           Skip profile cache cleanup.
  -SkipBrowserCache             Skip browser cache cleanup.
  -SkipWindowsUpdate            Skip Windows Update search, download, and install.
  -SkipUpdateScanTask           Do not register the startup Windows Update scan task.
  -SkipOpenReportOnLogon        Do not open the HTML report at the next logon.
  -SkipOldUpdateFolderRemoval   Leave renamed update cache folders on disk.
  -WhatIf                       Show planned actions. Do not change the PC, restart, or delete the script.

Examples:
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Full
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Toolkit -KeepScript -SkipReboot
"@
    Write-Host $helpText -ForegroundColor Cyan
}

# Rebuild the original switches so the elevated copy runs with the same settings.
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
        else {
            $parts.Add(('-{0}' -f $key)) | Out-Null
            $parts.Add(('"{0}"' -f $value)) | Out-Null
        }
    }

    if ($WhatIfPreference -and -not $PSBoundParameters.ContainsKey('WhatIf')) {
        $parts.Add('-WhatIf') | Out-Null
    }

    return ($parts -join ' ')
}

# Elevate without a script prompt. Windows UAC still appears when needed.
function Request-Elevation {
    if (Test-IsAdministrator) {
        return
    }

    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    try {
        $process = Start-Process -FilePath $powershell -Verb RunAs -ArgumentList (Get-RelaunchArgumentList) -Wait -PassThru
        Restore-RepairTheme
        exit $process.ExitCode
    }
    catch {
        Write-Host 'Windows did not grant administrator rights. The repair did not run.' -ForegroundColor Cyan
        Restore-RepairTheme
        exit 3
    }
}

# Return true when a switch or value was passed on the command line.
function Test-Bound {
    param([string]$Name)
    return $PSBoundParameters.ContainsKey($Name)
}

# Copy command-line values into the settings table.
function Import-BoundSettings {
    if (Test-Bound 'LogDirectory') { $script:Settings.LogDirectory = $LogDirectory }
    if (Test-Bound 'ReportDirectory') { $script:Settings.ReportDirectory = $ReportDirectory }
    if (Test-Bound 'DesktopDirectory') { $script:Settings.DesktopDirectory = $DesktopDirectory }
    if (Test-Bound 'ResultsFileName') { $script:Settings.ResultsFileName = $ResultsFileName }
    if (Test-Bound 'StartupPauseSeconds') { $script:Settings.StartupPauseSeconds = $StartupPauseSeconds }
    if (Test-Bound 'RebootDelaySeconds') { $script:Settings.RebootDelaySeconds = $RebootDelaySeconds }

    foreach ($name in @(
        'SkipReboot', 'SkipChkdsk', 'ChkdskFixOnly', 'KeepScript', 'SkipRestorePoint',
        'SkipDiskCleanup', 'SkipSpooler', 'SkipUpdateReset', 'SkipDism', 'SkipSfc',
        'SkipProfileCleanup', 'SkipBrowserCache', 'SkipWindowsUpdate', 'SkipUpdateScanTask',
        'SkipOpenReportOnLogon', 'SkipOldUpdateFolderRemoval', 'ResetBase', 'ClearSignInData',
        'IncludeDriverUpdates'
    )) {
        if (Test-Bound $name) {
            $script:Settings[$name] = [bool](Get-Variable -Name $name -ValueOnly)
        }
    }
}

# Find the desktop of the logged-on user, which can differ from an alternate admin desktop.
function Get-LoggedOnDesktop {
    if (-not [string]::IsNullOrWhiteSpace($script:Settings.DesktopDirectory)) {
        return $script:Settings.DesktopDirectory
    }

    try {
        $computer = Get-CimInstance -ClassName Win32_ComputerSystem
        $account = [string]$computer.UserName
        if (-not [string]::IsNullOrWhiteSpace($account)) {
            $userName = ($account -split '\\')[-1]
            $profilePath = Join-Path (Join-Path $env:SystemDrive 'Users') $userName
            $listPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'
            foreach ($key in @(Get-ChildItem -LiteralPath $listPath -ErrorAction SilentlyContinue)) {
                $props = Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction SilentlyContinue
                if ($null -eq $props -or -not $props.PSObject.Properties['ProfileImagePath']) { continue }
                $candidate = [Environment]::ExpandEnvironmentVariables([string]$props.ProfileImagePath)
                if ((Split-Path -Path $candidate -Leaf) -eq $userName -and (Test-Path -LiteralPath $candidate)) {
                    $profilePath = $candidate
                    break
                }
            }
            $desktop = Join-Path $profilePath 'Desktop'
            if (Test-Path -LiteralPath $desktop) {
                return $desktop
            }
        }
    }
    catch {
        Write-RepairLog -Message ("Could not resolve the logged-on desktop: {0}" -f $_.Exception.Message) -Level 'WARN'
    }

    return [Environment]::GetFolderPath('Desktop')
}

# Create the log folders and start a transcript for this run.
function Initialize-RepairLogging {
    $script:LogDirectory = $script:Settings.LogDirectory
    $script:ReportDirectory = $script:Settings.ReportDirectory
    New-Item -ItemType Directory -Path $script:LogDirectory -Force | Out-Null
    New-Item -ItemType Directory -Path $script:ReportDirectory -Force | Out-Null

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $script:LogFile = Join-Path $script:LogDirectory ("PetesRepair-{0}.log" -f $stamp)
    $script:TranscriptFile = Join-Path $script:LogDirectory ("PetesRepair-{0}-transcript.txt" -f $stamp)

    try {
        Start-Transcript -LiteralPath $script:TranscriptFile -Force | Out-Null
        $script:TranscriptStarted = $true
    }
    catch {
        $script:TranscriptStarted = $false
    }

    Write-RepairLog -Message ("Pete's Repair {0} started." -f $script:Version) -Level 'STEP'
    Write-RepairLog -Message $script:Copyright
    Write-RepairLog -Message ("Log file: {0}" -f $script:LogFile)
    Write-RepairLog -Message ("Transcript: {0}" -f $script:TranscriptFile)
    Write-RepairLog -Message ("PowerShell: {0}" -f $PSVersionTable.PSVersion)
    Write-RepairLog -Message ("User: {0}" -f [Security.Principal.WindowsIdentity]::GetCurrent().Name)
    Write-RepairLog -Message ("Command line switches: {0}" -f (($PSBoundParameters.Keys | Sort-Object) -join ', '))
}

# Switch the console to a black background and high-visibility blue text.
function Initialize-RepairTheme {
    if ($script:ThemeSaved) {
        return
    }

    try {
        $raw = $Host.UI.RawUI
        $script:OriginalForegroundColor = $raw.ForegroundColor
        $script:OriginalBackgroundColor = $raw.BackgroundColor
        try { $script:OriginalWindowTitle = $raw.WindowTitle } catch { $script:OriginalWindowTitle = $null }
        $raw.BackgroundColor = 'Black'
        $raw.ForegroundColor = 'Cyan'
        try { $raw.WindowTitle = "Pete's Repair" } catch { }
        $script:ThemeSaved = $true
        Clear-Host
    }
    catch {
        $script:ThemeSaved = $false
    }
}

# Put the console colors back when this window is reused.
function Restore-RepairTheme {
    if (-not $script:ThemeSaved) {
        return
    }

    try {
        $raw = $Host.UI.RawUI
        if ($null -ne $script:OriginalBackgroundColor) {
            $raw.BackgroundColor = $script:OriginalBackgroundColor
        }
        if ($null -ne $script:OriginalForegroundColor) {
            $raw.ForegroundColor = $script:OriginalForegroundColor
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$script:OriginalWindowTitle)) {
            try { $raw.WindowTitle = $script:OriginalWindowTitle } catch { }
        }
    }
    catch {
    }

    $script:ThemeSaved = $false
}

# Show the copyright banner and pause so it can be read.
function Show-RepairBanner {
    Write-Host ''
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host ("  PETE'S REPAIR  {0}" -f $script:Version) -ForegroundColor Cyan
    Write-Host ("  {0}" -f $script:Copyright) -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host ''

    $seconds = [int]$script:Settings.StartupPauseSeconds
    if ($seconds -gt 0) {
        Write-Host ("Starting in {0} seconds..." -f $seconds) -ForegroundColor Cyan
        Start-Sleep -Seconds $seconds
    }
}

# Ask a yes/no question. Enter keeps the current value.
function Read-YesNo {
    param(
        [string]$Prompt,
        [bool]$Current
    )

    $hint = 'Y/N'
    if ($Current) { $hint = 'Y/n' } else { $hint = 'y/N' }
    $answer = Read-Host ("{0} [{1}]" -f $Prompt, $hint)
    if ([string]::IsNullOrWhiteSpace($answer)) { return $Current }
    if ($answer -match '^[Yy]') { return $true }
    if ($answer -match '^[Nn]') { return $false }
    return $Current
}

# Let the menu change settings that were not passed as switches.
function Edit-RepairSettings {
    Write-Host ''
    Write-Host 'Settings. Press Enter to keep the value in brackets.' -ForegroundColor Cyan

    if (-not (Test-Bound 'LogDirectory')) {
        $answer = Read-Host ("Log folder [{0}]" -f $script:Settings.LogDirectory)
        if (-not [string]::IsNullOrWhiteSpace($answer)) { $script:Settings.LogDirectory = $answer }
    }
    if (-not (Test-Bound 'ReportDirectory')) {
        $answer = Read-Host ("Report folder [{0}]" -f $script:Settings.ReportDirectory)
        if (-not [string]::IsNullOrWhiteSpace($answer)) { $script:Settings.ReportDirectory = $answer }
    }
    if (-not (Test-Bound 'DesktopDirectory')) {
        $currentDesktop = Get-LoggedOnDesktop
        $answer = Read-Host ("Desktop folder [{0}]" -f $currentDesktop)
        if (-not [string]::IsNullOrWhiteSpace($answer)) { $script:Settings.DesktopDirectory = $answer }
    }
    if (-not (Test-Bound 'StartupPauseSeconds')) {
        $answer = Read-Host ("Startup pause seconds [{0}]" -f $script:Settings.StartupPauseSeconds)
        $parsed = 0
        if ([int]::TryParse($answer, [ref]$parsed) -and $parsed -ge 0) { $script:Settings.StartupPauseSeconds = $parsed }
    }
    if (-not (Test-Bound 'RebootDelaySeconds')) {
        $answer = Read-Host ("Restart delay seconds [{0}]" -f $script:Settings.RebootDelaySeconds)
        $parsed = 0
        if ([int]::TryParse($answer, [ref]$parsed) -and $parsed -ge 0) { $script:Settings.RebootDelaySeconds = $parsed }
    }

    if (-not (Test-Bound 'SkipWindowsUpdate')) { $script:Settings.SkipWindowsUpdate = -not (Read-YesNo -Prompt 'Download and install Windows updates?' -Current (-not $script:Settings.SkipWindowsUpdate)) }
    if (-not (Test-Bound 'SkipChkdsk')) { $script:Settings.SkipChkdsk = -not (Read-YesNo -Prompt 'Schedule a disk check?' -Current (-not $script:Settings.SkipChkdsk)) }
    if (-not $script:Settings.SkipChkdsk -and -not (Test-Bound 'ChkdskFixOnly')) {
        $surface = Read-YesNo -Prompt 'Include the chkdsk /r surface scan?' -Current (-not $script:Settings.ChkdskFixOnly)
        $script:Settings.ChkdskFixOnly = -not $surface
    }
    if (-not (Test-Bound 'SkipReboot')) { $script:Settings.SkipReboot = -not (Read-YesNo -Prompt 'Restart when the run finishes?' -Current (-not $script:Settings.SkipReboot)) }
    if (-not (Test-Bound 'KeepScript')) { $script:Settings.KeepScript = -not (Read-YesNo -Prompt 'Delete this script after a successful report?' -Current (-not $script:Settings.KeepScript)) }
    if (-not (Test-Bound 'SkipOpenReportOnLogon')) { $script:Settings.SkipOpenReportOnLogon = -not (Read-YesNo -Prompt 'Open the HTML report at the next logon?' -Current (-not $script:Settings.SkipOpenReportOnLogon)) }
    if (-not (Test-Bound 'ResetBase')) { $script:Settings.ResetBase = Read-YesNo -Prompt 'Run DISM /ResetBase?' -Current $script:Settings.ResetBase }
    if ($script:SelectedMode -ne 'Toolkit' -and -not (Test-Bound 'ClearSignInData')) {
        $script:Settings.ClearSignInData = Read-YesNo -Prompt 'Clear browser cookies and saved sessions?' -Current $script:Settings.ClearSignInData
    }
}

# Use -Repair, -Full, or -Toolkit when present. Otherwise show the blue-on-black menu.
function Select-RepairMode {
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
        $script:MenuDriven = $false
        return
    }

    $script:MenuDriven = $true
    Write-Host ''
    Write-Host '  Choose a mode' -ForegroundColor Cyan
    Write-Host '  1  Repair    ' -NoNewline -ForegroundColor Cyan
    Write-Host 'Disk cleanup, print spooler, Windows Update, DISM, and SFC' -ForegroundColor Cyan
    Write-Host '  2  Full      ' -NoNewline -ForegroundColor Cyan
    Write-Host 'Repair, plus every profile cache and browser cache' -ForegroundColor Cyan
    Write-Host '  3  Toolkit   ' -NoNewline -ForegroundColor Cyan
    Write-Host 'Full, plus component store, network, WMI, Store, Search, policy, and sign-in data' -ForegroundColor Cyan
    Write-Host '  H  Help      ' -NoNewline -ForegroundColor Cyan
    Write-Host 'Show every switch' -ForegroundColor Cyan
    Write-Host '  Q  Quit' -ForegroundColor Cyan
    Write-Host ''
    Write-Host '  Settings that were not passed as switches can be changed after the mode is chosen.' -ForegroundColor Cyan
    Write-Host '  The HTML report is scheduled to open at the next logon.' -ForegroundColor Cyan
    Write-Host ''

    while ($true) {
        $choice = Read-Host 'Choose a mode'
        switch -Regex ($choice.Trim()) {
            '^(1|Repair)$'  { $script:SelectedMode = 'Repair'; break }
            '^(2|Full)$'    { $script:SelectedMode = 'Full'; break }
            '^(3|Toolkit)$' { $script:SelectedMode = 'Toolkit'; break }
            '^(H|Help|\?)$' { Show-RepairHelp; continue }
            '^(Q|Quit)$'    {
                Write-Host 'Cancelled. The script was left in place.' -ForegroundColor Cyan
                Restore-RepairTheme
                exit 2
            }
            default { Write-Host 'Enter 1, 2, 3, H, or Q.' -ForegroundColor Yellow; continue }
        }
        break
    }

    $customize = Read-YesNo -Prompt 'Change log, report, restart, or cleanup settings?' -Current $false
    if ($customize) {
        Edit-RepairSettings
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

# Format a byte count for the log and the report.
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
    if ($value -ge 1KB) {
        return ('{0:N1} KB' -f ($value / 1KB))
    }
    return ('{0:N0} bytes' -f $value)
}

# Measure a file or folder before it is deleted. Junctions are skipped.
function Get-PathSizeBytes {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        return [int64]0
    }

    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($null -eq $item) {
        return [int64]0
    }
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        return [int64]0
    }
    if (-not $item.PSIsContainer) {
        return [int64]$item.Length
    }

    $sum = [int64]0
    Get-ChildItem -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object {
        if (-not $_.PSIsContainer -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            $sum += [int64]$_.Length
        }
    }
    return $sum
}

# Add bytes to the direct-delete total, and to a profile when one is named.
function Add-CleanedBytes {
    param(
        [int64]$Bytes,
        [string]$ProfileName
    )

    if ($Bytes -le 0) { return }
    $script:Stats.DirectDeleteBytes += $Bytes
    if (-not [string]::IsNullOrWhiteSpace($ProfileName)) {
        if (-not $script:Stats.ProfileBytes.ContainsKey($ProfileName)) {
            $script:Stats.ProfileBytes[$ProfileName] = [int64]0
        }
        $script:Stats.ProfileBytes[$ProfileName] += $Bytes
    }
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
    $script:Stats.WindowsCaption = [string]$os.Caption
    $script:Stats.WindowsVersion = [string]$os.Version
    Write-RepairLog -Message ("Windows: {0} ({1})" -f $os.Caption, $os.Version)
    Write-RepairLog -Message ("Computer: {0}" -f $env:COMPUTERNAME)

    $script:FreeBytesBefore = Get-SystemDriveFreeBytes
    Write-RepairLog -Message ("Free space on {0}: {1}" -f $script:SystemDrive, (Format-ByteSize $script:FreeBytesBefore))
    if ($null -ne $script:FreeBytesBefore -and $script:FreeBytesBefore -lt 10GB) {
        Write-RepairLog -Message 'Less than 10 GB is free. DISM and chkdsk may fail or take longer.' -Level 'WARN'
    }

    $pending = @(Test-PendingReboot)
    foreach ($reason in $pending) { $script:Stats.PendingReboot.Add($reason) | Out-Null }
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
            $script:Stats.DiskHealth.Add($line) | Out-Null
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
        $script:Stats.DiskHealth.Add('Physical disk health could not be read.') | Out-Null
    }
}

# Create a restore point before the repair changes the PC.
function New-RepairRestorePoint {
    if ($script:Settings.SkipRestorePoint) {
        Add-StepResult -Name 'Restore point' -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
    if (-not $script:RepairCmdlet.ShouldProcess($env:COMPUTERNAME, 'Create a restore point')) {
        Add-StepResult -Name 'Restore point' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    try {
        Checkpoint-Computer -Description 'Before Pete''s Repair' -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
        Add-StepResult -Name 'Restore point' -Status 'OK' -Detail 'Restore point created.'
    }
    catch {
        Write-RepairError -Context 'Restore point' -ErrorRecord $_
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
    if ($script:Settings.SkipUpdateScanTask) {
        Add-StepResult -Name 'Update scan task' -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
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
        Write-RepairError -Context 'Update scan task' -ErrorRecord $_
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

# Run Disk Cleanup and measure recovered space from the free-space change.
function Invoke-DiskCleanup {
    param(
        [string]$Label,
        [string[]]$Handlers
    )

    if ($script:Settings.SkipDiskCleanup) {
        Add-StepResult -Name $Label -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
    if (-not $script:RepairCmdlet.ShouldProcess('Disk Cleanup', $Label)) {
        Add-StepResult -Name $Label -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    try {
        $freeBefore = Get-SystemDriveFreeBytes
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
        $freeAfter = Get-SystemDriveFreeBytes
        $recovered = [int64]0
        if ($null -ne $freeBefore -and $null -ne $freeAfter -and $freeAfter -gt $freeBefore) {
            $recovered = [int64]($freeAfter - $freeBefore)
            $script:Stats.DiskCleanupBytes += $recovered
        }

        if ($finished) {
            Add-StepResult -Name $Label -Status 'OK' -Detail ("Disk Cleanup finished for {0} handlers and recovered {1}." -f $setCount, (Format-ByteSize $recovered))
        }
        else {
            Add-StepResult -Name $Label -Status 'WARN' -Detail 'Disk Cleanup was still running after 60 minutes. The script continued without stopping it.'
        }
    }
    catch {
        Write-RepairError -Context $Label -ErrorRecord $_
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
        Write-RepairLog -Message ("Stopped service {0}." -f $Name)
        return $true
    }
    catch {
        Write-RepairError -Context ("Stop service {0}" -f $Name) -ErrorRecord $_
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
        Write-RepairLog -Message ("Service {0} is running." -f $Name)
        return $true
    }
    catch {
        Write-RepairError -Context ("Start service {0}" -f $Name) -ErrorRecord $_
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
        Write-RepairError -Context ("Rename {0}" -f $Path) -ErrorRecord $_
        return $false
    }
}

# Stop the spooler, delete queued jobs, and start the spooler again.
function Clear-PrintSpooler {
    if ($script:Settings.SkipSpooler) {
        Add-StepResult -Name 'Print spooler' -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
    if (-not $script:RepairCmdlet.ShouldProcess('Print Spooler', 'Stop the spooler, clear queued jobs, and start it again')) {
        Add-StepResult -Name 'Print spooler' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $stopped = Stop-RepairService -Name 'Spooler'
    $queue = Join-Path $env:SystemRoot 'System32\spool\PRINTERS'
    $removed = 0
    $failed = 0
    $bytes = [int64]0
    if (Test-Path -LiteralPath $queue) {
        foreach ($item in @(Get-ChildItem -LiteralPath $queue -Force -ErrorAction SilentlyContinue)) {
            $size = Get-PathSizeBytes -Path $item.FullName
            try {
                Remove-Item -LiteralPath $item.FullName -Force -Recurse -ErrorAction Stop
                $removed++
                $bytes += $size
            }
            catch {
                $failed++
                $script:Stats.LockedItems.Add($item.FullName) | Out-Null
                Write-RepairLog -Message ("Locked spool file: {0}" -f $item.FullName) -Level 'WARN'
            }
        }
    }
    Add-CleanedBytes -Bytes $bytes

    $started = Start-RepairService -Name 'Spooler'
    if ($stopped -and $started -and $failed -eq 0) {
        Add-StepResult -Name 'Print spooler' -Status 'OK' -Detail ("Removed {0} queued spool files ({1})." -f $removed, (Format-ByteSize $bytes))
    }
    elseif ($started) {
        Add-StepResult -Name 'Print spooler' -Status 'WARN' -Detail ("Removed {0} spool files ({1}). {2} files were locked or the service stop was incomplete." -f $removed, (Format-ByteSize $bytes), $failed)
    }
    else {
        Add-StepResult -Name 'Print spooler' -Status 'FAIL' -Detail 'The spooler did not start again.'
    }
}

# Delete renamed update cache folders after the services are running again.
function Remove-OldUpdateFolders {
    if ($script:Settings.SkipOldUpdateFolderRemoval) {
        Add-StepResult -Name 'Old update folders' -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
    if (-not $script:RepairCmdlet.ShouldProcess('Windows Update cache', 'Delete renamed SoftwareDistribution and catroot2 folders')) {
        Add-StepResult -Name 'Old update folders' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $roots = @(
        (Join-Path $env:SystemRoot 'SoftwareDistribution.old-*'),
        (Join-Path $env:SystemRoot 'System32\catroot2.old-*')
    )
    $bytes = [int64]0
    $removed = 0
    $failed = 0
    foreach ($pattern in $roots) {
        foreach ($folder in @(Get-Item -Path $pattern -ErrorAction SilentlyContinue)) {
            $size = Get-PathSizeBytes -Path $folder.FullName
            try {
                Remove-Item -LiteralPath $folder.FullName -Recurse -Force -ErrorAction Stop
                $bytes += $size
                $removed++
                Write-RepairLog -Message ("Deleted {0} ({1})." -f $folder.FullName, (Format-ByteSize $size))
            }
            catch {
                $failed++
                $script:Stats.LockedItems.Add($folder.FullName) | Out-Null
                Write-RepairLog -Message ("Could not delete {0}: {1}" -f $folder.FullName, $_.Exception.Message) -Level 'WARN'
            }
        }
    }
    Add-CleanedBytes -Bytes $bytes

    if ($failed -eq 0) {
        Add-StepResult -Name 'Old update folders' -Status 'OK' -Detail ("Removed {0} renamed cache folders ({1})." -f $removed, (Format-ByteSize $bytes))
    }
    else {
        Add-StepResult -Name 'Old update folders' -Status 'WARN' -Detail ("Removed {0} folders ({1}). {2} folders were still locked." -f $removed, (Format-ByteSize $bytes), $failed)
    }
}

# Stop update services, rename the update caches, start the services, and remove the old folders.
function Reset-WindowsUpdateCache {
    if ($script:Settings.SkipUpdateReset) {
        Add-StepResult -Name 'Windows Update reset' -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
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

    Remove-OldUpdateFolders
}

# Run a Windows program, log its output, and record the exit code.
function Invoke-NativeCommand {
    param(
        [string]$FilePath,
        [string[]]$ArgumentList,
        [string]$Name,
        [int[]]$SuccessCodes = @(0)
    )

    Write-RepairLog -Message ("Starting {0}: {1} {2}" -f $Name, $FilePath, ($ArgumentList -join ' ')) -Level 'STEP'
    $output = & $FilePath @ArgumentList 2>&1
    $code = $LASTEXITCODE
    if ($null -eq $code) { $code = 0 }

    foreach ($line in @($output)) {
        $text = [string]$line
        if (-not [string]::IsNullOrWhiteSpace($text)) {
            Write-RepairLog -Message $text
        }
    }

    Write-RepairLog -Message ("{0} exit code: {1}" -f $Name, $code)
    if ($SuccessCodes -contains $code) {
        Add-StepResult -Name $Name -Status 'OK' -Detail ("Exit code {0}." -f $code)
        return $code
    }

    Add-StepResult -Name $Name -Status 'FAIL' -Detail ("Exit code {0}." -f $code)
    return $code
}

# Check the component store, then repair it with DISM RestoreHealth.
function Invoke-ComponentRepair {
    if ($script:Settings.SkipDism) {
        Add-StepResult -Name 'DISM' -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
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
    if ($script:Settings.SkipSfc) {
        Add-StepResult -Name 'SFC' -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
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
            Write-RepairLog -Message ("Profile path missing: {0}" -f $path) -Level 'WARN'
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

# Delete folder contents, measure the bytes first, and skip junctions.
function Remove-DirectoryContents {
    param(
        [string]$Path,
        [string]$ProfileName
    )

    $removed = 0
    $failed = 0
    $bytes = [int64]0
    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{ Removed = 0; Failed = 0; Bytes = [int64]0; Missing = $true }
    }

    foreach ($item in @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue)) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            continue
        }
        $size = Get-PathSizeBytes -Path $item.FullName
        try {
            Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop
            $removed++
            $bytes += $size
        }
        catch {
            $failed++
            $script:Stats.LockedItems.Add($item.FullName) | Out-Null
            Write-RepairLog -Message ("Locked item: {0} ({1})" -f $item.FullName, $_.Exception.Message) -Level 'WARN'
        }
    }

    Add-CleanedBytes -Bytes $bytes -ProfileName $ProfileName
    return [pscustomobject]@{ Removed = $removed; Failed = $failed; Bytes = $bytes; Missing = $false }
}

# Delete files that match one name pattern and measure their size first.
function Remove-MatchingFiles {
    param(
        [string]$Path,
        [string]$Filter,
        [string]$ProfileName
    )

    $removed = 0
    $failed = 0
    $bytes = [int64]0
    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{ Removed = 0; Failed = 0; Bytes = [int64]0 }
    }

    foreach ($item in @(Get-ChildItem -LiteralPath $Path -Filter $Filter -Force -ErrorAction SilentlyContinue)) {
        $size = Get-PathSizeBytes -Path $item.FullName
        try {
            Remove-Item -LiteralPath $item.FullName -Force -ErrorAction Stop
            $removed++
            $bytes += $size
        }
        catch {
            $failed++
            $script:Stats.LockedItems.Add($item.FullName) | Out-Null
            Write-RepairLog -Message ("Locked item: {0}" -f $item.FullName) -Level 'WARN'
        }
    }

    Add-CleanedBytes -Bytes $bytes -ProfileName $ProfileName
    return [pscustomobject]@{ Removed = $removed; Failed = $failed; Bytes = $bytes }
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
    $bytes = [int64]0
    foreach ($target in $targets) {
        $result = Remove-DirectoryContents -Path $target -ProfileName $UserProfile.Name
        $removed += $result.Removed
        $failed += $result.Failed
        $bytes += $result.Bytes
    }

    $explorer = Join-Path $localAppData 'Microsoft\Windows\Explorer'
    foreach ($filter in @('thumbcache_*.db', 'iconcache_*.db')) {
        $result = Remove-MatchingFiles -Path $explorer -Filter $filter -ProfileName $UserProfile.Name
        $removed += $result.Removed
        $failed += $result.Failed
        $bytes += $result.Bytes
    }

    return [pscustomobject]@{ Removed = $removed; Failed = $failed; Bytes = $bytes }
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

    foreach ($dir in @(Get-ChildItem -LiteralPath $UserDataRoot -Directory -Force -ErrorAction SilentlyContinue)) {
        $cache = Join-Path $dir.FullName 'Cache'
        $codeCache = Join-Path $dir.FullName 'Code Cache'
        $prefs = Join-Path $dir.FullName 'Preferences'
        if ((Test-Path -LiteralPath $cache) -or (Test-Path -LiteralPath $codeCache) -or (Test-Path -LiteralPath $prefs)) {
            $found.Add($dir.FullName) | Out-Null
        }
    }

    return $found
}

# Clear browser cache folders and leave bookmarks, passwords, history, and downloads.
function Clear-BrowserCaches {
    param($UserProfile)

    if ($script:Settings.SkipBrowserCache) {
        return [pscustomobject]@{ Removed = 0; Failed = 0; Bytes = [int64]0 }
    }

    $localAppData = Join-Path $UserProfile.Path 'AppData\Local'
    $roaming = Join-Path $UserProfile.Path 'AppData\Roaming'
    $removed = 0
    $failed = 0
    $bytes = [int64]0

    $browserRoots = @{
        'Chrome'   = (Join-Path $localAppData 'Google\Chrome\User Data')
        'Edge'     = (Join-Path $localAppData 'Microsoft\Edge\User Data')
        'Brave'    = (Join-Path $localAppData 'BraveSoftware\Brave-Browser\User Data')
        'Chromium' = (Join-Path $localAppData 'Chromium\User Data')
        'Vivaldi'  = (Join-Path $localAppData 'Vivaldi\User Data')
    }

    foreach ($browserName in $browserRoots.Keys) {
        $root = $browserRoots[$browserName]
        $browserProfiles = @(Get-BrowserProfileDirectories -UserDataRoot $root)
        if ($browserProfiles.Count -gt 0) {
            $label = '{0} ({1})' -f $browserName, $UserProfile.Name
            if (-not $script:Stats.BrowsersFound.Contains($label)) {
                $script:Stats.BrowsersFound.Add($label) | Out-Null
            }
        }
        foreach ($browserProfile in $browserProfiles) {
            foreach ($relative in @('Cache', 'Code Cache', 'GPUCache', 'Cache\Cache_Data', 'Service Worker\CacheStorage')) {
                $result = Remove-DirectoryContents -Path (Join-Path $browserProfile $relative) -ProfileName $UserProfile.Name
                $removed += $result.Removed
                $failed += $result.Failed
                $bytes += $result.Bytes
            }
        }
    }

    foreach ($opera in @(
        @{ Name = 'Opera'; Path = (Join-Path $roaming 'Opera Software\Opera Stable') },
        @{ Name = 'Opera GX'; Path = (Join-Path $roaming 'Opera Software\Opera GX Stable') }
    )) {
        if (Test-Path -LiteralPath $opera.Path) {
            $label = '{0} ({1})' -f $opera.Name, $UserProfile.Name
            if (-not $script:Stats.BrowsersFound.Contains($label)) {
                $script:Stats.BrowsersFound.Add($label) | Out-Null
            }
        }
        foreach ($relative in @('Cache', 'Code Cache', 'GPUCache')) {
            $result = Remove-DirectoryContents -Path (Join-Path $opera.Path $relative) -ProfileName $UserProfile.Name
            $removed += $result.Removed
            $failed += $result.Failed
            $bytes += $result.Bytes
        }
    }

    $firefoxProfiles = Join-Path $localAppData 'Mozilla\Firefox\Profiles'
    if (Test-Path -LiteralPath $firefoxProfiles) {
        $label = 'Firefox ({0})' -f $UserProfile.Name
        if (-not $script:Stats.BrowsersFound.Contains($label)) {
            $script:Stats.BrowsersFound.Add($label) | Out-Null
        }
        foreach ($firefoxProfile in @(Get-ChildItem -LiteralPath $firefoxProfiles -Directory -Force -ErrorAction SilentlyContinue)) {
            $result = Remove-DirectoryContents -Path (Join-Path $firefoxProfile.FullName 'cache2') -ProfileName $UserProfile.Name
            $removed += $result.Removed
            $failed += $result.Failed
            $bytes += $result.Bytes
        }
    }

    return [pscustomobject]@{ Removed = $removed; Failed = $failed; Bytes = $bytes }
}

# Delete one file or folder when it exists, and count its size.
function Remove-FileIfPresent {
    param(
        [string]$Path,
        [string]$ProfileName
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{ Removed = 0; Failed = 0; Bytes = [int64]0 }
    }

    $size = Get-PathSizeBytes -Path $Path
    try {
        Remove-Item -LiteralPath $Path -Force -Recurse -ErrorAction Stop
        Add-CleanedBytes -Bytes $size -ProfileName $ProfileName
        return [pscustomobject]@{ Removed = 1; Failed = 0; Bytes = $size }
    }
    catch {
        $script:Stats.LockedItems.Add($Path) | Out-Null
        Write-RepairLog -Message ("Locked item: {0}" -f $Path) -Level 'WARN'
        return [pscustomobject]@{ Removed = 0; Failed = 1; Bytes = [int64]0 }
    }
}

# Remove cookies and saved sessions. This signs the browsers out of websites.
function Clear-BrowserSignInData {
    param($UserProfile)

    $localAppData = Join-Path $UserProfile.Path 'AppData\Local'
    $roaming = Join-Path $UserProfile.Path 'AppData\Roaming'
    $removed = 0
    $failed = 0
    $bytes = [int64]0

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
                $result = Remove-FileIfPresent -Path (Join-Path $browserProfile $relative) -ProfileName $UserProfile.Name
                $removed += $result.Removed
                $failed += $result.Failed
                $bytes += $result.Bytes
            }
        }
    }

    foreach ($opera in @((Join-Path $roaming 'Opera Software\Opera Stable'), (Join-Path $roaming 'Opera Software\Opera GX Stable'))) {
        foreach ($relative in $chromiumFiles) {
            $result = Remove-FileIfPresent -Path (Join-Path $opera $relative) -ProfileName $UserProfile.Name
            $removed += $result.Removed
            $failed += $result.Failed
            $bytes += $result.Bytes
        }
    }

    $firefoxProfiles = Join-Path $roaming 'Mozilla\Firefox\Profiles'
    $firefoxLocal = Join-Path $localAppData 'Mozilla\Firefox\Profiles'
    foreach ($firefoxRoot in @($firefoxProfiles, $firefoxLocal)) {
        if (-not (Test-Path -LiteralPath $firefoxRoot)) { continue }
        foreach ($firefoxProfile in @(Get-ChildItem -LiteralPath $firefoxRoot -Directory -Force -ErrorAction SilentlyContinue)) {
            foreach ($relative in @('cookies.sqlite', 'cookies.sqlite-wal', 'sessionstore.jsonlz4', 'sessionstore-backups')) {
                $result = Remove-FileIfPresent -Path (Join-Path $firefoxProfile.FullName $relative) -ProfileName $UserProfile.Name
                $removed += $result.Removed
                $failed += $result.Failed
                $bytes += $result.Bytes
            }
        }
    }

    return [pscustomobject]@{ Removed = $removed; Failed = $failed; Bytes = $bytes }
}

# Clear caches for every profile, plus Windows temp and error-report leftovers.
function Clear-AllProfileCaches {
    param([switch]$IncludeSignInData)

    $runProfiles = -not $script:Settings.SkipProfileCleanup
    $runBrowsers = -not $script:Settings.SkipBrowserCache
    if (-not $runProfiles -and -not $runBrowsers -and -not $IncludeSignInData) {
        Add-StepResult -Name 'Profile caches' -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
    if (-not $script:RepairCmdlet.ShouldProcess('User profiles', 'Clear profile caches and browser caches')) {
        Add-StepResult -Name 'Profile caches' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $profiles = @(Get-RepairProfiles)
    Write-RepairLog -Message ("Profiles found: {0}" -f $profiles.Count) -Level 'STEP'
    $removed = 0
    $failed = 0
    $bytes = [int64]0

    foreach ($userProfile in $profiles) {
        Write-RepairLog -Message ("Clearing caches for {0} ({1})" -f $userProfile.Name, $userProfile.Path)
        $script:Stats.ProfilesCleaned.Add(('{0} - {1}' -f $userProfile.Name, $userProfile.Path)) | Out-Null

        if ($runProfiles) {
            $cache = Clear-OneProfileCache -UserProfile $userProfile
            $removed += $cache.Removed
            $failed += $cache.Failed
            $bytes += $cache.Bytes
        }

        if (-not $userProfile.IsService) {
            if ($runBrowsers) {
                $browser = Clear-BrowserCaches -UserProfile $userProfile
                $removed += $browser.Removed
                $failed += $browser.Failed
                $bytes += $browser.Bytes
            }

            if ($IncludeSignInData) {
                $signIn = Clear-BrowserSignInData -UserProfile $userProfile
                $removed += $signIn.Removed
                $failed += $signIn.Failed
                $bytes += $signIn.Bytes
            }
        }

        $profileBytes = [int64]0
        if ($script:Stats.ProfileBytes.ContainsKey($userProfile.Name)) {
            $profileBytes = [int64]$script:Stats.ProfileBytes[$userProfile.Name]
        }
        Write-RepairLog -Message ("Profile {0} cleaned {1}." -f $userProfile.Name, (Format-ByteSize $profileBytes))
    }

    $windowsTemp = Remove-DirectoryContents -Path (Join-Path $env:SystemRoot 'Temp')
    $removed += $windowsTemp.Removed
    $failed += $windowsTemp.Failed
    $bytes += $windowsTemp.Bytes

    try {
        if (Get-Command -Name 'Delete-DeliveryOptimizationCache' -ErrorAction SilentlyContinue) {
            Delete-DeliveryOptimizationCache -Force -ErrorAction Stop
            Write-RepairLog -Message 'Delivery Optimization cache cleared.'
        }
    }
    catch {
        Write-RepairError -Context 'Delivery Optimization cache' -ErrorRecord $_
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
        $bytes += $result.Bytes
    }

    $detail = 'Cleared {0} cache items ({1}) across {2} profiles. {3} items were in use or locked.' -f $removed, (Format-ByteSize $bytes), $profiles.Count, $failed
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

# Return the KB labels for one Windows Update, or an empty list when none are named.
function Get-UpdateKbLabels {
    param($Update)

    $labels = New-Object System.Collections.Generic.List[string]
    try {
        foreach ($id in @($Update.KBArticleIDs)) {
            $text = [string]$id
            if (-not [string]::IsNullOrWhiteSpace($text)) {
                if ($text -notmatch '^KB') { $text = 'KB' + $text }
                if (-not $labels.Contains($text)) { $labels.Add($text) | Out-Null }
            }
        }
    }
    catch {
        # Some updates do not expose KBArticleIDs.
    }

    if ($labels.Count -eq 0 -and ([string]$Update.Title -match 'KB\d+')) {
        $labels.Add($Matches[0]) | Out-Null
    }

    return @($labels)
}

# Search, download, and install Windows updates, and record the titles and counts.
function Install-WindowsUpdates {
    if ($script:Settings.SkipWindowsUpdate) {
        Add-StepResult -Name 'Windows Update' -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
    if (-not $script:RepairCmdlet.ShouldProcess('Windows Update', 'Search, download, and install updates')) {
        Add-StepResult -Name 'Windows Update' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    try {
        Write-RepairLog -Message 'Searching for Windows updates.' -Level 'STEP'
        $session = New-Object -ComObject Microsoft.Update.Session
        $searcher = $session.CreateUpdateSearcher()
        $criteria = "IsInstalled=0 and IsHidden=0 and Type='Software'"
        if ($script:Settings.IncludeDriverUpdates) {
            $criteria = 'IsInstalled=0 and IsHidden=0'
        }
        $searchResult = $searcher.Search($criteria)
        $script:Stats.UpdatesFound = [int]$searchResult.Updates.Count
        Write-RepairLog -Message ("Windows Update found {0} updates." -f $script:Stats.UpdatesFound)

        if ($searchResult.Updates.Count -eq 0) {
            Add-StepResult -Name 'Windows Update' -Status 'OK' -Detail 'No applicable updates were found.'
            return
        }

        $toInstall = New-Object -ComObject Microsoft.Update.UpdateColl
        foreach ($update in $searchResult.Updates) {
            $title = [string]$update.Title
            $kbs = @(Get-UpdateKbLabels -Update $update)
            $script:Stats.UpdateTitles.Add($title) | Out-Null
            Write-RepairLog -Message ("Update: {0}" -f $title)
            if (-not $update.EulaAccepted) {
                $update.AcceptEula()
            }
            [void]$toInstall.Add($update)
            $script:Stats.UpdateAttempts.Add([pscustomobject]@{
                Title            = $title
                KBs              = $kbs
                ImmediateResult  = 0
            }) | Out-Null
        }

        $downloader = $session.CreateUpdateDownloader()
        $downloader.Updates = $toInstall
        $downloadResult = $downloader.Download()
        $downloaded = 0
        foreach ($update in $toInstall) {
            if ($update.IsDownloaded) { $downloaded++ }
        }
        $script:Stats.UpdatesDownloaded = $downloaded
        Write-RepairLog -Message ("Windows Update download result: {0}. Downloaded {1}." -f $downloadResult.ResultCode, $downloaded)

        $installer = $session.CreateUpdateInstaller()
        $installer.Updates = $toInstall
        $installResult = $installer.Install()
        $installed = 0
        $failed = 0
        for ($i = 0; $i -lt $toInstall.Count; $i++) {
            $one = $installResult.GetUpdateResult($i)
            $resultCode = [int]$one.ResultCode
            if ($i -lt $script:Stats.UpdateAttempts.Count) {
                $script:Stats.UpdateAttempts[$i].ImmediateResult = $resultCode
            }
            # 2 succeeded and 3 succeeded with errors. A reboot can still finish those.
            if ($resultCode -eq 2 -or $resultCode -eq 3) {
                $installed++
            }
            else {
                $failed++
                Write-RepairLog -Message ("Update did not finish: {0} (result {1}, HRESULT {2})" -f $toInstall.Item($i).Title, $resultCode, $one.HResult) -Level 'WARN'
            }
        }
        $script:Stats.UpdatesInstalled = $installed
        $script:Stats.UpdatesFailed = $failed

        $detail = 'Found {0}, downloaded {1}, installed {2}, failed before restart {3}.' -f $script:Stats.UpdatesFound, $downloaded, $installed, $failed
        if (-not $script:Settings.SkipReboot) {
            $detail = $detail + ' Failed KBs are checked again after the restart.'
        }
        if ($failed -gt 0) {
            Add-StepResult -Name 'Windows Update' -Status 'WARN' -Detail $detail
        }
        else {
            Add-StepResult -Name 'Windows Update' -Status 'OK' -Detail $detail
        }
    }
    catch {
        Write-RepairError -Context 'Windows Update' -ErrorRecord $_
        Add-StepResult -Name 'Windows Update' -Status 'FAIL' -Detail $_.Exception.Message
    }
}

# Write the post-restart checker. The main script may already be deleted by then.
function Write-FailedUpdateChecker {
    if ($script:Settings.SkipWindowsUpdate -or $script:Stats.UpdateAttempts.Count -eq 0) {
        return
    }
    if ($WhatIfPreference) {
        Write-RepairLog -Message 'WhatIf: the failed-update checker would be written.'
        return
    }

    $checker = @'
param(
    [switch]$OpenReport
)

$ErrorActionPreference = "Continue"
$manifestPath = Join-Path $env:ProgramData "PetesRepair\update-check.json"
$logPath = Join-Path $env:ProgramData "PetesRepair\Logs\FailedUpdateCheck.log"

function Write-CheckLog([string]$Message) {
    $line = "{0} {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
    $folder = Split-Path -Parent $logPath
    if (-not (Test-Path -LiteralPath $folder)) {
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
    }
    Add-Content -LiteralPath $logPath -Value $line -Encoding ASCII
}

function Get-JsonList($Value) {
    if ($null -eq $Value) { return @() }
    if ($Value -is [string]) { return @($Value) }
    return @($Value)
}

function ConvertTo-HtmlText([string]$Text) {
    if ($null -eq $Text) { return "" }
    return [System.Net.WebUtility]::HtmlEncode($Text)
}

function Get-FailedUpdateLabels($Manifest) {
    $failed = New-Object System.Collections.Generic.List[string]
    $runStarted = [datetime]$Manifest.RunStarted
    $history = @()
    $installedTitles = @()
    $historyOk = $false

    try {
        $session = New-Object -ComObject Microsoft.Update.Session
        $searcher = $session.CreateUpdateSearcher()
        $count = [int]$searcher.GetTotalHistoryCount()
        if ($count -gt 0) {
            $take = [Math]::Min($count, 300)
            $rawHistory = $searcher.QueryHistory(0, $take)
            for ($h = 0; $h -lt $rawHistory.Count; $h++) {
                $history += $rawHistory.Item($h)
            }
        }
        $installed = $searcher.Search("IsInstalled=1 and IsHidden=0")
        for ($u = 0; $u -lt $installed.Updates.Count; $u++) {
            $installedTitles += [string]$installed.Updates.Item($u).Title
        }
        $historyOk = $true
    }
    catch {
        Write-CheckLog ("Windows Update history could not be read: {0}" -f $_.Exception.Message)
    }

    foreach ($attempt in @(Get-JsonList $Manifest.Updates)) {
        $title = [string]$attempt.Title
        $labels = @(Get-JsonList $attempt.KBs)
        if ($labels.Count -eq 0) { $labels = @($title) }

        $latest = $null
        foreach ($entry in $history) {
            if ($null -eq $entry) { continue }
            if ([datetime]$entry.Date -lt $runStarted.AddMinutes(-5)) { continue }
            $entryTitle = [string]$entry.Title
            $matched = ($entryTitle -eq $title)
            if (-not $matched) {
                foreach ($kb in $labels) {
                    if ($kb -and $entryTitle -like ("*{0}*" -f $kb)) { $matched = $true; break }
                }
            }
            if ($matched) { $latest = $entry; break }
        }

        $isFailed = $false
        if ($historyOk -and $null -ne $latest) {
            $code = [int]$latest.ResultCode
            if ($code -eq 4 -or $code -eq 5) { $isFailed = $true }
        }
        elseif ($historyOk) {
            $nowInstalled = $false
            foreach ($installedTitle in $installedTitles) {
                if ($installedTitle -eq $title) { $nowInstalled = $true; break }
            }
            if (-not $nowInstalled) { $isFailed = $true }
        }
        else {
            $immediate = 0
            [void][int]::TryParse([string]$attempt.ImmediateResult, [ref]$immediate)
            if ($immediate -ne 2 -and $immediate -ne 3) { $isFailed = $true }
        }

        if ($isFailed) {
            foreach ($label in $labels) {
                if (-not [string]::IsNullOrWhiteSpace($label) -and -not $failed.Contains($label)) {
                    $failed.Add($label) | Out-Null
                }
            }
            Write-CheckLog ("Failed update: {0}" -f ($labels -join ", "))
        }
    }

    return @($failed)
}

function Update-ReportFile([string]$Path, [string[]]$FailedLabels) {
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)) {
        return
    }

    if ($FailedLabels.Count -eq 0) {
        $block = "<p>No Windows updates failed.</p>"
    }
    else {
        $items = New-Object System.Collections.Generic.List[string]
        foreach ($label in $FailedLabels) {
            $items.Add(("<li>{0}</li>" -f (ConvertTo-HtmlText $label))) | Out-Null
        }
        $block = "<ul class=`"fail-list`">`r`n" + ($items -join "`r`n") + "`r`n</ul>"
    }

    $html = Get-Content -LiteralPath $Path -Raw
    $pattern = "(?s)<!-- FAILED_UPDATES_BEGIN -->.*?<!-- FAILED_UPDATES_END -->"
    $replacement = "<!-- FAILED_UPDATES_BEGIN -->`r`n$block`r`n<!-- FAILED_UPDATES_END -->"
    $updated = [regex]::Replace($html, $pattern, $replacement)
    $updated = [regex]::Replace($updated, "(?s)<!-- FAILED_COUNT_BEGIN -->.*?<!-- FAILED_COUNT_END -->", ("<!-- FAILED_COUNT_BEGIN -->{0}<!-- FAILED_COUNT_END -->" -f $FailedLabels.Count))
    Set-Content -LiteralPath $Path -Value $updated -Encoding UTF8
}

if (-not (Test-Path -LiteralPath $manifestPath)) {
    Write-CheckLog "No update-check manifest was found."
    exit 0
}

$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$failedLabels = @(Get-FailedUpdateLabels -Manifest $manifest)

$listPath = [string]$manifest.FailedListPath
if (-not [string]::IsNullOrWhiteSpace($listPath)) {
    $listFolder = Split-Path -Parent $listPath
    if (-not (Test-Path -LiteralPath $listFolder)) {
        New-Item -ItemType Directory -Path $listFolder -Force | Out-Null
    }
    if ($failedLabels.Count -eq 0) {
        Set-Content -LiteralPath $listPath -Value "No Windows updates failed." -Encoding ASCII
    }
    else {
        Set-Content -LiteralPath $listPath -Value $failedLabels -Encoding ASCII
    }
}

foreach ($report in @(Get-JsonList $manifest.Reports)) {
    try { Update-ReportFile -Path $report -FailedLabels $failedLabels }
    catch { Write-CheckLog ("Could not update {0}: {1}" -f $report, $_.Exception.Message) }
}

$summary = "Failed Windows updates: {0}" -f $failedLabels.Count
Write-CheckLog $summary
foreach ($label in $failedLabels) {
    Write-CheckLog $label
}

if ($OpenReport) {
    $desktopReport = [string]$manifest.DesktopReport
    if (-not [string]::IsNullOrWhiteSpace($desktopReport) -and (Test-Path -LiteralPath $desktopReport)) {
        Start-Process -FilePath $desktopReport
    }
}
'@
    Set-Content -LiteralPath $script:UpdateCheckPath -Value $checker -Encoding ASCII
    Write-RepairLog -Message ("Failed-update checker: {0}" -f $script:UpdateCheckPath)
}

# Save the updates from this run so the checker can name any KB that failed after restart.
function Write-UpdateCheckManifest {
    if ($script:Settings.SkipWindowsUpdate -or $script:Stats.UpdateAttempts.Count -eq 0) {
        return
    }
    if ($WhatIfPreference -or -not $script:ReportWritten) {
        return
    }

    $updates = @()
    foreach ($attempt in $script:Stats.UpdateAttempts) {
        $updates += @{
            Title            = [string]$attempt.Title
            KBs              = @($attempt.KBs)
            ImmediateResult  = [int]$attempt.ImmediateResult
        }
    }

    $reports = @()
    if ($script:DesktopHtml) { $reports += $script:DesktopHtml }
    if ($script:ReportHtml) { $reports += $script:ReportHtml }

    $manifest = @{
        RunStarted      = $script:RunStarted.ToString('o')
        DesktopReport   = [string]$script:DesktopHtml
        FailedListPath  = [string]$script:FailedUpdateList
        Reports         = $reports
        Updates         = $updates
    }
    $manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $script:UpdateManifestPath -Encoding UTF8
    Write-RepairLog -Message ("Update check manifest: {0}" -f $script:UpdateManifestPath)
}

# Run the checker now. Used when the restart is skipped, and safe to repeat after logon.
function Invoke-FailedUpdateCheck {
    param([switch]$OpenReport)

    if (-not (Test-Path -LiteralPath $script:UpdateCheckPath)) {
        return
    }

    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $argument = '-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $script:UpdateCheckPath
    if ($OpenReport) { $argument += ' -OpenReport' }
    $process = Start-Process -FilePath $powershell -ArgumentList $argument -Wait -PassThru -WindowStyle Hidden
    Write-RepairLog -Message ("Failed-update check exit code: {0}" -f $process.ExitCode)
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

# Escape text for the HTML report.
function ConvertTo-HtmlText {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    return [System.Net.WebUtility]::HtmlEncode($Text)
}

# Build the black-and-blue HTML report. CSS is embedded in the file.
function New-ResultsHtml {
    $freeAfter = Get-SystemDriveFreeBytes
    $script:FreeBytesAfter = $freeAfter
    $totalCleaned = [int64]$script:Stats.DiskCleanupBytes + [int64]$script:Stats.DirectDeleteBytes
    $elapsed = (Get-Date) - $script:RunStarted
    $pendingText = 'none detected'
    if ($script:Stats.PendingReboot.Count -gt 0) {
        $pendingText = ($script:Stats.PendingReboot -join ', ')
    }

    $profileRows = New-Object System.Text.StringBuilder
    if ($script:Stats.ProfileBytes.Count -eq 0) {
        [void]$profileRows.Append('<tr><td colspan="2">No profile cleanup ran in this mode.</td></tr>')
    }
    else {
        foreach ($name in ($script:Stats.ProfileBytes.Keys | Sort-Object)) {
            [void]$profileRows.Append(('<tr><td>{0}</td><td>{1}</td></tr>' -f (ConvertTo-HtmlText $name), (ConvertTo-HtmlText (Format-ByteSize $script:Stats.ProfileBytes[$name]))))
        }
    }

    $stepRows = New-Object System.Text.StringBuilder
    foreach ($step in $script:StepResults) {
        $css = 'ok'
        if ($step.Status -eq 'WARN' -or $step.Status -eq 'SKIP') { $css = 'warn' }
        if ($step.Status -eq 'FAIL') { $css = 'fail' }
        [void]$stepRows.Append(('<tr class="{0}"><td>{1}</td><td>{2}</td><td>{3}</td><td>{4:N1}s</td></tr>' -f $css, (ConvertTo-HtmlText $step.Name), (ConvertTo-HtmlText $step.Status), (ConvertTo-HtmlText $step.Detail), $step.Duration.TotalSeconds))
    }

    $updateRows = New-Object System.Text.StringBuilder
    if ($script:Stats.UpdateTitles.Count -eq 0) {
        [void]$updateRows.Append('<li>No update titles were recorded.</li>')
    }
    else {
        foreach ($title in $script:Stats.UpdateTitles) {
            [void]$updateRows.Append(('<li>{0}</li>' -f (ConvertTo-HtmlText $title)))
        }
    }

    $lockedRows = New-Object System.Text.StringBuilder
    if ($script:Stats.LockedItems.Count -eq 0) {
        [void]$lockedRows.Append('<li>No locked items were recorded.</li>')
    }
    else {
        foreach ($locked in $script:Stats.LockedItems) {
            [void]$lockedRows.Append(('<li>{0}</li>' -f (ConvertTo-HtmlText $locked)))
        }
    }

    $errorRows = New-Object System.Text.StringBuilder
    if ($script:ErrorRecords.Count -eq 0) {
        [void]$errorRows.Append('<li>No captured exceptions.</li>')
    }
    else {
        foreach ($err in $script:ErrorRecords) {
            [void]$errorRows.Append(('<li><strong>{0}</strong>: {1}<br>{2}</li>' -f (ConvertTo-HtmlText $err.Context), (ConvertTo-HtmlText $err.Message), (ConvertTo-HtmlText $err.Stack)))
        }
    }

    $eventRows = New-Object System.Text.StringBuilder
    $events = @(Get-RecentRepairEvents)
    if ($events.Count -eq 0) {
        [void]$eventRows.Append('<li>No matching events were found.</li>')
    }
    else {
        foreach ($event in ($events | Sort-Object TimeCreated -Descending)) {
            $message = ([string]$event.Message -replace '\s+', ' ').Trim()
            if ($message.Length -gt 240) { $message = $message.Substring(0, 240) + '...' }
            [void]$eventRows.Append(('<li>{0} {1} {2}: {3}</li>' -f (ConvertTo-HtmlText $event.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss')), (ConvertTo-HtmlText $event.ProviderName), $event.Id, (ConvertTo-HtmlText $message)))
        }
    }

    $diskText = 'Disk health was not recorded.'
    if ($script:Stats.DiskHealth.Count -gt 0) { $diskText = ($script:Stats.DiskHealth -join '; ') }
    $profileList = 'None'
    if ($script:Stats.ProfilesCleaned.Count -gt 0) { $profileList = ($script:Stats.ProfilesCleaned -join '; ') }
    $browserList = 'None'
    if ($script:Stats.BrowsersFound.Count -gt 0) { $browserList = ($script:Stats.BrowsersFound -join '; ') }

    $failedUpdateNote = 'No updates were installed in this run.'
    if ($script:Settings.SkipWindowsUpdate) {
        $failedUpdateNote = 'Windows Update was skipped, so failed updates were not checked.'
    }
    elseif ($script:Stats.UpdateAttempts.Count -gt 0 -and -not $script:Settings.SkipReboot) {
        $failedUpdateNote = 'Failed updates are checked after the restart. Each failed KB is listed on its own line.'
    }
    elseif ($script:Stats.UpdateAttempts.Count -gt 0) {
        $failedUpdateNote = 'Failed updates are checked when this report is written, because the restart was skipped.'
    }

    $html = @"
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Pete's Repair results</title>
  <style>
    :root {
      --bg: #000000;
      --panel: #041018;
      --line: #1c6fa8;
      --text: #8cdcff;
      --strong: #c5efff;
      --muted: #6eb6dc;
      --ok: #7dffc8;
      --warn: #ffe08a;
      --fail: #ff9b9b;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      background: var(--bg);
      color: var(--text);
      font-family: "Segoe UI", Calibri, Arial, sans-serif;
      line-height: 1.5;
    }
    header {
      padding: 32px 24px 24px;
      border-bottom: 1px solid var(--line);
      background: linear-gradient(180deg, #03141f 0%, #000000 100%);
    }
    .wrap { max-width: 1080px; margin: 0 auto; }
    .eyebrow {
      margin: 0 0 8px;
      color: var(--muted);
      font-size: 13px;
      letter-spacing: 0.14em;
      text-transform: uppercase;
    }
    h1 {
      margin: 0 0 8px;
      color: var(--strong);
      font-size: 32px;
      font-weight: 600;
    }
    .sub { margin: 0; color: var(--text); }
    main { padding: 24px; }
    .grid {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(180px, 1fr));
      gap: 12px;
    }
    .card, section {
      background: var(--panel);
      border: 1px solid var(--line);
      border-radius: 12px;
    }
    .card { padding: 16px; }
    .card .label {
      color: var(--muted);
      font-size: 13px;
      white-space: nowrap;
    }
    .card .value {
      margin-top: 6px;
      color: var(--strong);
      font-size: 24px;
      font-weight: 600;
    }
    section { margin-top: 18px; padding: 18px 18px 8px; }
    h2 {
      margin: 0 0 12px;
      color: var(--strong);
      font-size: 18px;
      font-weight: 600;
    }
    dl.summary {
      display: grid;
      grid-template-columns: 180px 1fr;
      gap: 8px 16px;
      margin: 0 0 12px;
    }
    dl.summary dt { color: var(--muted); }
    dl.summary dd { margin: 0; color: var(--text); }
    table { width: 100%; border-collapse: collapse; margin-bottom: 10px; }
    th, td {
      text-align: left;
      padding: 10px 8px;
      border-bottom: 1px solid #12384f;
      vertical-align: top;
      color: var(--text);
    }
    th { color: var(--strong); font-weight: 600; }
    tr.ok td:nth-child(2) { color: var(--ok); font-weight: 600; }
    tr.warn td:nth-child(2) { color: var(--warn); font-weight: 600; }
    tr.fail td:nth-child(2) { color: var(--fail); font-weight: 600; }
    ul { margin: 0 0 12px; padding-left: 18px; }
    li { margin: 0 0 6px; }
    h3 { margin: 16px 0 8px; color: var(--strong); font-size: 16px; font-weight: 600; }
    ul.fail-list li { color: var(--fail); font-weight: 600; }
    footer {
      padding: 8px 24px 28px;
      color: var(--muted);
      text-align: center;
    }
    @media (max-width: 640px) {
      h1 { font-size: 26px; }
      dl.summary { grid-template-columns: 1fr; gap: 2px 0; }
      dl.summary dd { margin-bottom: 8px; }
    }
  </style>
</head>
<body>
  <header>
    <div class="wrap">
      <p class="eyebrow">Pete's Repair</p>
      <h1>Results</h1>
      <p class="sub">$(ConvertTo-HtmlText $script:Copyright) · Version $(ConvertTo-HtmlText $script:Version) · Mode $(ConvertTo-HtmlText $script:SelectedMode)</p>
    </div>
  </header>
  <main class="wrap">
    <div class="grid">
      <div class="card"><div class="label">Disk Cleanup</div><div class="value">$(ConvertTo-HtmlText (Format-ByteSize $script:Stats.DiskCleanupBytes))</div></div>
      <div class="card"><div class="label">Direct deletes</div><div class="value">$(ConvertTo-HtmlText (Format-ByteSize $script:Stats.DirectDeleteBytes))</div></div>
      <div class="card"><div class="label">Total cleaned</div><div class="value">$(ConvertTo-HtmlText (Format-ByteSize $totalCleaned))</div></div>
      <div class="card"><div class="label">Updates found</div><div class="value">$($script:Stats.UpdatesFound)</div></div>
      <div class="card"><div class="label">Updates downloaded</div><div class="value">$($script:Stats.UpdatesDownloaded)</div></div>
      <div class="card"><div class="label">Updates installed</div><div class="value">$($script:Stats.UpdatesInstalled)</div></div>
    </div>
    <section>
      <h2>Run summary</h2>
      <dl class="summary">
        <dt>Computer</dt><dd>$(ConvertTo-HtmlText $env:COMPUTERNAME)</dd>
        <dt>Windows</dt><dd>$(ConvertTo-HtmlText $script:Stats.WindowsCaption) ($(ConvertTo-HtmlText $script:Stats.WindowsVersion))</dd>
        <dt>Free space before</dt><dd>$(ConvertTo-HtmlText (Format-ByteSize $script:FreeBytesBefore))</dd>
        <dt>Free space after</dt><dd>$(ConvertTo-HtmlText (Format-ByteSize $freeAfter))</dd>
        <dt>Elapsed</dt><dd>$(ConvertTo-HtmlText $elapsed.ToString())</dd>
        <dt>Pending restart</dt><dd>$(ConvertTo-HtmlText $pendingText)</dd>
        <dt>Disk health</dt><dd>$(ConvertTo-HtmlText $diskText)</dd>
        <dt>Profiles</dt><dd>$(ConvertTo-HtmlText $profileList)</dd>
        <dt>Browsers</dt><dd>$(ConvertTo-HtmlText $browserList)</dd>
        <dt>Log</dt><dd>$(ConvertTo-HtmlText $script:LogFile)</dd>
      </dl>
    </section>
    <section>
      <h2>Cleanup by profile</h2>
      <table>
        <thead><tr><th>Profile</th><th>Cleaned</th></tr></thead>
        <tbody>
$($profileRows.ToString())
        </tbody>
      </table>
    </section>
    <section>
      <h2>Steps</h2>
      <table>
        <thead><tr><th>Step</th><th>Status</th><th>Detail</th><th>Time</th></tr></thead>
        <tbody>
$($stepRows.ToString())
        </tbody>
      </table>
    </section>
    <section>
      <h2>Windows updates</h2>
      <p>Found $($script:Stats.UpdatesFound), downloaded $($script:Stats.UpdatesDownloaded), installed $($script:Stats.UpdatesInstalled), failed <!-- FAILED_COUNT_BEGIN -->$($script:Stats.UpdatesFailed)<!-- FAILED_COUNT_END -->.</p>
      <ul>
$($updateRows.ToString())
      </ul>
      <h3>Failed updates</h3>
      <!-- FAILED_UPDATES_BEGIN -->
      <p>$(ConvertTo-HtmlText $failedUpdateNote)</p>
      <!-- FAILED_UPDATES_END -->
    </section>
    <section>
      <h2>Locked items</h2>
      <ul>
$($lockedRows.ToString())
      </ul>
    </section>
    <section>
      <h2>Errors</h2>
      <ul>
$($errorRows.ToString())
      </ul>
    </section>
    <section>
      <h2>Recent events</h2>
      <ul>
$($eventRows.ToString())
      </ul>
    </section>
  </main>
  <footer>$(ConvertTo-HtmlText $script:Copyright)</footer>
</body>
</html>
"@
    return $html
}

# Write the HTML report and copy the log to the desktop and the report folder.
function Write-ResultsReport {
    if (-not $script:RepairCmdlet.ShouldProcess('Results report', 'Write results.html and copy the log')) {
        Write-RepairLog -Message 'WhatIf: the HTML report and desktop log would be written.'
        return $false
    }

    try {
        $desktop = Get-LoggedOnDesktop
        if (-not (Test-Path -LiteralPath $desktop)) {
            New-Item -ItemType Directory -Path $desktop -Force | Out-Null
        }

        $html = New-ResultsHtml
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $reportHtml = Join-Path $script:ReportDirectory ("PetesRepair-{0}.html" -f $stamp)
        $script:ReportHtml = $reportHtml
        $script:DesktopHtml = Join-Path $desktop $script:Settings.ResultsFileName
        $script:DesktopLog = Join-Path $desktop 'PetesRepair-log.txt'
        $script:FailedUpdateList = Join-Path $desktop 'failed-updates.txt'
        $reportLog = Join-Path $script:ReportDirectory ("PetesRepair-{0}-log.txt" -f $stamp)

        Set-Content -LiteralPath $reportHtml -Value $html -Encoding UTF8
        Set-Content -LiteralPath $script:DesktopHtml -Value $html -Encoding UTF8

        if ($script:TranscriptStarted) {
            try { Stop-Transcript | Out-Null } catch { }
            $script:TranscriptStarted = $false
        }

        $combined = New-Object System.Collections.Generic.List[string]
        $combined.Add(("Pete's Repair {0}" -f $script:Version)) | Out-Null
        $combined.Add($script:Copyright) | Out-Null
        $combined.Add(("Log: {0}" -f $script:LogFile)) | Out-Null
        $combined.Add('') | Out-Null
        if (Test-Path -LiteralPath $script:LogFile) {
            Get-Content -LiteralPath $script:LogFile | ForEach-Object { $combined.Add($_) | Out-Null }
        }
        if ($script:TranscriptFile -and (Test-Path -LiteralPath $script:TranscriptFile)) {
            $combined.Add('') | Out-Null
            $combined.Add('----- transcript -----') | Out-Null
            Get-Content -LiteralPath $script:TranscriptFile | ForEach-Object { $combined.Add($_) | Out-Null }
        }
        Set-Content -LiteralPath $reportLog -Value $combined -Encoding ASCII
        Set-Content -LiteralPath $script:DesktopLog -Value $combined -Encoding ASCII

        Write-RepairLog -Message ("HTML report: {0}" -f $script:DesktopHtml)
        Write-RepairLog -Message ("Desktop log: {0}" -f $script:DesktopLog)
        Write-RepairLog -Message ("Report copy: {0}" -f $reportHtml)
        $script:ReportWritten = $true
        return $true
    }
    catch {
        Write-RepairError -Context 'Results report' -ErrorRecord $_
        return $false
    }
}

# Schedule the HTML report to open the next time this user logs on.
function Register-ReportOpenTask {
    $checkAfterLogon = (Test-Path -LiteralPath $script:UpdateCheckPath) -and (Test-Path -LiteralPath $script:UpdateManifestPath) -and -not $script:Settings.SkipReboot
    if ($script:Settings.SkipOpenReportOnLogon -and -not $checkAfterLogon) {
        Add-StepResult -Name 'Open report at logon' -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
    if (-not $script:ReportWritten -or [string]::IsNullOrWhiteSpace($script:DesktopHtml)) {
        Add-StepResult -Name 'Open report at logon' -Status 'WARN' -Detail 'The HTML report was not written, so no logon task was created.'
        return
    }
    $taskAction = 'Open results.html at the next logon'
    if ($checkAfterLogon) {
        $taskAction = 'Check failed Windows updates, then open results.html at the next logon'
        if ($script:Settings.SkipOpenReportOnLogon) {
            $taskAction = 'Check failed Windows updates at the next logon'
        }
    }
    if (-not $script:RepairCmdlet.ShouldProcess($script:ReportTaskName, $taskAction)) {
        Add-StepResult -Name 'Open report at logon' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    try {
        Unregister-ScheduledTask -TaskName $script:ReportTaskName -Confirm:$false -ErrorAction SilentlyContinue
        $userId = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        try {
            $computer = Get-CimInstance -ClassName Win32_ComputerSystem
            if (-not [string]::IsNullOrWhiteSpace([string]$computer.UserName)) {
                $userId = [string]$computer.UserName
            }
        }
        catch {
            Write-RepairLog -Message 'Could not read the logged-on user for the report task.' -Level 'WARN'
        }

        $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        if ((Test-Path -LiteralPath $script:UpdateCheckPath) -and (Test-Path -LiteralPath $script:UpdateManifestPath)) {
            $argument = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $script:UpdateCheckPath
            if (-not $script:Settings.SkipOpenReportOnLogon) {
                $argument += ' -OpenReport'
            }
            $action = New-ScheduledTaskAction -Execute $powershell -Argument $argument
        }
        else {
            $argument = '/c start "" "{0}"' -f $script:DesktopHtml
            $action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\cmd.exe" -Argument $argument
        }
        $trigger = New-ScheduledTaskTrigger -AtLogOn -User $userId
        $principal = New-ScheduledTaskPrincipal -UserId $userId -LogonType Interactive -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
        Register-ScheduledTask -TaskName $script:ReportTaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
        if ($checkAfterLogon -and $script:Settings.SkipOpenReportOnLogon) {
            Add-StepResult -Name 'Open report at logon' -Status 'OK' -Detail ("Failed updates will be checked when {0} logs on. The report will not open automatically." -f $userId)
        }
        elseif ($checkAfterLogon) {
            Add-StepResult -Name 'Open report at logon' -Status 'OK' -Detail ("Failed updates will be checked, then {0} will open when {1} logs on." -f $script:DesktopHtml, $userId)
        }
        else {
            Add-StepResult -Name 'Open report at logon' -Status 'OK' -Detail ("{0} will open when {1} logs on." -f $script:DesktopHtml, $userId)
        }
    }
    catch {
        Write-RepairError -Context 'Open report at logon' -ErrorRecord $_
        Add-StepResult -Name 'Open report at logon' -Status 'WARN' -Detail $_.Exception.Message
    }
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

    if ($script:Settings.ResetBase) {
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
    Invoke-NativeCommand -FilePath $netsh -ArgumentList @('winsock', 'reset') -Name 'Winsock reset' -SuccessCodes @(0) | Out-Null
    Invoke-NativeCommand -FilePath $netsh -ArgumentList @('int', 'ip', 'reset') -Name 'TCP/IP reset' -SuccessCodes @(0) | Out-Null
    Invoke-NativeCommand -FilePath $ipconfig -ArgumentList @('/flushdns') -Name 'DNS flush' -SuccessCodes @(0) | Out-Null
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
            Write-RepairLog -Message ("Store package failed: {0} ({1})" -f $package.Name, $_.Exception.Message) -Level 'WARN'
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
        $size = Get-PathSizeBytes -Path $index
        try {
            Remove-Item -LiteralPath $index -Force -ErrorAction Stop
            Add-CleanedBytes -Bytes $size
        }
        catch {
            $removed = $false
            Write-RepairError -Context 'Search index' -ErrorRecord $_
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

# Schedule the disk check on the system drive for the coming restart.
function Start-SystemDiskCheck {
    if ($script:Settings.SkipChkdsk) {
        Add-StepResult -Name 'CHKDSK' -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
    if (-not $script:RepairCmdlet.ShouldProcess($script:SystemDrive, 'Schedule the disk check')) {
        Add-StepResult -Name 'CHKDSK' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $flags = '/f /r'
    if ($script:Settings.ChkdskFixOnly) { $flags = '/f' }
    Write-RepairLog -Message ("Scheduling chkdsk {0} on {1}." -f $flags, $script:SystemDrive) -Level 'STEP'
    $command = 'echo Y| chkdsk {0} {1}' -f $script:SystemDrive, $flags
    $output = & cmd.exe /c $command 2>&1
    foreach ($line in @($output)) {
        $text = [string]$line
        if (-not [string]::IsNullOrWhiteSpace($text)) {
            Write-RepairLog -Message $text
        }
    }

    $joined = (@($output) | ForEach-Object { [string]$_ }) -join ' '
    if ($joined -match 'scheduled|next time the system restarts|cannot run because the volume is in use') {
        Add-StepResult -Name 'CHKDSK' -Status 'OK' -Detail ("chkdsk {0} is scheduled for the restart." -f $flags)
    }
    elseif ($LASTEXITCODE -eq 0) {
        Add-StepResult -Name 'CHKDSK' -Status 'OK' -Detail 'chkdsk finished.'
    }
    else {
        Add-StepResult -Name 'CHKDSK' -Status 'WARN' -Detail 'chkdsk did not clearly report that the scan was scheduled.'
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
    $script:FreeBytesAfter = $freeAfter
    $totalCleaned = [int64]$script:Stats.DiskCleanupBytes + [int64]$script:Stats.DirectDeleteBytes
    Write-RepairLog -Message ('Disk Cleanup recovered: {0}' -f (Format-ByteSize $script:Stats.DiskCleanupBytes))
    Write-RepairLog -Message ('Direct deletes recovered: {0}' -f (Format-ByteSize $script:Stats.DirectDeleteBytes))
    Write-RepairLog -Message ('Total cleaned: {0}' -f (Format-ByteSize $totalCleaned))
    Write-RepairLog -Message ('Free space before: {0}' -f (Format-ByteSize $script:FreeBytesBefore))
    Write-RepairLog -Message ('Free space after: {0}' -f (Format-ByteSize $freeAfter))
    Write-RepairLog -Message ('Updates found/downloaded/installed: {0}/{1}/{2}' -f $script:Stats.UpdatesFound, $script:Stats.UpdatesDownloaded, $script:Stats.UpdatesInstalled)
    Write-RepairLog -Message ('Elapsed: {0}' -f ((Get-Date) - $script:RunStarted))
}

# Delete this script after a report was written, unless KeepScript is set.
function Remove-RepairScript {
    if ($WhatIfPreference) {
        Write-RepairLog -Message 'WhatIf: the script would be deleted after the run.'
        return
    }
    if ($script:Settings.KeepScript) {
        Write-RepairLog -Message 'KeepScript is set. The script was left in place.'
        return
    }
    if (-not $script:ReportWritten) {
        Write-RepairLog -Message 'The report was not written, so the script was left in place.' -Level 'WARN'
        return
    }

    if ($PSCommandPath) {
        try {
            Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction Stop
            Write-RepairLog -Message ("Deleted {0}" -f $PSCommandPath)
        }
        catch {
            Write-RepairError -Context 'Delete script' -ErrorRecord $_
        }
    }
}

# Restart after the configured delay.
function Start-RepairRestart {
    if ($script:Settings.SkipReboot) {
        Write-RepairLog -Message 'SkipReboot is set. The computer was not restarted.' -Level 'WARN'
        return
    }
    if ($WhatIfPreference) {
        Write-RepairLog -Message 'WhatIf: the computer would restart.'
        return
    }

    $delay = [int]$script:Settings.RebootDelaySeconds
    Write-RepairLog -Message ("Restarting in {0} seconds." -f $delay) -Level 'STEP'
    $shutdown = Join-Path $env:SystemRoot 'System32\shutdown.exe'
    $comment = "Pete's Repair finished. Restarting in {0} seconds." -f $delay
    & $shutdown /r /t $delay /c $comment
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

# Add profile caches, browser caches, and sign-in cleanup when Toolkit or ClearSignInData is set.
function Invoke-FullExtras {
    $includeSignIn = $script:Settings.ClearSignInData -or ($script:SelectedMode -eq 'Toolkit')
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
# Help can run without administrator rights. Every repair run elevates first.

Initialize-RepairTheme

if ($Help) {
    Show-RepairHelp
    Restore-RepairTheme
    exit 0
}

if ($env:OS -ne 'Windows_NT') {
    Write-Host 'This script runs on Windows in Windows PowerShell 5.1.' -ForegroundColor Cyan
    Restore-RepairTheme
    exit 1
}

Request-Elevation
$script:RepairCmdlet = $PSCmdlet
Import-BoundSettings
Initialize-RepairLogging

try {
    Show-RepairBanner
    Select-RepairMode
    if ($script:MenuDriven) {
        # Settings chosen in the menu can change the log folders, so recreate them if needed.
        Initialize-RepairLogging
    }
    Write-RepairLog -Message ("Mode: {0}" -f $script:SelectedMode) -Level 'STEP'
    Write-RepairLog -Message ("Settings: {0}" -f (($script:Settings.GetEnumerator() | Sort-Object Name | ForEach-Object { '{0}={1}' -f $_.Key, $_.Value }) -join '; '))

    Invoke-Preflight
    New-RepairRestorePoint
    Invoke-RepairMode

    if ($script:SelectedMode -eq 'Full' -or $script:SelectedMode -eq 'Toolkit') {
        Invoke-FullExtras
    }
    elseif ($script:Settings.ClearSignInData) {
        Clear-AllProfileCaches -IncludeSignInData
    }

    if ($script:SelectedMode -eq 'Toolkit') {
        Invoke-ToolkitExtras
    }
    elseif ($script:Settings.ResetBase) {
        Invoke-ComponentStoreCleanup
    }

    Install-WindowsUpdates
    Write-RunSummary
    Write-FailedUpdateChecker
    $reportOk = Write-ResultsReport
    if (-not $reportOk -and -not $WhatIfPreference) {
        Write-RepairLog -Message 'The HTML report could not be written. The script will stay on disk.' -Level 'ERROR'
    }
    Write-UpdateCheckManifest
    if ($script:Settings.SkipReboot) {
        Invoke-FailedUpdateCheck
    }
    Register-ReportOpenTask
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
    if ($_.Exception) {
        Write-RepairError -Context 'Unhandled error' -ErrorRecord $_
    }
    else {
        Write-RepairLog -Message ([string]$_) -Level 'ERROR'
    }
    try { Write-ResultsReport | Out-Null } catch { }
    exit 1
}
finally {
    if ($script:TranscriptStarted) {
        try { Stop-Transcript | Out-Null } catch { }
    }
    Restore-RepairTheme
}
