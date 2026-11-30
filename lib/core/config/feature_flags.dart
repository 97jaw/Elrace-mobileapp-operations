import 'package:flutter/foundation.dart';

/// Build-time feature flags (pass via `--dart-define=NAME=value`).
///
/// Local attendance biometrics are allowed in production with known
/// limitations; remote/centralized options remain optional.
class FeatureFlags {
  /// Show "Sign in with UAE PASS" on the login screen.
  ///
  /// Default `true` so production / TestFlight builds show the button.
  /// Hide if needed: `--dart-define=SHOW_UAEPASS_BUTTON=false`
  static const bool showUaepassButton = bool.fromEnvironment(
    'SHOW_UAEPASS_BUTTON',
    defaultValue: true,
  );

  /// "Sign in with biometric" gate over Home after login / long idle.
  /// Disabled for now; enable with `--dart-define=ENABLE_BIOMETRIC_SIGN_IN_GATE=true`.
  static const bool enableBiometricSignInGate = bool.fromEnvironment(
    'ENABLE_BIOMETRIC_SIGN_IN_GATE',
    defaultValue: false,
  );

  /// Load IT Hardware approvals from the real API (default false).
  ///
  /// Off: the IT category stays empty and makes no requests. Do not enable in
  /// production builds until the endpoints are confirmed there:
  /// `--dart-define=ENABLE_IT_HARDWARE_API=true`
  static const bool enableItHardwareApi = bool.fromEnvironment(
    'ENABLE_IT_HARDWARE_API',
    defaultValue: false,
  );

  /// Enable the on-device attendance biometric flow (default false).
  static const bool enableLocalBiometrics = bool.fromEnvironment(
    'ENABLE_LOCAL_BIOMETRICS',
    defaultValue: false,
  );

  /// Optional remote / centralized attendance biometrics.
  static const bool useRemoteAttendanceBiometrics = bool.fromEnvironment(
    'ENABLE_REMOTE_ATTENDANCE_BIOMETRICS',
    defaultValue: bool.fromEnvironment(
      // Backwards-compatibility with earlier flag name
      'ENABLE_BANK_GRADE_BIOMETRICS',
      defaultValue: false,
    ),
  );

  /// Send `X-Elrace-Ts-Mode: shadow` on timesheet API calls (pilot build).
  /// Server ignores the header when `elrace.timesheet_shadow_enabled` is off.
  /// Disable with `--dart-define=TS_SHADOW=false`.
  static const bool tsShadow = bool.fromEnvironment(
    'TS_SHADOW',
    defaultValue: true,
  );

  /// Backwards-compatibility getter.
  static bool get useBankGradeBiometrics => useRemoteAttendanceBiometrics;

  /// Validate build-time flags; warn instead of throwing to allow
  /// on-device attendance in production.
  static void validateProductionConfig() {
    if (kReleaseMode &&
        enableLocalBiometrics &&
        !useRemoteAttendanceBiometrics) {
      debugPrint(
        'ℹ️ Local attendance biometrics enabled in release. Ensure stakeholders '
        'accept the casual-misuse limitations.',
      );
    }
  }
}
