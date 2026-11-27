import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_mind_pro/features/bot_table/bot_table_controller.dart';
import 'package:poker_mind_pro/features/bot_table/bot_table_screen.dart';
import 'package:poker_mind_pro/l10n/generated/app_localizations.dart';
import 'package:poker_mind_pro/theme/app_theme.dart';

void main() {
  testWidgets('review explains why folding rather than checking was a mistake', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late BotTableController controller;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BotTableScreen(
          createController: () => controller = BotTableController(
            seed: 15,
            move: (turn) => SynchronousFuture(decideBotTableTurn(turn)),
            analyze: (turn) => SynchronousFuture(analyzeBotTableHero(turn)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final call = controller.view.legal!.toCall;
    await tester.tap(find.widgetWithText(FilledButton, 'Call $call'));
    await tester.pumpAndSettle();
    expect(controller.view.street, BettingStreet.flop);
    expect(find.widgetWithText(FilledButton, 'Check'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Fold'));
    await tester.pumpAndSettle();
    expect(find.text('Flop · Fold'), findsOneWidget);
    expect(
      find.text(
        'Checking was free. You could have stayed in without committing chips.',
      ),
      findsOneWidget,
    );
    expect(
      controller.session.history.single.review.last.feedback.code,
      CoachCode.foldWhenCheckAvailable,
    );
  });

  testWidgets(
    'hero sees pot odds, can size a raise and review a finished hand',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      late BotTableController controller;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BotTableScreen(
            createController: () => controller = BotTableController(
              seed: 15,
              move: (turn) => SynchronousFuture(decideBotTableTurn(turn)),
              analyze: (turn) => SynchronousFuture(analyzeBotTableHero(turn)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final view = controller.view;
      expect(view.heroTurn, isTrue);
      expect(find.text('You · Button'), findsOneWidget);
      expect(find.text('Pot odds'), findsOneWidget);
      expect(
        find.text('${(view.potOdds! * 100).toStringAsFixed(1)}%'),
        findsWidgets,
      );
      await tester.tap(find.text('HUD on'));
      await tester.pump();
      expect(find.text('Pot odds'), findsNothing);
      await tester.tap(find.text('HUD off'));
      await tester.pump();
      expect(find.text('Pot odds'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Raise'));
      await tester.pump();
      expect(find.byType(Slider), findsOneWidget);
      await tester.tap(find.text('75% pot'));
      await tester.pump();
      expect(
        tester.widget<Slider>(find.byType(Slider)).value,
        view.targetForPotFraction(.75),
      );
      await tester.tap(find.text('All-in'));
      await tester.pump();
      expect(
        tester.widget<Slider>(find.byType(Slider)).value,
        view.legal!.maxTo,
      );
      await tester.tap(find.text('Cancel sizing'));
      await tester.pump();
      expect(find.byType(Slider), findsNothing);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Fold'));
      await tester.pumpAndSettle();
      expect(find.text('Hand result & coach'), findsOneWidget);
      expect(find.text('Decision review'), findsOneWidget);
      expect(find.text('Preflop · Fold'), findsOneWidget);
      expect(
        controller.session.history.single.review.single.play.action.type,
        ActionType.fold,
      );
      await tester.tap(find.text('Next hand'));
      await tester.pumpAndSettle();
      expect(find.text('Hand 2'), findsOneWidget);
    },
  );
}
