class CheckinBiotimeOffice {
  const CheckinBiotimeOffice({
    required this.id,
    required this.name,
    required this.code,
  });

  final int id;
  final String name;
  final String code;

  factory CheckinBiotimeOffice.fromJson(Map<String, dynamic> json) {
    return CheckinBiotimeOffice(
      id: _readInt(json['id']),
      name: json['name']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
    );
  }
}

class CheckinBiotimeTerminal {
  const CheckinBiotimeTerminal({
    required this.id,
    required this.alias,
    required this.officeId,
    required this.officeName,
  });

  final int id;
  final String alias;
  final int officeId;
  final String officeName;

  factory CheckinBiotimeTerminal.fromJson(Map<String, dynamic> json) {
    return CheckinBiotimeTerminal(
      id: _readInt(json['id']),
      alias: json['alias']?.toString() ?? '',
      officeId: _readInt(json['office_id']),
      officeName: json['office_name']?.toString() ?? '',
    );
  }
}

class CheckinAllowedProject {
  const CheckinAllowedProject({
    required this.projectId,
    required this.name,
    required this.woRefNo,
    required this.lat,
    required this.lng,
    required this.geofenceRadiusM,
    required this.accessType,
    this.hasCoordinates = true,
    this.isSelected = false,
    this.locationMissingMessage = '',
  });

  final int projectId;
  final String name;
  final String woRefNo;
  final double lat;
  final double lng;
  final double geofenceRadiusM;
  final String accessType;
  final bool hasCoordinates;

  /// Server `is_selected`: project comes from Projects Attendance.
  final bool isSelected;

  /// Server `location_missing_message` when the project has no coordinates.
  final String locationMissingMessage;

  factory CheckinAllowedProject.fromJson(Map<String, dynamic> json) {
    final lat = _readDouble(json['lat']);
    final lng = _readDouble(json['lng']);
    return CheckinAllowedProject(
      projectId: _readInt(json['project_id']),
      name: json['name']?.toString() ?? '',
      woRefNo: json['wo_ref_no']?.toString() ?? '',
      lat: lat,
      lng: lng,
      geofenceRadiusM: _readDouble(
        json['geofence_radius_m'],
        fallback: 100,
      ),
      accessType: json['access_type']?.toString() ?? 'staff',
      hasCoordinates:
          json['has_coordinates'] != false && _hasValidCoordinates(lat, lng),
      isSelected: json['is_selected'] == true,
      locationMissingMessage:
          json['location_missing_message']?.toString() ?? '',
    );
  }
}

bool _hasValidCoordinates(double lat, double lng) {
  if (lat.abs() < 1e-6 || lng.abs() < 1e-6) return false;
  return lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
}

/// Server check-out window: open | warn | blocked | not_required.
enum CheckinCheckoutMode {
  open,
  warn,
  blocked,
  notRequired,
}

CheckinCheckoutMode _parseCheckoutMode(Object? raw) {
  switch ((raw ?? '').toString().trim().toLowerCase()) {
    case 'warn':
      return CheckinCheckoutMode.warn;
    case 'blocked':
      return CheckinCheckoutMode.blocked;
    case 'not_required':
      return CheckinCheckoutMode.notRequired;
    case 'open':
    default:
      return CheckinCheckoutMode.open;
  }
}

class CheckinTodayStatus {
  const CheckinTodayStatus({
    required this.checkedIn,
    required this.checkedOut,
    required this.checkInTime,
    required this.checkOutTime,
    required this.checkInRecordId,
    required this.isToday,
    this.canCheckOut = false,
    this.checkoutMode = CheckinCheckoutMode.open,
    this.checkoutMessage,
    this.checkoutComplete = false,
  });

  final bool checkedIn;
  final bool checkedOut;
  final bool canCheckOut;
  final CheckinCheckoutMode checkoutMode;
  final String? checkoutMessage;

  /// Server `checkout_complete`: mobile check-out done today, no more check-out.
  final bool checkoutComplete;
  final String? checkInTime;
  final String? checkOutTime;
  final int? checkInRecordId;
  final bool isToday;

  factory CheckinTodayStatus.fromJson(Map<String, dynamic> json) {
    final checkedIn = json['checked_in'] == true;
    final recordId = _readIntOrNull(json['check_in_record_id']);
    final mode = _parseCheckoutMode(json['checkout_mode']);
    final canCheckOut = json.containsKey('can_check_out')
        ? json['can_check_out'] == true
        : (checkedIn || recordId != null) &&
            (mode == CheckinCheckoutMode.open ||
                mode == CheckinCheckoutMode.warn);
    final msg = json['checkout_message']?.toString().trim();
    return CheckinTodayStatus(
      checkedIn: checkedIn,
      checkedOut: json['checked_out'] == true,
      canCheckOut: canCheckOut,
      checkoutMode: mode,
      checkoutMessage: (msg == null || msg.isEmpty) ? null : msg,
      checkoutComplete: json['checkout_complete'] == true,
      checkInTime: json['check_in_time']?.toString(),
      checkOutTime: json['check_out_time']?.toString(),
      checkInRecordId: recordId,
      isToday: json['is_today'] == true,
    );
  }

