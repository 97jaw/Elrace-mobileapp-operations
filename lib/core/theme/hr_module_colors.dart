import 'package:flutter/material.dart';

/// HR Management module palette.
/// Use for Module 1 screens only unless design approves reuse elsewhere.
abstract final class HrModuleColors {
  /// Bottle green — screen headings / titles.
  static const Color heading = Color(0xFF006A4E);

  /// Maroon — back chevron on HRMS chrome.
  static const Color backButton = Color(0xFF800000);

  /// Kept for buttons / chips that still need a navy accent.
  static const Color primary = Color(0xFF1F3A5F);
  static const Color secondary = Color(0xFF4A6B8A);
  static const Color accent = Color(0xFF8B2635);

  /// Almost-white page wash; grey softens in from the top (frosted look).
  static const Color lightBg = Color(0xFFF7F7F8);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color pageGradientTop = Color(0xFFE8E8EA);
  static const Color pageGradientMid = Color(0xFFF4F4F5);
  static const Color pageGradientBottom = Color(0xFFFAFAFA);

  /// Shared frosted body gradient (hub + every HR submodule).
  static const LinearGradient pageGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      pageGradientTop,
      pageGradientMid,
      pageGradientBottom,
      surface,
    ],
    stops: [0.0, 0.28, 0.62, 1.0],
  );

  /// Legacy aliases — all resolve to the same frosted page wash.
  static const Color requestsGradientTop = pageGradientTop;
  static const Color requestsGradientMid = pageGradientMid;
  static const Color requestsGradientBottom = pageGradientBottom;
  static const Color requestsTabTrack = Color(0xFFE2E4E8);

  static const Color recruitmentGradientTop = pageGradientTop;
  static const Color recruitmentGradientMid = pageGradientMid;
  static const Color recruitmentGradientBottom = pageGradientBottom;
  static const Color recruitmentTabTrack = Color(0xFFE2E4E8);

  static const Color performanceGradientTop = pageGradientTop;
  static const Color performanceGradientMid = pageGradientMid;
  static const Color performanceGradientBottom = pageGradientBottom;
  static const Color performanceTabTrack = Color(0xFFE2E4E8);

  static const Color payslipGradientTop = pageGradientTop;
  static const Color payslipGradientMid = pageGradientMid;
  static const Color payslipGradientBottom = pageGradientBottom;
  static const Color payslipTabTrack = Color(0xFFE2E4E8);
  static const Color payslipAccent = Color(0xFF6B4C9A);

  static const Color text = Color(0xFF1A1A1A);
  static const Color mutedText = Color(0xFF6B7280);
  static const Color border = Color(0xFFC5CDD6);
  static const Color success = Color(0xFF2E7D5B);
  static const Color warning = Color(0xFFC77700);
  static const Color danger = Color(0xFF8B2635);

  static List<BoxShadow> get cardShadow => [
        BoxShadow(
          color: primary.withValues(alpha: 0.08),
          offset: const Offset(0, 2),
          blurRadius: 4,
        ),
      ];
}
