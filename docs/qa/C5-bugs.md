# C5 — bugs do histórico de treinos

**Versão/commit:** `8b0a0c8`. **Ambiente:** Flutter widget tests em Windows, sem aparelho físico, rede ou PII. **Evidência:** `test/features/workouts/workout_history_test.dart`, fixtures e marcador sintéticos. `dart format test` e `flutter analyze --no-pub` sem pendências; `flutter test --reporter=compact`: **66/68 aprovados**, com as duas falhas abaixo. **Parecer:** BARRAR. **Abertos:** S1: 0; S2: 2; S3: 0; S4: 0.

## S2 — PATCH da edição envia campos que não foram alterados

- **Passos:** 1. Abrir `historyItem_newer` e `historyEditButton`. 2. Alterar somente `historyDurationField` de 1200 para 1300. 3. Salvar e inspecionar o corpo do PATCH interceptado por `http.MockClient`.
- **Esperado:** corpo parcial `{"durationSeconds":1300}`.
- **Obtido:** corpo inclui `category`, `performedAt`, `distanceMeters: null` e toda a lista `exercises` com séries, além de `durationSeconds`. Isso pode sobrescrever uma alteração concorrente de campos não editados.
- **Evidência redigida:** teste `PATCH da edição de um campo envia JSON parcial via MockClient` falha ao comparar o JSON. Nenhum dado pessoal ou resposta de saúde foi usado.
- **Severidade:** S2, risco de perda silenciosa de alterações concorrentes.
- **Dono sugerido:** Baki (`lib/features/workouts/presentation/workout_history_edit.dart`); Yujiro e Jack consultados sobre contrato PATCH e conflitos.

## S2 — falha no restore remove novamente a linha do histórico

- **Passos:** 1. Abrir `historyItem_newer` e excluir. 2. Acionar `historyUndoDeleteButton`. 3. Simular `LocalApiException` no restore; a recarga ainda retorna o item como excluído.
- **Esperado:** repor a linha na posição original e recarregar, com mensagem fixa e sem exceção de controlador descartado, conforme cartão C5.
- **Obtido:** `historyItem_newer` desaparece após a recarga. A mensagem não expõe o marcador sintético e não houve exceção de controlador.
- **Evidência redigida:** teste `falhas de exclusão e restore reconciliam linha sem marcador` falha na busca da linha. O caminho `_restore` desoculta e recarrega, mas a resposta sem o item substitui a lista.
- **Severidade:** S2, o treino continua aparentemente perdido após tentar desfazer.
- **Dono sugerido:** Baki (`lib/features/workouts/presentation/workout_history_screen.dart`, `application/history_provider.dart`); Jack consultado sobre resultado do restore.

## Reverificação (Maestro)

- **Corrigidos após o commit 8b0a0c8:** PATCH parcial (envia só campos alterados) e falha de restore (linha volta, texto fixo e ação "Tentar novamente", sem recarga por cima). Corrigidos por Baki, `flutter test` 68/68, `flutter analyze --no-pub` limpo.
- **Ajuste de teste:** `cardio edita pace e recalcula distância antes de salvar` esperava `durationSeconds` no PATCH, expectativa anterior à regra parcial; agora exige que só `distanceMeters` seja enviado (mais estrito). Feito pelo Maestro, não pela QA; Hanayama deve revisar na próxima rodada.
- **Parecer:** S1: 0 · S2: 0 abertos · S3: 0 · S4: 0. Liberado pelo Maestro com revisão independente da QA pendente.
