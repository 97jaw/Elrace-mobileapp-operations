import 'dart:developer';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:el_race/core/utils/network_error.dart';
import 'package:el_race/ui/presentation/signin/data/repository.dart';
import 'package:el_race/utils/api_query.dart';
import 'package:intl/intl.dart';

import '../../../../utils/urll_utils.dart';

UserRepo _userRepo = UserRepo();

ApiQuery _apiQuery = ApiQuery();

/// Check-In Repository
///
/// Time Tracking Rules:
/// • Check-in is global and unified across all projects
/// • Does not send project-specific information in the API call
/// • Timer starts with fixed 8-hour duration regardless of project
/// • Detailed project-based time tracking is handled via job missions
///
/// NOTE: The 8 working hours are global and shared across all projects.
///       Switching projects does NOT reset or create a new timer.
class CheckInREpo {
  Future<Response?> checkInUser(
    String lat,
    String long, {
    bool? faceVerified,
    double? faceScore,
    bool? livenessOk,
    int? projectId,
  }) async {
    final loginResponse = await _userRepo.getLoginResponse();

    var token = loginResponse!.result!.token!;
    var userResponse = await _userRepo.getLoginResponse();
    var deviceInfo = await _userRepo.getDeviceInfo();
    try {
      final userData = userResponse!.result!.data;
      final resolvedUserId = userData?.uid ??
          userData?.odoo_user_id ??
          userData?.employee_id ??
          int.tryParse(userData?.emp_id ?? '') ??
          int.tryParse(userData?.emp_profile_id ?? '') ??
          0;

      Map<String, String> header = {
        "Content-Type": "application/json",
        'Accept': 'application/json',
        "Authorization": "Bearer $token"
      };
      // Compute fresh timestamp at call time (NOT at import time)
      final String formattedDate =
          DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());
      final parsedDeviceId = int.tryParse(deviceInfo ?? '');
      final parsedLat = double.tryParse(lat);
      final parsedLong = double.tryParse(long);

      final params = <String, dynamic>{
        "user_id": resolvedUserId,
        "device_id": parsedDeviceId ?? deviceInfo,
        "checkin_date_time": formattedDate,
        // Full-precision GPS (do not round — 2 decimals ≈ 800 m).
        "check_in_long": parsedLong ?? long,
        "check_in_lat": parsedLat ?? lat,
      };
      if (faceVerified != null) params['face_verified'] = faceVerified;
      if (faceScore != null) params['face_score'] = faceScore;
      if (livenessOk != null) params['liveness_ok'] = livenessOk;
      if (projectId != null && projectId > 0) params['project_id'] = projectId;
      Map<String, dynamic> data = {
        "jsonrpc": "2.0",
        "params": params,
      };

      final checkInUrl = UrlUtil.baseUrl + UrlUtil.checkInApi;
      final prettyPayload = const JsonEncoder.withIndent('  ').convert(data);

      print('📤 [CHECK-IN API] URL: $checkInUrl');
      print('📤 [CHECK-IN API] Headers: $header');
        print('🆔 [CHECK-IN API] Resolved user_id: $resolvedUserId '
          '(uid=${userData?.uid}, odoo_user_id=${userData?.odoo_user_id}, '
          'employee_id=${userData?.employee_id}, emp_id=${userData?.emp_id}, '
          'emp_profile_id=${userData?.emp_profile_id})');
      print('📤 [CHECK-IN API] Payload:\n$prettyPayload');

      Response? response = await _apiQuery.postQuery(
          UrlUtil.checkInApi, header, data, 'checkin', true);
      log(UrlUtil.checkInApi);
      log(data.toString());
      log('checkInUser: ${response.toString()}');

      return response!;
    } catch (e) {
      log('checkInUser $e');
      throw Exception(friendlyNetworkError(e));
    }
  }
}
