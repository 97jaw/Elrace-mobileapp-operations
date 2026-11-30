import 'package:el_race/ui/presentation/clients_vendors/theme/clients_vendors_theme.dart';
import 'package:el_race/ui/presentation/clients_vendors/widgets/clients_list_chrome.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Glass KPI tile for the Clients screen: icon circle + label + value, with an
/// optional caption line. Tappable when [onTap] is set (chevron shown),
/// read-only otherwise. Generalised from the former private `_TopKpiTile`.
class ClientsKpiTile extends StatelessWidget {
  const ClientsKpiTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.iconColor = ClientsVendorsTheme.iconAccent,
    this.valueColor = Colors.white,
    this.caption,
    this.captionColor,
    this.onTap,
    this.placeholder = false,
    this.valueSize = 16,
    this.iconBgAlpha = 0.20,
    this.trailing,
  });

  /// Font size of [value].
  final double valueSize;

  /// Opacity of the tinted circle behind the icon.
  final double iconBgAlpha;

  /// Shown at the right edge instead of the chevron (e.g. a count badge).
  final Widget? trailing;

  final IconData icon;
  final String label;
  final String value;
  final Color iconColor;
  final Color valueColor;
  final String? caption;
  final Color? captionColor;
  final VoidCallback? onTap;

  /// Draws a muted bar instead of [value] / [caption] while the first load runs.
  final bool placeholder;

  @override
  Widget build(BuildContext context) {
    final tile = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            ClientsVendorsTheme.cardGradientTopAlt,
            ClientsVendorsTheme.cardGradientBottomAlt,
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: ClientsVendorsTheme.cardGradientBottomAlt
                .withValues(alpha: 0.50),
            blurRadius: 22,
            offset: const Offset(0, 14),
            spreadRadius: -6,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: iconColor.withValues(alpha: iconBgAlpha),
            ),
            child: Icon(icon, color: iconColor, size: 21),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: ClientsVendorsTheme.labelText,
                  ),
                ),
                const SizedBox(height: 2),
                if (placeholder)
                  _PlaceholderBar(width: 96, height: valueSize)
                else
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: GoogleFonts.poppins(
                        fontSize: valueSize,
                        fontWeight: FontWeight.w700,
                        color: valueColor,
                      ),
                    ),
                  ),
                if (caption != null) ...[
                  const SizedBox(height: 2),
                  if (placeholder)
                    const _PlaceholderBar(width: 72, height: 10)
                  else
                    Text(
                      caption!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: captionColor ?? ClientsVendorsTheme.labelText,
                      ),
                    ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ] else if (onTap != null)
            Icon(
              Icons.chevron_right_rounded,
              color: Colors.white.withValues(alpha: 0.55),
            ),
        ],
      ),
    );

    if (onTap == null) return tile;
    return PressableScale(onTap: onTap!, child: tile);
  }
}

class _PlaceholderBar extends StatelessWidget {
  const _PlaceholderBar({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}
