# Reavaliação rápida — 2ª Avaliação (commit `f73a028`)

- **Data:** 2026-10-10 · **Avaliador:** agente independente (somente leitura; sem emulador, sem `flutter run`, sem commit). Base: `avaliacao-2a-avaliacao.md` (cb64a47, nota 6,4). A seção "Reavaliação da equipe" **não foi aceita como prova**; cada item foi conferido no código.
- **Verificado:** `python -I docs/design/contrast_check.py` (9 pares, todos conforme o DS); `flutter test test/ux_*.dart` → **20/20 passaram** (dashboard 3, sessão/login 3, estado/tema 1, escala de texto 8 arquivos-caso e demais). **NÃO VERIFICADO:** nada foi visto renderizado (hover/foco visual, mobile real, tema claro), Apresentação, Think Aloud.

## A) Conformidade por requisito

| Requisito | Situação | Evidência curta |
|---|---|---|
| 5–10 telas interativas, transições | **Atende** | 27 rotas em `app_router.dart`; testes de fluxo passam. Fluxo não percorrido no app. |
| Dashboard com dados reais, saudação por hora | **Atende** | `dashboard_screen.dart:21-23,67-71` (`profileStatsProvider`, `weeklyEvolutionProvider`, hora). Ressalva: stats vazios se a API falhar. |
| Estados Default/Hover/Focus | **Parcial** | Tema define `focusColor`/`hoverColor` dourado (`app_theme.dart:74-75`), campo com foco 2 px (l.203). Não há `Focus`/`FocusTraversalGroup`/`Shortcuts` customizados; aparência real **NÃO VERIFICADA**. |
| Splash acessível + retomada de sessão | **Atende** | `Semantics(button)`/`InkWell` em `entry_screens.dart`, `session_destination.dart`; `ux_session_login_test` passa. |
| Login: Enter, autofill, erro persistente | **Atende** | `access_screens.dart:103-117` (`autofillHints`, `onSubmitted`). |
| Feedback carregando/erro/vazio (`StateCard`) | **Parcial** | `state_card.dart` usado em Dashboard, Ranking, Treinos; outras telas (ex.: sugestão de treino, registro) seguem sem padrão unificado. |
| Contraste UI ≥ 3:1; texto sobre dourado ≥ 4,5:1 | **Atende (pares calculados)** | Contorno 3,86–4,44:1; `#2B2B2B`/ouro 6,73:1; preto/ouro 9,52:1; texto 17,73 e 7,38:1. Estados desabilitado/erro/tema claro não medidos. |
| Alvos ≥ 44×44, `visualDensity` | **Atende (tema)** | `standard` (l.72), `padded` (l.73), mínimos 48/54 (l.210-277). Alvos fora do tema não medidos em runtime. |
| Tipografia sem serifa, escala | **Parcial** | Barlow; escala no tema e no DS. Ainda há `fontSize` avulso (ex.: 11 px no radar) e espaçamentos fora de `AppSpacing` (6, 10, 12, 14… visto antes; não reauditado). |
| Fonte a 200% | **Parcial** | `ux_text_scale_test` (8 casos) passa, incluindo onboarding; Dashboard/Ranking/Perfil/Treinos/Registro não cobertos por esses testes. |
| Nomenclatura / ícones no lugar de IMAGEM PENDENTE | **Atende** | Rótulos em `dashboard_screen.dart:125,305-311` e `ranking_screen.dart:28`; `IMAGEM PENDENTE` sem ocorrências em `lib`. Ranking global real continua pendente (aba renomeada para MEU RANKING). |
| Carga total, e-mail/usuário em tempo real, Google | **Atende (código)** | `availability_field.dart`, `lib/features/auth/**/google_*`, `google_login_test`; fluxo Google real/produção **NÃO VERIFICADO**. |
| Mini Design System documentado | **Atende** | `docs/design/design-system.md` (tokens, contraste, componentes, estados) + `contrast_check.py`. Sem catálogo visual/Storybook. |
| Teste de usabilidade (Think Aloud **ou** Nielsen) | **Parcial** | Heurística de Nielsen + matriz de iteração existem (seções D/F); **Think Aloud real não executado**. |

## B) Notas

| Critério (peso) | Antes | Agora | Ponderada | Justificativa da variação |
|---|---:|---:|---:|---|
| Telas e Navegabilidade (30%) | 7,0 | **7,8** | 2,34 | Dashboard real, splash/sessão, login com Enter, `StateCard`, ícones, 200% no onboarding. Falta: foco/hover não visto, `StateCard` incompleto, `/activities` em memória, fluxo não percorrido no app. |
| Design System e WCAG (20%) | 6,5 | **8,0** | 1,60 | Contraste de UI corrigido e calculado, documento de DS existe, alvos no tema. Falta: espaçamento/fontes avulsos, catálogo de componentes, contraste de outros estados. |
| Testes de Usabilidade / Nielsen (25%) | 5,0 | **5,5** | 1,38 | Só +0,5: as correções fecham achados da heurística, mas **sem Think Aloud real** a evidência de uso é zero; sem ele o teto do critério é ≈ 6,5–7. |
| Arquitetura da Informação (15%) | 7,0 | **7,5** | 1,13 | Rótulos desambiguados e Dashboard coerente; GLOBAL sem ranking global e histórico ainda fragmentado. |
| Apresentação (10%) | 6,5 | **6,5** *(NÃO VERIFICADO)* | 0,65 | Não observável; mantida neutra. |
| **Nota ponderada estimada** | **6,4** | **7,1** | **7,10** | **+0,7**, quase todo vindo de telas (+0,24), DS (+0,30) e IA/Nielsen (+0,2). |

## C) O que ainda impede nota máxima (por impacto)

1. **Think Aloud com 2–3 usuários reais não foi executado.** Limita o critério de 25% a ≈ 6,5–7 mesmo com heurística impecável (≈ −0,6 a −1,0 na nota final). A matriz de iteração hoje tem problemas "de especialista", não de usuários.
2. **Apresentação (10%) não é observável**; qualquer nota é suposição.
3. **Estados Hover/Focus/ordem de teclado sem verificação** e sem testes dedicados (requisito explícito de Default/Hover/Focus).
4. **200% de fonte** só coberto em parte; Dashboard, Ranking, Perfil, Treinos e Registro sem teste.
5. **`StateCard` e tokens incompletos:** telas fora do padrão, `fontSize`/espaçamentos avulsos; sem catálogo visual do DS.
6. **Dados/rotas parciais:** `profileStatsProvider` vazio em falha da API, `/activities` em memória, ranking global real pendente.
7. Nada renderizado/validado em dispositivo nesta rodada (mobile, tema claro, teclado físico).

## D) 5 ações mais rentáveis

1. **Rodar o Think Aloud (2–3 pessoas, 3–4 tarefas) e preencher a matriz de iteração** com problemas e correções reais (+0,6 a +1,0).
2. **Gravar/capturar telas** (Default, Hover, Focus, erro, vazio, carregando) dos 5–10 fluxos-chave para a apresentação e para provar os estados (+0,2 a +0,3).
3. **Hanayama: testes de foco/Tab/Enter e de 200% nas telas restantes** (Dashboard, Ranking, Perfil, Treinos, Registro) (+0,1 a +0,2).
4. **Estender `StateCard` às telas restantes e trocar `fontSize`/espaçamentos avulsos por tokens**; página de catálogo de componentes no DS (+0,1 a +0,2).
5. **Fechar pendências visíveis:** estado de falha explícito para stats do Dashboard, persistência de `/activities`, ou rotular claramente o que é "em breve" (+0,1).
