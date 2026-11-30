import 'dart:async';

import 'package:el_race/core/timesheet/models/timesheet_approval.dart';
import 'package:el_race/core/timesheet/repositories/timesheet_approval_repository.dart';
import 'package:el_race/core/timesheet/services/timesheet_approval_feature.dart';
import 'package:el_race/core/utils/responsive_breakpoints.dart';
import 'package:el_race/ui/presentation/Email%20Approval/theme/approvals_overview_theme.dart';
import 'package:el_race/ui/presentation/Email%20Approval/widgets/approval_overview_records_sheet.dart';
import 'package:el_race/ui/presentation/Email%20Approval/widgets/stat_counter_card.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_timesheet_approval_document_screen.dart';
import 'package:el_race/utils/safe_insets.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

/// Compact ROR tab panel height.
const double _kRorTabHeight = 300;

/// Full-screen Waiting Approval dashboard (All tab).
class AllApprovalsOverview extends ConsumerStatefulWidget {
  const AllApprovalsOverview({
    super.key,
    required this.invoiceCount,
    required this.pettyCashCount,
    required this.rfqCount,
    required this.hrCount,
    required this.itRequestCount,
    required this.hrItems,
    required this.rfqItems,
    required this.invoiceItems,
    required this.pettyCashItems,
    required this.itRequestItems,
    this.categoryLoading = const {},
    this.categoryLoaded = const {},
    this.categoryErrors = const {},
    this.onCategoryRetry,
    this.rorPercentage,
    this.rorHrRor,
    this.rorRfqRor,
    this.rorInvoiceRor,
    this.rorPettyCashRor,
    this.rorMonth,
    this.rorYear,
    this.rorLoading = false,
    this.onRorPeriodChanged,
    this.onCategoryRecordTap,
    this.onHrManagementTestCasesTap,
    this.onInvoicePrintTestTap,
    this.signDocumentStream,
  });

  final int invoiceCount;
  final int pettyCashCount;
  final int rfqCount;
  final int hrCount;
  final int itRequestCount;
  final List<Map<String, dynamic>> hrItems;
  final List<Map<String, dynamic>> rfqItems;
  final List<Map<String, dynamic>> invoiceItems;
  final List<Map<String, dynamic>> pettyCashItems;
  final List<Map<String, dynamic>> itRequestItems;
  final Map<String, bool> categoryLoading;
  final Map<String, bool> categoryLoaded;
  final Map<String, String> categoryErrors;
  final ValueChanged<String>? onCategoryRetry;
  final int? rorPercentage;
  final int? rorHrRor;
  final int? rorRfqRor;
  final int? rorInvoiceRor;
  final int? rorPettyCashRor;
  final int? rorMonth;
  final int? rorYear;
  final bool rorLoading;
  final void Function(int month, int year)? onRorPeriodChanged;
  final Future<void> Function(
    BuildContext sheetContext,
    Map<String, dynamic> item,
    String categoryKey,
  )? onCategoryRecordTap;
  final VoidCallback? onHrManagementTestCasesTap;
  final VoidCallback? onInvoicePrintTestTap;

  /// Replaces the live Sign Document Firestore stream. Tests only: it keeps
  /// the overview independent of Firebase. Null uses the real stream.
  @visibleForTesting
  final Stream<List<TimesheetApproval>> Function()? signDocumentStream;

  @override
  ConsumerState<AllApprovalsOverview> createState() =>
      _AllApprovalsOverviewState();
}

class _AllApprovalsOverviewState extends ConsumerState<AllApprovalsOverview> {
  int _tabIndex = 0;

  StreamSubscription<List<TimesheetApproval>>? _sdSub;
  List<TimesheetApproval> _sdPending = const [];
  bool _sdLoading = true;
  bool _sdError = false;

  @override
  void initState() {
    super.initState();
    _startSignDocumentStream();
  }

  @override
  void dispose() {
    _sdSub?.cancel();
    super.dispose();
  }

  void _startSignDocumentStream() {
    _sdSub?.cancel();
    final override = widget.signDocumentStream;
    final stream = override != null
        ? override()
        : TimesheetApprovalRepository.instance.watchPendingFor(
            FirebaseAuth.instance.currentUser?.uid ?? '',
          );
    // Created once per overview mount (and on retry); not in build.
    _sdSub = stream.listen(
      (list) {
        if (!mounted) return;
        setState(() {
          _sdPending = list;
          _sdLoading = false;
          _sdError = false;
        });
      },
      onError: (e) {
        debugPrint('AllApprovalsOverview Sign Document stream: $e');
        if (!mounted) return;
        setState(() {
          _sdLoading = false;
          _sdError = true;
        });
      },
    );
  }

