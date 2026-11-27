import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/feature_placeholder.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    return FeaturePlaceholder(
      title: text.statsTitle,
      description: text.statsDescription,
    );
  }
}
