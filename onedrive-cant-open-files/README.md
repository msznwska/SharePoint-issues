# Some non-Office files from SharePoint fail to open in desktop apps, showing OneDrive error

A while ago we started receiving reports from users that when they try to open PDF files from SharePoint in an app, not in browser they would get an error message saying:

> Couldn't open this file. Something went wrong and we couldn't open this file. Try opening the file again. If this keeps happening, sync the folder to this computer by selecting Add shortcut to OneDrive, then open the file again.

Initially the issue seemed inconsistent. Different users would experience issues in different sites, and some files never caused issues. We investigated the issue further and were able to identify exact conditions for the issue to occur.

## Findings
* Affected files open correctly in browser.
* Files can be downloaded and open correctly locally.
* The very same file uploaded to two different sites might open correctly in one and fail in the other.
* Affected files are stored in document libraries which are not synced to a local folder.
* Only files in root folders are affected, all files in subfolders open correctly.
* After resetting Onedrive (unlinking and linking again) on a local machine it could happen that the site that previously was affected started working and a site that was not affected started experiencing issues.
* When the issue happened no temporary folder was created in OneDriveCloudTemp, but it was created for the working files.

## Theory

Based on the findings we suspect that the issue is caused by OneDrive not handling root folder IDs that are not unique.

## Context: different sites can share `ListId` and root folder `UniqueId`

SharePoint documents a list ID as unique within a site collection ([MS-WSSFO3, List Identifier](https://learn.microsoft.com/en-us/openspecs/sharepoint_protocols/ms-wssfo3/867b4c90-b77d-4bf2-bf1b-3a5c0d94e80c)). Sites created from the same template (for example `STS#3`, modern team site without a Microsoft 365 group) and the same language created around the same time will usually have the same `ListId` and root folder `UniqueId`.

This is well known SharePoint behaviour and is not the subject of this report. It is the condition under which the OneDrive client failure occurs.

## Steps to reproduce

### 1. Create two sites with libraries that share root folder ID

#### Manually
* Create two or more sites from one template using the same language.
* Compare their root folder IDs.
The root folder `UniqueId` of one library can be read in a signed-in browser:

```
https://<tenant>.sharepoint.com/sites/<site>/_api/web/GetFolderByServerRelativeUrl('/sites/<site>/<library>/')?$select=UniqueId
```

* Repeat until you have two sites with the same UniqueId. Usually this will be true for the first two created.

#### Using PowerShell

[`New-LibraryIdTestSites.ps1`](New-LibraryIdTestSites.ps1) creates sites from one template and prints each site's default library list ID and root folder `UniqueId`, then how many distinct values there are. Use two sites that show the same `RootFolderId`.

Requirements:

- PowerShell 7 and the [`PnP.PowerShell`](https://pnp.github.io/powershell/) module
- An Entra app registration (client ID) that can sign in interactively
- Permission to create sites in the tenant

```powershell
./New-LibraryIdTestSites.ps1 -TenantName contoso -Owner admin@contoso.onmicrosoft.com -ClientId <app-client-id>
```

| Parameter | Default | Meaning |
|---|---|---|
| `TenantName` | required | Tenant name, as in `https://<TenantName>.sharepoint.com` |
| `Owner` | required | UPN of the site owner |
| `ClientId` | required | Entra app registration used by PnP.PowerShell |
| `Count` | `10` | Number of sites to create |
| `Template` | `STS#3` | Site template |
| `Lcid` | `1033` | Site language |
| `TimeZone` | `4` | Time zone ID |
| `LibraryRootName` | `Shared Documents` | Root folder name of the default library in the site language (`Delade dokument` for Swedish) |
| `Prefix` | `idtest-<date>-<time>` | Prefix for site URLs and titles |

The script creates real sites. The commented-out block at the end deletes them and purges them from the tenant recycle bin. 

### 2. Reproduce the client failure

Call the two sites A and B.

1. Upload the same file to the **root** of the default library of both sites. Upload a second file into a **subfolder** of each library. Neither library is synced to the client.
2. Reset the local state: unlink the account, delete all `%UserProfile%\OneDriveCloudTemp*` folders, link the account again.
3. From SharePoint, open the root-folder file on site A, so that the OneDrive client handles it. It opens.
4. Open the root-folder file on site B. The client shows "Couldn't open this file".
5. Open the subfolder files on both sites. They open.
6. Repeat from step 2 with the order reversed. The file on site B opens and the file on site A fails.

## Expected and actual

| | Result |
|---|---|
| Expected | The file opens from every site, regardless of which library was opened first |
| Actual | The file opens from the first library only. Root-folder files in other libraries sharing the same root folder ID fail |