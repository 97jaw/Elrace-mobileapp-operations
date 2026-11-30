import 'package:el_race/core/clients_vendors/clients_vendors_route_names.dart';
import 'package:el_race/ui/presentation/clients_vendors/data/clients_dashboard_repository.dart';
import 'package:el_race/ui/presentation/clients_vendors/theme/clients_vendors_theme.dart';
import 'package:el_race/ui/presentation/clients_vendors/widgets/clients_list_chrome.dart';
import 'package:el_race/ui/presentation/clients_vendors/widgets/clients_state_message.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

enum _ChartMode { bar, pie }

final _aedWhole = NumberFormat('#,##0', 'en_US');

String _aed(double amount) => 'AED ${_aedWhole.format(amount.round())}';

/// Rank colour: red, orange, amber, then blues; "Others" is grey.
Color _rankColor(ClientOverdueShare item, int index) {
  if (item.isOthers) return ClientsVendorsTheme.rankOthers;
  switch (index) {
    case 0:
      return ClientsVendorsTheme.rankRed;
    case 1:
      return ClientsVendorsTheme.rankOrange;
    case 2:
      return ClientsVendorsTheme.rankAmber;
    default:
      const blues = ClientsVendorsTheme.rankBlues;
      return blues[(index - 3) % blues.length];
  }
}

/// "Overdue by Client" card: bar / donut of the year's overdue amount per
/// client (top N + Others) with an expand view listing every client. The year
/// comes from the Clients screen filter; this widget fetches
/// `/api/clients/overdue_by_client` itself, so a year change only rebuilds it.
class ClientsOverdueByClientCard extends StatefulWidget {
  const ClientsOverdueByClientCard({
    super.key,
    required this.year,
    @visibleForTesting this.repository,
  });

  final int year;

  /// Injected only by tests; production uses [ClientsDashboardRepository].
  final ClientsDashboardRepository? repository;

  @override
  State<ClientsOverdueByClientCard> createState() =>
      _ClientsOverdueByClientCardState();
}

class _ClientsOverdueByClientCardState
    extends State<ClientsOverdueByClientCard> {
  late final ClientsDashboardRepository _repo =
      widget.repository ?? ClientsDashboardRepository();

  ClientsOverdueByClient? _data;
  _ChartMode _mode = _ChartMode.bar;
  bool _loading = true;
  bool _failed = false;
  int _requestGen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ClientsOverdueByClientCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.year != widget.year) _load();
  }

  Future<void> _load() async {
    // Only the latest request may update the card (fast year switching).
    final gen = ++_requestGen;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final data = await _repo.fetchOverdueByClient(year: widget.year);
      if (!mounted || gen != _requestGen) return;
      setState(() {
        _data = data;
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

  void _openClientInvoices(ClientOverdueShare item) {
    final id = item.clientId;
    if (id == null) return;
    Navigator.of(context).pushNamed(
      ClientsVendorsRouteNames.outstandingInvoices,
      arguments: OutstandingInvoicesArgs(
        year: widget.year,
        status: 'overdue',
        scope: 'client',
        partnerId: id,
        partnerName: item.name,
      ),
    );
  }

  Future<void> _expand() async {
    final data = _data;
    if (data == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _OverdueByClientSheet(
        year: widget.year,
        data: data,
        initialMode: _mode,
        onClientTap: _openClientInvoices,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final ready = data != null && data.isAuthorized && data.items.isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            ClientsVendorsTheme.cardGradientTop,
            ClientsVendorsTheme.cardGradientBottom,
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: ClientsVendorsTheme.cardGradientBottom
                .withValues(alpha: 0.50),
            blurRadius: 24,
            offset: const Offset(0, 16),
            spreadRadius: -6,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.30),
            blurRadius: 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Overdue by Client',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _ViewToggle(
                mode: _mode,
                onMode: (m) => setState(() => _mode = m),
                onExpand: ready ? _expand : null,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildBody(data),
        ],
      ),
    );
  }

  Widget _buildBody(ClientsOverdueByClient? data) {
    if (_failed) {
      return ClientsStateMessage(
        icon: Icons.cloud_off_rounded,
        message: 'Could not load overdue by client.',
        onRetry: _load,
        padding: const EdgeInsets.symmetric(vertical: 28),
      );
    }
    if (data == null) {
      return const SizedBox(
        height: 220,
        child: Center(
          child: CircularProgressIndicator(
            color: Colors.white70,
            strokeWidth: 2.5,
          ),
        ),
      );
    }
    if (!data.isAuthorized) {
      return const ClientsStateMessage(
        icon: Icons.lock_outline_rounded,
        message: 'You do not have access to client invoicing figures.',
        padding: EdgeInsets.symmetric(vertical: 28),
      );
    }
    if (data.items.isEmpty) {
      return ClientsStateMessage(
        icon: Icons.task_alt_rounded,
        message: 'No overdue invoices for ${data.year}.',
        padding: const EdgeInsets.symmetric(vertical: 28),
      );
    }
    return AnimatedOpacity(
      opacity: _loading ? 0.55 : 1,
      duration: const Duration(milliseconds: 150),
      child: _ChartBody(
        mode: _mode,
        items: data.items,
        totalOverdue: data.totalOverdue,
        onClientTap: _openClientInvoices,
      ),
    );
  }
}

