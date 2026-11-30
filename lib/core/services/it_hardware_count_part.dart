import 'dart:async';
import 'dart:math' as math;

import 'package:el_race/core/config/feature_flags.dart';
import 'package:el_race/core/services/approval_count_service.dart';
import 'package:el_race/core/utils/shared_pref.dart';
import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_approval_api.dart';
import 'package:el_race/utils/urll_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// The IT Hardware component of the approvals badge.
///
/// Kept apart from the Odoo count (like Sign Document) so that:
/// * it survives `ApprovalCountService.invalidateCache()`;
/// * it is never added twice;
/// * the existing four-category fetch is left untouched.
///
/// **Values.** Unknown (never fetched, failed, other user) is distinct from a
/// confirmed zero ([isKnown]), but both contribute `0` to the badge total, so
/// an unknown count can never inflate or invent a number.
///
/// **Freshness.** A confirmed value, or a failed attempt, is reused for 30 s
/// ([freshness]); there is no polling. Only [refreshIfStale] and [ensureFresh]
/// touch the network, and concurrent readers share one in-flight request.
///
/// **Badge path.** `ApprovalCountService.getTotalApprovalCount()` uses
/// [refreshIfStale] and reads [cached] when it returns, so a slow IT request
/// never delays the badge. When the refresh confirms a different value,
/// listeners are notified once and re-read the total (a cache hit).
///
/// **Races.** Every change of owner and every local [update] bumps a
/// generation. A response that finishes under an older generation, for a
/// different employee, or after logout is discarded, so an old response can
/// never overwrite a newer value or restore a previous user's count.
///
/// With `ENABLE_IT_HARDWARE_API` off nothing here makes a request or changes
/// any count.
abstract final class ItHardwareCountPart {
  static const Duration freshness = Duration(seconds: 30);

  static int? _count;
  static String? _owner;
  static DateTime? _stampAt;
  static int _generation = 0;
  static Future<void>? _inFlight;

  static bool Function() _enabled = _defaultEnabled;
  static String? Function() _ownerKey = _defaultOwnerKey;
  static Future<int> Function() _fetcher = _defaultFetch;
  static DateTime Function() _now = DateTime.now;

  /// Sentinel for [update]: validate against the current owner.
  static const Object _currentOwner = Object();

  // ── reads ────────────────────────────────────────────────────────────────

  /// Whether a confirmed count exists for the current employee.
  static bool get isKnown {
    if (!_enabled()) return false;
    _syncOwner();
    return _owner != null && _count != null;
  }

  /// The value added to the badge total: the confirmed count for the current
  /// employee, otherwise 0.
  static int get cached {
    if (!_enabled()) return 0;
    _syncOwner();
    return _effective();
  }

  /// Identity of the signed-in employee, or null when nobody is signed in.
  /// Capture it before a long operation and pass it to [update].
  static String? currentOwnerKey() => _ownerKey();

  // ── network (single-flight) ──────────────────────────────────────────────

  /// Starts a refresh when the IT count is unknown or older than [freshness],
  /// without waiting for it. Does nothing when a refresh is already in flight,
  /// the value is fresh, the flag is off, or nobody is signed in. The result
  /// is published through [cached] and a change notification.
  static void refreshIfStale() {
    if (!_enabled()) return;
    _syncOwner();
    final owner = _owner;
    if (owner == null || _isFresh() || _inFlight != null) return;
    unawaited(_startFetch(owner));
  }

  /// Returns the current IT count, refreshing it first when it is unknown or
  /// older than [freshness]. Never throws; a failure keeps the last known
  /// count and is never turned into a confirmed zero.
  static Future<int> ensureFresh() async {
    if (!_enabled()) return 0;
    _syncOwner();
    final owner = _owner;
    if (owner == null) return 0;
    if (_isFresh()) return _effective();

    var inFlight = _inFlight;
    inFlight ??= _startFetch(owner);
    await inFlight;
    return cached;
  }

  static Future<void> _startFetch(String owner) {
    final generation = _generation;
    late final Future<void> future;
    future = _fetch(owner, generation).whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
    _inFlight = future;
    return future;
  }

  static Future<void> _fetch(String owner, int generation) async {
    try {
      final fetched = await _fetcher();
      // Re-check the owner first: a logout / user switch that nobody has read
      // since bumps the generation here, which discards this response.
      _syncOwner();
      if (generation != _generation || owner != _owner) return;
      _confirm(fetched);
    } catch (error) {
      _syncOwner();
      if (generation != _generation || owner != _owner) return;
      // Keep the last known value; remember the attempt so a failing server
      // is not asked again by every reader.
      _stampAt = _now();
      debugPrint('ItHardwareCountPart: refresh failed (${error.runtimeType})');
    }
  }

  // ── writes from the Waiting list ─────────────────────────────────────────

