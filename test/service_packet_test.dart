import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:cuemap/service_plan.dart';
import 'package:cuemap/service_packet.dart';

void main() {
  test('service packet produces a PDF with repeated songs and section cues', () async {
    final plan = ServicePlan(name: 'Sunday', date: DateTime(2026, 12, 20), songIds: ['a', 'a']);
    final song = <String, dynamic>{
      'title': 'Test song',
      'artist': 'Test team',
      'key': 'D',
      'tempo': '120',
      'time': '4/4',
      'sections': [
        {'type': 'Intro', 'cue': 'Piano only', 'bars': '4'},
        {'type': 'Refrain', 'cue': 'Full band', 'bars': '8'},
      ],
    };
    final bytes = await buildServicePacket(
      plan: plan, songs: [song, song],
      abbreviations: {'Intro': 'I', 'Refrain': 'Rf'},
    );
    expect(ascii.decode(bytes.take(4).toList()), '%PDF');
    expect(bytes.length, greaterThan(1000));
  });

  test('an empty service can still export a cover sheet', () async {
    final bytes = await buildServicePacket(
      plan: ServicePlan(name: 'Empty service', date: DateTime(2026, 12, 20), songIds: []),
      songs: [],
      abbreviations: {},
    );
    expect(ascii.decode(bytes.take(4).toList()), '%PDF');
  });

  test('packet rejects missing occurrences instead of silently changing order', () async {
    await expectLater(
      buildServicePacket(
        plan: ServicePlan(name: 'Sunday', date: DateTime(2026, 12, 20), songIds: ['a']),
        songs: [],
        abbreviations: {},
      ),
      throwsArgumentError,
    );
  });
}
