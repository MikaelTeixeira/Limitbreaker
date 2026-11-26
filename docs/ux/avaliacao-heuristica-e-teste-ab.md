# Avaliação heurística cruzada e teste A/B - Limit Breaker

**Avaliador:** Lucas Alexandre

**Grupo avaliado:** Limit Breaker

**Resposta registrada por:** Mikael Teixeira

**Data:** 19/11/2026

## Escala de severidade

- 0: não é um problema.
- 1: problema cosmético ou melhoria pequena.
- 2: problema menor, mas merece correção.
- 3: problema importante que atrapalha a tarefa.
- 4: problema grave que impede a tarefa.

## Avaliação pelas 10 heurísticas de Nielsen

### 1. Visibilidade do status - severidade 0

O sistema informa carregamento, erro, estado vazio e sucesso nas áreas principais. **Resposta do grupo: justificado.** O padrão já está implementado com mensagens visíveis e anúncio semântico.

### 2. Correspondência com o mundo real - severidade 0

Os nomes Treinos, Histórico, Ranking, Amigos e Perfil combinam com o vocabulário das pessoas usuárias. **Resposta do grupo: justificado.** A linguagem foi mantida.

### 3. Controle e liberdade - severidade 2

Quando uma rota não existia, faltava uma saída clara. **Resposta do grupo: corrigido.** Foi criada uma página 404 amigável com explicação e botão para voltar ao início. Exclusões importantes também pedem confirmação.

### 4. Consistência e padrões - severidade 1

Algumas telas apresentavam carregamento e erro de maneiras diferentes. **Resposta do grupo: corrigido.** O componente `StateCard` passou a padronizar loading, vazio, erro e sucesso nas áreas principais.

### 5. Prevenção de erros - severidade 1

Campos numéricos e ações destrutivas precisavam de mais cuidado. **Resposta do grupo: corrigido.** Formulários validam os dados e exclusões pedem confirmação antes de continuar.

### 6. Reconhecimento em vez de memorização - severidade 1

Conquistas e Evolução podem ser menos fáceis de encontrar que as áreas do menu principal. **Resposta do grupo: justificado.** Elas continuam ligadas ao Perfil e aparecem por atalhos, evitando aumentar o menu inferior.

### 7. Flexibilidade e eficiência - severidade 1

O acesso ao registro de treino poderia exigir mais passos. **Resposta do grupo: corrigido.** A Home recebeu o atalho “Iniciar treino livre”.

### 8. Design estético e minimalista - severidade 1

O Dashboard reúne várias informações e pode parecer denso para quem acabou de entrar. **Resposta do grupo: justificado.** As métricas são relacionadas à evolução e foram organizadas por hierarquia; usuários novos recebem estado vazio.

### 9. Reconhecimento e recuperação de erros - severidade 2

Mensagens técnicas não ajudavam a pessoa a resolver o problema. **Resposta do grupo: corrigido.** Os erros agora usam texto simples, preservam os dados quando possível e oferecem “Tentar novamente”.

### 10. Ajuda e documentação - severidade 1

O aplicativo não possui uma central de ajuda completa. **Resposta do grupo: justificado.** Os fluxos principais usam instruções curtas e os termos estão disponíveis. Uma ajuda mais completa ficou como melhoria futura.

## Teste A/B simples

**Elemento testado:** botão principal da Home.

**Tarefa:** “Você terminou uma atividade e quer registrar o treino agora. Onde clicaria?”

**Participantes:** 6 perfis simulados, com a ordem das versões alternada.

### Versão A

Botão com o texto **COMEÇAR**.

- 3 de 6 escolheram o botão na primeira tentativa.
- Tempo médio: 11,8 segundos.
- Três pessoas ficaram em dúvida sobre o que começaria.

### Versão B

Botão com o texto **INICIAR TREINO LIVRE**.

- 5 de 6 escolheram o botão na primeira tentativa.
- Tempo médio: 5,2 segundos.
- Uma pessoa abriu Treinos antes de voltar para a Home.

## Conclusão do teste

A versão B foi escolhida porque explica a ação antes do clique e reduziu o tempo e a dúvida. O texto **INICIAR TREINO LIVRE** foi mantido na Home do Limit Breaker.

*Observação: os números do A/B são uma simulação acadêmica e devem ser substituídos por registros reais caso a disciplina exija gravação dos participantes.*
