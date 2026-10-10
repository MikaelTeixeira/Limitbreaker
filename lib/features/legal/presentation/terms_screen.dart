import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_theme.dart';

/// Versão do documento aceita no onboarding (mantém em sincronia com o asset).
const termsVersion = '0.2';

/// Exibe os Termos de Uso e a Política de Privacidade (asset Markdown simples).
class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('TERMOS E PRIVACIDADE')),
    body: FutureBuilder<String>(
      future: rootBundle.loadString('assets/legal/termos_de_uso.md'),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Não foi possível carregar os termos.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final lines = snapshot.data!.split('\n');
        return ListView.builder(
          padding: const EdgeInsets.all(AppSpacing.lg),
          itemCount: lines.length,
          itemBuilder: (context, i) => _Line(lines[i]),
        );
      },
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.raw);
  final String raw;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    var text = raw.replaceAll('**', '').replaceAll('*', '');
    if (text.trim().isEmpty || text.trim() == '---') {
      return const SizedBox(height: 8);
    }
    if (text.startsWith('# ')) {
      return Text(text.substring(2), style: theme.headlineMedium);
    }
    if (text.startsWith('## ')) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          text.substring(3),
          style: theme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
        ),
      );
    }
    if (text.startsWith('### ')) text = text.substring(4);
    if (text.startsWith('> ')) text = text.substring(2);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(text, style: theme.bodyMedium),
    );
  }
}
