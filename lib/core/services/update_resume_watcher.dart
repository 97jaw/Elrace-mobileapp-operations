import 'dart:async';

import 'package:el_race/core/app_globals.dart';
import 'package:el_race/core/app_notices/app_notice_gate.dart';
import 'package:el_race/core/services/update_service.dart';
import 'package:el_race/ui/widgets/update_dialog.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Warm-resume app-update check (additive to splash cold-start).
///
/// Reuses [UpdateService] + [UpdateDialog]. Fail-open; never locks the user
/// on network/config errors. Cooldown avoids hammering `/api/app/config`.
class UpdateResumeWatcher {
  UpdateResumeWatcher._();

  static final UpdateResumeWatcher instance = UpdateResumeWatcher._();

  static const Duration cooldown = Duration(minutes: 15);

  DateTime? _lastCheckedAt;
  bool _dialogOpen = false;
  bool _inFlight = false;
  String? _cachedVersion;

  /// Call after splash finishes its own update gate so an immediate OS
  /// "resumed" flap does not open a second dialog.
  void noteCheckedNow() {
    _lastCheckedAt = DateTime.now();
  }

  /// Entry from [WidgetsBindingObserver] when the app returns to foreground.
  void onResumed() {
    unawaited(_checkOnResume());
  }

  Future<void> _checkOnResume() async {
    if (_inFlight || _dialogOpen) return;
    if (isRestartingFromSplashTimeout.value) return;
    if (!AppNoticeGate.isAppReady) return;

    final last = _lastCheckedAt;
    if (last != null && DateTime.now().difference(last) < cooldown) {
      return;
    }

    final context = navKey.currentContext;
    if (context == null || !context.mounted) return;
    if (_isSplashRoute(context)) return;

    _inFlight = true;
    try {
      final version = await _currentVersion();
      final result = await UpdateService.instance.checkForUpdate(version);
      _lastCheckedAt = DateTime.now();

      if (!result.forceUpdate && !result.optionalUpdate) return;

      final ctx = navKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      if (_isSplashRoute(ctx)) return;
      if (_dialogOpen) return;

      _dialogOpen = true;
      try {
        await UpdateDialog.showIfNeeded(
          ctx,
          result,
          isRtl: Directionality.of(ctx) == TextDirection.rtl,
        );
      } finally {
        _dialogOpen = false;
      }
    } catch (e) {
      debugPrint('UpdateResumeWatcher: ignored error: $e');
    } finally {
      _inFlight = false;
    }
  }

  Future<String> _currentVersion() async {
    final cached = _cachedVersion;
    if (cached != null && cached.isNotEmpty) return cached;
    final info = await PackageInfo.fromPlatform();
    _cachedVersion = info.version;
    return info.version;
  }

  bool _isSplashRoute(BuildContext context) {
    try {
      final name = ModalRoute.of(context)?.settings.name ?? '';
      return name.toLowerCase().contains('splash');
    } catch (_) {
      return false;
    }
  }
}
