# Avaliação independente — 2ª Avaliação (UX/UI, Design System, Usabilidade)

- **Data:** 2026-10-10 · **Commit avaliado:** `cb64a47` (branch `main`) · **Avaliador:** agente independente (somente leitura; nenhum código de produção ou teste foi alterado).
- **Legenda:** **VERIFICADO** = li o código, calculei ou rodei o teste (evidência citada). **NÃO VERIFICADO** = inferido ou não medido. Estado de implementação segue `AGENTS.md` (implementado / pendente / proposto).
- **Método e limites:** leitura de `lib/app/router/app_router.dart`, `lib/app/theme/app_theme.dart`, `lib/core/**`, Dashboard, login, onboarding (parcial), ranking, treinos, SDK Flutter (`C:\tools\flutter`); contrastes calculados com `python -I` (script no scratchpad, fórmula WCAG 2.x); `flutter test` de 7 arquivos → **34/34 passaram, incluindo o golden do Dashboard** (`app_flow_test`, `visual_quality_test`, `ranking_screen_test`, `achievements_navigation_test`, `onboarding_flow_test`, `friends_entrypoints_test`, `evolution_screen_test`). **Não** rodei emulador/`flutter run`, **não** vi o app renderizado no portal, **não** meço tamanhos reais de widgets em runtime e **não** fiz teste com usuários.

---

## A) Resumo executivo

| Critério (peso) | Nota 0–10 | Ponderada | Justificativa curta |
|---|---|---|---|
| Telas & Navegabilidade (30%) | **7,0** | 2,10 | ≥ 20 rotas reais, 5 abas, estados carregando/erro/vazio na maioria. Pesam contra: métricas fixas no Dashboard, fluxo de "plano de treino" morto, setas sem ação, sessão não retomada, splash sem acesso por teclado. |
| Design System & WCAG (20%) | **6,5** | 1,30 | Textos têm ótimo contraste e tokens existem; mas bordas/componentes de UI falham 3:1, há 1 texto < 4,5:1, não há documento de DS nem biblioteca de componentes formal, alvos podem encolher no desktop/web. |
| Testes de Usabilidade / Nielsen (25%) | **5,0** | 1,25 | Há iteração real (docs `A4/B5/C5-bugs`, validação Android, correções no log) mas **nenhum** relatório de heurísticas nem Think Aloud existia. Este documento supre a heurística; sem uso por pessoas reais o teto fica ~7. |
| Arquitetura da Informação (15%) | **7,0** | 1,05 | Barra inferior de 5 itens clara e Dashboard organizado; nomenclatura inconsistente ("Atributos"→Perfil, 3 "históricos", Ranking com 4 entradas, GLOBAL sem global). |
| Apresentação (10%) | **6,5** *(NÃO VERIFICADO)* | 0,65 | Não observável; estimativa neutra. Há decisões bem documentadas (ADRs, `docs/design/*`) para defender. |
| **Nota final estimada** | | **6,35 ≈ 6,4** | |

**O que mais pesa para melhorar (ordem de retorno):** (1) executar o Think Aloud (2–3 pessoas) e anexar a matriz de iteração — +1,0 a +1,5 ponto sobre os 25%; (2) corrigir contrastes de UI (bordas de campo/chip/switch/nav) e documentar o DS — +0,3 a +0,5; (3) eliminar dados fixos/fluxos mortos do Dashboard e Treinos — +0,3 a +0,5; (4) unificar nomenclatura/Ranking — +0,15.

---

## B) Matriz de conformidade e telas

### B.1 Requisitos

| Requisito | Situação | Evidência |
|---|---|---|
| 5–10 telas-chave interativas | **Atende** | Fluxo Splash→Login→Onboarding(8 etapas)→Dashboard→Registrar treino/Histórico/Ranking/Amigos/Chat/Conquistas/Perfil; `app_router.dart:33-117` (27 rotas). Fluxo completo exercitado só por testes de widget e testes de API; **não** percorri no app. |
| Transições funcionais entre telas | **Atende** | `go`/`push` coerentes no router; testes `achievements_navigation_test`, `friends_entrypoints_test`, `app_flow_test` passaram (VERIFICADO). |
| Estados de botão Default/Hover/Focus | **Atende parcialmente** | Default/Disabled definidos no tema (`app_theme.dart:201-211`). Hover/Focus/Pressed **não são customizados**: valem os overlays padrão do Material 3 (NÃO VERIFICADO visualmente). Campo tem foco explícito (borda dourada 2 px, `app_theme.dart:197`). Nenhum `Focus`/`FocusTraversalGroup`/`Shortcuts` em `lib` (grep). |
| Resposta a clique/toque | **Atende** | `onTap`/`onPressed` em todos os cartões do Dashboard (`dashboard_screen.dart:276-288`). Exceção: ver B.3. |
| Microinterações e feedback (carregando/sucesso/erro/vazio) | **Atende parcialmente** | Carregando: `CircularProgressIndicator`, `LinearProgressIndicator` no onboarding; erro com "TENTAR NOVAMENTE" (Dashboard, Ranking, Amigos); vazio com mensagem; sucesso por `SnackBar`. Lacunas na tabela B.2. Quase sem animação (apenas fade do splash `entry_screens.dart:28-36`); sem `liveRegion` exceto no diálogo de exclusão (`delete_account_dialog.dart:167`). |
| Tokens: paleta ≥ 4,5:1 | **Atende parcialmente** | Texto: 1 falha (4,34:1) — ver C.1. UI: várias bordas < 3:1. |
| Tipografia sem serifa | **Atende** | Barlow e Barlow Condensed (`app_theme.dart:34-37`, `pubspec.yaml:74-89`). Escala definida (64/44/28/22/17/16/15/12), mas com `TextStyle(fontSize: …)` avulsos em telas (7, 9, 11, 18, 26… — grep). |
| Grid/espaçamento padronizado | **Atende parcialmente** | `AppSpacing` 4/8/16/24/32 existe, mas telas usam 6, 10, 12, 14, 18, 20, 22, 26, 28, 30 (ex.: `dashboard_screen.dart`). |
| Botões ≥ 44×44 | **Atende parcialmente** | Tema impõe 48/54 (`app_theme.dart:202,213,222,237`), porém ver C.4 (desktop/web, chips, checkbox). |
| Campos com label visível | **Atende** | Todos os `TextField` observados usam `labelText` (login, cadastro); `hintText` só complementar (`access_screens.dart:226-233`). Label flutua e continua visível. |
| WCAG 2.0 / fonte 200% | **Atende parcialmente** | Testes de 200% em 8 arquivos (lista em C.6); **sem** teste para Login, Welcome, Dashboard, Ranking, Perfil, Treinos, Registro e Onboarding. |
| Relatório de usabilidade / Nielsen | **Atende parcialmente → Atende com este documento** | Seções D, F, G. Think Aloud real **não feito**. |
| Matriz de iteração | **Atende parcialmente** | Seção F (parte das correções vem de `DEVELOPMENT_LOG.md` e `docs/qa/*-bugs.md`). |

