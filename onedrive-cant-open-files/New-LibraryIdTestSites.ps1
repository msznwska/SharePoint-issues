<#
.SYNOPSIS
  Creates N SharePoint Online sites from the same template, then lists each site's
  default document library list ID and root folder UniqueId.

.NOTES
  - Requires the PnP.PowerShell module and an Entra app registration (ClientId) that may
    sign in interactively.
  - Creates real sites. A cleanup block at the bottom removes them (commented out).
  - LibraryRootName is the root folder name of the default library in the site language
    ('Shared Documents' for English, 'Delade dokument' for Swedish).
#>
param(
    [Parameter(Mandatory)] [string] $TenantName,   # e.g. contoso -> https://contoso-admin.sharepoint.com
    [Parameter(Mandatory)] [string] $Owner,        # UPN of the site owner
    [Parameter(Mandatory)] [string] $ClientId,     # Entra app registration for PnP.PowerShell
    [int]    $Count = 10,
    [string] $Template = 'STS#3',                  # modern team site, no Microsoft 365 group
    [uint32] $Lcid = 1033,
    [int]    $TimeZone = 4,
    [string] $LibraryRootName = 'Shared Documents',
    [string] $Prefix = ('idtest-' + (Get-Date -Format 'yyyyMMdd-HHmm'))
)

$adminUrl = "https://$TenantName-admin.sharepoint.com"
Connect-PnPOnline -Url $adminUrl -Interactive -ClientId $ClientId

$urls = foreach ($i in 1..$Count) { "https://$TenantName.sharepoint.com/sites/$Prefix-$i" }

foreach ($url in $urls) {
    $title = $url.Split('/')[-1]
    try {
        Write-Host "Creating $url"
        
        New-PnPTenantSite -Title $title -Url $url -Owner $Owner `
            -Template $Template -Lcid $Lcid -TimeZone $TimeZone -Wait -ErrorAction Stop | Out-Null
        Write-Host "Created $url"
    } catch {
        Write-Warning "Failed to create ${url}: $($_.Exception.Message)"
    }
}

$rows = foreach ($url in $urls) {
    Connect-PnPOnline -Url $url -Interactive -ClientId $ClientId
    $site = Get-PnPSite -Includes Id
    $web  = Get-PnPWeb  -Includes Id, Created
    $lib  = Get-PnPList -Includes RootFolder, BaseTemplate |
            Where-Object { $_.BaseTemplate -eq 101 -and $_.RootFolder.Name -eq $LibraryRootName } |
            Select-Object -First 1
    [pscustomobject]@{
        SiteUrl      = $url
        Created      = $web.Created
        SiteId       = $site.Id
        WebId        = $web.Id
        ListId       = $lib.Id
        RootFolderId = $lib.RootFolder.UniqueId
    }
}

$rows | Format-Table
''
"Distinct ListId values:       $(($rows.ListId | Sort-Object -Unique).Count) of $($rows.Count) sites"
"Distinct RootFolderId values: $(($rows.RootFolderId | Sort-Object -Unique).Count) of $($rows.Count) sites"
$rows | Group-Object ListId | Where-Object Count -gt 1 | Select-Object Count, Name

# Cleanup (uncomment to delete the test sites and purge them from the tenant recycle bin):
# Connect-PnPOnline -Url $adminUrl -Interactive -ClientId $ClientId
# $urls | ForEach-Object { Remove-PnPTenantSite -Url $_ -Force; Remove-PnPTenantRecycleBinItem -Url $_ -Force }
