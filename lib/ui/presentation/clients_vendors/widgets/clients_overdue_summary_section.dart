import 'package:el_race/core/clients_vendors/clients_vendors_route_names.dart';
import 'package:el_race/ui/presentation/clients_vendors/data/clients_dashboard_repository.dart';
import 'package:el_race/ui/presentation/clients_vendors/theme/clients_vendors_theme.dart';
import 'package:el_race/ui/presentation/clients_vendors/widgets/clients_kpi_tile.dart';
import 'package:el_race/ui/presentation/clients_vendors/widgets/clients_list_chrome.dart';
import 'package:el_race/ui/presentation/clients_vendors/widgets/clients_state_message.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Top of the Clients screen: title, year + client filters and the four
/// overdue-invoice tiles. Year / client live in the parent (the chart below
/// shares them); this widget fetches `/api/clients/overdue_summary` itself, so
/// a filter change only rebuilds this section.
class ClientsOverdueSummarySection extends StatefulWidget {
  const ClientsOverdueSummarySection({
    super.key,
    required this.year,
    required this.years,
    required this.scope,
    required this.partnerId,
    required this.clientLabel,
    required this.onYearChanged,
    required this.onClientTap,
    @visibleForTesting this.repository,
  });

  /// Injected only by tests; production uses [ClientsDashboardRepository].
  final ClientsDashboardRepository? repository;

  final int year;
  final List<int> years;

  /// `all` | `top3` | `client`
  final String scope;
  final int? partnerId;
  final String clientLabel;
  final ValueChanged<int?> onYearChanged;
  final VoidCallback onClientTap;

  @override
  State<ClientsOverdueSummarySection> createState() =>
      _ClientsOverdueSummarySectionState();
}

class _ClientsOverdueSummarySectionState
    extends State<ClientsOverdueSummarySection> {
  late final ClientsDashboardRepository _repo =
      widget.repository ?? ClientsDashboardRepository();

  ClientsOverdueSummary? _summary;
  bool _loading = true;
  bool _failed = false;
  int _requestGen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ClientsOverdueSummarySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.year != widget.year ||
        oldWidget.scope != widget.scope ||
        oldWidget.partnerId != widget.partnerId) {
      _load();
    }
  }

  Future<void> _load() async {
    // Only the latest request may update the tiles (fast year switching).
    final gen = ++_requestGen;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final summary = await _repo.fetchOverdueSummary(
        year: widget.year,
        scope: widget.scope,
        partnerId: widget.partnerId,
      );
      if (!mounted || gen != _requestGen) return;
      setState(() {
        _summary = summary;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || gen != _requestGen) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _openInvoices(String status) {
    Navigator.of(context).pushNamed(
      ClientsVendorsRouteNames.outstandingInvoices,
      arguments: OutstandingInvoicesArgs(
        year: widget.year,
        status: status,
        scope: widget.scope,
        partnerId: widget.partnerId,
        partnerName: widget.scope == 'client' ? widget.clientLabel : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Clients Overdue Invoices',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Total overdue amount by client',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        color: ClientsVendorsTheme.labelText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 104,
                child: ClientsGlassDropdown<int>(
                  value: widget.year,
                  hint: 'Year',
                  items: [
                    for (final y in widget.years)
                      DropdownMenuItem(value: y, child: Text('$y')),
                  ],
                  onChanged: widget.onYearChanged,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _ClientFilterButton(
            label: widget.clientLabel,
            onTap: widget.onClientTap,
          ),
          const SizedBox(height: 14),
          _buildBody(),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_failed) {
      return ClientsStateMessage(
        icon: Icons.cloud_off_rounded,
        message: 'Could not load the overdue summary.',
        onRetry: _load,
        padding: const EdgeInsets.symmetric(vertical: 18),
      );
    }
    final summary = _summary;
    if (summary != null && !summary.isAuthorized) {
      return const ClientsStateMessage(
        icon: Icons.lock_outline_rounded,
        message: 'You do not have access to client invoicing figures.',
        padding: EdgeInsets.symmetric(vertical: 18),
      );
    }

    final first = summary == null;
    final ready = !first;
    return AnimatedOpacity(
      opacity: _loading && ready ? 0.55 : 1,
      duration: const Duration(milliseconds: 150),
      child: Column(
        children: [
          // Overdue amount and overdue invoice count share one tile; the count
          // sits at the right edge and is not tappable on its own.
          ClientsKpiTile(
            icon: Icons.bar_chart_rounded,
            iconColor: ClientsVendorsTheme.amountDueOverdue,
            iconBgAlpha: 0.34,
            label: 'Total Overdue',
            value: summary?.totalOverdueFormatted ?? '',
            valueColor: ClientsVendorsTheme.amountDueOverdue,
            valueSize: 24,
            caption: summary?.overduePercentLabel ?? '',
            placeholder: first,
            trailing: summary == null
                ? null
                : _OverdueCountBadge(count: summary.overdueInvoiceCount),
            onTap: ready ? () => _openInvoices('overdue') : null,
          ),
          const SizedBox(height: 10),
          ClientsKpiTile(
            icon: Icons.trending_up_rounded,
            iconColor: ClientsVendorsTheme.kpiGreen,
            iconBgAlpha: 0.30,
            label: 'Total Invoiced',
            value: summary?.totalInvoicedFormatted ?? '',
            valueSize: 22,
            placeholder: first,
            onTap: ready ? () => _openInvoices('invoiced') : null,
          ),
          const SizedBox(height: 10),
          ClientsKpiTile(
            icon: Icons.task_alt_rounded,
            iconColor: ClientsVendorsTheme.kpiGreen,
            iconBgAlpha: 0.30,
            label: 'Total Paid',
            value: summary?.totalPaidFormatted ?? '',
            valueColor: ClientsVendorsTheme.kpiGreen,
            valueSize: 22,
            placeholder: first,
            onTap: ready ? () => _openInvoices('paid') : null,
          ),
        ],
      ),
    );
  }
}

/// Overdue invoice count: just the number, no label.
class _OverdueCountBadge extends StatelessWidget {
  const _OverdueCountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    const red = ClientsVendorsTheme.amountDueOverdue;
    return Container(
      constraints: const BoxConstraints(minWidth: 44),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: red.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: red.withValues(alpha: 0.45)),
      ),
      child: Text(
        '$count',
        textAlign: TextAlign.center,
        style: GoogleFonts.poppins(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: red,
          height: 1.1,
        ),
      ),
    );
  }
}

class _ClientFilterButton extends StatelessWidget {
  const _ClientFilterButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.groups_rounded,
                size: 18,
                color: Colors.white.withValues(alpha: 0.75),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
