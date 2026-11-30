import 'package:el_race/core/timesheet/models/bus_attendance_row.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  rangeTests();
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

    test('an older server without the fields is complete and submit is on', () {
      final day = BusAttendanceDay.fromJson({
        'date': '2026-11-25',
        'labours': const [],
      });
      expect(day.truncated, isFalse);
      expect(day.submitEnabled, isTrue);
      expect(day.canSubmit, isTrue);
    });

    test('only an explicit false turns submit off', () {
      for (final raw in <Object?>[false, 'false', 'False', 0, '0', 'off']) {
        final day = BusAttendanceDay.fromJson({
          'date': '2026-11-25',
          'submit_enabled': raw,
        });
        expect(day.submitEnabled, isFalse, reason: '$raw');
        expect(day.canSubmit, isFalse, reason: '$raw');
      }
      for (final raw in <Object?>[true, 'true', 1, null, '']) {
        final day = BusAttendanceDay.fromJson({
          'date': '2026-11-25',
          'submit_enabled': raw,
        });
        expect(day.submitEnabled, isTrue, reason: '$raw');
      }
    });

    test('truncated only counts when the server says so', () {
      for (final raw in <Object?>[false, null, 'false', 0, '']) {
        final day = BusAttendanceDay.fromJson({
          'date': '2026-11-25',
          'truncated': raw,
        });
        expect(day.truncated, isFalse, reason: '$raw');
      }
    });

    test('canSubmit needs submit_enabled and a complete range', () {
      BusAttendanceDay day({bool truncated = false, bool enabled = true}) =>
          BusAttendanceDay(
            date: '2026-11-25',
            truncated: truncated,
            submitEnabled: enabled,
          );
      expect(day().canSubmit, isTrue);
      expect(day(enabled: false).canSubmit, isFalse);
      expect(day(truncated: true).canSubmit, isFalse);
      expect(day(truncated: true, enabled: false).canSubmit, isFalse);
    });

    test('error and disabled days never allow submit', () {
      final day = DateTime(2026, 11, 25);
      expect(BusAttendanceDay.disabled(day).canSubmit, isFalse);
      expect(
        BusAttendanceDay.error(date: day, code: 'BUS_ERROR', message: 'x')
            .canSubmit,
        isFalse,
      );
    });
  });
}

void rangeTests() {
  final today = DateTime(2026, 11, 30);

  BusAttendanceQuery pick({
    required DateTime from,
    required DateTime to,
    required DateTime picked,
    required bool pickedFrom,
  }) =>
      busRangeAfterPick(
        from: from,
        to: to,
        picked: picked,
        pickedFrom: pickedFrom,
        today: today,
      );

  group('busRangeAfterPick (max 7 days)', () {
    test('an earlier From past 7 days pulls To back to 7 days', () {
      final r = pick(
        from: today,
        to: today,
        picked: DateTime(2026, 11, 1),
        pickedFrom: true,
      );
      expect(r.fromDay, DateTime(2026, 11, 1));
      expect(r.toDay, DateTime(2026, 11, 7));
    });

    test('From after To pulls To up to From', () {
      final r = pick(
        from: DateTime(2026, 11, 20),
        to: DateTime(2026, 11, 25),
        picked: DateTime(2026, 11, 27),
        pickedFrom: true,
      );
      expect(r.fromDay, DateTime(2026, 11, 27));
      expect(r.toDay, DateTime(2026, 11, 27));
    });

    test('an earlier To past 7 days pushes From forward', () {
      final r = pick(
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 3),
        picked: DateTime(2026, 11, 20),
        pickedFrom: false,
      );
      expect(r.toDay, DateTime(2026, 11, 20));
      expect(r.fromDay, DateTime(2026, 11, 14));
    });

    test('exactly 7 days is allowed and 8 is not', () {
      final seven = pick(
        from: DateTime(2026, 11, 10),
        to: DateTime(2026, 11, 10),
        picked: DateTime(2026, 11, 16),
        pickedFrom: false,
      );
      expect(seven.fromDay, DateTime(2026, 11, 10));
      expect(seven.toDay, DateTime(2026, 11, 16));
      final eight = pick(
        from: DateTime(2026, 11, 10),
        to: DateTime(2026, 11, 10),
        picked: DateTime(2026, 11, 17),
        pickedFrom: false,
      );
      expect(eight.fromDay, DateTime(2026, 11, 11));
      expect(eight.toDay, DateTime(2026, 11, 17));
    });

    test('From after To pulls To to From; To before From pulls From to To', () {
      final a = pick(
        from: DateTime(2026, 11, 10),
        to: DateTime(2026, 11, 12),
        picked: DateTime(2026, 11, 15),
        pickedFrom: true,
      );
      expect(a.fromDay, DateTime(2026, 11, 15));
      expect(a.toDay, DateTime(2026, 11, 15));
      final b = pick(
        from: DateTime(2026, 11, 10),
        to: DateTime(2026, 11, 12),
        picked: DateTime(2026, 11, 8),
        pickedFrom: false,
      );
      expect(b.fromDay, DateTime(2026, 11, 8));
      expect(b.toDay, DateTime(2026, 11, 8));
    });

    test('a picked day after today is clamped to today', () {
      final r = pick(
        from: today,
        to: today,
        picked: DateTime(2026, 12, 5),
        pickedFrom: false,
      );
      expect(r.toDay, today);
    });

    test('works across a month boundary', () {
      final r = pick(
        from: today,
        to: today,
        picked: DateTime(2026, 11, 28),
        pickedFrom: true,
      );
      expect(r.fromDay, DateTime(2026, 11, 28));
      expect(r.toDay, DateTime(2026, 11, 30));
    });
  });
}
