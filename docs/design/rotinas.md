# B3 · Rotinas salvas e repetir último treino

**Estado:** especificação de UX para o protótipo Android; nenhuma tela ou fluxo deste documento está implementado. Escopo: musculação, API Dart e PostgreSQL local. Rotinas sugeridas já exibidas em `WorkoutsScreen` são uma origem distinta das rotinas salvas pela pessoa.

## Objetivo e hierarquia

Modo de uso: **operar** durante a preparação do treino, com leitura rápida e mãos ocupadas. Na área **Treinos**, a primeira ação é **Repetir último treino**, em faixa única de largura total logo abaixo do título, antes de **Minhas rotinas**. Ela só aparece habilitada quando existe uma sessão de musculação concluída e recuperável. Abaixo: título **Minhas rotinas**, lista de rotinas salvas, depois **Rotinas sugeridas**, **Registrar treino** e **Histórico**. A lista não deve esconder o atalho de repetição nem usar carrossel horizontal. Ações da tela inicial podem apontar para a mesma área Treinos, mas a posição canônica do atalho é ali.

Cada linha da lista mostra nome, quantidade de exercícios e uma prévia curta de grupos musculares; **Iniciar treino** é a ação principal da linha, com nome da rotina no rótulo acessível. Menu de mais opções abriga **Renomear** e **Excluir rotina**. Rotinas salvas e sugeridas têm títulos e estados separados para evitar que uma sugestão pareça um item pessoal. Listas longas rolam verticalmente. No telefone estreito ou com fonte ampliada, informações quebram linha, e as ações vão para uma linha própria; nada depende de truncar o nome para descobrir a ação.

## Fluxos propostos

1. **Repetir em um toque:** tocar **Repetir último treino** inicia uma nova sessão de musculação a partir da sessão concluída mais recente, já com exercícios na mesma ordem, séries, repetições e cargas preenchidas. A ação não abre uma tela de confirmação; uma indicação de carregamento no próprio controle evita toques duplicados. A pessoa chega diretamente ao registro da nova sessão e pode editar a carga de cada série antes de concluir. Nunca altera o treino anterior. Se o carregamento ou a criação falhar, permanece em Treinos com **Tentar novamente** e sem sessão parcial. Treinos de corrida, ciclismo e natação não contam como “último treino” neste atalho.
2. **Salvar ao concluir:** depois que a gravação do treino de musculação for confirmada, o resumo de conclusão mostra **Salvar como rotina** como ação secundária visível, sem bloquear **Concluir** ou a saída. Tocar abre um campo **Nome da rotina**, sugerindo um nome editável baseado no treino (por exemplo, “Peito e ombros”). **Salvar rotina** cria uma cópia da sequência de exercícios, séries, repetições e cargas executadas; **Agora não** preserva apenas o treino concluído. Mostrar confirmação no próprio resumo. Erro ao salvar mantém o resumo e o nome digitado para nova tentativa; não grava outra sessão de treino. Se já existir nome igual, pedir nome diferente sem descartar o preenchimento.
3. **Iniciar da rotina:** tocar **Iniciar treino** na linha cria uma nova sessão independente com os dados da rotina preenchidos. A carga aparece como referência editável em cada série, nunca como valor imposto. Alterações na sessão não editam a rotina; salvar novamente como rotina é uma escolha explícita ao concluir. Durante a criação, desabilitar apenas a ação iniciada. Erro oferece nova tentativa na mesma linha.
4. **Excluir e desfazer:** **Excluir rotina** remove imediatamente a linha da lista e anuncia **Rotina excluída** com ação **Desfazer** por 6 segundos. Desfazer restaura a rotina e sua posição. A exclusão deve ser reversível no servidor durante essa janela (operação adiada ou marca de exclusão reversível); falha na persistência restaura a linha e informa **Não foi possível excluir a rotina. Tente novamente.** A exclusão não apaga sessões já realizadas. Não aplicar desfazer à conclusão do treino.

## Estados e copy em pt-BR

