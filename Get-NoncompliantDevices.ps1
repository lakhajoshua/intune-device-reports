<#
.SYNOPSIS
    Lists non-compliant Intune devices, optionally with the failing policy settings.

.EXAMPLE
    ./Get-NoncompliantDevices.ps1 -IncludeSettingDetail -CsvPath ./noncompliant.csv

.NOTES
    Graph scopes: DeviceManagementManagedDevices.Read.All (+ DeviceManagementConfiguration.Read.All for -IncludeSettingDetail)
#>
[CmdletBinding()]
param(
    [switch]$IncludeSettingDetail,
    [string]$CsvPath
)

$ErrorActionPreference = 'Stop'
if (-not (Get-MgContext)) {
    $scopes = @('DeviceManagementManagedDevices.Read.All')
    if ($IncludeSettingDetail) { $scopes += 'DeviceManagementConfiguration.Read.All' }
    Connect-MgGraph -Scopes $scopes -NoWelcome
}

$devices = Get-MgDeviceManagementManagedDevice -All -Filter "complianceState eq 'noncompliant'" `
    -Property 'id,deviceName,userPrincipalName,operatingSystem,osVersion,model,serialNumber,lastSyncDateTime,complianceState,managedDeviceOwnerType'

$report = foreach ($d in $devices) {
    $failing = ''
    if ($IncludeSettingDetail) {
        # Per-policy states for this device; keep only settings that are not compliant.
        $uri = "https://graph.microsoft.com/v1.0/deviceManagement/managedDevices/$($d.Id)/deviceCompliancePolicyStates"
        $states = (Invoke-MgGraphRequest -Method GET -Uri $uri).value | Where-Object { $_.state -eq 'nonCompliant' }
        $failing = ($states | ForEach-Object {
            $policy = $_.displayName
            @($_.settingStates) | Where-Object { $_.state -eq 'nonCompliant' } |
                ForEach-Object { "$policy`: $(if ($_.settingName) { $_.settingName } else { $_.setting })" }
        }) -join '; '
    }
    [pscustomobject]@{
        Device    = $d.DeviceName
        User      = $d.UserPrincipalName
        OS        = "$($d.OperatingSystem) $($d.OsVersion)"
        Model     = $d.Model
        Serial    = $d.SerialNumber
        Ownership = $d.ManagedDeviceOwnerType
        LastSync  = $d.LastSyncDateTime
        Failing   = $failing
    }
}

Write-Host ("{0} non-compliant devices." -f @($report).Count)
$report | Group-Object { ($_.OS -split ' ')[0] } | Select-Object Count, @{ n = 'Platform'; e = { $_.Name } } | Format-Table -AutoSize | Out-Host
if ($IncludeSettingDetail) {
    Write-Host 'Most common failing settings:'
    $report.Failing -split '; ' | Where-Object { $_ } | Group-Object | Sort-Object Count -Descending |
        Select-Object -First 10 Count, Name | Format-Table -AutoSize | Out-Host
}

if ($CsvPath) { $report | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding utf8; Write-Host "Saved to $CsvPath" }
$report
