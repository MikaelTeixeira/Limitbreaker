import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';

enum StateCardKind { loading, error, empty, success }

/// Estado reutilizável com anúncio semântico e recuperação quando há erro.
class StateCard extends StatelessWidget {
  const StateCard.loading({super.key, this.message = 'Carregando dados…'})
    : kind = StateCardKind.loading,
      onRetry = null;

  const StateCard.error({
    super.key,
    required this.message,
    required this.onRetry,
  }) : kind = StateCardKind.error;

  const StateCard.empty({super.key, required this.message})
    : kind = StateCardKind.empty,
      onRetry = null;

  const StateCard.success({super.key, required this.message})
    : kind = StateCardKind.success,
      onRetry = null;

  final StateCardKind kind;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (kind == StateCardKind.loading) ...[
              const Icon(Icons.hourglass_empty, color: AppColors.gold),
              const SizedBox(height: AppSpacing.sm),
            ],
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: onRetry,
                child: const Text('TENTAR NOVAMENTE'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
