import 'dart:async';

import 'package:el_race/core/clients_vendors/clients_vendors_route_names.dart';
import 'package:el_race/ui/presentation/clients_vendors/data/clients_dashboard_repository.dart';
import 'package:el_race/ui/presentation/clients_vendors/theme/clients_vendors_theme.dart';
import 'package:el_race/ui/presentation/clients_vendors/widgets/clients_list_chrome.dart';
import 'package:el_race/ui/presentation/clients_vendors/widgets/clients_overdue_by_client_card.dart';
import 'package:el_race/ui/presentation/clients_vendors/widgets/clients_overdue_summary_section.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Filters + overdue tiles, the Overdue by Client chart and the Amount Due /
/// Amount Paid pill.
class ClientsInvoicingSection extends StatefulWidget {
  const ClientsInvoicingSection({super.key});

  @override
  State<ClientsInvoicingSection> createState() =>
      _ClientsInvoicingSectionState();
}

class _ClientsInvoicingSectionState extends State<ClientsInvoicingSection> {
  final _repo = ClientsDashboardRepository();

  late int _year;

  /// `all` (company-wide, default) | `top3` | `client`. The summary tiles
  /// follow it directly; the chart below only has top3 / client (see [_load]).
  String _scope = 'all';
  int? _partnerId;
  String _clientLabel = 'All Clients';
  ClientsDashboardData? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _year = DateTime.now().year;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _repo.fetchDashboard(
        year: _year,
        // /clients/dashboard has no "all" scope; unchanged chart keeps Top 3.
        scope: _scope == 'all' ? 'top3' : _scope,
        partnerId: _partnerId,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
        if (data.years.isNotEmpty && !data.years.contains(_year)) {
          _year = data.year;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load invoicing data.';
        _data ??= ClientsDashboardData.empty(year: _year);
      });
    }
  }

  void _onYearChanged(int? year) {
    if (year == null || year == _year) return;
    setState(() => _year = year);
    _load();
  }

  Future<void> _openClientPicker() async {
    final data = _data ?? ClientsDashboardData.empty(year: _year);
    final result = await showModalBottomSheet<_ClientPickResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _ClientPickerSheet(
        topClients: data.topClients,
        selectedScope: _scope,
        selectedPartnerId: _partnerId,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _scope = result.scope;
      _partnerId = result.partnerId;
      _clientLabel = result.label;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data ?? ClientsDashboardData.empty(year: _year);
    final years = data.years.isNotEmpty
        ? data.years
        : <int>[_year - 2, _year - 1, _year];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClientsOverdueSummarySection(
          year: _year,
          years: years,
          scope: _scope,
          partnerId: _partnerId,
          clientLabel: _clientLabel,
          onYearChanged: _onYearChanged,
          onClientTap: _openClientPicker,
        ),
        const SizedBox(height: 14),
        // The chart owns its fetch; only the pill below waits on the dashboard.
        ClientsOverdueByClientCard(year: _year),
        const SizedBox(height: 14),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              _error!,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: ClientsVendorsTheme.labelText,
              ),
            ),
          ),
        if (_loading && _data == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(
              child: CircularProgressIndicator(
                color: Colors.white70,
                strokeWidth: 2.5,
              ),
            ),
          )
        else
          _MetricsPill(
            amountDueFormatted: data.amountDueFormatted,
            amountDueIsOverdue: data.amountDueIsOverdue,
            amountPaidFormatted: data.amountPaidFormatted,
            onAmountDueTap: () {
              Navigator.of(context).pushNamed(
                ClientsVendorsRouteNames.accountsReceivable,
              );
            },
            onAmountPaidTap: () {
              Navigator.of(context).pushNamed(
                ClientsVendorsRouteNames.outstandingInvoices,
                arguments: OutstandingInvoicesArgs(year: _year),
              );
            },
          ),
      ],
    );
  }
}

class _ClientPickResult {
  const _ClientPickResult({
    required this.scope,
    required this.label,
    this.partnerId,
  });

  final String scope;
  final int? partnerId;
  final String label;
}

