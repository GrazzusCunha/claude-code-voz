# instalar.ps1 — instala o "Claude Code fala em voz alta" nesta máquina.
# Copia speak.ps1 para %USERPROFILE%\.claude\hooks e adiciona o hook Stop
# ao settings.json SEM apagar o que já existe (faz backup antes).
#
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File .\instalar.ps1

$ErrorActionPreference = 'Stop'

$claudeDir   = Join-Path $env:USERPROFILE '.claude'
$hooksDir    = Join-Path $claudeDir 'hooks'
$settingsPath= Join-Path $claudeDir 'settings.json'
$origem      = Join-Path $PSScriptRoot 'speak.ps1'

if (-not (Test-Path $origem)) { throw "Não achei speak.ps1 ao lado deste instalador." }

New-Item -ItemType Directory -Force -Path $hooksDir | Out-Null
Copy-Item $origem (Join-Path $hooksDir 'speak.ps1') -Force
Write-Host "OK  speak.ps1 copiado para $hooksDir" -ForegroundColor Green

# Carrega (ou cria) o settings.json, com backup
if (Test-Path $settingsPath) {
    $bak = "$settingsPath.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"
    Copy-Item $settingsPath $bak -Force
    Write-Host "OK  backup do settings.json em $bak" -ForegroundColor Green
    $settings = Get-Content $settingsPath -Raw | ConvertFrom-Json
} else {
    $settings = [pscustomobject]@{}
}

# Monta o hook (caminho portátil: $env:USERPROFILE é expandido pelo PowerShell em tempo de execução)
$cmd = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\hooks\speak.ps1"'
$handler = [pscustomobject]@{ type = 'command'; command = $cmd; shell = 'powershell'; async = $true }
$grupo   = [pscustomobject]@{ hooks = @($handler) }

if (-not $settings.PSObject.Properties['hooks']) {
    $settings | Add-Member -NotePropertyName hooks -NotePropertyValue ([pscustomobject]@{})
}
if (-not $settings.hooks.PSObject.Properties['Stop']) {
    $settings.hooks | Add-Member -NotePropertyName Stop -NotePropertyValue @()
}

# Evita duplicar se já estiver instalado
$jaTem = ($settings.hooks.Stop | ConvertTo-Json -Depth 20) -match 'speak\.ps1'
if ($jaTem) {
    Write-Host "!!  O hook de voz já estava no settings.json — nada a fazer." -ForegroundColor Yellow
} else {
    $settings.hooks.Stop += $grupo
    $settings | ConvertTo-Json -Depth 20 | Set-Content $settingsPath -Encoding utf8
    Write-Host "OK  hook Stop adicionado em $settingsPath" -ForegroundColor Green
}

Write-Host ""
Write-Host "Pronto! Reinicie o Claude Code e confira com /hooks." -ForegroundColor Cyan
Write-Host 'Para silenciar depois, ponha "disableAllHooks": true no settings.json.' -ForegroundColor Cyan
