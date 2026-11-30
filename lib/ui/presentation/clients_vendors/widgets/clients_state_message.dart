import 'package:el_race/ui/presentation/clients_vendors/theme/clients_vendors_theme.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Centered empty / error message with an optional Retry button — one look for
/// the Clients summary tiles and invoice lists.
class ClientsStateMessage extends StatelessWidget {
  const ClientsStateMessage({
    super.key,
    required this.message,
    this.icon = Icons.inbox_rounded,
    this.onRetry,
    this.padding = const EdgeInsets.fromLTRB(24, 48, 24, 24),
  });

  final String message;
  final IconData icon;

  /// Shows a Retry button when set (use for errors, not for empty results).
  final VoidCallback? onRetry;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 34, color: Colors.white.withValues(alpha: 0.55)),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(fontSize: 13, color: ClientsVendorsTheme.labelText),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                'Retry',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: TextButton.styleFrom(
                foregroundColor: ClientsVendorsTheme.iconAccent,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
