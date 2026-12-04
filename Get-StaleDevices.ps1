<#
.SYNOPSIS
    Lists Intune-managed devices that have not synced for a given number of days.

.DESCRIPTION
    Read-only. Stale devices skew compliance numbers and licence counts, and often belong
    to people who have left. Review the list, then retire or delete in Intune.

.EXAMPLE
    ./Get-StaleDevices.ps1 -Days 45 -CsvPath ./stale-devices.csv

.NOTES
    Graph scope: DeviceManagementManagedDevices.Read.All
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 3650)][int]$Days = 30,
    [string]$CsvPath
)

$ErrorActionPreference = 'Stop'
if (-not (Get-MgContext)) { Connect-MgGraph -Scopes 'DeviceManagementManagedDevices.Read.All' -NoWelcome }

$cutoff = (Get-Date).ToUniversalTime().AddDays(-$Days)
$devices = Get-MgDeviceManagementManagedDevice -All `
    -Property 'id,deviceName,userPrincipalName,operatingSystem,model,serialNumber,lastSyncDateTime,enrolledDateTime,managedDeviceOwnerType,complianceState'

$report = $devices | Where-Object { $_.LastSyncDateTime -lt $cutoff } | ForEach-Object {
    [pscustomobject]@{
        Device       = $_.DeviceName
        User         = $_.UserPrincipalName
        OS           = $_.OperatingSystem
        Model        = $_.Model
        Serial       = $_.SerialNumber
        Ownership    = $_.ManagedDeviceOwnerType
        Compliance   = $_.ComplianceState
        LastSync     = $_.LastSyncDateTime
        DaysSinceSync = [int]((Get-Date).ToUniversalTime() - $_.LastSyncDateTime).TotalDays
        Enrolled     = $_.EnrolledDateTime
    }
} | Sort-Object DaysSinceSync -Descending

Write-Host ("{0} of {1} managed devices have not synced in {2}+ days." -f @($report).Count, @($devices).Count, $Days)
$report | Group-Object OS | Select-Object Count, @{ n = 'OS'; e = { $_.Name } } | Format-Table -AutoSize | Out-Host

if ($CsvPath) { $report | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding utf8; Write-Host "Saved to $CsvPath" }
$report
