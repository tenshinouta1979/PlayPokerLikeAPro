import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';

Future<bool> confirmGameExit(
  BuildContext context, {
  required String question,
  required String exitLabel,
  VoidCallback? onConfirmed,
}) async {
  final t = AppLocalizations.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: AppTheme.tableShadow,
          title: Text(
            question,
            style: AppTheme.display.copyWith(color: AppTheme.cardIvory),
          ),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, false),
              child: Text(t.runCancel),
            ),
            FilledButton(
              onPressed: () {
                onConfirmed?.call();
                Navigator.pop(context, true);
              },
              child: Text(exitLabel),
            ),
          ],
        ),
      ) ??
      false;
}
