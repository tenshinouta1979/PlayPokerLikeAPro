import 'package:flutter/material.dart';

import '../../data/training_cloud.dart';
import '../../l10n/generated/app_localizations.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, this.service, this.active = true});

  final LeaderboardService? service;
  final bool active;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  Future<List<LeaderboardEntry>>? _entries;

  @override
  void initState() {
    super.initState();
    if (widget.active) _entries = widget.service?.leaderboard();
  }

  @override
  void didUpdateWidget(StatsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _entries = widget.service?.leaderboard();
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(text.statsTitle, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      text.leaderboardTitle,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(text.leaderboardDescription),
                    const SizedBox(height: 14),
                    FutureBuilder(
                      future: _entries,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const LinearProgressIndicator();
                        }
                        final entries = snapshot.data;
                        if (entries == null) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(text.leaderboardOffline),
                              if (widget.service case final service?)
                                TextButton(
                                  onPressed: () {
                                    final entries = service.leaderboard();
                                    setState(() {
                                      _entries = entries;
                                    });
                                  },
                                  child: Text(text.retryAction),
                                ),
                            ],
                          );
                        }
                        if (entries.isEmpty) return Text(text.leaderboardEmpty);
                        return Column(
                          children: [
                            for (final entry in entries)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(
                                  Icons.emoji_events_outlined,
                                ),
                                title: Text(text.leaderboardRank(entry.rank)),
                                subtitle: Text(
                                  text.leaderboardScore(
                                    entry.points,
                                    entry.dailySolved,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
