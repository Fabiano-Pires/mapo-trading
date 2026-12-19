# Como colocar no GitHub (estrutura tipo repositorio) e publicar o dashboard

## Passo 0 — o que ja esta pronto na sua maquina

```
C:\...\MQL5\REPO_MAPO_19DEZ26\
   README.md
   .gitignore
   .github\workflows\pages.yml     <- publica o dashboard automatico no GitHub Pages
   publicar.ps1                    <- gera docs\index.html + sincroniza fontes + commit/push
   docs\index.html                 <- dashboard (gerado)
   docs\feed\feed.json             <- feed cru
   mql5\Experts | Indicators | Scripts | Presets
```

## Passo 1 — instalar o Git (uma vez, ~5 min)

Git **nao** esta instalado nesta maquina (verifiquei). Baixe:

- Git for Windows: https://git-scm.com/download/win
- Ou GitHub Desktop (mais facil, tem interface): https://desktop.github.com

Depois de instalar, feche e reabra o terminal/PowerShell para o comando `git` existir.

## Passo 2 — criar o repositorio no GitHub

1. Acesse https://github.com/new
2. Nome: `mapo-trading`
3. Marque **Private** (recomendado — o feed tem saldo/equity)
4. NAO marque "Add a README" (voce ja tem um)
5. Create repository
6. Copie a URL exibida, por exemplo: `https://github.com/SEU_USUARIO/mapo-trading.git`

## Passo 3 — ligar a pasta ao repositorio

No PowerShell:

```powershell
cd "C:\Users\fabia\AppData\Roaming\MetaQuotes\Terminal\0A509A325471F5C180C55A7585ABD80D\MQL5\REPO_MAPO_19DEZ26"
git init
git branch -M main
git add -A
git commit -m "primeiro snapshot"
git remote add origin https://github.com/SEU_USUARIO/mapo-trading.git
git push -u origin main
```

Na primeira vez o Git vai pedir login no navegador (Git Credential Manager) — autorize.

## Passo 4 — ativar o GitHub Pages

1. No repositorio: **Settings → Pages**
2. Em **Source**, escolha **GitHub Actions**
3. Como o workflow `.github/workflows/pages.yml` ja existe, o proximo push publica sozinho
4. Apos ~1 min, o link aparece em **Settings → Pages**:

```
https://SEU_USUARIO.github.io/mapo-trading/
```

Esse e o **link para salvar na area de trabalho**. Cole no navegador uma vez e use Ctrl+D, ou arraste o endereco para o Desktop.

> Atencao: repositorio **privado** + Pages privado exige plano GitHub Pro. Se usar repositorio publico, o saldo/equity do feed fica visivel — nesse caso use conta demo no feed.

## Passo 5 — atualizar o dashboard quando quiser

Sempre que o MetaTrader estiver rodando com o EA `19DEZ26_0004_BROADCAST_FEED`:

```powershell
cd "C:\...\MQL5\REPO_MAPO_19DEZ26"
powershell -NoProfile -ExecutionPolicy Bypass -File .\publicar.ps1
```

O script:
1. le `MQL5\Files\BROADCAST_FEED.json` (dados reais do HW_100)
2. gera `docs\index.html` com o feed embutido
3. copia as fontes `.mq5/.mqh/.set`
4. faz commit e push (se `git` existir)

Para automatizar de 5 em 5 minutos: **Agendador de Tarefas do Windows** → nova tarefa → `powershell -File ...\publicar.ps1` → repetir a cada 5 min. (O horario de execucao e uma tarefa do sistema; eu nao crio tarefas agendadas sem seu pedido explicito.)

---

# Parte 2 — "acessar meu MetaTrader e operar de qualquer lugar"

O dashboard HTML **mostra** o mercado, mas nao tem permissao para enviar ordens: navegador nao fala com o terminal. Existem 4 caminhos reais, do mais simples ao mais robusto:

| Caminho | Como funciona | Serve para operar? | Custo |
|---|---|---|---|
| **A. App MetaTrader 5 (celular)** | Login com a mesma conta/servidor da corretora | Sim | Gratis |
| **B. MT5 WebTerminal** | `https://web.metatrader5.com` ou o link da sua corretora, login conta+servidor | Sim, no navegador | Gratis |
| **C. VPS MQL5 / VPS Windows** | Robo roda 24h sem seu PC ligado | Sim (via app/web) | ~10-15 USD/mes |
| **D. Bridge propria (web + API)** | EA envia estado para um servidor e recebe comandos; site com login | Sim, mas exige autenticacao e cuidado com seguranca | Projeto a parte |

O caminho **B** e o que responde direto ao seu pedido: abrir o navegador em qualquer lugar e operar a conta real da Headway. O caminho **C** e o que faz o robo continuar trabalhando quando voce fecha o PC.

O caminho **D** e o unico que junta "dashboard bonito" + "botao de compra/venda no navegador". E construivel (Python + pacote MetaTrader5 rodando no Windows + FastAPI + login), mas: precisa de senha forte, 2FA, HTTPS e nunca deve ficar publico sem protecao, porque quem abrir o link opera a sua conta real.