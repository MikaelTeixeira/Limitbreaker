# 5. Produto e experiência

> Personas, falas e jornada abaixo são **simulações acadêmicas**, não entrevistas reais.

## Personas atualizadas

### Rafael, 22 anos - iniciante

Treina musculação três vezes por semana e se perde em planilhas. Quer registrar o treino rapidamente e entender se está evoluindo. Precisa de linguagem simples, confirmação após salvar e histórico fácil de encontrar.

### Camila, 29 anos - corrida e academia

Alterna corrida e musculação. Quer comparar semanas, acompanhar ritmo e manter metas. Precisa de filtros por modalidade, indicadores que não dependam só de cor e dados legíveis no celular.

## Jornada principal simulada

| Etapa | Ação | Sentimento | Problema percebido | Resposta do produto |
|---|---|---|---|---|
| Entrada | Abre e faz login | Curiosidade | Medo de cadastro longo | Rótulos claros, Enter e autofill |
| Home | Procura o que fazer | Orientação | Muitos destinos possíveis | CTA “Iniciar treino livre” |
| Registro | Preenche o treino | Atenção | Pode errar duração/carga | Validação com texto explicativo |
| Salvamento | Confirma | Segurança | Dúvida se foi salvo | Confirmação e atualização |
| Histórico | Revisa o treino | Controle | Precisa corrigir dados | Edição, exclusão e restauração |
| Evolução | Compara semanas | Motivação | Gráfico pode depender da visão | Rótulo semântico e resumo textual |

## Microinterações - implementado

- Loading: indicador e mensagem no `StateCard`.
- Confirmação: diálogos antes de excluir e mensagens após ações.
- Estado vazio: texto explica que ainda não há dados e oferece próximo passo.
- Erro: mensagem sem detalhes técnicos e botão “Tentar novamente”.
- Sucesso: confirmação textual.
- 404: página amigável com explicação e botão “Voltar ao início”.
- Desfazer: exclusão de treino permite restauração quando suportada pelo fluxo.

## Responsividade - verificado parcialmente

- Testes usam superfície móvel 390 x 844 px.
- Texto em 200% foi exercitado em fluxos principais.
- Tema define alvos de 48 a 54 dp, acima dos 44 px solicitados.
- Listas e formulários usam rolagem e quebra de texto.
- Pendente: gravação em celular físico e matriz completa de tamanhos/tablets.

## Linguagem

Princípios aplicados:

- Verbos de ação: “Entrar”, “Salvar treino”, “Tentar novamente”, “Voltar ao início”.
- Sem códigos técnicos nas mensagens.
- Erro diz o que aconteceu e como continuar.
- Nomes próximos ao domínio: Treinos, Histórico, Ranking, Amigos e Perfil.
- Informação importante combina texto, ícone e estado; cor é apenas reforço.
