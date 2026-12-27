import 'package:cuemap/cuemap_theme.dart';
import 'package:cuemap/service_phone_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 390.0, 540.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('compact service layout at $width in ${brightness.name}', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        String? action;

        await tester.pumpWidget(MaterialApp(
          theme: portalTheme(brightness),
          home: Scaffold(body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              CompactServiceHeader(
                name: 'Jterm Chapel',
                date: 'Wednesday, January 6, 2027',
                summary: '2 songs · Keys E · D',
                status: const Text('Saved to team'),
                onRename: () => action = 'rename',
                onDate: () => action = 'date',
              ),
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorder: (_, __) {},
                children: [
                  CompactServiceSongRow(
                    key: const ValueKey('song-1'),
                    index: 0, title: 'Welcome Home',
                    metadata: 'ELEVATION RHYTHM · Key E · 86 BPM · 4/4',
                    sections: '19 sections',
                    editable: true, busy: false, unavailable: false,
                    editKey: const ValueKey('edit-1'),
                    onOpen: () => action = 'view',
                    onEdit: () => action = 'edit',
                    onRemove: () => action = 'remove',
                  ),
                  CompactServiceSongRow(
                    key: const ValueKey('song-2'),
                    index: 1, title: 'All Hail King Jesus',
                    metadata: 'Bethel Music · Key D · 68 BPM · 4/4',
                    sections: '15 sections',
                    editable: true, busy: false, unavailable: false,
                    editKey: const ValueKey('edit-2'),
                    onOpen: () {},
                    onEdit: () {},
                    onRemove: () {},
                  ),
                ],
              ),
            ],
          )),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Saved to team'), findsOneWidget);
        expect(find.text('Service name'), findsNothing);
        expect(find.byType(Card), findsNothing);
        expect(find.text('Edit roadmap'), findsNWidgets(2));
        expect(find.byType(ReorderableDragStartListener), findsNWidgets(2));

        await tester.tap(find.byKey(const ValueKey('service-phone-rename')));
        expect(action, 'rename');
        await tester.tap(find.byKey(const ValueKey('service-phone-date')));
        expect(action, 'date');
        await tester.tap(find.text('Welcome Home'));
        expect(action, 'view');
        await tester.tap(find.byKey(const ValueKey('edit-1')));
        expect(action, 'edit');
        await tester.tap(find.byTooltip('Song options').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove from setlist'));
        await tester.pumpAndSettle();
        expect(action, 'remove');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('viewers see the service and can view a roadmap but cannot edit it', (tester) async {
    var opened = false;
    await tester.pumpWidget(MaterialApp(
      theme: portalTheme(Brightness.dark),
      home: Scaffold(body: Column(children: [
        const CompactServiceHeader(
          name: 'Chapel', date: 'Wednesday, January 6',
          summary: '1 song', status: Text('View-only access'),
        ),
        CompactServiceSongRow(
          index: 0, title: 'Song title', metadata: 'Key E', sections: '2 sections',
          editable: false, busy: false, unavailable: false,
          editKey: const ValueKey('edit-viewer'),
          onOpen: () => opened = true,
          onEdit: () => fail('Viewer cannot edit'),
          onRemove: () => fail('Viewer cannot remove'),
        ),
      ])),
    ));
    expect(find.byTooltip('Edit service name'), findsNothing);
    expect(find.text('Edit roadmap'), findsNothing);
    expect(find.byTooltip('Song options'), findsNothing);
    expect(find.byType(ReorderableDragStartListener), findsNothing);
    await tester.tap(find.text('Song title'));
    expect(opened, isTrue);
    expect(tester.takeException(), isNull);
  });
}
