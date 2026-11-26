# 6. Portfólio, changelog e apresentação

## História do projeto

O Limit Breaker nasceu para substituir anotações soltas de treino por um aplicativo que registra atividades, mostra evolução e aproxima pessoas com objetivos parecidos. A 2ª avaliação apontou problemas de contraste, hierarquia, feedback, acessibilidade e comprovação dos testes.

A solução foi organizar o tema, medir contrastes, aumentar alvos de toque, melhorar rótulos, criar estados de loading/erro/vazio/sucesso, testar texto em 200%, reforçar semântica e adicionar uma página 404. A arquitetura da informação foi revisada por card sorting e tree testing simulados neste portfólio. A validação automática foi repetida no Lighthouse e complementada por testes Flutter.

Resultado técnico em 19/11/2026: Lighthouse 100/100 antes e depois na tela inicial; 9 pares de contraste aprovados; 59 testes direcionados aprovados; 355 testes gerais aprovados na rodada anterior, com 11 integrações puladas por dependerem da API local.

## Changelog desde a 2ª avaliação

- Dashboard passou a usar dados derivados dos treinos e estados vazios honestos.
- Contrastes foram calculados e documentados.
- Botões e controles passaram a ter 48 a 54 dp.
- Splash recebeu ação semântica e navegação por teclado.
- Login recebeu autofill, Enter e erro persistente anunciado.
- `StateCard` unificou loading, erro, vazio e sucesso em áreas principais.
- Rótulos técnicos ou vagos foram substituídos por linguagem de tarefa.
- Testes de texto em 200% foram ampliados.
- Histórico passou a cobrir edição, confirmação, erro e restauração.
- Página 404 amigável foi adicionada.
- Conflitos de integração, onboarding, detalhe de treino e unidade de recorde foram corrigidos.

## O que ainda precisa ser anexado

- Vídeo de uma pessoa usando NVDA sem olhar a tela.
- Fotos ou gravação de card sorting e tree testing reais.
- Captura do plugin de daltonismo aplicado às telas completas.
- Link do Figma mostrando componentes e instâncias.

## Perguntas para apresentação

- **Lucas Alexandre:** qual correção de acessibilidade teve maior impacto e como foi verificada?
- **Mikael Teixeira:** como o card sorting e o tree testing mudaram ou confirmaram a navegação do Limit Breaker?
