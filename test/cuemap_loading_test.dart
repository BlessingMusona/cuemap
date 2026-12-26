import 'dart:async';

import 'package:cuemap/cuemap_brand_widgets.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('branded loader animates while waiting and disappears on completion', (tester) async {
    final ready = Completer<void>();
    await tester.pumpWidget(MaterialApp(
      theme: portalTheme(),
      home: Scaffold(body: FutureBuilder<void>(
        future: ready.future,
        builder: (_, snapshot) => snapshot.connectionState == ConnectionState.done
          ? const Text('Workspace ready')
          : const CueMapLoading(label: 'Opening CueMap Pro…'),
      )),
    ));
    expect(find.byType(CueWaveLoadingMark), findsOneWidget);
    expect(find.text('Opening CueMap Pro…'), findsNothing);
    expect(find.byType(CueMapWordmark), findsNothing);
    await tester.pump(const Duration(milliseconds: 420));
    // The recurring rotation is still requesting frames.
    expect(tester.binding.hasScheduledFrame, isTrue);
    ready.complete();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(CueWaveLoadingMark), findsNothing);
    expect(find.text('Workspace ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion keeps logo visible without a repeating animation', (tester) async {
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      theme: portalTheme(Brightness.dark),
      home: const Scaffold(body: CueMapLoading()),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(CueWaveLoadingMark), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('wordmark uses readable amber Pro in ${brightness.name}', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: portalTheme(brightness),
        home: const Scaffold(body: CueMapWordmark()),
      ));
      final widget = tester.widget<Text>(find.descendant(
        of: find.byType(CueMapWordmark), matching: find.byType(Text)));
      final span = widget.textSpan! as TextSpan;
      expect(span.toPlainText(), 'CueMap Pro');
      final pro = span.children!.single as TextSpan;
      expect(pro.text, 'Pro');
      expect(pro.style?.color, brightness == Brightness.dark
        ? cueWaveAmber : const Color(0xff9b5417));
    });
  }
}
