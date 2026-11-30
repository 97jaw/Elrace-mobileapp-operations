/// Typed models for the IT Hardware approval API (staging-verified contract).
///
/// Only fields confirmed against `GET /api/my_approvals_grouped`
/// (`group_type: it_hardware`) and `POST /api/v2/approvals/detail`
/// (`type: it_hardware`) are modelled. Unconfirmed fields are intentionally
/// absent; add them only after they are verified.
///
/// Odoo returns the boolean `false` for empty values, so every non-boolean
/// field treats `false` as "no value".
library;

/// One row of `result.data.it_hardware` in the Waiting list.
class ItHardwareApprovalItem {
  const ItHardwareApprovalItem({
    required this.id,
    this.approvalType,
    this.type,
    this.name,
    this.state,
    this.stateLabel,
    this.employeeId,
    this.empName,
    this.empId,
    this.employeeImage,
    this.date,
    this.createDate,
  });

  /// Parses one list row. Throws [FormatException] when `id` is missing or
  /// is not an integer, because a row without an id cannot be opened.
  factory ItHardwareApprovalItem.fromJson(Map<String, dynamic> json) {
    final id = itHardwareParseInt(json['id']);
    if (id == null) {
      throw const FormatException(
        'IT hardware approval item has no valid integer "id".',
      );
    }
    return ItHardwareApprovalItem(
      id: id,
      approvalType: itHardwareParseString(json['approval_type']),
      type: itHardwareParseString(json['type']),
      name: itHardwareParseString(json['name']),
      state: itHardwareParseString(json['state']),
      stateLabel: itHardwareParseString(json['state_label']),
      employeeId: itHardwareParseInt(json['employee_id']),
      empName: itHardwareParseString(json['emp_name']),
      empId: itHardwareParseString(json['emp_id']),
      employeeImage: itHardwareParseString(json['employee_image']),
      date: itHardwareParseString(json['date']),
      createDate: itHardwareParseString(json['create_date']),
    );
  }

  /// Reads the list from the `result.data` map of `my_approvals_grouped`.
  ///
  /// A missing or `false` `it_hardware` key means no requests. Anything that
  /// is present but not a list of objects throws [FormatException] instead of
  /// silently hiding a contract change.
  static List<ItHardwareApprovalItem> listFromData(Object? data) {
    if (data is! Map) {
      throw const FormatException('Approvals "data" is not an object.');
    }
    final raw = data['it_hardware'];
    if (raw == null || raw == false) return const [];
    if (raw is! List) {
      throw const FormatException('"it_hardware" is not a list.');
    }
    return List<ItHardwareApprovalItem>.unmodifiable(
      raw.map((entry) {
        if (entry is! Map) {
          throw const FormatException('"it_hardware" entry is not an object.');
        }
        return ItHardwareApprovalItem.fromJson(
          Map<String, dynamic>.from(entry),
        );
      }),
    );
  }

  /// Reads the list from a full JSON-RPC response body (already decoded):
  /// `{jsonrpc, id, result: {data: {it_hardware: [...]}}}`.
  static List<ItHardwareApprovalItem> listFromResponse(Object? decoded) =>
      listFromData(itHardwareResultData(decoded));

  final int id;
  final String? approvalType;
  final String? type;
  final String? name;

  /// Raw server state (e.g. `submitted`). Unknown values are kept as-is.
  final String? state;
  final String? stateLabel;
  final int? employeeId;
  final String? empName;
  final String? empId;
  final String? employeeImage;
  final String? date;
  final String? createDate;

  /// Map form for the map-based Waiting Approvals list.
  ///
  /// Uses the backend field names and only confirmed fields; absent values
  /// are omitted rather than defaulted.
  Map<String, dynamic> toMap() => <String, dynamic>{
        'id': id,
        if (approvalType != null) 'approval_type': approvalType,
        if (type != null) 'type': type,
        if (name != null) 'name': name,
        if (state != null) 'state': state,
        if (stateLabel != null) 'state_label': stateLabel,
        if (employeeId != null) 'employee_id': employeeId,
        if (empName != null) 'emp_name': empName,
        if (empId != null) 'emp_id': empId,
        if (employeeImage != null) 'employee_image': employeeImage,
        if (date != null) 'date': date,
        if (createDate != null) 'create_date': createDate,
      };

  /// Server label when present, otherwise the raw state. Never invents text.
  String get displayState {
    final label = stateLabel;
    if (label != null && label.isNotEmpty) return label;
    return state ?? '';
  }
}

/// One step of the approval chain (`approvals[]`).
class ItHardwareApprovalStep {
  const ItHardwareApprovalStep({
    this.id,
    this.sequence,
    this.description,
    this.approverName,
    this.delegatedTo,
    this.approved = false,
    this.skipped = false,
    this.comments,
    this.rejectReason,
    this.approveTime,
  });

  factory ItHardwareApprovalStep.fromJson(Map<String, dynamic> json) {
    return ItHardwareApprovalStep(
      id: itHardwareParseInt(json['id']),
      sequence: itHardwareParseInt(json['sequence']),
      description: itHardwareParseString(json['description']),
      approverName: itHardwareParseString(json['approver_name']),
      delegatedTo: itHardwareParseString(json['delegated_to']),
      approved: itHardwareParseBool(json['approved'], fallback: false),
      skipped: itHardwareParseBool(json['skipped'], fallback: false),
      comments: itHardwareParseString(json['comments']),
      rejectReason: itHardwareParseString(json['reject_reason']),
      approveTime: itHardwareParseString(json['approve_time']),
    );
  }

  final int? id;
  final int? sequence;
  final String? description;
  final String? approverName;
  final String? delegatedTo;
  final bool approved;
  final bool skipped;
  final String? comments;
  final String? rejectReason;

