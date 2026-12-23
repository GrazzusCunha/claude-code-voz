# speak-neural.ps1 — Claude Code fala com voz NEURAL (Edge TTS, grátis)
# Gera a fala com edge-tts (voz neural da Microsoft, Antônio pt-BR) e toca.
# Se faltar internet/Python, cai automaticamente na voz nativa do Windows.
# Recebe o JSON do hook "Stop" pela entrada padrão (stdin).
#
# Ajuste rápido (knobs):
$Voice   = 'pt-BR-AntonioNeural'  # voz neural (masc. pt-BR estável no plano grátis)
$Rate    = '+20%'                 # velocidade no edge-tts: ex. +0%, +20%, +40%
$Culture = 'pt-BR'                # idioma do fallback nativo
$RateNat = 4                      # velocidade do fallback nativo (-10 a 10)

$ErrorActionPreference = 'SilentlyContinue'

# --- Interrompe uma leitura anterior ainda em curso ---
$lock = Join-Path $env:TEMP 'claude-speak.pid'
if (Test-Path $lock) {
    $old = Get-Content $lock -ErrorAction SilentlyContinue
    if ($old) { Stop-Process -Id $old -Force -ErrorAction SilentlyContinue }
}
$PID | Out-File $lock -Encoding ascii -Force

# --- Lê o payload do hook (stdin SEMPRE como UTF-8) ---
# O Claude Code manda UTF-8; [Console]::In usaria o codepage do console e
# embaralharia os acentos (á, ã, ç). Lemos os bytes e decodificamos UTF-8.
$stdin  = [Console]::OpenStandardInput()
$reader = New-Object System.IO.StreamReader($stdin, [System.Text.Encoding]::UTF8)
$raw    = $reader.ReadToEnd()
$reader.Dispose()
if ([string]::IsNullOrWhiteSpace($raw)) { exit 0 }
try { $data = $raw | ConvertFrom-Json } catch { exit 0 }
$text = $data.last_assistant_message
if ([string]::IsNullOrWhiteSpace($text)) { exit 0 }

# ============================================================
#  Limpeza: transformar markdown em prosa falável
# ============================================================
$text = [regex]::Replace($text, '(?s)```.*?```', ' ')
$text = [regex]::Replace($text, '(?s)~~~.*?~~~', ' ')

$linhas = $text -split "`r?`n"
$linhas = $linhas | Where-Object {
    $l = $_
    if (($l -split '\|').Count -ge 3) { return $false }
    if ($l -match '^\s*\|?[\s:\-\|]+\|?\s*$' -and $l -match '[-|]') { return $false }
    return $true
}
$text = ($linhas -join "`n")

$text = [regex]::Replace($text, 'https?://\S+', ' ')
$text = [regex]::Replace($text, '[A-Za-z]:\\[^\s]+', ' ')
$text = [regex]::Replace($text, '\S+\.(ps1|json|mjs|js|md|png|svg|mp4|webm|gif|py|bat|txt)\b', ' ')

$text = [regex]::Replace($text, '!\[[^\]]*\]\([^\)]*\)', ' ')
$text = [regex]::Replace($text, '\[([^\]]*)\]\([^\)]*\)', '$1')
$text = [regex]::Replace($text, '`[^`]*`', ' ')

$text = [regex]::Replace($text, '[\uD800-\uDBFF][\uDC00-\uDFFF]', ' ')
$text = [regex]::Replace($text, '[\u2000-\u206F]', ' ')
$text = [regex]::Replace($text, '[\u2190-\u21FF]', ' ')
$text = [regex]::Replace($text, '[\u2200-\u2BFF]', ' ')
$text = [regex]::Replace($text, '[\u2122\u00AE\u00A9\u2120\uFE0F\u20E3]', ' ')

$text = $text -replace '(?m)^\s{0,3}#{1,6}\s*', ' '
$text = $text -replace '(?m)^\s*[-+*]\s+', ' '
$text = $text -replace '(?m)^\s*\d+\.\s+', ' '
$text = $text -replace '[*_~`#>|]', ' '

