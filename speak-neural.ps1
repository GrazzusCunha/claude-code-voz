# speak-neural.ps1 — Claude Code fala com voz NEURAL (Edge TTS, grátis)
# Gera a fala com edge-tts (voz neural da Microsoft, Antônio pt-BR) e toca.
# Se faltar internet/Python, cai automaticamente na voz nativa do Windows.
# Recebe o JSON do hook "Stop" pela entrada padrão (stdin).
#
# Ajuste rápido (knobs):
$Voice   = 'pt-BR-AntonioNeural'  # voz neural (masc. pt-BR estável no plano grátis)
$Rate    = '+40%'                 # velocidade no edge-tts: ex. +0%, +20%, +40%
$Culture = 'pt-BR'                # idioma do fallback nativo
$RateNat = 4                      # velocidade do fallback nativo (-10 a 10)
$MaxChunk = 200                   # tamanho (chars) de cada pedaço falado em streaming

$ErrorActionPreference = 'SilentlyContinue'

# --- Interrompe uma leitura anterior ainda em curso ---
$lock = Join-Path $env:TEMP 'claude-speak.pid'
if (Test-Path $lock) {
    $old = Get-Content $lock -ErrorAction SilentlyContinue
    if ($old) { Stop-Process -Id $old -Force -ErrorAction SilentlyContinue }
}
$PID | Out-File $lock -Encoding ascii -Force

# Mata gerações neurais que ficaram da resposta anterior (streaming interrompido).
Get-CimInstance Win32_Process -Filter "Name = 'python.exe' OR Name = 'py.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -match 'tts_edge\.py' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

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
#  Fala em STREAMING: quebra o texto em pedaços por frase, toca o
#  primeiro assim que fica pronto (~2s) e vai gerando os próximos
#  enquanto o anterior toca. Assim a voz começa rápido mesmo em
#  respostas longas, em vez de esperar o áudio inteiro ser gerado.
#  Se o edge-tts falhar num pedaço, aquele pedaço sai na voz nativa.
# ============================================================

$py = Join-Path $PSScriptRoot 'tts_edge.py'
$pyExe = (Get-Command python -ErrorAction SilentlyContinue).Source
if (-not $pyExe) { $pyExe = (Get-Command py -ErrorAction SilentlyContinue).Source }
$temNeural = ($pyExe -and (Test-Path $py))

# Quebra o texto em pedaços por frase, com até ~$max caracteres cada.
function Split-Falas([string]$t, [int]$max) {
    $partes = [regex]::Split($t, '(?<=[.!?\u2026])\s+')
    $lista = New-Object System.Collections.Generic.List[string]
    $buf = ''
    foreach ($p in $partes) {
        if ([string]::IsNullOrWhiteSpace($p)) { continue }
        if     ($buf -eq '')                            { $buf = $p }
        elseif (($buf.Length + 1 + $p.Length) -le $max) { $buf = "$buf $p" }
        else   { $lista.Add($buf); $buf = $p }
        # frase sozinha maior que o limite: parte num espaço perto do limite
        while ($buf.Length -gt $max) {
            $cut = $buf.LastIndexOf(' ', [Math]::Min($max, $buf.Length - 1))
            if ($cut -lt 40) { $cut = [Math]::Min($max, $buf.Length) }
            $lista.Add($buf.Substring(0, $cut).Trim())
            $buf = $buf.Substring($cut).TrimStart()
        }
    }
    if ($buf -ne '') { $lista.Add($buf) }
    return $lista
}

$chunks = Split-Falas $text $MaxChunk
$n = $chunks.Count

Add-Type -AssemblyName PresentationCore
$synth = $null  # voz nativa, criada só se precisar

function Caminho-Mp3([int]$i) { Join-Path $env:TEMP "claude-speak-$i.mp3" }
function Caminho-Txt([int]$i) { Join-Path $env:TEMP "claude-speak-$i.txt" }

