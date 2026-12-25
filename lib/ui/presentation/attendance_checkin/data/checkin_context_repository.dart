import 'dart:async';
import 'dart:convert';

import 'package:el_race/core/site_management/face_recognition/face_min_device_check.dart';
import 'package:el_race/core/utils/network_error.dart';
import 'package:el_race/core/utils/shared_pref.dart';
import 'package:el_race/data/services/auto_checkout_service.dart';
import 'package:el_race/ui/presentation/attendance_checkin/models/checkin_context_model.dart';
import 'package:el_race/ui/presentation/signin/data/model.dart';
import 'package:el_race/utils/urll_utils.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

class CheckinContextRepository {
  Future<CheckinContextModel> fetchCheckinContext() async {
    final token = await _resolveToken();
    if (token == null || token.isEmpty) {
      throw Exception('No valid session. Token is missing.');
    }

    final url = Uri.parse('${UrlUtil.baseUrl}${UrlUtil.checkinContextApi}');
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };
    final body = jsonEncode({
      'jsonrpc': '2.0',
      'params': {},
    });

    final request = http.Request('POST', url)
      ..headers.addAll(headers)
      ..body = body;

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await request.send().timeout(const Duration(seconds: 20)),
      );
    } catch (e) {
      throw Exception(friendlyNetworkError(e));
    }
    if (response.statusCode != 200) {
      throw Exception(
          'Failed to load check-in context: ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body);
    final result = decoded['result'];
    if (result is! Map) {
      throw Exception('Invalid check-in context response.');
    }

    if (result['status'] == 'error') {
      throw Exception(
          result['message']?.toString() ?? 'Check-in context error.');
    }

    final data = result['data'];
    if (data is! Map) {
      throw Exception('Check-in context data is missing.');
    }

    final model = CheckinContextModel.fromJson(Map<String, dynamic>.from(data));
    await AutoCheckoutService.saveOfficeEndTime(model.officeEndTime);
    return model;
  }

  /// Foreman on a low-end phone: turn off face check for this account.
  Future<({bool ok, String? error})> requestFaceDeviceExemption({
    required String reason, // 'device' | 'timeout'
    required String action, // 'check_in' | 'check_out'
  }) async {
    final token = await _resolveToken();
    if (token == null || token.isEmpty) {
      return (ok: false, error: 'No valid session. Token is missing.');
    }

    try {
      final device = await FaceMinDeviceCheck.evaluate();
      final pkg = await PackageInfo.fromPlatform();
      final url =
          Uri.parse('${UrlUtil.baseUrl}${UrlUtil.faceDeviceExemptionApi}');
      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'jsonrpc': '2.0',
              'params': {
                'reason': reason,
                'action': action,
                'device': {
                  'model': device.model,
                  'os': device.osLabel,
                  'ram_gb': device.ramGb,
                  'emb_ms': device.embMs,
                  'pad_ms': device.padPairMs,
                  'app_version': '${pkg.version}+${pkg.buildNumber}',
                },
              },
            }),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        return (ok: false, error: 'Request failed.');
      }
      final decoded = jsonDecode(response.body);
      final result = decoded is Map ? decoded['result'] : null;
      if (result is Map && result['status'] == 'success') {
        return (ok: true, error: null);
      }
      final message = result is Map ? result['message']?.toString() : null;
      return (
        ok: false,
        error:
            (message == null || message.isEmpty) ? 'Request failed.' : message,
      );
    } catch (e) {
      return (ok: false, error: friendlyNetworkError(e));
    }
  }

  /// Map search panel: staff_list + supervisor projects with coordinates.
  Future<List<CheckinAllowedProject>> fetchCheckinMapProjects({
    String? keyword,
  }) async {
    final token = await _resolveToken();
    if (token == null || token.isEmpty) {
      throw Exception('No valid session. Token is missing.');
    }

    final url = Uri.parse('${UrlUtil.baseUrl}${UrlUtil.checkinProjectsApi}');
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };
    final params = <String, dynamic>{};
    if (keyword != null && keyword.trim().isNotEmpty) {
      params['keyword'] = keyword.trim();
    }
    final body = jsonEncode({
      'jsonrpc': '2.0',
      'params': params,
    });

    final request = http.Request('POST', url)
      ..headers.addAll(headers)
      ..body = body;

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await request.send().timeout(const Duration(seconds: 20)),
      );
    } catch (e) {
      throw Exception(friendlyNetworkError(e));
    }
    if (response.statusCode != 200) {
      throw Exception(
          'Failed to load check-in projects: ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body);
    final result = decoded['result'];
    if (result is! Map) {
      throw Exception('Invalid checkin_projects response.');
    }

    if (result['status'] == 'error') {
      throw Exception(
        result['message']?.toString() ?? 'checkin_projects error.',
      );
    }

    final data = result['data'];
    if (data is! List) {
      throw Exception('Check-in project list is missing.');
    }

    return data
        .whereType<Map>()
        .map(
          (row) => CheckinAllowedProject.fromJson(
            Map<String, dynamic>.from(row),
          ),
        )
        .toList();
  }

  Future<Map<String, dynamic>> validateUserLocation({
    required int projectId,
    required double latitude,
    required double longitude,
  }) async {
    final token = await _resolveToken();
    if (token == null || token.isEmpty) {
      throw Exception('No valid session. Token is missing.');
    }

    final url =
        Uri.parse('${UrlUtil.baseUrl}${UrlUtil.validateUserLocationApi}');
    final http.Response response;
    try {
      response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'jsonrpc': '2.0',
              'params': {
                'project_id': projectId,
                'check_in_lat': latitude,
                'check_in_long': longitude,
                'office': null,
              },
            }),
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw Exception(friendlyNetworkError(e));
    }

    if (response.statusCode != 200) {
      throw Exception('Location validation failed: ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body);
    final result = decoded['result'];
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return {'status': 'error', 'message': 'Invalid validation response.'};
  }

  Future<String?> _resolveToken() async {
    var token = SharedPref.getLoginData().result?.token;
    if (token != null && token.isNotEmpty) return token;

    final storedData = SharedPref().getPreferenceString('loginResponse');
    if (storedData.isEmpty) return null;

    final jsonData = jsonDecode(storedData);
    final storedLoginResponse = LoginResponseModel.fromJson(jsonData);
    return storedLoginResponse.result?.token;
  }
}
