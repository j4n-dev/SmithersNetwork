param([ValidateSet('dev','prod')][string]$Environment='dev')
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath $PSScriptRoot).Path
$modules=@('.', 'traefik', 'games', 'minecraft', 'services', 'smithers-panel', 'backup')
foreach($module in $modules) {
    $dir=Join-Path $root $module
    $example=Join-Path $dir ".env.$Environment.example"
    $target=Join-Path $dir ".env.$Environment"
    if(Test-Path -LiteralPath $target) {
        Write-Host "Keeping existing $module/.env.$Environment"
        continue
    }
    $content=Get-Content -LiteralPath $example -Raw
    if($Environment -ne 'prod'){
        $content=[regex]::Replace($content,'(?m)^(DB_PASSWORD|DB_ROOT_PASSWORD|JWT_SECRET|BACKUP_HOOK_TOKEN|COUCHDB_PASSWORD|GTNH_RCON_PASSWORD|ATM10_RCON_PASSWORD|VANILLAPLUS_RCON_PASSWORD)=\r?$',{
            param($m)
            $m.Groups[1].Value+'='+[Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLowerInvariant()
        })
    }
    [IO.File]::WriteAllText($target,$content,[Text.UTF8Encoding]::new($false))
    Write-Host "Created $module/.env.$Environment"
}
Write-Host 'No existing files overwritten. Set external credentials separately. PROD stays blank until configured.'
Write-Host "Next (Git Bash or Linux): bash ./check-env.sh $Environment [profile ...]"
