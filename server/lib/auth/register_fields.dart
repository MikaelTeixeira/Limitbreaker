/// Normaliza os identificadores com as mesmas regras usadas pelo cadastro.
String? registrationEmail(Object? value) {
  final email = _registrationText(value, 5, 320)?.toLowerCase();
  return email != null && email.contains('@') ? email : null;
}

String? registrationUsername(Object? value) =>
    _registrationText(value, 3, 30)?.toLowerCase();

String? _registrationText(Object? value, int min, int max) {
  final text = value is String ? value.trim() : '';
  return text.length >= min && text.length <= max ? text : null;
}