/// Bar rows, or a donut with its legend, for [items]. Used by the compact card
/// (top N + Others) and the expanded sheet (every client).
///
/// In pie mode a tapped donut segment highlights its row and scrolls it into
/// view; tapping the same segment again clears it (one at a time).
class _ChartBody extends StatefulWidget {
  const _ChartBody({
    required this.mode,
    required this.items,
    required this.totalOverdue,
    required this.onClientTap,
    this.donutRadius = 48,
    this.donutCenterRadius = 58,
  });

  final _ChartMode mode;
  final List<ClientOverdueShare> items;
  final double totalOverdue;
  final ValueChanged<ClientOverdueShare> onClientTap;
  final double donutRadius;
  final double donutCenterRadius;

  @override
  State<_ChartBody> createState() => _ChartBodyState();
}

class _ChartBodyState extends State<_ChartBody> {
  int? _selected;
  List<GlobalKey> _rowKeys = const [];

  @override
  void didUpdateWidget(covariant _ChartBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode || oldWidget.items != widget.items) {
      _selected = null;
    }
  }

  void _onSegmentTap(int index) {
    final deselect = _selected == index;
    setState(() => _selected = deselect ? null : index);
    if (deselect) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || index >= _rowKeys.length) return;
      final rowContext = _rowKeys[index].currentContext;
      if (rowContext == null) return;
      Scrollable.ensureVisible(
        rowContext,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (_rowKeys.length != items.length) {
      _rowKeys = List.generate(items.length, (_) => GlobalKey());
    }
    final isBar = widget.mode == _ChartMode.bar;
    final max = items.fold<double>(0, (m, e) => e.amount > m ? e.amount : m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isBar) ...[
          _Donut(
            items: items,
            totalOverdue: widget.totalOverdue,
            sectionRadius: widget.donutRadius,
            centerRadius: widget.donutCenterRadius,
            selectedIndex: _selected,
            onSegmentTap: _onSegmentTap,
          ),
          const SizedBox(height: 10),
        ],
        for (var i = 0; i < items.length; i++)
          _ClientRow(
            key: _rowKeys[i],
            item: items[i],
            color: _rankColor(items[i], i),
            barFraction: isBar && max > 0 ? items[i].amount / max : null,
            selected: !isBar && _selected == i,
            onTap: items[i].isOthers
                ? null
                : () => widget.onClientTap(items[i]),
          ),
      ],
    );
  }
}

class _Donut extends StatelessWidget {
  const _Donut({
    required this.items,
    required this.totalOverdue,
    required this.sectionRadius,
    required this.centerRadius,
    required this.selectedIndex,
    required this.onSegmentTap,
  });

  final List<ClientOverdueShare> items;
  final double totalOverdue;
  final double sectionRadius;
  final double centerRadius;
  final int? selectedIndex;
  final ValueChanged<int> onSegmentTap;

  /// The selected segment grows by this much, so the chart box leaves room.
  static const _selectedGrow = 8.0;

