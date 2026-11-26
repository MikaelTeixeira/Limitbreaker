# 2. Acessibilidade mais a fundo - WCAG

## Resumo

O Limit Breaker possui uma boa base de acessibilidade: contraste medido, semântica em componentes importantes, mensagens de erro textuais, controles de 48 a 54 dp e testes automatizados com texto em 200%. A auditoria não representa conformidade WCAG integral, porque leitor de tela e inspeções manuais ainda precisam ser executados em um dispositivo real.

## Lighthouse antes e depois - verificado

Ferramenta: Lighthouse 13.6.0, categoria Accessibility, Chrome Headless, Flutter Web.

- **Antes:** commit `f73a028`, usado como base histórica da 2ª avaliação. Resultado: **100/100**, 0 falhas automáticas e 10 verificações manuais.
- **Depois:** estado corrigido do workspace em 19/11/2026. Resultado: **100/100**, 0 falhas automáticas e 10 verificações manuais.
- Evidências: `evidence/lighthouse-before.report.html`, `evidence/lighthouse-before.report.json`, `evidence/lighthouse-after.report.html` e `evidence/lighthouse-after.report.json`.

O resultado ficou igual porque o Lighthouse analisa principalmente a tela inicial e não percorre sozinho o canvas e os fluxos internos do Flutter. Por isso, o relatório é complementado pelos testes abaixo e não é apresentado como prova única.

## Contraste - verificado

O script `docs/design/contrast_check.py` verificou 9 pares. Todos os pares documentados passaram:

| Par | Resultado |
|---|---:|
| Texto principal `#F4F1E8` / `#080808` | 17,73:1 |
| Texto secundário `#A3A39B` / `#121212` | 7,38:1 |
| Texto preto / dourado `#080808` / `#D4AF37` | 9,52:1 |
| Apoio `#2B2B2B` / dourado | 6,73:1 |
| Controles `#77776F` / superfícies escuras | 3,86:1 a 4,44:1 |
| Indicador dourado / navegação `#0D0D0D` | 9,24:1 |

## Zoom e texto em 200% - verificado

Em 19/11/2026 foram executados testes de escala 200% em 390 x 844 px. Login, boas-vindas, onboarding, ranking, perfil, histórico e edição de treino permaneceram navegáveis sem overflow. O conjunto direcionado de acessibilidade e UX terminou com **59 testes aprovados e nenhuma falha**.

## Formulários acessíveis - verificado no código

- Login usa `labelText`, autofill, envio por Enter e erro persistente em região semântica viva.
- Onboarding usa rótulos ligados ao campo pela `InputDecoration` e mensagens específicas.
- Erros não dependem somente da cor: apresentam texto explicando o problema.
- Estados de carregamento, erro, vazio e sucesso usam `StateCard` com `Semantics.liveRegion`.
- Ações principais usam alvos mínimos de 48 ou 54 dp, acima dos 44 px solicitados.

## Leitor de tela - estudo simulado e roteiro pendente

O NVDA não está instalado no ambiente usado nesta entrega. Portanto, não afirmamos que um teste real aconteceu.

**Tarefa simulada:** abrir o aplicativo, chegar ao login, preencher usuário e senha, enviar e compreender uma mensagem de erro.

**Sequência esperada:**

1. “Limit Breaker. Toque para continuar. Botão”.
2. Foco em “Nome de usuário ou e-mail. Campo de edição”.
3. Foco em “Senha. Campo protegido”.
4. Foco em “Entrar. Botão”.
5. Após erro, anúncio da mensagem textual e permanência dos campos para correção.

**Protocolo real a gravar:** NVDA com tela coberta; usar apenas Tab, Shift+Tab, Enter e digitação; registrar áudio ou vídeo; anotar ordem do foco, rótulos, anúncio do erro e conclusão sem ajuda visual.

## Daltonismo - simulação de paleta

Simulação aproximada aplicada aos tokens principais; não substitui plugin clínico ou teste com pessoas.

| Token | Original | Protanopia | Deuteranopia | Tritanopia |
|---|---|---|---|---|
| Gold | `#D4AF37` | `#C4C454` | `#C6C95B` | `#D26B70` |
| Danger | `#FF7A7F` | `#C5C47E` | `#CDD77E` | `#F87D7D` |
| Cool | `#7FB2E5` | `#9596D9` | `#928ED6` | `#82CFCD` |
| Bone | `#F4F1E8` | `#F3F3EA` | `#F3F3EB` | `#F4ECEC` |

A informação não depende apenas da cor: erros têm texto e ícone, estado vazio tem mensagem, carregamento tem indicador e rótulo, sucesso tem confirmação textual e a navegação combina ícone com nome.

## Situação

- **Implementado/verificado:** Lighthouse, contraste, testes em 200%, labels, mensagens, semântica e alvos de toque.
- **Pendente:** vídeo do NVDA e captura de plugin de daltonismo sobre telas completas.
