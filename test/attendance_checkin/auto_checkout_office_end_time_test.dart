import 'package:el_race/core/utils/shared_pref.dart';
import 'package:el_race/data/services/auto_checkout_service.dart';
import 'package:el_race/ui/presentation/attendance_checkin/models/checkin_context_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPref().instantiatePreferences();
  });

  group('CheckinContextModel.office_end_time', () {
    test('parses office_end_time from context data', () {
      final model = CheckinContextModel.fromJson({
        'mobile_checkin_allowed': true,
        'biotime_offices': const [],
        'biotime_terminals': const [],
        'office_end_time': '12:00',
      });
      expect(model.officeEndTime, '12:00');
    });

    test('missing office_end_time stays null for an old server', () {
      final model = CheckinContextModel.fromJson({
        'mobile_checkin_allowed': true,
        'biotime_offices': const [],
        'biotime_terminals': const [],
      });
      expect(model.officeEndTime, isNull);
    });
  });

  group('AutoCheckoutService office end', () {
    test('saves a valid HH:mm for today and ignores invalid values', () async {
      await AutoCheckoutService.saveOfficeEndTime('16:00');
      expect(SharedPref().getPreferenceString('officeEndTime'), '16:00');
      final now = DateTime.now();
      expect(
        SharedPref().getPreferenceString('officeEndTimeDate'),
        '${now.year}-${now.month}-${now.day}',
      );

      await AutoCheckoutService.saveOfficeEndTime('4pm');
      await AutoCheckoutService.saveOfficeEndTime(null);
      expect(SharedPref().getPreferenceString('officeEndTime'), '16:00');
    });

    test('uses saved office_end_time plus 10 minutes', () async {
      await AutoCheckoutService.saveOfficeEndTime('16:00');
      final now = DateTime.now();
      final target = AutoCheckoutService.autoCheckoutTargetTime(now);
      expect(target.hour, 16);
      expect(target.minute, 10);
    });

    test('falls back to Friday 12:10 when pref is not today', () async {
      await SharedPref().setPreferencesString('officeEndTime', '16:00');
      await SharedPref().setPreferencesString('officeEndTimeDate', '2026-1-1');
      final friday = DateTime(2026, 12, 25, 9, 0);
      expect(friday.weekday, DateTime.friday);
      final target = AutoCheckoutService.autoCheckoutTargetTime(friday);
      expect(target, DateTime(2026, 12, 25, 12, 10));
    });

    test('falls back to 17:10 on a weekday when pref is missing', () {
      final thursday = DateTime(2026, 12, 24, 9, 0);
      expect(thursday.weekday, DateTime.thursday);
      final target = AutoCheckoutService.autoCheckoutTargetTime(thursday);
      expect(target, DateTime(2026, 12, 24, 17, 10));
    });
  });
}
