import 'package:el_race/core/timesheet/models/bus_attendance_row.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BusAttendanceDay.fromJson', () {
    test('reads truncated and submit_enabled from the server', () {
      final day = BusAttendanceDay.fromJson({
        'date': '2026-11-25',
        'truncated': true,
        'submit_enabled': true,
        'labours': const [],
      });
      expect(day.truncated, isTrue);
      expect(day.submitEnabled, isTrue);
    });

    test('an older server without the fields is complete and view-only', () {
      final day = BusAttendanceDay.fromJson({
        'date': '2026-11-25',
        'labours': const [],
      });
      expect(day.truncated, isFalse);
      expect(day.submitEnabled, isFalse);
    });

    test('false, null and odd values stay off', () {
      for (final raw in <Object?>[false, null, 'false', 0, '']) {
        final day = BusAttendanceDay.fromJson({
          'date': '2026-11-25',
          'truncated': raw,
          'submit_enabled': raw,
        });
        expect(day.truncated, isFalse, reason: '$raw');
        expect(day.submitEnabled, isFalse, reason: '$raw');
      }
    });

    test('error and disabled days never allow submit', () {
      final day = DateTime(2026, 11, 25);
      expect(BusAttendanceDay.disabled(day).submitEnabled, isFalse);
      expect(
        BusAttendanceDay.error(date: day, code: 'BUS_ERROR', message: 'x')
            .submitEnabled,
        isFalse,
      );
    });
  });
}
