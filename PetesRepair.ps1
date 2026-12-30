#Requires -Version 5.1
<#
.SYNOPSIS
    Pete's Repair - Windows cleanup and repair for Windows PowerShell 5.1.

.DESCRIPTION
    Copyright (c) 2026 Harold Neel

    Pete's Repair cleans and repairs a Windows PC. It elevates itself, runs the
    selected mode, writes a detailed log and a black-and-blue results.html report, and
    schedules a one-time logon script that trims solid-state drives, opens the
    report, and deletes itself.

    With no mode switch, a blue-on-black menu asks for the mode. Custom lets you pick
    categories and change settings. Every other mode starts right away.

    Modes:
        Custom        Pick categories such as freeing up space or Windows repairs
        Repair        Disk Cleanup, print spooler, Windows Update cache, DISM, SFC
        Full          Repair, every profile cache, browser caches
        Toolkit       Full, component store, network reset, WMI, Search,
                      Group Policy, and browser cookies and saved sessions
        ExtendedFull  Toolkit, Windows updates, and the five-stage disk check

    Every preset mode deletes restore points older than the newest one.
    Store app redeployment is available only in Custom mode.
    ExtendedFull schedules chkdsk /f /r. Other modes schedule chkdsk /f.
    The default ending restarts and deletes this script. Copy it before you run it.

.PARAMETER Help
    Show this help and exit. -? also shows help.

.PARAMETER Custom
    Run Custom mode with the categories in -Categories. Without -Categories, the category picker opens.

.PARAMETER Categories
    Categories for Custom mode, comma separated: Space, WindowsRepair, UpdateRepair, Network, Services, BrowserCache, BrowserSignIn, StoreApps, Updates, DiskCheck.

.PARAMETER Repair
    Run Repair mode: disk cleanup, print spooler, update cache reset, DISM, SFC.

.PARAMETER Full
    Run Full mode: Repair plus every profile cache and browser cache.

.PARAMETER Toolkit
    Run Toolkit mode: Full plus component store, network, WMI, Search, policy, and sign-in cleanup.

.PARAMETER ExtendedFull
    Run Extended Full mode: Toolkit plus Windows updates and the five-stage disk check.

.PARAMETER InstallUpdates
    Search, download, and install Windows updates in any mode.

.PARAMETER IncludeDriverUpdates
    Include driver updates when installing Windows updates.

.PARAMETER IncludeFeatureUpdates
    Also install Windows feature updates, which upgrade the Windows version and take much longer.

.PARAMETER DismSource
    Repair source for DISM, such as WIM:D:\sources\install.wim:1. Default: Windows Update.

.PARAMETER ResetBase
    Run DISM /ResetBase. Installed updates can no longer be uninstalled.

.PARAMETER ClearSignInData
    Remove browser cookies and saved sessions in any mode.

.PARAMETER LogDirectory
    Folder for the run log. Default: C:\ProgramData\PetesRepair\Logs

.PARAMETER ReportDirectory
    Folder for the timestamped report and log copy. Default: C:\ProgramData\PetesRepair\Reports

.PARAMETER DesktopDirectory
    Folder for results.html and the desktop log. Default: the logged-on user's desktop.

.PARAMETER ResultsFileName
    Desktop report file name. Default: results.html

.PARAMETER TextColor
    Console text color on the black background. Default: Cyan, a high-visibility blue.

.PARAMETER StartupPauseSeconds
    Banner pause in seconds. Default: 5. Use 0 to skip.

.PARAMETER RebootDelaySeconds
    Restart delay in seconds. Default: 15.

.PARAMETER SkipReboot
    Do not restart when the run finishes.

.PARAMETER SkipChkdsk
    Do not schedule a disk check.

.PARAMETER ChkdskFixOnly
    Force the three-stage disk check (chkdsk /f).

.PARAMETER ChkdskFullScan
    Force the five-stage disk check (chkdsk /f /r).

.PARAMETER KeepScript
    Leave this script on disk after the run.

.PARAMETER SkipRestorePoint
    Do not create a restore point.

.PARAMETER SkipRestorePointCleanup
    Do not delete restore points older than the newest one.

.PARAMETER SkipDiskCleanup
    Skip Disk Cleanup.

.PARAMETER SkipSpooler
    Skip print spooler cleanup.

.PARAMETER SkipUpdateReset
    Skip the Windows Update cache reset.

.PARAMETER SkipOldUpdateFolderRemoval
    Leave renamed update cache folders on disk.

.PARAMETER SkipDism
    Skip DISM CheckHealth and RestoreHealth.

.PARAMETER SkipSfc
    Skip sfc /scannow.

.PARAMETER SkipProfileCleanup
    Skip profile cache cleanup.

.PARAMETER SkipBrowserCache
    Skip browser cache cleanup.

.PARAMETER SkipComponentCleanup
    Skip DISM component store cleanup.

.PARAMETER SkipWmi
    Skip the WMI check.

.PARAMETER SkipSearchRebuild
    Skip the Windows Search rebuild.

.PARAMETER SkipPolicyRefresh
    Skip the Group Policy refresh.

.PARAMETER SkipNetworkReset
    Skip the network reset.

.PARAMETER SkipWindowsUpdate
    Skip searching, downloading, and installing Windows updates.

.PARAMETER SkipUpdateScanTask
    Do not register the startup Windows Update scan task.

.PARAMETER SkipOpenReportOnLogon
    Do not open the HTML report at the next logon.

.PARAMETER SkipFailedUpdateCheck
    Do not check for failed Windows updates after the restart.

.PARAMETER SkipTrim
    Do not run TRIM on solid-state drives at the next logon.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -ExtendedFull

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Custom -Categories Space,WindowsRepair -SkipReboot -KeepScript

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Help
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    # Show this help and exit. -? also shows help.
    [Alias('?')]
    [switch]$Help,
    # Run Custom mode with the categories in -Categories. Without -Categories, the category picker opens.
    [switch]$Custom,
    # Categories for Custom mode, comma separated: Space, WindowsRepair, UpdateRepair, Network, Services, BrowserCache, BrowserSignIn, StoreApps, Updates, DiskCheck.
    [string[]]$Categories,
    # Run Repair mode: disk cleanup, print spooler, update cache reset, DISM, SFC.
    [switch]$Repair,
    # Run Full mode: Repair plus every profile cache and browser cache.
    [switch]$Full,
    # Run Toolkit mode: Full plus component store, network, WMI, Search, policy, and sign-in cleanup.
    [switch]$Toolkit,
    # Run Extended Full mode: Toolkit plus Windows updates and the five-stage disk check.
    [switch]$ExtendedFull,
    # Search, download, and install Windows updates in any mode.
    [switch]$InstallUpdates,
    # Include driver updates when installing Windows updates.
    [switch]$IncludeDriverUpdates,
    # Also install Windows feature updates, which upgrade the Windows version and take much longer.
    [switch]$IncludeFeatureUpdates,
    # Repair source for DISM, such as WIM:D:\sources\install.wim:1. Default: Windows Update.
    [string]$DismSource,
    # Run DISM /ResetBase. Installed updates can no longer be uninstalled.
    [switch]$ResetBase,
    # Remove browser cookies and saved sessions in any mode.
    [switch]$ClearSignInData,
    # Folder for the run log. Default: C:\ProgramData\PetesRepair\Logs
    [string]$LogDirectory,
    # Folder for the timestamped report and log copy. Default: C:\ProgramData\PetesRepair\Reports
    [string]$ReportDirectory,
    # Folder for results.html and the desktop log. Default: the logged-on user's desktop.
    [string]$DesktopDirectory,
    # Desktop report file name. Default: results.html
    [string]$ResultsFileName = 'results.html',
    # Console text color on the black background. Default: Cyan, a high-visibility blue.
    [string]$TextColor = 'Cyan',
    # Banner pause in seconds. Default: 5. Use 0 to skip.
    [int]$StartupPauseSeconds = 5,
    # Restart delay in seconds. Default: 15.
    [int]$RebootDelaySeconds = 15,
    # Do not restart when the run finishes.
    [switch]$SkipReboot,
    # Do not schedule a disk check.
    [switch]$SkipChkdsk,
    # Force the three-stage disk check (chkdsk /f).
    [switch]$ChkdskFixOnly,
    # Force the five-stage disk check (chkdsk /f /r).
    [switch]$ChkdskFullScan,
    # Leave this script on disk after the run.
    [switch]$KeepScript,
    # Do not create a restore point.
    [switch]$SkipRestorePoint,
    # Do not delete restore points older than the newest one.
    [switch]$SkipRestorePointCleanup,
    # Skip Disk Cleanup.
    [switch]$SkipDiskCleanup,
    # Skip print spooler cleanup.
    [switch]$SkipSpooler,
    # Skip the Windows Update cache reset.
    [switch]$SkipUpdateReset,
    # Leave renamed update cache folders on disk.
    [switch]$SkipOldUpdateFolderRemoval,
    # Skip DISM CheckHealth and RestoreHealth.
    [switch]$SkipDism,
    # Skip sfc /scannow.
    [switch]$SkipSfc,
    # Skip profile cache cleanup.
    [switch]$SkipProfileCleanup,
    # Skip browser cache cleanup.
    [switch]$SkipBrowserCache,
    # Skip DISM component store cleanup.
    [switch]$SkipComponentCleanup,
    # Skip the WMI check.
    [switch]$SkipWmi,
    # Skip the Windows Search rebuild.
    [switch]$SkipSearchRebuild,
    # Skip the Group Policy refresh.
    [switch]$SkipPolicyRefresh,
    # Skip the network reset.
    [switch]$SkipNetworkReset,
    # Skip searching, downloading, and installing Windows updates.
    [switch]$SkipWindowsUpdate,
    # Do not register the startup Windows Update scan task.
    [switch]$SkipUpdateScanTask,
    # Do not open the HTML report at the next logon.
    [switch]$SkipOpenReportOnLogon,
    # Do not check for failed Windows updates after the restart.
    [switch]$SkipFailedUpdateCheck,
    # Do not run TRIM on solid-state drives at the next logon.
    [switch]$SkipTrim
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Continue'
# Keep stray warnings and the built-in progress overlay off the screen.
$WarningPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'