  static const empty = CheckinTodayStatus(
    checkedIn: false,
    checkedOut: false,
    canCheckOut: false,
    checkoutMode: CheckinCheckoutMode.open,
    checkoutMessage: null,
    checkoutComplete: false,
    checkInTime: null,
    checkOutTime: null,
    checkInRecordId: null,
    isToday: false,
  );
}

class CheckinContextModel {
  const CheckinContextModel({
    required this.mobileCheckinAllowed,
    required this.biotimeOffices,
    required this.biotimeTerminals,
    required this.todayStatus,
    required this.defaultRadiusM,
    this.locationRequired = true,
    this.requireLinkedLocation = false,
    this.remote = false,
    this.faceRequired = false,
    this.hasFaceFallback = false,
    this.faceSelfExemptAllowed = false,
    this.profilePhotoUrl,
    this.mobileBlockReason,
    this.mobileBlockMessage,
    this.attMode,
    this.officeEndTime,
  });

  final bool mobileCheckinAllowed;
  final List<CheckinBiotimeOffice> biotimeOffices;
  final List<CheckinBiotimeTerminal> biotimeTerminals;
  final CheckinTodayStatus todayStatus;
  final double defaultRadiusM;

  /// When missing from an older server, default true (today's behaviour).
  final bool locationRequired;

  /// When `location_required` is false: if true, still block when no linked
  /// project has coordinates. Missing/old server → false (anywhere check-in).
  final bool requireLinkedLocation;

  /// Server `remote` / employee.checkin_remote — no location gates.
  final bool remote;

  /// Server `face_required` — run 1:1 face verify before check-in/out API.
  final bool faceRequired;

  /// Server `has_face_fallback` — employee already enrolled a fallback photo.
  /// Missing/old server → false (enroll still offered on check-in).
  final bool hasFaceFallback;

  /// Server `face_self_exempt_allowed`: foreman may skip face on a low-end phone.
  final bool faceSelfExemptAllowed;

  /// Profile photo URL for the success card + self template warm.
  final String? profilePhotoUrl;

  /// Server `mobile_block_reason`: why mobile check-in is off
  /// (`job_not_eligible` / `no_project_selected`). Null = not blocked by
  /// Projects Attendance (other reasons keep the generic text).
  final String? mobileBlockReason;

  /// Server `mobile_block_message`: show as-is on the disabled card.
  final String? mobileBlockMessage;

  /// Server `att_mode` (foreman / limited / all_projects / none / remote).
  final String? attMode;

  /// Server `office_end_time` (local "HH:mm"): when check-out opens today.
  final String? officeEndTime;

  bool get hasBiotimeAssignment =>
      biotimeOffices.isNotEmpty || biotimeTerminals.isNotEmpty;

  factory CheckinContextModel.fromJson(Map<String, dynamic> json) {
    final thresholds = json['thresholds'];
    final defaultRadius = thresholds is Map
        ? _readDouble(thresholds['default_radius_m'], fallback: 100)
        : 100.0;
    final photo = json['profile_photo_url']?.toString().trim();

    return CheckinContextModel(
      mobileCheckinAllowed: json['mobile_checkin_allowed'] == true,
      biotimeOffices: _mapList(
        json['biotime_offices'],
        CheckinBiotimeOffice.fromJson,
      ),
      biotimeTerminals: _mapList(
        json['biotime_terminals'],
        CheckinBiotimeTerminal.fromJson,
      ),
      todayStatus: json['today_status'] is Map
          ? CheckinTodayStatus.fromJson(
              Map<String, dynamic>.from(json['today_status'] as Map),
            )
          : CheckinTodayStatus.empty,
      defaultRadiusM: defaultRadius,
      // Missing key → true so an old server stays as strict as today.
      locationRequired: json['location_required'] != false,
      // Missing key → false so an old server keeps anywhere check-in.
      requireLinkedLocation: json['require_linked_location'] == true,
      remote: json['remote'] == true,
      faceRequired: json['face_required'] == true,
      hasFaceFallback: json['has_face_fallback'] == true,
      faceSelfExemptAllowed: json['face_self_exempt_allowed'] == true,
      profilePhotoUrl: (photo == null || photo.isEmpty) ? null : photo,
      mobileBlockReason: _readStringOrNull(json['mobile_block_reason']),
      mobileBlockMessage: _readStringOrNull(json['mobile_block_message']),
      attMode: _readStringOrNull(json['att_mode']),
      officeEndTime: _readStringOrNull(json['office_end_time']),
    );
  }
}

List<T> _mapList<T>(
  dynamic raw,
  T Function(Map<String, dynamic>) fromJson,
) {
  if (raw is! List) return const [];
  return raw
      .whereType<Map>()
      .map((e) => fromJson(Map<String, dynamic>.from(e)))
      .toList();
}

int _readInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

int? _readIntOrNull(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  return int.tryParse(value.toString());
}

double _readDouble(dynamic value, {double fallback = 0}) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? fallback;
}

String? _readStringOrNull(dynamic value) {
  if (value == null || value == false) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}
