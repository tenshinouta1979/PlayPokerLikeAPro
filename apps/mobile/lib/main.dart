import 'package:flutter/material.dart';

import 'features/navigation/training_shell.dart';
import 'l10n/generated/app_localizations.dart';
import 'theme/app_theme.dart';

void main() => runApp(const PokerMindApp());

class PokerMindApp extends StatelessWidget {
  const PokerMindApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.dark,
      home: const TrainingShell(),
    );
  }
}
