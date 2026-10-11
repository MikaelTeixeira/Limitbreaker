import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../domain/total_load.dart';
import '../application/history_provider.dart';
import '../application/routine_providers.dart';
import 'workout_history_edit.dart';

const historyCategories = <String, String>{
  'strength': 'Musculação',
  'running': 'Corrida',
  'cycling': 'Ciclismo',
  'swimming': 'Natação',
};

String historyCategory(Map<String, dynamic> item) =>
    historyCategories[item['category']] ?? 'Treino';

String historyDate(DateTime date) {
  const months = [
    'janeiro',
    'fevereiro',
    'março',
    'abril',
    'maio',
    'junho',
    'julho',
    'agosto',
    'setembro',
    'outubro',
    'novembro',
    'dezembro',
  ];
  final local = date.toLocal();
  final today = DateUtils.dateOnly(DateTime.now());
  final day = DateUtils.dateOnly(local);
  final prefix = day == today
      ? 'Hoje, '
      : day == today.subtract(const Duration(days: 1))
      ? 'Ontem, '
      : '';
  return '$prefix${local.day} de ${months[local.month - 1]}${prefix.isEmpty ? ' de ${local.year}' : ''}';
}

String historyTime(DateTime date) {
  final local = date.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

String historyNumber(num value, [int digits = 1]) =>
    value.toStringAsFixed(digits).replaceAll('.', ',');

String historyDuration(Map<String, dynamic> item) {
  final seconds = item['duration_seconds'] as num?;
  if (seconds == null) return 'Dado indisponível';
  final duration = seconds.toInt();
  return '${duration ~/ 60} min ${duration % 60} s';
}

String historyDistance(Map<String, dynamic> item) {
  final distance = item['distance_meters'] as num?;
  if (distance == null) return 'Dado indisponível';
  return item['category'] == 'swimming'
      ? '${historyNumber(distance)} m'
      : '${historyNumber(distance / 1000, 2)} km';
}

String historyPace(Map<String, dynamic> item) {
  final distance = item['distance_meters'] as num?;
  final duration = item['duration_seconds'] as num?;
  if (distance == null || distance <= 0 || duration == null || duration <= 0) {
    return 'Dado indisponível';
  }
  final unit = item['category'] == 'swimming' ? 100 : 1000;
  final seconds = (duration * unit / distance).round();
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}/${unit == 100 ? '100 m' : 'km'}';
}

String historySummary(Map<String, dynamic> item) {
  if (item['category'] != 'strength') {
    return '${historyDuration(item)} · ${historyDistance(item)} · ${historyPace(item)}';
  }
  final exercises = item['exercises'] as List? ?? const [];
  final sets = exercises.fold<int>(
    0,
    (sum, exercise) =>
        sum + ((exercise as Map)['sets'] as List? ?? const []).length,
  );
  final preview = exercises.take(2).map((e) => (e as Map)['name']).join(', ');
  return '${exercises.length} exercícios · $sets séries${preview.isEmpty ? '' : ' · $preview'}';
}

class WorkoutHistoryScreen extends ConsumerStatefulWidget {
  const WorkoutHistoryScreen({super.key});

  @override
  ConsumerState<WorkoutHistoryScreen> createState() =>
      _WorkoutHistoryScreenState();
}

