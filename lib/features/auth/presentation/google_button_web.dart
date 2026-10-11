import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as web;

/// Botão oficial do Google Identity Services (obrigatório na web).
Widget renderGoogleWebButton({double minimumWidth = 280}) => web.renderButton(
  configuration: web.GSIButtonConfiguration(
    type: web.GSIButtonType.standard,
    theme: web.GSIButtonTheme.filledBlack,
    size: web.GSIButtonSize.large,
    text: web.GSIButtonText.continueWith,
    shape: web.GSIButtonShape.rectangular,
    logoAlignment: web.GSIButtonLogoAlignment.left,
    minimumWidth: minimumWidth,
    locale: 'pt-BR',
  ),
);
