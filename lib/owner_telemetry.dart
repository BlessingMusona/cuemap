import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

bool _installed = false;
DateTime? _lastError;

Future<void> recordCueMapEvent(String event, {String? code}) async {
  try {
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return;
    await client.rpc('cuemap_record_operational_event', params: {
      'p_event': event,
      'p_platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
      'p_version': const String.fromEnvironment('CUEMAP_VERSION', defaultValue: '1.0.0'),
      'p_code': code,
    });
  } catch (_) {
    // Telemetry must never interfere with sign-in, sharing, or error handling.
  }
}

void _recordError(String code) {
  final now = DateTime.now();
  if (_lastError != null && now.difference(_lastError!) < const Duration(seconds: 30)) return;
  _lastError = now;
  unawaited(recordCueMapEvent('client_error', code: code));
}

void installCueMapTelemetry() {
  if (_installed) return;
  _installed = true;
  final previousFlutter = FlutterError.onError;
  FlutterError.onError = (details) {
    _recordError('flutter_framework');
    if (previousFlutter != null) {
      previousFlutter(details);
    } else {
      FlutterError.presentError(details);
    }
  };
  final previousRuntime = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (error, stack) {
    _recordError('uncaught_runtime');
    return previousRuntime?.call(error, stack) ?? false;
  };
}
