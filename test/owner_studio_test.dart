import 'package:cuemap/owner_studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _StudioClient implements OwnerStudioClient {
  final calls = <String>[];
  bool unlocked = false;
  final settings = <String, dynamic>{
    'lock_enabled': true, 'lock_minutes': 10,
    'github_configured': false, 'deployments_enabled': false,
  };

  @override
  Future<StudioMap> request(String action, [StudioMap fields = const {}]) async {
    calls.add(action);
    if (action == 'status') return {'settings': settings};
    if (action == 'unlock') {
      if (fields['password'] != 'password') {
        throw const StudioRequestException(403, 'Verification failed.');
      }
      unlocked = true;
      return {'settings': settings, 'unlock_token': 'test-token',
        'expires_at': DateTime.now().add(const Duration(minutes: 10)).toIso8601String()};
    }
    if (action == 'lock') { unlocked = false; return {'ok': true}; }
    if (!unlocked) throw const StudioRequestException(423, 'Locked.');
    if (action == 'overview') return {
      'settings': settings, 'accounts': 7, 'approved': 6, 'pending': 1,
      'suspended': 0, 'declined': 0, 'teams': 2, 'copies': 3,
      'invites': 1, 'errors': 0, 'auto_approve': false, 'audit': [],
    };
    return {'rows': [], 'total': 0, 'offset': 0};
  }
}

void main() {
  testWidgets('Owner Studio hides all metrics until verified and clears them when locked', (tester) async {
    final client = _StudioClient();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OwnerStudio(client: client))));
    await tester.pumpAndSettle();
    expect(find.text('Unlock Studio'), findsOneWidget);
    expect(find.text('Registered accounts'), findsNothing);
    expect(client.calls, ['status']);
    await tester.enterText(find.byType(TextField), 'password');
    await tester.tap(find.text('Unlock Studio'));
    await tester.pumpAndSettle();
    expect(find.text('Registered accounts'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    await tester.tap(find.text('Lock Studio'));
    await tester.pumpAndSettle();
    expect(find.text('Registered accounts'), findsNothing);
    expect(find.text('Unlock Studio'), findsOneWidget);
    expect(client.unlocked, isFalse);
    expect(tester.takeException(), isNull);
  });
}