/// Draggable bottom sheet: Top 3 + paginated searchable client list.
class _ClientPickerSheet extends StatefulWidget {
  const _ClientPickerSheet({
    required this.topClients,
    required this.selectedScope,
    required this.selectedPartnerId,
  });

  final List<ClientsDashboardClientOption> topClients;
  final String selectedScope;
  final int? selectedPartnerId;

  @override
  State<_ClientPickerSheet> createState() => _ClientPickerSheetState();
}

class _ClientPickerSheetState extends State<_ClientPickerSheet> {
  static const _pageSize = 40;

  final _repo = ClientsDashboardRepository();
  final _search = TextEditingController();
  Timer? _debounce;

  List<ClientsDashboardClientOption> _items = const [];
  String _query = '';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      _query = value;
      _load(reset: true);
    });
  }

  bool _onScrollNotification(ScrollNotification n) {
    if (n.metrics.pixels < n.metrics.maxScrollExtent - 120) return false;
    if (_loading || _loadingMore || !_hasMore) return false;
    _load(reset: false);
    return false;
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _hasMore = true;
      });
    } else {
      if (!_hasMore || _loadingMore) return;
      setState(() => _loadingMore = true);
    }

    final offset = reset ? 0 : _items.length;
    try {
      final page = await _repo.fetchPartners(
        keyword: _query,
        offset: offset,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _items = reset ? page.items : [..._items, ...page.items];
        _hasMore = page.hasMore;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (reset) {
          _items = const [];
          _error = 'Could not load clients.';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim();
    final showShortcuts = q.isEmpty;
    final showEmpty = !_loading && _items.isEmpty;
    final showFooter = _loadingMore || (_hasMore && _items.isNotEmpty);

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                ClientsVendorsTheme.deepLight,
                ClientsVendorsTheme.deepDark,
              ],
            ),
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Select Client',
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _search,
                      onChanged: _onSearchChanged,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: Colors.white,
                      ),
                      cursorColor: ClientsVendorsTheme.iconAccent,
                      decoration: InputDecoration(
                        hintText: 'Search clients…',
                        hintStyle: GoogleFonts.poppins(
                          fontSize: 13,
                          color: ClientsVendorsTheme.labelTextSoft,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.10),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: ClientsVendorsTheme.iconAccent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading && _items.isEmpty
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: Colors.white70,
                          strokeWidth: 2.5,
                        ),
                      )
                    : NotificationListener<ScrollNotification>(
                        onNotification: _onScrollNotification,
                        child: ListView.builder(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                          itemCount: (showShortcuts ? 3 : 0) +
                              _items.length +
                              (showEmpty ? 1 : 0) +
                              (showFooter ? 1 : 0),
                          itemBuilder: (context, index) {
                            var i = index;
                            if (showShortcuts) {
                              if (i == 0) {
                                return _ClientPickTile(
                                  title: 'All Clients',
                                  subtitle: 'Company-wide, every client',
                                  selected: widget.selectedScope == 'all',
                                  leading: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color:
                                          Colors.white.withValues(alpha: 0.12),
                                      border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.22),
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.groups_rounded,
                                      color: ClientsVendorsTheme.iconAccent,
                                      size: 20,
                                    ),
                                  ),
                                  onTap: () => Navigator.pop(
                                    context,
                                    const _ClientPickResult(
                                      scope: 'all',
                                      label: 'All Clients',
                                    ),
                                  ),
                                );
                              }
                              if (i == 1) {
                                return _ClientPickTile(
                                  title: 'Top 3',
                                  subtitle: widget.topClients.isEmpty
                                      ? 'Highest outstanding receivables'
                                      : widget.topClients
                                          .map((c) => c.name)
                                          .join(' · '),
                                  selected: widget.selectedScope == 'top3',
                                  leading: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color:
                                          Colors.white.withValues(alpha: 0.12),
                                      border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.22),
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.emoji_events_rounded,
                                      color: ClientsVendorsTheme.iconAccent,
                                      size: 20,
                                    ),
                                  ),
                                  onTap: () => Navigator.pop(
                                    context,
                                    const _ClientPickResult(
                                      scope: 'top3',
                                      label: 'Top 3',
                                    ),
                                  ),
                                );
                              }
                              if (i == 2) {
                                return Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(8, 14, 8, 8),
                                  child: Text(
                                    'All clients',
                                    style: GoogleFonts.poppins(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: ClientsVendorsTheme.labelTextSoft,
                                    ),
                                  ),
                                );
                              }
                              i -= 3;
                            }

                            if (i < _items.length) {
                              final c = _items[i];
                              return _ClientPickTile(
                                title: c.name,
                                selected: widget.selectedScope == 'client' &&
                                    widget.selectedPartnerId == c.id,
                                leading: ClientsPartnerAvatar(
                                  imageUrl: c.imageUrl,
                                  name: c.name,
                                  size: 40,
                                ),
                                onTap: () => Navigator.pop(
                                  context,
                                  _ClientPickResult(
                                    scope: 'client',
                                    partnerId: c.id,
                                    label: c.name,
                                  ),
                                ),
                              );
                            }
                            i -= _items.length;

                            if (showEmpty && i == 0) {
                              return Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  _error ??
                                      (q.isEmpty
                                          ? 'No clients found.'
                                          : 'No clients match your search.'),
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    color: ClientsVendorsTheme.labelText,
                                  ),
                                ),
                              );
                            }

                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Center(
                                child: _loadingMore
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white70,
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ClientPickTile extends StatelessWidget {
  const _ClientPickTile({
    required this.title,
    required this.leading,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final Widget leading;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: selected
                  ? Colors.white.withValues(alpha: 0.14)
                  : Colors.white.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected
                    ? ClientsVendorsTheme.iconAccent.withValues(alpha: 0.7)
                    : Colors.white.withValues(alpha: 0.14),
              ),
            ),
            child: Row(
              children: [
                leading,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 10.5,
                            color: ClientsVendorsTheme.labelTextSoft,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (selected)
                  const Icon(
                    Icons.check_circle_rounded,
                    color: ClientsVendorsTheme.iconAccent,
                    size: 20,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricsPill extends StatelessWidget {
  const _MetricsPill({
    required this.amountDueFormatted,
    required this.amountDueIsOverdue,
    required this.amountPaidFormatted,
    required this.onAmountDueTap,
    required this.onAmountPaidTap,
  });

  final String amountDueFormatted;
  final bool amountDueIsOverdue;
  final String amountPaidFormatted;
  final VoidCallback onAmountDueTap;
  final VoidCallback onAmountPaidTap;

  @override
  Widget build(BuildContext context) {
    final dueColor = amountDueIsOverdue
        ? ClientsVendorsTheme.amountDueOverdue
        : ClientsVendorsTheme.amountDueOpen;

    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0014)
        ..rotateX(0.03)
        ..rotateY(0.02),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: ClientsVendorsTheme.metricPill.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          boxShadow: [
            BoxShadow(
              color:
                  ClientsVendorsTheme.cardGradientBottom.withValues(alpha: 0.45),
              blurRadius: 20,
              offset: const Offset(0, 12),
              spreadRadius: -6,
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 10,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onAmountDueTap,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: _MetricHalf(
                      label: 'Amount Due',
                      value: amountDueFormatted,
                      valueColor: dueColor,
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: 1,
              height: 36,
              color: Colors.white.withValues(alpha: 0.22),
            ),
            Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onAmountPaidTap,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: _MetricHalf(
                      label: 'Amount Paid',
                      value: amountPaidFormatted,
                      valueColor: ClientsVendorsTheme.amountPaid,
                      alignEnd: true,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricHalf extends StatelessWidget {
  const _MetricHalf({
    required this.label,
    required this.value,
    required this.valueColor,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final Color valueColor;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final align = alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final textAlign = alignEnd ? TextAlign.right : TextAlign.left;
    return Padding(
      padding: EdgeInsets.only(
        left: alignEnd ? 12 : 0,
        right: alignEnd ? 0 : 12,
      ),
      child: Column(
        crossAxisAlignment: align,
        children: [
          Text(
            label,
            textAlign: textAlign,
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w400,
              color: ClientsVendorsTheme.labelText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            textAlign: textAlign,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}
