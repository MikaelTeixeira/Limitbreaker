import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../shared/data/local_api.dart';
import '../../../shared/models/models.dart';
import '../application/onboarding_service.dart';
import '../application/onboarding_submission.dart';
import '../domain/field_availability.dart';
import '../domain/questionnaires.dart';
import '../../legal/presentation/terms_screen.dart' show termsVersion;
import '../../auth/application/google_login_flow.dart';
import '../../auth/presentation/google_sign_in_button.dart';
import 'availability_field.dart';
import 'sport_priority_carousel.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.existingAccount = false});
  final bool existingAccount;
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pageController = PageController();
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _age = TextEditingController();
  final _height = TextEditingController();
  final _weight = TextEditingController();
  final _personalDescription = TextEditingController();
  final _familyDescription = TextEditingController();
  final _limitationRegion = TextEditingController();
  final _limitationType = TextEditingController();
  final _limitationIntensity = TextEditingController();
  final _limitationNote = TextEditingController();
  var _page = 0;
  var _saving = false;
  var _registered = false;
  var _loadingProfile = false;
  var _profileError = false;
  UserGoal? _goal;
  ActivityBaseline? _baseline;
  final _yes = <String, bool>{};
  final _perf = <String, String>{};
  String? _family;
  String? _limitation;
  var _sports = List<SportType?>.filled(3, null);
  var _consent = false;
  var _googleBusy = false;
  var _emailStatus = AvailabilityStatus.idle;
  var _usernameStatus = AvailabilityStatus.idle;

  static const _goalLabels = {
    UserGoal.gainMuscle: 'Ganhar massa muscular',
    UserGoal.loseFat: 'Perder gordura',
    UserGoal.conditioning: 'Melhorar condicionamento',
    UserGoal.sportsPerformance: 'Melhorar desempenho esportivo',
    UserGoal.health: 'Melhorar saúde',
    UserGoal.maintainFitness: 'Manter a forma',
  };

  @override
  void initState() {
    super.initState();
    if (widget.existingAccount) _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _loadingProfile = true;
      _profileError = false;
    });
    try {
      final profile = await ref
          .read(onboardingServiceProvider)
          .currentProfile();
      if (!mounted) return;
      // Conta criada pelo Google ainda não tem dados físicos (nulos).
      String text(Object? v) => v == null ? '' : '$v';
      _age.text = text(profile['age']);
      _height.text = text(profile['height_cm']);
      _weight.text = text(profile['weight_kg']);
    } catch (_) {
      if (mounted) setState(() => _profileError = true);
    } finally {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _name.dispose();
    _email.dispose();
    _username.dispose();
    _password.dispose();
    _age.dispose();
    _height.dispose();
    _weight.dispose();
    _personalDescription.dispose();
    _familyDescription.dispose();
    _limitationRegion.dispose();
    _limitationType.dispose();
    _limitationIntensity.dispose();
    _limitationNote.dispose();
    super.dispose();
  }

  Future<void> _signUpWithGoogle(String idToken) async {
    if (_googleBusy) return;
    setState(() => _googleBusy = true);
    final result = await loginWithGoogleToken(idToken);
    if (!mounted) return;
    setState(() => _googleBusy = false);
    if (result.route != null) {
      context.go(result.route!);
    } else {
      _message(result.error!);
    }
  }

  bool _validCurrent() {
    if (_page == 0 && !(_formKey.currentState?.validate() ?? false)) {
      return false;
    }
    if (_page == 0 &&
        !widget.existingAccount &&
        (_emailStatus == AvailabilityStatus.taken ||
            _usernameStatus == AvailabilityStatus.taken)) {
      _message('Corrija os dados já cadastrados para continuar.');
      return false;
    }
    if (_page == 1 && _goal == null) {
      _message('Escolha seu objetivo principal.');
      return false;
    }
    if (_page == 2 && _sports.any((sport) => sport == null)) {
      _message('Defina as três modalidades para o Ranking.');
      return false;
    }
    if (_page == 3 && _yes.length < readinessQuestions.length) {
      _message('Responda todas as perguntas de saúde.');
      return false;
    }
    if (_page == 3 && _baseline == null) {
      _message('Informe sua rotina de atividade.');
      return false;
    }
    if (_page == 4 && _perf.length < performanceQuestions.length) {
      _message('Responda todas as perguntas do questionário esportivo.');
      return false;
    }
    if (_page == 5 && _family == null) {
      _message('Selecione uma resposta provisória.');
      return false;
    }
    if (_page == 5 &&
        _family == 'Possuo uma condição' &&
        _familyDescription.text.trim().length < 3) {
      _message('Descreva a condição informada.');
      return false;
    }
    if (_page == 6 && _limitation == null) {
      _message('Informe se existe alguma limitação.');
      return false;
    }
    if (_page == 6 &&
        _limitation == 'Possuo uma limitação' &&
        (_limitationRegion.text.trim().length < 2 ||
            _limitationType.text.trim().length < 2 ||
            int.tryParse(_limitationIntensity.text) == null ||
            int.parse(_limitationIntensity.text) < 0 ||
            int.parse(_limitationIntensity.text) > 10)) {
      _message('Confira região, tipo e intensidade da limitação.');
      return false;
    }
    if (_page == 7 && !_consent) {
      _message('O aceite é necessário para continuar.');
      return false;
    }
    return true;
  }

  void _message(String value) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(value)));
  Future<void> _next() async {
    if (_saving || _loadingProfile || _profileError) return;
    if (!_validCurrent()) return;
    if (_page < 7) {
      await _pageController.nextPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      setState(() => _saving = true);
      try {
        final age = int.parse(_age.text);
        final height = double.parse(_height.text.replaceAll(',', '.'));
        final weight = double.parse(_weight.text.replaceAll(',', '.'));
        if (!widget.existingAccount && !_registered) {
          try {
            await LocalApi.instance.register(
              username: _username.text.trim(),
              email: _email.text.trim(),
              displayName: _name.text.trim(),
              password: _password.text,
              age: age,
              heightCm: height,
              weightKg: weight,
            );
            _registered = true;
          } on LocalApiException catch (error) {
            const accountCodes = {
              'duplicate_username',
              'duplicate_email',
              'validation_failed',
            };
            if (!accountCodes.contains(error.code)) rethrow;
            // Os dados de conta ficam na etapa 1; volta para o usuário corrigir.
            if (mounted) {
              _message(error.message);
              await _pageController.animateToPage(
                0,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
              );
            }
            return;
          }
        }
        final personal = [
          for (final q in readinessQuestions)
            HealthDisclosure(
              questionId: q.id,
              status: _yes[q.id] == true
                  ? DisclosureStatus.reported
                  : DisclosureStatus.noProblem,
              description: _yes[q.id] == true ? 'Respondeu sim.' : null,
            ),
        ];
        final family = HealthDisclosure(
          questionId: 'family_history',
          status: _family == 'Possuo uma condição'
              ? DisclosureStatus.reported
              : DisclosureStatus.noProblem,
          description: _family == 'Possuo uma condição'
              ? _familyDescription.text.trim()
              : null,
        );
        final submission = OnboardingSubmission(
          goal: _goal!,
          age: age,
          heightCm: height,
          weightKg: weight,
          sports: _sports.cast<SportType>(),
          personal: personal,
          family: [family],
          activityBaseline: _baseline!,
          requiresGentleTraining: _limitation == 'Possuo uma limitação',
          limitations: _limitation == 'Possuo uma limitação'
              ? [
                  PhysicalLimitation(
                    region: _limitationRegion.text.trim(),
                    type: _limitationType.text.trim(),
                    intensity: int.parse(_limitationIntensity.text),
                    note: _limitationNote.text.trim().isEmpty
                        ? null
                        : _limitationNote.text.trim(),
                  ),
                ]
              : const [],
          consentVersion: termsVersion,
          performance: Map.of(_perf),
        );
        await ref.read(onboardingServiceProvider).save(submission);
        if (mounted) context.go('/home');
      } on LocalApiException {
        if (mounted) {
          _message(
            _registered && !widget.existingAccount
                ? 'Conta criada, mas não foi possível salvar o perfil. Tente novamente.'
                : 'Não foi possível salvar. Tente novamente.',
          );
        }
      } on FormatException {
        if (mounted) _message('Confira idade, altura e peso.');
      } catch (_) {
        if (mounted) _message('Não foi possível concluir. Tente novamente.');
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      leading: _page == 0
          ? null
          : IconButton(
              tooltip: 'Voltar',
              onPressed: () => _pageController.previousPage(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
              ),
              icon: const Icon(Icons.arrow_back),
            ),
      title: Text(
        'ETAPA ${_page + 1} / 8',
        style: Theme.of(context).textTheme.labelSmall,
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : _confirmExit,
          child: const Text('SAIR'),
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(4),
        child: LinearProgressIndicator(
          value: (_page + 1) / 8,
          minHeight: 4,
          borderRadius: BorderRadius.circular(2),
          backgroundColor: AppColors.graphite,
          color: AppColors.frost,
        ),
      ),
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (_loadingProfile) const LinearProgressIndicator(),
          if (_profileError)
            ListTile(
              title: const Text('Não foi possível carregar o perfil.'),
              trailing: TextButton(
                onPressed: _loadProfile,
                child: const Text('TENTAR NOVAMENTE'),
              ),
            ),
          Expanded(
            child: PageView(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: (value) => setState(() => _page = value),
              children: [
                _Step(
                  title: 'VAMOS COMEÇAR\nSUA JORNADA.',
                  subtitle: widget.existingAccount
                      ? 'Confira seus dados básicos antes de continuar.'
                      : 'Crie seu acesso e preencha seus dados básicos uma única vez.',
                  child: Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        if (!widget.existingAccount) ...[
                          GoogleSignInButton(
                            label: 'Cadastrar com Google',
                            busy: _googleBusy,
                            enabled: !_saving,
                            onIdToken: _signUpWithGoogle,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'OU CRIE SEU ACESSO COM E-MAIL',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _name,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Nome de exibição',
                            ),
                            validator: (value) =>
                                value == null || value.trim().length < 2
                                ? 'Informe pelo menos 2 caracteres.'
                                : null,
                          ),
                          const SizedBox(height: 10),
                          AvailabilityTextField(
                            field: AvailabilityField.email,
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            label: 'E-mail',
                            hint: 'voce@exemplo.com',
                            validator: _emailValidator,
                            onStatusChanged: (s) => _emailStatus = s,
                          ),
                          const SizedBox(height: 10),
                          AvailabilityTextField(
                            field: AvailabilityField.username,
                            controller: _username,
                            label: 'Nome de usuário',
                            onStatusChanged: (s) => _usernameStatus = s,
                            validator: (value) =>
                                value == null || value.trim().length < 3
                                ? 'Informe pelo menos 3 caracteres.'
                                : value.trim().length > 30
                                ? 'Use no máximo 30 caracteres.'
                                : null,
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _password,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Senha',
                              hintText: 'Mínimo de 8 caracteres',
                            ),
                            validator: (value) =>
                                value == null || value.length < 8
                                ? 'A senha deve ter ao menos 8 caracteres.'
                                : null,
                          ),
                          const SizedBox(height: 10),
                        ],
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final ageField = TextFormField(
                              controller: _age,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Idade',
                              ),
                              validator: _positive,
                            );
                            final heightField = TextFormField(
                              controller: _height,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Altura (cm)',
                              ),
                              validator: _positive,
                            );
                            if (MediaQuery.textScalerOf(context).scale(16) >
                                    24 ||
                                constraints.maxWidth < 300) {
                              return Column(
                                children: [
                                  ageField,
                                  const SizedBox(height: 10),
                                  heightField,
                                ],
                              );
                            }
                            return Row(
                              children: [
                                Expanded(child: ageField),
                                const SizedBox(width: 10),
                                Expanded(child: heightField),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _weight,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Peso (kg)',
                          ),
                          validator: _positive,
                        ),
                      ],
                    ),
                  ),
                ),
                _Step(
                  title: 'QUAL É O SEU\nPRINCIPAL OBJETIVO?',
                  subtitle: 'Isso ajuda a personalizar seu ponto de partida.',
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _goalLabels.entries
                        .map(
                          (entry) => ChoiceChip(
                            label: Text(entry.value),
                            selected: _goal == entry.key,
                            onSelected: (_) =>
                                setState(() => _goal = entry.key),
                          ),
                        )
                        .toList(),
                  ),
                ),
                _Step(
                  title: 'SELECIONE SUAS\nMODALIDADES.',
                  subtitle:
                      'Deslize para escolher. O Ranking usará 75% da modalidade primária, 15% da secundária e 10% da terciária.',
                  child: SportPriorityCarousel(
                    selection: _sports,
                    onChanged: (selection) =>
                        setState(() => _sports = selection),
                  ),
                ),
                _Step(
                  title: 'SAÚDE GERAL',
                  subtitle:
                      'Questionário de prontidão adaptado (proposto, sem validação clínica). Não é diagnóstico; um "sim" apenas recomenda avaliação médica.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final q in readinessQuestions)
                        _YesNoQuestion(
                          text: q.text,
                          value: _yes[q.id],
                          onChanged: (v) => setState(() => _yes[q.id] = v),
                        ),
                      if (_yes.values.any((v) => v))
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: Text(
                            'Procure um médico antes de iniciar ou intensificar treinos.',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      const Text('Sua rotina de atividade'),
                      ChoiceChip(
                        label: const Text('Ativa'),
                        selected: _baseline == ActivityBaseline.active,
                        onSelected: (_) =>
                            setState(() => _baseline = ActivityBaseline.active),
                      ),
                      ChoiceChip(
                        label: const Text('Sedentária'),
                        selected: _baseline == ActivityBaseline.sedentary,
                        onSelected: (_) => setState(
                          () => _baseline = ActivityBaseline.sedentary,
                        ),
                      ),
                    ],
                  ),
                ),
                _Step(
                  title: 'QUESTIONÁRIO\nESPORTIVO',
                  subtitle:
                      'Suas respostas definem seu nível inicial (Ferro a Diamante) e seus gráficos.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final q in performanceQuestions)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                q.text,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final o in q.options)
                                    ChoiceChip(
                                      label: Text(o.label),
                                      selected: _perf[q.id] == o.id,
                                      onSelected: (_) =>
                                          setState(() => _perf[q.id] = o.id),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                _ChoiceStep(
                  title: 'HISTÓRICO FAMILIAR',
                  subtitle:
                      'Pergunta demonstrativa. As respostas serão tratadas como dados sensíveis.',
                  value: _family,
                  labels: const [
                    'Nenhuma condição relevante informada',
                    'Possuo uma condição',
                  ],
                  descriptionController: _familyDescription,
                  onChanged: (value) => setState(() => _family = value),
                ),
                _ChoiceStep(
                  title: 'LIMITAÇÕES FÍSICAS',
                  subtitle:
                      'O aplicativo não substitui acompanhamento médico ou profissional.',
                  value: _limitation,
                  labels: const ['Não possuo', 'Possuo uma limitação'],
                  extra: _limitation == 'Possuo uma limitação'
                      ? Column(
                          children: [
                            TextField(
                              controller: _limitationRegion,
                              maxLength: 50,
                              decoration: const InputDecoration(
                                labelText: 'Região',
                              ),
                            ),
                            TextField(
                              controller: _limitationType,
                              maxLength: 50,
                              decoration: const InputDecoration(
                                labelText: 'Tipo',
                              ),
                            ),
                            TextField(
                              controller: _limitationIntensity,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Intensidade (0 a 10)',
                              ),
                            ),
                            TextField(
                              controller: _limitationNote,
                              maxLength: 1000,
                              decoration: const InputDecoration(
                                labelText: 'Observação',
                              ),
                            ),
                          ],
                        )
                      : null,
                  onChanged: (value) => setState(() => _limitation = value),
                ),
                _Step(
                  title: 'TERMOS E\nCONSENTIMENTO',
                  subtitle:
                      'Documentos jurídicos provisórios — revisão legal pendente.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextButton.icon(
                        onPressed: () => context.push('/terms'),
                        icon: const Icon(Icons.description_outlined),
                        label: const Text(
                          'LER TERMOS E POLÍTICA DE PRIVACIDADE',
                        ),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _consent,
                        onChanged: (value) =>
                            setState(() => _consent = value ?? false),
                        title: const Text(
                          'Li e aceito os termos, a política de privacidade e o tratamento de dados, incluindo meus dados sensíveis de saúde.',
                        ),
                        subtitle: const Text(
                          'Versão 0.3 (rascunho). O app não substitui acompanhamento profissional e não é serviço de saúde.',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: FilledButton(
              onPressed: _saving || _loadingProfile || _profileError
                  ? null
                  : _next,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      _saving
                          ? 'SALVANDO...'
                          : _page == 7
                          ? 'CONCLUIR'
                          : 'CONTINUAR',
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_saving)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    const Icon(Icons.arrow_forward),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _confirmExit() async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair do cadastro?'),
        content: const Text('As informações desta etapa não serão salvas.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CONTINUAR'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('SAIR'),
          ),
        ],
      ),
    );
    if (shouldExit == true && mounted) context.go('/login');
  }
}

