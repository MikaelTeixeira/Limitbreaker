# Decisões

## ADR-001 — Arquitetura feature-first proporcional

Escolhida separação por feature com domínio isolado somente onde há regra real. Evita acoplamento a backend sem criar abstrações vazias para cada widget.

## ADR-002 — Riverpod e GoRouter

Riverpod centraliza injeção e estados assíncronos; GoRouter fornece rotas declarativas. Não serão misturados outros padrões de estado/rota sem necessidade comprovada.

## ADR-003 — Persistência local em duas camadas

`shared_preferences` mantém apenas um estado auxiliar da conclusão do onboarding no dispositivo. Os dados do perfil, respostas do onboarding e consentimento são persistidos no PostgreSQL pela API autenticada, associados exclusivamente ao perfil da sessão. Respostas de saúde não podem aparecer em logs ou analytics; política formal de retenção e exclusão ainda precisa ser definida antes do backend remoto.

## ADR-004 — Ranking provisório explícito

Com menos de três categorias, nenhum total oficial é calculado. O resultado tipado sinaliza insuficiência para que a interface não quebre nem transforme uma pendência de produto em regra definitiva.

## ADR-005 — Marca desenhada em Flutter

A fratura e a silhueta são `CustomPainter`, mantendo o produto integralmente Flutter, evitando assets externos e permitindo evolução visual por tokens.

## ADR-006 — Perfil de treino por autorrelato conservador

O perfil de treino é uma classificação de produto baseada em respostas autorrelatadas, e não um diagnóstico. A classificação mais restritiva requer confirmação explícita de necessidade de treino muito leve/adaptado; condições e histórico familiar isolados não recebem interpretação clínica automática.

## ADR-007 — PostgreSQL atrás de uma API local

O PostgreSQL local é o armazenamento de desenvolvimento. O Flutter não se conecta a ele diretamente, pois isso exporia credenciais no APK e impediria controles de autorização. Uma API local autenticada fará a ponte até a futura migração para Supabase.

## ADR-008 — Sugestões pré-definidas antes de IA

Enquanto não houver uma chave de API e um backend seguro, as sugestões de treino usam rotinas pré-definidas e explicáveis com base na modalidade escolhida. A futura IA será chamada exclusivamente pelo backend; sua chave não será incluída no Flutter.

## ADR-009 — Acesso local manual antes de OAuth

Cadastro e login locais usam nome de usuário ou e-mail e senha por uma API local. Senhas são armazenadas exclusivamente em hash bcrypt; o Flutter mantém somente o token de sessão no armazenamento seguro do dispositivo. O login com Google foi decidido posteriormente na ADR-013; o servidor já valida o ID token, enquanto o cliente está em andamento.

## ADR-010 — Quinze estágios de Ranking

**Estado: substituída parcialmente pela ADR-017 (18 estágios Ferro..Diamante).**

O Ranking apresenta Bronze, Prata, Ouro, Diamante e Platina, cada qual com três estágios crescentes (I, II e III). Enquanto a normalização por modalidade estiver em evolução, as faixas usam a escala normalizada 0–100 dividida igualmente entre os 15 estágios.

## ADR-011 — Administração autorizada pelo servidor

O tipo de conta fica em `users.user_type`, com os papéis `standard` e `administrator`. A tela administrativa é separada da navegação comum, mas as operações críticas também exigem uma sessão de administrador validada na API.

## ADR-012 — Offline-first com Drift adiado

**Estado: adiado por decisão do usuário.** O protótipo atual usa a API PostgreSQL local e não oferece operação offline. Drift e sincronização não estão implementados nesta etapa.

## ADR-013 — Login com Google decidido; Supabase adiado

**Estado: decisão do usuário em 2026-10-10.** O login com Google entrou no escopo. O servidor implementa `POST /auth/google`: recebe um ID token, valida assinatura e declarações com as chaves públicas do Google, vincula ou cria a conta local e emite a sessão da API. O fluxo não usa segredo de cliente. O cliente Flutter está em andamento; o login completo ainda depende de sua conclusão e teste.

A API local permanece como backend do protótipo Android. Migração para Supabase e sincronização remota continuam adiadas. A publicação da tela de consentimento, o SHA-1 de release e uma política de privacidade pública ainda estão pendentes.

## ADR-014 — Exclusão lógica e restauração curta

Treinos e rotinas são excluídos logicamente e podem ser restaurados em até 60 segundos. Restaurar um treino remove `deleted_at`, sem alterar `performed_at` nem renovar sua posição cronológica original no histórico.

## ADR-015 — Edição parcial de treino via PATCH

