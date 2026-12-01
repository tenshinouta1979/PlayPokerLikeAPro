import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/app_theme.dart';
import 'blackjack_table_art.dart';

String blackjackSkillLabel(AppLocalizations t, BlackjackSkill skill) =>
    switch (skill) {
      BlackjackSkill.aces => t.statsAces,
      BlackjackSkill.tens => t.statsTens,
      BlackjackSkill.running => t.statsRunning,
      BlackjackSkill.trueCount => t.statsTrue,
      BlackjackSkill.odds => t.statsOdds,
      BlackjackSkill.sizing => t.statsSizing,
      BlackjackSkill.ramp => t.statsRamp,
      BlackjackSkill.basic => t.statsBasic,
      BlackjackSkill.deviation => t.statsDeviation,
    };

String _activity(AppLocalizations t, BlackjackActivity activity) =>
    switch (activity) {
      BlackjackActivity.rookie => t.bjRookie,
      BlackjackActivity.casino => t.bjCasino,
      BlackjackActivity.sharp => t.bjSharp,
      BlackjackActivity.bankroll => t.bjHighRoller,
      BlackjackActivity.run => t.runTitle,
      BlackjackActivity.daily => t.statsDaily,
    };

class BlackjackSummary extends StatelessWidget {
  const BlackjackSummary({
    super.key,
    required this.metrics,
    required this.title,
    required this.onAgain,
    required this.onHome,
    this.subtitle,
  });

  final BlackjackMetrics metrics;
  final String title;
  final String? subtitle;
  final VoidCallback onAgain, onHome;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return _StatsFrame(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 15,
            children: [
              _Title(title),
              if (subtitle case final value?)
                Text(value, textAlign: TextAlign.center),
              BlackjackMetricsView(metrics: metrics, compact: true),
              Wrap(
                spacing: 12,
                children: [
                  FilledButton(
                    style: forgedButtonStyle(prominent: true, enabled: true),
                    onPressed: onAgain,
                    child: Text(t.statsAgain),
                  ),
                  TextButton(onPressed: onHome, child: Text(t.statsHome)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BlackjackMetricsView extends StatelessWidget {
  const BlackjackMetricsView({
    super.key,
    required this.metrics,
    this.compact = false,
  });

  final BlackjackMetrics metrics;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final money = NumberFormat.simpleCurrency(
      locale: t.localeName,
      name: 'USD',
    );
    final seconds = NumberFormat.decimalPatternDigits(
      locale: t.localeName,
      decimalDigits: 1,
    );
    final numbers = NumberFormat.decimalPattern(t.localeName);
    final skills = BlackjackSkill.values
        .where((s) => metrics.attempts(s) > 0)
        .toList();
    if (compact) {
      skills.sort(
        (a, b) => metrics.accuracy(a)!.compareTo(metrics.accuracy(b)!),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 15,
          children: [
            _Number(numbers.format(metrics.hands), t.statsHands),
            _Number(money.format(metrics.net / 100), t.statsNet),
            _Number(numbers.format(metrics.bestStreak), t.statsCountStreak),
          ],
        ),
        if (metrics.medianMillis case final ms?)
          Text(t.statsSpeed(seconds.format(ms / 1000), metrics.fastPercent!)),
        for (final skill in skills.take(compact ? 3 : skills.length))
          _Bar(blackjackSkillLabel(t, skill), metrics.accuracy(skill)!),
        if (metrics.weakest case final skill?)
          Text(t.statsWeakest(blackjackSkillLabel(t, skill))),
      ],
    );
  }
}

class BlackjackStatsScreen extends StatelessWidget {
  const BlackjackStatsScreen({
    super.key,
    required this.records,
    required this.today,
    this.legacyBest = 0,
  });

  final BlackjackRecords records;
  final BlackjackDaily today;
  final int legacyBest;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final date = DateFormat.MMMd(t.localeName);
    return Scaffold(
      appBar: AppBar(title: Text(t.bjStatsTitle, style: AppTheme.display)),
      body: _StatsFrame(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Title(t.statsLifetime),
            BlackjackMetricsView(metrics: records.lifetime),
            const SizedBox(height: 22),
            HabitStrip(records: records, today: today),
            const SizedBox(height: 22),
            _Title(t.statsRecent),
            if (records.recent.isEmpty) Text(t.statsEmpty),
            if (records.recent.isNotEmpty)
              _Trend(
                results: records.recent.take(8).toList().reversed.toList(),
              ),
            for (final result in records.recent.take(8))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(_activity(t, result.activity)),
                subtitle: Text(date.format(result.finished.toLocal())),
                trailing: Text(t.runStreak(result.metrics.bestStreak)),
              ),
            const SizedBox(height: 22),
            _Title(t.statsLeaderboard),
            Text(t.statsCountStreak, style: AppTheme.display),
            if (records.streakLeaders.isEmpty) Text(t.statsEmpty),
            for (final result in records.streakLeaders)
              _Rank(_activity(t, result.activity), result.metrics.bestStreak),
            const SizedBox(height: 10),
            Text(t.statsDaily, style: AppTheme.display),
            if (records.dailyLeaders.isEmpty) Text(t.statsEmpty),
            for (final result in records.dailyLeaders)
              _Rank(
                date.format(DateTime.parse(result.dailyKey!)),
                result.dailyScore!,
              ),
            const SizedBox(height: 10),
            _Rank(
              t.statsRunBest,
              records.bestRun > legacyBest ? records.bestRun : legacyBest,
            ),
          ],
        ),
      ),
    );
  }
}