  @override
  Widget build(BuildContext context) {
    final side = (sectionRadius + _selectedGrow + centerRadius) * 2;
    return SizedBox(
      height: side,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: centerRadius,
              startDegreeOffset: -90,
              pieTouchData: PieTouchData(
                touchCallback: (event, response) {
                  if (event is! FlTapUpEvent) return;
                  final index = response?.touchedSection?.touchedSectionIndex;
                  if (index == null || index < 0 || index >= items.length) {
                    return;
                  }
                  onSegmentTap(index);
                },
              ),
              borderData: FlBorderData(show: false),
              sections: [
                for (var i = 0; i < items.length; i++)
                  PieChartSectionData(
                    value: items[i].amount,
                    color: _rankColor(items[i], i),
                    radius: selectedIndex == i
                        ? sectionRadius + _selectedGrow
                        : sectionRadius,
                    borderSide: selectedIndex == i
                        ? const BorderSide(color: Colors.white, width: 2)
                        : BorderSide.none,
                    showTitle: items[i].percent >= 6,
                    title: items[i].percentLabel,
                    titleStyle: GoogleFonts.poppins(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            width: centerRadius * 1.6,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _aed(totalOverdue),
                    maxLines: 1,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                Text(
                  'Total Overdue',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    color: ClientsVendorsTheme.labelText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One client: logo, name, share %, amount. With [barFraction] it also draws
/// the bar (bar chart); without it a colour dot is shown (donut legend).
class _ClientRow extends StatelessWidget {
  const _ClientRow({
    super.key,
    required this.item,
    required this.color,
    this.barFraction,
    this.selected = false,
    this.onTap,
  });

  final ClientOverdueShare item;
  final Color color;
  final double? barFraction;

  /// Donut legend: highlighted when its segment is tapped.
  final bool selected;
  final VoidCallback? onTap;

  /// Bar rows get a larger logo and a thicker bar than the donut legend rows.
  static const _barLogoSize = 44.0;
  static const _legendLogoSize = 32.0;
  static const _barHeight = 20.0;

  @override
  Widget build(BuildContext context) {
    final fraction = barFraction;
    final logoSize = fraction == null ? _legendLogoSize : _barLogoSize;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? color : Colors.transparent,
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              if (fraction == null) ...[
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
              ],
              item.isOthers
                  ? _OthersAvatar(size: logoSize)
                  : ClientsPartnerAvatar(
                      imageUrl: item.logo,
                      name: item.name,
                      size: logoSize,
                    ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          item.percentLabel,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    if (fraction != null)
                      Row(
                        children: [
                          Expanded(
                            // Square ends; the track fades out left to right.
                            child: Container(
                              height: _barHeight,
                              alignment: Alignment.centerLeft,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.white.withValues(alpha: 0.16),
                                    Colors.white.withValues(alpha: 0.04),
                                  ],
                                ),
                              ),
                              child: FractionallySizedBox(
                                widthFactor: fraction.clamp(0.03, 1.0),
                                child: ColoredBox(
                                  color: color,
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 112,
                            child: _AmountText(
                              amount: item.amount,
                              alignEnd: true,
                            ),
                          ),
                        ],
                      )
                    else
                      _AmountText(amount: item.amount),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AmountText extends StatelessWidget {
  const _AmountText({required this.amount, this.alignEnd = false});

  final double amount;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: Text(
        _aed(amount),
        maxLines: 1,
        style: GoogleFonts.poppins(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: Colors.white.withValues(alpha: 0.9),
        ),
      ),
    );
  }
}

class _OthersAvatar extends StatelessWidget {
  const _OthersAvatar({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Icon(
        Icons.groups_rounded,
        size: size * 0.55,
        color: ClientsVendorsTheme.rankOthers,
      ),
    );
  }
}

/// Bar / Pie switch, plus an optional Expand button.
class _ViewToggle extends StatelessWidget {
  const _ViewToggle({
    required this.mode,
    required this.onMode,
    this.onExpand,
  });

  final _ChartMode mode;
  final ValueChanged<_ChartMode> onMode;
  final VoidCallback? onExpand;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ToggleButton(
            icon: Icons.bar_chart_rounded,
            tooltip: 'Bar chart',
            selected: mode == _ChartMode.bar,
            onTap: () => onMode(_ChartMode.bar),
          ),
          _ToggleButton(
            icon: Icons.pie_chart_rounded,
            tooltip: 'Pie chart',
            selected: mode == _ChartMode.pie,
            onTap: () => onMode(_ChartMode.pie),
          ),
          if (onExpand != null)
            _ToggleButton(
              icon: Icons.open_in_full_rounded,
              tooltip: 'Expand',
              selected: false,
              onTap: onExpand!,
            ),
        ],
      ),
    );
  }
}

class _ToggleButton extends StatelessWidget {
  const _ToggleButton({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 36,
          height: 32,
          decoration: BoxDecoration(
            color: selected
                ? ClientsVendorsTheme.iconAccent.withValues(alpha: 0.30)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            icon,
            size: 19,
            color: selected ? Colors.white : ClientsVendorsTheme.labelText,
          ),
        ),
      ),
    );
  }
}

/// Large view: the selected chart plus the complete, scrollable client list.
class _OverdueByClientSheet extends StatefulWidget {
  const _OverdueByClientSheet({
    required this.year,
    required this.data,
    required this.initialMode,
    required this.onClientTap,
  });

  final int year;
  final ClientsOverdueByClient data;
  final _ChartMode initialMode;
  final ValueChanged<ClientOverdueShare> onClientTap;

  @override
  State<_OverdueByClientSheet> createState() => _OverdueByClientSheetState();
}

class _OverdueByClientSheetState extends State<_OverdueByClientSheet> {
  late _ChartMode _mode = widget.initialMode;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    return DraggableScrollableSheet(
      initialChildSize: 0.94,
      minChildSize: 0.5,
      maxChildSize: 0.97,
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
                padding: const EdgeInsets.fromLTRB(18, 14, 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Overdue by Client · ${widget.year}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            '${data.allItems.length} clients · ${_aed(data.totalOverdue)}',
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
                    _ViewToggle(
                      mode: _mode,
                      onMode: (m) => setState(() => _mode = m),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      tooltip: 'Close',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
                  children: [
                    _ChartBody(
                      mode: _mode,
                      items: data.allItems,
                      totalOverdue: data.totalOverdue,
                      onClientTap: widget.onClientTap,
                      donutRadius: 62,
                      donutCenterRadius: 68,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
