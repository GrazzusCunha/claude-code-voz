# 🎧 Claude Code fala em voz alta (Windows)

Faz o **Claude Code ler cada resposta em voz alta** no terminal (PowerShell). Em vez de
ficar lendo a tela o dia todo, você **escuta**. Pensado pra ser **clonado em qualquer
máquina** e **compartilhado** com quem quiser a mesma coisa.

Dois modos:

| Modo | Voz | Qualidade | Dependência | Custo |
|---|---|---|---|---|
| **Neural** (recomendado) | Edge TTS — Antônio pt-BR | 🔥 bem natural | Python + `edge-tts`, internet | **grátis** |
| **Nativo** | `System.Speech` do Windows (Maria) | ok, robótica | nenhuma | grátis |

O modo neural **cai no nativo automaticamente** se faltar internet ou Python — então
nunca fica mudo.

---

## Instalar — modo NEURAL (recomendado)

```powershell
git clone https://github.com/<seu-usuario>/claude-code-voz.git
cd claude-code-voz
powershell -NoProfile -ExecutionPolicy Bypass -File .\instalar.ps1 -Neural
```

O instalador instala o `edge-tts` (se faltar), copia `speak-neural.ps1` + `tts_edge.py`
para `%USERPROFILE%\.claude\hooks\` e ajusta o hook `Stop` no `settings.json` **sem apagar**
o resto (com backup). Depois **reinicie o Claude Code** e confira com `/hooks`.

> Precisa de **Python** (https://python.org). O `edge-tts` usa a voz neural da Microsoft
> (a mesma do "ler em voz alta" do Edge), de graça e sem chave.

## Instalar — modo NATIVO (zero dependência)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\instalar.ps1
```

Usa só o que já vem no Windows. Funciona offline. Voz mais robótica.

> Trocar de um modo pro outro é só rodar o instalador com/sem `-Neural`: ele substitui
> o hook sem duplicar.

---

## Detalhes que fazem funcionar (aprendidos na marra)

- **`"shell": "powershell"` no hook.** No Windows o Claude Code manda o comando do hook
  pro **Git Bash** por padrão, que **não** entende `%USERPROFILE%`. Forçando `powershell`,
  o `$env:USERPROFILE` é expandido certo — e o caminho fica **portátil** entre máquinas.
- **IPv4 forçado no edge-tts.** Em algumas redes o caminho **IPv6** até o servidor de voz
  da Microsoft reseta o TLS (erro `WinError 64`). O `tts_edge.py` força IPv4 e resolve.
- **Scripts `.ps1` em UTF-8 com BOM.** O Windows PowerShell 5.1 lê UTF-8 sem BOM no
  codepage errado e quebra os acentos. Salve sempre com BOM.
- **stdin lido como UTF-8.** `[Console]::In` usa o codepage do console e embaralha os
  acentos (á, ã, ç) que vêm do hook ("máquina" vira "mÃ¡quina"). Os scripts abrem o stdin
  e decodificam UTF-8 na marra.
- **Voz masculina pt-BR grátis = Antônio.** As outras (Fábio, Júlio, etc.) são do Azure e
  dão erro `1007` no endpoint grátis. A `pt-BR-AntonioNeural` é a estável.

---

## Como usar no dia a dia

- **Falar:** automático. Toda vez que o Claude termina de responder, ele lê o texto.
- **Começa rápido (streaming):** o texto é quebrado em pedaços por frase; a 1ª frase sai em
  ~2–3s e o resto é gerado enquanto o áudio toca. Antes, uma resposta longa fazia esperar o
  MP3 inteiro (podia passar de 1 min) em silêncio. (O hook `Stop` só dispara quando a resposta
  **termina** de ser escrita — não existe hook "enquanto digita" —, então a voz começa logo
  depois do fim, não durante a digitação.)
- **Leitura humanizada:** o script tira emoji, símbolos (®, →, —), código, tabelas, URLs e
  caminhos — a voz recebe só a prosa, com quebras viradas em pausas naturais.
- **Cortar a leitura atual:** a próxima resposta corta a anterior sozinha.
- **Silenciar sem desinstalar:** `"disableAllHooks": true` no `settings.json` (volte pra `false`).
- **Conferir se carregou:** `/hooks` dentro do Claude Code.

---

## Ajustes (knobs)

No topo de `speak-neural.ps1` (neural):

| Variável | O que faz | Padrão |
|---|---|---|
| `$Voice` | voz do edge-tts | `pt-BR-AntonioNeural` |
| `$Rate` | velocidade (ex. `+0%`, `+20%`, `+40%`) | `+20%` |
| `$RateNat` | velocidade do fallback nativo (-10 a 10) | `4` |
| `$MaxChunk` | tamanho (chars) de cada pedaço no streaming; menor = começa antes, mais cortes | `200` |

No topo de `speak.ps1` (nativo): `$Rate` (-10 a 10), `$Volume`, `$Culture`, `$LimiteCar`.

Mexeu num script? Rode `instalar.ps1` de novo (com/sem `-Neural`) pra recopiar.

---

## Ditado por voz (falar com o Claude Code) — bônus

Isto aqui é o Claude **falar com você**. O contrário — **você ditar** pro prompt — é
nativo: tecla **Espaço** para gravar (comando `/voice`, modos `hold`/`tap`), **não gasta tokens**.
Precisa de login claude.ai e microfone local. Veja a doc de *Voice dictation* do Claude Code.

---

## Requisitos

- Windows com PowerShell (já vem) e Claude Code instalado.
- Modo neural: Python + internet. Modo nativo: nada além do Windows.

## Licença

MIT — use, copie e compartilhe à vontade.