String? _positive(String? value) =>
    double.tryParse((value ?? '').replaceAll(',', '.')) == null ||
        double.parse((value ?? '').replaceAll(',', '.')) <= 0
    ? 'Informe um valor válido.'
    : null;

String? _emailValidator(String? value) {
  final email = value?.trim() ?? '';
  return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)
      ? null
      : 'Informe um e-mail válido.';
}

class _Step extends StatefulWidget {
  const _Step({
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title;
  final String subtitle;
  final Widget child;

  @override
  State<_Step> createState() => _StepState();
}

class _StepState extends State<_Step> {
  final _scrollController = ScrollController();
  var _canScrollDown = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateScrollState);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateScrollState());
  }

  void _updateScrollState() {
    if (!_scrollController.hasClients) return;
    final canScroll =
        _scrollController.position.pixels <
        _scrollController.position.maxScrollExtent - 8;
    if (canScroll != _canScrollDown && mounted) {
      setState(() => _canScrollDown = canScroll);
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_updateScrollState)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 18),
            Text(
              widget.title,
              style: Theme.of(context).textTheme.displayMedium,
            ),
            const SizedBox(height: 10),
            Text(widget.subtitle),
            const SizedBox(height: 28),
            widget.child,
            const SizedBox(height: 80),
          ],
        ),
      ),
      if (_canScrollDown)
        Positioned(
          right: AppSpacing.lg,
          bottom: AppSpacing.lg,
          child: FloatingActionButton.small(
            tooltip: 'Ir para o fim da página',
            onPressed: () => _scrollController.animateTo(
              _scrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOut,
            ),
            child: const Icon(Icons.keyboard_arrow_down),
          ),
        ),
    ],
  );
}

