import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/features/onboarding/domain/questionnaires.dart';

void main() {
  const scoring = QuestionnaireScoring();

  test('prontidão: nenhum sim não recomenda avaliação', () {
    expect(scoring.readiness({}).recommendMedicalClearance, isFalse);
  });

  test('prontidão: qualquer sim recomenda avaliação e lista a pergunta', () {
    final r = scoring.readiness({'parq_heart': true, 'parq_joint': false});
    expect(r.recommendMedicalClearance, isTrue);
    expect(r.flaggedIds, ['parq_heart']);
  });

  test('nível: mínimo aplicável cai no Ferro 1', () {
    final stage = scoring.initialStage({
      'experience': 'never',
      'frequency': '0_1',
      'bench_ratio': 'na',
    });
    expect(stage!.label, 'Ferro 1');
  });

  test('nível: respostas máximas chegam ao Diamante 3', () {
    final stage = scoring.initialStage({
      'experience': 'gt5y',
      'frequency': '5p',
      'bench_ratio': 'gt100',
      'squat_ratio': 'gt175',
      'run_pace': 'lt5',
    });
    expect(stage!.label, 'Diamante 3');
  });

  test('não se aplica não penaliza a média', () {
    expect(
      scoring.levelScore({
        'experience': 'gt5y',
        'frequency': '5p',
        'run_pace': 'na',
      }),
      100,
    );
  });

  test('sem respostas aplicáveis retorna nulo', () {
    expect(scoring.levelScore({'bench_ratio': 'na'}), isNull);
    expect(scoring.initialStage({}), isNull);
  });

  test('ids de perguntas são únicos', () {
    final ids = [
      ...readinessQuestions.map((q) => q.id),
      ...performanceQuestions.map((q) => q.id),
    ];
    expect(ids.toSet().length, ids.length);
  });
}
