import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../friends/application/friends_providers.dart';
import '../application/ranking_providers.dart';

class RankingScreen extends ConsumerStatefulWidget {
  const RankingScreen({super.key});

  @override
  ConsumerState<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends ConsumerState<RankingScreen> {
  var friends = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('RANKING')),
    body: ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('GLOBAL')),
            ButtonSegment(value: true, label: Text('AMIGOS')),
          ],
          selected: {friends},
          onSelectionChanged: (value) => setState(() => friends = value.first),
        ),
        const SizedBox(height: 20),
        if (friends) const _FriendsTab() else const _MineTab(),
      ],
    ),
  );
}

class _Retry extends StatelessWidget {
  const _Retry({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      title: Text(message),
      trailing: TextButton(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: onRetry,
        child: const Text('TENTAR NOVAMENTE'),
      ),
    ),
  );
}

class _MineTab extends ConsumerWidget {
  const _MineTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ranking = ref.watch(officialRankingProvider);
    return ranking.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => _Retry(
        message: 'Não foi possível carregar o seu ranking.',
        onRetry: () => ref.invalidate(officialRankingProvider),
      ),
      data: (r) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            container: true,
            label:
                'Sua pontuação ${r.totalScore.toStringAsFixed(1)}, '
                'estágio ${r.stage.displayLabel}',
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.totalScore.toStringAsFixed(1),
                    style: Theme.of(
                      context,
                    ).textTheme.displayLarge?.copyWith(color: AppColors.gold),
                  ),
                  Text(
                    'SUA PONTUAÇÃO OFICIAL',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (r.provisional) const _ProvisionalNotice(),
          Card(
            child: ListTile(
              minTileHeight: 56,
              leading: const Icon(Icons.workspace_premium_outlined),
              title: Text(
                r.stage.displayLabel.toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              subtitle: const Text('Seu estágio atual'),
            ),
          ),
          const SizedBox(height: 28),
          const SectionHeading(
            'Base do cálculo',
            eyebrow: 'Top 3 · pesos 75 / 15 / 10',
          ),
          const SizedBox(height: 12),
          if (r.categories.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.fitness_center_outlined),
                title: Text('Sem modalidades pontuadas'),
                subtitle: Text(
                  'Registre atividades para calcular sua pontuação.',
                ),
              ),
            )
          else
            for (final item in r.categories)
              Card(
                child: ListTile(
                  minTileHeight: 56,
                  title: Text(item.label),
                  subtitle: Text(
                    'Peso ${item.weightPercent.round()}% · '
                    'atividade ${item.activity.toStringAsFixed(0)} · '
                    'nível ${item.level.toStringAsFixed(0)}',
                  ),
                  trailing: Text(item.score.toStringAsFixed(1)),
                ),
              ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListTile(
                  minTileHeight: 56,
                  leading: const Icon(Icons.bolt),
                  title: const Text('Pontuação base'),
                  trailing: Text(r.baseScore.toStringAsFixed(1)),
                ),
                ListTile(
                  minTileHeight: 56,
                  leading: const Icon(Icons.military_tech_outlined),
                  title: const Text('Pontos de conquistas'),
                  trailing: Text('${r.achievementPoints}'),
                ),
                ListTile(
                  minTileHeight: 56,
                  leading: const Icon(Icons.add_circle_outline),
                  title: const Text('Bônus de conquistas'),
                  trailing: Text('+${r.achievementBonus.toStringAsFixed(1)}'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProvisionalNotice extends StatelessWidget {
  const _ProvisionalNotice();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: 12),
    child: Card(
      child: ListTile(
        leading: Icon(Icons.info_outline),
        title: Text('Ranking provisório'),
        subtitle: Text(
          'Registre atividades em mais modalidades para consolidar sua '
          'pontuação.',
        ),
      ),
    ),
  );
}

class _FriendsTab extends ConsumerWidget {
  const _FriendsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(friendsDataProvider);
    return data.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => _Retry(
        message: 'Não foi possível carregar os amigos.',
        onRetry: () => ref.invalidate(friendsDataProvider),
      ),
      data: (value) {
        if (value.friends.isEmpty) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.group_outlined),
              title: Text('Nenhum amigo adicionado'),
              subtitle: Text(
                'O ranking entre amigos aparece após o primeiro convite '
                'aceito.',
              ),
            ),
          );
        }
        final ranking = value.officialRanking;
        final mine = ranking.firstWhere((r) => r.isMe);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '#${mine.position}',
              style: Theme.of(
                context,
              ).textTheme.displayLarge?.copyWith(color: AppColors.gold),
            ),
            Text(
              'POSIÇÃO ENTRE ${value.friends.length + 1} PESSOAS · OFICIAL',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(height: 20),
            const SectionHeading('Classificação', eyebrow: 'Ranking oficial'),
            const SizedBox(height: 12),
            for (final item in ranking)
              Card(
                color: item.isMe ? AppColors.graphite : null,
                child: ListTile(
                  minTileHeight: 56,
                  leading: Text('${item.position}'.padLeft(2, '0')),
                  title: Text(
                    item.isMe ? 'Você' : item.entry.displayName,
                    style: TextStyle(
                      fontWeight: item.isMe ? FontWeight.w900 : FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '${item.entry.stage?.displayLabel ?? 'Sem estágio'} · '
                    'sequência ${item.entry.streakDays}',
                  ),
                  trailing: Text(item.entry.totalScore.toStringAsFixed(1)),
                ),
              ),
          ],
        );
      },
    );
  }
}