class _ChoiceStep extends StatelessWidget {
  const _ChoiceStep({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.descriptionController,
    this.extra,
    this.labels = const [
      'Nenhuma condição relevante informada',
      'Prefiro revisar depois',
    ],
  });
  final String title;
  final String subtitle;
  final String? value;
  final ValueChanged<String?> onChanged;
  final TextEditingController? descriptionController;
  final Widget? extra;
  final List<String> labels;
  @override
  Widget build(BuildContext context) => _Step(
    title: title,
    subtitle: subtitle,
    child: Column(
      children: [
        ...labels.map((label) {
          final selected = value == label;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              color: selected ? AppColors.graphite : null,
              child: ListTile(
                minTileHeight: 58,
                onTap: () => onChanged(label),
                leading: Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected ? AppColors.frost : AppColors.steel,
                ),
                title: Text(label),
              ),
            ),
          );
        }),
        if (descriptionController != null && value == labels.last)
          TextField(
            controller: descriptionController,
            maxLines: 3,
            maxLength: 1000,
            decoration: const InputDecoration(labelText: 'Descreva a condição'),
          ),
        ?extra,
      ],
    ),
  );
}

class _YesNoQuestion extends StatelessWidget {
  const _YesNoQuestion({
    required this.text,
    required this.value,
    required this.onChanged,
  });
  final String text;
  final bool? value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Não'),
              selected: value == false,
              onSelected: (_) => onChanged(false),
            ),
            ChoiceChip(
              label: const Text('Sim'),
              selected: value == true,
              onSelected: (_) => onChanged(true),
            ),
          ],
        ),
      ],
    ),
  );
}
