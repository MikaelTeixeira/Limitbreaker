import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../shared/data/local_api.dart';
import '../application/achievements_providers.dart';
import '../domain/checkpoint.dart';
import '../domain/official_achievements.dart';

class AchievementsScreen extends ConsumerWidget {
  const AchievementsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final official = ref.watch(officialAchievementsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('CONQUISTAS')),
      // Lista curta: Column dentro de rolagem mantém tudo construído, então a
      // ação de criar checkpoint existe na árvore (leitores de tela, 200%).
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._officialSection(context, ref, official),
            const SizedBox(height: 28),
            const _CheckpointsSection(),
          ],
        ),
      ),
    );
  }

  List<Widget> _officialSection(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<OfficialAchievement>> official,
  ) {
    return official.when(
      loading: () => const [Center(child: CircularProgressIndicator())],
      error: (_, _) => [
        _RetryCard(
          message: 'Não foi possível carregar suas conquistas.',
          onRetry: () => ref.invalidate(officialAchievementsProvider),
        ),
      ],
      data: (items) {
        final unlocked = items.where((a) => a.unlocked).toList();
        final progress = items.where((a) => !a.unlocked).toList();
        return [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            children: [
              Text(
                '${totalOfficialPoints(items)}',
                style: Theme.of(context).textTheme.displayLarge,
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('pontos oficiais'),
              ),
            ],
          ),
          const Text(
            'Somente conquistas oficiais contam pontos. A ligação com o ranking ainda está pendente.',
          ),
          const SizedBox(height: 28),
          const SectionHeading('Desbloqueadas', eyebrow: 'Progresso oficial'),
          const SizedBox(height: 12),
          if (unlocked.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.military_tech_outlined),
                title: Text('Nenhuma conquista desbloqueada ainda'),
                subtitle: Text('Registre treinos para desbloquear.'),
              ),
            ),
          for (final a in unlocked)
            Card(
              child: ListTile(
                minTileHeight: 56,
                leading: const Icon(
                  Icons.military_tech,
                  color: AppColors.frost,
                ),
                title: Text(
                  a.title,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                subtitle: Text('OFICIAL · +${a.points} PTS'),
              ),
            ),
          const SizedBox(height: 28),
          const SectionHeading('Em progresso', eyebrow: 'Próximas metas'),
          const SizedBox(height: 12),
          if (progress.isEmpty)
            const Card(
              child: ListTile(
                title: Text('Todas as conquistas desbloqueadas.'),
              ),
            ),
          for (final a in progress) _ProgressCard(achievement: a),
        ];
      },
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.achievement});
  final OfficialAchievement achievement;

  @override
  Widget build(BuildContext context) {
    final a = achievement;
    return Semantics(
      label:
          '${a.title}, ${a.current} de ${a.target}, ${a.points} pontos. ${a.description}',
      excludeSemantics: true,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                a.title,
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 2),
              Text(a.description),
              const SizedBox(height: 10),
              LinearProgressIndicator(value: a.fraction, minHeight: 8),
              const SizedBox(height: 6),
              Text(
                '${a.current}/${a.target} · +${a.points} PTS',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RetryCard extends StatelessWidget {
  const _RetryCard({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: onRetry,
            child: const Text('Tentar novamente'),
          ),
        ],
      ),
    ),
  );
}

class _CheckpointsSection extends ConsumerStatefulWidget {
  const _CheckpointsSection();
  @override
  ConsumerState<_CheckpointsSection> createState() =>
      _CheckpointsSectionState();
}

