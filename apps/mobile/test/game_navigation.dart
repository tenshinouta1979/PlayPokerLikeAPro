import 'package:flutter_test/flutter_test.dart';

Future<void> openBlackjack(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.text('Blackjack'));
  await tester.pumpAndSettle();
}
