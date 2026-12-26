import 'package:cuemap/cuemap_brand_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('CueMap Pro branding renders correctly', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CueMapWordmark()),
      ),
    );

    expect(find.byType(CueMapWordmark), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
