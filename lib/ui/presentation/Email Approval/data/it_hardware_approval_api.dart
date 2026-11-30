import 'dart:async';
import 'dart:convert';

import 'package:el_race/ui/presentation/Email%20Approval/models/it_hardware_approval.dart';
import 'package:http/http.dart' as http;

/// Why an IT Hardware approval call failed.
enum ItHardwareApprovalErrorKind {
  /// No token, or the server answered 401.
  unauthenticated,

  /// `result.code == VALIDATION_ERROR`, or a local validation failure.
  validation,

  /// Non-2xx HTTP status.
  http,

  /// A top-level JSON-RPC `error` object.
  rpc,

  /// `result.status == "error"` with any other code.
  server,

  /// Missing or unexpected response structure.
  malformed,

  /// The request exceeded the configured timeout.
  timeout,

  /// The API was closed (its owner was disposed) before or during the call.
  cancelled,

  /// The server could not be reached.
  network,
}

/// Readable failure from the IT Hardware approval API.
///
/// [message] is safe to show to the user. It never contains a token, request
/// body or raw response body.
class ItHardwareApprovalException implements Exception {
  const ItHardwareApprovalException(
    this.kind,
    this.message, {
    this.code,
    this.statusCode,
  });

  final ItHardwareApprovalErrorKind kind;
  final String message;

  /// Server error code (e.g. `VALIDATION_ERROR`) when one was returned.
  final String? code;

  /// HTTP status for [ItHardwareApprovalErrorKind.http] and
  /// [ItHardwareApprovalErrorKind.unauthenticated] responses.
  final int? statusCode;

  @override
  String toString() => message;
}

/// Supplies the current Bearer token (null/empty when signed out).
typedef ItHardwareTokenProvider = FutureOr<String?> Function();

/// JSON-RPC client for the staging-verified IT Hardware approval endpoints:
///
/// * `GET  /api/my_approvals_grouped` (`group_type: it_hardware`)
/// * `POST /api/v2/approvals/detail`
/// * `POST /api/v2/approvals/action`
///
/// The host, HTTP client and token are injected; no environment is hardcoded.
/// Actions are sent exactly once and are never retried automatically.
class ItHardwareApprovalApi {
  ItHardwareApprovalApi({
    required this.baseUri,
    required http.Client client,
    required ItHardwareTokenProvider tokenProvider,
    this.timeout = const Duration(seconds: 30),
    bool ownsClient = false,
  })  : _client = client,
        _ownsClient = ownsClient,
        _tokenProvider = tokenProvider;

  /// Server origin. Only scheme, host and port are used; any path, query or
  /// fragment is ignored.
  final Uri baseUri;

  /// Applies to the whole request, including reading the response body.
  final Duration timeout;

  final http.Client _client;
  final bool _ownsClient;
  bool _closed = false;
  final ItHardwareTokenProvider _tokenProvider;

  static const String approvalType = 'it_hardware';
  static const String waitingPath = '/api/my_approvals_grouped';
  static const String detailPath = '/api/v2/approvals/detail';
  static const String actionPath = '/api/v2/approvals/action';

  static const String _validationCode = 'VALIDATION_ERROR';

  /// Releases the HTTP client, but only if this API owns it (`ownsClient`).
  ///
  /// An injected client is never closed here, and the API stays usable. For an
  /// owned client, closing is idempotent; in-flight and later calls fail with
  /// [ItHardwareApprovalErrorKind.cancelled].
  void close() {
    if (!_ownsClient || _closed) return;
    _closed = true;
    _client.close();
  }

  /// Lists waiting IT Hardware requests (`result.data.it_hardware`).
  Future<List<ItHardwareApprovalItem>> fetchWaiting() async {
    final data = await _call(
      'GET',
      waitingPath,
      <String, Object?>{'group_type': approvalType},
    );
    return _parse(() => ItHardwareApprovalItem.listFromData(data));
  }

  /// Loads one request (`result.data`).
  Future<ItHardwareApprovalDetail> fetchDetail(int recordId) async {
    _requireRecordId(recordId);
    final data = await _call(
      'POST',
      detailPath,
      <String, Object?>{'type': approvalType, 'record_id': recordId},
    );
    return _parse(() => ItHardwareApprovalDetail.fromJson(data));
  }

  /// Approves a request. The comment is optional unless [commentRequired]
  /// (taken from the detail's `approve_comment_required`).
  Future<void> approve(
    int recordId, {
    String? comment,
    bool commentRequired = false,
  }) {
    return _action(
      recordId,
      'approve',
      comment,
      required: commentRequired,
      missingMessage: 'A comment is required to approve this request.',
    );
  }

  /// Rejects a request. [comment] must be non-empty unless [reasonRequired]
  /// is false (taken from the detail's `reject_reason_required`).
  Future<void> reject(
    int recordId, {
    required String comment,
    bool reasonRequired = true,
  }) {
    return _action(
      recordId,
      'reject',
      comment,
      required: reasonRequired,
      missingMessage: 'A rejection reason is required.',
    );
  }

