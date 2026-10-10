import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../application/evolution_provider.dart';
import '../domain/weekly_evolution.dart';

/// Histórico de evolução: treinos e volume por semana (últimas 8 semanas).
class EvolutionScreen extends ConsumerWidget {
  const EvolutionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(weeklyEvolutionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('EVOLUÇÃO')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Não foi possível carregar sua evolução.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () => ref.invalidate(weeklyEvolutionProvider),
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        ),
        data: (weeks) => weeks.every((w) => w.workouts == 0)
            ? const _EmptyState()
            : _Content(weeks: weeks),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Text(
        'Nenhum treino nas últimas 8 semanas. Registre um treino para ver sua evolução aqui.',
        textAlign: TextAlign.center,
      ),
    ),
  );
}

String _two(int n) => n.toString().padLeft(2, '0');
String _date(DateTime d) => '${_two(d.day)}/${_two(d.month)}';

String _volume(double v) => v >= 1000
    ? '${(v / 1000).toStringAsFixed(1).replaceAll('.', ',')} mil'
    : v.round().toString();

String _change(double? pct) {
  if (pct == null) return 'sem base anterior';
  final sign = pct > 0 ? '+' : '';
  return '$sign${pct.round()}% vs semana anterior';
}

class _Content extends StatelessWidget {
  const _Content({required this.weeks});
  final List<WeekEvolution> weeks;

  @override
  Widget build(BuildContext context) {
    final summary = [
      for (final w in weeks)
        'semana de ${_date(w.weekStart)}: ${w.workouts} treinos',
    ].join('; ');
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        const SectionHeading('Treinos por semana', eyebrow: 'Últimas 8'),
        const SizedBox(height: 14),
        Semantics(
          label: 'Gráfico de treinos por semana. $summary',
          excludeSemantics: true,
          child: _BarChart(weeks: weeks),
        ),
        const SizedBox(height: 30),
        const SectionHeading('Volume semanal', eyebrow: 'Repetições x carga'),
        const SizedBox(height: 14),
        for (final w in weeks.reversed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                minTileHeight: 56,
                title: Text(
                  'Semana de ${_date(w.weekStart)} · ${_volume(w.volume)} kg',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  '${w.workouts} treino${w.workouts == 1 ? '' : 's'} · ${_change(w.volumeChangePercent)}',
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _BarChart extends StatelessWidget {
  const _BarChart({required this.weeks});
  final List<WeekEvolution> weeks;

  static const _maxBar = 140.0;

  @override
  Widget build(BuildContext context) {
    final max = weeks.fold<int>(1, (a, w) => w.workouts > a ? w.workouts : a);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final w in weeks)
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(fit: BoxFit.scaleDown, child: Text('${w.workouts}')),
                const SizedBox(height: 4),
                Container(
                  width: 20,
                  height: w.workouts == 0 ? 2 : _maxBar * w.workouts / max,
                  color: w.workouts == 0 ? AppColors.steel : AppColors.frost,
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _date(w.weekStart),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
