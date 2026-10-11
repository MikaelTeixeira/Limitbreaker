import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../shared/repositories/repositories.dart';
import '../../friends/application/friends_providers.dart';
import '../../friends/presentation/friends_widgets.dart';
import '../../ranking/application/ranking_providers.dart';
import '../../schedule/application/schedule_providers.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workout = ref.watch(todayWorkoutProvider);
    final ranking = ref.watch(officialRankingProvider);
    final scheduled = ref.watch(todayRoutinesProvider);
    final invitesCount = ref.watch(receivedInvitesCountProvider);
    return CustomScrollView(
      slivers: [
        SliverAppBar(
          floating: true,
          backgroundColor: AppColors.voidBlack,
          title: const BrandMark(compact: true),
          actions: [
            Semantics(
              label: invitesCount == 0
                  ? 'Notificações'
                  : 'Notificações, $invitesCount convite${invitesCount == 1 ? '' : 's'} pendente${invitesCount == 1 ? '' : 's'}',
              button: true,
              excludeSemantics: true,
              child: IconButton(
                tooltip: 'Notificações',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => showInvitesSheet(context),
                icon: Badge(
                  isLabelVisible: invitesCount > 0,
                  label: Text('$invitesCount'),
                  child: const Icon(Icons.notifications_none),
                ),
              ),
            ),
          ],
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            10,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          sliver: SliverList.list(
            children: [
              Text(
                'BOM DIA.',
                style: Theme.of(context).textTheme.displayMedium,
              ),
              const SizedBox(height: 6),
              const Text('Hoje é mais um ponto na sua linha de evolução.'),
              const SizedBox(height: 26),
              // Rotinas agendadas para hoje têm prioridade; sem agenda (ou
              // enquanto carrega/falha) vale o plano padrão abaixo.
              (scheduled.asData?.value.isNotEmpty ?? false
                      ? _ScheduledTodayCard(routines: scheduled.asData!.value)
                      : null) ??
                  workout.when(
                    loading: () => const _LoadingCard(height: 190),
                    error: (_, _) => _ErrorCard(
                      onRetry: () => ref.invalidate(todayWorkoutProvider),
                    ),
                    data: (plan) => Card(
                      color: AppColors.gold,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: plan == null
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'SEU PRIMEIRO TREINO',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(color: AppColors.voidBlack),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Nenhum treino registrado ainda. Crie ou solicite uma sugestão para começar.',
                                    style: TextStyle(color: Color(0xFF454949)),
                                  ),
                                  const SizedBox(height: 18),
                                  FilledButton.tonal(
                                    onPressed: () =>
                                        context.push('/suggest-workout'),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.voidBlack,
                                      foregroundColor: AppColors.bone,
                                    ),
                                    child: const Text('SUGERIR TREINO'),
                                  ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'TREINO DO DIA',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(color: AppColors.voidBlack),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    plan.name.toUpperCase(),
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(color: AppColors.voidBlack),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${plan.exerciseCount} exercícios · ${plan.estimatedMinutes} min · ${plan.groups.join(' + ')}',
                                    style: const TextStyle(
                                      color: Color(0xFF454949),
                                    ),
                                  ),
                                  const SizedBox(height: 22),
                                  FilledButton.tonal(
                                    onPressed: () =>
                                        context.push('/workouts/${plan.id}'),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.voidBlack,
                                      foregroundColor: AppColors.bone,
                                    ),
                                    child: const Text('INICIAR TREINO'),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
              const SizedBox(height: 30),
              const SectionHeading('Seu progresso', eyebrow: 'Visão atual'),
              const SizedBox(height: 14),
              Card(
                child: Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(18),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'CONSISTÊNCIA\nANTES DE INTENSIDADE',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                height: 1.05,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.show_chart,
                            color: AppColors.frost,
                            size: 46,
                          ),
                        ],
                      ),
                    ),
                    const Row(
                      children: [
                        MetricTile(
                          value: '0',
                          label: 'dias em sequência',
                          accent: true,
                        ),
                        MetricTile(value: '0', label: 'treinos'),
                        MetricTile(value: '—', label: 'evolução'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              SectionHeading(
                'Ranking atual',
                eyebrow: 'Comparativo',
                trailing: TextButton(
                  onPressed: () => context.go('/ranking'),
                  child: const Text('VER RANKING'),
                ),
              ),
              const SizedBox(height: 14),
              ranking.when(
                loading: () => const _LoadingCard(height: 120),
                error: (_, _) => _ErrorCard(
                  onRetry: () => ref.invalidate(officialRankingProvider),
                ),
                data: (result) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        Icon(
                          result.hasScore
                              ? Icons.leaderboard
                              : Icons.leaderboard_outlined,
                          size: 40,
                          color: AppColors.frost,
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                result.hasScore
                                    ? 'SUA PONTUAÇÃO'
                                    : 'SEM PONTUAÇÃO',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                result.hasScore
                                    ? '${result.totalScore.toStringAsFixed(1)} pontos · ${result.stage.displayLabel}${result.provisional ? ' · provisório' : ''}'
                                    : 'Registre um treino para entrar no ranking.',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 30),
              const SectionHeading('Explorar', eyebrow: 'Detalhes'),
              const SizedBox(height: 14),
              ...[
                (
                  'AGENDA DE TREINOS',
                  'Organize sua semana',
                  Icons.calendar_today_outlined,
                ),
                ('RANKING ATUAL', 'Veja sua posição', Icons.leaderboard),
                ('HISTÓRICO DE EVOLUÇÃO', 'Compare períodos', Icons.timeline),
                (
                  'HISTÓRICO DE ATIVIDADES',
                  'Revise seus registros',
                  Icons.history,
                ),
                ('ATRIBUTOS', 'Veja seus gráficos', Icons.radar),
                (
                  'CONQUISTAS',
                  'Acompanhe seu progresso',
                  Icons.military_tech_outlined,
                ),
              ].map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      minTileHeight: 68,
                      leading: Icon(item.$3),
                      title: Text(
                        item.$1,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(item.$2),
                      trailing: const Icon(Icons.arrow_forward),
                      onTap: () => item.$1 == 'ATRIBUTOS'
                          ? context.go('/profile')
                          : item.$1 == 'HISTÓRICO DE ATIVIDADES'
                          ? context.push('/activities')
                          : item.$1 == 'CONQUISTAS'
                          ? context.push('/achievements')
                          : item.$1 == 'RANKING ATUAL'
                          ? context.go('/ranking')
                          : item.$1 == 'AGENDA DE TREINOS'
                          ? context.push('/schedule')
                          : context.push('/evolution'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ScheduledTodayCard extends StatelessWidget {
  const _ScheduledTodayCard({required this.routines});
  final List<Map<String, dynamic>> routines;

  @override
  Widget build(BuildContext context) => Card(
    color: AppColors.gold,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TREINO DO DIA',
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: AppColors.voidBlack),
          ),
          for (final routine in routines) ...[
            const SizedBox(height: 16),
            Text(
              '${routine['name']}'.toUpperCase(),
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(color: AppColors.voidBlack),
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () {
                final exercises = [
                  for (final e in (routine['exercises'] as List? ?? const []))
                    Map<String, dynamic>.from(e as Map),
                ];
                context.push(
                  '/workouts/register?category=strength',
                  extra: exercises,
                );
              },
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: AppColors.voidBlack,
                foregroundColor: AppColors.bone,
              ),
              child: const Text('INICIAR TREINO'),
            ),
          ],
        ],
      ),
    ),
  );
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard({required this.height});
  final double height;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Carregando',
    child: Container(
      height: height,
      color: AppColors.carbon,
      alignment: Alignment.center,
      child: const CircularProgressIndicator(),
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          const Text('Não foi possível carregar os dados.'),
          TextButton(onPressed: onRetry, child: const Text('TENTAR NOVAMENTE')),
        ],
      ),
    ),
  );
}
