import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/google_sign_in_service.dart';
import '../domain/google_login.dart';
import 'google_button_stub.dart'
    if (dart.library.js_interop) 'google_button_web.dart';

/// "Continuar com Google" nas diretrizes da marca (tema escuro). Na web usa o
/// botão oficial do Google; no Android, um botão próprio com o "G" colorido.
/// Entrega o ID token em [onIdToken]; cancelamento não é erro.
class GoogleSignInButton extends ConsumerStatefulWidget {
  const GoogleSignInButton({
    super.key,
    required this.onIdToken,
    this.enabled = true,
    this.busy = false,
    this.label = 'Continuar com Google',
  });

  final Future<void> Function(String idToken) onIdToken;
  final bool enabled;
  final bool busy;
  final String label;

  @override
  ConsumerState<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends ConsumerState<GoogleSignInButton> {
  StreamSubscription<String>? _subscription;
  Future<void>? _ready;
  var _starting = false;

  @override
  void initState() {
    super.initState();
    final service = ref.read(googleSignInServiceProvider);
    // Fora da web o plugin só é inicializado ao tocar (ver authenticate).
    if (service.usesRenderedButton) {
      _ready = service.ensureInitialized();
      unawaited(
        _ready!.then((_) {
          if (!mounted) return;
          _subscription = service.tokens.listen((token) {
            if (widget.enabled && !widget.busy) widget.onIdToken(token);
          }, onError: (Object _) => _showFailure());
        }, onError: (Object _) => _showFailure()),
      );
    }
  }

  void _showFailure() {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(googleSignInFailedMessage)));
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _tap() async {
    if (_starting || !widget.enabled || widget.busy) return;
    setState(() => _starting = true);
    try {
      final token = await ref.read(googleSignInServiceProvider).authenticate();
      if (token != null && mounted) await widget.onIdToken(token);
    } on GoogleSignInFailure {
      _showFailure();
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.read(googleSignInServiceProvider);
    final loading = widget.busy || _starting;
    if (service.usesRenderedButton) {
      return Semantics(
        container: true,
        label: widget.label,
        child: SizedBox(
          height: 48,
          child: FutureBuilder<void>(
            future: _ready,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              }
              if (snapshot.hasError) {
                return const Center(child: Text(googleSignInFailedMessage));
              }
              return Opacity(
                opacity: widget.enabled && !loading ? 1 : .5,
                child: IgnorePointer(
                  ignoring: !widget.enabled || loading,
                  child: Center(child: renderGoogleWebButton()),
                ),
              );
            },
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: SizedBox(
        height: 52,
        width: double.infinity,
        child: OutlinedButton(
          onPressed: widget.enabled && !loading ? _tap : null,
          style: OutlinedButton.styleFrom(
            backgroundColor: const Color(0xFF131314),
            foregroundColor: const Color(0xFFE3E3E3),
            disabledForegroundColor: const Color(0xFF8E918F),
            side: const BorderSide(color: Color(0xFF8E918F)),
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (loading)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                const CustomPaint(
                  size: Size(20, 20),
                  painter: _GoogleGPainter(),
                ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  widget.label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Barlow',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    letterSpacing: .2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "G" do Google em quatro arcos coloridos mais a barra azul.
class _GoogleGPainter extends CustomPainter {
  const _GoogleGPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * .2;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.width / 2 - stroke / 2,
    );
    Paint paint(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    const pi = 3.1415926535;
    double rad(double deg) => deg * pi / 180;
    canvas
      ..drawArc(rect, rad(-45), rad(-90), false, paint(const Color(0xFFEA4335)))
      ..drawArc(
        rect,
        rad(-135),
        rad(-90),
        false,
        paint(const Color(0xFFFBBC05)),
      )
      ..drawArc(
        rect,
        rad(135),
        rad(-90) + rad(0),
        false,
        paint(const Color(0xFFFBBC05)),
      )
      ..drawArc(rect, rad(135), rad(90), false, paint(const Color(0xFF34A853)))
      ..drawArc(rect, rad(45), rad(90), false, paint(const Color(0xFF34A853)))
      ..drawArc(rect, rad(-45), rad(90), false, paint(const Color(0xFF4285F4)))
      ..drawRect(
        Rect.fromLTWH(
          size.width / 2,
          size.height / 2 - stroke / 2,
          size.width / 2,
          stroke,
        ),
        Paint()..color = const Color(0xFF4285F4),
      );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
