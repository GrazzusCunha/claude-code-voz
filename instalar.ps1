# instalar.ps1 — instala o "Claude Code fala em voz alta" nesta máquina.
#
# Uso:
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\instalar.ps1
#       -> voz NATIVA do Windows (zero dependência)
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\instalar.ps1 -Neural
#       -> voz NEURAL (edge-tts, Antônio pt-BR); instala Python package se faltar
#
# Nos dois casos: copia o script para %USERPROFILE%\.claude\hooks e ajusta o
# hook Stop no settings.json SEM apagar o resto (com backup). Troca entre
# nativa e neural sozinho, sem duplicar.

param([switch]$Neural)

$ErrorActionPreference = 'Stop'

$claudeDir    = Join-Path $env:USERPROFILE '.claude'
$hooksDir     = Join-Path $claudeDir 'hooks'
$settingsPath = Join-Path $claudeDir 'settings.json'

New-Item -ItemType Directory -Force -Path $hooksDir | Out-Null

if ($Neural) {
    $script = 'speak-neural.ps1'
    $pyExe = (Get-Command python -ErrorAction SilentlyContinue).Source
    if (-not $pyExe) { $pyExe = (Get-Command py -ErrorAction SilentlyContinue).Source }
    if (-not $pyExe) { throw "Python não encontrado. Instale em https://python.org e rode de novo (ou use sem -Neural para a voz nativa)." }

    & $pyExe -m pip show edge-tts *> $null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Instalando edge-tts..." -ForegroundColor Yellow
        & $pyExe -m pip install --quiet --upgrade edge-tts
    }
    Copy-Item (Join-Path $PSScriptRoot 'tts_edge.py') (Join-Path $hooksDir 'tts_edge.py') -Force
    Write-Host "OK  tts_edge.py copiado (voz neural)" -ForegroundColor Green
} else {
    $script = 'speak.ps1'
}

Copy-Item (Join-Path $PSScriptRoot $script) (Join-Path $hooksDir $script) -Force
Write-Host "OK  $script copiado para $hooksDir" -ForegroundColor Green

# settings.json (com backup)
if (Test-Path $settingsPath) {
    $bak = "$settingsPath.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"
    Copy-Item $settingsPath $bak -Force
    Write-Host "OK  backup do settings.json em $bak" -ForegroundColor Green
    $settings = Get-Content $settingsPath -Raw | ConvertFrom-Json
} else {
    $settings = [pscustomobject]@{}
}

$cmd = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\hooks\' + $script + '"'
$handler = [pscustomobject]@{ type = 'command'; command = $cmd; shell = 'powershell'; async = $true }
$grupo   = [pscustomobject]@{ hooks = @($handler) }

if (-not $settings.PSObject.Properties['hooks']) {
    $settings | Add-Member -NotePropertyName hooks -NotePropertyValue ([pscustomobject]@{})
}
if (-not $settings.hooks.PSObject.Properties['Stop']) {
    $settings.hooks | Add-Member -NotePropertyName Stop -NotePropertyValue @()
}

# Remove hooks de voz antigos (speak.ps1 ou speak-neural.ps1) e põe o escolhido
$mantidos = @()
foreach ($g in $settings.hooks.Stop) {
    $txt = ($g | ConvertTo-Json -Depth 20)
    if ($txt -match 'speak(-neural)?\.ps1') { continue }
    $mantidos += $g
}
$mantidos += $grupo
$settings.hooks.Stop = @($mantidos)

$settings | ConvertTo-Json -Depth 20 | Set-Content $settingsPath -Encoding utf8
Write-Host "OK  hook Stop atualizado -> $script" -ForegroundColor Green

Write-Host ""
Write-Host "Pronto! Reinicie o Claude Code e confira com /hooks." -ForegroundColor Cyan
Write-Host 'Para silenciar depois, ponha "disableAllHooks": true no settings.json.' -ForegroundColor Cyan
