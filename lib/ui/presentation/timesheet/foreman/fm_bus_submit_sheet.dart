import 'package:el_race/core/theme/timesheet_module_theme.dart';
import 'package:el_race/core/timesheet/models/bus_staged_entry.dart';
import 'package:el_race/core/timesheet/models/timesheet_leave_type.dart';
import 'package:el_race/core/timesheet/models/timesheet_models.dart';
import 'package:el_race/core/widgets/timesheet/timesheet_widgets.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/face_recognition/tm_timesheet_capture_confirm_sheet.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_fast_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// One labour in the Bus Attendance submit sheet.
class FmBusSubmitLine {
  FmBusSubmitLine({
    required this.entry,
    required this.start,
    required this.end,
    this.breakHours = FmBusSubmitSheet.defaultBreakHours,
    this.leave,
  });

  final BusStagedEntry entry;
  DateTime start;
  DateTime end;
  double breakHours;
  TimesheetLeaveType? leave;

  bool get isLeave => leave != null;

  /// (Out − In) − Break, rounded to 2 decimals. Zero for a leave.
  double get hours {
    if (isLeave) return 0;
    final worked = end.difference(start).inMinutes / 60.0;
    return double.parse((worked - breakHours).toStringAsFixed(2));
  }

  bool get isValid => isLeave || hours > 0;
}

class FmBusSubmitPlan {
  const FmBusSubmitPlan({required this.project, required this.lines});

  final Project project;
  final List<FmBusSubmitLine> lines;
}

/// Summary of the To Submit labours before the final submit: one card per
/// labour with its own times, break and optional leave.
abstract final class FmBusSubmitSheet {
  static const double defaultBreakHours = 1.0;
  static const double maxBreakHours = 3.0;
  static const double breakStep = 0.5;

  static Future<FmBusSubmitPlan?> show(
    BuildContext context, {
    required List<FmBusSubmitLine> lines,
    required List<Project> projects,
    Project? initialProject,
    Future<List<Project>> Function()? onReloadProjects,
    TmNotifyMissingLocation? onNotifyMissingLocation,
  }) {
    return showModalBottomSheet<FmBusSubmitPlan>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FmBusSubmitSheetBody(
        lines: lines,
        projects: projects,
        initialProject: initialProject,
        onReloadProjects: onReloadProjects,
        onNotifyMissingLocation: onNotifyMissingLocation,
      ),
    );
  }
}

class FmBusSubmitSheetBody extends StatefulWidget {
  const FmBusSubmitSheetBody({
    super.key,
    required this.lines,
    required this.projects,
    this.initialProject,
    this.onReloadProjects,
    this.onNotifyMissingLocation,
  });

  final List<FmBusSubmitLine> lines;
  final List<Project> projects;
  final Project? initialProject;
  final Future<List<Project>> Function()? onReloadProjects;
  final TmNotifyMissingLocation? onNotifyMissingLocation;

  @override
  State<FmBusSubmitSheetBody> createState() => _FmBusSubmitSheetBodyState();
}

class _FmBusSubmitSheetBodyState extends State<FmBusSubmitSheetBody> {
  late List<Project> _projects = widget.projects;
  late Project? _project = widget.initialProject;

  List<FmBusSubmitLine> get _lines => widget.lines;

  double get _totalHours => _lines.fold<double>(
        0,
        (sum, line) => line.hours > 0 ? sum + line.hours : sum,
      );

  bool get _canSubmit =>
      _lines.isNotEmpty &&
      _project?.hasSiteCoordinates == true &&
      _lines.every((line) => line.isValid);

  String get _dateLabel {
    final dates = {for (final line in _lines) line.entry.date}.toList()..sort();
    if (dates.isEmpty) return '';
    String fmt(String ymd) {
      final parsed = DateTime.tryParse(ymd);
      return parsed == null ? ymd : DateFormat('EEE d MMM').format(parsed);
    }

    return dates.length == 1
        ? fmt(dates.first)
        : '${fmt(dates.first)} – ${fmt(dates.last)}';
  }

  Future<List<Project>> _reloadProjects() async {
    final reload = widget.onReloadProjects;
    if (reload == null) return _projects;
    final fresh = await reload();
    if (!mounted) return fresh;
    setState(() {
      _projects = fresh;
      final current = _project;
      if (current != null) {
        final match = fresh.where((p) => p.id == current.id);
        if (match.isNotEmpty) _project = match.first;
      }
    });
    return fresh;
  }

  Future<void> _pickProject() async {
    if (_projects.isEmpty) return;
    final picked = await tmPickTimesheetProject(
      context,
      projects: _projects,
      selectedId: _project?.id,
    );
    if (picked == null || !mounted) return;
    setState(() => _project = picked);
  }

