import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../bot_table/bot_table_screen.dart';

class PracticeScreen extends StatelessWidget {
  const PracticeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                text.practiceTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(text.practiceDescription),
              const SizedBox(height: 18),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.smart_toy_outlined),
                  title: Text(text.botTableTitle),
                  subtitle: Text(text.botTableEntry),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => const BotTableScreen()),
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
