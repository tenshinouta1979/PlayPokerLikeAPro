import 'package:flutter/material.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/feature_placeholder.dart';

class TrainScreen extends StatelessWidget {
  const TrainScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    return FeaturePlaceholder(
      title: text.trainTitle,
      description: text.trainDescription,
      detail: text.countingDeckSizes(
        CountingStage.mini.cards.length,
        CountingStage.half.cards.length,
        CountingStage.full.cards.length,
      ),
    );
  }
}
