import 'dart:convert';

import 'package:el_race/core/utils/network_error.dart';
import 'package:el_race/core/utils/shared_pref.dart';
import 'package:http/http.dart' as http;

class FaceFallbackRepository {
  Future<({bool ok, String? error})> enroll(String imageB64) async {
    final token = SharedPref.getLoginData().result?.token;
    final url = Uri.parse(
      'https://erp.elrace.com/api/v2/employee/face_fallback/enroll',
    );
    try {
      final resp = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'jsonrpc': '2.0',
              'params': {'image_b64': imageB64},
            }),
          )
          .timeout(const Duration(seconds: 25));
      final result = (jsonDecode(resp.body)['result'] as Map?) ?? {};
      if (result['success'] == true) return (ok: true, error: null);
      return (
        ok: false,
        error: result['message']?.toString() ?? 'Enroll failed.',
      );
    } catch (e) {
      return (ok: false, error: friendlyNetworkError(e));
    }
  }
}
