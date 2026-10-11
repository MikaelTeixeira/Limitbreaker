import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../onboarding/application/onboarding_service.dart';

class SuggestedWorkoutScreen extends ConsumerWidget {
  const SuggestedWorkoutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestions = ref.watch(workoutSuggestionsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('SUGERIR TREINO')),
      body: suggestions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Não foi possível carregar as sugestões.'),
              TextButton(
                onPressed: () => ref.invalidate(workoutSuggestionsProvider),
                child: const Text('TENTAR NOVAMENTE'),
              ),
            ],
          ),
        ),
        data: (items) => ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            const SectionHeading(
              'Treinos para sua modalidade principal',
              eyebrow: 'Rotinas pré-definidas',
            ),
            const SizedBox(height: 12),
            for (final item in items)
              Card(
                color: AppColors.gold,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (item['title'] as String).toUpperCase(),
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(color: AppColors.voidBlack),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${item['focus']} · ${item['durationMinutes']} min',
                        style: const TextStyle(color: AppColors.voidBlack),
                      ),
                      const SizedBox(height: 12),
                      for (final step in item['steps'] as List)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            '• $step',
                            style: const TextStyle(color: AppColors.voidBlack),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 18),
            const Text(
              'Esta sugestão usa regras pré-definidas e não substitui avaliação profissional.',
            ),
          ],
        ),
      ),
    );
  }
}
