import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_mind_pro/main.dart';

import 'poker_navigation.dart';

void main() {
  testWidgets(
    'English shell displays the engine deck sizes and switches tabs',
    (tester) async {
      await tester.pumpWidget(const PokerMindApp());
      await openPoker(tester);

      expect(find.text('PokerMind Pro'), findsOneWidget);
      expect(find.text('Training roadmap').hitTestable(), findsOneWidget);
      expect(
        find.text('Counting drills: 10, 26, or 52 cards').hitTestable(),
        findsOneWidget,
      );

      for (final (tab, title) in [
        ('Practice', 'Practice table'),
        ('Stats', 'Training stats'),
        ('Profile', 'Your profile'),
        ('Train', 'Training roadmap'),
      ]) {
        await tester.tap(find.widgetWithText(NavigationDestination, tab));
        await tester.pumpAndSettle();
        expect(find.text(title).hitTestable(), findsOneWidget);
        if (tab == 'Practice') {
          expect(find.text('AI Table').hitTestable(), findsOneWidget);
        }
        if (tab == 'Stats') {
          expect(
            find.text('Leaderboard unavailable offline.').hitTestable(),
            findsOneWidget,
          );
        }
        if (tab == 'Profile') {
          expect(find.text('Playing offline').hitTestable(), findsOneWidget);
        }
      }
    },
  );
}
