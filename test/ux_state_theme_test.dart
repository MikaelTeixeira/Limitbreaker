import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:limit_breaker/app/theme/app_theme.dart';
import 'package:limit_breaker/core/widgets/state_card.dart';

double _linear(int channel) {
  final value = channel / 255;
  return value <= .04045
      ? value / 12.92
      : math.pow((value + .055) / 1.055, 2.4).toDouble();
}

double _luminance(Color color) =>
    .2126 * _linear((color.r * 255).round()) +
    .7152 * _linear((color.g * 255).round()) +
    .0722 * _linear((color.b * 255).round());

double _contrast(Color a, Color b) {
  final aa = _luminance(a);
  final bb = _luminance(b);
  return (math.max(aa, bb) + .05) / (math.min(aa, bb) + .05);
}

void main() {
  test('WCAG token pairs meet text and control thresholds', () {
    for (final (name, foreground, background) in [
      ('main text', AppColors.bone, AppColors.voidBlack),
      ('secondary text', AppColors.steel, AppColors.carbon),
      ('gold button text', AppColors.voidBlack, AppColors.gold),
      ('gold card text', const Color(0xFF2B2B2B), AppColors.gold),
    ]) {
      expect(
        _contrast(foreground, background),
        greaterThanOrEqualTo(4.5),
        reason: name,
      );
    }
    for (final (name, foreground, background) in [
      ('field outline', AppColors.controlOutline, AppColors.ash),
      ('chip outline', AppColors.controlOutline, AppColors.voidBlack),
      ('carbon outline', AppColors.controlOutline, AppColors.carbon),
      ('nav indicator', AppColors.gold, const Color(0xFF0D0D0D)),
      (
        'outlined button border, never text',
        AppColors.goldDeep,
        AppColors.carbon,
      ),
    ]) {
      expect(
        _contrast(foreground, background),
        greaterThanOrEqualTo(3),
        reason: name,
      );
    }
    // goldDeep is a UI border token: its contrast is below the 4.5:1 text bar.
    expect(_contrast(AppColors.goldDeep, AppColors.carbon), lessThan(4.5));
  });

  test('goldDeep stays in UI borders or icons, never text', () {
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var index = 0; index < lines.length; index++) {
        if (!lines[index].contains('AppColors.goldDeep')) continue;
        final start = index < 2 ? 0 : index - 2;
        final context = lines.skip(start).take(index - start + 1).join(' ');
        expect(
          context.contains('BorderSide(') ||
              context.contains('Border.all(') ||
              context.contains('Icon('),
          isTrue,
          reason:
              '${file.path}:${index + 1} uses a 3:1 UI token outside borders/icons',
        );
      }
    }
  });

  test('theme exposes a visible focus color and focused outlines', () {
    final theme = AppTheme.dark;
    expect(theme.focusColor.a, greaterThan(0));
    final input =
        theme.inputDecorationTheme.focusedBorder as OutlineInputBorder;
    expect(input.borderSide.color, AppColors.gold);
    expect(input.borderSide.width, greaterThanOrEqualTo(2));
    final focused = theme.filledButtonTheme.style!.side!.resolve({
      WidgetState.focused,
    });
    expect(focused?.width, greaterThanOrEqualTo(2));
  });

  testWidgets('StateCard loading, empty and error announce state and retry', (
    tester,
  ) async {
    var retries = 0;
    Future<void> show(Widget child) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(body: child),
      ),
    );
    final live = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.liveRegion == true,
    );
    await show(const StateCard.loading(message: 'Carregando teste'));
    expect(find.text('Carregando teste'), findsOneWidget);
    expect(live, findsWidgets);
    await show(const StateCard.empty(message: 'Nada aqui'));
    expect(find.text('Nada aqui'), findsOneWidget);
    expect(live, findsWidgets);
    await show(
      StateCard.error(message: 'Falha simulada', onRetry: () => retries++),
    );
    expect(find.text('Falha simulada'), findsOneWidget);
    expect(live, findsWidgets);
    final retry = find.text('TENTAR NOVAMENTE');
    expect(retry, findsOneWidget);
    expect(
      tester
          .getSize(find.widgetWithText(TextButton, 'TENTAR NOVAMENTE'))
          .height,
      greaterThanOrEqualTo(44),
    );
    await tester.tap(retry);
    expect(retries, 1);
  });
}
