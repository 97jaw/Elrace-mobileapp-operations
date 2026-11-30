import 'timesheet_model_parsers.dart';

/// One labour on the bus attendance day, or a punch for someone outside the team.
class BusAttendanceRow {
  const BusAttendanceRow({
    required this.empId,
    required this.name,
    required this.status,
    this.employeeId,
    this.image,
    this.busIn,
    this.busOut,
    this.hours,
    this.submitted = false,
    this.missing = false,
    this.unknown = false,
    this.inTeam = true,
    this.recordIds = const [],
    this.date,
  });

  final int? employeeId;
  final String empId;
  final String name;
  final String? image;
  final String status;
  final String? busIn;
  final String? busOut;
  final double? hours;
  final bool submitted;

  /// Team labour with no punch on a Dubai day that did have bus punches.
  final bool missing;

  /// Bus punch whose file id matches no active employee.
  final bool unknown;

  /// False when the punch is under this foreman but not in `x_labor_ids`.
  final bool inTeam;
  final List<String> recordIds;

  /// Dubai work date (`YYYY-MM-DD`) when the row is one day of a range.
  final String? date;

  bool get isComplete => status == 'complete';

  bool get isSubmitted => submitted;

  /// Dubai work date of this row; [fallback] for a single-day answer.
  String workDate(String fallback) {
    final raw = (date ?? '').trim();
    return raw.length >= 10 ? raw.substring(0, 10) : fallback;
  }

  /// `employeeId|YYYY-MM-DD`, the key used to stage and match a row.
  /// Null for a punch with no Odoo employee.
  String? stagingKey(String fallbackDate) {
    final id = employeeId;
    if (id == null) return null;
    return '$id|${workDate(fallbackDate)}';
  }

  factory BusAttendanceRow.fromJson(
    Map<String, dynamic> json, {
    bool inTeam = true,
  }) {
    final hoursRaw = json['hours'];
    double? hours;
    if (hoursRaw is num) {
      hours = hoursRaw.toDouble();
    } else if (hoursRaw != null &&
        hoursRaw.toString().isNotEmpty &&
        hoursRaw.toString().toLowerCase() != 'false') {
      hours = double.tryParse(hoursRaw.toString());
    }
    final records = json['record_ids'];
    return BusAttendanceRow(
      employeeId: tmIntOrNullFromJson(json['employee_id']),
      empId: tmStringFromJson(json['emp_id']),
      name: tmStringFromJson(json['name']),
      image: _nullableText(json['image']),
      status: tmStringFromJson(json['status']).isEmpty
          ? 'none'
          : tmStringFromJson(json['status']),
      busIn: _nullableText(json['bus_in']),
      busOut: _nullableText(json['bus_out']),
      hours: hours,
      submitted: tmBoolFromJson(json['submitted']),
      missing: tmBoolFromJson(json['missing']),
      unknown: tmBoolFromJson(json['unknown']),
      inTeam: inTeam,
      date: _nullableText(json['date']),
      recordIds: records is List
          ? [
              for (final id in records)
                if (id != null && id.toString().isNotEmpty) id.toString(),
            ]
          : const [],
    );
  }
}

/// One Dubai work date from `POST /api/v2/timesheet/bus_attendance`.
class BusAttendanceDay {
  const BusAttendanceDay({
    required this.date,
    this.sourceFreshAt,
    this.labours = const [],
    this.notInTeam = const [],
    this.truncated = false,
    this.submitEnabled = true,
    this.shadowMode = false,
    this.disabled = false,
    this.errorCode,
    this.errorMessage,
  });

  final String date;
  final String? sourceFreshAt;
  final List<BusAttendanceRow> labours;
  final List<BusAttendanceRow> notInTeam;

  /// The server stopped paging the bus API (`max_pages`), so the list may be
  /// missing days. Missing from an older server means complete.
  final bool truncated;

  /// Server switch for submitting from bus data. On by default: a server
  /// that does not send the field (older build) still allows submit, and only
  /// an explicit `false` makes the screen view-only.
  final bool submitEnabled;

  /// True when this request runs in the timesheet shadow pilot, so a submit
  /// goes to the pilot table. Missing from an older server means not a pilot
  /// request, and submit stays off.
  final bool shadowMode;
  final bool disabled;
  final String? errorCode;
  final String? errorMessage;

  bool get hasError => (errorCode ?? '').isNotEmpty;

  /// Moving a labour to To Submit needs a healthy answer and the server
  /// switch turned on.
  bool get canStage => !disabled && !hasError && submitEnabled;

