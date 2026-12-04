# intune-device-reports

Read-only Intune reports built on Microsoft Graph, for the questions you get asked in security reviews.

| Script | Answers |
|---|---|
| [`Get-NoncompliantDevices.ps1`](Get-NoncompliantDevices.ps1) | Which devices are non-compliant, who uses them, and which policy settings are failing? |
| [`Get-StaleDevices.ps1`](Get-StaleDevices.ps1) | Which managed devices haven't synced in N days? These are usually lost, retired or reimaged devices that still count as "managed". |
| [`Get-BitLockerEscrowReport.ps1`](Get-BitLockerEscrowReport.ps1) | Which Windows devices are encrypted but have **no recovery key in Entra ID**, and which aren't encrypted at all? |

The BitLocker report covers the dangerous case: a device that's encrypted, but whose recovery key nobody has. When that device asks for its recovery key after a BIOS update, the data is gone.

## Usage

```powershell
./Get-NoncompliantDevices.ps1 -IncludeSettingDetail -CsvPath ./noncompliant.csv
./Get-StaleDevices.ps1 -Days 45
./Get-BitLockerEscrowReport.ps1 -CsvPath ./bitlocker.csv
```

## Graph scopes

- `DeviceManagementManagedDevices.Read.All`, used by all three
- `DeviceManagementConfiguration.Read.All`, for `-IncludeSettingDetail`
- `BitlockerKey.ReadBasic.All`, for the BitLocker report. This reads key **metadata** only, never the keys themselves. Your account also needs a role that can read BitLocker keys, such as Cloud Device Administrator.

## Licence

MIT
