import 'package:el_race/core/theme/hr_module_colors.dart';
import 'package:el_race/core/utils/responsive_breakpoints.dart';
import 'package:el_race/ui/chat/widgets/chat_sub_app_glass_bar.dart';
import 'package:el_race/ui/navigation/home_navigation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Accent tags kept for call-site compatibility (header is now light frosted;
/// these no longer drive a dark wash).
abstract final class HrModuleHeaderTints {
  static const Color hub = Color(0xFF3F5680);
  static const Color requests = Color(0xFF3F5680);
  static const Color recruitment = Color(0xFF7D5865);
  static const Color performance = Color(0xFF6A707A);
  static const Color payslip = Color(0xFF5B5680);
  static const Color circulars = Color(0xFF457C62);
  static const Color employeesProfile = Color(0xFF1F4E8C);
  static const Color companyDocuments = Color(0xFF3D5A80);
}

/// Glass logo bar + title row for HR Management hub and service screens.
///
/// Light frosted chrome on the shared page gradient:
/// - heading → bottle green ([HrModuleColors.heading])
/// - back → maroon ([HrModuleColors.backButton])
class HrModuleGlassHeader extends StatelessWidget {
  const HrModuleGlassHeader({
    super.key,
    this.title,
    this.showBack = true,
    this.onBack,
    this.trailing = const [],
    this.bottom,
    this.tabsHeight,
    this.includeBackdrop = true,
    this.accentTint,
    this.titleTrailing,
  });

  final String? title;
  final bool showBack;
  final VoidCallback? onBack;
  final List<Widget> trailing;
  final Widget? bottom;
  final double? tabsHeight;
  final bool includeBackdrop;

  /// Retained for API compatibility; ignored (no dark tint wash).
  final Color? accentTint;
  final Widget? titleTrailing;

  /// Compact title row — keeps header→content gap tight.
  static double titleRowHeight = 40;

  static double extent(
    BuildContext context, {
    String? title,
    double bottomHeight = 0,
  }) {
    final titleH = (title != null && title.trim().isNotEmpty)
        ? titleRowHeight.th
        : 0.0;
    return SubAppGlassAppBar.extent(context) + titleH + bottomHeight;
  }

  @override
  Widget build(BuildContext context) {
    final tabStripH = tabsHeight ?? (bottom != null ? 44.0 : 0.0);
    final bottomHeight = bottom != null ? tabStripH : 0.0;
    final hasTitle = title != null && title!.trim().isNotEmpty;

    final chrome = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: SubAppGlassAppBar.extent(context),
          child: const SubAppGlassAppBar(
            lightSurfaceTransparentPill: true,
            logoOpacity: 1,
          ),
        ),
        if (hasTitle)
          SizedBox(
            height: titleRowHeight.th,
            child: Padding(
              padding: EdgeInsets.fromLTRB(8.tw, 0, 8.tw, 0),
              child: Row(
                children: [
                  if (showBack)
                    IconButton(
                      onPressed: onBack ??
                          () => Navigator.of(context).maybePop(),
                      icon: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: HrModuleColors.backButton,
                        size: 18.tsp,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: BoxConstraints(
                        minWidth: 32.tw,
                        minHeight: 32.tw,
                      ),
                    ),
                  Expanded(
                    child: Text(
                      title!,
                      style: GoogleFonts.poppins(
                        fontSize: 16.tsp,
                        fontWeight: FontWeight.w700,
                        color: HrModuleColors.heading,
                        height: 1.1,
                        decoration: TextDecoration.none,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (titleTrailing != null) titleTrailing!,
                  if (trailing.isNotEmpty)
                    Row(mainAxisSize: MainAxisSize.min, children: trailing),
                ],
              ),
            ),
          ),
        if (bottom != null)
          SizedBox(
            height: bottomHeight,
            child: Padding(
              padding: EdgeInsets.fromLTRB(8.tw, 0, 8.tw, 2.th),
              child: bottom!,
            ),
          ),
      ],
    );

    if (!includeBackdrop) return chrome;

    return SizedBox(
      height: extent(
        context,
        title: title,
        bottomHeight: bottomHeight,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              HrModuleColors.pageGradientTop.withValues(alpha: 0.55),
              HrModuleColors.pageGradientMid.withValues(alpha: 0.28),
              Colors.white.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.55, 1.0],
          ),
        ),
        child: chrome,
      ),
    );
  }
}

/// Material [AppBar] themed for HR screens that have not yet migrated to
/// [HrModuleGlassHeader] (heading = bottle green, back = maroon).
abstract final class HrModuleChrome {
  static AppBar appBar({
    required String title,
    List<Widget>? actions,
    PreferredSizeWidget? bottom,
    VoidCallback? onBack,
  }) {
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: onBack == null
          ? null
          : IconButton(
              onPressed: onBack,
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: HrModuleColors.backButton,
                size: 18,
              ),
            ),
      iconTheme: const IconThemeData(color: HrModuleColors.backButton),
      actionsIconTheme: const IconThemeData(color: HrModuleColors.heading),
      title: Text(
        title,
        style: GoogleFonts.poppins(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: HrModuleColors.heading,
        ),
      ),
      actions: actions,
      bottom: bottom,
    );
  }
}

/// Full-screen HR shell: frosted page wash + glass header + body.
class HrModuleGlassShell extends StatelessWidget {
  const HrModuleGlassShell({
    super.key,
    required this.title,
    required this.body,
    this.showBack = true,
    this.onBack,
    this.trailing = const [],
    this.headerBottom,
    this.background,
    this.accentTint,
  });

  final String title;
  final Widget body;
  final bool showBack;
  final VoidCallback? onBack;
  final List<Widget> trailing;
  final Widget? headerBottom;
  final Decoration? background;
  final Color? accentTint;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: background ??
          const BoxDecoration(gradient: HrModuleColors.pageGradient),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HrModuleGlassHeader(
            title: title,
            showBack: showBack,
            onBack: onBack ?? () => HomeNavigation.handleSystemBack(context),
            trailing: trailing,
            bottom: headerBottom,
            accentTint: accentTint ?? HrModuleHeaderTints.hub,
          ),
          Expanded(child: TabletContentFrame(child: body)),
        ],
      ),
    );
  }
}
