import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../features/ranking/domain/ranking_calculator.dart';
import '../../../shared/repositories/repositories.dart';
import '../../friends/application/friends_providers.dart';

class RankingScreen extends ConsumerStatefulWidget {
  const RankingScreen({super.key});

  @override
  ConsumerState<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends ConsumerState<RankingScreen> {
  var friends = false;

  @override
  Widget build(BuildContext context) {
    final ranking = ref.watch(rankingProvider);
    final friendsData = ref.watch(friendsDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('RANKING')),
      body: ranking.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: FilledButton(
            onPressed: () => ref.invalidate(rankingProvider),
            child: const Text('TENTAR NOVAMENTE'),
          ),
        ),
        data: (result) => ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('GLOBAL')),
                ButtonSegment(value: true, label: Text('AMIGOS')),
              ],
              selected: {friends},
              onSelectionChanged: (value) =>
                  setState(() => friends = value.first),
            ),
            const SizedBox(height: 26),
            Text(
              friends ? _myPosition(friendsData) : '#1',
              style: Theme.of(context).textTheme.displayLarge,
            ),
            Text(
              friends ? _friendsCaption(friendsData) : 'POSIÇÃO GLOBAL INICIAL',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(height: 20),
            _RankingSummary(
              result: result,
              friends: friends,
              friendsData: friendsData,
            ),
            if (!friends) ...[
              const SizedBox(height: 20),
              _CurrentStage(result: result),
            ],
            if (!friends && result.rankedCategories.isNotEmpty) ...[
              const SizedBox(height: 28),
              const SectionHeading(
                'Base do cálculo',
                eyebrow: 'Top 3 · pesos 75 / 15 / 10',
              ),
              const SizedBox(height: 12),
              ...List.generate(result.rankedCategories.length, (index) {
                final item = result.rankedCategories[index];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${index + 1}')),
                    title: Text(item.category.name),
                    subtitle: Text(
                      'Peso ${(result.appliedWeights[index] * 100).round()}%',
                    ),
                    trailing: Text(item.normalizedScore.toStringAsFixed(0)),
                  ),
                );
              }),
            ],
            const SizedBox(height: 28),
            const SectionHeading('Classificação', eyebrow: 'Dados reais'),
            const SizedBox(height: 12),
            if (friends)
              ...friendsData.when(
                loading: () => const [
                  Center(child: CircularProgressIndicator()),
                ],
                error: (_, _) => [
                  Card(
                    child: ListTile(
                      title: const Text('Não foi possível carregar os amigos.'),
                      trailing: TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: () => ref.invalidate(friendsDataProvider),
                        child: const Text('Tentar novamente'),
                      ),
                    ),
                  ),
                ],
                data: (value) => value.friends.isEmpty
                    ? const [
                        Card(
                          child: ListTile(
                            leading: Icon(Icons.group_outlined),
                            title: Text('Nenhum amigo adicionado'),
                            subtitle: Text(
                              'Envie um convite para comparar posições.',
                            ),
                          ),
                        ),
                      ]
                    : [
                        for (final item in value.ranking)
                          Card(
                            color: item.isMe ? AppColors.graphite : null,
                            child: ListTile(
                              minTileHeight: 56,
                              leading: Text('${item.position}'.padLeft(2, '0')),
                              title: Text(
                                item.isMe ? 'Você' : item.entry.displayName,
                                style: TextStyle(
                                  fontWeight: item.isMe
                                      ? FontWeight.w900
                                      : FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                'Sequência ${item.entry.streakDays}',
                              ),
                              trailing: Text(
                                '${item.entry.workoutsLast30Days} em 30 dias',
                              ),
                            ),
                          ),
                      ],
              )
            else
              const Card(
                child: ListTile(
                  leading: Text('01'),
                  title: Text('Você'),
                  subtitle: Text('Ainda sem pontuação registrada'),
                  trailing: Text('—'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _myPosition(AsyncValue<FriendsData> data) {
  final value = data.value;
  if (value == null || value.friends.isEmpty) return '—';
  return '#${value.ranking.firstWhere((r) => r.isMe).position}';
}

String _friendsCaption(AsyncValue<FriendsData> data) {
  final value = data.value;
  if (value == null) return 'AMIGOS';
  return value.friends.isEmpty
      ? 'SEM AMIGOS ADICIONADOS'
      : 'POSIÇÃO ENTRE ${value.friends.length + 1} PESSOAS';
}

class _RankingSummary extends StatelessWidget {
  const _RankingSummary({
    required this.result,
    required this.friends,
    required this.friendsData,
  });
  final AsyncValue<FriendsData> friendsData;

  final RankingCalculationResult result;
  final bool friends;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  friends
                      ? (friendsData.value?.friends.isEmpty ?? true
                            ? 'CONVIDE PARA COMPARAR'
                            : 'ATIVIDADE DOS ÚLTIMOS 30 DIAS')
                      : result.status == RankingCalculationStatus.unavailable
                      ? 'SEM PONTUAÇÃO AINDA'
                      : 'RANKING PROVISÓRIO',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 6),
                Text(
                  friends
                      ? (friendsData.value?.friends.isEmpty ?? true
                            ? 'O ranking entre amigos aparece após o primeiro convite aceito.'
                            : 'Ranking provisório por treinos e sequência.')
                      : result.totalScore == null
                      ? 'Registre atividades em três modalidades para calcular sua pontuação.'
                      : '${result.totalScore!.toStringAsFixed(1)} pontos normalizados',
                ),
              ],
            ),
          ),
          const Icon(Icons.bolt, color: AppColors.frost, size: 42),
        ],
      ),
    ),
  );
}

class _CurrentStage extends StatelessWidget {
  const _CurrentStage({required this.result});
  final RankingCalculationResult result;

  @override
  Widget build(BuildContext context) {
    final stage = RankingStageCatalog.forScore(result.totalScore ?? 0);
    return Card(
      child: ListTile(
        leading: const Icon(Icons.workspace_premium_outlined),
        title: Text(
          result.totalScore == null
              ? 'PRÓXIMO ESTÁGIO: FERRO 1'
              : stage.label.toUpperCase(),
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        subtitle: Text(
          result.totalScore == null
              ? 'O estágio será definido após a primeira pontuação válida.'
              : 'Faixa iniciada em ${stage.minimumScore.toStringAsFixed(2)} pontos normalizados.',
        ),
      ),
    );
  }
}
