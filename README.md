# MAPO / UTBot / Matrioshka — Workspace de Trading

Repositorio mestre do projeto de robos, indicadores e dashboards MetaTrader 5.

## O que tem aqui

| Pasta | Conteudo |
|---|---|
| `docs/` | Dashboard HTML (GitHub Pages). Abre em qualquer navegador, sem instalar nada. |
| `docs/index.html` | Dashboard gerado com o feed embutido (snapshot). |
| `mql5/Experts` | Robos (Expert Advisors) fonte `.mq5`. |
| `mql5/Indicators` | Indicadores `.mq5` (UT Bot HMA ORB, MAPO LuxAlgo, MATRIOSHKA, S10...). |
| `mql5/Scripts` | Scripts utilitarios. |
| `mql5/Presets` | Arquivos `.set` de backtest e otimizacao. |
| `mql5/Profiles` | Templates e configs do Strategy Tester. |

## Fluxo de trabalho

1. O EA `19DEZ26_0004_BROADCAST_FEED` roda no MetaTrader e grava `BROADCAST_FEED.json` a cada 1s.
2. `publicar.ps1` copia esse JSON para dentro de `docs/index.html` (feed embutido) e atualiza `docs/feed/feed.json`.
3. Commit + push publica o dashboard no GitHub Pages.
4. O link do Pages fica salvo no navegador / celular / area de trabalho.

## Aviso importante

O feed contem **saldo, equity e resultados** da conta. Se o repositorio for **publico**, esses numeros ficam visiveis para qualquer pessoa na internet.
Para expor publicamente, use uma conta **demo** no feed, ou um repositorio **privado** com GitHub Pages privado (plano pago), ou publique apenas o HTML sem o JSON.

## Risco

Nenhum backtest garante resultado futuro. Os robos implementam a logica pedida, mas precisam de validacao em demo antes de qualquer uso em conta real.