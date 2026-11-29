import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/services/alarm_service.dart';

void main() {
  test('repeating alarm chooses the next selected weekday and local time', () {
    final monday = DateTime(2026, 11, 2, 8);
    final alarmTime = DateTime(2026, 11, 2, 7, 30);

    expect(
      AlarmService.nextOccurrence(alarmTime, DateTime.monday, monday),
      DateTime(2026, 11, 9, 7, 30),
    );
    expect(
      AlarmService.nextOccurrence(alarmTime, DateTime.wednesday, monday),
      DateTime(2026, 11, 4, 7, 30),
    );
  });

  test('nextRepeat picks the earliest day and can skip one occurrence', () {
    final monday = DateTime(2026, 11, 2, 6);
    final time = DateTime(2026, 11, 2, 7, 30);
    final next = AlarmService.nextRepeat(time, [1, 3], monday);
    expect(next, DateTime(2026, 11, 2, 7, 30));
    // Pulando a de segunda, a próxima é quarta.
    expect(
      AlarmService.nextRepeat(time, [1, 3], next),
      DateTime(2026, 11, 4, 7, 30),
    );
  });
}
