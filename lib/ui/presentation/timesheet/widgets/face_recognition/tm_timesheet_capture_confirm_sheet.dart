import 'package:el_race/core/theme/timesheet_module_theme.dart';
import 'package:el_race/core/timesheet/models/timesheet_models.dart';
import 'package:el_race/core/widgets/timesheet/timesheet_widgets.dart';
import 'package:el_race/ui/presentation/timesheet/models/timesheet_capture_session_entry.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_fast_network_image.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_missing_location_notify_row.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

export 'package:el_race/ui/presentation/timesheet/widgets/tm_missing_location_notify_row.dart'
    show TmNotifyMissingLocation;

/// A labour whose start and end are already fixed (bus In/Out).
class TmConfirmLockedTime {
  const TmConfirmLockedTime({
    required this.name,
    required this.start,
    required this.end,
  });

  final String name;
  final DateTime start;
  final DateTime end;
}

/// In-progress project list used by the confirm sheet and by capture when
/// the location gate is off.
Future<Project?> tmPickTimesheetProject(
  BuildContext context, {
  required List<Project> projects,
  String? selectedId,
}) {
  return showModalBottomSheet<Project>(
    context: context,
    backgroundColor: TimesheetModuleColors.warmGradientEnd,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final project in projects)
            ListTile(
              title: Text(
                project.name,
                style: TimesheetModuleTypography.body().copyWith(
                  color: TimesheetModuleColors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
              trailing: project.id == selectedId
                  ? Icon(
                      PhosphorIcons.check(),
                      color: TimesheetModuleColors.accent,
                    )
                  : null,
              onTap: () => Navigator.of(ctx).pop(project),
            ),
        ],
      ),
    ),
  );
}

/// Slide-up confirm sheet before submitting captured timesheets.
abstract final class TmTimesheetCaptureConfirmSheet {
  static Future<bool> show(
    BuildContext context, {
    required List<TimesheetCaptureSessionEntry> captures,
    required DateTime startDateTime,
    required DateTime endDateTime,
    required int breakHours,
    required ValueChanged<DateTime> onStartChanged,
    required ValueChanged<DateTime> onEndChanged,
    required ValueChanged<int> onBreakChanged,
    List<Project> projects = const [],
    Project? initialProject,
    ValueChanged<Project>? onProjectChanged,
    ValueChanged<TimesheetCaptureSessionEntry>? onRemoveCapture,
    Future<List<Project>> Function()? onReloadProjects,
    TmNotifyMissingLocation? onNotifyMissingLocation,
    List<TmConfirmLockedTime> lockedTimes = const [],
    bool enableProjectPicker = false,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _TmTimesheetCaptureConfirmSheetBody(
        captures: captures,
        startDateTime: startDateTime,
        endDateTime: endDateTime,
        breakHours: breakHours,
        onStartChanged: onStartChanged,
        onEndChanged: onEndChanged,
        onBreakChanged: onBreakChanged,
        projects: projects,
        initialProject: initialProject,
        onProjectChanged: onProjectChanged,
        onRemoveCapture: onRemoveCapture,
        onReloadProjects: onReloadProjects,
        onNotifyMissingLocation: onNotifyMissingLocation,
        lockedTimes: lockedTimes,
        enableProjectPicker: enableProjectPicker,
      ),
    ).then((v) => v ?? false);
  }
}

class _TmTimesheetCaptureConfirmSheetBody extends StatefulWidget {
  const _TmTimesheetCaptureConfirmSheetBody({
    required this.captures,
    required this.startDateTime,
    required this.endDateTime,
    required this.breakHours,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onBreakChanged,
    this.projects = const [],
    this.initialProject,
    this.onProjectChanged,
    this.onRemoveCapture,
    this.onReloadProjects,
    this.onNotifyMissingLocation,
    this.lockedTimes = const [],
    this.enableProjectPicker = false,
  });

  final Future<List<Project>> Function()? onReloadProjects;
  final TmNotifyMissingLocation? onNotifyMissingLocation;
  final List<TimesheetCaptureSessionEntry> captures;
  final DateTime startDateTime;
  final DateTime endDateTime;
  final int breakHours;
  final ValueChanged<DateTime> onStartChanged;
  final ValueChanged<DateTime> onEndChanged;
  final ValueChanged<int> onBreakChanged;
  final List<Project> projects;
  final Project? initialProject;
  final ValueChanged<Project>? onProjectChanged;
  final ValueChanged<TimesheetCaptureSessionEntry>? onRemoveCapture;
  final List<TmConfirmLockedTime> lockedTimes;
  final bool enableProjectPicker;