  Future<void> _action(
    int recordId,
    String action,
    String? comment, {
    required bool required,
    required String missingMessage,
  }) async {
    _requireRecordId(recordId);
    final normalized = (comment ?? '').trim();
    if (required && normalized.isEmpty) {
      throw ItHardwareApprovalException(
        ItHardwareApprovalErrorKind.validation,
        missingMessage,
        code: _validationCode,
      );
    }
    await _call(
      'POST',
      actionPath,
      <String, Object?>{
        'type': approvalType,
        'record_id': recordId,
        'action': action,
        'comment': normalized,
      },
      requireData: false,
    );
  }

  Uri _endpoint(String path) => Uri(
        scheme: baseUri.scheme,
        host: baseUri.host,
        port: baseUri.hasPort ? baseUri.port : null,
        path: path,
      );

  void _requireRecordId(int recordId) {
    if (recordId <= 0) {
      throw const ItHardwareApprovalException(
        ItHardwareApprovalErrorKind.validation,
        'Invalid request id.',
      );
    }
  }

  T _parse<T>(T Function() parse) {
    try {
      return parse();
    } on FormatException {
      throw _malformed();
    }
  }

  /// Sends one JSON-RPC call and returns `result.data`.
  Future<Map<String, dynamic>> _call(
    String method,
    String path,
    Map<String, Object?> params, {
    bool requireData = true,
  }) async {
    if (_closed) throw _cancelled();
    final token = await _tokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw const ItHardwareApprovalException(
        ItHardwareApprovalErrorKind.unauthenticated,
        'Your session has expired. Please sign in again.',
      );
    }

    final request = http.Request(method, _endpoint(path))
      ..headers.addAll(<String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      })
      ..body = jsonEncode(<String, Object?>{
        'jsonrpc': '2.0',
        'method': 'call',
        'params': params,
        'id': 1,
      });

    final http.Response response;
    try {
      response = await (() async {
        final streamed = await _client.send(request);
        return http.Response.fromStream(streamed);
      })()
          .timeout(timeout);
    } on TimeoutException {
      if (_closed) throw _cancelled();
      throw const ItHardwareApprovalException(
        ItHardwareApprovalErrorKind.timeout,
        'The request timed out. Please try again.',
      );
    } on Exception {
      // A force-closed client fails in-flight requests; report that as a
      // cancellation rather than a network problem.
      if (_closed) throw _cancelled();
      throw const ItHardwareApprovalException(
        ItHardwareApprovalErrorKind.network,
        'Could not reach the server. Check your connection and try again.',
      );
    }

    return _unwrap(response, requireData: requireData);
  }

  Map<String, dynamic> _unwrap(
    http.Response response, {
    required bool requireData,
  }) {
    final status = response.statusCode;
    if (status == 401) {
      throw ItHardwareApprovalException(
        ItHardwareApprovalErrorKind.unauthenticated,
        'Your session has expired. Please sign in again.',
        statusCode: status,
      );
    }
    if (status < 200 || status >= 300) {
      throw ItHardwareApprovalException(
        ItHardwareApprovalErrorKind.http,
        'The server returned an error (HTTP $status). Please try again.',
        statusCode: status,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw _malformed();
    }
    if (decoded is! Map) throw _malformed();

    final rpcError = decoded['error'];
    if (rpcError != null) {
      throw ItHardwareApprovalException(
        ItHardwareApprovalErrorKind.rpc,
        _rpcMessage(rpcError),
      );
    }

    final result = decoded['result'];
    if (result is! Map) throw _malformed();

    final resultStatus = result['status'];
    if (resultStatus == 'success') {
      final data = result['data'];
      if (data is Map) return Map<String, dynamic>.from(data);
      if (requireData) throw _malformed();
      return const <String, dynamic>{};
    }
    if (resultStatus == 'error') {
      final code = result['code'];
      final codeText = code is String && code.isNotEmpty ? code : null;
      throw ItHardwareApprovalException(
        codeText == _validationCode
            ? ItHardwareApprovalErrorKind.validation
            : ItHardwareApprovalErrorKind.server,
        _readable(result['message'], 'The request could not be completed.'),
        code: codeText,
      );
    }
    throw _malformed();
  }

  /// Top-level JSON-RPC `error`: prefers `error.data.message`, then
  /// `error.message`. Debug traces and other fields are never surfaced.
  String _rpcMessage(Object? error) {
    const fallback = 'The server reported an error.';
    if (error is! Map) return fallback;
    final data = error['data'];
    if (data is Map && data['message'] is String) {
      return _readable(data['message'], fallback);
    }
    return _readable(error['message'], fallback);
  }

  String _readable(Object? value, String fallback) {
    if (value is! String) return fallback;
    final text = value.trim();
    if (text.isEmpty) return fallback;
    return text.length > 300 ? '${text.substring(0, 300)}…' : text;
  }

  ItHardwareApprovalException _cancelled() => const ItHardwareApprovalException(
        ItHardwareApprovalErrorKind.cancelled,
        'The request was cancelled.',
      );

  ItHardwareApprovalException _malformed() => const ItHardwareApprovalException(
        ItHardwareApprovalErrorKind.malformed,
        'The server response was not understood.',
      );
}
