import 'package:el_race/ui/presentation/productivity/widgets/productivity_coming_soon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void showElraceAiComingSoonNotice(BuildContext context) {
  showHomeBottomNoticeSnackBar(
    context,
    message: 'Elrace Ai features coming soon',
  );
}

/// Home floating Construction AI helmet. No circle plate behind the mark.
///
/// Size and insets are fixed logical pixels so every screen keeps the same
/// bottom-right placement, just above the home indicator.
class HomeElraceAiFab extends StatelessWidget {
  const HomeElraceAiFab({super.key});

  static const assetPath = 'assets/png/construction_ai.png';

  static const double size = 120;

  static const double edgeInset = 12;

  /// Gap above the home indicator / screen bottom.
  static const double bottomClearance = 12;

  static double rightInset() => edgeInset;

  static double bottomInset(BuildContext context) =>
      MediaQuery.paddingOf(context).bottom + bottomClearance;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          showElraceAiComingSoonNotice(context);
        },
        child: Image.asset(
          assetPath,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}
