<#
.SYNOPSIS
    Finds Windows devices whose BitLocker recovery key is not escrowed to Entra ID.

.DESCRIPTION
    Read-only. Joins Intune managed Windows devices (isEncrypted) to BitLocker recovery key
    metadata in Entra ID (by Entra device ID). Never reads the keys themselves.
      - Encrypted, no key in Entra ID -> HIGH RISK: no way to unlock if recovery is triggered
      - Not encrypted                 -> policy gap

.EXAMPLE
    ./Get-BitLockerEscrowReport.ps1 -CsvPath ./bitlocker.csv

.NOTES
    Graph scopes: DeviceManagementManagedDevices.Read.All, BitlockerKey.ReadBasic.All
    Your account also needs a role allowed to read BitLocker key metadata (e.g. Cloud Device Administrator).
#>
[CmdletBinding()]
param([string]$CsvPath)

$ErrorActionPreference = 'Stop'
if (-not (Get-MgContext)) {
    Connect-MgGraph -Scopes 'DeviceManagementManagedDevices.Read.All', 'BitlockerKey.ReadBasic.All' -NoWelcome
}

$devices = Get-MgDeviceManagementManagedDevice -All -Filter "operatingSystem eq 'Windows'" `
    -Property 'id,deviceName,userPrincipalName,azureADDeviceId,isEncrypted,lastSyncDateTime,model,serialNumber'

$keys = Get-MgInformationProtectionBitlockerRecoveryKey -All -Property 'id,deviceId,createdDateTime,volumeType'
$keysByDevice = @{}
foreach ($k in $keys) {
    if (-not $keysByDevice.ContainsKey($k.DeviceId)) { $keysByDevice[$k.DeviceId] = @() }
    $keysByDevice[$k.DeviceId] += $k
}

$report = foreach ($d in $devices) {
    $deviceKeys = @($keysByDevice[$d.AzureAdDeviceId] | Where-Object { $_ })
    $osKeys = @($deviceKeys | Where-Object { $_.VolumeType -eq 'operatingSystemVolume' })
    $risk = if ($d.IsEncrypted -and -not $osKeys) { 'HIGH: encrypted, no OS key escrowed' }
            elseif (-not $d.IsEncrypted)         { 'Not encrypted' }
            else                                 { '' }
    [pscustomobject]@{
        Device        = $d.DeviceName
        User          = $d.UserPrincipalName
        Model         = $d.Model
        Serial        = $d.SerialNumber
        Encrypted     = $d.IsEncrypted
        KeysEscrowed  = $deviceKeys.Count
        NewestKey     = ($deviceKeys | Sort-Object CreatedDateTime -Descending | Select-Object -First 1).CreatedDateTime
        LastSync      = $d.LastSyncDateTime
        Risk          = $risk
    }
}

$high = @($report | Where-Object { $_.Risk -like 'HIGH*' })
$plain = @($report | Where-Object { $_.Risk -eq 'Not encrypted' })
Write-Host ("{0} Windows devices: {1} encrypted without an escrowed key, {2} not encrypted." -f @($report).Count, $high.Count, $plain.Count)
if ($high) {
    Write-Warning 'Fix these first: on the device, run  BackupToAAD-BitLockerKeyProtector -MountPoint C: -KeyProtectorId <id>  (or use a remediation script).'
    $high | Format-Table Device, User, Model, LastSync -AutoSize | Out-Host
}

if ($CsvPath) { $report | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding utf8; Write-Host "Saved to $CsvPath" }
$report