  void _retrySignDocumentStream() {
    setState(() {
      _sdLoading = true;
      _sdError = false;
    });
    _startSignDocumentStream();
  }

  bool _isLoading(String apiKey) =>
      widget.categoryLoading[apiKey] == true &&
      widget.categoryLoaded[apiKey] != true;

  bool _hasError(String apiKey) => widget.categoryErrors.containsKey(apiKey);

  List<Map<String, dynamic>> _itemsFor(String route) {
    switch (route) {
      case 'hr':
        return widget.hrItems;
      case 'rfq':
        return widget.rfqItems;
      case 'invoice':
        return widget.invoiceItems;
      case 'petty_cash':
        return widget.pettyCashItems;
      case 'it_request':
        return widget.itRequestItems;
      default:
        return const [];
    }
  }

  int _countFor(String route) {
    switch (route) {
      case 'hr':
        return widget.hrCount;
      case 'rfq':
        return widget.rfqCount;
      case 'invoice':
        return widget.invoiceCount;
      case 'petty_cash':
        return widget.pettyCashCount;
      case 'it_request':
        return widget.itRequestCount;
      default:
        return 0;
    }
  }

  void _openCategorySheet(String route, String title) {
    final expectedCount = _countFor(route);
    final loading = _isLoading(route);
    final items = List<Map<String, dynamic>>.from(_itemsFor(route));

    if (items.isEmpty && expectedCount > 0 && !loading) {
      widget.onCategoryRetry?.call(route);
    }

    ApprovalOverviewRecordsSheet.showCategory(
      context: context,
      title: title,
      categoryKey: route,
      getItems: () => List<Map<String, dynamic>>.from(_itemsFor(route)),
      expectedCount: expectedCount,
      isCategoryLoading: () => _isLoading(route),
      onRequestReload: () => widget.onCategoryRetry?.call(route),
      onItemTap: (sheetContext, item, key) =>
          widget.onCategoryRecordTap?.call(sheetContext, item, key) ??
          Future.value(),
    );
  }

  List<StatCounterCardData> _waitingCards() {
    void retry(String apiKey) => widget.onCategoryRetry?.call(apiKey);

    return [
      StatCounterCardData(
        id: 'rfq',
        title: 'Request for Quotation',
        subtitle: ApprovalsOverviewTheme.statCardShortLabel('rfq'),
        value: widget.rfqCount,
        backgroundColor: ApprovalsOverviewTheme.statCardRfq,
        route: 'rfq',
        isLoading: _isLoading('rfq'),
        hasError: _hasError('rfq'),
        onTap: () => _openCategorySheet('rfq', 'Request for Quotation'),
        onRetry: () => retry('rfq'),
      ),
      StatCounterCardData(
        id: 'invoice',
        title: 'Invoice',
        subtitle: ApprovalsOverviewTheme.statCardShortLabel('invoice'),
        value: widget.invoiceCount,
        backgroundColor: ApprovalsOverviewTheme.statCardInvoice,
        route: 'invoice',
        isLoading: _isLoading('invoice'),
        hasError: _hasError('invoice'),
        onTap: () => _openCategorySheet('invoice', 'Invoice'),
        onRetry: () => retry('invoice'),
      ),
      StatCounterCardData(
        id: 'petty_cash',
        title: 'Petty Cash',
        subtitle: ApprovalsOverviewTheme.statCardShortLabel('petty_cash'),
        value: widget.pettyCashCount,
        backgroundColor: ApprovalsOverviewTheme.statCardPettyCash,
        route: 'petty_cash',
        isLoading: _isLoading('petty_cash'),
        hasError: _hasError('petty_cash'),
        onTap: () => _openCategorySheet('petty_cash', 'Petty Cash'),
        onRetry: () => retry('petty_cash'),
      ),
      StatCounterCardData(
        id: 'hr_request',
        title: 'Employee Request',
        subtitle: ApprovalsOverviewTheme.statCardShortLabel('hr_request'),
        value: widget.hrCount,
        backgroundColor: ApprovalsOverviewTheme.statCardHr,
        route: 'hr',
        isLoading: _isLoading('hr'),
        hasError: _hasError('hr'),
        onTap: () => _openCategorySheet('hr', 'Employee Request'),
        onRetry: () => retry('hr'),
      ),
      StatCounterCardData(
        id: 'it_request',
        title: 'IT Request',
        subtitle: ApprovalsOverviewTheme.statCardShortLabel('it_request'),
        value: widget.itRequestCount,
        backgroundColor: ApprovalsOverviewTheme.statCardItRequest,
        route: 'it_request',
        isLoading: _isLoading('it_request'),
        hasError: _hasError('it_request'),
        onTap: () => _openCategorySheet('it_request', 'IT Request'),
        onRetry: () => retry('it_request'),
      ),
    ];
  }

