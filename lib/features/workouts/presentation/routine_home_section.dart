import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../shared/data/local_api.dart';
import '../application/routine_providers.dart';

class RoutineHomeSection extends ConsumerStatefulWidget {
  const RoutineHomeSection({super.key});

  @override
  ConsumerState<RoutineHomeSection> createState() => _RoutineHomeSectionState();
}

class _RoutineHomeSectionState extends ConsumerState<RoutineHomeSection> {
  final Set<String> _hidden = {};
  String? _starting;
  String? _lineError;
  bool _repeating = false;
  bool _repeatError = false;

  void _notice(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  List<Map<String, dynamic>> _exercises(Map<String, dynamic> source) =>
      (source['exercises'] as List? ?? const [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

  bool _openDraft(Map<String, dynamic> source) {
    final exercises = _exercises(source);
    if (exercises.isEmpty ||
        exercises.any(
          (item) => item['sets'] is! List || (item['sets'] as List).isEmpty,
        )) {
      _notice('Esta rotina não pode ser iniciada agora.');
      return false;
    }
    context.push('/workouts/register?category=strength', extra: exercises);
    return true;
  }

  Future<void> _repeat() async {
    if (_repeating) return;
    setState(() => _repeating = true);
    try {
      final workout = await ref.read(workoutApiProvider).lastStrengthWorkout();
      if (!mounted) return;
      if (workout == null) {
        ref.invalidate(lastStrengthWorkoutProvider);
        return;
      }
      _openDraft(workout);
    } catch (_) {
      if (mounted) setState(() => _repeatError = true);
    } finally {
      if (mounted) setState(() => _repeating = false);
    }
  }

  Future<void> _rename(Map<String, dynamic> routine) async {
    final name = TextEditingController(text: routine['name'] as String);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Renomear rotina'),
        content: TextField(
          key: const Key('renameRoutineField'),
          controller: name,
          maxLength: 60,
          decoration: const InputDecoration(labelText: 'Nome da rotina'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          TextButton(
            key: const Key('confirmRenameRoutineButton'),
            onPressed: () => Navigator.pop(dialogContext, name.text.trim()),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    // Sem dispose manual: o campo ainda usa o controlador durante a animação
    // de saída do diálogo; sem ouvintes, ele é coletado normalmente.
    if (result == null || !mounted) return;
    if (result.length < 2 || result.length > 60) {
      _notice('Use de 2 a 60 caracteres.');
      return;
    }
    try {
      await ref
          .read(workoutApiProvider)
          .renameRoutine(routine['id'] as String, result);
      ref.invalidate(savedRoutinesProvider);
    } on LocalApiException catch (error) {
      if (mounted) {
        _notice(
          error.code == 'routine_name_taken'
              ? 'Você já tem uma rotina com esse nome. Escolha outro nome.'
              : 'Não foi possível renomear a rotina. Tente novamente.',
        );
      }
    } catch (_) {
      if (mounted) {
        _notice('Não foi possível renomear a rotina. Tente novamente.');
      }
    }
  }

  Future<void> _delete(Map<String, dynamic> routine) async {
    final id = routine['id'] as String;
    setState(() => _hidden.add(id));
    try {
      await ref.read(workoutApiProvider).deleteRoutine(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Rotina excluída'),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'Desfazer',
            onPressed: () => _restore(id),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _hidden.remove(id));
      _notice('Não foi possível excluir a rotina. Tente novamente.');
    }
  }

  Future<void> _restore(String id) async {
    try {
      await ref.read(workoutApiProvider).restoreRoutine(id);
      if (!mounted) return;
      setState(() => _hidden.remove(id));
      ref.invalidate(savedRoutinesProvider);
      _notice('Rotina restaurada.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _hidden.remove(id));
      ref.invalidate(savedRoutinesProvider);
      _notice('Não foi possível restaurar a rotina. Tente novamente.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = ref.watch(lastStrengthWorkoutProvider);
    final routines = ref.watch(savedRoutinesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_repeatError)
          _RetryState(
            message: 'Não foi possível carregar seu último treino.',
            onRetry: () {
              setState(() => _repeatError = false);
              ref.invalidate(lastStrengthWorkoutProvider);
            },
          )
        else
          last.when(
            loading: () => const SizedBox(
              height: 54,
              child: Center(child: Text('Carregando treinos…')),
            ),
            error: (_, _) => _RetryState(
              message: 'Não foi possível carregar seu último treino.',
              onRetry: () => ref.invalidate(lastStrengthWorkoutProvider),
            ),
            data: (workout) => workout == null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Seu próximo treino começa aqui.'),
                      TextButton(
                        key: const Key('noLastWorkoutRegisterButton'),
                        onPressed: () => context.push(
                          '/workouts/register?category=strength',
                        ),
                        child: const Text('Registrar treino'),
                      ),
                    ],
                  )
                : FilledButton.icon(
                    key: const Key('repeatLastWorkoutButton'),
                    onPressed: _repeating ? null : _repeat,
                    icon: _repeating
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.replay, color: AppColors.frost),
                    label: const Text('Repetir último treino'),
                  ),
          ),
        const SizedBox(height: 24),
        const SectionHeading('Minhas rotinas'),
        const SizedBox(height: 12),
        routines.when(
          loading: () => const SizedBox(
            height: 80,
            child: Center(child: Text('Carregando rotinas…')),
          ),
          error: (_, _) => _RetryState(
            message: 'Não foi possível carregar suas rotinas.',
            onRetry: () => ref.invalidate(savedRoutinesProvider),
          ),
          data: (items) {
            final visible = items
                .where((item) => !_hidden.contains(item['id']))
                .toList();
            if (visible.isEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Ainda não há rotinas salvas.'),
                  const Text(
                    'Conclua um treino de musculação para salvar sua primeira rotina.',
                  ),
                  TextButton(
                    key: const Key('emptyRoutinesRegisterButton'),
                    onPressed: () =>
                        context.push('/workouts/register?category=strength'),
                    child: const Text('Registrar treino'),
                  ),
                ],
              );
            }
            return Column(
              children: visible.map((routine) {
                final id = routine['id'] as String;
                final exercises = _exercises(routine);
                final groups = exercises
                    .map((item) => item['muscleGroup'] as String)
                    .toSet()
                    .join(' · ');
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        routine['name'] as String,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text('${exercises.length} exercícios · $groups'),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton(
                            key: Key('startRoutine_$id'),
                            onPressed: _starting == id
                                ? null
                                : () {
                                    setState(() {
                                      _starting = id;
                                      _lineError = null;
                                    });
                                    final opened = _openDraft(routine);
                                    setState(() {
                                      _starting = null;
                                      _lineError = opened ? null : id;
                                    });
                                  },
                            child: Text('Iniciar treino: ${routine['name']}'),
                          ),
                          PopupMenuButton<String>(
                            key: Key('routineMenu_$id'),
                            tooltip: 'Mais opções para ${routine['name']}',
                            onSelected: (action) => action == 'rename'
                                ? _rename(routine)
                                : _delete(routine),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'rename',
                                child: Text('Renomear'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Excluir rotina'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (_lineError == id)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Esta rotina não pode ser iniciada agora.',
                            ),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _lineError = null),
                              child: const Text('Voltar às rotinas'),
                            ),
                          ],
                        ),
                      const Divider(color: AppColors.graphite),
                    ],
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

class _RetryState extends StatelessWidget {
  const _RetryState({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(message),
      TextButton(onPressed: onRetry, child: const Text('Tentar novamente')),
    ],
  );
}