A edição envia apenas os campos alterados. Campos omitidos preservam o valor atual; quando `exercises` é enviado, sua lista e séries substituem integralmente o conteúdo anterior. O backend valida o estado resultante.

## ADR-016 — Erros de API apresentados com mensagem segura

Mensagens cruas retornadas pela API ou exceções técnicas não são exibidas ao usuário. A interface apresenta texto seguro e apropriado à operação; detalhes técnicos não devem vazar para a mensagem visível.

## ADR-017 — Níveis estilo jogo, questionários e pesos renormalizados

**Estado: decisão do usuário em 2026-10-10; implementada nos commits `3d5f81c` e `5178913`. Substitui os 15 estágios da ADR-010.**

- Níveis estilo jogo: Ferro, Bronze, Prata, Ouro, Platina e Diamante, cada um com estágios 1–3 (18 faixas iguais de 0–100).
- Saúde: questionário PAR-Q adaptado, sim/não; qualquer "sim" apenas recomenda avaliação médica. Textos **propostos, sem validação clínica**; não é diagnóstico.
- Quando há menos de 3 modalidades, os pesos 75/15/10 do Ranking são renormalizados entre as existentes.
- Questionário esportivo mede experiência, frequência e marcas de referência (supino, agachamento, corrida); nível inicial = média das respostas aplicáveis × 25.
- Consequência: respostas ficam em `onboarding_profiles.performance_answers` (dado sensível; nunca em logs). Pendente: aplicar a migration em outros ambientes.
- **Status dos textos (2026-10-10): aprovados pelo usuário** para uso como estão — PDF "Textos dos questionarios" (questionário PAR-Q adaptado, questionário esportivo, regra de nível, textos de histórico familiar/limitações/consentimento e resumo dos Termos 0.2). **Sem validação clínica nem revisão jurídica.** O usuário decidiu manter o documento sem dados de controlador/DPO/foro, por ser material de apresentação da faculdade.

## ADR-018 — Dependência `qr_flutter` para o QR do código de amigo

**Estado: implementada no bloco F1 (`79782fd`); registrada a posteriori.**

- Decisão: adicionar `qr_flutter` (`^4.1.0` em `pubspec.yaml`) para gerar, no app, o QR do código de amigo (`LB-XXXXXXXX`). O QR só codifica o código, que já é exibido e copiável; nenhum dado novo é exposto.
- Alternativa considerada: usar o pacote `qr` com `CustomPainter` próprio — menos dependência de alto nível, porém mais código de renderização e de testes para manter.
- Consequência: a **leitura do QR pela câmera continua pendente** e exigirá outra dependência (leitor/scanner) e a permissão de câmera no Android/iOS, com nova ADR e revisão de privacidade antes de implementar.

## ADR-019 — Ranking oficial calculado no servidor

**Estado: PROPOSTO / provisório.** Fórmula e integração ainda sujeitas a decisão de produto; não declarar o Ranking oficial implementado enquanto o servidor e o cliente não estiverem concluídos e verificados.

### Contexto e motivação

O Ranking atual ainda contém posições provisórias. Calcular a pontuação oficial no servidor estabelece uma fonte única da verdade para o total e as posições, reduz a possibilidade de fraude por manipulação do cliente e permite comparar pessoas no ranking entre amigos. A proposta atende ao pedido de que **pontos de conquistas oficiais alimentem o Ranking**; checkpoints pessoais não pontuam.

### Decisão proposta

- Para cada modalidade `c`, `activity_c = min(100, sessões da modalidade nos últimos 60 dias / 24 × 100)`. `levelScore` é a pontuação de 0 a 100 derivada do questionário esportivo.
- `base_c = 0,6 × activity_c + 0,4 × levelScore`.
- Ordenar as modalidades por `base_c`, aplicar pesos de 75% / 15% / 10% às três maiores e renormalizar os pesos quando houver menos de três modalidades, conforme ADR-017.
- `bonus_conquistas = min(17, pontos oficiais das conquistas × 0,1)`; `total = clamp(soma ponderada dos base_c + bonus_conquistas, 0, 100)`.
- Mapear o total em 18 estágios de Ferro a Diamante (seis níveis × três estágios), conforme ADR-017.

### Alternativa considerada

- Calcular no cliente: simplifica a primeira integração, mas cada cliente precisaria reproduzir a regra e poderia enviar ou exibir pontuação manipulada.

### Consequências e pendências

- As regras das conquistas oficiais precisam ter paridade entre cliente e servidor, com verificação dos mesmos pontos e critérios; a pontuação usada na classificação deve vir do servidor.
- A fórmula é provisória e pode mudar por decisão de produto, inclusive a normalização por modalidade. Implementação, integração e validação do Ranking oficial ainda estão pendentes.
