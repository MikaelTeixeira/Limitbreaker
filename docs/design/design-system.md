# Design system — Limit Breaker

Tokens e estilos abaixo conferidos em `lib/app/theme/app_theme.dart` e `lib/core/widgets/`. O modo escuro usa preto e dourado para sinalizar ações. Barlow é a fonte de corpo; Barlow Condensed é a fonte de títulos e botões. Verificação de foco em todas as telas e de texto a 200% segue com QA.

## Cores e contraste

Razões WCAG 2.x dos pares abaixo calculadas com a fórmula de luminância relativa, por `python -I docs/design/contrast_check.py`. Texto normal requer 4,5:1; contornos e indicadores de controles requerem 3:1. Os valores comprovam esses pares de cores nas superfícies indicadas; não substituem a inspeção dos demais estados renderizados.

| Uso | Cores | Razão |
|---|---|---:|
| Texto principal | bone `#F4F1E8` / void `#080808` | 17,73:1 |
| Texto secundário | steel `#A3A39B` / carbon `#121212` | 7,38:1 |
| Ação dourada | void `#080808` / gold `#D4AF37` | 9,52:1 |
| Apoio no cartão dourado | `#2B2B2B` / gold `#D4AF37` | 6,73:1 |
| Campo sobre ash | controlOutline `#77776F` / ash `#1A1A1A` | 3,86:1 |
| Chip e switch sobre void | controlOutline `#77776F` / void `#080808` | 4,44:1 |
| Contorno sobre carbon | controlOutline `#77776F` / carbon `#121212` | 4,15:1 |
| Botão contornado sobre carbon | goldDeep `#8A6D1B` / carbon `#121212` | 3,82:1 |
| Indicador de navegação | gold `#D4AF37` / `#0D0D0D` | 9,24:1 |

Superfícies: void `#080808`, carbon `#121212`, ash `#1A1A1A`, graphite `#242424`. `goldDeep #8A6D1B` é usado na borda dos botões contornados e em detalhes decorativos; não é texto. `danger #FF7A7F` indica erro; `cool #7FB2E5` é a cor terciária. Bordas decorativas de cartões não identificam controles.

## Tipo, espaço e componentes

Escala do tema: display 64 e 44, headline 28, title 22 e 16, body 17 e 15, label 17 e 13 px. Rótulos locais específicos não devem ficar abaixo de 11 px no radar e 12 px em datas. A grade `AppSpacing` usa 4, 8, 16, 24 e 32 dp; raios 8, 14 e 22 dp.

`SectionHeading`, `MetricTile`, `BrandMark` e `StateCard` são componentes compartilhados. `StateCard` oferece carregamento, erro com **TENTAR NOVAMENTE**, vazio e sucesso, com `Semantics.liveRegion`; está integrado a Dashboard, Ranking e Treinos, sem afirmar cobertura de todas as telas. Campos têm rótulo persistente e borda dourada no foco. A meta de toque é 44 px lógicos; o tema configura mínimo de 54 dp de altura em botões preenchidos/contornados e 48 × 48 dp em botões de texto, ícones e segmentos. `visualDensity: standard` e `materialTapTargetSize: padded` estão configurados; a medição dos alvos renderizados em web e desktop segue com QA.

## Estados de interação

| Estado | Tratamento |
|---|---|
| Default | Contraste de texto ≥ 4,5:1 e limite de controle ≥ 3:1 |
| Hover | Overlay dourado discreto, sem alterar a ação |
| Focus | Tema configura realce dourado e borda de foco para campos e botões; cobertura e ordem de teclado nas telas aguardam QA |
| Pressed | Overlay dourado mais intenso |
| Disabled | Controle sem ação, aparência reduzida; conteúdo informativo continua legível |
| Loading, error, empty, success | `StateCard` com anúncio semântico e recuperação quando há `onRetry` |

O layout deve crescer com texto a 200%, permitir quebra de rótulos e preservar ordem de foco e `Semantics`. A cobertura desses cenários está em andamento com Hanayama; esta página não atesta conformidade integral.