  @override
  State<_TmTimesheetCaptureConfirmSheetBody> createState() =>
      _TmTimesheetCaptureConfirmSheetBodyState();
}

class _TmTimesheetCaptureConfirmSheetBodyState
    extends State<_TmTimesheetCaptureConfirmSheetBody> {
  late DateTime _start = widget.startDateTime;
  late DateTime _end = widget.endDateTime;
  late int _break = widget.breakHours;
  late List<Project> _projects = widget.projects;

  /// Locked to the camera-session project (read-only in the UI).
  late Project? _project = widget.initialProject;
  late final List<TimesheetCaptureSessionEntry> _captures =
      List.of(widget.captures);

  bool get _needsProject =>
      _projects.isNotEmpty || widget.initialProject != null;

  Future<List<Project>> _reloadProjects() async {
    final reload = widget.onReloadProjects;
    if (reload == null) return _projects;
    final fresh = await reload();
    if (!mounted) return fresh;
    setState(() {
      _projects = fresh;
      final current = _project ?? widget.initialProject;
      if (current != null) {
        final match = fresh.where((p) => p.id == current.id);
        if (match.isNotEmpty) {
          _project = match.first;
          widget.onProjectChanged?.call(match.first);
        }
      }
    });
    return fresh;
  }

  Future<void> _pickProject() async {
    if (!widget.enableProjectPicker || _projects.isEmpty) return;
    final picked = await tmPickTimesheetProject(
      context,
      projects: _projects,
      selectedId: _project?.id,
    );
    if (picked == null || !mounted) return;
    setState(() => _project = picked);
    widget.onProjectChanged?.call(picked);
  }

  void _removeCapture(TimesheetCaptureSessionEntry entry) {
    setState(() => _captures.remove(entry));
    widget.onRemoveCapture?.call(entry);
    // Removing the last captured employee clears the whole submission,
    // unless bus rows with fixed times are still in the sheet.
    if (_captures.isEmpty && widget.lockedTimes.isEmpty) {
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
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
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Confirm timesheet',
                        style: TimesheetModuleTypography.h2().copyWith(
                          color: TimesheetModuleColors.ink,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      icon: Icon(
                        PhosphorIcons.x(),
                        color: TimesheetModuleColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              if (_needsProject) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: _ProjectReadonlyField(
                    project: _project ?? widget.initialProject,
                    onReload: widget.onReloadProjects == null
                        ? null
                        : _reloadProjects,
                    onNotify: widget.onNotifyMissingLocation,
                    onPick: widget.enableProjectPicker ? _pickProject : null,
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    if (_captures.isNotEmpty) ...[
                      Expanded(
                        child: _DateTimeChip(
                          label: widget.lockedTimes.isEmpty
                              ? 'Start'
                              : 'Camera start',
                          value: _start,
                          onTap: () => _pickDateTime(
                            context,
                            _start,
                            (v) => setState(() {
                              _start = v;
                              widget.onStartChanged(v);
                            }),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _DateTimeChip(
                          label:
                              widget.lockedTimes.isEmpty ? 'End' : 'Camera end',
                          value: _end,
                          onTap: () => _pickDateTime(
                            context,
                            _end,
                            (v) => setState(() {
                              _end = v;
                              widget.onEndChanged(v);
                            }),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: _BreakChip(
                        hours: _break,
                        onMinus: _break > 0
                            ? () => setState(() {
                                  _break--;
                                  widget.onBreakChanged(_break);
                                })
                            : null,
                        onPlus: () => setState(() {
                          _break++;
                          widget.onBreakChanged(_break);
                        }),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.lockedTimes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _captures.isEmpty
                          ? 'Bus times stay as recorded.'
                          : 'Start and end apply to camera captures. Bus times stay as recorded.',
                      style: TimesheetModuleTypography.caption().copyWith(
                        color: TimesheetModuleColors.warmMuted,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.lockedTimes.isEmpty
                        ? '${_captures.length} captured employee${_captures.length == 1 ? '' : 's'}'
                        : '${_captures.length + widget.lockedTimes.length} selected',
                    style: TimesheetModuleTypography.caption().copyWith(
                      color: TimesheetModuleColors.warmMuted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: widget.lockedTimes.length + _captures.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    if (index < widget.lockedTimes.length) {
                      return _LockedTimeRow(item: widget.lockedTimes[index]);
                    }
                    final entry = _captures[index - widget.lockedTimes.length];
                    return _CaptureRow(
                      entry: entry,
                      onRemove: () => _removeCapture(entry),
                    );
                  },
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  16 + MediaQuery.paddingOf(context).bottom,
                ),
                child: TmPrimaryButton(
                  label: 'Confirm & submit',
                  warm: true,
                  icon: PhosphorIcons.paperPlaneTilt(),
                  onPressed:
                      (_captures.isEmpty && widget.lockedTimes.isEmpty) ||
                              (_needsProject &&
                                  (_project == null ||
                                      !_project!.hasSiteCoordinates))
                          ? null
                          : () {
                              // Hosts fall back to their own default project, so
                              // always hand back the located pick explicitly.
                              final picked = _project;
                              if (picked != null) {
                                widget.onProjectChanged?.call(picked);
                              }
                              Navigator.of(context).pop(true);
                            },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static Future<void> _pickDateTime(
    BuildContext context,
    DateTime value,
    ValueChanged<DateTime> onPick,
  ) async {
    final date = await showDatePicker(
      context: context,
      initialDate: value,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(value),
    );
    if (time == null || !context.mounted) return;
    onPick(DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }
}

/// Read-only project for this capture session (no picker).
class _ProjectReadonlyField extends StatelessWidget {
  const _ProjectReadonlyField({
    required this.project,
    this.onReload,
    this.onNotify,
    this.onPick,
  });

  final Project? project;
  final Future<List<Project>> Function()? onReload;
  final TmNotifyMissingLocation? onNotify;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final current = project;
    final located = current?.hasSiteCoordinates == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onPick,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: TimesheetModuleColors.warmMuted.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: located
                    ? TimesheetModuleColors.glassBorder
                    : TmMissingLocationNotifyRow.danger.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  PhosphorIcons.buildings(),
                  size: 18,
                  color: TimesheetModuleColors.warmMuted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Project',
                        style: TimesheetModuleTypography.caption().copyWith(
                          color: TimesheetModuleColors.warmMuted,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        current?.name ?? 'No project',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TimesheetModuleTypography.caption().copyWith(
                          color: TimesheetModuleColors.ink,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (located)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      PhosphorIcons.mapPin(PhosphorIconsStyle.fill),
                      size: 18,
                      color: const Color(0xFF2E9E5B),
                    ),
                  ),
                Icon(
                  onPick == null
                      ? PhosphorIcons.lockSimple(PhosphorIconsStyle.fill)
                      : PhosphorIcons.caretDown(),
                  size: 16,
                  color: TimesheetModuleColors.warmMuted,
                ),
                if (onReload != null) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Reload projects',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    onPressed: () => onReload!(),
                    icon: Icon(
                      PhosphorIcons.arrowClockwise(),
                      size: 18,
                      color: TimesheetModuleColors.warmMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (current != null && !located) ...[
          const SizedBox(height: 8),
          TmMissingLocationNotifyRow(
            project: current,
            onNotify: onNotify,
            label: 'Location not set',
          ),
        ],
      ],
    );
  }
}

class _LockedTimeRow extends StatelessWidget {
  const _LockedTimeRow({required this.item});

  final TmConfirmLockedTime item;

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM · HH:mm');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: TimesheetModuleColors.glassSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TimesheetModuleColors.glassBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TimesheetModuleTypography.body().copyWith(
                    color: TimesheetModuleColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${fmt.format(item.start)} – ${fmt.format(item.end)}',
                  style: TimesheetModuleTypography.caption().copyWith(
                    color: TimesheetModuleColors.warmMuted,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            PhosphorIcons.lockSimple(PhosphorIconsStyle.fill),
            size: 16,
            color: TimesheetModuleColors.warmMuted,
          ),
        ],
      ),
    );
  }
}

class _DateTimeChip extends StatelessWidget {
  const _DateTimeChip({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final DateTime value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: TimesheetModuleColors.glassSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: TimesheetModuleColors.glassBorder,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TimesheetModuleTypography.caption().copyWith(
                color: TimesheetModuleColors.warmMuted,
                fontSize: 10,
              ),
            ),
            Text(
              DateFormat('d MMM · HH:mm').format(value),
              style: TimesheetModuleTypography.caption().copyWith(
                color: TimesheetModuleColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BreakChip extends StatelessWidget {
  const _BreakChip({
    required this.hours,
    required this.onMinus,
    required this.onPlus,
  });

  final int hours;
  final VoidCallback? onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: TimesheetModuleColors.glassSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: TimesheetModuleColors.glassBorder,
        ),
      ),
      child: Column(
        children: [
          Text(
            'Break',
            style: TimesheetModuleTypography.caption().copyWith(
              color: TimesheetModuleColors.warmMuted,
              fontSize: 10,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              InkWell(
                onTap: onMinus,
                child: Icon(
                  PhosphorIcons.minus(),
                  size: 14,
                  color: onMinus == null
                      ? TimesheetModuleColors.warmMuted.withValues(alpha: 0.5)
                      : TimesheetModuleColors.ink,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '$hours h',
                  style: TimesheetModuleTypography.caption().copyWith(
                    color: TimesheetModuleColors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              InkWell(
                onTap: onPlus,
                child: Icon(
                  PhosphorIcons.plus(),
                  size: 14,
                  color: TimesheetModuleColors.ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CaptureRow extends StatelessWidget {
  const _CaptureRow({required this.entry, required this.onRemove});

  final TimesheetCaptureSessionEntry entry;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final emp = entry.employee;
    final url = emp.imageUrl?.trim() ?? '';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: TimesheetModuleColors.glassSurface,
        borderRadius: BorderRadius.circular(TimesheetModuleLayout.cardRadiusMd),
        border: Border.all(
          color: TimesheetModuleColors.glassBorder,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: TimesheetModuleColors.accentTint,
              border: Border.all(
                color: TimesheetModuleColors.iconSurface,
              ),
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
                      emp.name.isNotEmpty ? emp.name[0] : '?',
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
                  emp.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TimesheetModuleTypography.cardTitle().copyWith(
                    color: TimesheetModuleColors.ink,
                  ),
                ),
                Text(
                  'File ID: ${emp.displayFileId}',
                  style: TimesheetModuleTypography.caption().copyWith(
                    color: TimesheetModuleColors.warmMuted,
                  ),
                ),
                if ((emp.jobPosition ?? '').isNotEmpty)
                  Text(
                    emp.jobPosition!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TimesheetModuleTypography.caption().copyWith(
                      color: TimesheetModuleColors.warmMuted,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: IconButton(
              onPressed: onRemove,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              tooltip: 'Remove',
              icon: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: TimesheetModuleColors.danger.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  PhosphorIcons.x(PhosphorIconsStyle.bold),
                  size: 14,
                  color: TimesheetModuleColors.danger,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Edit start, end, and break of one submitted line. Project and employee stay fixed.
class TmTimesheetLineEditSheet {
  static Future<void> show(
    BuildContext context, {
    required String title,
    required DateTime start,
    required DateTime end,
    required int breakHours,
    required Future<String?> Function(
      DateTime start,
      DateTime end,
      int breakHours,
    ) onSave,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _TmTimesheetLineEditSheet(
        title: title,
        start: start,
        end: end,
        breakHours: breakHours,
        onSave: onSave,
      ),
    );
  }
}

class _TmTimesheetLineEditSheet extends StatefulWidget {
  const _TmTimesheetLineEditSheet({
    required this.title,
    required this.start,
    required this.end,
    required this.breakHours,
    required this.onSave,
  });

  final String title;
  final DateTime start;
  final DateTime end;
  final int breakHours;
  final Future<String?> Function(
    DateTime start,
    DateTime end,
    int breakHours,
  ) onSave;

  @override
  State<_TmTimesheetLineEditSheet> createState() =>
      _TmTimesheetLineEditSheetState();
}

class _TmTimesheetLineEditSheetState extends State<_TmTimesheetLineEditSheet> {
  late DateTime _start = widget.start;
  late DateTime _end = widget.end;
  late int _break = widget.breakHours;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final message = await widget.onSave(_start, _end, _break);
    if (!mounted) return;
    if (message == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: TimesheetModuleColors.warmGradient,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            style: TimesheetModuleTypography.h2().copyWith(
              color: TimesheetModuleColors.ink,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _DateTimeChip(
                  label: 'Start',
                  value: _start,
                  onTap: () =>
                      _TmTimesheetCaptureConfirmSheetBodyState._pickDateTime(
                    context,
                    _start,
                    (value) => setState(() => _start = value),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _DateTimeChip(
                  label: 'End',
                  value: _end,
                  onTap: () =>
                      _TmTimesheetCaptureConfirmSheetBodyState._pickDateTime(
                    context,
                    _end,
                    (value) => setState(() => _end = value),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _BreakChip(
                  hours: _break,
                  onMinus: _break > 0 ? () => setState(() => _break--) : null,
                  onPlus: () => setState(() => _break++),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TimesheetModuleTypography.caption().copyWith(
                color: TimesheetModuleColors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 16),
          TmPrimaryButton(
            label: _saving ? 'Saving…' : 'Save',
            warm: true,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}
