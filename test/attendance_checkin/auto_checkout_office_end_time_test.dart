import 'package:el_race/data/services/auto_checkout_service.dart';
import 'package:el_race/ui/presentation/attendance_checkin/models/checkin_context_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AutoCheckoutService stays switched off', () {
    expect(AutoCheckoutService.enabled, isFalse);
  });

  group('CheckinContextModel.office_end_time', () {
    test('parses office_end_time 12:00', () {
      final model = CheckinContextModel.fromJson({
        'mobile_checkin_allowed': true,
        'biotime_offices': const [],
        'biotime_terminals': const [],
        'office_end_time': '12:00',
      });
      expect(model.officeEndTime, '12:00');
    });

    test('missing office_end_time is null', () {
      final model = CheckinContextModel.fromJson({
        'mobile_checkin_allowed': true,
        'biotime_offices': const [],
        'biotime_terminals': const [],
      });
      expect(model.officeEndTime, isNull);
    });
  });

  group('AutoCheckoutService.officeEndFor', () {
    test('saved today 16:00 returns 16:00', () {
      final now = DateTime(2026, 12, 24, 9, 0);
      final today = '${now.year}-${now.month}-${now.day}';
      expect(
        AutoCheckoutService.officeEndFor(now, '16:00', today),
        const TimeOfDay(hour: 16, minute: 0),
      );
    });

    test('saved on an old date falls back', () {
      final thursday = DateTime(2026, 12, 24, 9, 0);
      expect(thursday.weekday, DateTime.thursday);
      expect(
        AutoCheckoutService.officeEndFor(thursday, '16:00', '2026-1-1'),
        const TimeOfDay(hour: 17, minute: 0),
      );
    });

    test('Friday fallback is 12:00', () {
      final friday = DateTime(2026, 12, 25, 9, 0);
      expect(friday.weekday, DateTime.friday);
      expect(
        AutoCheckoutService.officeEndFor(friday, null, null),
        const TimeOfDay(hour: 12, minute: 0),
      );
    });

    test('weekday fallback is 17:00', () {
      final thursday = DateTime(2026, 12, 24, 9, 0);
      expect(thursday.weekday, DateTime.thursday);
      expect(
        AutoCheckoutService.officeEndFor(thursday, null, null),
        const TimeOfDay(hour: 17, minute: 0),
      );
    });
  });
}
