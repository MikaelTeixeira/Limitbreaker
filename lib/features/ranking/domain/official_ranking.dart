/// Modelos e funções puras do ranking oficial e do progresso vindos da API.
/// O parsing é tolerante: campos ausentes ou de tipo inesperado viram padrões.
library;

num _num(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
int _int(Object? v) => _num(v).toInt();
double _double(Object? v) => _num(v).toDouble();
String _str(Object? v) => v == null ? '' : '$v';

List<Map<String, dynamic>> _maps(Object? v) => v is List
    ? [
        for (final item in v)
          if (item is Map) Map<String, dynamic>.from(item),
      ]
    : const [];

/// Nome em português do metal (aceita chave em inglês ou o próprio rótulo).
String metalLabelPt(String metal) => switch (metal.trim().toLowerCase()) {
  'iron' || 'ferro' => 'Ferro',
  'bronze' => 'Bronze',
  'silver' || 'prata' => 'Prata',
  'gold' || 'ouro' => 'Ouro',
  'platinum' || 'platina' => 'Platina',
  'diamond' || 'diamante' => 'Diamante',
  _ => metal.trim(),
};

/// Estágio de ranking (Ferro 1 .. Diamante 3).
class StageInfo {
  const StageInfo({required this.label, required this.metal, this.number = 0});

  factory StageInfo.fromJson(Object? json) {
    final map = json is Map ? Map<String, dynamic>.from(json) : const {};
    return StageInfo(
      label: _str(map['label']).trim(),
      metal: _str(map['metal']).trim(),
      number: _int(map['number']),
    );
  }

  final String label;
  final String metal;
  final int number;

  /// Rótulo para exibir; monta "Metal n" quando o servidor não envia `label`.
  String get displayLabel {
    if (label.isNotEmpty) return label;
    final name = metalLabelPt(metal);
    if (name.isEmpty) return 'Sem estágio';
    return number > 0 ? '$name $number' : name;
  }
}

/// Nome da modalidade em português; desconhecidas viram texto capitalizado.
String sportLabelPt(String sport) {
  final key = sport.trim().toLowerCase();
  return switch (key) {
    'running' || 'run' => 'Corrida',
    'cycling' || 'bike' => 'Ciclismo',
    'swimming' || 'swim' => 'Natação',
    'walking' => 'Caminhada',
    'strength' || 'weightlifting' || 'musculacao' => 'Musculação',
    'calisthenics' => 'Calistenia',
    'crossfit' => 'CrossFit',
    'yoga' => 'Yoga',
    'martial_arts' || 'martial-arts' => 'Artes marciais',
    'hiit' => 'HIIT',
    '' => 'Modalidade',
    _ => key[0].toUpperCase() + key.substring(1).replaceAll('_', ' '),
  };
}

/// Pontuação de uma modalidade no ranking oficial.
class SportScore {
  const SportScore({
    required this.sport,
    required this.weightPercent,
    required this.activity,
    required this.level,
    required this.score,
  });

  factory SportScore.fromJson(Map<String, dynamic> json) => SportScore(
    sport: _str(json['sport']),
    weightPercent: _double(json['weightPercent']),
    activity: _double(json['activity']),
    level: _double(json['level']),
    score: _double(json['score']),
  );

  final String sport;
  final double weightPercent;
  final double activity;
  final double level;
  final double score;

  String get label => sportLabelPt(sport);
}

/// Resposta de `GET /me/ranking`.
class OfficialRanking {
  const OfficialRanking({
    required this.totalScore,
    required this.baseScore,
    required this.achievementPoints,
    required this.achievementBonus,
    required this.provisional,
    required this.stage,
    required this.categories,
    this.calculatedAt,
  });

  factory OfficialRanking.fromJson(Map<String, dynamic> json) =>
      OfficialRanking(
        totalScore: _double(json['totalScore']),
        baseScore: _double(json['baseScore']),
        achievementPoints: _int(json['achievementPoints']),
        achievementBonus: _double(json['achievementBonus']),
        provisional: json['provisional'] == true,
        stage: StageInfo.fromJson(json['stage']),
        categories: [
          for (final item in _maps(json['categories']))
            SportScore.fromJson(item),
        ],
        calculatedAt: DateTime.tryParse(_str(json['calculatedAt'])),
      );

  final double totalScore;
  final double baseScore;
  final int achievementPoints;
  final double achievementBonus;
  final bool provisional;
  final StageInfo stage;
  final List<SportScore> categories;
  final DateTime? calculatedAt;

  bool get hasScore => totalScore > 0 || categories.isNotEmpty;
}

/// Modalidade com peso no progresso.
class SportWeight {
  const SportWeight({required this.sport, required this.weightPercent});
  final String sport;
  final double weightPercent;
  String get label => sportLabelPt(sport);
}

/// Treinos de uma semana (início em `weekStart`, formato AAAA-MM-DD).
class WeekCount {
  const WeekCount({required this.weekStart, required this.workouts});
  final DateTime? weekStart;
  final int workouts;
}

/// Resposta de `GET /me/progress` e `GET /friends/<id>/progress`.
class ProgressSummary {
  const ProgressSummary({
    required this.profileId,
    required this.displayName,
    required this.username,
    required this.totalScore,
    required this.stage,
    required this.streakDays,
    required this.longestStreak,
    required this.totalWorkouts,
    required this.achievementsUnlocked,
    required this.achievementPoints,
    required this.sports,
    required this.weeks,
  });

  factory ProgressSummary.fromJson(Map<String, dynamic> json) =>
      ProgressSummary(
        profileId: _str(json['profileId']),
        displayName: _str(json['displayName']),
        username: _str(json['username']),
        totalScore: _double(json['totalScore']),
        stage: StageInfo.fromJson(json['stage']),
        streakDays: _int(json['streakDays']),
        longestStreak: _int(json['longestStreak']),
        totalWorkouts: _int(json['totalWorkouts']),
        achievementsUnlocked: _int(json['achievementsUnlocked']),
        achievementPoints: _int(json['achievementPoints']),
        sports: [
          for (final item in _maps(json['sports']))
            SportWeight(
              sport: _str(item['sport']),
              weightPercent: _double(item['weightPercent']),
            ),
        ],
        weeks: [
          for (final item in _maps(json['weeks']))
            WeekCount(
              weekStart: DateTime.tryParse(_str(item['weekStart'])),
              workouts: _int(item['workouts']),
            ),
        ],
      );

  final String profileId;
  final String displayName;
  final String username;
  final double totalScore;
  final StageInfo stage;
  final int streakDays;
  final int longestStreak;
  final int totalWorkouts;
  final int achievementsUnlocked;
  final int achievementPoints;
  final List<SportWeight> sports;
  final List<WeekCount> weeks;

  String get name => displayName.isEmpty ? username : displayName;
}

/// Alinha as semanas de duas pessoas pelo índice (mais antigas primeiro) em
/// [length] posições; semanas ausentes contam 0.
List<({int mine, int theirs})> alignWeeks(
  List<WeekCount> mine,
  List<WeekCount> theirs, {
  int length = 8,
}) {
  // Usa as últimas [length] semanas e completa o início com zeros.
  int at(List<WeekCount> list, int i) {
    final index = i - (length - list.length);
    return index >= 0 && index < list.length ? list[index].workouts : 0;
  }

  return [
    for (var i = 0; i < length; i++) (mine: at(mine, i), theirs: at(theirs, i)),
  ];
}

/// Descrição textual do comparativo semanal, para leitores de tela.
String weeklyComparisonSemantics({
  required String myName,
  required String theirName,
  required List<({int mine, int theirs})> weeks,
}) {
  final total = weeks.length;
  final parts = [
    for (var i = 0; i < total; i++)
      'semana ${i + 1}: $myName ${weeks[i].mine}, $theirName ${weeks[i].theirs}',
  ];
  return 'Treinos por semana nas últimas $total semanas. ${parts.join('; ')}.';
}

/// Mensagem em português para erros de ranking e progresso.
String progressErrorMessage(String? code) => switch (code) {
  'not_found' || 'friend_not_found' => 'Este amigo não está mais disponível.',
  'unauthorized' => 'Sua sessão expirou. Entre novamente.',
  'rate_limited' => 'Muitas tentativas. Aguarde um pouco e tente de novo.',
  _ => 'Não foi possível carregar os dados. Tente novamente.',
};