### B.2 Inventário das telas-chave

Legenda de estados: C = carregando · S = sucesso/confirmação · E = erro · V = vazio. ✔ presente · ✖ ausente · — não se aplica. Contagem por busca de padrões no arquivo + leitura; "NV" = não verifiquei a tela por inteiro.

| Rota | Tela / objetivo | C | S | E | V | Observação |
|---|---|---|---|---|---|---|
| `/` | Splash: toque entra | — | — | — | — | Só `GestureDetector`; sem foco/semântica (ver D). Sempre vai a `/login` |
| `/welcome` | Boas-vindas → `/onboarding` | — | — | — | — | Chega-se por logout do Perfil (`profile_screen.dart:272`) |
| `/login` | Login (usuário/e-mail + senha, Google) | ✔ (botão desabilita) | ✔ navega | ✔ SnackBar | — | `Column` + `Spacer` sem rolagem (risco a 200%/teclado, NV) |
| `/register` e `/onboarding` | Onboarding 8 etapas (barra "ETAPA n/8") | ✔ | ✔ | ✔ | — | E-mail/usuário com verificação em tempo real (`availability_field.dart`); PopScope/confirm de saída |
| `/home` | Dashboard | ✔ | — | ✔ retry | ✔ | Ver B.3 (métricas fixas) |
| `/workouts` | Treinos (rotinas, registrar, histórico) | ✔ | — | ✔ | ✔/✖ | "Rotinas sugeridas" vazia sem estado vazio |
| `/workouts/register` | Registrar treino/carga | ✖ visível | ✔ (salvar rotina) | ✔ | ✔ | Grupo muscular exigido antes de adicionar (mensagem clara) |
| `/workouts/history` | Histórico (filtro, paginação, editar, desfazer) | ✔ | ✔ Desfazer 6 s | ✔ retry | ✔ | A mais completa em estados |
| `/suggest-workout` | Sugestão do servidor | ✔ | — | ✔ retry | ✖ | |
| `/workouts/:planId` | Sessão de plano | — | ✔ | ✔ | — | **Praticamente inalcançável** (B.3) |
| `/ranking` | Ranking (GLOBAL/AMIGOS) | ✔ | — | ✔ retry | ✔ | GLOBAL = pontuação própria |
| `/friends`, `/chats`, `/chats/:id`, `/chats/new-group`, `/chats/:id/details`, `/friends/:id/progress` | Amigos, convites, chat, grupo, progresso do amigo | ✔ | ✔ | ✔ retry | ✔ | Polling 5 s; testes de 200% em chat e progresso |
| `/achievements` | Conquistas + checkpoints | ✔ | ✔ | ✔ retry | ✔ | Rota corrigida (log, linha 159) |
| `/profile` | Perfil/Atributos/estatísticas/excluir conta | ✔ | ✔ | ✔ | ✔ | |
| `/schedule`, `/evolution`, `/activities`, `/exercises` | Agenda, Evolução, Atividades, Exercícios | ✔ | ✔ | ✔ (activities sem retry) | ✔ | `/activities` usa repositório **em memória** (`activities_screen.dart:48`) |
| `/terms`, `/admin` | Termos 0.3, painel admin | ✔ | ✔ | ✔ | ✔ | `RegisterScreen` (`access_screens.dart:161`) **não está em nenhuma rota** (código morto) |

### B.3 Mapa de navegação

```
Splash(/) ──toque──► Login ──ok──► Dashboard (/home) ─┬ sem onboarding ──► Onboarding(8)
   │                  │  └ criar perfil ► /register(Onboarding)            └ admin ► /admin
   │                  └ Google
Barra inferior (MainShell): Início /home · Ranking /ranking · Amigos /friends · Treinos /workouts · Perfil /profile
Dashboard ► Notificações(sheet convites) · Treino do dia · Ver ranking · Explorar: Agenda, Ranking, Evolução, Atividades, Atributos(►/profile), Conquistas
Treinos ► Registrar / Registrar carga / Histórico / Rotinas (iniciar, renomear, excluir)
Amigos ► Chats ► Conversa / Novo grupo / Detalhes ; Amigo ► Progresso
Perfil ► Conquistas · Termos · Excluir conta · Sair ► /welcome
```
Profundidade máxima: 3 cliques (Início→Explorar→tela; Amigos→Chats→Conversa→Detalhes = 4).

