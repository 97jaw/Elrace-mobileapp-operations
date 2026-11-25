import 'package:el_race/core/theme/timesheet_module_theme.dart';
import 'package:el_race/core/timesheet/models/timesheet_models.dart';
import 'package:el_race/core/timesheet/models/timesheet_submit_request.dart';
import 'package:el_race/core/timesheet/network/timesheet_odoo_transport.dart';
import 'package:el_race/core/timesheet/providers/timesheet_data_providers.dart';
import 'package:el_race/core/timesheet/services/timesheet_acting_guard.dart';
import 'package:el_race/core/widgets/timesheet/timesheet_widgets.dart';
import 'package:el_race/ui/presentation/timesheet/timesheet_async_state.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/face_recognition/tm_timesheet_capture_confirm_sheet.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_paginated_list_view.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_timesheet_entry_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Full submitted timesheet browse — date range + same day-list row design.
class FmTimesheetSubmittedListScreen extends ConsumerStatefulWidget {
  const FmTimesheetSubmittedListScreen({super.key});

  @override
  ConsumerState<FmTimesheetSubmittedListScreen> createState() =>
      _FmTimesheetSubmittedListScreenState();
}

class _FmTimesheetSubmittedListScreenState
    extends ConsumerState<FmTimesheetSubmittedListScreen> {
  static const _pageSize = 20;

  late DateTime _from;
  late DateTime _to;
  List<Map<String, dynamic>> _rows = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _to = DateTime(now.year, now.month, now.day);
    _from = _to.subtract(const Duration(days: 7));
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final buckets = await ref.read(timesheetProjectBucketsProvider.future);
      final seenProjects = <String>{};
      final projects = <Project>[];
      for (final project in [...buckets.inProgress, ...buckets.completed]) {
        if (seenProjects.add(project.id)) projects.add(project);
      }
      final client = ref.read(timesheetApiClientProvider);
      final byId = <String, Map<String, dynamic>>{};
      String? failure;
      var loaded = 0;
      for (final project in projects) {
        try {
          final rows = await client.fetchProjectTimesheetRowsForRange(
            projectId: project.id,
            fromDate: _from,
            toDate: _to,
            forceReal: true,
          );
          loaded++;
          for (final row in rows) {
            final id = '${row['id']}';
            if (id.isEmpty) continue;
            byId[id] = row;
          }
        } catch (error) {
          failure ??= error is TimesheetOdooException
              ? error.message
              : 'Could not load timesheets';
        }
      }
      if (!mounted) return;
      if (projects.isNotEmpty && loaded == 0) {
        setState(() {
          _rows = const [];
          _loading = false;
          _error = (failure ?? '').trim().isEmpty
              ? 'Could not load timesheets'
              : failure;
        });
        return;
      }
      final rows = byId.values.toList()
        ..sort((a, b) {
          final byDate = '${b['date']}'.compareTo('${a['date']}');
          if (byDate != 0) return byDate;
          return '${b['id']}'.compareTo('${a['id']}');
        });
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load timesheets';
      });
    }
  }

  Future<void> _pickFrom() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _from,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    final day = DateTime(picked.year, picked.month, picked.day);
    setState(() {
      _from = day;
      if (_to.isBefore(_from)) _to = _from;
    });
    await _load();
  }

  Future<void> _pickTo() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _to,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    final day = DateTime(picked.year, picked.month, picked.day);
    setState(() {
      _to = day;
      if (_from.isAfter(_to)) _from = _to;
    });
    await _load();
  }

  bool _canEdit(Map<String, dynamic> row) {
    final stamp = _parseStamp(row['create_date']?.toString()) ??
        _parseStamp(row['date']?.toString());
    if (stamp == null) return false;
    return !DateTime.now().isAfter(stamp.add(const Duration(days: 5)));
  }

  Future<void> _edit(Map<String, dynamic> row) async {
    if (TimesheetActingGuard.blockWrite(
      context,
      ref,
      action: 'Editing a timesheet',
    )) {
      return;
    }
    final id = int.tryParse('${row['id']}');
    final employeeId = int.tryParse('${row['employee_id']}');
    final start = _parseStamp(row['date_time']?.toString());
    final end = _parseStamp(row['date_time_end']?.toString());
    final workDate = _parseStamp(row['date']?.toString());
    if (id == null ||
        employeeId == null ||
        start == null ||
        end == null ||
        workDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This timesheet cannot be edited')),
      );
      return;
    }
    final name = row['employee']?.toString().trim().isNotEmpty == true
        ? row['employee'].toString()
        : (row['name']?.toString() ?? 'Timesheet');
    final breakRaw = row['break_time'];
    final breakHours =
        breakRaw is num ? breakRaw.round() : int.tryParse('$breakRaw') ?? 0;

    await TmTimesheetLineEditSheet.show(
      context,
      title: name,
      start: start,
      end: end,
      breakHours: breakHours,
      onSave: (newStart, newEnd, newBreak) async {
        final result =
            await ref.read(timesheetApiClientProvider).submitTimesheet(
                  TimesheetSubmitRequest(
                    id: id,
                    projectId: '${row['project_id']}',
                    taskId: '${row['task_id']}',
                    employeeIds: [employeeId],
                    employeeName: name,
                    date: DateTime(workDate.year, workDate.month, workDate.day),
                    dateTime: newStart,
                    dateTimeEnd: newEnd,
                    breakTimeHours: newBreak,
                  ),
                  forceReal: true,
                );
        if (!result.success) {
          final message = (result.message ?? '').trim();
          return message.isEmpty ? 'Submission failed' : message;
        }
        if (mounted) await _load();
        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd MMM yyyy');
    return TmScaffold(
      glassTitle: 'My Timesheets',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _RangeChip(
                  label: 'From',
                  value: fmt.format(_from),
                  onTap: _pickFrom,
                ),
              ),
              const SizedBox(width: TimesheetModuleLayout.cardSpacing),
              Expanded(
                child: _RangeChip(
                  label: 'To',
                  value: fmt.format(_to),
                  onTap: _pickTo,
                ),
              ),
            ],
          ),
          const SizedBox(height: TimesheetModuleLayout.sectionGap),
          if (_loading)
            const Expanded(
              child: TimesheetLoadingState(
                style: TimesheetLoadingStyle.list,
                itemCount: 5,
              ),
            )
          else if (_error != null)
            Expanded(
              child: TimesheetErrorState(
                message: _error!,
                onRetry: _load,
              ),
            )
          else if (_rows.isEmpty)
            const Expanded(
              child:
                  TimesheetEmptyState(message: 'No timesheets in this range'),
            )
          else
            Expanded(
              child: RefreshIndicator(
                color: TimesheetModuleColors.accent,
                onRefresh: _load,
                child: TmPaginatedListView(
                  key: ValueKey(
                      '${_from.toIso8601String()}|${_to.toIso8601String()}'),
                  itemCount: _rows.length,
                  pageSize: _pageSize,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 24),
                  itemBuilder: (context, index) {
                    final row = _rows[index];
                    return TmTimesheetEntryRow(
                      row: row,
                      index: index + 1,
                      homeLight: true,
                      trailing: _canEdit(row)
                          ? _EditChip(onTap: () => _edit(row))
                          : null,
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

DateTime? _parseStamp(String? raw) {
  if (raw == null) return null;
  final text = raw.trim();
  if (text.isEmpty || text == 'false') return null;
  return DateTime.tryParse(text.replaceFirst(' ', 'T'));
}

class _EditChip extends StatelessWidget {
  const _EditChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: TimesheetModuleColors.accent,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(40, 32),
      ),
      child: Text(
        'Edit',
        style: TimesheetModuleTypography.caption().copyWith(
          color: TimesheetModuleColors.accent,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _RangeChip extends StatelessWidget {
  const _RangeChip({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(TimesheetModuleLayout.cardRadiusSm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: TimesheetModuleColors.surface,
          borderRadius:
              BorderRadius.circular(TimesheetModuleLayout.cardRadiusSm),
          border: Border.all(color: TimesheetModuleColors.divider),
        ),
        child: Row(
          children: [
            Icon(
              PhosphorIcons.calendarBlank(),
              size: 18,
              color: TimesheetModuleColors.navy,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TimesheetModuleTypography.caption()),
                  Text(
                    value,
                    style: TimesheetModuleTypography.cardTitle(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
