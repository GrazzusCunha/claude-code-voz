# 🎧 Claude Code fala em voz alta (Windows)

Faz o **Claude Code ler cada resposta em voz alta** no terminal (PowerShell), usando a
voz nativa do Windows. Em vez de ficar lendo a tela o dia todo, você **escuta**.

Sem dependências, sem instalar voz nenhuma: usa o `System.Speech` que já vem no Windows.
Pensado pra ser **clonado em qualquer máquina** e **compartilhado** com quem quiser a mesma coisa.

> Funciona de cara em **pt-BR** se a voz "Microsoft Maria" estiver instalada
> (vem na maioria dos Windows com idioma português). Se não houver voz pt-BR,
> ele usa a voz padrão do sistema.

---

## Instalar (o jeito fácil)

```powershell
git clone https://github.com/<seu-usuario>/claude-code-voz.git
cd claude-code-voz
powershell -NoProfile -ExecutionPolicy Bypass -File .\instalar.ps1
```

O instalador:
1. copia `speak.ps1` para `%USERPROFILE%\.claude\hooks\`;
2. adiciona o hook `Stop` ao seu `%USERPROFILE%\.claude\settings.json` **sem apagar** o que já existe (faz backup antes);
3. não duplica se já estiver instalado.

Depois, **reinicie o Claude Code** e confira com `/hooks`. Pronto — a próxima resposta já sai falada.

---

## Instalar na mão

1. Copie `speak.ps1` para `%USERPROFILE%\.claude\hooks\speak.ps1`.
2. Abra `%USERPROFILE%\.claude\settings.json` e junte o conteúdo de [`settings-hook.json`](settings-hook.json) ao que já houver (dentro de `"hooks"`).
3. Reinicie o Claude Code e rode `/hooks` pra confirmar.

> **Por que `"shell": "powershell"`?** No Windows, o Claude Code manda o comando do hook
> pro **Git Bash** por padrão, que **não** entende `%USERPROFILE%`. Forçando `powershell`,
> o `$env:USERPROFILE` é expandido certo — e o caminho fica **portátil** entre máquinas.

---

## Como usar no dia a dia

- **Falar:** automático. Toda vez que o Claude termina de responder, o Windows lê o texto.
- **Cortar a leitura atual:** basta ele começar a próxima resposta — a nova corta a antiga
  (o script mata a leitura anterior sozinho).
- **Silenciar sem desinstalar:** ponha `"disableAllHooks": true` no `settings.json`.
  Para voltar, troque por `false` (ou remova a linha).
- **Conferir se carregou:** `/hooks` dentro do Claude Code.

---

## Ajustes (knobs)

No topo do `speak.ps1`:

| Variável | O que faz | Padrão |
|---|---|---|
| `$Rate` | velocidade da fala (-10 a 10) | `1` |
| `$Volume` | volume (0 a 100) | `100` |
| `$Culture` | idioma preferido da voz | `pt-BR` |
| `$LimiteCar` | máx. de caracteres lidos (`0` = lê tudo) | `0` |

Mudou o `speak.ps1` do repositório? Rode `instalar.ps1` de novo pra recopiar.

---

## Ditado por voz (falar com o Claude Code) — bônus

Isto aqui é o Claude **falar com você**. O contrário — **você ditar** pro prompt — é
nativo: tecla **Espaço** para gravar (comando `/voice`, modos `hold`/`tap`), **não gasta tokens**.
Precisa de login claude.ai e microfone local. Veja a doc de *Voice dictation* do Claude Code.

---

## Requisitos

- Windows com PowerShell (já vem).
- Claude Code instalado.
- Uma voz do Windows (qualquer uma serve; pt-BR fica melhor).

## Licença

MIT — use, copie e compartilhe à vontade.
