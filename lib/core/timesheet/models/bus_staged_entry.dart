import 'package:el_race/core/timesheet/models/bus_attendance_row.dart';
import 'package:el_race/core/timesheet/services/timesheet_capture_session_store.dart';
import 'package:el_race/ui/presentation/timesheet/models/timesheet_capture_session_entry.dart';

/// Where a staged labour's times come from.
enum BusStagedSource { bus, camera }

/// One labour the foreman moved to "To Submit" on the Bus Attendance screen.
///
/// Kept on the phone until it is submitted, removed by the user, or older
/// than the submit window, so it survives closing the app for hours.
class BusStagedEntry {
  const BusStagedEntry({
    required this.employeeId,
    required this.date,
    required this.source,
    required this.empId,
    required this.name,
    required this.stagedAt,
    this.image,
    this.busIn,
    this.busOut,
    this.hours,
    this.capture,
    this.updated = false,
  });

  final int employeeId;

  /// Dubai work date, `YYYY-MM-DD`.
  final String date;
  final BusStagedSource source;

  /// File ID shown under the name.
  final String empId;
  final String name;
  final String? image;
  final DateTime stagedAt;

  /// Bus times (Dubai `YYYY-MM-DD HH:MM:SS`). Null for camera rows.
  final String? busIn;
  final String? busOut;
  final double? hours;

  /// 1:1 camera capture (lat/lon, face audit, captured_at). Camera rows only.
  final TimesheetCaptureSessionEntry? capture;

  /// The bus changed this labour's In/Out after it was staged.
  final bool updated;

  String get key => '$employeeId|$date';

  bool get isBus => source == BusStagedSource.bus;

  bool get isCamera => source == BusStagedSource.camera;

  factory BusStagedEntry.fromRow(
    BusAttendanceRow row, {
    required String date,
    required BusStagedSource source,
    required DateTime now,
    TimesheetCaptureSessionEntry? capture,
  }) {
    final isBus = source == BusStagedSource.bus;
    return BusStagedEntry(
      employeeId: row.employeeId!,
      date: date,
      source: source,
      empId: row.empId,
      name: row.name,
      image: row.image,
      stagedAt: now,
      busIn: isBus ? row.busIn : null,
      busOut: isBus ? row.busOut : null,
      hours: isBus ? row.hours : null,
      capture: isBus ? null : capture,
    );
  }

  BusStagedEntry withBusTimes({
    required String? busIn,
    required String? busOut,
    required double? hours,
    required bool updated,
  }) {
    return BusStagedEntry(
      employeeId: employeeId,
      date: date,
      source: source,
      empId: empId,
      name: name,
      image: image,
      stagedAt: stagedAt,
      busIn: busIn,
      busOut: busOut,
      hours: hours,
      capture: capture,
      updated: updated,
    );
  }

  /// A card row for the To Submit tab.
  BusAttendanceRow toRow() {
    return BusAttendanceRow(
      employeeId: employeeId,
      empId: empId,
      name: name,
      image: image,
      status: isBus ? 'complete' : 'none',
      busIn: busIn,
      busOut: busOut,
      hours: hours,
      date: date,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'employee_id': employeeId,
      'date': date,
      'source': source.name,
      'emp_id': empId,
      'name': name,
      if (image != null) 'image': image,
      'staged_at': stagedAt.toIso8601String(),
      if (busIn != null) 'bus_in': busIn,
      if (busOut != null) 'bus_out': busOut,
      if (hours != null) 'hours': hours,
      if (updated) 'updated': true,
      if (capture != null)
        'capture': TimesheetCaptureSessionStore.encodeEntry(capture!),
    };
  }

  /// Null when the stored entry is unusable.
  static BusStagedEntry? fromJson(Map<dynamic, dynamic> json) {
    final employeeId = int.tryParse(json['employee_id']?.toString() ?? '');
    final date = json['date']?.toString() ?? '';
    if (employeeId == null || date.length < 10) return null;
    final source = BusStagedSource.values.firstWhere(
      (value) => value.name == json['source']?.toString(),
      orElse: () => BusStagedSource.bus,
    );
    final captureRaw = json['capture'];
    final capture = captureRaw is Map
        ? TimesheetCaptureSessionStore.decodeEntry(captureRaw)
        : null;
    // A camera row without its capture has nothing to submit.
    if (source == BusStagedSource.camera && capture == null) return null;
    final hoursRaw = json['hours'];
    return BusStagedEntry(
      employeeId: employeeId,
      date: date.substring(0, 10),
      source: source,
      empId: json['emp_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      image: json['image']?.toString(),
      stagedAt: DateTime.tryParse(json['staged_at']?.toString() ?? '') ??
          DateTime.now(),
      busIn: json['bus_in']?.toString(),
      busOut: json['bus_out']?.toString(),
      hours: hoursRaw is num
          ? hoursRaw.toDouble()
          : double.tryParse(hoursRaw?.toString() ?? ''),
      capture: capture,
      updated: json['updated'] == true,
    );
  }
}

/// What re-applying the saved list to fresh bus data did.
class BusStagedReconcile {
  const BusStagedReconcile({
    required this.entries,
    required this.changed,
    this.dropped = const [],
  });

  final List<BusStagedEntry> entries;

  /// True when an entry was dropped or took new server times.
  final bool changed;

  /// Keys dropped because the server shows them submitted or incomplete.
  final List<String> dropped;
}

/// Re-applies [staged] to a fresh [day] covering [from]..[to] (inclusive).
///
/// - Submitted on the server: dropped.
/// - Bus row whose In/Out changed: takes the server values and is marked
///   `updated`. A bus row that is no longer complete goes back to the Bus tab.
/// - Camera rows only drop when submitted.
/// - Rows outside the range, or missing from the answer, are kept as saved.
BusStagedReconcile reconcileBusStaged({
  required List<BusStagedEntry> staged,
  required BusAttendanceDay day,
  required String from,
  required String to,
}) {
  final byKey = <String, BusAttendanceRow>{};
  for (final row in [...day.labours, ...day.notInTeam]) {
    final key = row.stagingKey(day.date);
    if (key != null) byKey[key] = row;
  }

  final kept = <BusStagedEntry>[];
  final dropped = <String>[];
  var changed = false;
  for (final entry in staged) {
    final inRange =
        entry.date.compareTo(from) >= 0 && entry.date.compareTo(to) <= 0;
    final row = inRange ? byKey[entry.key] : null;
    if (row == null) {
      kept.add(entry);
      continue;
    }
    if (row.isSubmitted) {
      dropped.add(entry.key);
      changed = true;
      continue;
    }
    if (entry.isCamera) {
      kept.add(entry);
      continue;
    }
    if (!row.isComplete) {
      dropped.add(entry.key);
      changed = true;
      continue;
    }
    final sameTimes = row.busIn == entry.busIn && row.busOut == entry.busOut;
    if (sameTimes) {
      kept.add(entry);
      continue;
    }
    kept.add(
      entry.withBusTimes(
        busIn: row.busIn,
        busOut: row.busOut,
        hours: row.hours,
        updated: true,
      ),
    );
    changed = true;
  }
  return BusStagedReconcile(entries: kept, changed: changed, dropped: dropped);
}
