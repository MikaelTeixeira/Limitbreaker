import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../shared/data/local_api.dart';
import '../../chat/application/chat_providers.dart';
import '../../ranking/application/ranking_providers.dart';
import '../../ranking/domain/official_ranking.dart';
import '../application/friends_providers.dart';
import 'friends_widgets.dart';

/// Progresso de um amigo comparado ao meu, com ações de chat e remoção.
class FriendProgressScreen extends ConsumerWidget {
  const FriendProgressScreen({super.key, required this.profileId});
  final String profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final friend = ref.watch(friendProgressProvider(profileId));
    final mine = ref.watch(myProgressProvider);
    return Scaffold(
      appBar: AppBar(title: Text(friend.value?.name.toUpperCase() ?? 'AMIGO')),
      body: friend.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorView(
          message: progressErrorMessage(_codeOf(error)),
          retry: _isGone(error)
              ? null
              : () => ref.invalidate(friendProgressProvider(profileId)),
        ),
        data: (data) => ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            _Header(data: data),
            const SizedBox(height: 20),
            _Stats(data: data),
            const SizedBox(height: 24),
            const SectionHeading('Modalidades', eyebrow: 'Pesos do ranking'),
            const SizedBox(height: 12),
            if (data.sports.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.sports_outlined),
                  title: Text('Sem modalidades registradas'),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final sport in data.sports)
                    Chip(
                      label: Text(
                        '${sport.label} ${sport.weightPercent.round()}%',
                      ),
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                    ),
                ],
              ),
            const SizedBox(height: 24),
            const SectionHeading('Treinos por semana', eyebrow: '8 semanas'),
            const SizedBox(height: 12),
            mine.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => RetryCard(
                message: 'Não foi possível carregar o seu progresso.',
                onRetry: () => ref.invalidate(myProgressProvider),
              ),
              data: (me) => WeeklyComparisonChart(
                myName: 'Você',
                theirName: data.name,
                weeks: alignWeeks(me.weeks, data.weeks),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => _openChat(context, ref),
              icon: const Icon(Icons.chat_bubble_outline),
              label: const Text('ABRIR CHAT'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => _remove(context, ref, data.name),
              icon: const Icon(Icons.person_remove_outlined),
              label: const Text('REMOVER AMIZADE'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openChat(BuildContext context, WidgetRef ref) async {
    try {
      final id = await ref.read(chatActionsProvider).openDirect(profileId);
      if (context.mounted) context.push('/chats/$id');
    } on ChatActionError catch (error) {
      if (context.mounted) showSnack(context, error.message);
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover amigo?'),
        content: Text('$name sai do seu círculo.'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final error = await ref.read(friendsActionsProvider).remove(profileId);
    if (!context.mounted) return;
    showSnack(context, error ?? '$name foi removido.');
    if (error == null) context.pop();
  }
}

/// Código de erro da API, sem expor a mensagem do servidor.
String? _codeOf(Object error) => error is LocalApiException ? error.code : null;

bool _isGone(Object error) => _codeOf(error) == 'friend_not_found';

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, this.retry});
  final String message;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          if (retry != null)
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: retry,
              child: const Text('TENTAR NOVAMENTE'),
            )
          else
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => context.pop(),
              child: const Text('VOLTAR'),
            ),
        ],
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.data});
  final ProgressSummary data;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Semantics(
        container: true,
        label:
            '${data.name}, estágio ${data.stage.displayLabel}, '
            '${data.totalScore.toStringAsFixed(1)} pontos',
        child: ExcludeSemantics(
          child: Column(
            children: [
              Text(
                data.stage.displayLabel.toUpperCase(),
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.displayMedium?.copyWith(color: AppColors.gold),
              ),
              const SizedBox(height: 6),
              Text(
                '${data.totalScore.toStringAsFixed(1)} PONTOS',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              if (data.username.isNotEmpty) Text('@${data.username}'),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Stats extends StatelessWidget {
  const _Stats({required this.data});
  final ProgressSummary data;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('${data.streakDays}', 'sequência'),
      ('${data.longestStreak}', 'maior sequência'),
      ('${data.totalWorkouts}', 'treinos'),
      ('${data.achievementsUnlocked}', 'conquistas'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          Semantics(
            container: true,
            label: '${item.$1} ${item.$2}',
            child: ExcludeSemantics(
              child: SizedBox(
                width: 150,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.$1,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        Text(item.$2),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Barras duplas (eu × amigo) das últimas semanas, com legenda e descrição
/// para leitores de tela.
class WeeklyComparisonChart extends StatelessWidget {
  const WeeklyComparisonChart({
    super.key,
    required this.myName,
    required this.theirName,
    required this.weeks,
  });
  final String myName;
  final String theirName;
  final List<({int mine, int theirs})> weeks;

  static const _chartHeight = 140.0;

  @override
  Widget build(BuildContext context) {
    final max = weeks.fold<int>(
      1,
      (m, w) => [m, w.mine, w.theirs].reduce((a, b) => a > b ? a : b),
    );
    final mineColor = AppColors.frost;
    final theirColor = Theme.of(context).colorScheme.tertiary;
    Widget bar(int value, Color color) => Expanded(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          height: value == 0 ? 2 : _chartHeight * value / max,
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
          ),
        ),
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                _Legend(color: mineColor, label: myName),
                _Legend(color: theirColor, label: theirName),
              ],
            ),
            const SizedBox(height: 12),
            Semantics(
              container: true,
              image: true,
              label: weeklyComparisonSemantics(
                myName: myName,
                theirName: theirName,
                weeks: weeks,
              ),
              child: ExcludeSemantics(
                child: SizedBox(
                  height: _chartHeight + 28,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < weeks.length; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Column(
                              children: [
                                Expanded(
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      bar(weeks[i].mine, mineColor),
                                      const SizedBox(width: 2),
                                      bar(weeks[i].theirs, theirColor),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'S${i + 1}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelSmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 14, height: 14, color: color),
      const SizedBox(width: 6),
      Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
    ],
  );
}
