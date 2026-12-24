import 'package:el_race/ui/presentation/productivity/widgets/productivity_coming_soon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

void showElraceAiComingSoonNotice(BuildContext context) {
  showHomeBottomNoticeSnackBar(
    context,
    message: 'Elrace Ai features coming soon',
  );
}

/// Home floating Construction AI helmet. No circle plate behind the mark.
class HomeElraceAiFab extends StatelessWidget {
  const HomeElraceAiFab({super.key});

  static const assetPath = 'assets/png/construction_ai.png';

  @override
  Widget build(BuildContext context) {
    final size = 58.w;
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
