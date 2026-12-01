import 'package:flutter_test/flutter_test.dart';

Future<void> openPoker(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.text('Poker'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Training'));
  await tester.pumpAndSettle();
}
