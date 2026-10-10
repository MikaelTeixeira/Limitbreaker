import '../../ranking/domain/ranking_calculator.dart';

/// Pergunta sim/não de prontidão para atividade física (estilo PAR-Q adaptado).
///
/// Proposto: texto adaptado, sem validação clínica. Não é diagnóstico.
class ReadinessQuestion {
  const ReadinessQuestion(this.id, this.text);
  final String id;
  final String text;
}

const readinessQuestions = <ReadinessQuestion>[
  ReadinessQuestion(
    'parq_heart',
    'Algum médico já disse que você tem um problema de coração e que só deveria fazer atividade física com recomendação médica?',
  ),
  ReadinessQuestion(
    'parq_chest_activity',
    'Você sente dor no peito quando pratica atividade física?',
  ),
  ReadinessQuestion(
    'parq_chest_rest',
    'No último mês, você sentiu dor no peito sem estar praticando atividade física?',
  ),
  ReadinessQuestion(
    'parq_dizziness',
    'Você perde o equilíbrio por tontura ou já perdeu a consciência?',
  ),
  ReadinessQuestion(
    'parq_joint',
    'Você tem algum problema ósseo ou articular que poderia piorar com a atividade física?',
  ),
  ReadinessQuestion(
    'parq_medication',
    'Você toma medicamento para pressão arterial ou coração?',
  ),
  ReadinessQuestion(
    'parq_chronic',
    'Você tem diabetes, asma ou outra doença crônica que não esteja controlada?',
  ),
  ReadinessQuestion(
    'parq_other',
    'Você conhece algum outro motivo pelo qual não deveria praticar atividade física sem acompanhamento?',
  ),
];

/// Opção de múltipla escolha com pontuação de 0 a 4.
/// `points == null` significa "não se aplica" e não entra na média.
class QuestionOption {
  const QuestionOption(this.id, this.label, this.points);
  final String id;
  final String label;
  final int? points;
}

class PerformanceQuestion {
  const PerformanceQuestion(this.id, this.text, this.options);
  final String id;
  final String text;
  final List<QuestionOption> options;
}

/// Questionário esportivo: experiência, frequência e marcas de referência.
const performanceQuestions = <PerformanceQuestion>[
  PerformanceQuestion(
    'experience',
    'Há quanto tempo você treina com regularidade?',
    [
      QuestionOption('never', 'Ainda não treino', 0),
      QuestionOption('lt6m', 'Menos de 6 meses', 1),
      QuestionOption('6m2y', '6 meses a 2 anos', 2),
      QuestionOption('2y5y', '2 a 5 anos', 3),
      QuestionOption('gt5y', 'Mais de 5 anos', 4),
    ],
  ),
  PerformanceQuestion('frequency', 'Quantos dias por semana você treina?', [
    QuestionOption('0_1', '0 a 1 dia', 0),
    QuestionOption('2', '2 dias', 1),
    QuestionOption('3', '3 dias', 2),
    QuestionOption('4', '4 dias', 3),
    QuestionOption('5p', '5 dias ou mais', 4),
  ]),
  PerformanceQuestion(
    'bench_ratio',
    'Supino reto: qual carga você faz em 5 repetições, em relação ao seu peso corporal?',
    [
      QuestionOption('na', 'Não pratico / nunca fiz', null),
      QuestionOption('lt50', 'Menos de 0,5x', 1),
      QuestionOption('50_75', '0,5x a 0,75x', 2),
      QuestionOption('75_100', '0,75x a 1x', 3),
      QuestionOption('gt100', 'Mais de 1x', 4),
    ],
  ),
  PerformanceQuestion(
    'squat_ratio',
    'Agachamento: qual carga você faz em 5 repetições, em relação ao seu peso corporal?',
    [
      QuestionOption('na', 'Não pratico / nunca fiz', null),
      QuestionOption('lt75', 'Menos de 0,75x', 1),
      QuestionOption('75_125', '0,75x a 1,25x', 2),
      QuestionOption('125_175', '1,25x a 1,75x', 3),
      QuestionOption('gt175', 'Mais de 1,75x', 4),
    ],
  ),
  PerformanceQuestion('run_pace', 'Corrida: qual seu ritmo médio em 5 km?', [
    QuestionOption('na', 'Não corro', null),
    QuestionOption('gt7', 'Mais lento que 7:00 min/km', 1),
    QuestionOption('6_7', '6:00 a 7:00 min/km', 2),
    QuestionOption('5_6', '5:00 a 6:00 min/km', 3),
    QuestionOption('lt5', 'Mais rápido que 5:00 min/km', 4),
  ]),
];

/// Resultado do questionário de prontidão.
class ReadinessResult {
  const ReadinessResult(this.flaggedIds);
  final List<String> flaggedIds;

  /// Qualquer "sim" recomenda avaliação médica antes de treinar.
  bool get recommendMedicalClearance => flaggedIds.isNotEmpty;
}

class QuestionnaireScoring {
  const QuestionnaireScoring();

  ReadinessResult readiness(Map<String, bool> yesByQuestionId) =>
      ReadinessResult([
        for (final q in readinessQuestions)
          if (yesByQuestionId[q.id] == true) q.id,
      ]);

  /// Pontuação inicial de 0 a 100 (média das respostas aplicáveis).
  /// Retorna nulo se nenhuma pergunta aplicável foi respondida.
  double? levelScore(Map<String, String> optionByQuestionId) {
    var total = 0;
    var count = 0;
    for (final q in performanceQuestions) {
      final chosen = optionByQuestionId[q.id];
      if (chosen == null) continue;
      final points = q.options.where((o) => o.id == chosen).firstOrNull?.points;
      if (points == null) continue;
      total += points;
      count++;
    }
    return count == 0 ? null : total / (count * 4) * 100;
  }

  /// Estágio inicial ("Ferro 1" a "Diamante 3").
  RankingStage? initialStage(Map<String, String> optionByQuestionId) {
    final score = levelScore(optionByQuestionId);
    return score == null ? null : RankingStageCatalog.forScore(score);
  }
}
