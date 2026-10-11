import 'dart:async';

/// Campos de conta cuja disponibilidade o servidor informa.
enum AvailabilityField { email, username }

/// Estado da verificação de disponibilidade de um campo.
enum AvailabilityStatus { idle, checking, available, taken, unknown }

/// Espera após a última tecla antes de consultar o servidor.
const availabilityDebounce = Duration(milliseconds: 500);

final _emailFormat = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// Só consulta o servidor quando o formato local já é válido.
bool shouldCheckAvailability(AvailabilityField field, String value) {
  final text = value.trim();
  return switch (field) {
    AvailabilityField.email =>
      text.length >= 5 && text.length <= 320 && _emailFormat.hasMatch(text),
    AvailabilityField.username => text.length >= 3 && text.length <= 30,
  };
}

/// Lê `{<chave>: {available: bool}}` da resposta; ausente ou malformado vira
/// [AvailabilityStatus.unknown] (o servidor valida de novo no cadastro).
AvailabilityStatus parseAvailability(
  Map<String, dynamic> body,
  AvailabilityField field,
) {
  final entry = body[field.name];
  if (entry is Map && entry['available'] is bool) {
    return entry['available'] == true
        ? AvailabilityStatus.available
        : AvailabilityStatus.taken;
  }
  return AvailabilityStatus.unknown;
}

/// Mensagem exibida no campo; `null` quando não há o que dizer.
String? availabilityMessage(AvailabilityField field, AvailabilityStatus s) =>
    switch ((field, s)) {
      (AvailabilityField.email, AvailabilityStatus.taken) =>
        'Este e-mail já está cadastrado. Se for seu, entre na sua conta.',
      (AvailabilityField.username, AvailabilityStatus.taken) =>
        'Este nome de usuário já está em uso. Escolha outro.',
      (AvailabilityField.email, AvailabilityStatus.available) =>
        'E-mail disponível.',
      (AvailabilityField.username, AvailabilityStatus.available) =>
        'Nome de usuário disponível.',
      (_, AvailabilityStatus.checking) => 'Verificando...',
      _ => null,
    };

/// Consulta com debounce em que só vale a última resposta.
///
/// [fetch] deve devolver o estado; falhas (rede, 429) devem virar
/// [AvailabilityStatus.unknown] — se lançar, o estado também vira `unknown`.
class AvailabilityChecker {
  AvailabilityChecker({
    required this.field,
    required this.fetch,
    required this.onChanged,
    this.debounce = availabilityDebounce,
  });

  final AvailabilityField field;
  final Future<AvailabilityStatus> Function(String value) fetch;
  final void Function(AvailabilityStatus status) onChanged;
  final Duration debounce;

  Timer? _timer;
  var _generation = 0;
  var _status = AvailabilityStatus.idle;
  String? _lastChecked;
  var _disposed = false;

  AvailabilityStatus get status => _status;

  void _set(AvailabilityStatus value) {
    if (_disposed || _status == value) return;
    _status = value;
    onChanged(value);
  }

  /// Chamar a cada alteração do texto.
  void textChanged(String value) {
    _timer?.cancel();
    _generation++;
    _lastChecked = null;
    if (!shouldCheckAvailability(field, value)) {
      _set(AvailabilityStatus.idle);
      return;
    }
    if (_status != AvailabilityStatus.idle) _set(AvailabilityStatus.idle);
    _timer = Timer(debounce, () => _run(value.trim()));
  }

  /// Chamar ao sair do campo: consulta já, sem esperar o debounce.
  void blurred(String value) {
    if (!shouldCheckAvailability(field, value)) return;
    final text = value.trim();
    if (text == _lastChecked) return;
    _timer?.cancel();
    _run(text);
  }

  Future<void> _run(String value) async {
    final id = ++_generation;
    _lastChecked = value;
    _set(AvailabilityStatus.checking);
    AvailabilityStatus result;
    try {
      result = await fetch(value);
    } on Object {
      result = AvailabilityStatus.unknown;
    }
    if (id != _generation) return;
    _set(result);
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _timer?.cancel();
  }
}
