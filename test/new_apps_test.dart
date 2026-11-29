import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/screens/expenses_page.dart';
import 'package:safereen_zone/screens/timers_page.dart';
import 'package:safereen_zone/services/day_key.dart';
import 'package:safereen_zone/services/media_codec.dart';
import 'package:safereen_zone/services/task_reminders.dart';

void main() {
  test('day key is zero padded', () {
    expect(dayKey(DateTime(2026, 1, 5)), '2026-01-05');
  });

  test('money parsing and formatting in reais', () {
    expect(parseCents('12,50'), 1250);
    expect(parseCents('12.50'), 1250);
    expect(parseCents('1.234,56'), 123456);
    expect(parseCents('1.234'), 123400);
    expect(parseCents('R\$ 7'), 700);
    expect(parseCents('0'), isNull);
    expect(parseCents('abc'), isNull);
    expect(formatCents(123456), 'R\$ 1.234,56');
    expect(formatCents(5), 'R\$ 0,05');
  });

  test('media codec round-trips base64 and ignores junk', () {
    final bytes = Uint8List.fromList([1, 2, 3, 250]);
    expect(MediaCodec.decode(MediaCodec.encode(bytes)), bytes);
    expect(MediaCodec.decode(null), isNull);
    expect(MediaCodec.decode('%%%'), isNull);
  });

  test('task reminder description', () {
    final at = DateTime(2026, 12, 3, 8, 5);
    expect(TaskReminder(at: at).describe(), '03/12 às 08:05');
    expect(TaskReminder(at: at, days: [1, 3]).describe(), '08:05 · Seg, Qua');
    expect(
      TaskReminder(at: at, days: [1, 2, 3, 4, 5, 6, 7]).describe(),
      '08:05 · todo dia',
    );
  });

  test('timer format', () {
    expect(formatTimer(const Duration(minutes: 25)), '25:00');
    expect(formatTimer(const Duration(seconds: 30)), '0:30');
    expect(formatTimer(const Duration(hours: 1, minutes: 5)), '1:05:00');
    expect(formatTimer(const Duration(seconds: -3)), '0:00');
  });
}
