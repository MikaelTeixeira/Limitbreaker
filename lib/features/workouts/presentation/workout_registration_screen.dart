import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../domain/total_load.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../shared/data/local_api.dart';
import '../../../shared/models/models.dart';
import '../../../shared/repositories/repositories.dart';
import '../application/routine_providers.dart';
import '../../exercises/data/exercise_catalog.dart';

class WorkoutRegistrationScreen extends ConsumerStatefulWidget {
  const WorkoutRegistrationScreen({
    super.key,
    this.initialCategory,
    this.initialExercises,
  });
  final TrainingCategory? initialCategory;
  final List<Map<String, dynamic>>? initialExercises;

  @override
  ConsumerState<WorkoutRegistrationScreen> createState() =>
      _WorkoutRegistrationScreenState();
}

class _WorkoutRegistrationScreenState
    extends ConsumerState<WorkoutRegistrationScreen> {
  TrainingCategory? _category;
  StrengthMuscleGroup? _muscleGroup;
  final List<_ExerciseDraft> _exercises = [];
  final _duration = TextEditingController();
  final _distance = TextEditingController();
  final _pace = TextEditingController();
  String? _completedWorkoutId;
  bool _busy = false;
  bool _routineSaved = false;
  final _routineName = TextEditingController();

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
    for (final item
        in widget.initialExercises ?? const <Map<String, dynamic>>[]) {
      final sets = (item['sets'] as List?) ?? const [];
      _exercises.add(_ExerciseDraft.fromSnapshot(item, sets));
    }
  }

  @override
  void dispose() {
    _duration.dispose();
    _distance.dispose();
    _pace.dispose();
    _routineName.dispose();
    for (final draft in _exercises) {
      draft.dispose();
    }
    super.dispose();
  }

  Future<void> _finalizeStrength() async {
    if (_exercises.isEmpty || _exercises.any((item) => !item.isValid)) {
      _message(
        'Adicione ao menos um exercício com séries, repetições e carga total válidas.',
      );
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final workoutId = await ref.read(workoutApiProvider).createWorkout({
        'category': 'strength',
        'durationSeconds': 0,
        'exercises': _exercises
            .map(
              (item) => {
                'name': item.exercise.name,
                'muscleGroup': item.exercise.muscleGroup,
                'sets': item.sets
                    .map(
                      (set) => {
                        'repetitions': int.parse(set.repetitions.text),
                        'loadKg': double.parse(
                          set.load.text.replaceAll(',', '.'),
                        ),
                      },
                    )
                    .toList(),
              },
            )
            .toList(),
      });
      if (!mounted) return;
      setState(() => _completedWorkoutId = workoutId);
      _routineName.text = _exercises.first.exercise.muscleGroup;
    } catch (_) {
      if (mounted) {
        _message('Não foi possível salvar o treino. Tente novamente.');
      }
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    ref.invalidate(workoutSessionsProvider);
    ref.invalidate(lastStrengthWorkoutProvider);
  }

  Future<void> _finalizeActivity() async {
    final category = _category;
    final minutes = int.tryParse(_duration.text.trim());
    if (category == null || minutes == null || minutes <= 0) {
      _message('Informe uma duração válida.');
      return;
    }
    double? distanceKm;
    if (category == TrainingCategory.running ||
        category == TrainingCategory.cycling) {
      final paceMinutes = _parsePace(_pace.text);
      if (paceMinutes == null || paceMinutes <= 0) {
        _message('Informe o pace no formato min:seg por km.');
        return;
      }
      distanceKm = minutes / paceMinutes;
    } else {
      final metres = double.tryParse(_distance.text.replaceAll(',', '.'));
      if (metres == null || metres <= 0) {
        _message('Informe a distância nadada em metros.');
        return;
      }
      distanceKm = metres / 1000;
    }
    try {
      await ref.read(workoutApiProvider).createWorkout({
        'category': category.name,
        'durationSeconds': minutes * 60,
        'distanceMeters': distanceKm * 1000,
      });
    } catch (_) {
      if (mounted) {
        _message('Não foi possível salvar o treino. Tente novamente.');
      }
      return;
    }
    ref.invalidate(activitiesProvider);
    ref.invalidate(personalRecordsProvider);
    if (mounted) Navigator.of(context).pop();
  }

  double? _parsePace(String text) {
    final parts = text.trim().split(':');
    if (parts.length != 2) return null;
    final minutes = int.tryParse(parts[0]);
    final seconds = int.tryParse(parts[1]);
    if (minutes == null || seconds == null || seconds < 0 || seconds >= 60) {
      return null;
    }
    return minutes + seconds / 60;
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _saveRoutine() async {
    if (_busy) return;
    final name = _routineName.text.trim();
    if (name.length < 2 || name.length > 60) {
      _message('Use de 2 a 60 caracteres.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(workoutApiProvider)
          .saveRoutineFromWorkout(_completedWorkoutId!, name);
      ref.invalidate(savedRoutinesProvider);
      if (mounted) setState(() => _routineSaved = true);
    } on LocalApiException catch (error) {
      if (mounted) {
        _message(
          error.code == 'routine_name_taken'
              ? 'Você já tem uma rotina com esse nome. Escolha outro nome.'
              : 'Não foi possível salvar a rotina. Tente novamente.',
        );
      }
    } catch (_) {
      if (mounted) {
        _message('Não foi possível salvar a rotina. Tente novamente.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addExercise() async {
    final group = _muscleGroup;
    if (group == null) {
      _message('Escolha um grupo muscular antes de adicionar exercícios.');
      return;
    }
    final selected = await showModalBottomSheet<Exercise>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ExercisePicker(group: group),
    );
    if (selected == null ||
        _exercises.any((item) => item.exercise.id == selected.id)) {
      return;
    }
    setState(() => _exercises.add(_ExerciseDraft(selected)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('REGISTRAR TREINO')),
    body: ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        if (_completedWorkoutId != null) ...[
          Text(
            'Treino concluído.',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 16),
          if (_routineSaved) const Text('Rotina salva.'),
          if (!_routineSaved) ...[
            TextField(
              key: const Key('routineNameField'),
              controller: _routineName,
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'Nome da rotina'),
            ),
            FilledButton(
              key: const Key('saveAsRoutineButton'),
              onPressed: _busy ? null : _saveRoutine,
              child: const Text('Salvar como rotina'),
            ),
          ],
          TextButton(
            key: const Key('finishWorkoutButton'),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(_routineSaved ? 'Ver minhas rotinas' : 'Agora não'),
          ),
        ] else if (_category == null) ...[
          const SectionHeading(
            'Qual treino foi feito?',
            eyebrow: 'Escolha uma modalidade',
          ),
          const SizedBox(height: 12),
          ...TrainingCategory.values.map(
            (category) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: Icon(_iconFor(category)),
                  title: Text(category.label),
                  trailing: const Icon(Icons.arrow_forward),
                  onTap: () => setState(() => _category = category),
                ),
              ),
            ),
          ),
        ] else if (_category == TrainingCategory.strength)
          ..._strengthForm()
        else
          ..._activityForm(),
      ],
    ),
  );

  List<Widget> _strengthForm() => [
    const SectionHeading(
      'Grupo muscular',
      eyebrow: 'Selecione para buscar exercícios',
    ),
    const SizedBox(height: 10),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: StrengthMuscleGroup.values
          .map(
            (group) => ChoiceChip(
              label: Text(group.label),
              selected: _muscleGroup == group,
              onSelected: (_) => setState(() => _muscleGroup = group),
            ),
          )
          .toList(),
    ),
    const SizedBox(height: 24),
    SectionHeading('Exercícios', eyebrow: '${_exercises.length} adicionados'),
    const SizedBox(height: 10),
    if (_exercises.isEmpty)
      const _EmptyExercises()
    else
      ..._exercises.map(
        (draft) => _ExerciseEntry(
          draft: draft,
          onRemove: () => setState(() {
            draft.dispose();
            _exercises.remove(draft);
          }),
        ),
      ),
    OutlinedButton.icon(
      onPressed: _addExercise,
      icon: const Icon(Icons.add),
      label: const Text('ADICIONAR EXERCÍCIO'),
    ),
    const SizedBox(height: 16),
    FilledButton.icon(
      onPressed: _busy ? null : _finalizeStrength,
      key: const Key('completeStrengthWorkoutButton'),
      icon: const Icon(Icons.check),
      label: const Text('FINALIZAR TREINO'),
    ),
  ];

  List<Widget> _activityForm() {
    final isSwim = _category == TrainingCategory.swimming;
    return [
      SectionHeading(_category!.label, eyebrow: 'Dados do treino'),
      const SizedBox(height: 14),
      TextField(
        controller: _duration,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Duração (minutos)'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: isSwim ? _distance : _pace,
        keyboardType: isSwim
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.datetime,
        decoration: InputDecoration(
          labelText: isSwim ? 'Distância nadada (metros)' : 'Pace (min:seg/km)',
          hintText: isSwim ? 'Ex.: 1000' : 'Ex.: 05:30',
        ),
      ),
      const SizedBox(height: 18),
      FilledButton.icon(
        onPressed: _finalizeActivity,
        icon: const Icon(Icons.check),
        label: const Text('FINALIZAR TREINO'),
      ),
    ];
  }

  IconData _iconFor(TrainingCategory category) => switch (category) {
    TrainingCategory.strength => Icons.fitness_center,
    TrainingCategory.running => Icons.directions_run,
    TrainingCategory.cycling => Icons.directions_bike,
    TrainingCategory.swimming => Icons.pool,
  };
}

