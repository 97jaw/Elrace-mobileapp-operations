import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

Future<void> showElraceAiComingSoonDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18.r),
        ),
        title: Text(
          'Elrace AI',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w700,
            fontSize: 18.sp,
          ),
        ),
        content: Text(
          'Elrace Ai features coming soon',
          style: GoogleFonts.poppins(
            fontSize: 14.sp,
            height: 1.35,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'OK',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      );
    },
  );
}

/// Home floating Construction AI mark. Shine sweep + light pulse.
class HomeElraceAiFab extends StatefulWidget {
  const HomeElraceAiFab({super.key});

  static const assetPath = 'assets/png/construction_ai.png';

  @override
  State<HomeElraceAiFab> createState() => _HomeElraceAiFabState();
}

class _HomeElraceAiFabState extends State<HomeElraceAiFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onTap() async {
    HapticFeedback.lightImpact();
    if (!mounted) return;
    await showElraceAiComingSoonDialog(context);
  }

  @override
  Widget build(BuildContext context) {
    final size = 58.w;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final pulse = 1 + (0.035 * (0.5 - (t - 0.5).abs()) * 2);
        return Transform.scale(
          scale: pulse,
          child: child,
        );
      },
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF111827),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFF5C518).withValues(alpha: 0.38),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
              border: Border.all(
                color: const Color(0xFFF5C518).withValues(alpha: 0.85),
                width: 1.6,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: EdgeInsets.all(6.w),
                  child: Image.asset(
                    HomeElraceAiFab.assetPath,
                    fit: BoxFit.contain,
                  ),
                ),
                IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) {
                      final slide = (_controller.value * 2) - 0.5;
                      return Transform.translate(
                        offset: Offset(size * slide, 0),
                        child: Transform.rotate(
                          angle: -0.55,
                          child: Container(
                            width: size * 0.28,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.white.withValues(alpha: 0),
                                  Colors.white.withValues(alpha: 0.55),
                                  Colors.white.withValues(alpha: 0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
