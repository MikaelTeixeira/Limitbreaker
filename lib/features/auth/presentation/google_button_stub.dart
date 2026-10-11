import 'package:flutter/widgets.dart';

/// Fora da web não existe botão renderizado pelo Google.
Widget renderGoogleWebButton({double minimumWidth = 280}) =>
    const SizedBox.shrink();
