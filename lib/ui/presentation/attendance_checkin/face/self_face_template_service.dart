import 'package:el_race/core/site_management/face_recognition/face_min_device_check.dart';
import 'package:el_race/core/site_management/face_recognition/profile_photo_face_db.dart';
import 'package:el_race/core/timesheet/network/timesheet_odoo_employee.dart';
import 'package:el_race/core/utils/shared_pref.dart';
import 'package:flutter/foundation.dart';

enum SelfFaceTemplateStatus { pending, ready, failed }

/// Why the self template is not ready (only meaningful when status == failed).
enum SelfFaceFailure { none, noPhoto, device, timeout }

/// Builds / caches the logged-in employee's profile-photo template on
/// [ProfilePhotoFaceDb.self] — never touches [ProfilePhotoFaceDb.instance].
class SelfFaceTemplateService {
  SelfFaceTemplateService._();
  static final SelfFaceTemplateService instance = SelfFaceTemplateService._();

  SelfFaceTemplateStatus _status = SelfFaceTemplateStatus.pending;
  String? _reason;
  SelfFaceFailure _failure = SelfFaceFailure.none;
  int? _employeeId;

  SelfFaceTemplateStatus get status => _status;
  String? get reason => _reason;
  SelfFaceFailure get failure => _failure;
  int? get employeeId => _employeeId;

  static const noPhotoMessage =
      "Your profile photo can't be used for face check. Please contact HR.";
  static const deviceMessage =
      "This phone can't run face verification. Please contact your admin.";
  static const timeoutMessage =
      "Face check is taking too long on this phone. Please try again or contact your admin.";

  /// After the 15 s warm loop: a failed photo is [SelfFaceFailure.noPhoto];
  /// still pending (or anything else) is a slow-phone timeout.
  @visibleForTesting
  static SelfFaceFailure failureFor(ProfileTemplateState? last) {
    if (last == ProfileTemplateState.failed) return SelfFaceFailure.noPhoto;
    return SelfFaceFailure.timeout;
  }

  /// Warm in the background when check-in context says face is required.
  Future<void> warm({required String? profilePhotoUrl}) async {
    _status = SelfFaceTemplateStatus.pending;
    _reason = null;
    _failure = SelfFaceFailure.none;

    final data = SharedPref.getLoginData().result?.data;
    final empId = data?.employee_id ??
        int.tryParse(data?.emp_id ?? '') ??
        int.tryParse(data?.emp_profile_id ?? '') ??
        0;
    _employeeId = empId > 0 ? empId : null;
    if (_employeeId == null) {
      _fail(noPhotoMessage, SelfFaceFailure.noPhoto);
      return;
    }

    final url = (profilePhotoUrl ?? '').trim();
    if (url.isEmpty) {
      _fail(noPhotoMessage, SelfFaceFailure.noPhoto);
      return;
    }

    final device = await FaceMinDeviceCheck.evaluate();
    if (!device.passed) {
      _fail(deviceMessage, SelfFaceFailure.device);
      return;
    }

    final me = TimesheetOdooEmployee(
      id: _employeeId!,
      employeeId: _employeeId!,
      name: data?.name ?? 'Me',
      image: url,
      hasProfileImage: true,
    );

    final db = ProfilePhotoFaceDb.self;
    db.setLabour([me], targetIds: {_employeeId!}, force: true);

    ProfileTemplateState? last;
    for (var i = 0; i < 60; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      final state = db.stateOf(_employeeId!);
      last = state;
      if (state == ProfileTemplateState.ready &&
          db.hasTemplateFor(_employeeId!)) {
        _status = SelfFaceTemplateStatus.ready;
        _reason = null;
        _failure = SelfFaceFailure.none;
        debugPrint('SelfFaceTemplate: ready emp=$_employeeId');
        return;
      }
      if (state == ProfileTemplateState.failed) break;
    }

    if (failureFor(last) == SelfFaceFailure.noPhoto) {
      // Photo downloaded but no usable face in it.
      _fail(noPhotoMessage, SelfFaceFailure.noPhoto);
    } else {
      // Still building after 15 s: slow phone, not a bad photo.
      _fail(timeoutMessage, SelfFaceFailure.timeout);
    }
    debugPrint('SelfFaceTemplate: failed emp=$_employeeId reason=$_failure');
  }

  void _fail(String message, SelfFaceFailure failure) {
    _status = SelfFaceTemplateStatus.failed;
    _reason = message;
    _failure = failure;
  }

  /// After face-fallback enroll: bust CDN/browser max-age and rebuild template.
  Future<void> rewarmAfterEnroll() async {
    final empId = _employeeId;
    if (empId == null) return;
    final busted = 'https://erp.elrace.com/api/v2/employee/face_image/$empId'
        '?v=${DateTime.now().millisecondsSinceEpoch}';
    await warm(profilePhotoUrl: busted);
  }

  /// Tests: self template DB is not the foreman roster singleton.
  ProfilePhotoFaceDb templateDb() => ProfilePhotoFaceDb.self;
}