class HabitStrip extends StatelessWidget {
  const HabitStrip({super.key, required this.records, required this.today});

  final BlackjackRecords records;
  final BlackjackDaily today;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final number = NumberFormat.decimalPattern(t.localeName);
    final date = DateFormat.yMMMd(t.localeName);
    return Column(
      spacing: 7,
      children: [
        Text(t.statsHabit(records.dailyStreak(today)), style: AppTheme.display),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (var offset = 6; offset >= 0; offset--)
              Builder(
                builder: (_) {
                  final day = BlackjackDaily(
                    today.day.subtract(Duration(days: offset)),
                  );
                  final played = records.played(day.key);
                  return Tooltip(
                    message: t.statsCalendarDay(
                      date.format(day.day),
                      played ? t.statsDone : t.statsNotPlayed,
                    ),
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: played
                          ? AppTheme.positive
                          : AppTheme.tableWood,
                      foregroundColor: played
                          ? AppTheme.tableShadow
                          : AppTheme.cardIvory,
                      child: Text(number.format(day.day.day)),
                    ),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _StatsFrame extends StatelessWidget {
  const _StatsFrame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(gradient: AppTheme.tableBackdrop),
    child: SizedBox.expand(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: child,
          ),
        ),
      ),
    ),
  );
}

class _Title extends StatelessWidget {
  const _Title(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Text(
    label,
    textAlign: TextAlign.center,
    style: AppTheme.display.copyWith(fontSize: 28),
  );
}

class _Number extends StatelessWidget {
  const _Number(this.value, this.label);
  final String value, label;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(value, style: AppTheme.display.copyWith(fontSize: 24)),
      Text(label),
    ],
  );
}

class _Bar extends StatelessWidget {
  const _Bar(this.label, this.value);
  final String label;
  final int value;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      _Rank(label, value, percent: true),
      LinearProgressIndicator(value: value / 100, color: AppTheme.positive),
    ],
  );
}

class _Trend extends StatelessWidget {
  const _Trend({required this.results});
  final List<BlackjackSessionResult> results;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final scores = [for (final result in results) result.metrics.bestStreak];
    final peak = scores.fold(1, (a, b) => a > b ? a : b);
    return Semantics(
      label: t.statsTrend,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final score in scores)
            Expanded(
              child: Tooltip(
                message: t.runStreak(score),
                child: Container(
                  height: 4 + 34 * score / peak,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.cardIvory,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Rank extends StatelessWidget {
  const _Rank(this.label, this.value, {this.percent = false});
  final String label;
  final int value;
  final bool percent;
  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = percent
        ? NumberFormat.percentPattern(t.localeName).format(value / 100)
        : NumberFormat.decimalPattern(t.localeName).format(value);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(label)),
        Text(text, style: AppTheme.display),
      ],
    );
  }
}
