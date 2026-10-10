import 'dart:math';

/// Sem 0, O, 1, I e L para evitar confusão ao digitar.
const _alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
final _format = RegExp(r'^LB-[A-HJKMNP-Z2-9]{8}$');

/// Gera `LB-XXXXXXXX` com fonte criptograficamente segura.
String generateFriendCode([Random? random]) {
  final r = random ?? Random.secure();
  return 'LB-${List.generate(8, (_) => _alphabet[r.nextInt(_alphabet.length)]).join()}';
}

/// Código normalizado (trim + maiúsculas) ou nulo se mal formatado.
String? normalizeFriendCode(Object? value) {
  if (value is! String) return null;
  final code = value.trim().toUpperCase();
  return _format.hasMatch(code) ? code : null;
}

/// Limite simples de tentativas por chave em janela deslizante, em memória
/// (reiniciar o servidor zera). Conta toda tentativa, inclusive as que falham.
class AttemptLimiter {
  AttemptLimiter({
    this.max = 20,
    this.window = const Duration(hours: 1),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final int max;
  final Duration window;
  final DateTime Function() _now;
  final _attempts = <String, List<DateTime>>{};

  /// Registra a tentativa; falso se a chave estourou o limite.
  bool tryAcquire(String key) {
    final now = _now();
    final list = (_attempts[key] ?? [])
      ..removeWhere((t) => now.difference(t) >= window);
    if (list.length >= max) {
      _attempts[key] = list;
      return false;
    }
    list.add(now);
    _attempts[key] = list;
    return true;
  }
}
