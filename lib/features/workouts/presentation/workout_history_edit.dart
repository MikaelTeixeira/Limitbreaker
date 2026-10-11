import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../domain/total_load.dart';
import '../application/history_provider.dart';
import '../application/routine_providers.dart';
import 'workout_history_screen.dart';

int _draftId = 0;
String _newId() => 'draft_${++_draftId}';

class _DraftSet {
  _DraftSet(Map? source)
    : id = _newId(),
      repetitions = TextEditingController(
        text: '${source?['repetitions'] ?? 10}',
      ),
      load = TextEditingController(
        text: '${source?['loadKg'] ?? 0}'.replaceAll('.', ','),
      );
  final String id;
  final TextEditingController repetitions;
  final TextEditingController load;
  void dispose() {
    repetitions.dispose();
    load.dispose();
  }
}

class _DraftExercise {
  _DraftExercise(Map? source)
    : id = _newId(),
      name = TextEditingController(text: '${source?['name'] ?? ''}'),
      group = TextEditingController(text: '${source?['muscleGroup'] ?? ''}'),
      sets = (source?['sets'] as List? ?? const [null])
          .map((item) => _DraftSet(item as Map?))
          .toList();
  final String id;
  final TextEditingController name;
  final TextEditingController group;
  final List<_DraftSet> sets;
  void dispose() {
    name.dispose();
    group.dispose();
    for (final set in sets) {
      set.dispose();
    }
  }
}

class WorkoutHistoryEdit extends ConsumerStatefulWidget {
  const WorkoutHistoryEdit({super.key, required this.item});
  final Map<String, dynamic> item;
  @override
  ConsumerState<WorkoutHistoryEdit> createState() => _WorkoutHistoryEditState();
}