  List<StatCounterCardData> _waitingCardsWithOptionalSd(bool flagOn) {
    final cards = _waitingCards();
    if (!flagOn) return cards;
    return [
      ...cards,
      StatCounterCardData(
        id: 'sign_document',
        title: 'Sign Document',
        subtitle: ApprovalsOverviewTheme.statCardShortLabel('sign_document'),
        value: _sdPending.length,
        backgroundColor: ApprovalsOverviewTheme.statCardSignDocument,
        route: 'sign_document',
        isLoading: _sdLoading,
        hasError: _sdError,
        onTap: () => _openSignDocumentSheet(),
        onRetry: _retrySignDocumentStream,
      ),
    ];
  }

  List<Map<String, dynamic>> _signDocumentItems() {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return [
      for (final doc in _sdPending)
        {
          'id': doc.id,
          'name': doc.fileName,
          'file_name': doc.fileName,
          'project_title': doc.projectName,
          'project': doc.projectName,
          'owner_name': doc.ownerName,
          'employee_name': doc.ownerName,
          'my_role': doc.myRole(uid)?.displayLabel ?? '',
          'role_label': doc.myRole(uid)?.shortLabel ?? '',
          'date': doc.createdAt.toIso8601String(),
          'created_at': doc.createdAt.toIso8601String(),
          'status': doc.myRole(uid)?.displayLabel ?? '',
        },
    ];
  }