| Situação | Texto e ação | Comportamento |
|---|---|---|
| Saudação, quando o nome está disponível | **{primeiroNome}, pronto para treinar?** | Extrair a primeira palavra não vazia de `displayName`; sem nome, usar **Pronto para treinar?**. Nunca exibir “Atleta” ou “Usuário”. |
| Sem treino de musculação concluído | **Seu próximo treino começa aqui.** · **Registrar treino** | Ocultar/desabilitar o atalho de repetição sem deixar uma ação sem destino. |
| Nenhuma rotina salva | **Ainda não há rotinas salvas.** · **Conclua um treino de musculação para salvar sua primeira rotina.** · **Registrar treino** | Estado de Minhas rotinas; sugestões continuam em sua própria seção. |
| Carregando último treino ou rotinas | **Carregando treinos…** / **Carregando rotinas…** | Reservar altura das faixas com placeholders discretos; ações indisponíveis até haver dados, sem saltos de layout. |
| Falha no último treino | **Não foi possível carregar seu último treino.** · **Tentar novamente** | Não substituir por uma sessão incompleta. Minhas rotinas permanece utilizável. |
| Falha nas rotinas | **Não foi possível carregar suas rotinas.** · **Tentar novamente** | Atalho de repetição permanece utilizável se seus dados estiverem prontos. |
| Rotina sem exercícios utilizáveis | **Esta rotina não pode ser iniciada agora.** · **Voltar às rotinas** | Não criar sessão vazia; preservar a rotina para correção futura. |
| Conclusão | **Treino concluído, {primeiroNome}.** / **Treino concluído.** · **Salvar como rotina** | Usar a versão sem nome quando ausente; confirmar persistência antes de oferecer salvamento. |
| Salvamento bem-sucedido | **Rotina salva.** · **Ver minhas rotinas** | Confirmação sem abrir sessão adicional. |

Erros devem ser curtos, recuperáveis e sem mensagens técnicas, localização ou informações de saúde. Evitar prometer “salvo localmente” até a API confirmar a gravação no PostgreSQL. Usar rótulos em frase normal; caixa alta pode vir da tipografia, não do texto armazenado para acessibilidade.

## Linguagem visual e acessibilidade

- Herdar `AppColors.voidBlack` no fundo, `carbon` nos planos de ação, `graphite` nos divisores, `steel` em metadados e `bone` no texto principal. `frost` marca foco e ação de repetição; não criar gradientes, sombras luminosas ou cartões idênticos para cada bloco. Cor nunca é o único sinal de estado: usar rótulo, ícone e mensagem.
- Manter a hierarquia por peso, espaçamento e divisores: atalho de repetição distinto; lista de rotinas em linhas compactas. Reservar pelo menos 48 × 48 dp para qualquer alvo, incluindo menu, **Desfazer** e **Tentar novamente**; separar alvos adjacentes. O botão principal já usa altura mínima de 54 dp no tema.
- Garantir contraste mínimo de 4,5:1 para texto comum e 3:1 para texto grande e indicadores de foco. Validar pares reais de cores no Android; `graphite` serve como divisor, nunca como texto. Foco por teclado deve ser visível em `frost` e todos os controles devem ter rótulo semântico e ordem de leitura coerente.
- Suportar escala de fonte de 200% sem corte ou sobreposição, inclusive nome longo, cargas decimais e mensagem de desfazer. Permitir rolagem vertical, altura flexível nas linhas e áreas seguras; não posicionar ações essenciais sobre o teclado. Anunciar carregamento, erro, salvamento e exclusão/desfazer via semântica sem repetição excessiva. Respeitar redução de movimento; transição de exclusão não é necessária para entender o estado.

## Componentes e integração necessários

**Existentes e reutilizáveis:** `AppColors`, `AppSpacing`, tema de botão, `SectionHeading` e `Card`/`ListTile` em `lib/app/theme/app_theme.dart` e `lib/core/widgets/brand_widgets.dart`. Esses tokens bastam para a proposta; não há componente novo que precise ser criado antes de a tela consumir o fluxo.

**A criar na implementação das telas (Baki):** ação de repetição com estados normal/ocupado/indisponível; linha de rotina com ação e menu; bloco de estado vazio/erro com recuperação; formulário de nome de rotina; aviso de exclusão com **Desfazer**; resumo de conclusão com **Salvar como rotina**. São componentes de apresentação, ligados a providers Riverpod; não acessam API, banco ou SQL diretamente. Não criar widgets genéricos sem uso concreto.

**Dependências a integrar fora deste cartão:** modelo/contrato para rotina salva; migração PostgreSQL e endpoints autenticados para listar/criar/renomear/excluir/restaurar rotinas; consulta detalhada da última sessão concluída de musculação e criação de sessão a partir de um snapshot. No código verificado, `GET /workouts` retorna apenas cabeçalhos de sessão, enquanto `POST /workouts` grava exercícios/séries; a migração de base `202608110002_workout_persistence.sql` não define rotinas. Há trabalho de backend em paralelo no workspace: validar seus contratos efetivos, a política de nome duplicado e a exclusão reversível com os donos antes de conectar a UI. Este documento não implementa essas dependências.
