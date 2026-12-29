$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    foreach ($environment in @('dev', 'prod')) {
        Write-Host "Validating $environment..."
        docker compose --env-file ".env.$environment" --profile '*' config --quiet
        if ($LASTEXITCODE -ne 0) { throw "Compose validation failed: $environment" }
    }
    Write-Host 'Both environments passed (configuration only).'
} finally { Pop-Location }
