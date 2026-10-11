import 'package:flutter/material.dart';

import '../../../shared/data/local_api.dart';
import '../domain/field_availability.dart';

/// Campo de texto que consulta a disponibilidade (e-mail ou usuário) ao sair
/// do campo e, com debounce, enquanto o usuário digita.
class AvailabilityTextField extends StatefulWidget {
  const AvailabilityTextField({
    super.key,
    required this.field,
    required this.controller,
    required this.label,
    required this.onStatusChanged,
    this.hint,
    this.validator,
    this.keyboardType,
    this.autofillHints,
  });

  final AvailabilityField field;
  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final ValueChanged<AvailabilityStatus> onStatusChanged;

  @override
  State<AvailabilityTextField> createState() => _AvailabilityTextFieldState();
}

class _AvailabilityTextFieldState extends State<AvailabilityTextField> {
  late final AvailabilityChecker _checker;
  final _focus = FocusNode();
  var _status = AvailabilityStatus.idle;

  @override
  void initState() {
    super.initState();
    _checker = AvailabilityChecker(
      field: widget.field,
      fetch: _fetch,
      onChanged: (status) {
        if (!mounted) return;
        setState(() => _status = status);
        widget.onStatusChanged(status);
      },
    );
    _focus.addListener(() {
      if (!_focus.hasFocus) _checker.blurred(widget.controller.text);
    });
  }

  Future<AvailabilityStatus> _fetch(String value) async {
    final body = widget.field == AvailabilityField.email
        ? await LocalApi.instance.availability(email: value)
        : await LocalApi.instance.availability(username: value);
    return parseAvailability(body, widget.field);
  }

  @override
  void dispose() {
    _checker.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final message = availabilityMessage(widget.field, _status);
    final taken = _status == AvailabilityStatus.taken;
    return TextFormField(
      controller: widget.controller,
      focusNode: _focus,
      keyboardType: widget.keyboardType,
      autofillHints: widget.autofillHints,
      validator: widget.validator,
      onChanged: _checker.textChanged,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        errorText: taken ? message : null,
        errorMaxLines: 3,
        helperText: taken ? null : message,
        helperMaxLines: 2,
        suffixIcon: switch (_status) {
          AvailabilityStatus.checking => const Padding(
            padding: EdgeInsets.all(14),
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          AvailabilityStatus.available => Icon(
            Icons.check_circle_outline,
            color: scheme.primary,
          ),
          AvailabilityStatus.taken => Icon(
            Icons.error_outline,
            color: scheme.error,
          ),
          _ => null,
        },
      ),
    );
  }
}
