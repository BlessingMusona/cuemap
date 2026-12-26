import 'package:cuemap/cuemap_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Cue Wave PNG is bundled as a Flutter asset', () async {
    final data = await rootBundle.load(CueWaveLogo.assetPath);
    expect(data.lengthInBytes, greaterThan(1000));
    expect(data.buffer.asUint8List(data.offsetInBytes, 8),
        [137, 80, 78, 71, 13, 10, 26, 10]);
  });

  testWidgets('shared logo has an explicit square size', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Center(child: CueWaveLogo(size: 80))),
    ));
    final logo = find.byType(CueWaveLogo);
    expect(logo, findsOneWidget);
    expect(tester.getSize(logo), const Size(80, 80));
    expect(tester.takeException(), isNull);
  });
}
