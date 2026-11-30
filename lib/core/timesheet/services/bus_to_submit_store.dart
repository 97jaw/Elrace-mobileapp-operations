import 'dart:convert';

import 'package:el_race/core/timesheet/models/bus_staged_entry.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local "To Submit" list for the Bus Attendance screen, one list per foreman.
///
/// Unlike [TimesheetCaptureSessionStore] there is no 1-hour expiry. An entry
/// stays until it is submitted, removed by the user, or older than the submit
/// window.
abstract final class BusToSubmitStore {
  static const _prefix = 'tm_bus_to_submit_v1_';

  /// Rows older than this many days can no longer be submitted.
  static const int windowDays = 5;

  static String _key(String foremanKey) => '$_prefix$foremanKey';

  /// Saved entries for [foremanKey], with entries past the window removed.
  /// The cleaned list is written back when anything was dropped.
  static Future<List<BusStagedEntry>> load(
    String foremanKey, {
    DateTime? now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(foremanKey));
    if (raw == null || raw.isEmpty) return const [];
    final entries = <BusStagedEntry>[];
    var bad = false;
    try {
      final map = jsonDecode(raw);
      final list = map is Map ? map['entries'] : null;
      if (list is! List) {
        await prefs.remove(_key(foremanKey));
        return const [];
      }
      for (final item in list) {
        final entry = item is Map ? BusStagedEntry.fromJson(item) : null;
        if (entry == null) {
          bad = true;
        } else {
          entries.add(entry);
        }
      }
    } catch (_) {
      await prefs.remove(_key(foremanKey));
      return const [];
    }
    final fresh = withinWindow(entries, now: now);
    if (bad || fresh.length != entries.length) {
      await save(foremanKey, fresh);
    }
    return fresh;
  }

  static Future<void> save(
    String foremanKey,
    List<BusStagedEntry> entries,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (entries.isEmpty) {
      await prefs.remove(_key(foremanKey));
      return;
    }
    await prefs.setString(
      _key(foremanKey),
      jsonEncode({
        'saved_at': DateTime.now().toIso8601String(),
        'entries': [for (final entry in entries) entry.toJson()],
      }),
    );
  }

  static Future<void> clear(String foremanKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(foremanKey));
  }

  /// Entries whose work date is still inside the submit window.
  static List<BusStagedEntry> withinWindow(
    List<BusStagedEntry> entries, {
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    final today = DateTime.utc(clock.year, clock.month, clock.day);
    return [
      for (final entry in entries)
        if (_ageDays(today, entry.date) <= windowDays) entry,
    ];
  }

  static int _ageDays(DateTime today, String ymd) {
    final parts = ymd.split('-');
    final year = int.tryParse(parts.isNotEmpty ? parts[0] : '');
    final month = int.tryParse(parts.length > 1 ? parts[1] : '');
    final day = int.tryParse(parts.length > 2 ? parts[2] : '');
    if (year == null || month == null || day == null) return 1 << 20;
    return today.difference(DateTime.utc(year, month, day)).inDays;
  }
}
