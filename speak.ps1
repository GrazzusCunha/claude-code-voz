# speak.ps1 — Claude Code fala em voz alta
# Lê em voz alta a última resposta do Claude Code usando a voz nativa do Windows.
# Recebe o JSON do hook "Stop" pela entrada padrão (stdin). Sem dependências.
#
# Ajuste rápido (knobs):
$Rate      = 3        # velocidade da fala: -10 (lento) a 10 (rápido)
$Volume    = 100      # volume: 0 a 100
$Culture   = 'pt-BR'  # idioma preferido da voz; cai na padrão se não existir
$LimiteCar = 0        # 0 = lê tudo; ou um número máx. de caracteres (ex.: 1200)

$ErrorActionPreference = 'SilentlyContinue'

# --- Interrompe uma leitura anterior ainda em curso ---
# Assim, uma resposta nova corta a antiga em vez de empilhar.
$lock = Join-Path $env:TEMP 'claude-speak.pid'
if (Test-Path $lock) {
    $old = Get-Content $lock -ErrorAction SilentlyContinue
    if ($old) { Stop-Process -Id $old -Force -ErrorAction SilentlyContinue }
}
$PID | Out-File $lock -Encoding ascii -Force

# --- Lê o payload do hook ---
$raw = [Console]::In.ReadToEnd()
if ([string]::IsNullOrWhiteSpace($raw)) { exit 0 }
try { $data = $raw | ConvertFrom-Json } catch { exit 0 }

$text = $data.last_assistant_message
if ([string]::IsNullOrWhiteSpace($text)) { exit 0 }

# --- Limpa o markdown pra fala não soletrar símbolos ---
$text = [regex]::Replace($text, '(?s)```.*?```', ' ... bloco de código ... ')  # blocos de código
$text = [regex]::Replace($text, '`[^`]*`', ' ')                 # código inline
$text = [regex]::Replace($text, '!\[[^\]]*\]\([^\)]*\)', ' ')   # imagens
$text = [regex]::Replace($text, '\[([^\]]*)\]\([^\)]*\)', '$1') # links -> só o texto
$text = $text -replace '[`*_#>|~]', ' '                          # símbolos soltos
$text = $text -replace '(?m)^\s*[-+]\s+', ' '                    # marcadores de lista
$text = [regex]::Replace($text, '\s+', ' ').Trim()
if ([string]::IsNullOrWhiteSpace($text)) { exit 0 }

if ($LimiteCar -gt 0 -and $text.Length -gt $LimiteCar) {
    $text = $text.Substring(0, $LimiteCar) + '. Resumo truncado.'
}

# --- Fala ---
Add-Type -AssemblyName System.Speech
$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
$voz = $synth.GetInstalledVoices() |
    Where-Object { $_.Enabled -and $_.VoiceInfo.Culture.Name -eq $Culture } |
    Select-Object -First 1
if ($voz) { $synth.SelectVoice($voz.VoiceInfo.Name) }
$synth.Rate   = $Rate
$synth.Volume = $Volume
$synth.Speak($text)

Remove-Item $lock -ErrorAction SilentlyContinue
exit 0
