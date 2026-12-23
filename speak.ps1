# speak.ps1 — Claude Code fala em voz alta
# Lê em voz alta a última resposta do Claude Code usando a voz nativa do Windows.
# Recebe o JSON do hook "Stop" pela entrada padrão (stdin). Sem dependências.
#
# Objetivo: falar de forma NATURAL — só a prosa. Nada de emoji, símbolo,
# código, tabela, caminho de arquivo ou URL sendo soletrado.
#
# Ajuste rápido (knobs):
$Rate      = 5        # velocidade da fala: -10 (lento) a 10 (rápido)
$Volume    = 100      # volume: 0 a 100
$Culture   = 'pt-BR'  # idioma preferido da voz; cai na padrão se não existir
$LimiteCar = 0        # 0 = lê tudo; ou um número máx. de caracteres (ex.: 1200)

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

# 1) Blocos de código: fora, em silêncio (não interessa ouvir código)
$text = [regex]::Replace($text, '(?s)```.*?```', ' ')
$text = [regex]::Replace($text, '(?s)~~~.*?~~~', ' ')

# 2) Linha a linha: descarta tabelas e desenhos ASCII
$linhas = $text -split "`r?`n"
$linhas = $linhas | Where-Object {
    $l = $_
    # tira linha de tabela (tem 2+ barras verticais) e separadores |---|
    if (($l -split '\|').Count -ge 3) { return $false }
    if ($l -match '^\s*\|?[\s:\-\|]+\|?\s*$' -and $l -match '[-|]') { return $false }
    return $true
}
$text = ($linhas -join "`n")

# 3) URLs e caminhos de arquivo: fora (ninguém quer ouvir C:\... soletrado)
$text = [regex]::Replace($text, 'https?://\S+', ' ')
$text = [regex]::Replace($text, '[A-Za-z]:\\[^\s]+', ' ')
$text = [regex]::Replace($text, '\S+\.(ps1|json|mjs|js|md|png|svg|mp4|webm|gif|py|bat|txt)\b', ' ')

# 4) Imagens e links de markdown -> só o texto visível
$text = [regex]::Replace($text, '!\[[^\]]*\]\([^\)]*\)', ' ')
$text = [regex]::Replace($text, '\[([^\]]*)\]\([^\)]*\)', '$1')

# 5) Código inline entre crases: fora
$text = [regex]::Replace($text, '`[^`]*`', ' ')

# 6) Emojis e figurinhas (pares surrogados fora do BMP)
$text = [regex]::Replace($text, '[\uD800-\uDBFF][\uDC00-\uDFFF]', ' ')
# símbolos: setas, dingbats, emojis do BMP, marca registrada/copyright, etc.
$text = [regex]::Replace($text, '[\u2000-\u206F]', ' ')  # pontuação geral (— • … » «)
$text = [regex]::Replace($text, '[\u2190-\u21FF]', ' ')  # setas
$text = [regex]::Replace($text, '[\u2200-\u2BFF]', ' ')  # símbolos matemáticos, dingbats, misc
$text = [regex]::Replace($text, '[\u2122\u00AE\u00A9\u2120\uFE0F\u20E3]', ' ')  # ™ ® © ℠ etc.

# 7) Marcadores e símbolos de markdown soltos
$text = $text -replace '(?m)^\s{0,3}#{1,6}\s*', ' '   # títulos
$text = $text -replace '(?m)^\s*[-+*]\s+', ' '         # marcadores de lista
$text = $text -replace '(?m)^\s*\d+\.\s+', ' '         # listas numeradas
$text = $text -replace '[*_~`#>|]', ' '                 # símbolos restantes

# 8) Normaliza espaços e quebras em pausas naturais
$text = $text -replace "`r", ' '
$text = [regex]::Replace($text, "\n{2,}", '. ')  # parágrafo = pausa de ponto
$text = $text -replace "`n", ', '                  # quebra simples = pausa de vírgula
$text = [regex]::Replace($text, '\s+', ' ')
$text = [regex]::Replace($text, '\s+([,.!?;:])', '$1')   # espaço antes de pontuação
$text = [regex]::Replace($text, '([,.!?;:])\1+', '$1')    # pontuação repetida
$text = $text.Trim()

if ([string]::IsNullOrWhiteSpace($text)) { exit 0 }

if ($LimiteCar -gt 0 -and $text.Length -gt $LimiteCar) {
    $text = $text.Substring(0, $LimiteCar) + '. Resumo truncado.'
}

# ============================================================
#  Fala
# ============================================================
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