**Achados de fluxo (todos VERIFICADOS por leitura de código):**
1. **Métricas fixas no Dashboard:** "0 dias em sequência", "0 treinos", "— evolução" são literais (`dashboard_screen.dart:174-188`), enquanto o Perfil calcula valores reais. Dado errado para quem já treinou. Também "BOM DIA." fixo (`:68`) independe da hora.
2. **Card "SEU PRIMEIRO TREINO" sempre aparece** sem rotina agendada: `getPlans()` devolve `const []` (`local_demo_repository.dart:35`) → o ramo "TREINO DO DIA/INICIAR TREINO" por plano e a rota `/workouts/:planId` ficam sem origem; a frase "Nenhum treino registrado ainda" é falsa para quem tem histórico.
3. **"Rotinas sugeridas — Quando disponíveis"** em Treinos renderiza lista vazia sem mensagem (`workouts_screens.dart:30-55`).
4. **Setas sem ação:** itens do histórico "Nesta sessão" em Treinos têm `trailing: arrow_forward` e nenhum `onTap` (`workouts_screens.dart:86-103`).
5. **Sessão não retomada:** token é guardado (`local_api.dart:12,28`), mas o Splash sempre vai a `/login` (`entry_screens.dart:35`); `app_flow_test.dart:35` confirma. Sem `redirect` no `GoRouter`: abrir `/home` direto sem sessão não leva ao login (NÃO VERIFICADO em execução).
6. **GLOBAL sem global:** a aba usa `_MineTab` (pontuação própria), sem posição global (`ranking_screen.dart:27-33,46`). O texto fixo "#1" foi removido (a auditoria do PDF, linha 18, está **desatualizada**).
7. **"IMAGEM PENDENTE"** (fonte 7) visível no catálogo de exercícios e no seletor (`exercises_screen.dart:154-160`, `workout_registration_screen.dart:565-577`). Não achei "em desenvolvimento"/"em breve" no código (grep).
8. **Splash sem teclado:** `GestureDetector` não é focável; usuário de teclado/leitor de tela na web fica preso (`entry_screens.dart:46-48`).
9. Ícone de histórico de atividades em memória: dados somem ao reiniciar e duplicam o conceito de histórico de treinos.

---

## C) Design System

### C.1 Contraste (WCAG, calculado com Python — fórmula de luminância relativa)

Meta: 4,5:1 texto normal; 3:1 texto grande e componentes de UI/estado. Valores completos reproduzíveis pelo script do scratchpad (`contrast.py`).

**Texto — passam:** bone/void 17,73 · bone/carbon 16,59 · bone/graphite 13,74 · corpo `BDBDB4`/void 10,59 · steel/void 7,89 · steel/carbon 7,38 · steel/graphite 6,11 · label de campo steel/ash 6,85 · ouro/void 9,52 · ouro/carbon 8,91 · ouro/ash 8,28 · botão primário void/ouro 9,52 · chip selecionado 9,52 · erro danger/void 7,96, /ash 6,91 · azul `cool`/carbon 8,39 · nav steel 7,65, ouro 9,24 · snackbar 17,73 · botão Google 14,47.

**Falhas:**

| # | Par | Razão | Meta | Onde |
|---|---|---|---|---|
| 1 | `#454949` sobre ouro `#D4AF37` | **4,34:1** | 4,5 | Texto de apoio do card "Treino do dia / Seu primeiro treino" (`dashboard_screen.dart:91,127`), 15 px |
| 2 | Texto desabilitado `#77776F` sobre `#242424` | 3,44:1 | 4,5 | `app_theme.dart:207` (WCAG isenta controles desabilitados; sugiro ≥ 4,5 mesmo assim) |
| 3 | `goldDeep #8A6D1B` como texto sobre void | 4,09:1 | 4,5 | Hoje só usado em bordas (4,09/3,82 ≥ 3 ✔); **não** usar como texto |
| 4 | Borda de campo `graphite #242424` sobre `ash #1A1A1A` | **1,12:1** | 3 | `app_theme.dart:194-195` — campo quase invisível sem foco |
| 5 | Borda de chip/card/segmented `graphite` sobre void | 1,29:1 | 3 | chip não selecionado (`:244`), segmented (`:276`), cards |
| 6 | Trilho do switch desligado `graphite` sobre void | 1,29:1 | 3 | `app_theme.dart:346` (polegar steel 6,11 ✔ ajuda) |
| 7 | Indicador da aba ativa (ouro 18 %) sobre `#0D0D0D` | 1,36:1 | 3 | `app_theme.dart:284` (ícone+rótulo dourados e preenchimento do ícone compensam: ✔ não depende só do indicador) |
| 8 | "IMAGEM PENDENTE" steel sobre bone, 7 px | 2,25:1 | 4,5 | placeholder temporário |
| 9 | Divisor/borda decorativa graphite | 1,2–1,3:1 | — | decorativo (isento) |
| 10 | Grade do radar steel 26 % | 1,51:1 | — | decorativo; rótulos do radar (9 px) passam em cor (7,89) mas são pequenos |

