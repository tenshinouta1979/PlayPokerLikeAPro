import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/features/counting/counting_progress.dart';
import 'package:poker_mind_pro/features/ranges/range_grid.dart';
import 'package:poker_mind_pro/main.dart';
import 'package:poker_mind_pro/theme/app_theme.dart';

import 'poker_navigation.dart';

Finder _cell(String label) => find.byKey(ValueKey(label));

MemoryCountingProgressRepository _repository({required bool unlocked}) =>
    MemoryCountingProgressRepository(
      initial: CountingProgress(
        stars: {for (final stage in CountingStage.values) stage: 2},
        equityGrades: {
          for (final stage in EquityStage.values)
            stage: !unlocked && stage == EquityStage.values.last
                ? PuzzleGrade.c
                : PuzzleGrade.b,
        },
      ),
    );

void main() {
  testWidgets('ranges stay locked until Chapter 2 clears', (tester) async {
    await tester.pumpWidget(
      PokerMindApp(progressRepository: _repository(unlocked: false)),
    );
    await openPoker(tester);
    expect(
      find.text('Clear Chapter 2 to start the hand-range drills.'),
      findsOneWidget,
    );
    expect(find.text('Early-position open'), findsNothing);
  });

  testWidgets(
    'mouse paints and touch erases on a 360px grid; review saves progress',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _repository(unlocked: true);
      await tester.pumpWidget(PokerMindApp(progressRepository: repository));
      await openPoker(tester);
      final first = find.widgetWithText(ListTile, 'Early-position open');
      final next = find.widgetWithText(ListTile, 'Button open');
      expect(tester.widget<ListTile>(next).onTap, isNull);
      await tester.ensureVisible(first);
      await tester.pumpAndSettle();
      await tester.tap(first);
      await tester.pumpAndSettle();
      final grid = find.byType(RangeGrid);
      expect(tester.getSize(grid), const Size(336, 336));
      expect(tester.getRect(_cell('22')).right, lessThanOrEqualTo(360));
      final mouse = await tester.startGesture(
        tester.getCenter(_cell('AA')),
        kind: PointerDeviceKind.mouse,
      );
      await mouse.moveTo(tester.getCenter(_cell('AQs')));
      await mouse.up();
      await tester.pumpAndSettle();
      expect(find.text('3 hands selected'), findsOneWidget);

      final touch = await tester.startGesture(tester.getCenter(_cell('AQs')));
      await touch.moveTo(tester.getCenter(_cell('AKs')));
      await touch.up();
      await tester.pumpAndSettle();
      expect(find.text('1 hand selected'), findsOneWidget);
      await tester.ensureVisible(_cell('72o'));
      await tester.pumpAndSettle();
      await tester.tap(_cell('72o'));
      await tester.pumpAndSettle();
      expect(find.text('2 hands selected'), findsOneWidget);
      await tester.tap(find.text('Lock answer'));
      await tester.pumpAndSettle();
      BoxDecoration color(String hand) =>
          tester.widget<DecoratedBox>(_cell(hand)).decoration as BoxDecoration;
      expect(color('AA').color, AppTheme.positive);
      expect((color('AKs').border as Border).top.color, AppTheme.positive);
      expect(color('72o').color, AppTheme.negative);
      expect((await repository.load()).energy.hearts, 4);
      expect((await repository.load()).rangeStars[RangeStage.earlyOpen], 1);

      final back = find.text('Back to training');
      await tester.ensureVisible(back);
      await tester.pumpAndSettle();
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(next).onTap, isNull);
      await tester.ensureVisible(first);
      await tester.pumpAndSettle();
      await tester.tap(first);
      await tester.pumpAndSettle();

      final target = RangePuzzle.forStage(
        RangeStage.earlyOpen,
      ).grade(HandRange.fromCells([])).missed;
      for (final hand in target.map(HandRange.notationForCell)) {
        await tester.ensureVisible(_cell(hand));
        await tester.pumpAndSettle();
        await tester.tap(_cell(hand));
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lock answer'));
      await tester.pumpAndSettle();
      expect(find.text('100.0% combo overlap'), findsOneWidget);
      expect((await repository.load()).rangeStars[RangeStage.earlyOpen], 3);
      expect((await repository.load()).energy.hearts, 4);
      await tester.ensureVisible(back);
      await tester.pumpAndSettle();
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(next).onTap, isNotNull);
    },
  );
}
