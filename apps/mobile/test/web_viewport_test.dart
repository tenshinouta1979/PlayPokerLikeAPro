import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_mind_pro/theme/web_viewport.dart';

void main() {
  testWidgets('web viewport centers wide routes and fills narrow windows', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => WebViewport(child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (context) => Scaffold(
                    body: Text(
                      'Route width: ${MediaQuery.sizeOf(context).width}',
                    ),
                  ),
                ),
              ),
              child: const Text('Open route'),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(Scaffold), findsOneWidget);
    expect(
      tester.getRect(find.byType(Scaffold)),
      const Rect.fromLTWH(400, 0, 480, 800),
    );
    await tester.tap(find.text('Open route'));
    await tester.pumpAndSettle();
    expect(find.text('Route width: 480.0'), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();
    expect(find.text('Route width: 390.0'), findsOneWidget);
    expect(
      tester.getRect(find.byType(Scaffold)),
      const Rect.fromLTWH(0, 0, 390, 844),
    );
  });
}