  /// Final submit needs a complete range, the server switch, and a pilot
  /// request (shadow mode).
  bool get canSubmit => canStage && !truncated && shadowMode;

  /// Why Submit & Confirm is off, or null when it is allowed.
  String? get submitBlockedReason {
    if (disabled || hasError) return 'Bus data is not available';
    if (!submitEnabled) return 'Submit is turned off';
    if (!shadowMode) return 'Submit available for pilot foremen only';
    if (truncated) return 'Partial data. Choose a shorter range to submit.';
    return null;
  }

  factory BusAttendanceDay.disabled(DateTime date) {
    return BusAttendanceDay(date: _ymd(date), disabled: true);
  }

  factory BusAttendanceDay.error({
    required DateTime date,
    required String code,
    required String message,
  }) {
    return BusAttendanceDay(
      date: _ymd(date),
      errorCode: code,
      errorMessage: message,
    );
  }

  factory BusAttendanceDay.fromJson(Map<String, dynamic> json) {
    return BusAttendanceDay(
      date: tmStringFromJson(json['date']),
      sourceFreshAt: _nullableText(json['source_fresh_at']),
      labours: _rows(json['labours']),
      notInTeam: _rows(json['not_in_team'], inTeam: false),
      truncated: tmBoolFromJson(json['truncated']),
      submitEnabled: _enabledOrDefault(json['submit_enabled']),
      shadowMode: tmBoolFromJson(json['shadow_mode']),
    );
  }
}

/// Missing or blank means on; only an explicit false-like value turns it off.
bool _enabledOrDefault(Object? value) {
  if (value == null) return true;
  final raw = value.toString().trim().toLowerCase();
  if (raw.isEmpty) return true;
  return !(raw == 'false' || raw == '0' || raw == 'no' || raw == 'off');
}

List<BusAttendanceRow> _rows(Object? raw, {bool inTeam = true}) {
  if (raw is! List) return const [];
  return [
    for (final row in raw)
      if (row is Map)
        BusAttendanceRow.fromJson(
          Map<String, dynamic>.from(row),
          inTeam: inTeam,
        ),
  ];
}

String? _nullableText(Object? value) {
  final text = tmStringFromJson(value).trim();
  return text.isEmpty ? null : text;
}

/// Inclusive Dubai date range used as the bus attendance provider key.
class BusAttendanceQuery {
  const BusAttendanceQuery(this.from, this.to);

  final DateTime from;
  final DateTime to;

  DateTime get fromDay => DateTime(from.year, from.month, from.day);

  DateTime get toDay => DateTime(to.year, to.month, to.day);

  @override
  bool operator ==(Object other) =>
      other is BusAttendanceQuery &&
      fromDay == other.fromDay &&
      toDay == other.toDay;

  @override
  int get hashCode => Object.hash(fromDay, toDay);
}

/// Longest bus attendance range the app asks for, in days (inclusive).
const int kBusAttendanceMaxDays = 7;

/// The range after the user picks one bound. It keeps at most
/// [kBusAttendanceMaxDays] days and never goes past [today]. The bound the
/// user did not touch moves only when it has to.
BusAttendanceQuery busRangeAfterPick({
  required DateTime from,
  required DateTime to,
  required DateTime picked,
  required bool pickedFrom,
  required DateTime today,
}) {
  DateTime day(DateTime v) => DateTime(v.year, v.month, v.day);
  int span(DateTime a, DateTime b) =>
      DateTime.utc(b.year, b.month, b.day)
          .difference(DateTime.utc(a.year, a.month, a.day))
          .inDays +
      1;

  final limit = day(today);
  var start = day(from);
  var end = day(to);
  final chosen = day(picked).isAfter(limit) ? limit : day(picked);
  if (pickedFrom) {
    start = chosen;
    if (end.isBefore(start)) end = start;
    if (span(start, end) > kBusAttendanceMaxDays) {
      end = DateTime(
          start.year, start.month, start.day + kBusAttendanceMaxDays - 1);
      if (end.isAfter(limit)) end = limit;
    }
  } else {
    end = chosen;
    if (start.isAfter(end)) start = end;
    if (span(start, end) > kBusAttendanceMaxDays) {
      start =
          DateTime(end.year, end.month, end.day - (kBusAttendanceMaxDays - 1));
    }
  }
  return BusAttendanceQuery(start, end);
}

String _ymd(DateTime value) {
  final y = value.year.toString().padLeft(4, '0');
  final m = value.month.toString().padLeft(2, '0');
  final d = value.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}