Resumo: **texto** — 1 falha real (#1) + 2 secundárias (#2 isento, #8 temporário). **Componentes de UI** — bordas dos campos, chips, segmented e switch reprovam 3:1; o estado selecionado (ouro) é bem distinguível, mas o estado **não selecionado/limite do campo** não. Sem teste de cor para daltonismo (NÃO VERIFICADO); cor do chip selecionado também muda o rótulo, o que ajuda.

### C.2 Tipografia
Sans-serif (Barlow) ✔. Escala em `textTheme` (`app_theme.dart:90-141`) com 8 níveis; Barlow Condensed em caixa alta nos títulos (legibilidade menor para parágrafos, mas não é usada neles). **Fontes ≤ 12 px:** `labelSmall` 12 (rótulos, todo em maiúsculas com espaçamento 1,1), 11 (datas do gráfico de evolução), 9 (rótulos do radar, `radar_chart.dart:81`), 7 (placeholder). Texto de 11–12 px e 9 px é pequeno para WCAG (não há mínimo na 2.0, mas é má prática). Estilos avulsos `TextStyle(fontSize: …)` fora do tema indicam escala não totalmente aplicada.

### C.3 Espaçamento / grid
Tokens `AppSpacing` (4/8/16/24/32) e `AppRadius` (8/14/22) ✔, usados em paddings de página (24). Telas usam muitos valores fora da grade de 4/8 (10, 14, 18, 22, 26, 30). Não há grid de colunas. Nota: **parcial**.

### C.4 Alvos de toque (mínimo 44×44)
- **Tema:** botões preenchido 54 de altura, contorno 54, texto 48, ícone 48, segmented 48, nav 68 (`app_theme.dart:202,213,222,237,257,285`) ✔.
- **Risco desktop/web (VERIFICADO no SDK):** o app não define `visualDensity` nem `materialTapTargetSize`; em Windows/macOS/Linux (inclui Chrome no desktop) o Flutter usa `VisualDensity.compact` e `shrinkWrap` (`C:\tools\flutter\packages\flutter\lib\src\material\theme_data.dart:405-412,3253-3256`). Efeito esperado: botões de 48 dp podem cair para ~40 dp e `Chip`/`Checkbox`/`Switch` perdem o preenchimento de alvo. **Medição em runtime: NÃO VERIFICADO.** Correção simples e barata: `visualDensity: VisualDensity.standard` e `materialTapTargetSize: MaterialTapTargetSize.padded` no `ThemeData`.
- **Chips** (`ChoiceChip` no onboarding, histórico, registro): altura padrão M3 32 dp; ok em mobile (alvo padded 48), risco no desktop. Chips de modalidade em `friend_progress_screen.dart:59` e Perfil já usam `padded`, mas **não são interativos** (só informativos).
- **`CheckboxListTile`** (onboarding, criar grupo): linha inteira clicável ✔.
- Botão Google 52×full ✔. Ícone do sino 48 ✔ (`dashboard_screen.dart:34`).
- Splash: área inteira ✔ (mas inacessível por teclado).

### C.5 Labels, estados e foco
- Labels: `labelText` em todos os campos ✔ (cuidado: label flutuante steel 6,85 ✔).
- Mensagens de erro: `errorBorder` danger + `errorText` nos validadores (`_emailValidator`, `_positive`) ✔. Login/cadastro usam `SnackBar` genérico em vez de erro no campo — menos associado (D.9).
- Estados no tema: **Default** ✔ · **Disabled** ✔ (`disabledBackgroundColor`/`Foreground`) · **Focus** só para campos e switch/segmented via padrão · **Hover/Pressed**: padrão Material (não customizado) — documentar no DS. Foco de teclado visível em botões: depende do overlay padrão (sutil sobre fundo escuro; NÃO VERIFICADO visualmente). Sugiro `focusColor`/outline explícito dourado.

### C.6 Fonte a 200%
Testes `TextScaler.linear(2.0)` existem em: Conquistas, Chat/Grupos, Evolução, Progresso do amigo, Diálogo de exclusão, Agenda, Histórico de treinos (`grep textScaler test` — VERIFICADO). **Sem teste e com risco** (NÃO VERIFICADO): Login (`Column` sem `ScrollView`, `access_screens.dart:46-143`), Welcome (`Expanded(FocusSilhouette)` + título 44 px), Splash (título 64 px), Dashboard, Ranking, Perfil, Treinos, Registro e Onboarding. `MetricTile` usa `FittedBox` (reduz, não quebra). O app não bloqueia o `textScaler` do sistema (`app.dart`) ✔ (respeita preferência).

### C.7 Biblioteca de componentes
`lib/core/widgets/` tem só `BrandMark`, `FocusSilhouette`, `SectionHeading`, `MetricTile`, `RadarChart` (`brand_widgets.dart`, `radar_chart.dart`). Cartões de erro/carregando/vazio são **reimplementados** por tela (`_ErrorCard` no Dashboard, `_Retry` no Ranking, `RetryCard` em Amigos, `_MessageCard` em Treinos) → inconsistência. Não existe documento de Design System/tokens (apenas `docs/design/historico.md` e `rotinas.md`). Hoje o "mini DS" é o tema + 5 widgets; **precisa de um `docs/design/design-system.md` e de `StateCard`/`AppEmptyState`/`AppErrorState` compartilhados** para pontuar bem.

---

## D) Avaliação heurística de Nielsen

Severidade: 0 não é problema · 1 cosmético · 2 menor · 3 maior · 4 catastrófico. Fluxos: Cadastro/onboarding (CO), Login (LG), Registrar treino (RT), Histórico (HI), Perfil/Ranking (PR), Amigos/Chat (AC), Conquistas (CQ).

| # | Heurística | Achado | Sev. | Evidência | Recomendação |
|---|---|---|---|---|---|
| 1 | Visibilidade do status | Positivo: "ETAPA n/8" + barra (CO), botão desabilita ao salvar (LG), badge de convites, "provisório" no ranking. **Negativo:** Dashboard mostra "0 treinos/0 dias" mesmo com histórico | 3 | `onboarding_screen.dart:316,327`; `dashboard_screen.dart:174-188` | Ligar métricas aos providers do Perfil (`profile_stats.dart`) ou ocultar o bloco |
| 1 | idem | Ações assíncronas sem anúncio a leitores de tela (só 1 `liveRegion`) | 2 | grep `liveRegion` | `SemanticsService.announce`/`liveRegion` em carregando/sucesso |
| 2 | Correspondência com o mundo real | Linguagem natural PT-BR; "carga total" explicada; mas aba **GLOBAL** não mostra ranking global; "Atributos" abre o Perfil | 3 | `ranking_screen.dart:27-33`; `dashboard_screen.dart:276` | Renomear aba para "MEU RANKING" ou implementar global; card "Atributos" → "Perfil e atributos" |
| 3 | Controle e liberdade | Desfazer em exclusão de treino/rotina (6 s/60 s) ✔; diálogo "Sair do cadastro?" ✔. **Falta** voltar no login/cadastro e logout leva a `/welcome` (diferente do splash→`/login`) | 2 | `workout_history_*`, `onboarding_screen.dart:690`; `profile_screen.dart:272` | Padronizar destino pós-logout (`/login`); botão voltar no login quando vier de cadastro |
| 4 | Consistência e padrões | Tema único ✔; 3 implementações de cartão de erro/retry; "Ranking" em 4 entradas; "Histórico" de 3 tipos; `ATRIBUTOS` vs `PERFIL` | 2 | `_ErrorCard`/`_Retry`/`RetryCard`/`_MessageCard` | Componente único; revisar nomenclatura (E) |
| 5 | Prevenção de erros | Verificação de e-mail/usuário em tempo real ✔; exclusão de conta exige senha ✔; grupo muscular exigido antes de exercício ✔. **Login:** valida só vazio; **cadastro** usa `int.parse` com captura de `FormatException` (genérica "Confira idade, altura e peso") — mas essa tela é código morto | 2 | `availability_field.dart`; `access_screens.dart:283-290` | Remover `RegisterScreen` morta; validar por campo no onboarding |
| 6 | Reconhecimento em vez de memorização | Rótulos + ícones nas abas ✔; filtros visíveis no histórico ✔; sessão não retomada obriga a digitar credenciais a cada abertura | 3 | `entry_screens.dart:35`; `app_flow_test.dart:35` | Verificar token no splash e ir a `/home` |
| 7 | Flexibilidade e eficiência | "Repetir último treino", rotinas salvas, Google Sign-In ✔; sem atalhos de teclado/web, sem `autofillHints`/`textInputAction` nos campos de login (grep: ausente) | 2 | `access_screens.dart:46-80` | `autofillHints`, `onSubmitted` → entrar; `Enter` no formulário |
| 8 | Estética e design minimalista | Visual coeso (arena escura + ouro); Dashboard com 7 blocos e 6 cartões "Explorar" redundantes (Ranking 3×) | 2 | `dashboard_screen.dart:266-290` | Reduzir "Explorar" a destinos que não estão na barra |
| 9 | Ajudar a reconhecer/recuperar erros | Mensagens sem detalhes técnicos ✔ (corrigido em A4b); retry nos blocos ✔; login/cadastro mostram erro só em SnackBar efêmero | 2 | `A4-bugs.md`; `access_screens.dart:101-123` | Exibir erro persistente abaixo do campo / `Semantics(liveRegion)` |
| 10 | Ajuda e documentação | Termos 0.3 acessíveis, textos de apoio e `helperText` ✔; sem ajuda contextual sobre ranking/pontuação além do aviso "provisório" | 1 | `terms_screen.dart`, `ranking_screen.dart` | Ícone "?" em Ranking explicando pesos 75/15/10 |
| A11y (transversal) | Splash inacessível por teclado; foco não customizado; fontes de 7–12 px; testes de 200% parciais | 3 | seções B.3 #8, C.2, C.6 | Itens da seção I |

---

## E) Arquitetura da Informação

- **Barra inferior (5 itens):** Início · Ranking · Amigos · Treinos · Perfil (`main_shell.dart:23-52`). Rótulos curtos, ícones outlined/filled, `alwaysShow` ✔. Conquistas **não** está na barra (decisão registrada no log, linha 55) e é alcançada via Dashboard ou Perfil — descobribilidade média.
- **Dashboard:** ordem lógica (saudação → treino do dia → progresso → ranking → explorar). Problemas: bloco de progresso fixo; 6 itens de "Explorar" com títulos longos em caixa alta; "Atributos" navega ao Perfil (promessa ≠ destino); "Ranking" aparece no botão **VER RANKING**, no cartão e em "RANKING ATUAL" além da aba.
- **Nomenclatura a unificar (achados):** (a) "Atributos" × "Perfil"; (b) três históricos — "Histórico de treinos" (persistido), "Histórico de atividades" (memória) e "Histórico de evolução"; (c) "Treinos" (aba) × "Agenda de treinos" × "Registrar treino/carga"; (d) "Rotinas" × "planos" × "sugestões"; (e) "Conquistas" × "Checkpoints".
- **Profundidade:** ≤ 3 níveis na maioria; chat chega a 4. Aceitável.
- **Nota AI: 7/10.**

---

## F) Matriz de iteração

| Problema identificado | Heurística/critério | Sev. | Correção aplicada | Status | Evidência |
|---|---|---|---|---|---|
| Rota `/achievements` inexistente (tela inalcançável) | H6/H1 (fluxo) | 4 | Rota criada; acesso por Perfil e Dashboard | **Corrigido** | `DEVELOPMENT_LOG.md:159`, `app_router.dart:92-95`, `achievements_navigation_test` ✔ |
| Texto fixo "#1 · Primeira pessoa cadastrada" no card de ranking | H1/H2 (dado falso) | 3 | "SEM PONTUAÇÃO · Registre um treino…" | **Corrigido** | log:159; `dashboard_screen.dart:236-247` |
| Saudação com nome fixo; "12 PONTOS" e meta fictícia nas Conquistas | H2/H1 | 3 | Removidos | **Corrigido** | `auditoria-pdf-telas.md:32-36` |
| Mensagem crua da API no onboarding (vazamento técnico) | H9 | 3 (S2) | Mensagem genérica + teste | **Corrigido** | `docs/qa/A4-bugs.md` |
| Falha de restauração removia rotina da lista | H3/H9 | 3 (S2) | Linha volta, lista recarrega | **Corrigido** | `docs/qa/B5-bugs.md` |
| PATCH de edição enviava campos não alterados | Integridade (C5) | 3 (S2) | PATCH parcial | **Corrigido** | `57590bf`; `C5-bugs.md` |
| Cadastro: e-mail/usuário duplicado sem mensagem específica | H9 | 3 | Erros específicos de conflito | **Corrigido** | `aabb2b4`, `e5f8e4e` |
| Disponibilidade de e-mail/usuário só após enviar | H5 | 2 | Verificação em tempo real | **Corrigido** | `availability_field.dart`, `field_availability_test` |
| Carga total ambígua (um lado vs total) | H2/H5 | 3 | Regra "carga total" no texto | **Parcial** (log:175 diz *em andamento*) | `total_load.dart`; `06d0699` |
| Redesign visual (arena + dourado, fontes embarcadas) | H4/H8, WCAG | 2 | Tema novo, Barlow | **Corrigido** | `06d0699`, `app_theme.dart` |
| Overflow a 200% de fonte em listas/diálogos | A11y | 3 | Layouts flexíveis + testes | **Parcial** — 8 telas testadas, 9 sem teste | `grep textScaler test` |
| Cópia do código de amigo ausente | H7 | 1 | Botão copiar | **Corrigido** | `auditoria-pdf-telas.md:36` |
| **ABERTO:** métricas do Dashboard fixas (0/0/—) e "BOM DIA" fixo | H1 | 3 | — | **Pendente** | `dashboard_screen.dart:68,174-188` |
| **ABERTO:** "SEU PRIMEIRO TREINO" mesmo com histórico; fluxo `/workouts/:planId` sem origem | H1/H2 | 3 | — | **Pendente** | `local_demo_repository.dart:35` |
| **ABERTO:** Sessão não retomada no splash | H6/H7 | 3 | — | **Pendente** | `entry_screens.dart:35` |
| **ABERTO:** Splash sem acesso por teclado/leitor | A11y | 3 | — | **Pendente** | `entry_screens.dart:46` |
| **ABERTO:** aba GLOBAL sem ranking global | H2 | 3 | — | **Pendente** (ranking global em backlog) | `ranking_screen.dart:46`; `BACKLOG.md:11` |
| **ABERTO:** bordas de campo/chip/switch < 3:1; `#454949` sobre ouro 4,34:1 | WCAG 1.4.3/1.4.11 | 3 | — | **Pendente** | seção C.1 |
| **ABERTO:** setas sem ação em "Histórico — Nesta sessão"; "Rotinas sugeridas" vazia sem estado vazio | H1/H4 | 2 | — | **Pendente** | `workouts_screens.dart:30-103` |
| **ABERTO:** histórico de atividades em memória | H1/H2 | 3 | — | **Pendente** | `activities_screen.dart:48` |
| **ABERTO:** `RegisterScreen` morta; destino pós-logout ≠ splash | H4 | 1 | — | **Pendente** | `access_screens.dart:161`; `profile_screen.dart:272` |
| **ABERTO:** "IMAGEM PENDENTE" visível; fontes 7–12 px | H8/WCAG | 2 | — | **Pendente** | `exercises_screen.dart:154` |
| **ABERTO:** `visualDensity`/tap target no desktop/web | WCAG alvo | 2 | — | **Pendente** (medir) | `theme_data.dart:405-412` |
| **ABERTO:** erros de login/cadastro só em SnackBar | H9 | 2 | — | **Pendente** | `access_screens.dart:101-123` |
| **ABERTO:** leitura do QR pela câmera; chat sem push/anexos/moderação | Funcional | 2 | — | **Pendente (declarado)** | `BACKLOG.md:11` |

---

## G) Protocolo Think Aloud (para a equipe aplicar)

> **Declaração:** **nenhum teste com usuários reais foi realizado por este avaliador.** A avaliação heurística (seção D) é a alternativa aceita pelo requisito ("Think Aloud com 2–3 usuários **OU** inspeção por Nielsen"). Recomenda-se **executar o Think Aloud** com 2–3 pessoas para reforçar a nota do critério de 25%, preenchendo a coluna "Correção aplicada" da seção F com problemas reais.

**Preparação:** 2–3 participantes que treinam (1 iniciante, 1 intermediário; idealmente 1 com fonte grande/celular antigo); app em Android ou Chrome; conta de teste limpa (`teste_…`), sem dados pessoais reais; consentimento verbal para gravar tela/áudio; 20–25 min por pessoa. Facilitador **não ajuda**; só pergunta "o que você esperava?".

**Roteiro de abertura (2 min):** "Estamos testando o app, não você. Fale em voz alta o que vê, pensa e espera. Não há resposta errada."

**Tarefas:**
1. **Criar conta** e concluir o onboarding (objetivo, medidas, questionários) — sucesso: chega ao Dashboard.
2. **Registrar um treino** de musculação com 2 exercícios e carga total (explicar carga total só se perguntar) — sucesso: treino salvo e visível no histórico.
3. **Encontrar e corrigir** o treino que acabou de registrar no histórico (editar duração; excluir e desfazer).
4. **Descobrir sua posição/estágio** no ranking e dizer o que significa "provisório".
5. **Adicionar um amigo** (código do facilitador), aceitar convite e **enviar uma mensagem**.
6. **Achar suas conquistas** e criar um checkpoint pessoal.

**Perguntas pós-tarefa:** "Foi fácil, médio ou difícil (1–5, SEQ)?" · "O que você esperava ver aqui?" · "O que não ficou claro?" · pós-teste: o que mais gostou/menos gostou; o texto era legível; nota SUS (10 itens) opcional.

**Métricas:** taxa de sucesso (concluiu sem ajuda), tempo por tarefa, nº de erros/cliques errados, nº de pedidos de ajuda, SEQ (1–7), SUS final, severidade (0–4) de cada problema.

**Formulário de registro (uma linha por observação):**

| Participante | Tarefa | Hora | Citação literal | Comportamento observado | Heurística | Sev. 0–4 | Sucesso (S/P/N) | Tempo | Correção proposta | Status |
|---|---|---|---|---|---|---|---|---|---|---|

Após os testes: priorizar por (frequência × severidade), aplicar correções e atualizar a seção F com "antes/depois".

---

## H) Apresentação — decisões de UX e perguntas prováveis

**Decisões para defender (com o porquê):**
1. **Tema escuro com dourado como único acento** — contexto de academia/baixa luz; dourado tem 9,5:1 sobre preto (calculado) e sinaliza ação principal; botão primário sempre dourado.
2. **Barra inferior com 5 destinos** — padrão mobile, alcance do polegar; Conquistas sai da barra para não passar de 5 (log, linha 55).
3. **Fontes sem serifa embarcadas (Barlow/Barlow Condensed)** — legibilidade, identidade esportiva, funciona offline.
4. **Alvos de 48–54 dp** — acima do mínimo pedido (44).
5. **Desfazer em vez de confirmar** (exclusão de treino/rotina) — reduz atrito e protege contra erro (H3/H5).
6. **Verificação de e-mail/usuário em tempo real** — previne erro antes do envio (H5).
7. **Mensagens de erro sem detalhe técnico** — segurança/privacidade e clareza (H9; `A4-bugs.md`).
8. **"Carga total" e ranking "provisório" explícitos** — honestidade dos dados; não prometer posição global que não existe.
9. **Estados de carregando/erro/vazio em quase todas as telas, com "TENTAR NOVAMENTE"** — H1/H9.
10. **Respeitar a escala de fonte do sistema e testar a 200%** em 8 telas — acessibilidade.

**Perguntas prováveis e respostas sugeridas:**
- *Como validaram o contraste?* "Calculamos a razão WCAG de todos os pares; texto principal 17:1; corrigimos/estamos corrigindo `#454949` sobre ouro (4,34) e as bordas de campo (1,1:1)." (Só diga "corrigimos" depois de aplicar.)
- *Por que a aba GLOBAL mostra só minha pontuação?* "O ranking oficial é calculado no servidor (ADR-019, proposto); o global é item de backlog; por isso rotulamos 'provisório' em vez de inventar posição."
- *Vocês testaram com usuários?* Responder conforme a realidade: se o Think Aloud for feito, apresentar a matriz; **não** afirmar testes não feitos. Hoje: avaliação heurística + testes automatizados (34/34 nos arquivos executados aqui) + validação Android registrada.
- *Qual a diferença entre Perfil e Atributos?* Hoje "Atributos" abre o Perfil; planejam renomear (seção E).
- *Como atende WCAG?* Parcialmente: contraste de texto ok, labels visíveis, 200% de fonte testado em 8 telas; pendentes: UI 3:1, foco de teclado no splash, documentação do DS.
- *Por que dados zerados no Dashboard?* Assumir como pendência conhecida (F) e mostrar a correção.

---

## I) Correções priorizadas (impacto na rubrica × esforço) — para o Maestro delegar ao Baki

Donos conforme `AGENTS.md`: tema/widgets → Retsu; telas/router → Baki; testes → Hanayama (por cartão).

| Prio | Correção | Arquivo(s) | Impacto | Esforço |
|---|---|---|---|---|
| 1 | **Dashboard "Seu progresso" com dados reais** (sequência, treinos, evolução) via `profile_stats`/providers; saudação por horário; texto do cartão dourado conforme histórico real | `dashboard_screen.dart:68,174-188,111-130` | Telas 30% + Nielsen H1 | M |
| 2 | **Contraste de UI:** borda de campo/chip/segmented/switch ≥ 3:1 (ex.: `#6B6B63` ou steel 50 %); `#454949`→`#2B2B2B` (≥ 4,5 sobre ouro) | `app_theme.dart:194-195,244,276,346`; `dashboard_screen.dart:91,127` | DS/WCAG 20% | P |
| 3 | **`visualDensity: standard` + `materialTapTargetSize: padded`** no `ThemeData` e teste de alvo 44 dp | `app_theme.dart` (+ teste por cartão) | WCAG alvos | P |
| 4 | **Splash:** retomar sessão (token → `/home`/`/onboarding`) e torná-lo focável/semântico (`InkWell`/`Semantics(button)`/`Shortcuts` Enter) | `entry_screens.dart:30-48`; considerar `redirect` no router | Telas + A11y + H6/H7 | M |
| 5 | **Documentar o DS** (`docs/design/design-system.md`: tokens, contrastes calculados, estados, alvos) e **componentes únicos** `StateCard` (erro/vazio/carregando) substituindo `_ErrorCard`/`_Retry`/`RetryCard`/`_MessageCard` | `lib/core/widgets/**` | DS 20% + Apresentação | M |
| 6 | **Executar Think Aloud** (seção G) e transpor para a matriz F | `docs/qa/` | Nielsen 25% (maior alavanca) | M (equipe) |
| 7 | **Nomenclatura:** aba "GLOBAL"→"MEU RANKING" (ou ranking global), "Atributos"→"Perfil e atributos", unificar "histórico", reduzir "Explorar" | `ranking_screen.dart`, `dashboard_screen.dart:253-290` | AI 15% | P |
| 8 | **Fluxos mortos/vazios:** estado vazio em "Rotinas sugeridas"; remover `trailing: arrow` sem ação ou criar `onTap`; decidir o destino de `/workouts/:planId`; migrar `/activities` para a API ou rotulá-la | `workouts_screens.dart:30-103`; `activities_screen.dart:48` | Telas 30% | M |
| 9 | **Login:** envolver em `SingleChildScrollView`, `autofillHints`, `textInputAction`/`onSubmitted`, erro persistente; remover `RegisterScreen` morta; destino de logout `/login` | `access_screens.dart`; `profile_screen.dart:272` | Telas + H5/H7/H9 | P |
| 10 | **Testes de 200%** para Login, Welcome, Dashboard, Ranking, Perfil, Treinos, Registro, Onboarding (cartão ao Hanayama) | `test/**` | WCAG, Apresentação | M |
| 11 | Foco de teclado visível (`focusColor`/outline dourado) e `liveRegion` para carregando/sucesso/erro | `app_theme.dart`, telas | WCAG/H1 | M |
| 12 | Aumentar fontes ≤ 12 px (labels 12→13/14, radar 9→11, datas 11→12) e remover "IMAGEM PENDENTE" | `app_theme.dart:135`, `radar_chart.dart:81`, `evolution_screen.dart:150`, `exercises_screen.dart:154` | DS | P |

**Legenda esforço:** P = pequeno (< 2 h), M = médio (meio dia).

---

## Limites desta avaliação
- Notas são estimativas; Apresentação e Think Aloud **não verificados**.
- Portal App LB e emulador **não usados**; nada foi visto renderizado nesta rodada, apenas código, SDK, cálculo de contraste e testes de widget.
- `docs/qa/auditoria-pdf-telas.md` (linha 18, "GLOBAL mostra #1 fixo") está desatualizado em relação ao código atual — atualizar pelo dono (Yuichiro).

---

## Reavaliação pós-correções — equipe Limit Breaker, 2026-10-10

Esta seção é da equipe e registra o estado do código após as correções. As notas, observações e seções anteriores permanecem como avaliação original; não há nova nota nem teste com usuários nesta atualização.

| Problema | Correção aplicada | Status |
|---|---|---|
| Dashboard com 0/0/— e “BOM DIA” fixos; primeiro treino mesmo com histórico | `dashboard_screen.dart` usa `profileStatsProvider` e `weeklyEvolutionProvider`, saudação por hora e mensagem condicionada ao histórico | **Corrigido em código**; `profileStatsProvider` ainda retorna vazio se a API falhar |
| Contornos de UI abaixo de 3:1 e texto escuro insuficiente sobre dourado | `app_theme.dart` usa `controlOutline #77776F` e texto `#2B2B2B`/preto; `docs/design/contrast_check.py` confirma pares listados ≥ 3:1 e ≥ 4,5:1, respectivamente | **Corrigido nos pares calculados**; demais estados renderizados aguardam QA |
| Alvos de toque pequenos | Tema configura `visualDensity: standard`, `materialTapTargetSize: padded`, mínimos de 48 × 48 e 54 dp nos controles especificados; meta de 44 px lógicos | **Corrigido no tema**; medição de outros alvos e plataformas com Hanayama |
| Splash sem retomada de sessão e sem ação acessível | `entry_screens.dart` usa `Semantics(button)`/`InkWell`; `session_destination.dart` verifica sessão e define destino | **Corrigido em código**; foco/ordem de teclado com Hanayama |
| Estados de carregamento, erro e vazio repetidos por tela | `StateCard` com `liveRegion` e retry integra Dashboard, Ranking e Treinos | **Corrigido nessas telas**; outros usos não auditados |
| Aba GLOBAL prometia posição global; “Atributos” e históricos ambíguos | Rótulos **MEU RANKING**, **PERFIL E ATRIBUTOS**, **EVOLUÇÃO DOS TREINOS**, **ATIVIDADES LOCAIS** e **INICIAR TREINO LIVRE** em `ranking_screen.dart`/`dashboard_screen.dart` | **Corrigido nos rótulos**; ranking global real continua pendente |
| Login sem Enter e erro apenas transitório | `access_screens.dart` usa `SingleChildScrollView`, autofill, `onSubmitted` na senha e mensagem de erro persistente | **Corrigido em código** |
| Fontes de 7–12 px e “IMAGEM PENDENTE” | Radar usa 11 px; data de evolução 12 px; `exercises_screen.dart` e `workout_registration_screen.dart` exibem ícone com descrição semântica | **Corrigido nesses pontos**; escala a 200% aguarda Hanayama |
| Rota `/workouts/:planId` considerada sem origem | Dashboard e lista de Treinos ainda navegam para ela; a rota permanece em `app_router.dart` | **Preservada por uso ativo** |
| `/activities` em memória | Tela informa que registros podem sumir ao reiniciar; provider continua local | **Pendente** persistência |
| Think Aloud e cobertura de foco/200% | Protocolo original permanece; equipe deve testar com 2–3 usuários reais; Hanayama cobre foco/ordem de teclado e texto a 200% | **Pendente**, sem usuários reais ou nova medição nesta revisão |
