import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/feature_placeholder.dart';

class PracticeScreen extends StatelessWidget {
  const PracticeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    return FeaturePlaceholder(
      title: text.practiceTitle,
      description: text.practiceDescription,
    );
  }
}
