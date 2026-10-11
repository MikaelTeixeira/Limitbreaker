import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../auth/application/session_destination.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});
  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _leaving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: 1,
    );
  }

  Future<void> _enter() async {
    if (_leaving) return;
    setState(() {
      _leaving = true;
      _error = null;
    });
    try {
      final destination = await ref.read(sessionDestinationProvider).resolve();
      if (!mounted) return;
      await _controller.reverse();
      if (mounted) context.go(destination);
    } catch (_) {
      if (mounted) {
        setState(() {
          _leaving = false;
          _error = 'Não foi possível retomar a sessão. Tente novamente.';
        });
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Semantics(
      button: true,
      label: 'Entrar no Limit Breaker',
      child: InkWell(
        onTap: _leaving ? null : _enter,
        focusColor: AppColors.gold.withValues(alpha: .25),
        child: FadeTransition(
          opacity: _controller,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandMark(),
                  const SizedBox(height: 12),
                  const Expanded(child: FocusSilhouette()),
                  const SizedBox(height: 12),
                  Text.rich(
                    const TextSpan(
                      text: 'SUPERE.\nREGISTRE.\n',
                      children: [
                        TextSpan(
                          text: 'EVOLUA.',
                          style: TextStyle(color: AppColors.gold),
                        ),
                      ],
                    ),
                    style: Theme.of(context).textTheme.displayLarge,
                  ),
                  const SizedBox(height: 12),
                  if (_error != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.danger),
                      ),
                    ),
                  if (_leaving)
                    Semantics(
                      liveRegion: true,
                      label: 'Verificando sessão',
                      child: const LinearProgressIndicator(),
                    ),
                  Row(
                    children: [
                      Text(
                        'TOQUE PARA ENTRAR',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const Spacer(),
                      const Icon(Icons.arrow_forward, size: 18),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const BrandMark(compact: true),
                    const SizedBox(height: 24),
                    const Expanded(child: FocusSilhouette()),
                    Text(
                      'BEM-VINDO AO\nLIMIT BREAKER',
                      style: Theme.of(context).textTheme.displayMedium,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Sua evolução começa com um registro honesto. Defina seu ponto de partida e avance no seu ritmo.',
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: () => context.go('/onboarding'),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [Text('COMEÇAR'), Icon(Icons.arrow_forward)],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
