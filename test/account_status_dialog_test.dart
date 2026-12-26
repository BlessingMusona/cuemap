import 'package:cuemap/account_status_dialog.dart';
import 'package:cuemap/cuemap_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('status selection returns only a changed value (${brightness.name})', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = brightness == Brightness.light
        ? const Size(980, 750) : const Size(360, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      String? result;
      await tester.pumpWidget(MaterialApp(
        theme: portalTheme(brightness),
        home: Builder(builder: (context) => Scaffold(body: Center(child: FilledButton(
          onPressed: () async {
            result = await showDialog<String>(context: context, builder: (_) => const AccountStatusDialog(
              name: 'Member', username: 'member', currentStatus: 'approved',
            ));
          },
          child: const Text('Review account'),
        )))),
      ));
      await tester.tap(find.text('Review account'));
      await tester.pumpAndSettle();
      expect(find.text('Manage account access'), findsOneWidget);
      final continueButton = find.ancestor(
        of: find.text('Continue'), matching: find.byWidgetPredicate((w) => w is FilledButton));
      expect(tester.widget<FilledButton>(continueButton).onPressed, isNull);
      final suspended = find.byKey(const ValueKey('account-status-suspended'));
      await tester.ensureVisible(suspended);
      await tester.tap(suspended);
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(tester.widget<FilledButton>(continueButton).onPressed, isNotNull);
      await tester.tap(continueButton);
      await tester.pumpAndSettle();
      expect(result, 'suspended');
      await tester.tap(find.text('Review account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(tester.takeException(), isNull);
    });
  }
}
