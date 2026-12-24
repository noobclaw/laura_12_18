# Builds the POST /v2/appAvailabilities body offline from a saved ASC territories response.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[0-9]+$')][string]$AppId,
    [Parameter(Mandatory)][string]$TerritoriesFile,
    [string]$OutputPath = "$PSScriptRoot/appAvailability.json"
)
$ErrorActionPreference = 'Stop'
$records = ([IO.File]::ReadAllText((Resolve-Path -LiteralPath $TerritoriesFile).Path) | ConvertFrom-Json).data
$ids = @($records | Where-Object { $_.type -eq 'territories' -and $_.id -cmatch '^[A-Z]{3}$' } | ForEach-Object { $_.id } | Sort-Object -Unique)
if ($ids.Count -ne 175) { throw "Expected 175 distinct App Store territories, found $($ids.Count)" }
$related = @()
$included = foreach ($id in $ids) {
    $ref = '$'+'{availability-'+$id+'}'
    $related += @{type='territoryAvailabilities';id=$ref}
    @{
        type='territoryAvailabilities'
        id=$ref
        attributes=@{available=$true}
        relationships=@{territory=@{data=@{type='territories';id=$id}}}
    }
}
$body = @{
    data=@{
        type='appAvailabilities'
        attributes=@{availableInNewTerritories=$true}
        relationships=@{
            app=@{data=@{type='apps';id=$AppId}}
            territoryAvailabilities=@{data=$related}
        }
    }
    included=$included
}
[IO.File]::WriteAllText($OutputPath,($body | ConvertTo-Json -Depth 12),[Text.UTF8Encoding]::new($false))