class _ExerciseDraft {
  _ExerciseDraft(this.exercise)
    : sets = [_SetDraft(10, 0), _SetDraft(10, 0), _SetDraft(10, 0)];
  _ExerciseDraft.fromSnapshot(Map<String, dynamic> item, List<dynamic> snapshot)
    : exercise = Exercise(
        id: '${item['name']}-${item['muscleGroup']}',
        name: item['name'] as String,
        muscleGroup: item['muscleGroup'] as String,
      ),
      sets = snapshot.map((set) {
        final data = Map<String, dynamic>.from(set as Map);
        return _SetDraft(
          (data['repetitions'] as num).toInt(),
          (data['loadKg'] as num).toDouble(),
        );
      }).toList();
  final Exercise exercise;
  final List<_SetDraft> sets;

  bool get isValid {
    return sets.isNotEmpty &&
        sets.length <= 100 &&
        sets.every((set) => set.isValid);
  }

  PerformedExercise toPerformedExercise() => PerformedExercise(
    exercise: exercise,
    sets: sets
        .map(
          (set) => ExerciseSet(
            repetitions: int.parse(set.repetitions.text),
            loadKg: double.parse(set.load.text.replaceAll(',', '.')),
          ),
        )
        .toList(),
  );

  void dispose() {
    for (final set in sets) {
      set.dispose();
    }
  }
}