class _WorkoutHistoryEditState extends ConsumerState<WorkoutHistoryEdit> {
  late String _category;
  late final TextEditingController _performedAt;
  late final TextEditingController _duration;
  late final TextEditingController _distance;
  late final TextEditingController _pace;
  late final List<_DraftExercise> _exercises;
  final List<_DraftExercise> _removedExercises = [];
  final List<_DraftSet> _removedSets = [];
  late final String _original;
  bool _saving = false;
  bool _allowPop = false;
  bool _updatingPace = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _category = item['category'] as String;
    final date = DateTime.parse(item['performed_at'] as String).toLocal();
    _performedAt = TextEditingController(
      text:
          '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} '
          '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}',
    );
    _duration = TextEditingController(text: '${item['duration_seconds'] ?? 0}');
    _distance = TextEditingController(
      text: item['distance_meters'] == null
          ? ''
          : '${item['distance_meters']}'.replaceAll('.', ','),
    );
    _pace = TextEditingController();
    _exercises = (item['exercises'] as List? ?? const [])
        .map((e) => _DraftExercise(e as Map))
        .toList();
    _duration.addListener(_recalculatePace);
    _distance.addListener(_recalculatePace);
    _pace.addListener(_paceChanged);
    _recalculatePace();
    _original = _fingerprint();
  }

  @override
  void dispose() {
    _performedAt.dispose();
    _duration.dispose();
    _distance.dispose();
    _pace.dispose();
    for (final exercise in _exercises) {
      exercise.dispose();
    }
    for (final exercise in _removedExercises) {
      exercise.dispose();
    }
    for (final set in _removedSets) {
      set.dispose();
    }
    super.dispose();
  }

  double? _decimal(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));
  int get _unit => _category == 'swimming' ? 100 : 1000;

  DateTime? _parsedDate() {
    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$',
    ).firstMatch(_performedAt.text.trim());
    if (match == null) return null;
    final values = [for (var i = 1; i <= 5; i++) int.parse(match.group(i)!)];
    final date = DateTime(
      values[0],
      values[1],
      values[2],
      values[3],
      values[4],
    );
    if (date.year != values[0] ||
        date.month != values[1] ||
        date.day != values[2] ||
        date.hour != values[3] ||
        date.minute != values[4]) {
      return null;
    }
    return date;
  }

  void _recalculatePace() {
    if (_updatingPace) return;
    final seconds = int.tryParse(_duration.text);
    final distance = _decimal(_distance.text);
    _updatingPace = true;
    if (seconds != null && seconds > 0 && distance != null && distance > 0) {
      final paceSeconds = (seconds * _unit / distance).round();
      _pace.text =
          '${paceSeconds ~/ 60}:${(paceSeconds % 60).toString().padLeft(2, '0')}';
    } else {
      _pace.clear();
    }
    _updatingPace = false;
  }

  void _paceChanged() {
    if (_updatingPace || _category == 'strength') return;
    final parts = _pace.text.split(':');
    final minutes = parts.length == 2 ? int.tryParse(parts[0]) : null;
    final seconds = parts.length == 2 ? int.tryParse(parts[1]) : null;
    final duration = int.tryParse(_duration.text);
    if (minutes == null ||
        seconds == null ||
        seconds > 59 ||
        minutes * 60 + seconds <= 0 ||
        duration == null ||
        duration <= 0) {
      return;
    }
    _updatingPace = true;
    _distance.text = (duration * _unit / (minutes * 60 + seconds))
        .toStringAsFixed(2)
        .replaceAll('.', ',');
    _updatingPace = false;
  }

  String _fingerprint() => [
    _category,
    _performedAt.text,
    _duration.text,
    _distance.text,
    for (final exercise in _exercises) ...[
      exercise.id,
      exercise.name.text,
      exercise.group.text,
      for (final set in exercise.sets) ...[
        set.id,
        set.repetitions.text,
        set.load.text,
      ],
    ],
  ].join('|');

  List<Map<String, Object?>> _exercisePayload() => [
    for (final exercise in _exercises)
      {
        'name': exercise.name.text.trim(),
        'muscleGroup': exercise.group.text.trim(),
        'sets': [
          for (final set in exercise.sets)
            {
              'repetitions': int.parse(set.repetitions.text),
              'loadKg': _decimal(set.load.text),
            },
        ],
      },
  ];

  List<Map<String, Object?>> _originalExercises() => [
    for (final raw in widget.item['exercises'] as List? ?? const [])
      {
        'name': (raw as Map)['name'],
        'muscleGroup': raw['muscleGroup'],
        'sets': [
          for (final set in raw['sets'] as List? ?? const [])
            {
              'repetitions': (set as Map)['repetitions'],
              'loadKg': (set['loadKg'] as num).toDouble(),
            },
        ],
      },
  ];

  Future<bool> _leave() async {
    if (_saving) return false;
    if (_fingerprint() == _original) return true;
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('Descartar alterações?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Continuar editando'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Descartar'),
              ),
            ],
          ),
        ) ??
        false;
  }

  String? _validate() {
    final date = _parsedDate();
    if (date == null ||
        date.year < 2000 ||
        date.isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
      return 'Informe uma data e hora válidas.';
    }
    final duration = int.tryParse(_duration.text);
    if (duration == null ||
        duration < (_category == 'strength' ? 0 : 1) ||
        duration > 86400) {
      return 'Informe uma duração válida de até 86400 segundos.';
    }
    if (_category != 'strength') {
      final distance = _decimal(_distance.text);
      if (distance == null || distance < 0.01 || distance > 1000000) {
        return 'Informe uma distância válida.';
      }
      final paceParts = _pace.text.split(':');
      final paceMinutes = paceParts.length == 2
          ? int.tryParse(paceParts[0])
          : null;
      final paceSeconds = paceParts.length == 2
          ? int.tryParse(paceParts[1])
          : null;
      if (paceMinutes == null ||
          paceSeconds == null ||
          paceSeconds > 59 ||
          paceMinutes * 60 + paceSeconds <= 0) {
        return 'Informe um pace válido.';
      }
    } else {
      if (_exercises.length > 50) return 'Use até 50 exercícios.';
      for (final exercise in _exercises) {
        if (exercise.name.text.trim().length < 2 ||
            exercise.name.text.trim().length > 100 ||
            exercise.group.text.trim().length < 2 ||
            exercise.group.text.trim().length > 50) {
          return 'Confira nome e grupo muscular dos exercícios.';
        }
        if (exercise.sets.isEmpty || exercise.sets.length > 100) {
          return 'Use de 1 a 100 séries por exercício.';
        }
        for (final set in exercise.sets) {
          final reps = int.tryParse(set.repetitions.text);
          final load = _decimal(set.load.text);
          if (reps == null ||
              reps < 1 ||
              reps > 1000 ||
              load == null ||
              load < 0 ||
              load > 2000) {
            return totalLoadSetsInvalidMessage;
          }
        }
      }
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving) return;
    final error = _validate();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final oldCategory = widget.item['category'];
    if ((oldCategory == 'strength') != (_category == 'strength')) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Confirmar mudança de modalidade?'),
          content: Text(
            _category == 'strength'
                ? 'A distância e o pace deixam de se aplicar. O treino ficará sem exercícios até você adicioná-los.'
                : 'Os exercícios e as séries serão descartados ao salvar.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Continuar'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }
    final date = _parsedDate()!;
    final original = widget.item;
    final payload = <String, Object?>{};
    if (_category != original['category']) payload['category'] = _category;
    if (!date.isAtSameMomentAs(
      DateTime.parse(original['performed_at'] as String),
    )) {
      payload['performedAt'] = date.toUtc().toIso8601String();
    }
    final duration = int.parse(_duration.text);
    if (duration != original['duration_seconds']) {
      payload['durationSeconds'] = duration;
    }
    final distance = _category == 'strength' ? null : _decimal(_distance.text);
    if (distance != original['distance_meters']) {
      payload['distanceMeters'] = distance;
    }
    final exercises = _category == 'strength'
        ? _exercisePayload()
        : <Map<String, Object?>>[];
    if (jsonEncode(exercises) != jsonEncode(_originalExercises())) {
      payload['exercises'] = exercises;
    }
    if (payload.isEmpty) {
      setState(() => _allowPop = true);
      Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await ref
          .read(workoutApiProvider)
          .updateWorkout(widget.item['id'] as String, payload);
      if (!mounted) return;
      final history = ref.read(workoutHistoryProvider);
      history.replace(saved);
      await history.refresh(filter: history.category, preserve: true);
      if (!mounted) return;
      setState(() => _allowPop = true);
      Navigator.pop(context, saved);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Não foi possível salvar as alterações. Tente novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _allowPop,
    onPopInvokedWithResult: (didPop, _) async {
      if (!didPop && await _leave() && context.mounted) {
        setState(() => _allowPop = true);
        Navigator.pop(context);
      }
    },
    child: Scaffold(
      appBar: AppBar(title: const Text('Editar treino')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          DropdownButtonFormField<String>(
            key: const Key('historyCategoryField'),
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Modalidade'),
            items: [
              for (final entry in historyCategories.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: _saving
                ? null
                : (value) {
                    if (value != null) {
                      setState(() {
                        _category = value;
                        _recalculatePace();
                      });
                    }
                  },
          ),
          TextField(
            key: const Key('historyPerformedAtField'),
            controller: _performedAt,
            decoration: const InputDecoration(
              labelText: 'Data e hora (AAAA-MM-DD HH:MM)',
            ),
          ),
          TextField(
            key: const Key('historyDurationField'),
            controller: _duration,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Duração (segundos)'),
          ),
          if (_category != 'strength') ...[
            TextField(
              key: const Key('historyDistanceField'),
              controller: _distance,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Distância (m)'),
            ),
            TextField(
              key: const Key('historyPaceField'),
              controller: _pace,
              keyboardType: TextInputType.datetime,
              decoration: InputDecoration(
                labelText: 'Pace (min:seg/${_unit == 100 ? '100 m' : 'km'})',
              ),
            ),
          ] else ...[
            for (var i = 0; i < _exercises.length; i++) _exerciseEditor(i),
            TextButton(
              key: const Key('historyAddExerciseButton'),
              onPressed: () =>
                  setState(() => _exercises.add(_DraftExercise(null))),
              child: const Text('Adicionar exercício'),
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          FilledButton(
            key: const Key('historySaveButton'),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Salvando…' : 'Salvar alterações'),
          ),
          TextButton(
            onPressed: _saving
                ? null
                : () async {
                    if (await _leave() && context.mounted) {
                      setState(() => _allowPop = true);
                      Navigator.pop(context);
                    }
                  },
            child: const Text('Cancelar'),
          ),
        ],
      ),
    ),
  );

  Widget _exerciseEditor(int index) {
    final exercise = _exercises[index];
    return Column(
      key: Key('historyExercise_${exercise.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(color: AppColors.graphite),
        Text(
          'Exercício ${index + 1}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        TextField(
          controller: exercise.name,
          maxLength: 100,
          decoration: const InputDecoration(labelText: 'Nome do exercício'),
        ),
        TextField(
          controller: exercise.group,
          maxLength: 50,
          decoration: const InputDecoration(labelText: 'Grupo muscular'),
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: index == 0
                  ? null
                  : () => setState(() {
                      _exercises.removeAt(index);
                      _exercises.insert(index - 1, exercise);
                    }),
              child: const Text('Mover para cima'),
            ),
            TextButton(
              onPressed: index == _exercises.length - 1
                  ? null
                  : () => setState(() {
                      _exercises.removeAt(index);
                      _exercises.insert(index + 1, exercise);
                    }),
              child: const Text('Mover para baixo'),
            ),
            TextButton(
              onPressed: () => setState(() {
                _removedExercises.add(_exercises.removeAt(index));
              }),
              child: const Text('Remover exercício'),
            ),
          ],
        ),
        for (var j = 0; j < exercise.sets.length; j++) _setEditor(exercise, j),
        TextButton(
          key: Key('historyAddSet_${exercise.id}'),
          onPressed: () => setState(() => exercise.sets.add(_DraftSet(null))),
          child: const Text('Adicionar série'),
        ),
      ],
    );
  }

  Widget _setEditor(_DraftExercise exercise, int index) {
    final set = exercise.sets[index];
    return Padding(
      key: Key('historySet_${exercise.id}_${set.id}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Série ${index + 1}'),
          TextField(
            controller: set.repetitions,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Repetições'),
          ),
          Semantics(
            label: totalLoadSemanticsLabel,
            child: TextField(
              controller: set.load,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: totalLoadLabel,
                helperText: totalLoadHelp,
                helperMaxLines: 3,
              ),
            ),
          ),
          TextButton(
            onPressed: () =>
                setState(() => _removedSets.add(exercise.sets.removeAt(index))),
            child: const Text('Remover série'),
          ),
        ],
      ),
    );
  }
}
