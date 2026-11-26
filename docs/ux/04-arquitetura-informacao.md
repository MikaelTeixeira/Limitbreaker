# 4. Arquitetura da Informação

> Os resultados com usuários desta seção são **simulados para fins acadêmicos**. Eles servem como exemplo de entrega e devem ser substituídos por fotos, nomes autorizados ou gravação de uma sessão real.

## Card sorting fechado - estudo simulado

Foram simulados 5 participantes e 18 cartões. Categorias: Início, Ranking, Amigos, Treinos e Perfil.

Principais resultados:

- Registrar treino foi colocado em **Treinos** por 5/5.
- Histórico de treino foi colocado em **Treinos** por 4/5 e em **Início** por 1/5.
- Conquistas foi associado a **Perfil** por 3/5 e a **Ranking** por 2/5.
- Evolução foi associada a **Início** por 3/5 e **Perfil** por 2/5.
- Convites e conversas foram colocados em **Amigos** por 5/5.

Decisão simulada: manter as cinco áreas principais; deixar Histórico dentro de Treinos; criar atalhos para Evolução e Conquistas na Home/Perfil; manter chat e convites dentro de Amigos.

## Mapa do site

```mermaid
flowchart TD
  A[Splash] --> B[Boas-vindas]
  B --> C[Login]
  B --> D[Cadastro e onboarding]
  C --> E[Home]
  D --> E
  E --> F[Ranking]
  E --> G[Amigos]
  E --> H[Treinos]
  E --> I[Perfil]
  H --> H1[Registrar treino]
  H --> H2[Sugestão]
  H --> H3[Histórico]
  H3 --> H4[Detalhe e edição]
  G --> G1[Convites]
  G --> G2[Progresso de amigo]
  G --> G3[Conversas e grupos]
  I --> I1[Evolução]
  I --> I2[Conquistas]
  I --> I3[Agenda]
  I --> I4[Termos e conta]
```

## Fluxo da tarefa principal

```mermaid
flowchart LR
  A[Home] --> B[Iniciar treino livre]
  B --> C[Escolher modalidade]
  C --> D[Preencher duração e dados]
  D --> E{Dados válidos?}
  E -- Não --> F[Erro explica como corrigir]
  F --> D
  E -- Sim --> G[Salvar]
  G --> H[Confirmação]
  H --> I[Histórico atualizado]
```

## Tree testing - estudo simulado

Pergunta principal: “onde você clicaria para encontrar X?”.

| Tarefa | Caminho esperado | Resultado simulado |
|---|---|---:|
| Iniciar treino livre | Início > Iniciar treino livre | 5/5 |
| Ver treino antigo | Treinos > Histórico | 4/5 |
| Adicionar amigo | Amigos > Adicionar | 4/5 |
| Ver conquistas | Perfil > Conquistas | 3/5 |
| Alterar dados pessoais | Perfil > Editar | 5/5 |

Conclusão simulada: a estrutura principal é compreensível. Conquistas e Evolução precisam de atalhos mais visíveis; Histórico deve continuar dentro de Treinos e também pode aparecer na Home quando houver atividade recente.
