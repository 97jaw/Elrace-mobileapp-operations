import 'dart:async';
import 'package:el_race/core/utils/shared_pref.dart';
import 'package:el_race/data/services/checkin_reminder_notification_service.dart';
import 'package:el_race/ui/presentation/landing_screen/bloc/checkin_out_bloc/check_out_bloc.dart';
import 'package:el_race/ui/presentation/home_screen/widgets/timer_controller.dart';
import 'package:el_race/utils/di.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:workmanager/workmanager.dart';

/// خدمة تنفيذ الـ Auto Check-out التلقائي في الساعة 5:10 مساءً
///
/// هذه الخدمة تستخدم WorkManager لجدولة check-out تلقائي يومياً في الساعة 5:10 مساءً
/// بدون طلب Face ID authentication
class AutoCheckoutService {
  static const String taskName = 'auto_checkout_task';
  static const String uniqueName = 'daily_auto_checkout';
  static const String _prefOfficeEnd = 'officeEndTime';
  static const String _prefOfficeEndDate = 'officeEndTimeDate';
  static const int _autoCheckoutDelayMinutes = 10;
  static final RegExp _hhmm = RegExp(r'^\d{1,2}:\d{2}$');

  /// تهيئة خدمة الـ Auto Check-out
  static Future<void> initialize() async {
    try {
      // NOTE: Workmanager().initialize() is now called once from main.dart
      // with the unified dispatcher. Do NOT call it here.
      debugPrint('✅ AutoCheckoutService initialized successfully');
    } catch (e) {
      debugPrint('❌ Error initializing AutoCheckoutService: $e');
    }
  }

  /// Persist today's server `office_end_time` and re-time auto checkout if needed.
  static Future<void> saveOfficeEndTime(String? hhmm) async {
    if (hhmm == null || !_hhmm.hasMatch(hhmm)) return;
    final now = DateTime.now();
    final today = '${now.year}-${now.month}-${now.day}';
    final changed = SharedPref().getPreferenceString(_prefOfficeEnd) != hhmm ||
        SharedPref().getPreferenceString(_prefOfficeEndDate) != today;
    await SharedPref().setPreferencesString(_prefOfficeEnd, hhmm);
    await SharedPref().setPreferencesString(_prefOfficeEndDate, today);
    if (changed && SharedPref().getPreferenceBoolean('isCheckedIn')) {
      await scheduleAutoCheckout(); // already checked in → re-time today's task
    }
  }

  /// Today's office end: server value if saved today, else Friday 12:00 / 17:00.
  static TimeOfDay _officeEndToday(DateTime now) {
    final today = '${now.year}-${now.month}-${now.day}';
    final saved = SharedPref().getPreferenceString(_prefOfficeEnd);
    final savedDate = SharedPref().getPreferenceString(_prefOfficeEndDate);
    if (savedDate == today) {
      final parsed = _parseHhmm(saved);
      if (parsed != null) return parsed;
    }
    if (now.weekday == DateTime.friday) {
      return const TimeOfDay(hour: 12, minute: 0);
    }
    return const TimeOfDay(hour: 17, minute: 0);
  }

  static TimeOfDay? _parseHhmm(String hhmm) {
    if (!_hhmm.hasMatch(hhmm)) return null;
    final parts = hhmm.split(':');
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour > 23 || minute > 59) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  /// Auto checkout fires 10 minutes after today's office end.
  @visibleForTesting
  static DateTime autoCheckoutTargetTime(DateTime now) {
    final officeEnd = _officeEndToday(now);
    return DateTime(
      now.year,
      now.month,
      now.day,
      officeEnd.hour,
      officeEnd.minute,
    ).add(const Duration(minutes: _autoCheckoutDelayMinutes));
  }

  /// جدولة مهمة Auto Check-out اليومية
  ///
  /// وقت السيرفر `office_end_time` + 10 دقائق، وإلا الجمعة 12:10 / 17:10
  static Future<void> scheduleAutoCheckout() async {
    try {
      // إلغاء أي مهام سابقة
      await Workmanager().cancelByUniqueName(uniqueName);

      final now = DateTime.now();
      DateTime targetTime = autoCheckoutTargetTime(now);

      // إذا فات وقت اليوم، جدول للغد
      if (now.isAfter(targetTime)) {
        targetTime = targetTime.add(const Duration(days: 1));
      }

      final delay = targetTime.difference(now);

      debugPrint('🕐 Scheduling auto checkout at: ${targetTime.toString()}');
      debugPrint('⏱️ Delay: ${delay.inMinutes} minutes');

      // جدولة المهمة اليومية
      await Workmanager().registerPeriodicTask(
        uniqueName,
        taskName,
        frequency: const Duration(days: 1), // يومياً
        initialDelay: delay,
        constraints: Constraints(
          networkType: NetworkType.connected,
        ),
      );

      debugPrint('✅ Auto checkout scheduled successfully');
    } catch (e) {
      debugPrint('❌ Error scheduling auto checkout: $e');
    }
  }

  /// إلغاء جدولة Auto Check-out
  static Future<void> cancelAutoCheckout() async {
    try {
      await Workmanager().cancelByUniqueName(uniqueName);
      debugPrint('✅ Auto checkout cancelled');
    } catch (e) {
      debugPrint('❌ Error cancelling auto checkout: $e');
    }
  }

  /// تنفيذ Auto Check-out الآن (للاختبار)
  static Future<void> executeAutoCheckoutNow() async {
    try {
      debugPrint('🚀 Executing auto checkout now...');
      await _performAutoCheckout();
    } catch (e) {
      debugPrint('❌ Error executing auto checkout: $e');
    }
  }

  /// تنفيذ عملية Auto Check-out الفعلية
  static Future<void> _performAutoCheckout() async {
    try {
      // التحقق من حالة Check-in
      final isCheckedIn = SharedPref().getPreferenceBoolean('isCheckedIn');

      if (!isCheckedIn) {
        debugPrint('ℹ️ User is not checked in, skipping auto checkout');
        return;
      }

      // الحصول على checkInRecordId
      final checkInRecordId = SharedPref().getPreferenceInt('checkInRecordId');

      if (checkInRecordId == 0) {
        debugPrint('⚠️ No check-in record found');
        return;
      }

      debugPrint('🔄 Performing auto checkout for record: $checkInRecordId');

      // تنفيذ Check-out بدون Face ID (isAutoCheckout = true)
      sl
          .get<CheckOutBloc>()
          .add(CheckOutET(checkInRecordId, isAutoCheckout: true));

      // إيقاف المؤقت
      try {
        Get.find<TimerController>().stopTimer();
      } catch (e) {
        debugPrint('⚠️ Timer not found (app might be closed): $e');
      }

      // تحديث الحالة
      await SharedPref().setPreferencesBoolean('isCheckedIn', false);
      await SharedPref().setPreferenceInt('checkInRecordId', 0);
      await SharedPref().removePreference('checkInProjectId');
      await SharedPref().removePreference('checkInBranchId');
      await SharedPref().removePreference('checkInAuthMethod');

      try {
        await CheckInReminderNotificationService().updateReminders();
      } catch (e) {
        debugPrint('⚠️ Error updating reminders after auto checkout: $e');
      }

      debugPrint('✅ Auto checkout completed successfully');
    } catch (e) {
      debugPrint('❌ Error performing auto checkout: $e');
    }
  }
}

// NOTE: The callbackDispatcher has been moved to
// unified_workmanager_dispatcher.dart to avoid conflicts.