  /// Publishes a count taken from the Waiting list (after a successful load,
  /// or after an approve / reject removed a record).
  ///
  /// It takes precedence over any in-flight refresh started earlier. Pass
  /// [ownerAtStart] (from [currentOwnerKey], captured before the list request
  /// began) to drop a list result that arrives for a different employee.
  /// Negative values are clamped to 0.
  static void update(int count, {Object? ownerAtStart = _currentOwner}) {
    if (!_enabled()) return;
    _syncOwner();
    final owner = _owner;
    if (owner == null) return;
    if (!identical(ownerAtStart, _currentOwner) && ownerAtStart != owner) {
      return;
    }
    // A newer value invalidates every older in-flight refresh; detaching it
    // lets the next stale read start a fresh request for the new generation.
    _generation++;
    _inFlight = null;
    _confirm(count);
  }

  // ── internals ────────────────────────────────────────────────────────────

  static int _effective() => (_owner != null ? (_count ?? 0) : 0);

  static bool _isFresh() {
    final stamp = _stampAt;
    return stamp != null && _now().difference(stamp) < freshness;
  }

  static void _confirm(int count) {
    final before = _effective();
    _count = math.max(0, count);
    _stampAt = _now();
    _notifyIfChanged(before);
  }

  /// Resets everything when the signed-in employee changed (including logout).
  static void _syncOwner() {
    final current = _ownerKey();
    if (current == _owner) return;
    _generation++;
    _owner = current;
    _count = null;
    _stampAt = null;
    _inFlight = null;
  }

  /// Notifies only when the effective count changed, and not while the Odoo
  /// part is invalidated: its pending refresh delivers the total to every
  /// reader, and notifying then would make a mounted Waiting screen reload.
  static void _notifyIfChanged(int before) {
    if (before == _effective()) return;
    if (ApprovalCountService.cachedCount == null) return;
    ApprovalCountService.notifyListeners();
  }

  static bool _defaultEnabled() => FeatureFlags.enableItHardwareApi;

  // Memo for [_defaultOwnerKey]: only the hash and length of the stored login
  // payload are kept (never the payload or token), so the full JSON is decoded
  // only when the stored login actually changes.
  static int? _loginMemoHash;
  static int? _loginMemoLength;
  static String? _loginMemoKey;

  static String? _defaultOwnerKey() {
    try {
      final prefs = SharedPref.sharedPreferences;
      final raw =
          prefs.getString('loginResponse') ?? prefs.getString('LOGIN_RESPONSE');
      if (raw == null || raw.isEmpty) {
        _clearLoginMemo();
        return null;
      }
      // The VM caches a string's hash, and SharedPreferences returns the same
      // instance until the value changes, so this is cheap for repeat reads.
      if (raw.hashCode == _loginMemoHash && raw.length == _loginMemoLength) {
        return _loginMemoKey;
      }
      final key = _ownerKeyFromLogin();
      _loginMemoHash = raw.hashCode;
      _loginMemoLength = raw.length;
      _loginMemoKey = key;
      return key;
    } catch (_) {
      _clearLoginMemo();
      return null;
    }
  }

  static void _clearLoginMemo() {
    _loginMemoHash = null;
    _loginMemoLength = null;
    _loginMemoKey = null;
  }

  static String? _ownerKeyFromLogin() {
    try {
      final result = SharedPref.getLoginDataOrNull()?.result;
      final token = result?.token;
      final employeeId = result?.data?.employee_id;
      if (token == null || token.trim().isEmpty || employeeId == null) {
        return null;
      }
      return 'employee:$employeeId';
    } catch (_) {
      return null;
    }
  }

  /// One request through the existing API client, using the app's configured
  /// host and the signed-in user's token. The client is created for this call
  /// and closed right after; nothing is retried.
  static Future<int> _defaultFetch() async {
    final api = ItHardwareApprovalApi(
      baseUri: Uri.parse(UrlUtil.baseUrl),
      client: http.Client(),
      ownsClient: true,
      tokenProvider: () => SharedPref.getLoginDataOrNull()?.result?.token,
    );
    try {
      return (await api.fetchWaiting()).length;
    } finally {
      api.close();
    }
  }

  // ── tests ────────────────────────────────────────────────────────────────

  /// Replaces the collaborators. Tests only.
  @visibleForTesting
  static void debugConfigure({
    bool Function()? enabled,
    String? Function()? ownerKey,
    Future<int> Function()? fetcher,
    DateTime Function()? now,
  }) {
    if (enabled != null) _enabled = enabled;
    if (ownerKey != null) _ownerKey = ownerKey;
    if (fetcher != null) _fetcher = fetcher;
    if (now != null) _now = now;
  }

  /// Restores the real collaborators and clears all state. Tests only.
  @visibleForTesting
  static void debugReset() {
    _enabled = _defaultEnabled;
    _ownerKey = _defaultOwnerKey;
    _fetcher = _defaultFetch;
    _now = DateTime.now;
    _count = null;
    _owner = null;
    _stampAt = null;
    _generation = 0;
    _inFlight = null;
    _clearLoginMemo();
  }

  /// Current generation. Tests only.
  @visibleForTesting
  static int get debugGeneration => _generation;
}
