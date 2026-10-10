import 'onboarding_data.dart';

/// Resultado da validação: dados válidos ou mapa campo → mensagem fixa.
///
/// As mensagens nunca repetem o valor recebido, pois ele pode ser dado de saúde.
class OnboardingParse {
  const OnboardingParse.ok(OnboardingData this.data) : errors = const {};
  const OnboardingParse.invalid(this.errors) : data = null;

  final OnboardingData? data;
  final Map<String, String> errors;
}

/// Valida o corpo do `PUT /me/onboarding`. Campos de identidade são ignorados.
OnboardingParse parseOnboarding(Object? body) {
  final errors = <String, String>{};
  if (body is! Map) {
    return const OnboardingParse.invalid({'body': 'Envie um objeto JSON.'});
  }

  final goal = body['goal'];
  if (goal is! String || !onboardingGoals.contains(goal)) {
    errors['goal'] = 'Objetivo inválido.';
  }

  final profile = body['profile'];
  int? age;
  double? height;
  double? weight;
  if (profile is Map) {
    age = _int(profile['age'], 13, 120);
    height = _num(profile['heightCm'], 80, 250);
    weight = _num(profile['weightKg'], 20, 400);
  }
  if (age == null) errors['profile.age'] = 'Idade deve estar entre 13 e 120.';
  if (height == null) {
    errors['profile.heightCm'] = 'Altura deve estar entre 80 e 250 cm.';
  }
  if (weight == null) {
    errors['profile.weightKg'] = 'Peso deve estar entre 20 e 400 kg.';
  }

  final sports = _sports(body['sports']);
  if (sports == null) {
    errors['sports'] =
        'Informe 3 modalidades distintas em ordem de prioridade.';
  }

  final health = body['health'];
  String? baseline;
  bool? gentle;
  int? trainingProfile;
  List<HealthDisclosureData>? personal;
  List<HealthDisclosureData>? family;
  List<PhysicalLimitationData>? limitations;
  if (health is Map) {
    final b = health['activityBaseline'];
    baseline = b is String && const {'active', 'sedentary'}.contains(b)
        ? b
        : null;
    final g = health['requiresGentleTraining'];
    gentle = g is bool ? g : null;
    trainingProfile = _int(health['trainingProfile'], 1, 4);
    personal = _disclosures(health['personal']);
    family = _disclosures(health['family']);
    limitations = health['limitations'] == null
        ? const []
        : _limitations(health['limitations']);
  }
  if (baseline == null) {
    errors['health.activityBaseline'] = 'Use active ou sedentary.';
  }
  if (gentle == null) {
    errors['health.requiresGentleTraining'] = 'Deve ser verdadeiro ou falso.';
  }
  if (trainingProfile == null) {
    errors['health.trainingProfile'] = 'Perfil de treino deve ser de 1 a 4.';
  } else if (gentle != null && gentle != (trainingProfile == 4)) {
    errors['health.trainingProfile'] =
        'Perfil 4 corresponde a treino adaptado.';
  }
  if (personal == null) errors['health.personal'] = 'Declarações inválidas.';
  if (family == null) errors['health.family'] = 'Declarações inválidas.';
  if (health is Map && limitations == null) {
    errors['health.limitations'] = 'Limitações inválidas.';
  }

  final consent = body['consent'];
  String? version;
  if (consent is Map && consent['accepted'] == true) {
    final v = consent['version'];
    if (v is String && v.trim().isNotEmpty && v.trim().length <= 50) {
      version = v.trim();
    }
  }
  if (version == null) {
    errors['consent'] =
        'É necessário aceitar o consentimento e informar a versão.';
  }

  final rawPerformance = body['performance'];
  final performance = rawPerformance == null
      ? null
      : _performance(rawPerformance);
  if (rawPerformance != null && performance == null) {
    errors['performance'] = 'Respostas do questionário esportivo inválidas.';
  }

  if (errors.isNotEmpty) return OnboardingParse.invalid(errors);
  return OnboardingParse.ok(
    OnboardingData(
      goal: goal as String,
      age: age!,
      heightCm: height!,
      weightKg: weight!,
      sports: sports!,
      activityBaseline: baseline!,
      requiresGentleTraining: gentle!,
      trainingProfile: trainingProfile!,
      personal: personal!,
      family: family!,
      limitations: limitations ?? const [],
      consentVersion: version!,
      performance: performance,
    ),
  );
}

List<String>? _sports(Object? value) {
  if (value is! List || value.length != 3) return null;
  final result = <String>[];
  for (final item in value) {
    if (item is! String || !onboardingSports.contains(item)) return null;
    result.add(item);
  }
  return result.toSet().length == 3 ? result : null;
}

Map<String, String>? _performance(Object? value) {
  if (value is! Map || value.length > 20) return null;
  final result = <String, String>{};
  for (final entry in value.entries) {
    final key = entry.key;
    final option = entry.value;
    if (key is! String || option is! String) return null;
    if (option.length > 20) return null;
    if (performanceOptions[key]?.contains(option) != true) return null;
    result[key] = option;
  }
  return result;
}

List<HealthDisclosureData>? _disclosures(Object? value) {
  if (value is! List || value.length > 50) return null;
  final seen = <String>{};
  final result = <HealthDisclosureData>[];
  for (final item in value) {
    if (item is! Map) return null;
    final id = item['questionId'];
    final status = item['status'];
    final description = item['description'];
    if (id is! String || id.isEmpty || id.length > 80 || !seen.add(id)) {
      return null;
    }
    if (status == 'no_problem') {
      if (description != null) return null;
      result.add(HealthDisclosureData(questionId: id, reported: false));
    } else if (status == 'reported') {
      final text = description is String ? description.trim() : '';
      if (text.length < 3 || text.length > 1000) return null;
      result.add(
        HealthDisclosureData(questionId: id, reported: true, description: text),
      );
    } else {
      return null;
    }
  }
  return result;
}

int? _int(Object? value, int min, int max) {
  if (value is! num || value != value.truncate()) return null;
  final n = value.toInt();
  return n >= min && n <= max ? n : null;
}

double? _num(Object? value, double min, double max) {
  if (value is! num) return null;
  final n = value.toDouble();
  return n.isFinite && n >= min && n <= max ? n : null;
}

List<PhysicalLimitationData>? _limitations(Object? value) {
  if (value is! List || value.length > 30) return null;
  final result = <PhysicalLimitationData>[];
  for (final item in value) {
    if (item is! Map) return null;
    final region = _text(item['region'], 2, 50);
    final type = _text(item['type'], 2, 50);
    final intensity = _int(item['intensity'], 0, 10);
    final rawNote = item['note'];
    final note = rawNote == null ? null : _text(rawNote, 1, 1000);
    if (region == null ||
        type == null ||
        intensity == null ||
        (rawNote != null && note == null)) {
      return null;
    }
    result.add(
      PhysicalLimitationData(
        region: region,
        type: type,
        intensity: intensity,
        note: note,
      ),
    );
  }
  return result;
}

String? _text(Object? value, int min, int max) {
  final text = value is String ? value.trim() : '';
  return text.length >= min && text.length <= max ? text : null;
}
