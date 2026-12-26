import 'package:cuemap/cuemap_brand_widgets.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Workspace extends StatefulWidget {
  const _Workspace();
  @override
  State<_Workspace> createState() => _WorkspaceState();
}
class _WorkspaceState extends State<_Workspace> {
  int count = 0;
  @override
  Widget build(BuildContext context) => MaterialApp(home: Scaffold(body: Center(
    child: TextButton(onPressed: () => setState(() => count++), child: Text('Workspace $count')),
  )));
}

void main() {
  testWidgets('assembled mark zooms into mounted workspace without resetting its state', (tester) async {
    await tester.pumpWidget(CueMapLaunchTransition(
      ready: true,
      workspace: const _Workspace(),
      theme: portalTheme(), darkTheme: portalTheme(Brightness.dark),
    ));
    final state = tester.state<_WorkspaceState>(find.byType(_Workspace));
    expect(find.byType(CueMapOpening), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CueMapOpening), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(CueMapOpening), findsNothing);
    expect(tester.state<_WorkspaceState>(find.byType(_Workspace)), same(state));
    await tester.tap(find.text('Workspace 0'));
    await tester.pumpAndSettle();
    expect(find.text('Workspace 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('final zoom grows past the screen instead of stopping at 2x', (tester) async {
    await tester.pumpWidget(CueMapLaunchTransition(
      ready: true, workspace: const _Workspace(),
      theme: portalTheme(), darkTheme: portalTheme(Brightness.dark),
    ));
    await tester.pump(const Duration(milliseconds: 1750));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 740));
    final zoom = tester.widget<Transform>(
      find.byKey(const ValueKey('cuemap-fullscreen-zoom')),
    );
    // The default 800x600 test viewport requires substantially more than 2x.
    expect(zoom.transform.entry(0, 0), greaterThan(5));
    await tester.pumpAndSettle();
    expect(find.text('Workspace 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('slow startup uses the logo alone until the backend is ready', (tester) async {
    var ready = false;
    late StateSetter update;
    await tester.pumpWidget(StatefulBuilder(builder: (_, setState) {
      update = setState;
      return CueMapLaunchTransition(
        ready: ready,
        workspace: ready ? const _Workspace() : const SizedBox.expand(),
        theme: portalTheme(), darkTheme: portalTheme(Brightness.dark),
      );
    }));
    await tester.pump(const Duration(milliseconds: 1750));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pump();
    expect(find.byType(CueMapOpening), findsNothing);
    expect(find.byType(CueWaveLoadingMark), findsOneWidget);
    expect(find.text('Opening CueMap Pro…'), findsNothing);
    expect(find.byType(CueMapWordmark), findsNothing);
    update(() => ready = true);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(CueWaveLoadingMark), findsNothing);
    expect(find.text('Workspace 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduce motion skips the animated reveal', (tester) async {
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true, size: Size(800, 600)),
      child: CueMapLaunchTransition(
        ready: true, workspace: const _Workspace(),
        theme: portalTheme(), darkTheme: portalTheme(Brightness.dark),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(CueMapOpening), findsNothing);
    expect(find.text('Workspace 0'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
}
