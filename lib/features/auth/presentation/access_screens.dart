import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../shared/data/local_api.dart';
import '../../onboarding/application/onboarding_service.dart';
import '../application/google_login_flow.dart';
import 'google_sign_in_button.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  var _obscurePassword = true;
  var _saving = false;
  var _googleBusy = false;
  String? _error;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _loginWithGoogle(String idToken) async {
    if (_googleBusy) return;
    setState(() => _googleBusy = true);
    final result = await loginWithGoogleToken(idToken);
    if (!mounted) return;
    setState(() => _googleBusy = false);
    if (result.route != null) {
      context.go(result.route!);
    } else {
      setState(() => _error = result.error);
    }
  }

  Future<void> _login() async {
    if (_saving) return;
    if (_identifier.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Informe usuário/e-mail e senha.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final isAdministrator = await LocalApi.instance.login(
        _identifier.text.trim(),
        _password.text,
      );
      final hasOnboarding = isAdministrator
          ? true
          : await ref.read(onboardingServiceProvider).isComplete();
      if (!mounted) return;
      context.go(
        isAdministrator
            ? '/admin'
            : hasOnboarding
            ? '/home'
            : '/onboarding',
      );
    } on LocalApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Não foi possível entrar. Tente novamente.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const BrandMark(compact: true),
            const SizedBox(height: AppSpacing.xl),
            Text(
              'ENTRE NO\nLIMIT BREAKER',
              style: Theme.of(context).textTheme.displayMedium,
            ),
            const SizedBox(height: 12),
            const Text('Use seu nome de usuário ou e-mail e sua senha.'),
            const SizedBox(height: 20),
            TextField(
              controller: _identifier,
              autofillHints: const [
                AutofillHints.username,
                AutofillHints.email,
              ],
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Nome de usuário ou e-mail',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _password,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _login(),
              obscureText: _obscurePassword,
              decoration: InputDecoration(
                labelText: 'Senha',
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Mostrar senha' : 'Ocultar senha',
                  icon: Icon(
                    _obscurePassword ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            FilledButton(
              onPressed: _saving ? null : _login,
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [Text('ENTRAR'), Icon(Icons.login)],
              ),
            ),
            TextButton(
              onPressed: () => context.go('/register'),
              child: const Text('AINDA NÃO TEM CONTA? CRIAR PERFIL'),
            ),
            const SizedBox(height: 8),
            GoogleSignInButton(
              enabled: !_saving,
              busy: _googleBusy,
              onIdToken: _loginWithGoogle,
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    ),
  );
}
