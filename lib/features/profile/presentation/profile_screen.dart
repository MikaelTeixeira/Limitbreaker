import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../core/widgets/radar_chart.dart';
import '../../../shared/repositories/repositories.dart';
import '../../achievements/application/achievements_providers.dart';
import '../application/initial_stage_provider.dart';
import 'delete_account_dialog.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muscles = ref.watch(muscleAttributesProvider);
    final categories = ref.watch(categoryAttributesProvider);
    final achievements = ref.watch(officialAchievementsProvider);
    final stats = ref.watch(profileStatsProvider).value;
    final initialStage = ref.watch(initialStageProvider).value;
    final name = ref.watch(myProfileProvider).value?['display_name'] as String?;
    return Scaffold(
      appBar: AppBar(
        title: const Text('PERFIL'),
        actions: [
          IconButton(
            tooltip: 'Editar perfil',
            onPressed: () => _notice(context),
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Center(
            child: CircleAvatar(
              radius: 44,
              backgroundColor: AppColors.graphite,
              child: Text(
                (name == null || name.isEmpty) ? '—' : name[0].toUpperCase(),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            (name == null || name.isEmpty ? 'SEU PERFIL' : name).toUpperCase(),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 4),
          Text(
            (stats?.totalWorkouts ?? 0) == 0
                ? 'SEM TREINOS REGISTRADOS'
                : '${stats!.totalWorkouts} TREINOS REGISTRADOS',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: 12),
          Center(
            child: Semantics(
              label: initialStage == null
                  ? 'Nível pendente'
                  : 'Nível inicial ${initialStage.label}',
              child: Chip(
                avatar: const Icon(Icons.shield_outlined, size: 18),
                label: Text(
                  initialStage == null
                      ? 'Nível pendente'
                      : 'Nível inicial: ${initialStage.label}',
                ),
                materialTapTargetSize: MaterialTapTargetSize.padded,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              MetricTile(
                value: '${stats?.streakDays ?? 0}',
                label: 'sequência',
                accent: true,
              ),
              MetricTile(
                value: '${stats?.totalWorkouts ?? 0}',
                label: 'treinos',
              ),
              MetricTile(
                value:
                    '${ref.watch(unlockedAchievementsCountProvider).value ?? 0}',
                label: 'conquistas',
              ),
            ],
          ),
          const SizedBox(height: 32),
          SectionHeading(
            'Mapa muscular',
            eyebrow: (stats?.muscles.length ?? 0) < 3
                ? 'Aguardando dados'
                : 'Por volume',
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: muscles.when(
                loading: () => const SizedBox(
                  height: 280,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, _) => const SizedBox(
                  height: 220,
                  child: Center(
                    child: Text('Não foi possível carregar o gráfico.'),
                  ),
                ),
                data: (data) => data.isEmpty
                    ? const SizedBox(
                        height: 220,
                        child: Center(
                          child: Text(
                            'Conclua treinos para gerar seu mapa muscular.',
                          ),
                        ),
                      )
                    : RadarChart(attributes: data),
              ),
            ),
          ),
          const SizedBox(height: 28),
          SectionHeading(
            'Modalidades',
            eyebrow: (stats?.categories.length ?? 0) < 3
                ? 'Aguardando dados'
                : 'Por frequência',
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: categories.when(
                loading: () => const SizedBox(
                  height: 280,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, _) => const SizedBox(
                  height: 220,
                  child: Center(
                    child: Text('Não foi possível carregar o gráfico.'),
                  ),
                ),
                data: (data) => data.isEmpty
                    ? const SizedBox(
                        height: 220,
                        child: Center(
                          child: Text(
                            'Registre atividades para gerar seu gráfico.',
                          ),
                        ),
                      )
                    : RadarChart(attributes: data),
              ),
            ),
          ),
          const SizedBox(height: 28),
          const SectionHeading('Histórico', eyebrow: 'Nenhum registro'),
          const SizedBox(height: 12),
          const Card(
            child: ListTile(
              leading: Icon(Icons.history_toggle_off),
              title: Text('Nenhum treino ou atividade registrado'),
              subtitle: Text(
                'Seu histórico aparecerá aqui após o primeiro registro.',
              ),
            ),
          ),
          const SizedBox(height: 28),
          SectionHeading('Conquistas', eyebrow: 'Registros liberados'),
          const SizedBox(height: 12),
          achievements.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Card(
              child: ListTile(
                minTileHeight: 56,
                title: const Text('Não foi possível carregar as conquistas.'),
                trailing: TextButton(
                  onPressed: () => ref.invalidate(officialAchievementsProvider),
                  child: const Text('TENTAR NOVAMENTE'),
                ),
              ),
            ),
            data: (items) {
              final unlocked = items.where((a) => a.unlocked).toList();
              return Column(
                children: [
                  if (unlocked.isEmpty)
                    const Card(
                      child: ListTile(
                        leading: Icon(Icons.military_tech_outlined),
                        title: Text('Nenhuma conquista liberada'),
                        subtitle: Text(
                          'As conquistas aparecerão aqui após serem alcançadas.',
                        ),
                      ),
                    )
                  else
                    for (final item in unlocked)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.military_tech_outlined),
                          title: Text(item.title),
                          subtitle: Text('${item.points} pontos'),
                        ),
                      ),
                  Semantics(
                    button: true,
                    label:
                        'Ver todas as conquistas, ${unlocked.length} de ${items.length} desbloqueadas',
                    excludeSemantics: true,
                    child: Card(
                      child: ListTile(
                        minTileHeight: 56,
                        leading: const Icon(Icons.emoji_events_outlined),
                        title: const Text('VER TODAS AS CONQUISTAS'),
                        subtitle: Text(
                          '${unlocked.length} de ${items.length} desbloqueadas',
                        ),
                        trailing: const Icon(Icons.arrow_forward),
                        onTap: () => context.push('/achievements'),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 28),
          const SectionHeading('Conta', eyebrow: 'Ações irreversíveis'),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              minTileHeight: 56,
              leading: Icon(
                Icons.delete_forever_outlined,
                color: Theme.of(context).colorScheme.error,
              ),
              title: const Text('Excluir conta'),
              subtitle: const Text(
                'Remove sua conta e todos os seus dados permanentemente.',
              ),
              onTap: () => _deleteAccount(context),
            ),
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const DeleteAccountDialog(),
    );
    if (deleted != true || !context.mounted) return;
    context.go('/welcome');
  }

  void _notice(BuildContext context) =>
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Edição completa de perfil será adicionada em uma próxima fase.',
          ),
        ),
      );
}
