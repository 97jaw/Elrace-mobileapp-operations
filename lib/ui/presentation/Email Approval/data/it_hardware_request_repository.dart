import 'package:el_race/core/config/feature_flags.dart';
import 'package:el_race/core/utils/shared_pref.dart';
import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_approval_api.dart';
import 'package:el_race/ui/presentation/Email%20Approval/models/it_hardware_approval.dart';
import 'package:el_race/utils/urll_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Typed repository for the staging-verified IT Hardware approval API.
///
/// Failures are thrown as [ItHardwareApprovalException].
abstract interface class ItHardwareApprovalRepository {
  Future<List<ItHardwareApprovalItem>> fetchWaiting();

  Future<ItHardwareApprovalDetail> fetchDetail(int recordId);

  /// [commentRequired] comes from the detail's `approve_comment_required`.
  Future<void> approve(
    int recordId, {
    String? comment,
    bool commentRequired = false,
  });

  /// [reasonRequired] comes from the detail's `reject_reason_required`.
  Future<void> reject(
    int recordId, {
    required String comment,
    bool reasonRequired = true,
  });
}

/// [ItHardwareApprovalRepository] backed by [ItHardwareApprovalApi].
final class RemoteItHardwareApprovalRepository
    implements ItHardwareApprovalRepository {
  const RemoteItHardwareApprovalRepository(this._api);

  final ItHardwareApprovalApi _api;

  /// Releases the HTTP client if (and only if) this repository's API owns it.
  /// Safe to call more than once. Borrowers such as the details screen must
  /// not call it.
  void close() => _api.close();

  @override
  Future<List<ItHardwareApprovalItem>> fetchWaiting() => _api.fetchWaiting();

  @override
  Future<ItHardwareApprovalDetail> fetchDetail(int recordId) =>
      _api.fetchDetail(recordId);

  @override
  Future<void> approve(
    int recordId, {
    String? comment,
    bool commentRequired = false,
  }) {
    return _api.approve(
      recordId,
      comment: comment,
      commentRequired: commentRequired,
    );
  }

  @override
  Future<void> reject(
    int recordId, {
    required String comment,
    bool reasonRequired = true,
  }) {
    return _api.reject(
      recordId,
      comment: comment,
      reasonRequired: reasonRequired,
    );
  }
}

/// Used while `ENABLE_IT_HARDWARE_API` is off: the IT category stays empty and
/// no network request is ever made.
final class DisabledItHardwareApprovalRepository
    implements ItHardwareApprovalRepository {
  const DisabledItHardwareApprovalRepository();

  static const ItHardwareApprovalException _unavailable =
      ItHardwareApprovalException(
    ItHardwareApprovalErrorKind.server,
    'IT Hardware approvals are not available yet.',
    code: 'DISABLED',
  );

  @override
  Future<List<ItHardwareApprovalItem>> fetchWaiting() async => const [];

  @override
  Future<ItHardwareApprovalDetail> fetchDetail(int recordId) =>
      Future<ItHardwareApprovalDetail>.error(_unavailable);

  @override
  Future<void> approve(
    int recordId, {
    String? comment,
    bool commentRequired = false,
  }) =>
      Future<void>.error(_unavailable);

  @override
  Future<void> reject(
    int recordId, {
    required String comment,
    bool reasonRequired = true,
  }) =>
      Future<void>.error(_unavailable);
}

/// Chooses the repository from `ENABLE_IT_HARDWARE_API` (default off).
///
/// A client created here is owned by the returned repository and released by
/// its `close()`; an injected [client] is never closed. The remote repository
/// talks to the app's single configured API host
/// ([UrlUtil.baseUrl]) with the signed-in user's token, so the token and the
/// host always belong to the same environment. [enabled], [client] and
/// [clientFactory] exist for tests; [clientFactory] creates the client that
/// the repository then owns (default: `http.Client()`).
ItHardwareApprovalRepository createItHardwareApprovalRepository({
  bool? enabled,
  http.Client? client,
  @visibleForTesting http.Client Function()? clientFactory,
}) {
  if (!(enabled ?? FeatureFlags.enableItHardwareApi)) {
    return const DisabledItHardwareApprovalRepository();
  }
  return RemoteItHardwareApprovalRepository(
    ItHardwareApprovalApi(
      baseUri: Uri.parse(UrlUtil.baseUrl),
      client: client ?? (clientFactory ?? http.Client.new)(),
      ownsClient: client == null,
      tokenProvider: () => SharedPref.getLoginDataOrNull()?.result?.token,
    ),
  );
}