$text = $text -replace "`r", ' '
$text = [regex]::Replace($text, "\n{2,}", '. ')
$text = $text -replace "`n", ', '
$text = [regex]::Replace($text, '\s+', ' ')
$text = [regex]::Replace($text, '\s+([,.!?;:])', '$1')
$text = [regex]::Replace($text, '([,.!?;:])\1+', '$1')
$text = $text.Trim()
if ([string]::IsNullOrWhiteSpace($text)) { exit 0 }

# ============================================================
#  Dicionário de pronúncia: troca gírias/contrações pela forma
#  que a voz lê certo. Adicione pares aqui conforme pegar erros.
# ============================================================
$Pron = [ordered]@{
    'tá'='está'; 'tô'='estou'; 'tava'='estava'; 'tavam'='estavam';
    'tamo'='estamos'; 'tamos'='estamos'; 'vamo'='vamos';
    'pra'='para'; 'cê'='você'; 'cês'='vocês'; 'vc'='você'; 'vcs'='vocês';
    'pq'='porque'; 'tbm'='também'; 'tb'='também'; 'tá-'='está ';
    'à'='a'; 'às'='as'; 'dá'='dá'
}
foreach ($k in $Pron.Keys) {
    $text = [regex]::Replace($text, '(?i)\b' + [regex]::Escape($k) + '\b', $Pron[$k])
}

# ============================================================
#  Tenta a voz NEURAL (edge-tts). Se falhar, usa a nativa.
# ============================================================
$mp3 = Join-Path $env:TEMP 'claude-speak-neural.mp3'
$txt = Join-Path $env:TEMP 'claude-speak-neural.txt'
if (Test-Path $mp3) { Remove-Item $mp3 -Force -ErrorAction SilentlyContinue }
[System.IO.File]::WriteAllText($txt, $text, (New-Object System.Text.UTF8Encoding $false))

$py = Join-Path $PSScriptRoot 'tts_edge.py'
$pyExe = (Get-Command python -ErrorAction SilentlyContinue).Source
if (-not $pyExe) { $pyExe = (Get-Command py -ErrorAction SilentlyContinue).Source }

$neuralOk = $false
if ($pyExe -and (Test-Path $py)) {
    for ($t = 1; $t -le 2; $t++) {
        & $pyExe $py $Voice $Rate $mp3 $txt 2>$null
        if ((Test-Path $mp3) -and (Get-Item $mp3).Length -gt 1000) { $neuralOk = $true; break }
        Start-Sleep -Milliseconds 500
    }
}

if ($neuralOk) {
    Add-Type -AssemblyName PresentationCore
    $player = New-Object System.Windows.Media.MediaPlayer
    $player.Open([uri]$mp3)
    $i = 0
    while (-not $player.NaturalDuration.HasTimeSpan -and $i -lt 100) { Start-Sleep -Milliseconds 50; $i++ }
    $player.Volume = 1.0
    $player.Play()
    if ($player.NaturalDuration.HasTimeSpan) { $dur = $player.NaturalDuration.TimeSpan.TotalMilliseconds } else { $dur = 20000 }
    Start-Sleep -Milliseconds ([int]$dur + 600)
    $player.Stop(); $player.Close()
} else {
    # Fallback: voz nativa do Windows (funciona offline)
    Add-Type -AssemblyName System.Speech
    $synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
    $voz = $synth.GetInstalledVoices() |
        Where-Object { $_.Enabled -and $_.VoiceInfo.Culture.Name -eq $Culture } |
        Select-Object -First 1
    if ($voz) { $synth.SelectVoice($voz.VoiceInfo.Name) }
    $synth.Rate = $RateNat
    $synth.Speak($text)
}

Remove-Item $lock -ErrorAction SilentlyContinue
exit 0