class _WorkoutHistoryScreenState extends ConsumerState<WorkoutHistoryScreen> {
  final _scroll = ScrollController();
  String? _pendingUndo;
  bool _deleting = false;
  String? _name;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(workoutHistoryProvider).refresh();
      _loadName();
    });
  }

  Future<void> _loadName() async {
    try {
      final profile = await ref.read(workoutApiProvider).currentProfile();
      final display = (profile['displayName'] ?? profile['display_name'] ?? '')
          .toString()
          .trim();
      if (mounted && display.isNotEmpty) {
        setState(() => _name = display.split(RegExp(r'\s+')).first);
      }
    } catch (_) {
      // A saudação genérica continua disponível sem depender do perfil.
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open(Map<String, dynamic> item) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorkoutHistoryDetail(
          workoutId: item['id'] as String,
          onDelete: _delete,
        ),
      ),
    );
  }

  Future<bool> _delete(String id) async {
    if (_deleting) return false;
    if (_pendingUndo != null) {
      _notice('Conclua o Desfazer anterior antes de excluir outro treino.');
      return false;
    }
    _deleting = true;
    final controller = ref.read(workoutHistoryProvider);
    controller.hide(id);
    try {
      await ref.read(workoutApiProvider).deleteWorkout(id);
      if (!mounted) return false;
      _pendingUndo = id;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger
          .showSnackBar(
            SnackBar(
              content: const Text('Treino excluído.'),
              duration: const Duration(seconds: 6),
              action: SnackBarAction(
                key: const Key('historyUndoDeleteButton'),
                label: 'Desfazer',
                onPressed: () => _restore(id),
              ),
            ),
          )
          .closed
          .then((reason) {
            if (reason != SnackBarClosedReason.action && _pendingUndo == id) {
              _pendingUndo = null;
            }
          });
      await controller.refresh(filter: controller.category, preserve: true);
      return true;
    } catch (_) {
      controller.unhide(id);
      if (mounted) {
        _notice('Não foi possível excluir o treino. Tente novamente.');
      }
      return false;
    } finally {
      _deleting = false;
    }
  }

  Future<void> _restore(String id) async {
    if (_pendingUndo != id) return;
    final controller = ref.read(workoutHistoryProvider);
    try {
      final restored = await ref.read(workoutApiProvider).restoreWorkout(id);
      controller.unhide(id);
      controller.replace(restored);
      await controller.refresh(filter: controller.category, preserve: true);
      _pendingUndo = null;
      if (mounted) _notice('Treino restaurado.');
    } catch (_) {
      controller.unhide(id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Não foi possível restaurar o treino.'),
            action: SnackBarAction(
              label: 'Tentar novamente',
              onPressed: () => _restore(id),
            ),
          ),
        );
      }
    }
  }

  void _notice(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(workoutHistoryProvider);
    final visible = history.items
        .where((item) => !history.hidden.contains(item['id']))
        .toList();
    return Scaffold(
      key: const Key('workoutHistoryScreen'),
      appBar: AppBar(title: const Text('Histórico de treinos')),
      body: ListView(
        controller: _scroll,
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            _name == null
                ? 'Seus treinos em ordem.'
                : '$_name, seus treinos em ordem.',
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final entry in <String?, String>{
                null: 'Todos',
                ...historyCategories,
              }.entries)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: ChoiceChip(
                    key: Key('historyFilter_${entry.key ?? 'all'}'),
                    label: Text(entry.value),
                    selected: history.category == entry.key,
                    onSelected: (_) {
                      _scroll.jumpTo(0);
                      history.refresh(filter: entry.key);
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (history.loading)
            const SizedBox(
              height: 120,
              child: Center(child: Text('Carregando histórico…')),
            )
          else if (history.failed)
            _state(
              'Não foi possível carregar o histórico.',
              'Tentar novamente',
              () => history.refresh(filter: history.category),
              key: const Key('historyRetryButton'),
            )
          else if (visible.isEmpty && history.loaded)
            history.category == null
                ? _state(
                    'Ainda não há treinos registrados.',
                    'Registrar treino',
                    () => context.push('/workouts/register'),
                  )
                : _state(
                    'Nenhum treino de ${historyCategories[history.category]!.toLowerCase()} por aqui.',
                    'Ver todos',
                    () => history.refresh(),
                  )
          else ...[
            for (var i = 0; i < visible.length; i++) ...[
              if (i == 0 ||
                  !DateUtils.isSameDay(
                    DateTime.parse(
                      visible[i]['performed_at'] as String,
                    ).toLocal(),
                    DateTime.parse(
                      visible[i - 1]['performed_at'] as String,
                    ).toLocal(),
                  ))
                Padding(
                  padding: const EdgeInsets.only(
                    top: AppSpacing.md,
                    bottom: AppSpacing.sm,
                  ),
                  child: Text(
                    historyDate(
                      DateTime.parse(visible[i]['performed_at'] as String),
                    ),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ListTile(
                key: Key('historyItem_${visible[i]['id']}'),
                contentPadding: EdgeInsets.zero,
                minTileHeight: 72,
                leading: Text(
                  historyTime(
                    DateTime.parse(visible[i]['performed_at'] as String),
                  ),
                ),
                title: Text(historyCategory(visible[i])),
                subtitle: Text(historySummary(visible[i])),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(visible[i]),
              ),
              const Divider(color: AppColors.graphite),
            ],
            if (history.loadingMore)
              const Text('Carregando mais treinos…')
            else if (history.moreFailed)
              _state(
                'Não foi possível carregar mais treinos.',
                'Tentar novamente',
                history.loadMore,
              )
            else if (history.nextBefore != null)
              TextButton(
                key: const Key('historyLoadMoreButton'),
                onPressed: history.loadMore,
                child: const Text('Carregar mais treinos'),
              )
            else
              const Text('Você chegou ao fim do histórico.'),
          ],
        ],
      ),
    );
  }

  Widget _state(
    String message,
    String action,
    VoidCallback callback, {
    Key? key,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(message),
      TextButton(key: key, onPressed: callback, child: Text(action)),
    ],
  );
}

class WorkoutHistoryDetail extends ConsumerStatefulWidget {
  const WorkoutHistoryDetail({
    super.key,
    required this.workoutId,
    required this.onDelete,
  });
  final String workoutId;
  final Future<bool> Function(String) onDelete;

  @override
  ConsumerState<WorkoutHistoryDetail> createState() =>
      _WorkoutHistoryDetailState();
}

class _WorkoutHistoryDetailState extends ConsumerState<WorkoutHistoryDetail> {
  bool _busy = false;
  Map<String, dynamic>? _savedItem;

  Future<void> _delete(Map<String, dynamic> item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Excluir este treino?'),
        content: Text(
          '${historyCategory(item)} · ${historyDate(DateTime.parse(item['performed_at'] as String))}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            key: const Key('historyConfirmDeleteButton'),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Excluir treino'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    final deleted = await widget.onDelete(widget.workoutId);
    if (!mounted) return;
    if (deleted) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item =
        _savedItem ?? ref.watch(workoutHistoryProvider).find(widget.workoutId);
    if (item == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detalhes do treino')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Este treino não está mais disponível.'),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Voltar ao histórico'),
              ),
            ],
          ),
        ),
      );
    }
    final exercises = item['exercises'] as List? ?? const [];
    return Scaffold(
      key: Key('historyDetail_${widget.workoutId}'),
      appBar: AppBar(title: const Text('Detalhes do treino')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            historyCategory(item),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          Text(
            '${historyDate(DateTime.parse(item['performed_at'] as String))} · ${historyTime(DateTime.parse(item['performed_at'] as String))}',
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Duração: ${historyDuration(item)}'),
          if (item['category'] != 'strength') ...[
            Text('Distância: ${historyDistance(item)}'),
            Text('Pace: ${historyPace(item)}'),
          ],
          for (final exercise in exercises) ...[
            const Divider(color: AppColors.graphite),
            Text('${exercise['name']} · ${exercise['muscleGroup']}'),
            for (var i = 0; i < (exercise['sets'] as List).length; i++)
              Text(
                'Série ${i + 1}: ${exercise['sets'][i]['repetitions']} repetições · ${totalLoadDisplay(historyNumber(exercise['sets'][i]['loadKg'] as num))}',
              ),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            key: const Key('historyEditButton'),
            onPressed: _busy
                ? null
                : () async {
                    final saved = await Navigator.push<Map<String, dynamic>>(
                      context,
                      MaterialPageRoute<Map<String, dynamic>>(
                        builder: (_) => WorkoutHistoryEdit(item: item),
                      ),
                    );
                    if (mounted && saved != null) {
                      setState(() => _savedItem = saved);
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        const SnackBar(content: Text('Treino atualizado.')),
                      );
                    }
                  },
            child: const Text('Editar treino'),
          ),
          TextButton(
            key: const Key('historyDeleteButton'),
            onPressed: _busy ? null : () => _delete(item),
            child: const Text(
              'Excluir treino',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
  }
}