  void _openSignDocumentSheet() {
    ApprovalOverviewRecordsSheet.showCategory(
      context: context,
      title: 'Sign Document',
      categoryKey: 'sign_document',
      getItems: _signDocumentItems,
      expectedCount: _sdPending.length,
      isCategoryLoading: () => _sdLoading,
      onItemTap: (sheetContext, item, _) async {
        final id = item['id']?.toString() ?? '';
        TimesheetApproval? doc;
        for (final candidate in _sdPending) {
          if (candidate.id == id) {
            doc = candidate;
            break;
          }
        }
        doc ??= await TimesheetApprovalRepository.instance.getById(id);
        if (doc == null || !sheetContext.mounted) return;
        await Navigator.of(sheetContext).push<bool>(
          MaterialPageRoute(
            builder: (_) => TimesheetApprovalDocumentScreen(approval: doc!),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final flagOn =
        ref.watch(timesheetApprovalEnabledProvider).asData?.value ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16.tw, 2.th, 16.tw, 0),
          child: const _WaitingApprovalsHeadingCard(),
        ),
        SizedBox(height: 10.th),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.tw),
          child: OverviewSegmentedTabs(
            selectedIndex: _tabIndex,
            onChanged: (i) => setState(() => _tabIndex = i),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16.tw, 10.th, 16.tw, 0),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: _tabIndex == 0
                ? StatCounterGrid(
                    key: const ValueKey('waiting'),
                    cards: _waitingCardsWithOptionalSd(flagOn),
                  )
                : SizedBox(
                    key: const ValueKey('ror'),
                    height: _kRorTabHeight.th,
                    child: _RorCard(
                      compact: true,
                      height: _kRorTabHeight.th,
                      rorPercentage: widget.rorPercentage ?? 0,
                      hrRor: widget.rorHrRor,
                      rfqRor: widget.rorRfqRor,
                      invoiceRor: widget.rorInvoiceRor,
                      pettyCashRor: widget.rorPettyCashRor,
                      selectedMonth: widget.rorMonth ?? DateTime.now().month,
                      selectedYear: widget.rorYear ?? DateTime.now().year,
                      loading: widget.rorLoading,
                      onPeriodChanged: widget.onRorPeriodChanged,
                    ),
                  ),
          ),
        ),
        SizedBox(height: 12.th),
        Expanded(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              16.tw,
              0,
              16.tw,
              kBottomNavigationBarHeight + context.systemBottomInset + 16.th,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.onHrManagementTestCasesTap != null) ...[
                  _HrManagementTestCasesCard(
                    onTap: widget.onHrManagementTestCasesTap!,
                  ),
                ],
                if (widget.onInvoicePrintTestTap != null) ...[
                  SizedBox(height: 10.th),
                  _InvoicePrintTestCard(
                    onTap: widget.onInvoicePrintTestTap!,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Section 1: Heading ─────────────────────────────────────────────────────

class _WaitingApprovalsHeadingCard extends StatelessWidget {
  const _WaitingApprovalsHeadingCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(14.tw, 14.th, 12.tw, 13.th),
      decoration: ApprovalsOverviewTheme.waitingHeadingDecoration(),
      child: Row(
        children: [
          Container(
            width: 38.tw,
            height: 38.tw,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.35),
              ),
            ),
            child: Icon(
              Icons.pending_actions_rounded,
              size: 20.tsp,
              color: Colors.white,
            ),
          ),
          SizedBox(width: 12.tw),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Waiting for approvals',
                  style: GoogleFonts.poppins(
                    fontSize: 13.tsp,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: 2.th),
                Text(
                  'Review pending requests across modules',
                  style: GoogleFonts.poppins(
                    fontSize: 10.tsp,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.78),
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

// ─── Section 2: ROR — line chart (Tickets Resolved style) ─────────────────

class _RorCard extends StatelessWidget {
  const _RorCard({
    required this.rorPercentage,
    this.hrRor,
    this.rfqRor,
    this.invoiceRor,
    this.pettyCashRor,
    this.compact = false,
    this.height,
    this.selectedMonth,
    this.selectedYear,
    this.loading = false,
    this.onPeriodChanged,
  });

  final int rorPercentage;
  final int? hrRor;
  final int? rfqRor;
  final int? invoiceRor;
  final int? pettyCashRor;
  final bool compact;
  final double? height;
  final int? selectedMonth;
  final int? selectedYear;
  final bool loading;
  final void Function(int month, int year)? onPeriodChanged;

  List<_RorSeriesPoint> get _points => [
        _RorSeriesPoint('Employee', hrRor ?? 0, ApprovalsOverviewTheme.hr),
        _RorSeriesPoint('RFQ', rfqRor ?? 0, ApprovalsOverviewTheme.rfq),
        _RorSeriesPoint(
          'Petty Cash',
          pettyCashRor ?? 0,
          ApprovalsOverviewTheme.petty,
        ),
        _RorSeriesPoint('Invoice', invoiceRor ?? 0, ApprovalsOverviewTheme.invoice),
      ];

  int get _displayOverall {
    final active = _points.where((p) => p.percent > 0).toList();
    if (active.isEmpty) return rorPercentage.clamp(0, 100);
    final categoryAvg = (active.fold<int>(0, (sum, p) => sum + p.percent) /
            active.length)
        .round();
    final cappedApi = rorPercentage.clamp(0, 100);
    if (cappedApi <= 0) return categoryAvg;
    if ((cappedApi - categoryAvg).abs() > 35) return categoryAvg;
    return cappedApi;
  }

  /// Chart scale follows category values only — not the headline overall %.
  double get _chartMaxY {
    final peak = _points.fold<int>(
      0,
      (max, p) => p.percent > max ? p.percent : max,
    );
    if (peak <= 0) return 100;
    final padded = ((peak * 1.35) / 5).ceil() * 5.0;
    return padded.clamp(15, 100);
  }

  static bool _isWholeStep(double value) =>
      (value - value.roundToDouble()).abs() < 0.001;

  @override
  Widget build(BuildContext context) {
    final points = _points;
    final displayOverall = _displayOverall;
    final hasData = points.any((p) => p.percent > 0) || displayOverall > 0;

    return Container(
      height: compact ? height : null,
      padding: EdgeInsets.fromLTRB(
        compact ? 12.tw : 16.tw,
        compact ? 12.th : 16.th,
        compact ? 12.tw : 16.tw,
        compact ? 10.th : 14.th,
      ),
      decoration: BoxDecoration(
        color: ApprovalsOverviewTheme.white,
        borderRadius: BorderRadius.circular(compact ? 16.tr : 18.tr),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Response Rate',
                      style: GoogleFonts.poppins(
                        fontSize: compact ? 14.tsp : 16.tsp,
                        fontWeight: FontWeight.w700,
                        color: ApprovalsOverviewTheme.textDark,
                      ),
                    ),
                    SizedBox(height: compact ? 2.th : 4.th),
                    Text(
                      '$displayOverall%',
                      style: GoogleFonts.poppins(
                        fontSize: compact ? 26.tsp : 30.tsp,
                        fontWeight: FontWeight.w700,
                        color: ApprovalsOverviewTheme.textDark,
                        height: 1.05,
                      ),
                    ),
                  ],
                ),
              ),
              if (onPeriodChanged != null)
                _RorPeriodFilters(
                  compact: compact,
                  selectedMonth: selectedMonth ?? DateTime.now().month,
                  selectedYear: selectedYear ?? DateTime.now().year,
                  onChanged: onPeriodChanged!,
                ),
            ],
          ),
          SizedBox(height: compact ? 8.th : 12.th),
          if (hasData) ...[
            if (!compact) ...[
              _RorValueLabelsRow(points: points),
              SizedBox(height: 6.th),
            ],
            Expanded(
              child: Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(2.tw, 8.th, 6.tw, 2.th),
                    child: LineChart(
                      LineChartData(
                        minX: 0,
                        maxX: (points.length - 1).toDouble(),
                        minY: 0,
                        maxY: _chartMaxY,
                        clipData: const FlClipData.none(),
                        lineTouchData: const LineTouchData(enabled: false),
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          horizontalInterval: _chartMaxY / 4,
                          getDrawingHorizontalLine: (_) => const FlLine(
                            color: Color(0xFFECEEF2),
                            strokeWidth: 1,
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          topTitles: compact
                              ? AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    reservedSize: 22.th,
                                    interval: 1,
                                    getTitlesWidget: (value, meta) {
                                      if (!_isWholeStep(value)) {
                                        return const SizedBox.shrink();
                                      }
                                      final i = value.round();
                                      if (i < 0 || i >= points.length) {
                                        return const SizedBox.shrink();
                                      }
                                      return Padding(
                                        padding: EdgeInsets.only(bottom: 2.th),
                                        child: Text(
                                          '${points[i].percent}%',
                                          style: GoogleFonts.poppins(
                                            fontSize: 9.tsp,
                                            fontWeight: FontWeight.w700,
                                            color:
                                                ApprovalsOverviewTheme.textDark,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                )
                              : const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: compact ? 28.tw : 32.tw,
                              interval: _chartMaxY / 4,
                              getTitlesWidget: (value, meta) {
                                if (value < 0 || value > _chartMaxY) {
                                  return const SizedBox.shrink();
                                }
                                return Text(
                                  value.toInt().toString(),
                                  style: GoogleFonts.poppins(
                                    fontSize: 8.tsp,
                                    fontWeight: FontWeight.w500,
                                    color: ApprovalsOverviewTheme.textSoft,
                                  ),
                                );
                              },
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: compact ? 24.th : 28.th,
                              interval: 1,
                              getTitlesWidget: (value, meta) {
                                if (!_isWholeStep(value)) {
                                  return const SizedBox.shrink();
                                }
                                final i = value.round();
                                if (i < 0 || i >= points.length) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: EdgeInsets.only(top: 4.th),
                                  child: Text(
                                    _shortLabel(points[i].label),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.poppins(
                                      fontSize: 7.tsp,
                                      fontWeight: FontWeight.w600,
                                      color: ApprovalsOverviewTheme.textSoft,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            spots: [
                              for (var i = 0; i < points.length; i++)
                                FlSpot(
                                  i.toDouble(),
                                  points[i].percent.toDouble(),
                                ),
                            ],
                            isCurved: true,
                            curveSmoothness: 0.32,
                            color: ApprovalsOverviewTheme.rorChartLine,
                            barWidth: 2.5,
                            isStrokeCapRound: true,
                            dotData: FlDotData(
                              show: true,
                              getDotPainter: (spot, percent, bar, index) {
                                return FlDotCirclePainter(
                                  radius: compact ? 3.5 : 4.5,
                                  color: ApprovalsOverviewTheme.white,
                                  strokeWidth: 2.5,
                                  strokeColor: points[index].color,
                                );
                              },
                            ),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  ApprovalsOverviewTheme.rorChartFill
                                      .withValues(alpha: 0.28),
                                  ApprovalsOverviewTheme.rorChartFill
                                      .withValues(alpha: 0.02),
                                ],
                              ),
                            ),
                          ),
                        ],
                        extraLinesData: ExtraLinesData(
                          horizontalLines: [
                            HorizontalLine(
                              y: displayOverall.toDouble().clamp(0, _chartMaxY),
                              color: ApprovalsOverviewTheme.screenDeep
                                  .withValues(alpha: 0.35),
                              strokeWidth: 1,
                              dashArray: [4, 4],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (loading)
                    Positioned.fill(
                      child: ColoredBox(
                        color: ApprovalsOverviewTheme.white
                            .withValues(alpha: 0.72),
                        child: const Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (!compact) ...[
              SizedBox(height: 12.th),
              Row(
                children: [
                  for (var i = 0; i < points.length; i++)
                    Expanded(
                      child: _RorLegendItem(point: points[i]),
                    ),
                ],
              ),
            ] else ...[
              SizedBox(height: 6.th),
              Row(
                children: [
                  for (var i = 0; i < points.length; i++)
                    Expanded(
                      child: _RorLegendItem(point: points[i], compact: true),
                    ),
                ],
              ),
            ],
          ] else
            Expanded(
              child: Center(
                child: Text(
                  'No response rate data yet',
                  style: GoogleFonts.poppins(
                    fontSize: 11.tsp,
                    color: ApprovalsOverviewTheme.textSoft,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _shortLabel(String label) {
    switch (label) {
      case 'Employee':
        return 'Emp';
      case 'Petty Cash':
        return 'Cash';
      default:
        return label;
    }
  }
}

class _RorPeriodFilters extends StatelessWidget {
  const _RorPeriodFilters({
    required this.compact,
    required this.selectedMonth,
    required this.selectedYear,
    required this.onChanged,
  });

  final bool compact;
  final int selectedMonth;
  final int selectedYear;
  final void Function(int month, int year) onChanged;

  static const _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const _monthShortNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  List<int> get _years {
    final current = DateTime.now().year;
    return [for (var y = current - 2; y <= current + 2; y++) y];
  }

  Future<void> _openMonthSheet(BuildContext context) async {
    final picked = await _RorPeriodPickerSheet.show<int>(
      context: context,
      title: 'Select month',
      options: [
        for (var i = 1; i <= 12; i++)
          _RorPickerOption(value: i, label: _monthNames[i - 1]),
      ],
      selectedValue: selectedMonth,
    );
    if (picked != null) onChanged(picked, selectedYear);
  }

  Future<void> _openYearSheet(BuildContext context) async {
    final years = _years;
    final effectiveYear =
        years.contains(selectedYear) ? selectedYear : years.last;
    final picked = await _RorPeriodPickerSheet.show<int>(
      context: context,
      title: 'Select year',
      options: [
        for (final year in years)
          _RorPickerOption(value: year, label: '$year'),
      ],
      selectedValue: effectiveYear,
    );
    if (picked != null) onChanged(selectedMonth, picked);
  }

  @override
  Widget build(BuildContext context) {
    final monthLabel = _monthShortNames[(selectedMonth.clamp(1, 12)) - 1];
    final yearLabel = '$selectedYear';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _periodChip(
          context: context,
          label: monthLabel,
          onTap: () => _openMonthSheet(context),
        ),
        SizedBox(width: 4.tw),
        _periodChip(
          context: context,
          label: yearLabel,
          onTap: () => _openYearSheet(context),
        ),
      ],
    );
  }

  Widget _periodChip({
    required BuildContext context,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8.tr),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 8.tw, vertical: 5.th),
          decoration: BoxDecoration(
            color: ApprovalsOverviewTheme.screenTintLight.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(8.tr),
            border: Border.all(
              color: ApprovalsOverviewTheme.textSoft.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: compact ? 9.tsp : 10.tsp,
                  fontWeight: FontWeight.w600,
                  color: ApprovalsOverviewTheme.textDark,
                ),
              ),
              SizedBox(width: 2.tw),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: compact ? 14.tsp : 16.tsp,
                color: ApprovalsOverviewTheme.textSoft,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RorPickerOption<T> {
  const _RorPickerOption({required this.value, required this.label});

  final T value;
  final String label;
}

class _RorPeriodPickerSheet {
  static Future<T?> show<T>({
    required BuildContext context,
    required String title,
    required List<_RorPickerOption<T>> options,
    required T selectedValue,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) {
        final bottomInset = MediaQuery.paddingOf(ctx).bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(12.tw, 0, 12.tw, 12.th + bottomInset),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20.tr),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    ApprovalsOverviewTheme.screenMid,
                    ApprovalsOverviewTheme.screenDeep,
                  ],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(16.tw, 14.th, 8.tw, 8.th),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: GoogleFonts.poppins(
                              fontSize: 15.tsp,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close_rounded),
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.18),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: 320.th),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.fromLTRB(12.tw, 8.th, 12.tw, 12.th),
                      itemCount: options.length,
                      separatorBuilder: (_, __) => SizedBox(height: 6.th),
                      itemBuilder: (context, index) {
                        final option = options[index];
                        final selected = option.value == selectedValue;
                        return Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => Navigator.pop(ctx, option.value),
                            borderRadius: BorderRadius.circular(12.tr),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 14.tw,
                                vertical: 12.th,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? Colors.white.withValues(alpha: 0.22)
                                    : Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(12.tr),
                                border: Border.all(
                                  color: selected
                                      ? Colors.white.withValues(alpha: 0.55)
                                      : Colors.white.withValues(alpha: 0.12),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      option.label,
                                      style: GoogleFonts.poppins(
                                        fontSize: 14.tsp,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  if (selected)
                                    Icon(
                                      Icons.check_circle_rounded,
                                      color: Colors.white,
                                      size: 20.tsp,
                                    ),
                                ],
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
        );
      },
    );
  }
}

class _RorSeriesPoint {
  const _RorSeriesPoint(this.label, this.percent, this.color);
  final String label;
  final int percent;
  final Color color;
}

class _RorValueLabelsRow extends StatelessWidget {
  const _RorValueLabelsRow({required this.points});

  final List<_RorSeriesPoint> points;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 28.tw),
        Expanded(
          child: Row(
            children: [
              for (var i = 0; i < points.length; i++)
                Expanded(
                  child: Text(
                    '${points[i].percent}%',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 11.tsp,
                      fontWeight: FontWeight.w700,
                      color: ApprovalsOverviewTheme.textDark,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RorLegendItem extends StatelessWidget {
  const _RorLegendItem({required this.point, this.compact = false});

  final _RorSeriesPoint point;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          point.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            fontSize: compact ? 9.tsp : 10.tsp,
            fontWeight: FontWeight.w600,
            color: point.color,
          ),
        ),
        SizedBox(height: 1.th),
        Text(
          '${point.percent}%',
          style: GoogleFonts.poppins(
            fontSize: compact ? 11.tsp : 13.tsp,
            fontWeight: FontWeight.w700,
            color: ApprovalsOverviewTheme.textDark,
            height: 1,
          ),
        ),
      ],
    );
  }
}

class _HrManagementTestCasesCard extends StatelessWidget {
  const _HrManagementTestCasesCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OverviewGlassPanel(
      fillAlpha: 0.8,
      blurSigma: 4,
      padding: EdgeInsets.symmetric(horizontal: 14.tw, vertical: 11.th),
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Text(
              'HR Management Test Cases',
              style: GoogleFonts.poppins(
                fontSize: 12.tsp,
                fontWeight: FontWeight.w600,
                color: ApprovalsOverviewTheme.textDark,
              ),
            ),
          ),
          const OverviewArrowButton(size: 24),
        ],
      ),
    );
  }
}

class _InvoicePrintTestCard extends StatelessWidget {
  const _InvoicePrintTestCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OverviewGlassPanel(
      fillAlpha: 0.8,
      blurSigma: 4,
      padding: EdgeInsets.symmetric(horizontal: 14.tw, vertical: 11.th),
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Invoice Form (Print Test)',
              style: GoogleFonts.poppins(
                fontSize: 12.tsp,
                fontWeight: FontWeight.w600,
                color: ApprovalsOverviewTheme.textDark,
              ),
            ),
          ),
          const OverviewArrowButton(size: 24),
        ],
      ),
    );
  }
}
