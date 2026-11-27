import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/feature_placeholder.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    return FeaturePlaceholder(
      title: text.profileTitle,
      description: text.profileDescription,
    );
  }
}