  /// Raw server timestamp text; not parsed because the format is unconfirmed.
  final String? approveTime;
}

/// One hardware line (`details.lines[]`). Only confirmed fields are modelled.
class ItHardwareLine {
  const ItHardwareLine({this.id, this.hardwareType});

  factory ItHardwareLine.fromJson(Map<String, dynamic> json) {
    return ItHardwareLine(
      id: itHardwareParseInt(json['id']),
      hardwareType: itHardwareParseString(json['hardware_type']),
    );
  }

  final int? id;
  final String? hardwareType;
}

/// Result of `POST /api/v2/approvals/detail` (the `result.data` object).
///
/// Staging-confirmed layout: the header fields (same as a list row), the
/// permission flags, `requirements` and `approvals` are directly inside
/// `result.data`; hardware lines and request info are inside `details`.
class ItHardwareApprovalDetail {
  const ItHardwareApprovalDetail({
    required this.header,
    required this.canApprove,
    required this.canReject,
    required this.rejectReasonRequired,
    required this.approveCommentRequired,
    this.requirements = const {},
    this.approvals = const [],
    this.lines = const [],
    this.project,
    this.requestType,
    this.notes,
  });

  /// Parses a full JSON-RPC response body (already `jsonDecode`d):
  /// `{jsonrpc, id, result: {status: "success", data: {...}}}`.
  ///
  /// Throws [FormatException] when the envelope is malformed or the result
  /// status is not `success`. Mapping server error messages is Phase 2.
  factory ItHardwareApprovalDetail.fromResponse(Object? decoded) {
    return ItHardwareApprovalDetail.fromJson(
      itHardwareResultData(decoded, requireSuccess: true),
    );
  }

  /// Parses the `result.data` object.
  ///
  /// Safe defaults when a flag is missing or malformed: actions are denied
  /// (`can_*` false) and comments are required (`*_required` true), so a
  /// contract change can never enable an action or skip a mandatory comment.
  factory ItHardwareApprovalDetail.fromJson(Map<String, dynamic> json) {
    final details = json['details'];
    final detailsMap = details is Map ? details : const <Object?, Object?>{};
    final requirements = json['requirements'];
    return ItHardwareApprovalDetail(
      header: ItHardwareApprovalItem.fromJson(json),
      canApprove: itHardwareParseBool(json['can_approve'], fallback: false),
      canReject: itHardwareParseBool(json['can_reject'], fallback: false),
      rejectReasonRequired: itHardwareParseBool(
        json['reject_reason_required'],
        fallback: true,
      ),
      approveCommentRequired: itHardwareParseBool(
        json['approve_comment_required'],
        fallback: true,
      ),
      requirements: requirements is Map
          ? Map<String, dynamic>.unmodifiable(
              Map<String, dynamic>.from(requirements),
            )
          : const {},
      approvals: List<ItHardwareApprovalStep>.unmodifiable(
        _objectList(json['approvals']).map(ItHardwareApprovalStep.fromJson),
      ),
      lines: List<ItHardwareLine>.unmodifiable(
        _objectList(detailsMap['lines']).map(ItHardwareLine.fromJson),
      ),
      project: itHardwareParseString(detailsMap['project']),
      requestType: itHardwareParseString(detailsMap['request_type']),
      notes: itHardwareParseString(detailsMap['notes']),
    );
  }

  /// Header fields (`id`, `name`, `state`, employee, dates).
  final ItHardwareApprovalItem header;

  /// The record id, taken from the response field `id`.
  int get recordId => header.id;

  final bool canApprove;
  final bool canReject;
  final bool rejectReasonRequired;
  final bool approveCommentRequired;

  /// `requirements` object. Its keys are unconfirmed (it was `{}` in the
  /// verified sample), so it is exposed read-only without interpretation.
  final Map<String, dynamic> requirements;
  final List<ItHardwareApprovalStep> approvals;
  final List<ItHardwareLine> lines;

  /// `details.project`: null in the verified sample; its type is otherwise
  /// unconfirmed, so only plain text values are kept.
  final String? project;
  final String? requestType;
  final String? notes;
}

/// Extracts `result.data` from a decoded JSON-RPC response.
///
/// With [requireSuccess] the `result.status` must be `success`.
Map<String, dynamic> itHardwareResultData(
  Object? decoded, {
  bool requireSuccess = false,
}) {
  if (decoded is! Map) {
    throw const FormatException('Response is not a JSON object.');
  }
  final result = decoded['result'];
  if (result is! Map) {
    throw const FormatException('Response has no "result" object.');
  }
  if (requireSuccess && result['status'] != 'success') {
    throw const FormatException('Response status is not "success".');
  }
  final data = result['data'];
  if (data is! Map) {
    throw const FormatException('Response has no "result.data" object.');
  }
  return Map<String, dynamic>.from(data);
}

List<Map<String, dynamic>> _objectList(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final entry in raw)
      if (entry is Map) Map<String, dynamic>.from(entry),
  ];
}

/// Integer, integral number or numeric string; `false`/null/anything else is
/// null. Odoo `false` therefore never becomes 0.
int? itHardwareParseInt(Object? value) {
  if (value is int) return value;
  if (value is num) {
    return value == value.truncateToDouble() ? value.toInt() : null;
  }
  if (value is String) return int.tryParse(value.trim());
  return null;
}

/// Non-empty string, or null for null/`false`/empty/non-scalar values.
String? itHardwareParseString(Object? value) {
  if (value == null || value is bool) return null;
  if (value is String) return value.isEmpty ? null : value;
  if (value is num) return value.toString();
  return null;
}

/// Strict boolean: only real booleans are accepted, anything else uses
/// [fallback].
bool itHardwareParseBool(Object? value, {required bool fallback}) {
  return value is bool ? value : fallback;
}
