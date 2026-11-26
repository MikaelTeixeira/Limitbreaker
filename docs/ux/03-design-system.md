# 3. Design System - Limit Breaker

## Identidade

O sistema usa tema escuro, alto contraste e dourado como cor de ação. Barlow é a fonte de corpo e Barlow Condensed é usada em títulos e botões.

## Paleta e contraste

- Void `#080808`: fundo principal.
- Carbon `#121212`: cartões e superfícies.
- Ash `#1A1A1A`: campos e áreas secundárias.
- Bone `#F4F1E8`: texto principal, 17,73:1 sobre Void.
- Steel `#A3A39B`: texto secundário, 7,38:1 sobre Carbon.
- Gold `#D4AF37`: ação e foco, 9,52:1 com texto escuro.
- Danger `#FF7A7F`: erro, sempre acompanhado de texto/ícone.
- Cool `#7FB2E5`: informação secundária, nunca como único sinal.

## Tipografia

- Display: 64 / 44.
- Headline: 28.
- Title: 22 / 16.
- Body: 17 / 15.
- Label: 17 / 13.
- Mínimos locais: 11 no radar e 12 em datas.

## Espaçamento e forma

- Escala: 4, 8, 16, 24 e 32 dp.
- Raios: 8, 14 e 22 dp.
- Toque: mínimo 48 x 48 dp; botões principais chegam a 54 dp.

## Componentes e estados

| Componente | Código | Estados |
|---|---|---|
| Botão principal | `FilledButtonTheme` | normal, hover, foco, pressionado, desabilitado |
| Botão secundário | `OutlinedButtonTheme` | normal, hover, foco, pressionado, desabilitado |
| Campo | `InputDecorationTheme` | normal, foco, preenchido, erro, desabilitado |
| Card de estado | `StateCard` | loading, empty, error, success |
| Card de métrica | `MetricTile` | padrão e conteúdo vazio |
| Título de seção | `SectionHeading` | título, apoio e semântica |
| Navegação | `NavigationBarTheme` | selecionado, não selecionado, foco |
| Alerta | `SnackBar` / `AlertDialog` | informação, confirmação, erro |

## Especificação para Figma

Nomes recomendados para os componentes:

- `LB/Button` com propriedades `type=primary|secondary|text|icon` e `state=default|hover|focus|pressed|disabled`.
- `LB/Input` com `state=default|focus|filled|error|disabled`.
- `LB/Card/State` com `kind=loading|empty|error|success`.
- `LB/Card/Metric`, `LB/Navigation/Bottom`, `LB/Alert` e `LB/SectionHeading`.

Cada instância nas telas deve vir do componente principal e usar os mesmos tokens de cor, tipo, raio e espaço descritos acima.

## Coerência Figma e código

| Figma | Código | Situação |
|---|---|---|
| `LB/Button/primary` | `FilledButtonTheme` | Implementado no código |
| `LB/Button/secondary` | `OutlinedButtonTheme` | Implementado no código |
| `LB/Input` | `InputDecorationTheme` | Implementado no código |
| `LB/Card/State` | `lib/core/widgets/state_card.dart` | Implementado no código |
| `LB/Card/Metric` | `MetricTile` | Implementado no código |
| `LB/Navigation/Bottom` | `MainShell` + tema | Implementado no código |
| Biblioteca publicada e instâncias no arquivo Figma | Arquivo externo | **Pendente de acesso ao Figma** |

O documento comprova o design system no código e fornece a estrutura para o Figma, mas não inventa um arquivo ou link que não foi disponibilizado.
