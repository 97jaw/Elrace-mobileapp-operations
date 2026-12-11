import 'package:el_race/core/theme/hr_module_colors.dart';
import 'package:flutter/material.dart';

/// Light body gradient per HR submodule (used inside each service, not the hub).
enum HrServiceScreenKind {
  requests,
  recruitment,
  performance,
  payslip,
  attendance,
}

/// Top color should match [scaffoldBackground] for seamless AppBar / status area.
abstract final class HrServiceScreenBackdrop {
  static Color scaffoldBackground(HrServiceScreenKind kind) {
    return HrModuleColors.pageGradientTop;
  }

  /// Shared frosted wash: light grey from the top into almost-white.
  static LinearGradient bodyGradient(HrServiceScreenKind kind) {
    return HrModuleColors.pageGradient;
  }

  static Widget wrap({
    required HrServiceScreenKind kind,
    required Widget child,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(gradient: bodyGradient(kind)),
      child: child,
    );
  }
}