class _SetDraft {
  _SetDraft(int repetitions, double loadKg)
    : repetitions = TextEditingController(text: '$repetitions'),
      load = TextEditingController(text: '$loadKg');
  final TextEditingController repetitions;
  final TextEditingController load;
  bool get isValid {
    final reps = int.tryParse(repetitions.text);
    final kg = double.tryParse(load.text.replaceAll(',', '.'));
    return reps != null &&
        reps >= 1 &&
        reps <= 1000 &&
        kg != null &&
        kg >= 0 &&
        kg <= 2000;
  }

  void dispose() {
    repetitions.dispose();
    load.dispose();
  }
}

class _ExerciseEntry extends StatefulWidget {
  const _ExerciseEntry({required this.draft, required this.onRemove});
  final _ExerciseDraft draft;
  final VoidCallback onRemove;

  @override
  State<_ExerciseEntry> createState() => _ExerciseEntryState();
}

class _ExerciseEntryState extends State<_ExerciseEntry> {
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _PendingImage(),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.draft.exercise.name,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
              IconButton(
                onPressed: widget.onRemove,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const _TotalLoadHelp(),
          const SizedBox(height: 8),
          ...widget.draft.sets.asMap().entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SizedBox(width: 32, child: Text('${entry.key + 1}')),
                  _NumberField(
                    controller: entry.value.repetitions,
                    label: 'Repetições',
                  ),
                  const SizedBox(width: 8),
                  _NumberField(
                    controller: entry.value.load,
                    label: totalLoadLabel,
                    decimal: true,
                    semanticsLabel: totalLoadSemanticsLabel,
                  ),
                  IconButton(
                    key: Key(
                      'removeSet_${widget.draft.exercise.id}_${entry.key}',
                    ),
                    tooltip: 'Remover série',
                    onPressed: widget.draft.sets.length <= 1
                        ? null
                        : () => setState(() {
                            widget.draft.sets.removeAt(entry.key).dispose();
                          }),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                ],
              ),
            ),
          ),
          TextButton.icon(
            key: Key('addSet_${widget.draft.exercise.id}'),
            onPressed: widget.draft.sets.length >= 100
                ? null
                : () => setState(() {
                    widget.draft.sets.add(_SetDraft(10, 0));
                  }),
            icon: const Icon(Icons.add),
            label: const Text('Adicionar série'),
          ),
        ],
      ),
    ),
  );
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.controller,
    required this.label,
    this.decimal = false,
    this.semanticsLabel,
  });
  final TextEditingController controller;
  final String label;
  final bool decimal;
  final String? semanticsLabel;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      label: semanticsLabel,
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        decoration: InputDecoration(labelText: label),
      ),
    ),
  );
}

/// Ajuda permanente sobre carga total (não depende de tooltip).
class _TotalLoadHelp extends StatelessWidget {
  const _TotalLoadHelp();
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.only(top: 2),
        child: Icon(Icons.info_outline, size: 16, color: AppColors.steel),
      ),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          totalLoadHelp,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    ],
  );
}

class _PendingImage extends StatelessWidget {
  const _PendingImage();
  @override
  Widget build(BuildContext context) => Container(
    width: 56,
    height: 56,
    color: AppColors.bone,
    alignment: Alignment.center,
    child: const Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.image_outlined, size: 18, color: AppColors.steel),
        Text(
          'IMAGEM\nPENDENTE',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 7,
            fontWeight: FontWeight.w800,
            color: AppColors.steel,
          ),
        ),
      ],
    ),
  );
}

class _EmptyExercises extends StatelessWidget {
  const _EmptyExercises();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: 14),
    child: Text(
      'Nenhum exercício adicionado. Escolha um grupo e pesquise pelo nome.',
    ),
  );
}

class _ExercisePicker extends StatefulWidget {
  const _ExercisePicker({required this.group});
  final StrengthMuscleGroup group;
  @override
  State<_ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<_ExercisePicker> {
  var _query = '';
  @override
  Widget build(BuildContext context) {
    final items = ExerciseCatalog.strengthExercises[widget.group]!
        .where((item) => item.name.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              autofocus: true,
              onChanged: (value) => setState(() => _query = value),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'Pesquisar exercício',
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: items
                    .map(
                      (item) => ListTile(
                        title: Text(item.name),
                        subtitle: Text(item.muscleGroup),
                        onTap: () => Navigator.pop(context, item),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