  Future<void> _pickLeave(FmBusSubmitLine line) async {
    final picked = await showModalBottomSheet<TimesheetLeaveType>(
      context: context,
      backgroundColor: TimesheetModuleColors.warmGradientEnd,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Leave type',
                  style: TimesheetModuleTypography.h2().copyWith(
                    color: TimesheetModuleColors.ink,
                  ),
                ),
              ),
            ),
            for (final type in TimesheetLeaveType.all)
              ListTile(
                title: Text(
                  type.label,
                  style: TimesheetModuleTypography.body().copyWith(
                    color: TimesheetModuleColors.ink,
                  ),
                ),
                trailing: line.leave?.id == type.id
                    ? Icon(
                        PhosphorIcons.check(PhosphorIconsStyle.bold),
                        color: TimesheetModuleColors.accent,
                      )
                    : null,
                onTap: () => Navigator.of(ctx).pop(type),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => line.leave = picked);
  }

  @override
  Widget build(BuildContext context) {
    final count = _lines.length;
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            gradient: TimesheetModuleColors.warmGradient,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: TimesheetModuleColors.ink.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Submit attendance',
                            style: TimesheetModuleTypography.h2().copyWith(
                              color: TimesheetModuleColors.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$_dateLabel · $count labour${count == 1 ? '' : 's'}',
                            style: TimesheetModuleTypography.caption().copyWith(
                              color: TimesheetModuleColors.warmMuted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(
                        PhosphorIcons.x(),
                        color: TimesheetModuleColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TmConfirmProjectField(
                  project: _project,
                  onReload:
                      widget.onReloadProjects == null ? null : _reloadProjects,
                  onNotify: widget.onNotifyMissingLocation,
                  onPick: _pickProject,
                ),
              ),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: count,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final line = _lines[index];
                    return _SummaryCard(
                      line: line,
                      onChanged: () => setState(() {}),
                      onAddLeave: () => _pickLeave(line),
                    );
                  },
                ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  16 + MediaQuery.paddingOf(context).bottom,
                ),
                decoration: const BoxDecoration(
                  border: Border(
                    top: BorderSide(color: TimesheetModuleColors.glassBorder),
                  ),
                ),
                child: Row(
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total',
                          style: TimesheetModuleTypography.caption().copyWith(
                            color: TimesheetModuleColors.warmMuted,
                          ),
                        ),
                        Text(
                          fmBusHoursLabel(_totalHours),
                          style: TimesheetModuleTypography.cardTitle().copyWith(
                            color: TimesheetModuleColors.ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: TmPrimaryButton(
                        label: 'Final Submit ($count)',
                        warm: true,
                        icon: PhosphorIcons.paperPlaneTilt(),
                        onPressed: _canSubmit
                            ? () => Navigator.of(context).pop(
                                  FmBusSubmitPlan(
                                    project: _project!,
                                    lines: List.of(_lines),
                                  ),
                                )
                            : null,
                      ),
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

/// `9.5 h`, `8.25 h`, `0 h`.
String fmBusHoursLabel(double hours) {
  var text = hours.toStringAsFixed(2);
  if (text.contains('.')) {
    text =
        text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  return '$text h';
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.line,
    required this.onChanged,
    required this.onAddLeave,
  });

  final FmBusSubmitLine line;
  final VoidCallback onChanged;
  final VoidCallback onAddLeave;

  @override
  Widget build(BuildContext context) {
    final entry = line.entry;
    final name = entry.name.trim().isEmpty ? 'Unknown' : entry.name.trim();
    final url = entry.image?.trim() ?? '';
    final leave = line.leave;
    final hours = line.hours;
    final invalid = !line.isValid;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: TimesheetModuleColors.glassSurface,
        borderRadius: BorderRadius.circular(TimesheetModuleLayout.cardRadiusMd),
        border: Border.all(
          color: invalid
              ? TimesheetModuleColors.danger
              : TimesheetModuleColors.glassBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: TimesheetModuleColors.accentTint,
                  border: Border.all(color: TimesheetModuleColors.iconSurface),
                ),
                clipBehavior: Clip.antiAlias,
                child: url.isNotEmpty
                    ? TmFastNetworkImage(
                        url: url,
                        width: 44,
                        height: 44,
                        memCacheWidth: 88,
                      )
                    : Center(
                        child: Text(
                          name[0],
                          style: TimesheetModuleTypography.h2().copyWith(
                            color: TimesheetModuleColors.ink,
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TimesheetModuleTypography.cardTitle().copyWith(
                        color: TimesheetModuleColors.ink,
                      ),
                    ),
                    Text(
                      'File ID: ${entry.empId.isEmpty ? '—' : entry.empId}',
                      style: TimesheetModuleTypography.caption().copyWith(
                        color: TimesheetModuleColors.warmMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _SourceChip(isBus: entry.isBus),
            ],
          ),
          const SizedBox(height: 10),
          if (entry.isBus)
            _BusTimes(start: line.start, end: line.end)
          else
            Row(
              children: [
                Expanded(
                  child: TmDateTimeChip(
                    label: 'In',
                    value: line.start,
                    onTap: () => tmPickDateTime(context, line.start, (v) {
                      line.start = v;
                      onChanged();
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TmDateTimeChip(
                    label: 'Out',
                    value: line.end,
                    onTap: () => tmPickDateTime(context, line.end, (v) {
                      line.end = v;
                      onChanged();
                    }),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (leave == null) ...[
                _BreakStepper(
                  hours: line.breakHours,
                  onMinus: line.breakHours > 0
                      ? () {
                          line.breakHours -= FmBusSubmitSheet.breakStep;
                          onChanged();
                        }
                      : null,
                  onPlus: line.breakHours < FmBusSubmitSheet.maxBreakHours
                      ? () {
                          line.breakHours += FmBusSubmitSheet.breakStep;
                          onChanged();
                        }
                      : null,
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: onAddLeave,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: TimesheetModuleColors.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: Icon(PhosphorIcons.calendarX(), size: 16),
                  label: Text(
                    'Add leave',
                    style: TimesheetModuleTypography.caption().copyWith(
                      color: TimesheetModuleColors.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ] else
                _LeaveChip(
                  label: leave.label,
                  onClear: () {
                    line.leave = null;
                    onChanged();
                  },
                ),
              const Spacer(),
              Text(
                leave == null ? fmBusHoursLabel(hours) : 'Leave',
                style: TimesheetModuleTypography.cardTitle().copyWith(
                  color: invalid
                      ? TimesheetModuleColors.danger
                      : TimesheetModuleColors.ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (invalid) ...[
            const SizedBox(height: 6),
            Text(
              'Hours must be more than 0. Check In, Out and break.',
              style: TimesheetModuleTypography.caption().copyWith(
                color: TimesheetModuleColors.danger,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BusTimes extends StatelessWidget {
  const _BusTimes({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  @override
  Widget build(BuildContext context) {
    final time = DateFormat('HH:mm');
    final sameDay = DateUtils.isSameDay(start, end);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: TimesheetModuleColors.iconSurface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: TimesheetModuleColors.glassBorder),
      ),
      child: Row(
        children: [
          Icon(
            PhosphorIcons.lockSimple(),
            size: 14,
            color: TimesheetModuleColors.warmMuted,
          ),
          const SizedBox(width: 6),
          Text(
            'In ${time.format(start)} – Out ${time.format(end)}'
            '${sameDay ? '' : ' (+1 day)'}',
            style: TimesheetModuleTypography.caption().copyWith(
              color: TimesheetModuleColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceChip extends StatelessWidget {
  const _SourceChip({required this.isBus});

  final bool isBus;

  @override
  Widget build(BuildContext context) {
    final color =
        isBus ? TimesheetModuleColors.success : TimesheetModuleColors.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isBus ? PhosphorIcons.bus() : PhosphorIcons.camera(),
            size: 12,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            isBus ? 'Bus' : 'Camera',
            style: TimesheetModuleTypography.caption().copyWith(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _BreakStepper extends StatelessWidget {
  const _BreakStepper({
    required this.hours,
    required this.onMinus,
    required this.onPlus,
  });

  final double hours;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    Widget step(IconData icon, VoidCallback? onTap) => InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(
              icon,
              size: 14,
              color: onTap == null
                  ? TimesheetModuleColors.warmMuted.withValues(alpha: 0.5)
                  : TimesheetModuleColors.ink,
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: TimesheetModuleColors.iconSurface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: TimesheetModuleColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          step(PhosphorIcons.minus(), onMinus),
          Text(
            'Break ${fmBusHoursLabel(hours)}',
            style: TimesheetModuleTypography.caption().copyWith(
              color: TimesheetModuleColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          step(PhosphorIcons.plus(), onPlus),
        ],
      ),
    );
  }
}

class _LeaveChip extends StatelessWidget {
  const _LeaveChip({required this.label, required this.onClear});

  final String label;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 2, 2, 2),
      decoration: BoxDecoration(
        color: TimesheetModuleColors.warning.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TimesheetModuleTypography.caption().copyWith(
              color: TimesheetModuleColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          IconButton(
            onPressed: onClear,
            tooltip: 'Clear leave',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            icon: Icon(
              PhosphorIcons.x(PhosphorIconsStyle.bold),
              size: 12,
              color: TimesheetModuleColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
