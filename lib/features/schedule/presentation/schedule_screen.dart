import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../workouts/application/routine_providers.dart';
import '../application/schedule_providers.dart';
import '../domain/weekly_schedule.dart';

/// Agenda de treinos: rotinas salvas distribuídas pelos 7 dias da semana.
class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});
  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  bool _saving = false;

  Future<void> _change(Map<String, dynamic> routine, List<int> days) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await saveRoutineWeekdays(ref, routine['id'] as String, days);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível salvar a agenda. Tente de novo.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _add(
    int weekday,
    List<Map<String, dynamic>> all,
    List<Map<String, dynamic>> scheduled,
  ) async {
    final scheduledIds = {for (final r in scheduled) r['id']};
    final options = [
      for (final r in all)
        if (!scheduledIds.contains(r['id'])) r,
    ];
    if (options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Todas as rotinas já estão neste dia.')),
      );
      return;
    }
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Text(
              'Adicionar em ${weekdayLabels[weekday - 1]}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            for (final r in options)
              ListTile(
                minTileHeight: 48,
                title: Text('${r['name']}'),
                onTap: () => Navigator.of(context).pop(r),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    await _change(picked, withWeekday(routineWeekdays(picked), weekday));
  }

  @override
  Widget build(BuildContext context) {
    final routines = ref.watch(savedRoutinesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('AGENDA')),
      body: routines.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Não foi possível carregar sua agenda.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () => ref.invalidate(savedRoutinesProvider),
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        ),
        data: (items) => items.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Você ainda não tem rotinas salvas. Salve uma rotina para agendá-la.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: () => context.push('/workouts'),
                        child: const Text('Ir para treinos'),
                      ),
                    ],
                  ),
                ),
              )
            : _body(items),
      ),
    );
  }

  Widget _body(List<Map<String, dynamic>> items) {
    final byDay = groupRoutinesByWeekday(items);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        const SectionHeading('Sua semana', eyebrow: 'Agenda de treinos'),
        const SizedBox(height: 14),
        for (var day = 1; day <= 7; day++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      weekdayLabels[day - 1].toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    if (byDay[day]!.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('Descanso'),
                      ),
                    for (final r in byDay[day]!)
                      Row(
                        children: [
                          Expanded(child: Text('${r['name']}')),
                          IconButton(
                            tooltip:
                                'Remover ${r['name']} de ${weekdayLabels[day - 1]}',
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: _saving
                                ? null
                                : () => _change(
                                    r,
                                    withoutWeekday(routineWeekdays(r), day),
                                  ),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: _saving
                          ? null
                          : () => _add(day, items, byDay[day]!),
                      icon: const Icon(Icons.add),
                      label: Text(
                        'Adicionar rotina em ${weekdayLabels[day - 1]}',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