# Dispara a geração neural de um pedaço em segundo plano; devolve o processo.
function Iniciar-Geracao([int]$i) {
    if (-not $temNeural) { return $null }
    $mp3 = Caminho-Mp3 $i
    $txt = Caminho-Txt $i
    if (Test-Path $mp3) { Remove-Item $mp3 -Force -ErrorAction SilentlyContinue }
    [System.IO.File]::WriteAllText($txt, $chunks[$i], (New-Object System.Text.UTF8Encoding $false))
    return Start-Process -FilePath $pyExe -ArgumentList @($py, $Voice, $Rate, $mp3, $txt) `
        -WindowStyle Hidden -PassThru -ErrorAction SilentlyContinue
}

# Um MP3 é válido quando existe e tem tamanho de áudio de verdade.
function Mp3-Valido([int]$i) {
    $mp3 = Caminho-Mp3 $i
    return ((Test-Path $mp3) -and ((Get-Item $mp3).Length -gt 1000))
}

# Confirma a geração do pedaço $i. Espera o processo já disparado; se falhar
# (rede instável), TENTA DE NOVO antes de desistir — assim o Antônio só vira
# a voz nativa quando o neural realmente não dá (offline/sem Python), não por
# uma oscilação de rede. Preserva a robustez da versão não-streaming.
function Confirmar-Geracao($proc, [int]$i) {
    if ($proc) {
        if ($proc.WaitForExit(30000)) {
            if (Mp3-Valido $i) { return $true }
        } else {
            Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
        }
    }
    if (-not $temNeural) { return $false }
    for ($r = 1; $r -le 2; $r++) {
        $p2 = Iniciar-Geracao $i
        if ($p2 -and $p2.WaitForExit(30000)) {
            if (Mp3-Valido $i) { return $true }
        } elseif ($p2) {
            Stop-Process -Id $p2.Id -Force -ErrorAction SilentlyContinue
        }
        Start-Sleep -Milliseconds 400
    }
    return $false
}

function Tocar-Mp3([int]$i) {
    $mp3 = Caminho-Mp3 $i
    $player = New-Object System.Windows.Media.MediaPlayer
    $player.Open([uri]$mp3)
    $k = 0
    while (-not $player.NaturalDuration.HasTimeSpan -and $k -lt 100) { Start-Sleep -Milliseconds 20; $k++ }
    $player.Volume = 1.0
    $player.Play()
    if ($player.NaturalDuration.HasTimeSpan) { $dur = $player.NaturalDuration.TimeSpan.TotalMilliseconds } else { $dur = 15000 }
    Start-Sleep -Milliseconds ([int]$dur + 120)
    $player.Stop(); $player.Close()
}

function Falar-Nativo([string]$t) {
    if (-not $script:synth) {
        Add-Type -AssemblyName System.Speech
        $script:synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
        $voz = $script:synth.GetInstalledVoices() |
            Where-Object { $_.Enabled -and $_.VoiceInfo.Culture.Name -eq $Culture } |
            Select-Object -First 1
        if ($voz) { $script:synth.SelectVoice($voz.VoiceInfo.Name) }
        $script:synth.Rate = $RateNat
    }
    $script:synth.Speak($t)
}

# Pipeline: gera o pedaço 0, depois toca cada um enquanto o próximo é gerado.
$proc = Iniciar-Geracao 0
for ($i = 0; $i -lt $n; $i++) {
    $ok = Confirmar-Geracao $proc $i
    $prox = $null
    if ($i + 1 -lt $n) { $prox = Iniciar-Geracao ($i + 1) }
    if ($ok) { Tocar-Mp3 $i } else { Falar-Nativo $chunks[$i] }
    Remove-Item (Caminho-Mp3 $i) -Force -ErrorAction SilentlyContinue
    Remove-Item (Caminho-Txt $i) -Force -ErrorAction SilentlyContinue
    $proc = $prox
}

Remove-Item $lock -ErrorAction SilentlyContinue
exit 0
