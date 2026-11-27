import 'package:flutter/material.dart';

import '../../data/daily_repository.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../equity/equity_text.dart';
import 'daily_screen.dart';

class DailyBanner extends StatefulWidget {
  const DailyBanner({
    super.key,
    required this.repository,
    required this.active,
  });

  final DailyRepository repository;
  final bool active;

  @override
  State<DailyBanner> createState() => _DailyBannerState();
}

class _DailyBannerState extends State<DailyBanner> {
  late Future<DailyPuzzle> _daily = widget.repository.load();

  @override
  void didUpdateWidget(DailyBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _daily = widget.repository.load();
  }

  void _reload() {
    final daily = widget.repository.load();
    setState(() {
      _daily = daily;
    });
  }

  Future<void> _open(DailyPuzzle daily) async {
    if (daily.day != widget.repository.today) {
      try {
        daily = await widget.repository.load();
      } on Exception {
        if (mounted) _reload();
        return;
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            DailyScreen(repository: widget.repository, daily: daily),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FutureBuilder(
            future: _daily,
            builder: (context, snapshot) {
              final daily = snapshot.data;
              final stats = daily?.stats;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.bolt, color: AppTheme.gold),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          text.dailyTitle,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    snapshot.hasError
                        ? text.dailyLoadError
                        : daily == null
                        ? text.dailyDescription
                        : equityQuestionLabel(text, daily.puzzle),
                  ),
                  if (daily != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      stats == null
                          ? text.dailyNoStats
                          : text.dailyCommunityRate(
                              percentLabel(
                                text,
                                stats.correctRate,
                                decimals: 0,
                              ),
                            ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: daily != null
                        ? () => _open(daily)
                        : snapshot.hasError
                        ? _reload
                        : null,
                    child: Text(
                      snapshot.hasError
                          ? text.retryAction
                          : daily?.attempt == null
                          ? text.dailyChallenge
                          : text.dailyViewResult,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