class _CheckpointsSectionState extends ConsumerState<_CheckpointsSection> {
  bool _busy = false;

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<void> Function() action, String failure) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(checkpointsProvider);
    } on LocalApiException catch (error) {
      _say(
        error.code == 'checkpoint_limit_reached'
            ? 'Limite de 50 checkpoints atingido. Exclua algum para criar outro.'
            : failure,
      );
    } catch (_) {
      _say(failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    final data = await showDialog<_CheckpointForm>(
      context: context,
      builder: (_) => const _CheckpointDialog(),
    );
    if (data == null) return;
    await _run(
      () => LocalApi.instance.createCheckpoint(
        title: data.title,
        targetValue: data.target,
        unit: data.unit,
      ),
      'Não foi possível criar o checkpoint. Confira os dados e tente de novo.',
    );
  }

  Future<void> _progress(Checkpoint c) async {
    final data = await showDialog<_CheckpointForm>(
      context: context,
      builder: (_) => _CheckpointDialog(existing: c),
    );
    if (data == null) return;
    await _run(
      () =>
          LocalApi.instance.updateCheckpoint(c.id, currentValue: data.current),
      'Não foi possível atualizar o progresso. Tente de novo.',
    );
  }

  Future<void> _delete(Checkpoint c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir checkpoint?'),
        content: Text(
          '"${c.title}" será removido. Esta ação não pode ser desfeita.',
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(
      () => LocalApi.instance.deleteCheckpoint(c.id),
      'Não foi possível excluir o checkpoint. Tente de novo.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(checkpointsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeading(
          'Checkpoints pessoais',
          eyebrow: 'Não alteram o ranking',
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            minTileHeight: 56,
            leading: const Icon(Icons.add),
            title: const Text('CRIAR CHECKPOINT'),
            subtitle: const Text('Defina metas pessoais.'),
            enabled: !_busy,
            onTap: _create,
          ),
        ),
        items.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => _RetryCard(
            message: 'Não foi possível carregar seus checkpoints.',
            onRetry: () => ref.invalidate(checkpointsProvider),
          ),
          data: (list) => list.isEmpty
              ? const Card(
                  child: ListTile(
                    leading: Icon(Icons.flag_outlined),
                    title: Text('Nenhum checkpoint criado'),
                    subtitle: Text('Crie uma meta pessoal para acompanhar.'),
                  ),
                )
              : Column(
                  children: [
                    for (final c in list)
                      _CheckpointCard(
                        checkpoint: c,
                        busy: _busy,
                        onProgress: () => _progress(c),
                        onDelete: () => _delete(c),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _CheckpointCard extends StatelessWidget {
  const _CheckpointCard({
    required this.checkpoint,
    required this.busy,
    required this.onProgress,
    required this.onDelete,
  });
  final Checkpoint checkpoint;
  final bool busy;
  final VoidCallback onProgress;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = checkpoint;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(c.title, style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Semantics(
              label:
                  'Progresso de ${c.title}: ${c.progressLabel}${c.completed ? ', concluído' : ''}',
              excludeSemantics: true,
              child: LinearProgressIndicator(value: c.fraction, minHeight: 8),
            ),
            const SizedBox(height: 6),
            Text(
              c.completed ? '${c.progressLabel} · CONCLUÍDO' : c.progressLabel,
              style: Theme.of(context).textTheme.labelSmall,
            ),
            Wrap(
              children: [
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: busy ? null : onProgress,
                  child: const Text('Atualizar progresso'),
                ),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: busy ? null : onDelete,
                  child: const Text('Excluir'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckpointForm {
  const _CheckpointForm({
    required this.title,
    required this.target,
    required this.current,
    this.unit,
  });
  final String title;
  final double target;
  final double current;
  final String? unit;
}

/// Cria (sem [existing]) ou atualiza o progresso (com [existing]).
class _CheckpointDialog extends StatefulWidget {
  const _CheckpointDialog({this.existing});
  final Checkpoint? existing;
  @override
  State<_CheckpointDialog> createState() => _CheckpointDialogState();
}

class _CheckpointDialogState extends State<_CheckpointDialog> {
  final _title = TextEditingController();
  final _target = TextEditingController();
  final _unit = TextEditingController();
  final _current = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final c = widget.existing;
    if (c != null) {
      _current.text = c.currentValue == c.currentValue.roundToDouble()
          ? c.currentValue.round().toString()
          : c.currentValue.toString();
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _target.dispose();
    _unit.dispose();
    _current.dispose();
    super.dispose();
  }

  double? _parse(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  void _submit() {
    final existing = widget.existing;
    if (existing != null) {
      final current = _parse(_current.text);
      if (current == null || current < 0) {
        setState(() => _error = 'Informe um valor igual ou maior que zero.');
        return;
      }
      Navigator.of(context).pop(
        _CheckpointForm(
          title: existing.title,
          target: existing.targetValue,
          current: current,
        ),
      );
      return;
    }
    final title = _title.text.trim();
    final target = _parse(_target.text);
    final unit = _unit.text.trim();
    if (title.length < 2 || title.length > 80) {
      setState(() => _error = 'O título deve ter de 2 a 80 caracteres.');
    } else if (target == null || target <= 0) {
      setState(() => _error = 'A meta deve ser maior que zero.');
    } else if (unit.length > 20) {
      setState(() => _error = 'A unidade deve ter até 20 caracteres.');
    } else {
      Navigator.of(context).pop(
        _CheckpointForm(
          title: title,
          target: target,
          current: 0,
          unit: unit.isEmpty ? null : unit,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    return AlertDialog(
      title: Text(
        existing == null ? 'Criar checkpoint' : 'Atualizar progresso',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (existing == null) ...[
              TextField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Título'),
                textInputAction: TextInputAction.next,
              ),
              TextField(
                controller: _target,
                decoration: const InputDecoration(labelText: 'Meta'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
              ),
              TextField(
                controller: _unit,
                decoration: const InputDecoration(
                  labelText: 'Unidade (opcional)',
                ),
              ),
            ] else
              TextField(
                controller: _current,
                decoration: InputDecoration(
                  labelText:
                      'Valor atual (meta ${existing.progressLabel.split(' / ').last})',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _submit,
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
