# B5 — bugs das rotinas salvas e repetição do treino

**Versão/commit:** `6924f54` (Bloco B), com correções B5b ainda não commitadas. **Ambiente:** testes de widget Flutter em Windows, sem aparelho físico, rede ou dados pessoais. **Evidência:** `test/features/workouts/routine_flow_test.dart`, com fixtures e marcador sintéticos. B5b: `dart format test` e `flutter analyze --no-pub` sem pendências; `flutter test --reporter=compact`: **46/46 aprovados**. **Parecer QA: LIBERAR.** Abertos: **S1: 0; S2: 0; S3: 0; S4: 0**.

## S2 — Falha no restore mantém a rotina excluída da lista

- **Estado B5b:** corrigido e reverificado em 2026-10-07. Na falha de restore, a linha volta e a lista é recarregada; o teste de regressão passou.
- **Passos:** 1. Carregar uma rotina salva. 2. Abrir `routineMenu_rotina-1` e escolher **Excluir rotina**. 3. Tocar em **Desfazer** e simular falha de `restoreRoutine`.
- **Esperado:** a linha volta à posição original e aparece uma mensagem curta de falha, sem conteúdo da exceção.
- **Obtido antes da correção:** a mensagem **Não foi possível restaurar a rotina. Tente novamente.** aparecia, mas a linha continuava oculta; `startRoutine_rotina-1` não era encontrado. O marcador reservado não aparecia.
- **Evidência redigida:** antes da correção, o teste `falha no restore repõe a linha e informa sem marcador` falhava na verificação da linha. `_restore` em `routine_home_section.dart` removia o ID de `_hidden` somente no caminho de sucesso. Em B5b, o mesmo teste passou.
- **Severidade:** S2, perda aparente da rotina após tentar desfazer; não há nova ação de restauração visível.
- **Dono sugerido:** Baki (`lib/features/workouts/presentation/routine_home_section.dart`), com Jack consultado sobre a semântica do endpoint de restore.

## S2 — Renomear rotina com nome duplicado quebra o diálogo antes de mostrar o texto fixo

- **Estado B5b:** corrigido e reverificado em 2026-10-07. O teste de regressão passou com o texto fixo e sem exceção de controlador descartado.
- **Passos:** 1. Abrir `routineMenu_rotina-1` e escolher **Renomear**. 2. Informar `Nome Duplicado`. 3. Confirmar e simular `LocalApiException` com código `routine_name_taken` (409) e marcador sintético.
- **Esperado:** mostrar **Você já tem uma rotina com esse nome. Escolha outro nome.** sem o marcador, preservando o fluxo editável.
- **Obtido antes da correção:** o teste registrava `A TextEditingController was used after being disposed` durante a saída do diálogo; o texto fixo não aparecia. Havia exceções secundárias do framework após essa falha.
- **Evidência redigida:** antes da correção, o teste `renomear com 409 mostra texto fixo sem marcador` falhava. `_rename` em `routine_home_section.dart` descartava o controlador logo após `showDialog`, antes do fim da transição de saída. Em B5b, o mesmo teste passou.
- **Severidade:** S2, ação comum de correção de nome interrompe a tela e impede feedback recuperável.
- **Dono sugerido:** Baki (`lib/features/workouts/presentation/routine_home_section.dart`).

## Cobertura sem bug observado

Repetição com ordem, séries e cargas editáveis; `404 workout_not_found` como vazio; salvamento após conclusão; início de rotina; exclusão e restore bem-sucedidos; falha de exclusão; carregamento, vazio, erro e nova tentativa; mensagens genéricas com marcador sintético; hierarquia de Treinos; JSON de `POST /workouts` com séries individuais via `http.MockClient`. Nenhuma requisição de rede real foi feita.
