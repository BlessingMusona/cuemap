import 'package:cuemap/cuemap_brand_widgets.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('opening logo plays once and hands off to ready workspace', (tester) async {
    var completed = 0;
    await tester.pumpWidget(MaterialApp(theme: portalTheme(),
      home: StatefulBuilder(builder: (context, update) => Scaffold(
        body: completed == 0
          ? CueMapOpening(onComplete: () => update(() { completed++; }))
          : const Text('Ready'),
      )),
    ));
    expect(find.byKey(const ValueKey('cuemap-opening-mark')), findsOneWidget);
    final mark = find.byKey(const ValueKey('cuemap-opening-mark'));
    final resting = tester.widget<CustomPaint>(mark).painter!;
    await tester.pump(const Duration(seconds: 1));
    expect(completed, 0);
    expect(tester.widget<CustomPaint>(mark).painter!.shouldRepaint(resting), isFalse);
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.widget<CustomPaint>(mark).painter!.shouldRepaint(resting), isTrue);
    expect(completed, 0);
    await tester.pumpAndSettle();
    expect(completed, 1);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.byType(CueMapOpening), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion bypasses startup animation', (tester) async {
    var completed = 0;
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      home: Scaffold(body: CueMapOpening(onComplete: () { completed++; })),
    ));
    await tester.pumpAndSettle();
    expect(completed, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
}
