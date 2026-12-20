import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/services/alarm_upcoming.dart';

void main() {
  test('id nativo encontra o alarme único ou o dia do repetitivo', () {
    final alarms = [
      (id: 1000, days: <int>[]),
      (id: 2000, days: [1, 3, 5]),
    ];
    expect(AlarmUpcoming.matchSkip(1000, alarms), 0);
    expect(AlarmUpcoming.matchSkip(2003, alarms), 1);
    expect(AlarmUpcoming.matchSkip(2002, alarms), isNull);
    expect(AlarmUpcoming.matchSkip(999, alarms), isNull);
  });

  test('tempo restante legível', () {
    expect(AlarmUpcoming.formatRemaining(const Duration(seconds: 20)), '1 min');
    expect(AlarmUpcoming.formatRemaining(Duration.zero), 'menos de 1 min');
    expect(
      AlarmUpcoming.formatRemaining(const Duration(minutes: 23)),
      '23 min',
    );
    expect(
      AlarmUpcoming.formatRemaining(const Duration(minutes: 65)),
      '1 h 05 min',
    );
    expect(AlarmUpcoming.formatRemaining(const Duration(hours: 2)), '2 h');
  });

  test('janela de aviso é de 2 horas', () {
    final soon = UpcomingAlarm(
      nativeId: 1,
      title: 'A',
      at: DateTime.now().add(const Duration(minutes: 90)),
    );
    final later = UpcomingAlarm(
      nativeId: 1,
      title: 'A',
      at: DateTime.now().add(const Duration(hours: 3)),
    );
    expect(soon.isSoon, isTrue);
    expect(later.isSoon, isFalse);
  });
}
