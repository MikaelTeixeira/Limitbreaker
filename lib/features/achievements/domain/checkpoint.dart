/// Checkpoint pessoal do usuário (não altera o ranking).
class Checkpoint {
  const Checkpoint({
    required this.id,
    required this.title,
    required this.targetValue,
    required this.currentValue,
    required this.createdAt,
    this.unit,
    this.completedAt,
  });

  factory Checkpoint.fromJson(Map<String, dynamic> json) => Checkpoint(
    id: '${json['id']}',
    title: '${json['title']}',
    unit: json['unit'] as String?,
    targetValue: (json['targetValue'] as num).toDouble(),
    currentValue: (json['currentValue'] as num?)?.toDouble() ?? 0,
    completedAt: json['completedAt'] == null
        ? null
        : DateTime.tryParse('${json['completedAt']}'),
    createdAt: DateTime.tryParse('${json['createdAt']}') ?? DateTime(1970),
  );

  final String id;
  final String title;
  final String? unit;
  final double targetValue;
  final double currentValue;
  final DateTime? completedAt;
  final DateTime createdAt;

  bool get completed => completedAt != null;

  /// Fração 0..1 para barras de progresso.
  double get fraction =>
      targetValue <= 0 ? 0 : (currentValue / targetValue).clamp(0.0, 1.0);

  /// Texto "atual / meta unidade" sem casas decimais inúteis.
  String get progressLabel =>
      '${_num(currentValue)} / ${_num(targetValue)}${unit == null ? '' : ' $unit'}';
}

String _num(double v) =>
    v == v.roundToDouble() ? v.round().toString() : v.toString();