# A module path inherited from PowerShell 7 makes built-in Windows PowerShell modules fail to load.
if ($PSVersionTable.PSEdition -eq 'Desktop' -and $env:PSModulePath) {
    $systemModules = Join-Path $PSHOME 'Modules'
    $otherModules = @($env:PSModulePath -split ';' | Where-Object { $_ -and $_.TrimEnd('\') -ne $systemModules -and $_ -notmatch '\\PowerShell\\(\d[^\\]*\\)?Modules' })
    $env:PSModulePath = (@($systemModules) + $otherModules) -join ';'
}

# Inside a function $PSBoundParameters holds that function's own values, so keep the script's here.
$script:BoundParameters = @{}
foreach ($boundKey in @($PSBoundParameters.Keys)) { $script:BoundParameters[$boundKey] = $PSBoundParameters[$boundKey] }

$script:Version = '6.2'
$script:Copyright = 'Copyright (c) 2026 Harold Neel'
$programDataRoot = $env:ProgramData
if ([string]::IsNullOrWhiteSpace($programDataRoot)) {
    $programDataRoot = '.'
}
$script:RepairRoot = Join-Path $programDataRoot 'PetesRepair'
$script:LogDirectory = Join-Path $script:RepairRoot 'Logs'
$script:ReportDirectory = Join-Path $script:RepairRoot 'Reports'
$script:TaskDirectory = Join-Path $script:RepairRoot 'Tasks'
$script:HelperPath = Join-Path $script:TaskDirectory 'Start-WindowsUpdateScan.ps1'
$script:LogonHelperPath = Join-Path $script:TaskDirectory 'Complete-Repair.ps1'
$script:LogFile = $null
$script:ReportHtmlCopy = $null
$script:ReportLogCopy = $null
$script:StepResults = New-Object System.Collections.Generic.List[object]
$script:ErrorRecords = New-Object System.Collections.Generic.List[object]
$script:RunStarted = Get-Date
$script:StepStarted = Get-Date
$script:SelectedMode = ''
$script:SelectedCategories = @()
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
$script:RestorePointCreated = $false
$script:DismRepairFailed = $false
$script:LastCommandText = ''
$script:TextColor = 'Cyan'
$script:SavedColors = $null
$script:ProgressWidth = 0
$script:ProgressPercent = -1
$script:ProgressFrame = 0
$script:NativeReady = $false
$script:DiskCleanupTimeoutMinutes = 10

# Measured cleanup totals used by the log and the HTML report.
$script:Stats = @{
    DiskCleanupBytes   = [int64]0
    DirectDeleteBytes  = [int64]0
    RestorePointBytes  = [int64]0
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

# Resolved run settings. Switches and the Custom menu both write here.
$script:Settings = @{
    InstallUpdates               = $false
    IncludeDriverUpdates         = $false
    IncludeFeatureUpdates        = $false
    DismSource                   = ''
    ResetBase                    = $false
    ClearSignInData              = $false
    LogDirectory                 = $script:LogDirectory
    ReportDirectory              = $script:ReportDirectory
    DesktopDirectory             = ''
    ResultsFileName              = 'results.html'
    TextColor                    = 'Cyan'
    StartupPauseSeconds          = 5
    RebootDelaySeconds           = 15
    SkipReboot                   = $false
    SkipChkdsk                   = $false
    ChkdskFixOnly                = $false
    ChkdskFullScan               = $false
    KeepScript                   = $false
    SkipRestorePoint             = $false
    SkipRestorePointCleanup      = $false
    SkipDiskCleanup              = $false
    SkipSpooler                  = $false
    SkipUpdateReset              = $false
    SkipOldUpdateFolderRemoval   = $false
    SkipDism                     = $false
    SkipSfc                      = $false
    SkipProfileCleanup           = $false
    SkipBrowserCache             = $false
    SkipComponentCleanup         = $false
    SkipWmi                      = $false
    SkipSearchRebuild            = $false
    SkipPolicyRefresh            = $false
    SkipNetworkReset             = $false
    SkipWindowsUpdate            = $false
    SkipUpdateScanTask           = $false
    SkipOpenReportOnLogon        = $false
    SkipFailedUpdateCheck        = $false
    SkipTrim                     = $false
}

# The individual jobs this run performs. Each mode turns on a fixed set.
$script:Plan = @{
    RestorePointCleanup = $false
    DiskCleanup         = $false
    Spooler             = $false
    UpdateReset         = $false
    OldUpdateFolders    = $false
    UpdateScanTask      = $false
    Dism                = $false
    Sfc                 = $false
    ProfileCleanup      = $false
    BrowserCache        = $false
    SignInData          = $false
    ComponentCleanup    = $false
    StoreApps           = $false
    SearchRebuild       = $false
    Wmi                 = $false
    PolicyRefresh       = $false
    NetworkReset        = $false
    Updates             = $false
    DiskCheck           = $false
    FiveStageCheck      = $false
}

# Categories offered in Custom mode.
$script:CategoryList = @(
    [pscustomobject]@{ Id = 'Space';         Label = 'Free up space';                          Jobs = @('RestorePointCleanup', 'DiskCleanup', 'ProfileCleanup', 'OldUpdateFolders') }
    [pscustomobject]@{ Id = 'WindowsRepair'; Label = 'Run Windows repairs';                    Jobs = @('Dism', 'Sfc', 'Wmi') }
    [pscustomobject]@{ Id = 'UpdateRepair';  Label = 'Run Windows Update repairs';             Jobs = @('UpdateReset', 'OldUpdateFolders', 'UpdateScanTask') }
    [pscustomobject]@{ Id = 'Network';       Label = 'Run network repairs';                    Jobs = @('NetworkReset') }
    [pscustomobject]@{ Id = 'Services';      Label = 'Run printer, search, and policy repairs'; Jobs = @('Spooler', 'SearchRebuild', 'PolicyRefresh') }
    [pscustomobject]@{ Id = 'BrowserCache';  Label = 'Clear browser caches';                   Jobs = @('BrowserCache') }
    [pscustomobject]@{ Id = 'BrowserSignIn'; Label = 'Clear browser sign-ins';                 Jobs = @('SignInData') }
    [pscustomobject]@{ Id = 'StoreApps';     Label = 'Redeploy Store apps';                    Jobs = @('StoreApps') }
    [pscustomobject]@{ Id = 'Updates';       Label = 'Install Windows updates';                Jobs = @('Updates') }
    [pscustomobject]@{ Id = 'DiskCheck';     Label = 'Check the disk';                         Jobs = @('DiskCheck') }
)

# ---------------------------------------------------------------- screen

# Switch the console to a black background and high-visibility blue text.
function Set-RepairColors {
    $match = @([Enum]::GetNames([ConsoleColor]) | Where-Object { $_ -eq [string]$script:Settings.TextColor -and $_ -ne 'Black' })
    if ($match.Count -eq 1) { $script:TextColor = $match[0] }
    try {
        $raw = $Host.UI.RawUI
        $script:SavedColors = @{ Foreground = $raw.ForegroundColor; Background = $raw.BackgroundColor }
        $raw.BackgroundColor = 'Black'
        $raw.ForegroundColor = $script:TextColor
        try {
            $script:SavedColors.Title = $raw.WindowTitle
            $raw.WindowTitle = "Pete's Repair"
        }
        catch { }
        Clear-Host
    }
    catch {
        $script:SavedColors = $null
    }
}

# Put the console colors back when the script was started from an open window.
function Restore-RepairColors {
    if ($null -eq $script:SavedColors) { return }
    try {
        $Host.UI.RawUI.ForegroundColor = $script:SavedColors.Foreground
        $Host.UI.RawUI.BackgroundColor = $script:SavedColors.Background
        if ($script:SavedColors.ContainsKey('Title') -and $script:SavedColors.Title) { $Host.UI.RawUI.WindowTitle = $script:SavedColors.Title }
    }
    catch { }
}

# Write one line to the screen in the repair colors.
function Write-Screen {
    param(
        [AllowEmptyString()][string]$Text = '',
        [switch]$NoNewline
    )
    if ($script:ProgressWidth -gt 0) { Complete-ProgressBar }
    Write-Host $Text -ForegroundColor $script:TextColor -BackgroundColor Black -NoNewline:$NoNewline
}

# Ask for input in the repair colors.
function Read-Screen {
    param([string]$Prompt)
    Write-Screen -Text ("{0}: " -f $Prompt) -NoNewline
    $answer = $Host.UI.ReadLine()
    if ($null -eq $answer) { return '' }
    return [string]$answer
}

# Draw or redraw the progress bar on the current line.
function Write-ProgressLine {
    param([string]$Text)
    $width = 100
    try { $width = [Math]::Max(40, [int]$Host.UI.RawUI.WindowSize.Width - 1) } catch { }
    if ($Text.Length -gt $width) { $Text = $Text.Substring(0, $width) }
    $padded = $Text.PadRight([Math]::Min($width, [Math]::Max($Text.Length, $script:ProgressWidth)))
    Write-Host ("`r" + $padded) -ForegroundColor $script:TextColor -BackgroundColor Black -NoNewline
    $script:ProgressWidth = $padded.Length
}

# Show a percentage bar. The value never moves backward within one bar.
function Show-ProgressBar {
    param(
        [double]$Percent,
        [string]$Label = ''
    )
    $value = [int][Math]::Floor([Math]::Max(0, [Math]::Min(100, $Percent)))
    if ($value -lt $script:ProgressPercent) { $value = $script:ProgressPercent }
    $script:ProgressPercent = $value
    $filled = [int][Math]::Floor($value * 30 / 100)
    $bar = ('#' * $filled) + ('-' * (30 - $filled))
    Write-ProgressLine -Text (("    [{0}] {1,3}%  {2}" -f $bar, $value, $Label).TrimEnd())
}

# Show a moving bar for work that reports no percentage.
function Show-BusyBar {
    param(
        [string]$Label,
        [TimeSpan]$Elapsed
    )
    $script:ProgressFrame = ($script:ProgressFrame + 1) % 50
    $position = $script:ProgressFrame
    if ($position -gt 25) { $position = 50 - $position }
    $bar = ('-' * $position) + '#####' + ('-' * (25 - $position))
    Write-ProgressLine -Text ('    [{0}] {1}  {2:mm\:ss}' -f $bar, $Label, $Elapsed)
}

# Finish the current progress bar and move to the next line.
function Complete-ProgressBar {
    if ($script:ProgressWidth -gt 0) { Write-Host '' }
    $script:ProgressWidth = 0
    $script:ProgressPercent = -1
}

# ---------------------------------------------------------------- logging

# Write one line to the run log. Log lines stay off the screen.
function Write-RepairLog {
    param(
        [AllowEmptyString()]
        [string]$Message,

        [ValidateSet('INFO', 'WARN', 'ERROR', 'STEP')]
        [string]$Level = 'INFO'
    )

    if ([string]::IsNullOrWhiteSpace($Message)) { return }
    if ($Level -eq 'STEP') {
        $script:StepStarted = Get-Date
    }

    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    if ($script:LogFile) {
        try { [IO.File]::AppendAllText($script:LogFile, $line + [Environment]::NewLine) } catch { }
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
    $script:StepStarted = Get-Date
    $script:StepResults.Add([pscustomobject]@{
        Name     = $Name
        Status   = $Status
        Detail   = $Detail
        Duration = $duration
    }) | Out-Null

    $level = 'INFO'
    if ($Status -eq 'WARN') { $level = 'WARN' }
    if ($Status -eq 'FAIL') { $level = 'ERROR' }
    Write-RepairLog -Message ("{0}: {1} - {2} ({3:N1}s)" -f $Name, $Status, $Detail, $duration.TotalSeconds) -Level $level
}

# Total space freed so far in this run.
function Get-TotalCleanedBytes {
    return [int64]$script:Stats.DiskCleanupBytes + [int64]$script:Stats.DirectDeleteBytes + [int64]$script:Stats.RestorePointBytes
}

# Run one job and tell the user what is happening and how much space it saved.
function Invoke-RepairStage {
    param(
        [string]$Job,
        [string]$Title,
        [scriptblock]$Action,
        [switch]$ShowSpace
    )

    if (-not $script:Plan[$Job]) { return }

    Write-Screen ("Running {0}..." -f $Title)
    Write-RepairLog -Message ("Running {0}" -f $Title) -Level 'STEP'
    $before = Get-TotalCleanedBytes
    $firstResult = $script:StepResults.Count

    # Silence stray console errors. They are copied to the log below.
    $ErrorActionPreference = 'SilentlyContinue'
    try {
        & $Action | Out-Null
    }
    catch {
        Write-RepairError -Context $Title -ErrorRecord $_
        Add-StepResult -Name $Title -Status 'FAIL' -Detail $_.Exception.Message
    }
    finally {
        $ErrorActionPreference = 'Continue'
        Complete-ProgressBar
    }

    if ($ShowSpace) {
        Write-Screen ("    Space saved: {0}" -f (Format-ByteSize ((Get-TotalCleanedBytes) - $before)))
    }
    for ($i = $firstResult; $i -lt $script:StepResults.Count; $i++) {
        if ($script:StepResults[$i].Status -eq 'FAIL') {
            Write-Screen '    This step did not finish. Details are in the report.'
            break
        }
    }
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

Run with no mode switch to use the blue-on-black menu. Custom lets you pick categories.
Every other mode starts right away. Pass a mode switch to skip the menu.

  -Help                          Show this help and exit. -? also shows help.
  -Custom                        Run Custom mode with the categories in -Categories. Without -Categories, the category picker opens.
  -Categories <list>             Categories for Custom mode, comma separated: Space, WindowsRepair, UpdateRepair, Network, Services, BrowserCache, BrowserSignIn, StoreApps, Updates, DiskCheck.
  -Repair                        Run Repair mode: disk cleanup, print spooler, update cache reset, DISM, SFC.
  -Full                          Run Full mode: Repair plus every profile cache and browser cache.
  -Toolkit                       Run Toolkit mode: Full plus component store, network, WMI, Search, policy, and sign-in cleanup.
  -ExtendedFull                  Run Extended Full mode: Toolkit plus Windows updates and the five-stage disk check.
  -InstallUpdates                Search, download, and install Windows updates in any mode.
  -IncludeDriverUpdates          Include driver updates when installing Windows updates.
  -IncludeFeatureUpdates         Also install Windows feature updates, which upgrade the Windows version and take much longer.
  -DismSource <text>             Repair source for DISM, such as WIM:D:\sources\install.wim:1. Default: Windows Update.
  -ResetBase                     Run DISM /ResetBase. Installed updates can no longer be uninstalled.
  -ClearSignInData               Remove browser cookies and saved sessions in any mode.
  -LogDirectory <text>           Folder for the run log. Default: C:\ProgramData\PetesRepair\Logs
  -ReportDirectory <text>        Folder for the timestamped report and log copy. Default: C:\ProgramData\PetesRepair\Reports
  -DesktopDirectory <text>       Folder for results.html and the desktop log. Default: the logged-on user's desktop.
  -ResultsFileName <text>        Desktop report file name. Default: results.html
  -TextColor <text>              Console text color on the black background. Default: Cyan, a high-visibility blue.
  -StartupPauseSeconds <n>       Banner pause in seconds. Default: 5. Use 0 to skip.
  -RebootDelaySeconds <n>        Restart delay in seconds. Default: 15.
  -SkipReboot                    Do not restart when the run finishes.
  -SkipChkdsk                    Do not schedule a disk check.
  -ChkdskFixOnly                 Force the three-stage disk check (chkdsk /f).
  -ChkdskFullScan                Force the five-stage disk check (chkdsk /f /r).
  -KeepScript                    Leave this script on disk after the run.
  -SkipRestorePoint              Do not create a restore point.
  -SkipRestorePointCleanup       Do not delete restore points older than the newest one.
  -SkipDiskCleanup               Skip Disk Cleanup.
  -SkipSpooler                   Skip print spooler cleanup.
  -SkipUpdateReset               Skip the Windows Update cache reset.
  -SkipOldUpdateFolderRemoval    Leave renamed update cache folders on disk.
  -SkipDism                      Skip DISM CheckHealth and RestoreHealth.
  -SkipSfc                       Skip sfc /scannow.
  -SkipProfileCleanup            Skip profile cache cleanup.
  -SkipBrowserCache              Skip browser cache cleanup.
  -SkipComponentCleanup          Skip DISM component store cleanup.
  -SkipWmi                       Skip the WMI check.
  -SkipSearchRebuild             Skip the Windows Search rebuild.
  -SkipPolicyRefresh             Skip the Group Policy refresh.
  -SkipNetworkReset              Skip the network reset.
  -SkipWindowsUpdate             Skip searching, downloading, and installing Windows updates.
  -SkipUpdateScanTask            Do not register the startup Windows Update scan task.
  -SkipOpenReportOnLogon         Do not open the HTML report at the next logon.
  -SkipFailedUpdateCheck         Do not check for failed Windows updates after the restart.
  -SkipTrim                      Do not run TRIM on solid-state drives at the next logon.
  -WhatIf                        Show planned actions. Do not change the PC, restart, or delete the script.

Examples:
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -ExtendedFull
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\PetesRepair.ps1 -Custom -Categories Space,Network -KeepScript
"@
    Write-Screen $helpText
}

# Rebuild the original switches so the elevated copy runs with the same settings.
function Get-RelaunchArgumentList {
    $parts = New-Object System.Collections.Generic.List[string]
    $parts.Add('-NoProfile') | Out-Null
    $parts.Add('-ExecutionPolicy') | Out-Null
    $parts.Add('Bypass') | Out-Null
    $parts.Add('-File') | Out-Null
    $parts.Add(('"{0}"' -f $PSCommandPath)) | Out-Null

    foreach ($key in $script:BoundParameters.Keys) {
        $value = $script:BoundParameters[$key]
        if ($value -is [System.Management.Automation.SwitchParameter]) {
            if ($value.IsPresent) {
                $parts.Add(('-{0}' -f $key)) | Out-Null
            }
        }
        else {
            $text = (@($value) -join ',')
            # A trailing backslash would escape the closing quote.
            if ($text.EndsWith('\')) { $text += '\' }
            $parts.Add(('-{0}' -f $key)) | Out-Null
            $parts.Add(('"{0}"' -f $text)) | Out-Null
        }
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
        $process = Start-Process -FilePath $powershell -Verb RunAs -ArgumentList (Get-RelaunchArgumentList) -Wait -PassThru -ErrorAction Stop
        exit $process.ExitCode
    }
    catch {
        Write-Screen 'Windows did not grant administrator rights. The repair did not run.'
        exit 3
    }
}

# Return true when a switch or value was passed on the command line.
function Test-Bound {
    param([string]$Name)
    return $script:BoundParameters.ContainsKey($Name)
}

# Copy command-line values into the settings table.
function Import-BoundSettings {
    foreach ($name in @(
        'InstallUpdates', 'IncludeDriverUpdates', 'IncludeFeatureUpdates', 'DismSource', 'ResetBase', 'ClearSignInData',
        'LogDirectory', 'ReportDirectory', 'DesktopDirectory', 'ResultsFileName',
        'TextColor', 'StartupPauseSeconds', 'RebootDelaySeconds', 'SkipReboot',
        'SkipChkdsk', 'ChkdskFixOnly', 'ChkdskFullScan', 'KeepScript',
        'SkipRestorePoint', 'SkipRestorePointCleanup', 'SkipDiskCleanup', 'SkipSpooler',
        'SkipUpdateReset', 'SkipOldUpdateFolderRemoval', 'SkipDism', 'SkipSfc',
        'SkipProfileCleanup', 'SkipBrowserCache', 'SkipComponentCleanup', 'SkipWmi',
        'SkipSearchRebuild', 'SkipPolicyRefresh', 'SkipNetworkReset', 'SkipWindowsUpdate',
        'SkipUpdateScanTask', 'SkipOpenReportOnLogon', 'SkipTrim', 'SkipFailedUpdateCheck'
    )) {
        if (Test-Bound $name) {
            $value = $script:BoundParameters[$name]
            if ($value -is [System.Management.Automation.SwitchParameter]) { $value = $value.IsPresent }
            $script:Settings[$name] = $value
        }
    }
    foreach ($name in @('LogDirectory', 'ReportDirectory', 'DesktopDirectory')) {
        if (-not [string]::IsNullOrWhiteSpace($script:Settings[$name])) {
            $script:Settings[$name] = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($script:Settings[$name])
        }
    }
}

# ---------------------------------------------------------------- helpers in C#

# Compiled helpers: hidden process output, restore point removal, and Windows Update callbacks.
function Initialize-NativeHelpers {
    if ('PetesRepair.HiddenProcess' -as [type]) { $script:NativeReady = $true; return }
    $source = @'
using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace PetesRepair
{
    // Runs a console program with no window and hands back its output as it arrives.
    public class HiddenProcess
    {
        private Process process;
        private ConcurrentQueue<string> lines = new ConcurrentQueue<string>();
        private Thread outThread;
        private Thread errThread;

        public void Start(string fileName, string arguments, string input, bool unicode)
        {
            ProcessStartInfo info = new ProcessStartInfo(fileName, arguments);
            info.UseShellExecute = false;
            info.CreateNoWindow = true;
            info.WindowStyle = ProcessWindowStyle.Hidden;
            info.RedirectStandardOutput = true;
            info.RedirectStandardError = true;
            info.RedirectStandardInput = true;
            process = Process.Start(info);

            Encoding encoding = unicode ? Encoding.Unicode : ConsoleEncoding();
            Stream o = process.StandardOutput.BaseStream;
            Stream e = process.StandardError.BaseStream;
            outThread = new Thread(delegate() { Pump(o, encoding); });
            errThread = new Thread(delegate() { Pump(e, encoding); });
            outThread.IsBackground = true;
            errThread.IsBackground = true;
            outThread.Start();
            errThread.Start();

            try
            {
                if (!String.IsNullOrEmpty(input))
                {
                    process.StandardInput.Write(input);
                    process.StandardInput.Flush();
                }
                process.StandardInput.Close();
            }
            catch (IOException) { }
        }

        private static Encoding ConsoleEncoding()
        {
            try { return Encoding.GetEncoding(System.Globalization.CultureInfo.CurrentCulture.TextInfo.OEMCodePage); }
            catch (Exception) { return Encoding.Default; }
        }

        // Split on both carriage return and line feed so progress updates arrive live.
        private void Pump(Stream stream, Encoding encoding)
        {
            StringBuilder current = new StringBuilder();
            char[] buffer = new char[512];
            try
            {
                // SFC usually writes UTF-16. Fall back to the console encoding if it does not.
                byte[] head = new byte[512];
                int got = stream.Read(head, 0, head.Length);
                if (got <= 0) return;
                if (got == 1)
                {
                    int more = stream.Read(head, 1, head.Length - 1);
                    if (more > 0) got += more;
                }
                bool wide = (got >= 2 && head[1] == 0) || (got >= 2 && head[0] == 0xFF && head[1] == 0xFE);
                if (encoding == Encoding.Unicode && !wide) encoding = ConsoleEncoding();
                StreamReader reader = new StreamReader(new PrefixedStream(head, got, stream), encoding, false, 1024);
                int count;
                while ((count = reader.Read(buffer, 0, buffer.Length)) > 0)
                {
                    for (int i = 0; i < count; i++)
                    {
                        char c = buffer[i];
                        if (c == '\0') continue;
                        if (c == '\r' || c == '\n')
                        {
                            if (current.Length > 0) { lines.Enqueue(current.ToString()); current.Length = 0; }
                        }
                        else current.Append(c);
                    }
                    // Progress text is sometimes left without a line ending.
                    string pending = current.ToString();
                    if (pending.IndexOf('%') >= 0) lines.Enqueue("\u0001" + pending);
                }
            }
            catch (Exception) { }
            if (current.Length > 0) lines.Enqueue(current.ToString());
        }

        public string Next()
        {
            string line;
            return lines.TryDequeue(out line) ? line : null;
        }

        private DateTime exited = DateTime.MinValue;

        public bool Finished
        {
            get
            {
                if (!process.HasExited || !lines.IsEmpty) return false;
                if (!outThread.IsAlive && !errThread.IsAlive) return lines.IsEmpty;
                // A child process can hold the output open. Stop waiting after a short grace period.
                if (exited == DateTime.MinValue) exited = DateTime.Now;
                return (DateTime.Now - exited).TotalSeconds > 5;
            }
        }

        public int ExitCode
        {
            get { process.WaitForExit(); return process.ExitCode; }
        }
    }

    // Replays bytes already read from a stream, then continues with the rest.
    public class PrefixedStream : Stream
    {
        private byte[] head; private int length; private int position; private Stream rest;
        public PrefixedStream(byte[] head, int length, Stream rest) { this.head = head; this.length = length; this.rest = rest; }
        public override int Read(byte[] buffer, int offset, int count)
        {
            if (position < length)
            {
                int n = Math.Min(count, length - position);
                Array.Copy(head, position, buffer, offset, n);
                position += n;
                return n;
            }
            return rest.Read(buffer, offset, count);
        }
        public override bool CanRead { get { return true; } }
        public override bool CanSeek { get { return false; } }
        public override bool CanWrite { get { return false; } }
        public override long Length { get { throw new NotSupportedException(); } }
        public override long Position { get { throw new NotSupportedException(); } set { throw new NotSupportedException(); } }
        public override void Flush() { }
        public override long Seek(long offset, SeekOrigin origin) { throw new NotSupportedException(); }
        public override void SetLength(long value) { throw new NotSupportedException(); }
        public override void Write(byte[] buffer, int offset, int count) { throw new NotSupportedException(); }
    }

    // Finds the app package a running process belongs to, including apps installed outside WindowsApps.
    public static class Packages
    {
        [DllImport("kernel32.dll")]
        private static extern IntPtr OpenProcess(int access, bool inherit, int processId);
        [DllImport("kernel32.dll")]
        private static extern bool CloseHandle(IntPtr handle);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
        private static extern int GetPackageFullName(IntPtr process, ref int length, StringBuilder name);

        public static string FullName(int processId)
        {
            IntPtr handle = OpenProcess(0x1000, false, processId);
            if (handle == IntPtr.Zero) return "";
            try
            {
                int length = 256;
                StringBuilder name = new StringBuilder(length);
                return GetPackageFullName(handle, ref length, name) == 0 ? name.ToString() : "";
            }
            catch (Exception) { return ""; }
            finally { CloseHandle(handle); }
        }
    }

    // Deletes temp and cache files. Anything in use is skipped silently.
    public static class TempCleaner
    {
        public static long Delete(FileSystemInfo item)
        {
            try
            {
                FileAttributes attributes = item.Attributes;
                if ((attributes & FileAttributes.ReparsePoint) != 0) return 0;
                FileInfo file = item as FileInfo;
                if (file != null)
                {
                    long size = file.Length;
                    if ((attributes & FileAttributes.ReadOnly) != 0) file.Attributes = FileAttributes.Normal;
                    file.Delete();
                    return size;
                }
                DirectoryInfo folder = (DirectoryInfo)item;
                long freed = 0;
                foreach (FileSystemInfo child in folder.GetFileSystemInfos()) freed += Delete(child);
                try
                {
                    if ((attributes & FileAttributes.ReadOnly) != 0) folder.Attributes = FileAttributes.Directory;
                    folder.Delete();
                }
                catch (Exception) { }
                return freed;
            }
            catch (Exception) { return 0; }
        }
    }

    public static class Restore
    {
        [DllImport("SrClient.dll")]
        public static extern int SRRemoveRestorePoint(int index);
    }

    // Windows Update needs callback objects before it starts a background job.
    // These do nothing, because the script polls the job for progress.
    [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("88AEE058-D4B0-4725-A2F1-814A67AE964C")]
    public interface ISearchDone { void Invoke(IntPtr job, IntPtr args); }
    [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("77254866-9F5B-4C8E-B9E2-C77A8530D64B")]
    public interface IDownloadDone { void Invoke(IntPtr job, IntPtr args); }
    [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("8C3F1CDD-6173-4591-AEBD-A56A53CA77C1")]
    public interface IDownloadProgress { void Invoke(IntPtr job, IntPtr args); }
    [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("45F4F6F3-D602-4F98-9A8A-3EFA152AD2D3")]
    public interface IInstallDone { void Invoke(IntPtr job, IntPtr args); }
    [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("E01402D5-F8DA-43BA-A012-38894BD048F1")]
    public interface IInstallProgress { void Invoke(IntPtr job, IntPtr args); }

    [ComVisible(true), ClassInterface(ClassInterfaceType.None)]
    public class SearchDone : ISearchDone { public void Invoke(IntPtr job, IntPtr args) { } }
    [ComVisible(true), ClassInterface(ClassInterfaceType.None)]
    public class DownloadDone : IDownloadDone { public void Invoke(IntPtr job, IntPtr args) { } }
    [ComVisible(true), ClassInterface(ClassInterfaceType.None)]
    public class DownloadProgress : IDownloadProgress { public void Invoke(IntPtr job, IntPtr args) { } }
    [ComVisible(true), ClassInterface(ClassInterfaceType.None)]
    public class InstallDone : IInstallDone { public void Invoke(IntPtr job, IntPtr args) { } }
    [ComVisible(true), ClassInterface(ClassInterfaceType.None)]
    public class InstallProgress : IInstallProgress { public void Invoke(IntPtr job, IntPtr args) { } }

    public static class Updates
    {
        private static object Call(object target, string name, params object[] args)
        {
            try { return target.GetType().InvokeMember(name, BindingFlags.InvokeMethod, null, target, args); }
            catch (TargetInvocationException ex) { throw ex.InnerException ?? ex; }
        }

        private static object Get(object target, string name)
        {
            try { return target.GetType().InvokeMember(name, BindingFlags.GetProperty, null, target, null); }
            catch (TargetInvocationException ex) { throw ex.InnerException ?? ex; }
        }

        public static object BeginSearch(object searcher, string criteria)
        {
            return Call(searcher, "BeginSearch", criteria, new SearchDone(), "Search");
        }

        public static object Begin(object target, string kind)
        {
            if (kind == "Download") return Call(target, "BeginDownload", new DownloadProgress(), new DownloadDone(), kind);
            return Call(target, "BeginInstall", new InstallProgress(), new InstallDone(), kind);
        }

        public static object End(object target, string kind, object job)
        {
            return Call(target, "End" + kind, job);
        }

        public static bool IsCompleted(object job) { return Convert.ToBoolean(Get(job, "IsCompleted")); }

        public static int Percent(object job)
        {
            try { return Convert.ToInt32(Get(Call(job, "GetProgress"), "PercentComplete")); }
            catch (Exception) { return 0; }
        }

        public static int Index(object job)
        {
            try { return Convert.ToInt32(Get(Call(job, "GetProgress"), "CurrentUpdateIndex")); }
            catch (Exception) { return 0; }
        }
    }
}
'@
    try {
        Add-Type -TypeDefinition $source -ErrorAction Stop
        $script:NativeReady = $true
    }
    catch {
        Write-RepairError -Context 'Compile helper code' -ErrorRecord $_
    }
}

# Quote one command-line argument when it contains spaces.
function ConvertTo-ArgumentString {
    param([string[]]$ArgumentList)
    $quoted = foreach ($argument in $ArgumentList) {
        if ($argument -like '/Source:*' -and $argument -match '\s') { '/Source:"' + $argument.Substring(8) + '"' }
        elseif ($argument -match '[\s"]') { '"' + ($argument -replace '"', '\"') + '"' } else { $argument }
    }
    return (@($quoted) -join ' ')
}

# Run a Windows program with no window, log its output, and optionally show live progress.
function Invoke-HiddenCommand {
    param(
        [string]$FilePath,
        [string[]]$ArgumentList = @(),
        [string]$InputText = '',
        [switch]$Unicode,
        [switch]$ShowProgress,
        [string]$ProgressLabel = ''
    )

    Write-RepairLog -Message ("Command: {0} {1}" -f $FilePath, ($ArgumentList -join ' '))
    $lines = New-Object System.Collections.Generic.List[string]
    $code = 1
    $started = Get-Date
    if ($ShowProgress) { Show-BusyBar -Label $ProgressLabel -Elapsed ([TimeSpan]::Zero) }

    try {
        if ($script:NativeReady) {
            $runner = New-Object PetesRepair.HiddenProcess
            $runner.Start($FilePath, (ConvertTo-ArgumentString -ArgumentList $ArgumentList), $InputText, [bool]$Unicode)
            $lastDraw = [DateTime]::MinValue
            $percent = -1.0
            while ($true) {
                $done = $runner.Finished
                while ($null -ne ($line = $runner.Next())) {
                    $partial = ($line.Length -gt 0 -and $line[0] -eq [char]1)
                    if ($partial) { $line = $line.Substring(1) }
                    $isProgress = $false
                    if ($ShowProgress -and $line -match '(\d{1,3}(?:[.,]\d+)?)\s*%') {
                        $isProgress = $true
                        $percent = [double]::Parse($Matches[1].Replace(',', '.'), [Globalization.CultureInfo]::InvariantCulture)
                    }
                    if (-not $partial -and -not $isProgress -and -not [string]::IsNullOrWhiteSpace($line)) {
                        $lines.Add($line.Trim()) | Out-Null
                    }
                }
                if ($ShowProgress -and ((Get-Date) - $lastDraw).TotalMilliseconds -ge 200) {
                    $lastDraw = Get-Date
                    if ($percent -ge 0) { Show-ProgressBar -Percent $percent -Label $ProgressLabel }
                    else { Show-BusyBar -Label $ProgressLabel -Elapsed ((Get-Date) - $started) }
                }
                if ($done) { break }
                Start-Sleep -Milliseconds 100
            }
            $code = $runner.ExitCode
        }
        else {
            # Fallback when helper code cannot be compiled.
            $outFile = [IO.Path]::GetTempFileName()
            $startArgs = @{ FilePath = $FilePath; WindowStyle = 'Hidden'; PassThru = $true; RedirectStandardOutput = $outFile; ErrorAction = 'Stop' }
            if ($ArgumentList.Count -gt 0) { $startArgs.ArgumentList = (ConvertTo-ArgumentString -ArgumentList $ArgumentList) }
            $inFile = $null
            if ($InputText) {
                $inFile = [IO.Path]::GetTempFileName()
                [IO.File]::WriteAllText($inFile, $InputText)
                $startArgs.RedirectStandardInput = $inFile
            }
            $process = Start-Process @startArgs
            $null = $process.Handle
            $process.WaitForExit()
            $code = $process.ExitCode
            $text = [IO.File]::ReadAllText($outFile) -replace "`0", ''
            foreach ($line in ($text -split "[`r`n]+")) {
                if (-not [string]::IsNullOrWhiteSpace($line)) { $lines.Add($line.Trim()) | Out-Null }
            }
            Remove-Item -LiteralPath $outFile -Force -ErrorAction SilentlyContinue
            if ($inFile) { Remove-Item -LiteralPath $inFile -Force -ErrorAction SilentlyContinue }
        }
    }
    catch {
        Write-RepairError -Context ("Run {0}" -f $FilePath) -ErrorRecord $_
        $code = 1
    }

    if ($ShowProgress) {
        if ($code -eq 0 -or $code -eq 3010) { Show-ProgressBar -Percent 100 -Label $ProgressLabel }
        Complete-ProgressBar
    }
    foreach ($line in $lines) { Write-RepairLog -Message $line }
    Write-RepairLog -Message ("Exit code: {0}" -f $code)
    $script:LastCommandText = ($lines -join ' ')
    return [pscustomobject]@{ Code = [int]$code; Text = $script:LastCommandText; Lines = $lines.ToArray() }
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

# Create the log folders and open the run log.
function Initialize-RepairLogging {
    $script:LogDirectory = $script:Settings.LogDirectory
    $script:ReportDirectory = $script:Settings.ReportDirectory
    foreach ($folder in @($script:LogDirectory, $script:ReportDirectory)) {
        New-Item -ItemType Directory -Path $folder -Force -WhatIf:$false -ErrorAction Stop | Out-Null
    }

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $script:LogFile = Join-Path $script:LogDirectory ("PetesRepair-{0}.log" -f $stamp)

    Write-RepairLog -Message ("Pete's Repair {0} started." -f $script:Version) -Level 'STEP'
    Write-RepairLog -Message $script:Copyright
    Write-RepairLog -Message ("Log file: {0}" -f $script:LogFile)
    Write-RepairLog -Message ("PowerShell: {0}" -f $PSVersionTable.PSVersion)
    try { Write-RepairLog -Message ("User: {0}" -f [Security.Principal.WindowsIdentity]::GetCurrent().Name) } catch { }
    Write-RepairLog -Message ("Command line switches: {0}" -f (($script:BoundParameters.Keys | Sort-Object) -join ', '))
}

# Show the copyright banner and pause so it can be read.
function Show-RepairBanner {
    Write-Screen ''
    Write-Screen '============================================================'
    Write-Screen ("  PETE'S REPAIR  {0}" -f $script:Version)
    Write-Screen ("  {0}" -f $script:Copyright)
    Write-Screen '============================================================'
    Write-Screen ''

    $seconds = [int]$script:Settings.StartupPauseSeconds
    if ($seconds -gt 0) {
        Write-Screen ("Starting in {0} seconds..." -f $seconds)
        Start-Sleep -Seconds $seconds
    }
}

# ---------------------------------------------------------------- menu and plan

# Ask a yes/no question. Enter keeps the current value.
function Read-YesNo {
    param(
        [string]$Prompt,
        [bool]$Current
    )

    if ($Current) { $hint = 'Y/n' } else { $hint = 'y/N' }
    $answer = Read-Screen ("{0} [{1}]" -f $Prompt, $hint)
    if ($answer -match '^\s*[Yy]') { return $true }
    if ($answer -match '^\s*[Nn]') { return $false }
    return $Current
}

# Let Custom mode change settings that were not passed as switches.
function Edit-RepairSettings {
    Write-Screen ''
    Write-Screen 'Settings. Press Enter to keep the value in brackets.'

    $folders = [ordered]@{ LogDirectory = 'Log folder'; ReportDirectory = 'Report folder'; DesktopDirectory = 'Desktop folder' }
    foreach ($name in $folders.Keys) {
        if (Test-Bound $name) { continue }
        $current = $script:Settings[$name]
        if ($name -eq 'DesktopDirectory') { $current = Get-LoggedOnDesktop }
        $answer = (Read-Screen ("{0} [{1}]" -f $folders[$name], $current)).Trim().Trim('"')
        if ($answer) {
            try { $script:Settings[$name] = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($answer) }
            catch { Write-Screen 'That folder path is not valid. The current value was kept.' }
        }
    }
    if (-not (Test-Bound 'RebootDelaySeconds')) {
        $answer = Read-Screen ("Restart delay seconds [{0}]" -f $script:Settings.RebootDelaySeconds)
        $parsed = 0
        if ([int]::TryParse($answer, [ref]$parsed) -and $parsed -ge 0) { $script:Settings.RebootDelaySeconds = $parsed }
    }

    # These are stored as "skip" values, so the question asks the opposite.
    $inverted = [ordered]@{
        SkipReboot            = 'Restart when the run finishes?'
        KeepScript            = 'Delete this script after a successful report?'
        SkipRestorePoint      = 'Create a restore point first?'
        SkipOpenReportOnLogon = 'Open the HTML report at the next logon?'
        SkipTrim              = 'Run TRIM on solid-state drives at the next logon?'
        SkipFailedUpdateCheck = 'Check for failed Windows updates after the restart?'
    }
    foreach ($name in $inverted.Keys) {
        if (-not (Test-Bound $name)) {
            $script:Settings[$name] = -not (Read-YesNo -Prompt $inverted[$name] -Current (-not $script:Settings[$name]))
        }
    }
    if (-not (Test-Bound 'IncludeFeatureUpdates')) { $script:Settings.IncludeFeatureUpdates = Read-YesNo -Prompt 'Include Windows feature updates when installing updates?' -Current $script:Settings.IncludeFeatureUpdates }
    if (-not (Test-Bound 'IncludeDriverUpdates')) { $script:Settings.IncludeDriverUpdates = Read-YesNo -Prompt 'Include driver updates when installing updates?' -Current $script:Settings.IncludeDriverUpdates }
    if (-not (Test-Bound 'ResetBase')) { $script:Settings.ResetBase = Read-YesNo -Prompt 'Run DISM /ResetBase (installed updates can no longer be removed)?' -Current $script:Settings.ResetBase }
}

# Turn category names from the command line into known category IDs.
function ConvertTo-CategoryIds {
    param([string[]]$Names)
    $ids = @()
    foreach ($name in (($Names -join ',') -split '[,;\s]+')) {
        if (-not $name) { continue }
        $match = @($script:CategoryList | Where-Object { $_.Id -eq $name })
        if ($match.Count -eq 0) {
            Write-Screen ("Unknown category: {0}" -f $name)
            Write-Screen ("Categories: {0}" -f (($script:CategoryList | ForEach-Object { $_.Id }) -join ', '))
            Restore-RepairColors
            exit 2
        }
        $ids += $match[0].Id
    }
    return $ids
}

# Let the user toggle whole categories for Custom mode.
function Select-RepairCategories {
    $chosen = @{}
    $fiveStage = [bool]$script:Settings.ChkdskFullScan
    $message = ''
    while ($true) {
        try { Clear-Host } catch { }
        Write-Screen ''
        Write-Screen '  Choose what to run'
        Write-Screen ''
        for ($i = 0; $i -lt $script:CategoryList.Count; $i++) {
            $category = $script:CategoryList[$i]
            $mark = ' '
            if ($chosen.ContainsKey($category.Id)) { $mark = 'X' }
            $label = $category.Label
            if ($category.Id -eq 'DiskCheck') {
                if ($fiveStage) { $label += ' (five-stage)' } else { $label += ' (three-stage)' }
            }
            Write-Screen ('  [{0}] {1,2}  {2}' -f $mark, ($i + 1), $label)
        }
        Write-Screen ''
        Write-Screen '  Type numbers to turn categories on or off, such as 1 2 5.'
        Write-Screen '  A = all   F = switch between three-stage and five-stage disk check'
        Write-Screen '  S = settings   R = run   Q = quit'
        Write-Screen ''
        if ($message) { Write-Screen ("  {0}" -f $message); $message = '' }

        $answer = (Read-Screen '  Choice').Trim()
        foreach ($token in ($answer -split '[,;\s]+')) {
            if (-not $token) { continue }
            $number = 0
            if ([int]::TryParse($token, [ref]$number) -and $number -ge 1 -and $number -le $script:CategoryList.Count) {
                $id = $script:CategoryList[$number - 1].Id
                if ($chosen.ContainsKey($id)) { $chosen.Remove($id) } else { $chosen[$id] = $true }
                continue
            }
            switch -Regex ($token) {
                '^(A|All)$' { foreach ($category in $script:CategoryList) { $chosen[$category.Id] = $true } }
                '^F$' { $fiveStage = -not $fiveStage; $chosen['DiskCheck'] = $true }
                '^(S|Settings)$' { Edit-RepairSettings }
                '^(Q|Quit)$' { Stop-RepairMenu }
                '^(R|Run)$' {
                    if ($chosen.Count -eq 0) { $message = 'Pick at least one category first.'; break }
                    $script:SelectedCategories = @($script:CategoryList | Where-Object { $chosen.ContainsKey($_.Id) } | ForEach-Object { $_.Id })
                    $script:Settings.ChkdskFullScan = $fiveStage
                    $script:Settings.ChkdskFixOnly = -not $fiveStage
                    return
                }
                default { $message = "'{0}' is not a choice." -f $token }
            }
        }
    }
}

# Leave the menu without changing anything.
function Stop-RepairMenu {
    Write-Screen 'Cancelled. The script was left in place.'
    Restore-RepairColors
    exit 2
}

# Use a mode switch when present. Otherwise show the menu.
function Select-RepairMode {
    $chosen = @()
    if ($Custom -or (Test-Bound 'Categories')) { $chosen += 'Custom' }
    if ($Repair) { $chosen += 'Repair' }
    if ($Full) { $chosen += 'Full' }
    if ($Toolkit) { $chosen += 'Toolkit' }
    if ($ExtendedFull) { $chosen += 'ExtendedFull' }

    if ($chosen.Count -gt 1) {
        Write-Screen 'Use only one mode switch: -Custom, -Repair, -Full, -Toolkit, or -ExtendedFull.'
        Restore-RepairColors
        exit 2
    }
    if ($chosen.Count -eq 1) {
        $script:SelectedMode = $chosen[0]
        if ($chosen[0] -eq 'Custom') {
            if (Test-Bound 'Categories') { $script:SelectedCategories = @(ConvertTo-CategoryIds -Names $Categories) }
            else { Select-RepairCategories }
        }
        return
    }

    while ($true) {
        Write-Screen ''
        Write-Screen '  Choose a mode'
        Write-Screen ''
        Write-Screen '  1  Custom         Pick the categories to run'
        Write-Screen '  2  Repair         Disk cleanup, print spooler, update cache, Windows repairs'
        Write-Screen '  3  Full           Repair, plus every profile cache and browser cache'
        Write-Screen '  4  Toolkit        Full, plus network, WMI, Search, policy, and sign-in cleanup'
        Write-Screen '  5  Extended Full  Toolkit, plus Windows updates and the five-stage disk check'
        Write-Screen '  H  Help           Show every switch'
        Write-Screen '  Q  Quit'
        Write-Screen ''
        Write-Screen '  Options 2 to 5 start right away. The report opens at the next logon.'
        Write-Screen ''

        $choice = (Read-Screen '  Choose a mode').Trim()
        switch -Regex ($choice) {
            '^(1|Custom)$'         { $script:SelectedMode = 'Custom' }
            '^(2|Repair)$'         { $script:SelectedMode = 'Repair' }
            '^(3|Full)$'           { $script:SelectedMode = 'Full' }
            '^(4|Toolkit)$'        { $script:SelectedMode = 'Toolkit' }
            '^(5|Extended.*)$'     { $script:SelectedMode = 'ExtendedFull' }
            '^(H|Help|\?)$'        { Show-RepairHelp }
            '^(Q|Quit)$'           { Stop-RepairMenu }
            default                { Write-Screen '  Enter 1 to 5, H, or Q.' }
        }
        if ($script:SelectedMode) { break }
    }

    if ($script:SelectedMode -eq 'Custom') { Select-RepairCategories }
}

# Work out which jobs run for the chosen mode and switches.
function Set-RepairPlan {
    $jobs = @()
    $mode = $script:SelectedMode
    if ($mode -eq 'Custom') {
        foreach ($category in $script:CategoryList) {
            if ($script:SelectedCategories -contains $category.Id) { $jobs += $category.Jobs }
        }
    }
    else {
        $jobs += @('RestorePointCleanup', 'DiskCleanup', 'Spooler', 'UpdateReset', 'OldUpdateFolders', 'UpdateScanTask', 'Dism', 'Sfc', 'DiskCheck')
        if ($mode -ne 'Repair') { $jobs += @('ProfileCleanup', 'BrowserCache') }
        if ($mode -eq 'Toolkit' -or $mode -eq 'ExtendedFull') {
            $jobs += @('SignInData', 'ComponentCleanup', 'SearchRebuild', 'Wmi', 'PolicyRefresh', 'NetworkReset')
        }
        if ($mode -eq 'ExtendedFull') { $jobs += @('Updates', 'FiveStageCheck') }
    }
    foreach ($job in $jobs) { $script:Plan[$job] = $true }

    $s = $script:Settings
    if ($s.InstallUpdates) { $script:Plan.Updates = $true }
    if ($s.ClearSignInData) { $script:Plan.SignInData = $true }
    if ($s.ChkdskFullScan) { $script:Plan.FiveStageCheck = $true; $script:Plan.DiskCheck = $true }
    if ($s.ChkdskFixOnly) { $script:Plan.FiveStageCheck = $false }

    $skips = @{
        SkipRestorePointCleanup    = 'RestorePointCleanup'
        SkipDiskCleanup            = 'DiskCleanup'
        SkipSpooler                = 'Spooler'
        SkipUpdateReset            = 'UpdateReset'
        SkipOldUpdateFolderRemoval = 'OldUpdateFolders'
        SkipUpdateScanTask         = 'UpdateScanTask'
        SkipDism                   = 'Dism'
        SkipSfc                    = 'Sfc'
        SkipProfileCleanup         = 'ProfileCleanup'
        SkipBrowserCache           = 'BrowserCache'
        SkipComponentCleanup       = 'ComponentCleanup'
        SkipWmi                    = 'Wmi'
        SkipSearchRebuild          = 'SearchRebuild'
        SkipPolicyRefresh          = 'PolicyRefresh'
        SkipNetworkReset           = 'NetworkReset'
        SkipWindowsUpdate          = 'Updates'
        SkipChkdsk                 = 'DiskCheck'
    }
    foreach ($name in $skips.Keys) {
        if ($s[$name]) { $script:Plan[$skips[$name]] = $false }
    }
    if ($s.ResetBase) { $script:Plan.ComponentCleanup = $true }
}

# Read free space on the system drive.
function Get-SystemDriveFreeBytes {
    try {
        return [int64](New-Object IO.DriveInfo($script:SystemDrive)).AvailableFreeSpace
    }
    catch {
        return $null
    }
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
        # CIM is used directly so this works when the Storage module fails to load.
        $mediaNames = @{ 3 = 'HDD'; 4 = 'SSD'; 5 = 'SCM' }
        $healthNames = @{ 0 = 'Healthy'; 1 = 'Warning'; 2 = 'Unhealthy' }
        $disks = @(Get-CimInstance -Namespace 'root\Microsoft\Windows\Storage' -ClassName MSFT_PhysicalDisk -ErrorAction Stop)
        foreach ($disk in $disks) {
            $health = [string]$healthNames[[int]$disk.HealthStatus]
            if (-not $health) { $health = 'Unknown' }
            $media = [string]$mediaNames[[int]$disk.MediaType]
            if (-not $media) { $media = 'Unspecified' }
            $line = 'Disk {0}: {1}, health {2}' -f $disk.FriendlyName, $media, $health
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

# ---------------------------------------------------------------- restore points

# List restore points, oldest first.
function Get-RepairRestorePoints {
    if (-not (Get-Command -Name 'Get-ComputerRestorePoint' -ErrorAction SilentlyContinue)) { return @() }
    return @(Get-ComputerRestorePoint -ErrorAction Stop | Sort-Object { [int]$_.SequenceNumber })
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
        $before = @(Get-RepairRestorePoints)
        $newestBefore = -1
        if ($before.Count -gt 0) { $newestBefore = [int]$before[-1].SequenceNumber }

        # Windows allows one restore point per 24 hours unless that limit was changed.
        $limitMinutes = 1440
        $limit = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -Name 'SystemRestorePointCreationFrequency' -ErrorAction SilentlyContinue
        if ($null -ne $limit) { $limitMinutes = [int]$limit.SystemRestorePointCreationFrequency }
        if ($before.Count -gt 0) {
            $ageMinutes = -1
            try { $ageMinutes = ((Get-Date) - [Management.ManagementDateTimeConverter]::ToDateTime($before[-1].CreationTime)).TotalMinutes } catch { }
            if ($ageMinutes -ge 0 -and $ageMinutes -lt $limitMinutes) {
                Add-StepResult -Name 'Restore point' -Status 'OK' -Detail ("A recent restore point already exists: {0}." -f $before[-1].Description)
                return
            }
        }

        Checkpoint-Computer -Description 'Before Pete''s Repair' -RestorePointType 'MODIFY_SETTINGS' -WarningAction SilentlyContinue -ErrorAction Stop

        # Windows skips creation without an error when a point was made in the last 24 hours.
        $after = @(Get-RepairRestorePoints)
        if ($after.Count -gt 0 -and [int]$after[-1].SequenceNumber -gt $newestBefore) {
            $script:RestorePointCreated = $true
            Add-StepResult -Name 'Restore point' -Status 'OK' -Detail 'Restore point created.'
        }
        else {
            Add-StepResult -Name 'Restore point' -Status 'WARN' -Detail 'Windows did not create a new restore point. One may already exist from the last 24 hours.'
        }
    }
    catch {
        Write-RepairError -Context 'Restore point' -ErrorRecord $_
        Add-StepResult -Name 'Restore point' -Status 'WARN' -Detail $_.Exception.Message
    }
}

# Space used by restore points and other shadow copies.
function Get-ShadowStorageBytes {
    try {
        $sum = [int64]0
        foreach ($storage in @(Get-CimInstance -ClassName Win32_ShadowStorage -ErrorAction Stop)) { $sum += [int64]$storage.UsedSpace }
        return $sum
    }
    catch { return $null }
}

# Keep only the newest restore point. That is the new one when creation worked.
function Clear-OldRestorePoints {
    if (-not $script:RepairCmdlet.ShouldProcess($env:COMPUTERNAME, 'Delete restore points older than the newest one')) {
        Add-StepResult -Name 'Old restore points' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }
    if (-not $script:NativeReady) {
        Add-StepResult -Name 'Old restore points' -Status 'WARN' -Detail 'Helper code was unavailable, so no restore points were deleted.'
        return
    }

    try {
        $points = @(Get-RepairRestorePoints)
        if ($points.Count -le 1) {
            Add-StepResult -Name 'Old restore points' -Status 'OK' -Detail 'There were no older restore points to delete.'
            return
        }

        $keep = $points[-1]
        $usedBefore = Get-ShadowStorageBytes
        $freeBefore = Get-SystemDriveFreeBytes
        $removed = 0
        $failed = 0
        for ($i = 0; $i -lt $points.Count - 1; $i++) {
            $point = $points[$i]
            $result = [PetesRepair.Restore]::SRRemoveRestorePoint([int]$point.SequenceNumber)
            if ($result -eq 0) {
                $removed++
                Write-RepairLog -Message ("Deleted restore point {0}: {1}" -f $point.SequenceNumber, $point.Description)
            }
            else {
                $failed++
                Write-RepairLog -Message ("Could not delete restore point {0} (code {1})." -f $point.SequenceNumber, $result) -Level 'WARN'
            }
        }

        $recovered = [int64]0
        if ($removed -gt 0) {
            Start-Sleep -Seconds 3
            $usedAfter = Get-ShadowStorageBytes
            $freeAfter = Get-SystemDriveFreeBytes
            if ($null -ne $usedBefore -and $null -ne $usedAfter -and $usedBefore -gt $usedAfter) { $recovered = $usedBefore - $usedAfter }
            elseif ($null -ne $freeBefore -and $null -ne $freeAfter -and $freeAfter -gt $freeBefore) { $recovered = $freeAfter - $freeBefore }
            $script:Stats.RestorePointBytes += $recovered
        }

        $kept = 'the newest existing restore point'
        if ($script:RestorePointCreated) { $kept = 'the new restore point' }
        $detail = 'Deleted {0} older restore points ({1}) and kept {2}.' -f $removed, (Format-ByteSize $recovered), $kept
        if ($failed -gt 0) { Add-StepResult -Name 'Old restore points' -Status 'WARN' -Detail ("{0} {1} could not be deleted." -f $detail, $failed) }
        else { Add-StepResult -Name 'Old restore points' -Status 'OK' -Detail $detail }
    }
    catch {
        Write-RepairError -Context 'Old restore points' -ErrorRecord $_
        Add-StepResult -Name 'Old restore points' -Status 'WARN' -Detail $_.Exception.Message
    }
}

# Create a folder for elevated task scripts that only administrators can change.
function Initialize-TaskDirectory {
    if (Test-Path -LiteralPath $script:TaskDirectory) {
        $item = Get-Item -LiteralPath $script:TaskDirectory -Force
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'The task folder is a link and cannot be used.' }
    }
    else {
        New-Item -ItemType Directory -Path $script:TaskDirectory -Force -ErrorAction Stop | Out-Null
    }
    # icacls avoids the Security module, which fails to load on some PCs.
    $icacls = Join-Path $env:SystemRoot 'System32\icacls.exe'
    Invoke-HiddenCommand -FilePath $icacls -ArgumentList @($script:TaskDirectory, '/setowner', '*S-1-5-32-544') | Out-Null
    $reset = Invoke-HiddenCommand -FilePath $icacls -ArgumentList @($script:TaskDirectory, '/reset')
    if ($reset.Code -ne 0) { throw 'Could not secure the task folder.' }
    $result = Invoke-HiddenCommand -FilePath $icacls -ArgumentList @($script:TaskDirectory, '/inheritance:r', '/grant:r', '*S-1-5-32-544:(OI)(CI)F', '*S-1-5-18:(OI)(CI)F')
    if ($result.Code -ne 0) { throw 'Could not secure the task folder.' }
}

# Write a fresh task script so it takes the locked-down permissions of its folder.
function Write-TaskScript {
    param([string]$Path, [string]$Content)
    Initialize-TaskDirectory
    if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Force -ErrorAction Stop }
    Set-Content -LiteralPath $Path -Value $Content -Encoding UTF8 -ErrorAction Stop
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
    Write-TaskScript -Path $script:HelperPath -Content $helper
    Remove-Item -LiteralPath (Join-Path $script:RepairRoot 'Start-WindowsUpdateScan.ps1') -Force -ErrorAction SilentlyContinue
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
        Register-ScheduledTask -TaskName $script:UpdateTaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null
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

# Wait up to 10 minutes for cleanmgr to exit. Do not kill it.
function Wait-DiskCleanup {
    $deadline = (Get-Date).AddMinutes($script:DiskCleanupTimeoutMinutes)
    Start-Sleep -Seconds 3
    while ((Get-Date) -lt $deadline) {
        $running = @(Get-Process -Name 'cleanmgr' -ErrorAction SilentlyContinue)
        if ($running.Count -eq 0) {
            return $true
        }
        Start-Sleep -Seconds 3
    }
    return $false
}

# Run one Disk Cleanup pass and measure recovered space from the free-space change.
function Invoke-DiskCleanup {
    $Label = 'Disk cleanup'
    $Handlers = @(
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
        'Update Cleanup',
        'Upgrade Discarded Files'
    )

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
        Start-Process -FilePath $cleanmgr -ArgumentList '/sagerun:1' -WindowStyle Hidden -ErrorAction Stop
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
            Add-StepResult -Name $Label -Status 'WARN' -Detail ("Disk Cleanup was still running after {0} minutes. The script continued without stopping it." -f $script:DiskCleanupTimeoutMinutes)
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
        Stop-Service -Name $Name -Force -WarningAction SilentlyContinue -ErrorAction Stop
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
            Start-Service -Name $Name -WarningAction SilentlyContinue -ErrorAction Stop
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
            try {
                if ($script:NativeReady) {
                    $size = [int64][PetesRepair.TempCleaner]::Delete((New-Object IO.DirectoryInfo($folder.FullName)))
                    if (Test-Path -LiteralPath $folder.FullName) {
                        $bytes += $size
                        $size = Get-PathSizeBytes -Path $folder.FullName
                        Remove-Item -LiteralPath $folder.FullName -Recurse -Force -ErrorAction Stop
                    }
                }
                else {
                    $size = Get-PathSizeBytes -Path $folder.FullName
                    Remove-Item -LiteralPath $folder.FullName -Recurse -Force -ErrorAction Stop
                }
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

# Stop update services, rename the update caches, and start the services again.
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
}

# Show Windows error codes in the familiar 0x8007.... form.
function Format-ErrorCode {
    param([int]$Code)
    if ($Code -lt -1) { return ('0x{0:X8}' -f $Code) }
    return [string]$Code
}

# Explain the Windows servicing errors seen most often.
function Get-ServicingErrorHint {
    param([int]$Code)
    switch (Format-ErrorCode -Code $Code) {
        '0x800F0915' { return 'Windows could not find the files needed for the repair. Try again with -DismSource pointing at matching Windows installation media.' }
        '0x800F081F' { return 'Windows could not find the files needed for the repair. Try again with -DismSource pointing at matching Windows installation media.' }
        '0x80073712' { return 'The Windows component store is damaged. DISM has to repair it before this update can install.' }
        '0x800F0831' { return 'The Windows component store is damaged. DISM has to repair it before this update can install.' }
        default { return '' }
    }
}

# Run a Windows program and record the exit code as a step result.
function Invoke-NativeCommand {
    param(
        [string]$FilePath,
        [string[]]$ArgumentList,
        [string]$Name,
        [int[]]$SuccessCodes = @(0),
        [string]$InputText = '',
        [switch]$ShowProgress,
        [string]$ProgressLabel = ''
    )

    $script:StepStarted = Get-Date
    $result = Invoke-HiddenCommand -FilePath $FilePath -ArgumentList $ArgumentList -InputText $InputText -ShowProgress:$ShowProgress -ProgressLabel $ProgressLabel
    $code = Format-ErrorCode -Code $result.Code
    if ($SuccessCodes -contains $result.Code) {
        Add-StepResult -Name $Name -Status 'OK' -Detail ("Exit code {0}." -f $code)
        return $result.Code
    }

    # Keep the explanation the program printed, without its banner lines.
    $reason = Get-ServicingErrorHint -Code $result.Code
    if (-not $reason) {
        $useful = @($result.Lines | Where-Object { $_ -notmatch '^(Deployment Image Servicing|(Image )?Version:|Error: |The DISM log file|Updating policy)' })
        $reason = $useful -join ' '
        if ($reason.Length -gt 300) { $reason = $reason.Substring(0, 300) + '...' }
    }
    Add-StepResult -Name $Name -Status 'FAIL' -Detail (("Error {0}. {1}" -f $code, $reason).Trim())
    return $result.Code
}

# Check the component store, then repair it with DISM RestoreHealth.
function Invoke-ComponentRepair {
    if (-not $script:RepairCmdlet.ShouldProcess('Windows component store', 'Run DISM CheckHealth and RestoreHealth')) {
        Add-StepResult -Name 'DISM' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $dism = Join-Path $env:SystemRoot 'System32\dism.exe'
    $script:StepStarted = Get-Date
    $check = Invoke-HiddenCommand -FilePath $dism -ArgumentList @('/Online', '/Cleanup-Image', '/CheckHealth', '/English')
    if ($check.Code -ne 0) { Add-StepResult -Name 'DISM CheckHealth' -Status 'FAIL' -Detail ("Error {0}." -f (Format-ErrorCode -Code $check.Code)) }
    elseif ($check.Text -match 'cannot be repaired') { Add-StepResult -Name 'DISM CheckHealth' -Status 'FAIL' -Detail 'The component store cannot be repaired.' }
    elseif ($check.Text -match 'is repairable') { Add-StepResult -Name 'DISM CheckHealth' -Status 'OK' -Detail 'Windows found repairable damage in the component store. DISM RestoreHealth runs next to fix it.' }
    elseif ($check.Text -match 'No component store corruption') { Add-StepResult -Name 'DISM CheckHealth' -Status 'OK' -Detail 'No component store corruption detected.' }
    else { Add-StepResult -Name 'DISM CheckHealth' -Status 'OK' -Detail 'Exit code 0.' }

    $arguments = @('/Online', '/Cleanup-Image', '/RestoreHealth')
    if (-not [string]::IsNullOrWhiteSpace($script:Settings.DismSource)) {
        $arguments += ('/Source:{0}' -f $script:Settings.DismSource.Trim().Trim('"'))
        $arguments += '/LimitAccess'
    }
    $restore = Invoke-NativeCommand -FilePath $dism -ArgumentList $arguments -Name 'DISM RestoreHealth' -SuccessCodes @(0, 3010) -ShowProgress -ProgressLabel 'Repairing Windows image'

    if ($restore -ne 0 -and $restore -ne 3010) {
        $script:DismRepairFailed = $true
        Write-RepairLog -Message ("DISM log: {0}" -f (Join-Path $env:SystemRoot 'Logs\DISM\dism.log')) -Level 'WARN'
        Write-RepairLog -Message ("CBS log: {0}" -f (Join-Path $env:SystemRoot 'Logs\CBS\CBS.log')) -Level 'WARN'
    }
}

# Scan and repair protected system files with SFC.
function Invoke-SystemFileCheck {
    if (-not $script:RepairCmdlet.ShouldProcess('System files', 'Run sfc /scannow')) {
        Add-StepResult -Name 'SFC' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $sfc = Join-Path $env:SystemRoot 'System32\sfc.exe'
    # SFC writes UTF-16 text when its output is captured.
    $result = Invoke-HiddenCommand -FilePath $sfc -ArgumentList @('/scannow') -Unicode -ShowProgress -ProgressLabel 'Checking system files'
    $code = $result.Code
    $text = $result.Text -replace '\s+', ' '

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

        # The three built-in service profiles are reported together.
        $displayName = $leaf
        if ($isServiceSid) { $displayName = 'System profile' }

        $profiles.Add([pscustomobject]@{
            Sid       = $sid
            Path      = $path
            Name      = $displayName
            IsService = $isServiceSid
        }) | Out-Null
    }

    return $profiles
}

# Delete a temp or cache item. Items in use are skipped silently and never logged.
# Returns the number of bytes actually freed.
function Remove-TempItem {
    param($Item)

    if ($script:NativeReady) { return [int64][PetesRepair.TempCleaner]::Delete($Item) }
    $size = Get-PathSizeBytes -Path $Item.FullName
    Remove-Item -LiteralPath $Item.FullName -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $Item.FullName) { return [int64][Math]::Max(0, $size - (Get-PathSizeBytes -Path $Item.FullName)) }
    return [int64]$size
}

# Delete the contents of a temp or cache folder. Junctions are skipped.
function Remove-DirectoryContents {
    param(
        [string]$Path,
        [string]$ProfileName
    )

    $removed = 0
    $bytes = [int64]0
    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{ Removed = 0; Failed = 0; Bytes = [int64]0; Missing = $true }
    }

    try {
        $root = New-Object IO.DirectoryInfo($Path)
        if (-not ($root.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            foreach ($item in $root.GetFileSystemInfos()) {
                $bytes += Remove-TempItem -Item $item
                $item.Refresh()
                if (-not $item.Exists) { $removed++ }
            }
        }
    }
    catch { }

    Add-CleanedBytes -Bytes $bytes -ProfileName $ProfileName
    return [pscustomobject]@{ Removed = $removed; Failed = 0; Bytes = $bytes; Missing = $false }
}

# Delete cache files that match one name pattern.
function Remove-MatchingFiles {
    param(
        [string]$Path,
        [string]$Filter,
        [string]$ProfileName
    )

    $removed = 0
    $bytes = [int64]0
    if (Test-Path -LiteralPath $Path) {
        try {
            foreach ($item in (New-Object IO.DirectoryInfo($Path)).GetFiles($Filter)) {
                $bytes += Remove-TempItem -Item $item
                $item.Refresh()
                if (-not $item.Exists) { $removed++ }
            }
        }
        catch { }
    }

    Add-CleanedBytes -Bytes $bytes -ProfileName $ProfileName
    return [pscustomobject]@{ Removed = $removed; Failed = 0; Bytes = $bytes }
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

# Clear one kind of data for every profile: Cache, Browser, or SignIn.
function Clear-AllProfileCaches {
    param([ValidateSet('Cache', 'Browser', 'SignIn')][string]$Kind)

    $names = @{ Cache = 'Profile caches'; Browser = 'Browser caches'; SignIn = 'Browser sign-ins' }
    $name = $names[$Kind]
    if (-not $script:RepairCmdlet.ShouldProcess('User profiles', ("Clear {0}" -f $name))) {
        Add-StepResult -Name $name -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $profiles = @(Get-RepairProfiles)
    Write-RepairLog -Message ("Profiles found: {0}" -f $profiles.Count)
    $removed = 0
    $failed = 0
    $bytes = [int64]0

    foreach ($userProfile in $profiles) {
        if ($Kind -ne 'Cache' -and $userProfile.IsService) { continue }
        Write-RepairLog -Message ("{0}: clearing {1} ({2})" -f $name, $userProfile.Name, $userProfile.Path)
        if (-not $script:Stats.ProfilesCleaned.Contains($userProfile.Name)) {
            $script:Stats.ProfilesCleaned.Add($userProfile.Name) | Out-Null
        }

        switch ($Kind) {
            'Cache'   { $result = Clear-OneProfileCache -UserProfile $userProfile }
            'Browser' { $result = Clear-BrowserCaches -UserProfile $userProfile }
            'SignIn'  { $result = Clear-BrowserSignInData -UserProfile $userProfile }
        }
        $removed += $result.Removed
        $failed += $result.Failed
        $bytes += $result.Bytes
        Write-RepairLog -Message ("{0}: {1} cleaned {2}." -f $name, $userProfile.Name, (Format-ByteSize $result.Bytes))
    }

    if ($Kind -eq 'Cache') {
        $shared = @(
            (Join-Path $env:SystemRoot 'Temp'),
            (Join-Path $env:ProgramData 'Microsoft\Windows\WER\ReportArchive'),
            (Join-Path $env:ProgramData 'Microsoft\Windows\WER\ReportQueue'),
            (Join-Path $env:ProgramData 'Microsoft\Windows\WER\Temp')
        )
        foreach ($folder in $shared) {
            $result = Remove-DirectoryContents -Path $folder
            $removed += $result.Removed
            $bytes += $result.Bytes
        }

        try {
            if (Get-Command -Name 'Delete-DeliveryOptimizationCache' -ErrorAction SilentlyContinue) {
                $freeBefore = Get-SystemDriveFreeBytes
                Delete-DeliveryOptimizationCache -Force -WarningAction SilentlyContinue -ErrorAction Stop | Out-Null
                $freeAfter = Get-SystemDriveFreeBytes
                if ($null -ne $freeBefore -and $null -ne $freeAfter -and $freeAfter -gt $freeBefore) {
                    Add-CleanedBytes -Bytes ($freeAfter - $freeBefore)
                    $bytes += $freeAfter - $freeBefore
                }
                Write-RepairLog -Message 'Delivery Optimization cache cleared.'
            }
        }
        catch {
            Write-RepairLog -Message ("Delivery Optimization cache: {0}" -f $_.Exception.Message) -Level 'WARN'
        }
    }

    $detail = 'Cleared {0} items ({1}).' -f $removed, (Format-ByteSize $bytes)
    if ($failed -gt 0) {
        $detail = "{0} {1} items were in use or locked." -f $detail, $failed
        if ($Kind -eq 'SignIn') { $detail += ' Close all browsers and run this again to finish signing out.' }
        Add-StepResult -Name $name -Status 'WARN' -Detail $detail
    }
    else {
        Add-StepResult -Name $name -Status 'OK' -Detail $detail
    }
}

# ---------------------------------------------------------------- Windows Update

# Search for updates while showing activity on screen.
function Find-WindowsUpdates {
    param($Searcher, [string]$Criteria)

    $job = $null
    if ($script:NativeReady) {
        try { $job = [PetesRepair.Updates]::BeginSearch($Searcher.psobject.BaseObject, $Criteria) }
        catch { Write-RepairLog -Message ("Background update search unavailable: {0}" -f $_.Exception.Message) -Level 'WARN' }
    }
    if ($null -eq $job) { return $Searcher.Search($Criteria) }

    $started = Get-Date
    while (-not [PetesRepair.Updates]::IsCompleted($job)) {
        Show-BusyBar -Label 'Searching for updates' -Elapsed ((Get-Date) - $started)
        Start-Sleep -Milliseconds 250
    }
    Complete-ProgressBar
    return [PetesRepair.Updates]::End($Searcher.psobject.BaseObject, 'Search', $job)
}

# Download or install a set of updates with a live progress bar.
# Returns one result object per update, in the same order.
function Invoke-UpdateJob {
    param($Worker, [object[]]$UpdateList, [ValidateSet('Download', 'Install')][string]$Kind)

    $label = 'Downloading updates'
    if ($Kind -eq 'Install') { $label = 'Installing updates' }
    $total = $UpdateList.Count
    $results = New-Object System.Collections.Generic.List[object]
    Show-ProgressBar -Percent 0 -Label $label

    $collection = New-Object -ComObject Microsoft.Update.UpdateColl
    foreach ($update in $UpdateList) { [void]$collection.Add($update) }
    $Worker.Updates = $collection

    $job = $null
    if ($script:NativeReady) {
        try { $job = [PetesRepair.Updates]::Begin($Worker.psobject.BaseObject, $Kind) }
        catch { Write-RepairLog -Message ("Live update progress unavailable: {0}" -f $_.Exception.Message) -Level 'WARN' }
    }

    if ($null -ne $job) {
        while (-not [PetesRepair.Updates]::IsCompleted($job)) {
            $index = [Math]::Min($total, [Math]::Max(1, [PetesRepair.Updates]::Index($job) + 1))
            Show-ProgressBar -Percent ([PetesRepair.Updates]::Percent($job)) -Label ('{0} ({1} of {2})' -f $label, $index, $total)
            Start-Sleep -Milliseconds 500
        }
        $outcome = [PetesRepair.Updates]::End($Worker.psobject.BaseObject, $Kind, $job)
        Write-RepairLog -Message ("Windows Update {0} result: {1}" -f $Kind, $outcome.ResultCode)
        for ($i = 0; $i -lt $total; $i++) { $results.Add($outcome.GetUpdateResult($i)) | Out-Null }
    }
    else {
        # Without live progress, handle one update at a time so the bar still advances.
        for ($i = 0; $i -lt $total; $i++) {
            Show-ProgressBar -Percent (100.0 * $i / $total) -Label ('{0} ({1} of {2})' -f $label, ($i + 1), $total)
            $single = New-Object -ComObject Microsoft.Update.UpdateColl
            [void]$single.Add($UpdateList[$i])
            $Worker.Updates = $single
            try {
                if ($Kind -eq 'Download') { $outcome = $Worker.Download() } else { $outcome = $Worker.Install() }
                $results.Add($outcome.GetUpdateResult(0)) | Out-Null
            }
            catch {
                Write-RepairError -Context ("{0} {1}" -f $Kind, $UpdateList[$i].Title) -ErrorRecord $_
                $results.Add([pscustomobject]@{ ResultCode = 4; HResult = $_.Exception.HResult }) | Out-Null
            }
        }
    }

    Show-ProgressBar -Percent 100 -Label $label
    Complete-ProgressBar
    return $results.ToArray()
}

# True for upgrades to a new Windows version.
function Test-FeatureUpdate {
    param($Update)
    try {
        foreach ($category in @($Update.Categories)) {
            if ($null -ne $category -and [string]$category.CategoryID -eq '3689BDC8-B205-4AF4-8D4A-A63924C5E9D5') { return $true }
        }
    }
    catch { }
    $title = [string]$Update.Title
    if ($title -match 'Feature update|^Upgrade to Windows') { return $true }
    # Insider build upgrades carry no KB number. Cumulative Insider updates do.
    return ($title -match 'Insider Preview' -and $title -notmatch 'KB\d+')
}

# Search, download, and install Windows updates, and record the titles and counts.
function Install-WindowsUpdates {
    if (-not $script:RepairCmdlet.ShouldProcess('Windows Update', 'Search, download, and install updates')) {
        Add-StepResult -Name 'Windows Update' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    try {
        $session = New-Object -ComObject Microsoft.Update.Session
        $searcher = $session.CreateUpdateSearcher()
        $criteria = "IsInstalled=0 and IsHidden=0 and Type='Software'"
        if ($script:Settings.IncludeDriverUpdates) {
            $criteria = 'IsInstalled=0 and IsHidden=0'
        }
        $searchResult = Find-WindowsUpdates -Searcher $searcher -Criteria $criteria
        $script:Stats.UpdatesFound = [int]$searchResult.Updates.Count
        Write-RepairLog -Message ("Windows Update found {0} updates." -f $script:Stats.UpdatesFound)

        $found = @()
        $skipped = 0
        foreach ($update in $searchResult.Updates) {
            $title = [string]$update.Title
            if (-not $script:Settings.IncludeFeatureUpdates -and (Test-FeatureUpdate -Update $update)) {
                $skipped++
                $script:Stats.UpdateTitles.Add(('Skipped feature update: {0}' -f $title)) | Out-Null
                Write-RepairLog -Message ("Skipped feature update: {0}" -f $title)
                continue
            }
            $script:Stats.UpdateTitles.Add($title) | Out-Null
            Write-RepairLog -Message ("Update: {0}" -f $title)
            if (-not $update.EulaAccepted) { $update.AcceptEula() }
            $found += $update
        }
        $skipNote = ''
        if ($skipped -gt 0) { $skipNote = ' Skipped {0} feature update(s). Use -IncludeFeatureUpdates to install them.' -f $skipped }
        if ($found.Count -eq 0) {
            Write-Screen '    No updates to install.'
            Add-StepResult -Name 'Windows Update' -Status 'OK' -Detail ('No applicable updates were found.' + $skipNote)
            return
        }
        Write-Screen ("    Updates found: {0}" -f $found.Count)

        $null = Invoke-UpdateJob -Worker $session.CreateUpdateDownloader() -UpdateList $found -Kind 'Download'
        $ready = @($found | Where-Object { $_.IsDownloaded })
        # Record every attempted update. 4 marks one that never downloaded.
        $attempts = @()
        foreach ($update in $found) {
            $attempt = [pscustomobject]@{ Title = [string]$update.Title; KBs = @(Get-UpdateKbLabels -Update $update); ImmediateResult = 4 }
            $script:Stats.UpdateAttempts.Add($attempt) | Out-Null
            if ($update.IsDownloaded) { $attempts += $attempt }
        }
        $script:Stats.UpdatesDownloaded = $ready.Count
        Write-RepairLog -Message ("Windows Update downloaded {0}." -f $ready.Count)

        $installed = 0
        $hints = @()
        $failed = $found.Count - $ready.Count
        if ($ready.Count -gt 0) {
            $results = @(Invoke-UpdateJob -Worker $session.CreateUpdateInstaller() -UpdateList $ready -Kind 'Install')
            for ($i = 0; $i -lt $ready.Count; $i++) {
                $one = $results[$i]
                $attempts[$i].ImmediateResult = [int]$one.ResultCode
                # 2 is succeeded and 3 is succeeded with errors.
                if ($one.ResultCode -eq 2 -or $one.ResultCode -eq 3) {
                    $installed++
                }
                else {
                    $failed++
                    $hint = Get-ServicingErrorHint -Code ([int]$one.HResult)
                    Write-RepairLog -Message ("Update failed: {0} (result {1}, error {2}) {3}" -f $ready[$i].Title, $one.ResultCode, (Format-ErrorCode -Code ([int]$one.HResult)), $hint) -Level 'WARN'
                    if ($hint) { $hints += $hint }
                }
            }
        }
        $script:Stats.UpdatesInstalled = $installed
        $script:Stats.UpdatesFailed = $failed
        Write-Screen ("    Updates installed: {0} of {1}" -f $installed, $found.Count)

        $detail = 'Found {0}, downloaded {1}, installed {2}, failed {3}.{4}' -f $script:Stats.UpdatesFound, $ready.Count, $installed, $failed, $skipNote
        foreach ($hint in @($hints | Select-Object -Unique)) { $detail += ' ' + $hint }
        if (-not $script:Settings.SkipReboot -and -not $script:Settings.SkipFailedUpdateCheck) {
            $detail += ' Failed KBs are checked again after the restart.'
        }
        if ($failed -gt 0) { Add-StepResult -Name 'Windows Update' -Status 'WARN' -Detail $detail }
        else { Add-StepResult -Name 'Windows Update' -Status 'OK' -Detail $detail }
    }
    catch {
        Complete-ProgressBar
        Write-RepairError -Context 'Windows Update' -ErrorRecord $_
        Add-StepResult -Name 'Windows Update' -Status 'FAIL' -Detail $_.Exception.Message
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

# True when this run attempted updates and the failed-update check is wanted.
function Test-FailedUpdateCheck {
    return ($script:Stats.UpdateAttempts.Count -gt 0 -and -not $script:Settings.SkipFailedUpdateCheck -and $script:ReportWritten -and -not $WhatIfPreference)
}

# Build the code that finds failed updates and lists each KB on its own line.
# The same code runs now when the restart is skipped, or inside the logon script.
function New-FailedUpdateCheck {
    $updates = @()
    foreach ($attempt in $script:Stats.UpdateAttempts) {
        $updates += @{ Title = [string]$attempt.Title; KBs = @($attempt.KBs); ImmediateResult = [int]$attempt.ImmediateResult }
    }
    $manifest = @{
        RunStartedUtc  = $script:RunStarted.ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
        FailedListPath = [string](Join-Path (Split-Path -Path $script:DesktopHtml -Parent) 'failed-updates.txt')
        Reports        = @([string]$script:DesktopHtml, [string]$script:ReportHtmlCopy)
        Updates        = $updates
    }
    $json = ConvertTo-Json -InputObject $manifest -Depth 5 -Compress
    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json))

    $body = @'
$manifest = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($manifestData)) | ConvertFrom-Json

function Write-CheckLog([string]$Message, [string]$Level = 'INFO') {
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    try { Add-Content -LiteralPath $checkLog -Value $line -ErrorAction Stop } catch { }
}

# Windows Update history dates are in UTC.
$since = [datetime]::ParseExact([string]$manifest.RunStartedUtc, 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture).AddMinutes(-5)
$history = [System.Collections.Generic.List[object]]::new()
$historyOk = $false
$searcher = $null
try {
    $session = New-Object -ComObject Microsoft.Update.Session
    $searcher = $session.CreateUpdateSearcher()
    $count = [int]$searcher.GetTotalHistoryCount()
    if ($count -gt 0) {
        $rawHistory = $searcher.QueryHistory(0, [Math]::Min($count, 300))
        for ($h = 0; $h -lt $rawHistory.Count; $h++) {
            $entry = $rawHistory.Item($h)
            if ($null -ne $entry -and [datetime]$entry.Date -ge $since) { $history.Add($entry) | Out-Null }
        }
    }
    $historyOk = $true
}
catch {
    Write-CheckLog ("Windows Update history could not be read: {0}" -f $_.Exception.Message) 'WARN'
}

$installedTitles = $null
$failedLabels = [System.Collections.Generic.List[string]]::new()
foreach ($attempt in @($manifest.Updates)) {
    $title = [string]$attempt.Title
    $labels = @($attempt.KBs | Where-Object { $_ })
    if ($labels.Count -eq 0) { $labels = @($title) }

    # History is newest first, so the first match is the latest result.
    $latest = $null
    foreach ($entry in $history) {
        $entryTitle = [string]$entry.Title
        $matched = ($entryTitle -eq $title)
        if (-not $matched) {
            foreach ($kb in $labels) {
                if ($entryTitle.Contains([string]$kb)) { $matched = $true; break }
            }
        }
        if ($matched) { $latest = $entry; break }
    }

    $immediate = [int]$attempt.ImmediateResult
    $isFailed = ($immediate -ne 2 -and $immediate -ne 3)
    if ($historyOk -and $null -ne $latest) {
        # 4 is failed and 5 is aborted. 1 means the install is still in progress.
        $code = [int]$latest.ResultCode
        $isFailed = ($code -eq 4 -or $code -eq 5)
    }
    elseif ($historyOk -and $isFailed) {
        if ($null -eq $installedTitles) {
            $installedTitles = @()
            try {
                $searcher.Online = $false
                $installed = $searcher.Search('IsInstalled=1 and IsHidden=0')
                for ($u = 0; $u -lt $installed.Updates.Count; $u++) { $installedTitles += [string]$installed.Updates.Item($u).Title }
            }
            catch { Write-CheckLog ("Installed updates could not be read: {0}" -f $_.Exception.Message) 'WARN' }
        }
        if ($installedTitles -contains $title) { $isFailed = $false }
    }

    if ($isFailed) {
        foreach ($label in $labels) {
            if (-not $failedLabels.Contains([string]$label)) { $failedLabels.Add([string]$label) | Out-Null }
        }
        Write-CheckLog ("Failed update: {0}" -f ($labels -join ', ')) 'WARN'
    }
}

if ($failedLabels.Count -eq 0) {
    $listText = @('No Windows updates failed.')
    $block = '<p>No Windows updates failed.</p>'
}
else {
    $listText = $failedLabels.ToArray()
    $items = foreach ($label in $failedLabels) { '<li>{0}</li>' -f [Net.WebUtility]::HtmlEncode($label) }
    $block = "<ul class=`"fail-list`">`r`n" + (@($items) -join "`r`n") + "`r`n</ul>"
}

try { Set-Content -LiteralPath ([string]$manifest.FailedListPath) -Value $listText -Encoding UTF8 -ErrorAction Stop }
catch { Write-CheckLog ("Could not write the failed update list: {0}" -f $_.Exception.Message) 'WARN' }

$replacement = ("<!-- FAILED_UPDATES_BEGIN -->`r`n{0}`r`n<!-- FAILED_UPDATES_END -->" -f $block).Replace('$', '$$')
foreach ($report in @($manifest.Reports)) {
    if (-not $report -or -not (Test-Path -LiteralPath $report)) { continue }
    try {
        $html = Get-Content -LiteralPath $report -Raw -Encoding UTF8 -ErrorAction Stop
        $html = [regex]::Replace($html, '(?s)<!-- FAILED_UPDATES_BEGIN -->.*?<!-- FAILED_UPDATES_END -->', $replacement)
        $html = [regex]::Replace($html, '(?s)<!-- FAILED_COUNT_BEGIN -->.*?<!-- FAILED_COUNT_END -->', ('<!-- FAILED_COUNT_BEGIN -->{0}<!-- FAILED_COUNT_END -->' -f $failedLabels.Count))
        Set-Content -LiteralPath $report -Value $html -Encoding UTF8 -ErrorAction Stop
    }
    catch { Write-CheckLog ("Could not update {0}: {1}" -f $report, $_.Exception.Message) 'WARN' }
}
Write-CheckLog ("Failed Windows updates: {0}" -f $failedLabels.Count)
'@
    $log = "'" + ([string]$script:LogFile).Replace("'", "''") + "'"
    return ("& {{`r`n`$manifestData = '{0}'`r`n`$checkLog = {1}`r`n" -f $encoded, $log) + $body + "`r`n}"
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
    $totalCleaned = Get-TotalCleanedBytes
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
    if ($script:Stats.ProfilesCleaned.Count -gt 0) { $profileList = (($script:Stats.ProfilesCleaned | Sort-Object) -join ', ') }
    $browserList = 'None'
    if ($script:Stats.BrowsersFound.Count -gt 0) { $browserList = ($script:Stats.BrowsersFound -join '; ') }

    $failedUpdateNote = 'No updates were installed in this run.'
    if (-not $script:Plan.Updates) {
        $failedUpdateNote = 'Windows Update was not part of this run.'
    }
    elseif ($script:Stats.UpdateAttempts.Count -gt 0) {
        if ($script:Settings.SkipFailedUpdateCheck) { $failedUpdateNote = 'The failed update check was skipped.' }
        elseif ($script:Settings.SkipReboot) { $failedUpdateNote = 'Failed updates are checked when this report is written, because the restart was skipped.' }
        else { $failedUpdateNote = 'Failed updates are checked after the restart. Each failed KB is listed on its own line.' }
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
      <p class="sub">$(ConvertTo-HtmlText $script:Copyright) &middot; Version $(ConvertTo-HtmlText $script:Version) &middot; Mode $(ConvertTo-HtmlText $script:SelectedMode)</p>
    </div>
  </header>
  <main class="wrap">
    <div class="grid">
      <div class="card"><div class="label">Disk Cleanup</div><div class="value">$(ConvertTo-HtmlText (Format-ByteSize $script:Stats.DiskCleanupBytes))</div></div>
      <div class="card"><div class="label">Direct deletes</div><div class="value">$(ConvertTo-HtmlText (Format-ByteSize $script:Stats.DirectDeleteBytes))</div></div>
      <div class="card"><div class="label">Old restore points</div><div class="value">$(ConvertTo-HtmlText (Format-ByteSize $script:Stats.RestorePointBytes))</div></div>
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
        <dt>Elapsed</dt><dd>$(ConvertTo-HtmlText $elapsed.ToString('hh\:mm\:ss'))</dd>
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

        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $script:ReportHtmlCopy = Join-Path $script:ReportDirectory ("PetesRepair-{0}.html" -f $stamp)
        $script:DesktopHtml = Join-Path $desktop $script:Settings.ResultsFileName
        $script:DesktopLog = Join-Path $desktop 'PetesRepair-log.txt'
        $script:ReportLogCopy = Join-Path $script:ReportDirectory ("PetesRepair-{0}-log.txt" -f $stamp)

        Write-RepairLog -Message ("HTML report: {0}" -f $script:DesktopHtml)
        Write-RepairLog -Message ("Desktop log: {0}" -f $script:DesktopLog)
        Write-RepairLog -Message ("Report copy: {0}" -f $script:ReportHtmlCopy)
        Save-ResultsFiles
        $script:ReportWritten = $true
        return $true
    }
    catch {
        Write-RepairError -Context 'Results report' -ErrorRecord $_
        return $false
    }
}

# Save the report and log copies. Called again after the last steps are recorded.
function Save-ResultsFiles {
    $html = New-ResultsHtml
    Set-Content -LiteralPath $script:ReportHtmlCopy -Value $html -Encoding UTF8 -ErrorAction Stop
    Set-Content -LiteralPath $script:DesktopHtml -Value $html -Encoding UTF8 -ErrorAction Stop

    $combined = New-Object System.Collections.Generic.List[string]
    $combined.Add(("Pete's Repair {0}" -f $script:Version)) | Out-Null
    $combined.Add($script:Copyright) | Out-Null
    $combined.Add(("Log: {0}" -f $script:LogFile)) | Out-Null
    $combined.Add('') | Out-Null
    if (Test-Path -LiteralPath $script:LogFile) {
        Get-Content -LiteralPath $script:LogFile | ForEach-Object { $combined.Add($_) | Out-Null }
    }
    Set-Content -LiteralPath $script:ReportLogCopy -Value $combined -Encoding UTF8
    Set-Content -LiteralPath $script:DesktopLog -Value $combined -Encoding UTF8
}

# ---------------------------------------------------------------- logon script

# Build the one-time script that trims solid-state drives, opens the report, and deletes itself.
function New-LogonScript {
    param([string]$ReportPath, [string]$UserId, [bool]$RunTrim, [bool]$AsSystem, [string]$UpdateCheck = '')

    $quote = { param($v) "'" + ([string]$v).Replace("'", "''") + "'" }
    $header = @(
        ('$reportPath = {0}' -f (& $quote $ReportPath))
        ('$userId = {0}' -f (& $quote $UserId))
        ('$taskName = {0}' -f (& $quote $script:ReportTaskName))
        ('$logFile = {0}' -f (& $quote $script:LogFile))
        ('$runTrim = ${0}' -f $RunTrim)
        ('$asSystem = ${0}' -f $AsSystem)
    ) -join "`r`n"

    $body = @'

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'

function Write-LogonLog([string]$Message, [string]$Level = 'INFO') {
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    try { Add-Content -LiteralPath $logFile -Value $line -ErrorAction Stop } catch { }
}

try {
    if ($runTrim) {
        try {
            # CIM is used directly so TRIM still works when the Storage module fails to load.
            $storage = 'root\Microsoft\Windows\Storage'
            $ssds = @(Get-CimInstance -Namespace $storage -ClassName MSFT_PhysicalDisk -ErrorAction Stop | Where-Object { [int]$_.MediaType -eq 4 })
            if ($ssds.Count -eq 0) { Write-LogonLog 'No solid-state drive was detected. TRIM was skipped.' }
            foreach ($ssd in $ssds) {
                $partitions = @(Get-CimInstance -Namespace $storage -ClassName MSFT_Partition -Filter ('DiskNumber = {0}' -f [int]$ssd.DeviceId) -ErrorAction SilentlyContinue)
                foreach ($partition in $partitions) {
                    $volume = Get-CimAssociatedInstance -InputObject $partition -ResultClassName MSFT_Volume -ErrorAction SilentlyContinue | Select-Object -First 1
                    if ($null -eq $volume) { continue }
                    $name = [string]$volume.Path
                    if ([string]$volume.DriveLetter -match '[A-Za-z]') { $name = '{0}:' -f $volume.DriveLetter }
                    if (@('NTFS', 'ReFS') -notcontains [string]$volume.FileSystem) {
                        Write-LogonLog ("TRIM skipped on {0} ({1})." -f $name, $volume.FileSystem)
                        continue
                    }
                    try {
                        $outcome = Invoke-CimMethod -InputObject $volume -MethodName Optimize -Arguments @{ ReTrim = $true } -ErrorAction Stop
                        if ([int]$outcome.ReturnValue -ne 0) { throw ('Windows returned code {0}.' -f $outcome.ReturnValue) }
                        Write-LogonLog ("TRIM finished on {0} ({1})." -f $name, $ssd.FriendlyName)
                    }
                    catch {
                        $problem = $_.Exception.Message
                        try {
                            $defrag = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\defrag.exe') -ArgumentList @($name, '/L') -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop
                            if ($defrag.ExitCode -ne 0) { throw ('defrag returned code {0}.' -f $defrag.ExitCode) }
                            Write-LogonLog ("TRIM finished on {0} ({1})." -f $name, $ssd.FriendlyName)
                        }
                        catch { Write-LogonLog ("TRIM failed on {0}: {1} {2}" -f $name, $problem, $_.Exception.Message) 'WARN' }
                    }
                }
            }
        }
        catch { Write-LogonLog ("TRIM could not run: {0}" -f $_.Exception.Message) 'WARN' }
    }

    try {
#UPDATECHECK#
    }
    catch { Write-LogonLog ("Failed update check: {0}" -f $_.Exception.Message) 'WARN' }

    if ($reportPath -and (Test-Path -LiteralPath $reportPath)) {
        # Give the desktop a moment to finish loading.
        Start-Sleep -Seconds 10
        $explorer = Join-Path $env:SystemRoot 'explorer.exe'
        $argument = '"{0}"' -f $reportPath
        if ($asSystem) {
            # SYSTEM has no desktop, so hand the report to the signed-in user.
            $openTask = $taskName + ' (viewer)'
            $action = New-ScheduledTaskAction -Execute $explorer -Argument $argument
            $principal = New-ScheduledTaskPrincipal -UserId $userId -LogonType Interactive
            $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
            Register-ScheduledTask -TaskName $openTask -Action $action -Principal $principal -Settings $settings -Force | Out-Null
            Start-ScheduledTask -TaskName $openTask
            Start-Sleep -Seconds 5
            Unregister-ScheduledTask -TaskName $openTask -Confirm:$false -ErrorAction SilentlyContinue
        }
        else {
            Start-Process -FilePath $explorer -ArgumentList $argument
        }
        Write-LogonLog ("Opened {0}." -f $reportPath)
    }
}
catch { Write-LogonLog ("Logon script: {0}" -f $_.Exception.Message) 'WARN' }
finally {
    Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
}
'@
    return $header + "`r`n" + $body.Replace('#UPDATECHECK#', $UpdateCheck)
}

# Schedule the one-time logon script.
function Register-ReportOpenTask {
    $reportPath = ''
    if (-not $script:Settings.SkipOpenReportOnLogon -and $script:ReportWritten) { $reportPath = [string]$script:DesktopHtml }
    $runTrim = -not $script:Settings.SkipTrim
    $updateCheck = ''
    if ((Test-FailedUpdateCheck) -and -not $script:Settings.SkipReboot) { $updateCheck = New-FailedUpdateCheck }
    if (-not $reportPath -and -not $runTrim -and -not $updateCheck) {
        Add-StepResult -Name 'Next logon task' -Status 'SKIP' -Detail 'Skipped by setting.'
        return
    }
    if (-not $script:RepairCmdlet.ShouldProcess($script:ReportTaskName, 'Run TRIM and open results.html at the next logon')) {
        Add-StepResult -Name 'Next logon task' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    try {
        Unregister-ScheduledTask -TaskName $script:ReportTaskName -Confirm:$false -ErrorAction SilentlyContinue
        $adminId = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        $userId = $adminId
        try {
            $computer = Get-CimInstance -ClassName Win32_ComputerSystem
            if (-not [string]::IsNullOrWhiteSpace([string]$computer.UserName)) { $userId = [string]$computer.UserName }
        }
        catch {
            Write-RepairLog -Message 'Could not read the logged-on user for the logon task.' -Level 'WARN'
        }

        # TRIM needs administrator rights. When another account approved elevation, run as SYSTEM.
        $asSystem = ($userId -ne $adminId)
        $content = New-LogonScript -ReportPath $reportPath -UserId $userId -RunTrim $runTrim -AsSystem $asSystem -UpdateCheck $updateCheck
        Write-TaskScript -Path $script:LogonHelperPath -Content $content

        $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $argument = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $script:LogonHelperPath
        $conhost = Join-Path $env:SystemRoot 'System32\conhost.exe'
        if (-not $asSystem -and [Environment]::OSVersion.Version.Build -ge 19041 -and (Test-Path -LiteralPath $conhost)) {
            # A headless console keeps any window from flashing at logon.
            $action = New-ScheduledTaskAction -Execute $conhost -Argument ('--headless "{0}" {1}' -f $powershell, $argument)
        }
        else {
            $action = New-ScheduledTaskAction -Execute $powershell -Argument $argument
        }

        $trigger = New-ScheduledTaskTrigger -AtLogOn -User $userId
        if ($asSystem) { $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest }
        else { $principal = New-ScheduledTaskPrincipal -UserId $userId -LogonType Interactive -RunLevel Highest }
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Hours 1)
        Register-ScheduledTask -TaskName $script:ReportTaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null

        $work = @()
        if ($runTrim) { $work += 'TRIM will run on solid-state drives' }
        if ($updateCheck) { $work += 'failed Windows updates will be checked' }
        if ($reportPath) { $work += 'the report will open' }
        Add-StepResult -Name 'Next logon task' -Status 'OK' -Detail ("When {0} logs on next, {1}." -f $userId, ($work -join ' and '))
    }
    catch {
        Write-RepairError -Context 'Next logon task' -ErrorRecord $_
        Add-StepResult -Name 'Next logon task' -Status 'WARN' -Detail $_.Exception.Message
    }
}

# ---------------------------------------------------------------- extra repairs

# Analyze and clean the component store. ResetBase runs only when requested.
function Invoke-ComponentStoreCleanup {
    if (-not $script:RepairCmdlet.ShouldProcess('Component store', 'Analyze and clean up superseded components')) {
        Add-StepResult -Name 'Component store cleanup' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    # Removing backup components from a store DISM could not repair can make recovery harder.
    if ($script:DismRepairFailed) {
        Add-StepResult -Name 'Component store cleanup' -Status 'SKIP' -Detail 'Skipped because DISM could not repair the component store.'
        return
    }

    $dism = Join-Path $env:SystemRoot 'System32\dism.exe'
    $analysis = Invoke-NativeCommand -FilePath $dism -ArgumentList @('/Online', '/Cleanup-Image', '/AnalyzeComponentStore', '/English') -Name 'DISM AnalyzeComponentStore' -SuccessCodes @(0, 3010) -ShowProgress -ProgressLabel 'Checking old components'
    if ($analysis -eq 0 -and -not $script:Settings.ResetBase -and
        $script:LastCommandText -match 'Reclaimable Packages\s*:\s*0\b' -and $script:LastCommandText -match 'Cleanup Recommended\s*:\s*No') {
        Add-StepResult -Name 'DISM StartComponentCleanup' -Status 'OK' -Detail 'Nothing to clean. Windows found no reclaimable components.'
        return
    }

    $freeBefore = Get-SystemDriveFreeBytes
    $arguments = @('/Online', '/Cleanup-Image', '/StartComponentCleanup')
    $name = 'DISM StartComponentCleanup'
    if ($script:Settings.ResetBase) { $arguments += '/ResetBase'; $name = 'DISM ResetBase' }
    Invoke-NativeCommand -FilePath $dism -ArgumentList $arguments -Name $name -SuccessCodes @(0, 3010) -ShowProgress -ProgressLabel 'Removing old components' | Out-Null
    $freeAfter = Get-SystemDriveFreeBytes
    if ($null -ne $freeBefore -and $null -ne $freeAfter -and $freeAfter -gt $freeBefore) {
        Add-CleanedBytes -Bytes ($freeAfter - $freeBefore)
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
    Invoke-NativeCommand -FilePath $netsh -ArgumentList @('winsock', 'reset') -Name 'Winsock reset' | Out-Null
    $script:StepStarted = Get-Date
    $reset = Invoke-HiddenCommand -FilePath $netsh -ArgumentList @('int', 'ip', 'reset')
    $okCount = @($reset.Lines | Where-Object { $_ -match 'OK!\s*$' }).Count
    $failCount = @($reset.Lines | Where-Object { $_ -match 'failed\.\s*$' }).Count
    if ($reset.Code -eq 0) {
        Add-StepResult -Name 'TCP/IP reset' -Status 'OK' -Detail 'TCP/IP was reset.'
    }
    elseif ($reset.Code -eq 1 -and $okCount -gt 0 -and $failCount -le 1) {
        # Windows commonly refuses one unnamed item here even when the reset worked.
        Add-StepResult -Name 'TCP/IP reset' -Status 'OK' -Detail ("TCP/IP was reset ({0} items). Windows refused one item, which is normal." -f $okCount)
    }
    else {
        Add-StepResult -Name 'TCP/IP reset' -Status 'FAIL' -Detail ("Error {0}. {1}" -f (Format-ErrorCode -Code $reset.Code), $reset.Text)
    }
    Invoke-NativeCommand -FilePath $ipconfig -ArgumentList @('/flushdns') -Name 'DNS flush' | Out-Null
}

# Verify the WMI repository and salvage it only when verification fails.
function Invoke-WmiRepair {
    if (-not $script:RepairCmdlet.ShouldProcess('WMI repository', 'Verify the repository and salvage it if verification fails')) {
        Add-StepResult -Name 'WMI' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $winmgmt = Join-Path $env:SystemRoot 'System32\wbem\winmgmt.exe'
    $verify = Invoke-HiddenCommand -FilePath $winmgmt -ArgumentList @('/verifyrepository')

    if ($verify.Text -match '\binconsistent\b') {
        Write-RepairLog -Message 'WMI repository is inconsistent. Starting salvage.' -Level 'WARN'
        $salvage = Invoke-HiddenCommand -FilePath $winmgmt -ArgumentList @('/salvagerepository')
        if ($salvage.Code -eq 0) { Add-StepResult -Name 'WMI' -Status 'WARN' -Detail 'Repository was inconsistent and salvage was requested.' }
        else { Add-StepResult -Name 'WMI' -Status 'FAIL' -Detail $salvage.Text }
    }
    elseif ($verify.Text -match '\bconsistent\b' -or $verify.Code -eq 0) {
        Add-StepResult -Name 'WMI' -Status 'OK' -Detail 'WMI repository is consistent.'
    }
    else {
        Add-StepResult -Name 'WMI' -Status 'WARN' -Detail $verify.Text
    }
}

# ---------------------------------------------------------------- Store apps

# List running processes that belong to an app package.
function Get-PackagedProcesses {
    $found = New-Object System.Collections.Generic.List[object]
    $processes = @(Get-CimInstance -ClassName Win32_Process -ErrorAction SilentlyContinue)

    # Remember the programs that launched this script, such as an editor's terminal.
    $parents = @{}
    foreach ($process in $processes) { $parents[[int]$process.ProcessId] = [int]$process.ParentProcessId }
    $ancestors = @{}
    $id = [int]$PID
    while ($parents.ContainsKey($id) -and -not $ancestors.ContainsKey($id)) {
        $ancestors[$id] = $true
        $id = $parents[$id]
    }

    foreach ($process in $processes) {
        $package = ''
        if ($script:NativeReady) { try { $package = [PetesRepair.Packages]::FullName([int]$process.ProcessId) } catch { } }
        $path = [string]$process.ExecutablePath
        if (-not $package -and $path -match '\\WindowsApps\\([^\\]+)\\') { $package = $Matches[1] }
        if ($package) {
            $found.Add([pscustomobject]@{ Id = [int]$process.ProcessId; Image = [IO.Path]::GetFileNameWithoutExtension([string]$process.Name); Package = ($package -split '_')[0]; Host = $ancestors.ContainsKey([int]$process.ProcessId) }) | Out-Null
        }
    }
    return $found
}

# Close processes that belong to the named app packages.
function Close-StoreApps {
    param([string[]]$PackageNames)

    # Leave the Windows shell and the console running this script alone.
    $protected = @('explorer', 'powershell', 'pwsh', 'conhost', 'OpenConsole', 'WindowsTerminal', 'dwm', 'csrss', 'winlogon', 'sihost', 'svchost')
    $closed = 0
    foreach ($process in @(Get-PackagedProcesses)) {
        if ($PackageNames -notcontains $process.Package -or $process.Package -like 'Microsoft.WindowsTerminal*') { continue }
        if ($protected -contains $process.Image -or $process.Host) { continue }
        try {
            Stop-Process -Id $process.Id -Force -ErrorAction Stop
            $closed++
            Write-RepairLog -Message ("Closed {0} for {1}." -f $process.Image, $process.Package)
        }
        catch { }
    }
    if ($closed -gt 0) { Start-Sleep -Seconds 2 }
    return $closed
}

# Re-register installed Microsoft Store apps. Only Custom mode uses this.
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
    $current = 0
    $skipped = 0
    $failed = 0
    $all = @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Where-Object {
        $_.InstallLocation -and [IO.File]::Exists((Join-Path $_.InstallLocation 'AppXManifest.xml'))
    })

    # Keep the newest version of each package and architecture. Older copies count as up to date.
    $packages = @()
    foreach ($group in @($all | Group-Object Name, Architecture)) {
        $sorted = @($group.Group | Sort-Object { [version]$_.Version } -Descending)
        $packages += $sorted[0]
        $current += $sorted.Count - 1
    }

    $packaged = @(Get-PackagedProcesses)
    $running = @($packaged | ForEach-Object { $_.Package } | Select-Object -Unique)
    $hosts = @($packaged | Where-Object { $_.Host } | ForEach-Object { $_.Package })
    $done = 0
    foreach ($package in $packages) {
        $done++
        Show-ProgressBar -Percent (100.0 * $done / $packages.Count) -Label 'Redeploying apps'
        $name = [string]$package.Name
        $manifest = Join-Path $package.InstallLocation 'AppXManifest.xml'

        if ($running -contains $name) { Close-StoreApps -PackageNames @($name) | Out-Null }

        try {
            Add-AppxPackage -DisableDevelopmentMode -Register $manifest -WarningAction SilentlyContinue -ErrorAction Stop
            $ok++
            continue
        }
        catch { $message = [string]$_.Exception.Message }

        if ($message -match '0x80073D02') {
            # Close every app Windows named, then try once more.
            $blockers = @([regex]::Matches($message, '([A-Za-z0-9.\-]+)_\d+(\.\d+){3}_[A-Za-z0-9]+_') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
            if (@((@($name) + $blockers) | Where-Object { $_ -like 'Microsoft.WindowsTerminal*' -or $hosts -contains $_ }).Count -gt 0) {
                $skipped++
                Write-RepairLog -Message ("Skipped {0} because the terminal or app running this script is using it." -f $name)
                continue
            }
            Close-StoreApps -PackageNames (@($name) + $blockers) | Out-Null
            try {
                Add-AppxPackage -DisableDevelopmentMode -Register $manifest -ForceTargetApplicationShutdown -WarningAction SilentlyContinue -ErrorAction Stop
                $ok++
                continue
            }
            catch { $message = [string]$_.Exception.Message }
        }

        # A higher version is already installed. This is expected and is not logged.
        if ($message -match '0x80073D06') {
            $current++
            continue
        }
        if ($message -match '0x80073CFD' -and $message -match 'end of life') {
            $skipped++
            Write-RepairLog -Message ("Skipped {0} because Microsoft retired it." -f $name)
            continue
        }
        $failed++
        Write-RepairLog -Message ("Store package failed: {0} ({1})" -f $name, $message) -Level 'WARN'
    }
    Complete-ProgressBar

    $detail = 'Re-registered {0} packages. {1} already up to date.' -f $ok, $current
    if ($skipped -gt 0) { $detail += ' {0} skipped because they are retired or in use by the terminal or app running this script.' -f $skipped }
    if ($packages.Count -eq 0) {
        Add-StepResult -Name 'Store repair' -Status 'WARN' -Detail 'No Store packages were re-registered.'
    }
    elseif ($failed -gt 0) {
        Add-StepResult -Name 'Store repair' -Status 'WARN' -Detail ("{0} {1} packages could not be re-registered." -f $detail, $failed)
    }
    else {
        Add-StepResult -Name 'Store repair' -Status 'OK' -Detail $detail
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
    # Answer "N" if gpupdate asks to log off or restart.
    Invoke-NativeCommand -FilePath $gpupdate -ArgumentList @('/force', '/wait:600') -Name 'Group Policy refresh' -InputText "N`r`nN`r`n" | Out-Null
}

# ---------------------------------------------------------------- ending

# Schedule the disk check on the system drive for the coming restart.
function Start-SystemDiskCheck {
    if (-not $script:RepairCmdlet.ShouldProcess($script:SystemDrive, 'Schedule the disk check')) {
        Add-StepResult -Name 'CHKDSK' -Status 'SKIP' -Detail 'Skipped by WhatIf.'
        return
    }

    $flags = @('/f')
    $stages = 'three-stage'
    if ($script:Plan.FiveStageCheck) { $flags = @('/f', '/r'); $stages = 'five-stage' }
    $flagText = $flags -join ' '

    $chkdsk = Join-Path $env:SystemRoot 'System32\chkdsk.exe'
    $result = Invoke-HiddenCommand -FilePath $chkdsk -ArgumentList (@($script:SystemDrive) + $flags) -InputText "Y`r`nY`r`n"

    # The prompt itself mentions the next restart, so look only for the confirmation.
    $scheduled = $result.Text -match 'will be checked the next time'
    if (-not $scheduled) {
        $boot = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name 'BootExecute' -ErrorAction SilentlyContinue
        if ($null -ne $boot -and ((@($boot.BootExecute) -join ' ') -match ('autocheck autochk .*/[pr] .*\\\?\?\\' + [regex]::Escape($script:SystemDrive)))) { $scheduled = $true }
    }
    if ($scheduled) {
        Add-StepResult -Name 'CHKDSK' -Status 'OK' -Detail ("The {0} check (chkdsk {1}) is scheduled for the restart." -f $stages, $flagText)
    }
    elseif ($result.Code -eq 0) {
        Add-StepResult -Name 'CHKDSK' -Status 'OK' -Detail 'chkdsk finished.'
    }
    else {
        Add-StepResult -Name 'CHKDSK' -Status 'WARN' -Detail 'chkdsk did not clearly report that the scan was scheduled.'
    }
}

# Log the step results and free-space change.
function Write-RunSummary {
    Write-RepairLog -Message 'Repair summary' -Level 'STEP'
    foreach ($step in $script:StepResults) {
        Write-RepairLog -Message ('{0}: {1} - {2}' -f $step.Status, $step.Name, $step.Detail)
    }

    $freeAfter = Get-SystemDriveFreeBytes
    $script:FreeBytesAfter = $freeAfter
    Write-RepairLog -Message ('Disk Cleanup recovered: {0}' -f (Format-ByteSize $script:Stats.DiskCleanupBytes))
    Write-RepairLog -Message ('Direct deletes recovered: {0}' -f (Format-ByteSize $script:Stats.DirectDeleteBytes))
    Write-RepairLog -Message ('Old restore points recovered: {0}' -f (Format-ByteSize $script:Stats.RestorePointBytes))
    Write-RepairLog -Message ('Total cleaned: {0}' -f (Format-ByteSize (Get-TotalCleanedBytes)))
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
        Write-RepairLog -Message 'SkipReboot is set. The computer was not restarted.'
        return
    }
    if ($WhatIfPreference) {
        Write-RepairLog -Message 'WhatIf: the computer would restart.'
        return
    }

    $delay = [int]$script:Settings.RebootDelaySeconds
    Write-RepairLog -Message ("Restarting in {0} seconds." -f $delay) -Level 'STEP'
    Write-Screen ("Restarting in {0} seconds..." -f $delay)
    $shutdown = Join-Path $env:SystemRoot 'System32\shutdown.exe'
    $comment = "Pete's Repair finished. Restarting in {0} seconds." -f $delay
    Invoke-HiddenCommand -FilePath $shutdown -ArgumentList @('/r', '/t', [string]$delay, '/c', $comment) | Out-Null
}

# Run every planned job. All cleanup finishes before Windows updates start,
# and the network reset waits until after them so downloads keep their connection.
function Invoke-RepairPlan {
    $script:Plan.Preflight = $true
    $script:Plan.RestorePoint = -not $script:Settings.SkipRestorePoint

    Invoke-RepairStage -Job 'Preflight' -Title 'system checks' -Action { Invoke-Preflight }
    Invoke-RepairStage -Job 'RestorePoint' -Title 'restore point creation' -Action { New-RepairRestorePoint }
    Invoke-RepairStage -Job 'RestorePointCleanup' -Title 'old restore point cleanup' -ShowSpace -Action { Clear-OldRestorePoints }
    Invoke-RepairStage -Job 'UpdateScanTask' -Title 'update scan setup' -Action { Register-UpdateScanTask }
    Invoke-RepairStage -Job 'Spooler' -Title 'print queue cleanup' -ShowSpace -Action { Clear-PrintSpooler }
    Invoke-RepairStage -Job 'UpdateReset' -Title 'Windows Update cache reset' -Action { Reset-WindowsUpdateCache }
    Invoke-RepairStage -Job 'OldUpdateFolders' -Title 'old update file cleanup' -ShowSpace -Action { Remove-OldUpdateFolders }
    Invoke-RepairStage -Job 'DiskCleanup' -Title 'disk cleanup' -ShowSpace -Action { Invoke-DiskCleanup }
    Invoke-RepairStage -Job 'ProfileCleanup' -Title 'profile cache cleanup' -ShowSpace -Action { Clear-AllProfileCaches -Kind 'Cache' }
    Invoke-RepairStage -Job 'BrowserCache' -Title 'browser cache cleanup' -ShowSpace -Action { Clear-AllProfileCaches -Kind 'Browser' }
    Invoke-RepairStage -Job 'SignInData' -Title 'browser sign-in cleanup' -ShowSpace -Action { Clear-AllProfileCaches -Kind 'SignIn' }
    Invoke-RepairStage -Job 'Dism' -Title 'Windows image repair' -Action { Invoke-ComponentRepair }
    Invoke-RepairStage -Job 'Sfc' -Title 'system file check' -Action { Invoke-SystemFileCheck }
    Invoke-RepairStage -Job 'ComponentCleanup' -Title 'old Windows component cleanup' -ShowSpace -Action { Invoke-ComponentStoreCleanup }
    Invoke-RepairStage -Job 'StoreApps' -Title 'Store app redeployment' -Action { Invoke-StoreRepair }
    Invoke-RepairStage -Job 'SearchRebuild' -Title 'search index rebuild' -ShowSpace -Action { Invoke-SearchRebuild }
    Invoke-RepairStage -Job 'Wmi' -Title 'WMI check' -Action { Invoke-WmiRepair }
    Invoke-RepairStage -Job 'PolicyRefresh' -Title 'Group Policy refresh' -Action { Invoke-PolicyRefresh }
    Invoke-RepairStage -Job 'Updates' -Title 'Windows Update' -Action { Install-WindowsUpdates }
    Invoke-RepairStage -Job 'NetworkReset' -Title 'network reset' -Action { Invoke-NetworkReset }

    $checkTitle = 'three-stage disk check setup'
    if ($script:Plan.FiveStageCheck) { $checkTitle = 'five-stage disk check setup' }
    Invoke-RepairStage -Job 'DiskCheck' -Title $checkTitle -Action { Start-SystemDiskCheck }
}

# --- main ---
# Help can run without administrator rights. Every repair run elevates first.

if ($Help) {
    Show-RepairHelp
    exit 0
}

if ($env:OS -ne 'Windows_NT') {
    Write-Host 'This script runs on Windows in Windows PowerShell 5.1.'
    exit 1
}

Request-Elevation
$script:RepairCmdlet = $PSCmdlet
Import-BoundSettings
Set-RepairColors

try {
    Show-RepairBanner
    Select-RepairMode
    Set-RepairPlan
    Initialize-RepairLogging

    Write-Screen ''
    Write-Screen ("Starting {0} mode." -f ($script:SelectedMode -replace 'ExtendedFull', 'Extended Full'))
    Write-Screen ''
    Write-RepairLog -Message ("Mode: {0} {1}" -f $script:SelectedMode, ($script:SelectedCategories -join ', ')) -Level 'STEP'
    Write-RepairLog -Message ("Settings: {0}" -f (($script:Settings.GetEnumerator() | Sort-Object Name | ForEach-Object { '{0}={1}' -f $_.Key, $_.Value }) -join '; '))
    Write-RepairLog -Message ("Jobs: {0}" -f (($script:Plan.GetEnumerator() | Where-Object { $_.Value } | Sort-Object Name | ForEach-Object { $_.Key }) -join ', '))

    Initialize-NativeHelpers
    Invoke-RepairPlan
    Write-RunSummary

    Write-Screen 'Writing the report...'
    $reportOk = Write-ResultsReport
    if (-not $reportOk -and -not $WhatIfPreference) {
        Write-RepairLog -Message 'The HTML report could not be written. The script will stay on disk.' -Level 'ERROR'
        Write-Screen ("The report could not be written. The log is at {0}" -f $script:LogFile)
    }
    Register-ReportOpenTask
    if ($reportOk) {
        try { Save-ResultsFiles } catch { Write-RepairError -Context 'Results report' -ErrorRecord $_ }
    }

    # Check now when there is no restart to wait for, or when the logon task could not be created.
    if ((Test-FailedUpdateCheck) -and ($script:Settings.SkipReboot -or $script:StepResults[$script:StepResults.Count - 1].Status -ne 'OK')) {
        Write-Screen 'Checking for failed updates...'
        try {
            & ([scriptblock]::Create((New-FailedUpdateCheck)))
            $tail = @(Get-Content -LiteralPath $script:LogFile | Where-Object { $_ -match 'Failed update:|Failed Windows updates:' })
            foreach ($copy in @($script:ReportLogCopy, $script:DesktopLog)) {
                if ($tail.Count -gt 0) { Add-Content -LiteralPath $copy -Value $tail -Encoding UTF8 }
            }
        }
        catch { Write-RepairError -Context 'Failed update check' -ErrorRecord $_ }
    }

    Write-Screen ''
    Write-Screen ("Finished. Total space saved: {0}" -f (Format-ByteSize (Get-TotalCleanedBytes)))
    if ($reportOk) {
        Write-Screen ("Report: {0}" -f $script:DesktopHtml)
        if (-not $script:Settings.SkipOpenReportOnLogon) { Write-Screen 'The report will open the next time you log on.' }
    }

    Start-RepairRestart
    Remove-RepairScript

    $failed = @($script:StepResults | Where-Object { $_.Status -eq 'FAIL' })
    if ($failed.Count -gt 0) {
        exit 1
    }
    exit 0
}
catch {
    Write-RepairError -Context 'Unhandled error' -ErrorRecord $_
    Write-Screen ("The repair stopped: {0}" -f $_.Exception.Message)
    if ($script:LogFile) {
        Write-Screen ("Log: {0}" -f $script:LogFile)
        try { Write-ResultsReport | Out-Null } catch { }
    }
    exit 1
}
finally {
    Restore-RepairColors
}
