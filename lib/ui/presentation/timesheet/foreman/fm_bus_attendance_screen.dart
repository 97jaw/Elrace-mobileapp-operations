import 'dart:async';

import 'package:el_race/core/theme/timesheet_module_theme.dart';
import 'package:el_race/core/timesheet/models/bus_attendance_row.dart';
import 'package:el_race/core/timesheet/models/timesheet_models.dart';
import 'package:el_race/core/timesheet/models/timesheet_submit_request.dart';
import 'package:el_race/core/timesheet/models/timesheet_team_member.dart';
import 'package:el_race/core/timesheet/providers/timesheet_data_providers.dart';
import 'package:el_race/core/timesheet/services/timesheet_acting_guard.dart';
import 'package:el_race/core/timesheet/services/tm_project_location_notify_service.dart';
import 'package:el_race/core/widgets/timesheet/timesheet_widgets.dart';
import 'package:el_race/ui/presentation/home_screen/repository/location_reop.dart';
import 'package:el_race/ui/presentation/timesheet/foreman/fm_capture_actions.dart';
import 'package:el_race/ui/presentation/timesheet/models/timesheet_capture_session_entry.dart';
import 'package:el_race/ui/presentation/timesheet/timesheet_async_state.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/face_recognition/tm_timesheet_capture_confirm_sheet.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_site_location_dialog.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_timesheet_entry_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Foreman's team for a Dubai date range, from the bus, with the existing
/// camera for anyone the bus did not record.
class FmBusAttendanceScreen extends ConsumerStatefulWidget {
  const FmBusAttendanceScreen({super.key});

  @override
  ConsumerState<FmBusAttendanceScreen> createState() =>
      _FmBusAttendanceScreenState();
}

enum _BusTab { bus, missing, submitted }

class _FmBusAttendanceScreenState extends ConsumerState<FmBusAttendanceScreen> {
  late DateTime _from;
  late DateTime _to;
  _BusTab _tab = _BusTab.bus;
  String _query = '';
  final Set<String> _selected = {};
  final Map<String, TimesheetCaptureSessionEntry> _captured = {};
  final Set<String> _localSubmitted = {};
  bool _notInTeamOpen = false;
  bool _submitting = false;

  TmForemanSiteLocation? _siteLocation;
  bool _siteLocLoading = false;
  String? _siteLocProjectsKey;

  late final FmCaptureActions _captureActions = FmCaptureActions(
    ref: ref,
    context: context,
    readCaptureProject: () => _siteLocation?.matched,
    resolveSiteLocation: _resolveSiteLocation,
    openSiteLocationPopup: _openSiteLocationPopup,
    resolveDefaultArgs: (_) async => null,
    persistPending: (_, __) async {},
    readSubmitInFlight: () => false,
    writeSubmitInFlight: (_) {},
  );

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _from = today;
    _to = today;
  }

  BusAttendanceQuery get _range => BusAttendanceQuery(_from, _to);

  Future<void> _resolveSiteLocation(
    List<Project> inProgress, {
    bool force = false,
  }) async {
    final key = inProgress.map((p) => p.id).join(',');
    if (!force &&
        key == _siteLocProjectsKey &&
        (_siteLocation != null || _siteLocLoading)) {
      return;
    }
    if (_siteLocLoading && !force) return;
    setState(() => _siteLocLoading = true);
    try {
      final client = ref.read(timesheetApiClientProvider);
      final result = await TmForemanSiteLocation.resolve(
        inProgress: inProgress,
        loadThresholdM: client.fetchProjectSubmitThresholdM,
        readGps: () => LocationRepo()
            .getCurrentLocation(timeLimit: const Duration(seconds: 12))
            .then<Position?>((p) => p)
            .catchError((_) => null),
      );
      if (!mounted) return;
      setState(() {
        _siteLocation = result;
        _siteLocProjectsKey = key;
        _siteLocLoading = false;
      });
    } catch (e, st) {
      debugPrint('FmBusAttendanceScreen._resolveSiteLocation: $e\n$st');
      if (mounted) setState(() => _siteLocLoading = false);
    }
  }

  void _openSiteLocationPopup() {
    final loc = _siteLocation ?? const TmForemanSiteLocation();
    unawaited(TmSiteLocationDialog.show(context, location: loc));
  }

  void _watchSite(AsyncValue<TimesheetProjectBuckets> bucketsAsync) {
    ref.listen<AsyncValue<TimesheetProjectBuckets>>(
      timesheetProjectBucketsProvider,
      (prev, next) {
        next.whenData((buckets) {
          unawaited(_resolveSiteLocation(buckets.inProgress));
        });
      },
    );
    final initial = bucketsAsync.asData?.value;
    if (initial == null) return;
    final key = initial.inProgress.map((p) => p.id).join(',');
    if (key == _siteLocProjectsKey || _siteLocLoading) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_resolveSiteLocation(initial.inProgress));
    });
  }

  Future<void> _refresh() async {
    ref.invalidate(busAttendanceRangeProvider(_range));
    await ref.read(busAttendanceRangeProvider(_range).future);
  }

  Future<void> _pickBound(bool isFrom) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = isFrom ? _from : _to;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isAfter(today) ? today : current,
      firstDate: DateTime(2000),
      lastDate: today,
    );
    if (picked == null || !mounted) return;
    final day = DateTime(picked.year, picked.month, picked.day);
    setState(() {
      if (isFrom) {
        _from = day;
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = day;
        if (_from.isAfter(_to)) _from = _to;
      }
      _selected.clear();
      _captured.clear();
      _localSubmitted.clear();
    });
  }

  String _rowYmd(BusAttendanceRow row) {
    final raw = (row.date ?? '').trim();
    if (raw.length >= 10) return raw.substring(0, 10);
    return _ymd(_from);
  }

  DateTime _workDate(BusAttendanceRow row) {
    final parts = _rowYmd(row).split('-');
    if (parts.length >= 3) {
      final year = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      final day = int.tryParse(parts[2]);
      if (year != null && month != null && day != null) {
        return DateTime(year, month, day);
      }
    }
    return _from;
  }

  /// Viewing has no age limit. Selecting and the camera stop after 5 days.
  bool _withinSubmitWindow(BusAttendanceRow row) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return today.difference(_workDate(row)).inDays <= 5;
  }

  String? _key(BusAttendanceRow row) {
    final id = row.employeeId;
    if (id == null) return null;
    return '$id|${_rowYmd(row)}';
  }

  bool _submitted(BusAttendanceRow row) {
    final key = _key(row);
    return row.isSubmitted || (key != null && _localSubmitted.contains(key));
  }

  bool _ready(BusAttendanceRow row) {
    final key = _key(row);
    if (key == null || _submitted(row) || !_withinSubmitWindow(row)) {
      return false;
    }
    return row.isComplete || _captured.containsKey(key);
  }

  int _rank(BusAttendanceRow row) {
    if (_submitted(row)) return 3;
    final key = _key(row);
    if (row.isComplete || (key != null && _captured.containsKey(key))) {
      return 0;
    }
    if (row.status == 'missing_out') return 1;
    return 2;
  }

  bool _onTab(BusAttendanceRow row, _BusTab tab) {
    if (_submitted(row)) return tab == _BusTab.submitted;
    if (row.isComplete || row.status == 'missing_out') {
      return tab == _BusTab.bus;
    }
    return tab == _BusTab.missing;
  }

  List<BusAttendanceRow> _visible(List<BusAttendanceRow> labours) {
    final onTab = [
      for (final row in labours)
        if (_onTab(row, _tab)) row,
    ];
    final q = _query.trim().toLowerCase();
    final matched = q.isEmpty
        ? onTab
        : onTab
            .where(
              (row) =>
                  row.name.toLowerCase().contains(q) ||
                  row.empId.toLowerCase().contains(q),
            )
            .toList(growable: false);
    final order = [for (var i = 0; i < matched.length; i++) i];
    order.sort((a, b) {
      final byRank = _rank(matched[a]).compareTo(_rank(matched[b]));
      if (byRank != 0) return byRank;
      return a.compareTo(b);
    });
    return [for (final i in order) matched[i]];
  }

  void _toggle(String key, bool selected) {
    setState(() {
      if (selected) {
        _selected.add(key);
      } else {
        _selected.remove(key);
      }
    });
  }

  void _selectAllReady(List<BusAttendanceRow> visible) {
    final ready = [
      for (final row in visible)
        if (_ready(row)) _key(row)!,
    ];
    final allOn = ready.isNotEmpty && ready.every(_selected.contains);
    setState(() {
      if (allOn) {
        _selected.removeAll(ready);
      } else {
        _selected.addAll(ready);
      }
    });
  }

  Future<void> _capture(BusAttendanceRow row) async {
    final id = row.employeeId;
    final key = _key(row);
    if (id == null ||
        key == null ||
        _submitted(row) ||
        !_withinSubmitWindow(row) ||
        _captured.containsKey(key)) {
      return;
    }
    final buckets = await ref.read(timesheetProjectBucketsProvider.future);
    if (!mounted) return;
    final entries = await _captureActions.captureForMember(
      buckets,
      TimesheetTeamMember(
        employeeId: id,
        name: row.name.isEmpty ? row.empId : row.name,
        fileId: row.empId,
        imageUrl: row.image,
      ),
      {
        for (final capturedKey in _captured.keys)
          if (int.tryParse(capturedKey.split('|').first) != null)
            int.parse(capturedKey.split('|').first),
      },
    );
    if (!mounted || entries.isEmpty) return;
    setState(() {
      for (final entry in entries) {
        if (entry.employeeId == id) {
          _captured[key] = entry;
          _selected.add(key);
        }
      }
    });
  }

  bool _usesBusTimes(BusAttendanceRow row) =>
      row.isComplete &&
      _parseBus(row.busIn) != null &&
      _parseBus(row.busOut) != null;

  Future<void> _submit() async {
    if (_submitting || _selected.isEmpty) return;
    if (TimesheetActingGuard.blockWrite(
      context,
      ref,
      action: 'Submitting attendance',
    )) {
      return;
    }

    final day = ref.read(busAttendanceRangeProvider(_range)).asData?.value;
    if (day == null || day.disabled || day.hasError) return;

    final TimesheetProjectBuckets buckets;
    try {
      buckets = await ref.read(timesheetProjectBucketsProvider.future);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No active sites available')),
      );
      return;
    }
    if (!mounted) return;
    final projects = buckets.inProgress;
    if (projects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No active sites available')),
      );
      return;
    }

    final chosen = [
      for (final row in day.labours)
        if (_key(row) != null && _selected.contains(_key(row))) row,
    ];
    if (chosen.isEmpty) return;

    final captures = <TimesheetCaptureSessionEntry>[];
    final locked = <TmConfirmLockedTime>[];
    for (final row in chosen) {
      if (_usesBusTimes(row)) {
        locked.add(
          TmConfirmLockedTime(
            name: _labourName(row),
            start: _parseBus(row.busIn)!,
            end: _parseBus(row.busOut)!,
          ),
        );
        continue;
      }
      final capture = _captured[_key(row)];
      if (capture == null) {
        await _showStopped(_labourName(row), 'No times for this labour');
        return;
      }
      captures.add(capture);
    }

    final now = DateTime.now();
    var start = DateTime(now.year, now.month, now.day, now.hour, now.minute)
        .subtract(const Duration(hours: 9));
    var end = DateTime(now.year, now.month, now.day, now.hour, now.minute);
    var breakHours = 1;
    var selectedProject = _captureActions.projectForSubmit ?? projects.first;

    final confirmed = await TmTimesheetCaptureConfirmSheet.show(
      context,
      captures: captures,
      lockedTimes: locked,
      enableProjectPicker: true,
      startDateTime: start,
      endDateTime: end,
      breakHours: breakHours,
      onStartChanged: (value) => start = value,
      onEndChanged: (value) => end = value,
      onBreakChanged: (value) => breakHours = value,
      projects: projects,
      initialProject: selectedProject,
      onProjectChanged: (project) => selectedProject = project,
      onRemoveCapture: (entry) {
        setState(() {
          String? key;
          for (final item in _captured.entries) {
            if (identical(item.value, entry)) {
              key = item.key;
              break;
            }
          }
          if (key == null) return;
          _captured.remove(key);
          _selected.remove(key);
        });
      },
      onReloadProjects: () =>
          TmProjectLocationNotifyService.reloadInProgressProjects(ref),
      onNotifyMissingLocation: (project) =>
          TmProjectLocationNotifyService.notifyStaff(
        client: ref.read(timesheetApiClientProvider),
        project: project,
      ),
    );
    if (!confirmed || !mounted) return;

    final remaining = [
      for (final row in day.labours)
        if (_key(row) != null && _selected.contains(_key(row))) row,
    ];
    if (remaining.isEmpty) return;

    final String taskId;
    try {
      final task = await _captureActions.resolveCaptureTask(selectedProject.id);
      taskId = task.id;
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not resolve task for selected project'),
        ),
      );
      return;
    }
    if (!mounted) return;

    setState(() => _submitting = true);
    final progress = ValueNotifier<String>('Submitting 1/${remaining.length}');
    final dialogRoute = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: progress,
        builder: (_, text, __) => PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              children: [
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 16),
                Expanded(child: Text(text)),
              ],
            ),
          ),
        ),
      ),
    );
    Navigator.of(context, rootNavigator: true).push(dialogRoute);

    String? failName;
    String? failMessage;
    var submittedAny = false;
    try {
      final client = ref.read(timesheetApiClientProvider);
      for (var i = 0; i < remaining.length; i++) {
        if (!mounted) return;
        final row = remaining[i];
        final id = row.employeeId!;
        final key = _key(row)!;
        progress.value = 'Submitting ${i + 1}/${remaining.length}';
        final capture = _captured[key];
        final DateTime rowStart;
        final DateTime rowEnd;
        if (_usesBusTimes(row)) {
          rowStart = _parseBus(row.busIn)!;
          rowEnd = _parseBus(row.busOut)!;
        } else if (capture != null) {
          rowStart = start;
          rowEnd = end;
        } else {
          failName = _labourName(row);
          failMessage = 'No times for this labour';
          break;
        }
        final audit = capture == null
            ? null
            : TimesheetSubmitFaceAudit.fromDraft(id, capture.draft);
        final result = await client.submitTimesheet(
          TimesheetSubmitRequest(
            projectId: selectedProject.id,
            taskId: taskId,
            employeeIds: [id],
            employeeName: _labourName(row),
            date: _workDate(row),
            dateTime: rowStart,
            dateTimeEnd: rowEnd,
            breakTimeHours: breakHours,
            coords: capture == null
                ? const []
                : [
                    TimesheetSubmitCoord(
                      employeeId: id,
                      lat: capture.draft.lat,
                      lon: capture.draft.lon,
                    ),
                  ],
            faceAudits: [
              if (audit != null) audit,
            ],
          ),
        );
        if (!result.success) {
          failName = _labourName(row);
          final message = (result.message ?? '').trim();
          failMessage = message.isEmpty ? 'Submission failed' : message;
          break;
        }
        submittedAny = true;
        if (!mounted) return;
        setState(() {
          _localSubmitted.add(key);
          _selected.remove(key);
          _captured.remove(key);
        });
      }
    } finally {
      if (dialogRoute.isActive && mounted) {
        Navigator.of(context, rootNavigator: true).removeRoute(dialogRoute);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => progress.dispose());
      if (mounted) setState(() => _submitting = false);
    }

    if (submittedAny) {
      ref.invalidate(busAttendanceRangeProvider(_range));
    }
    if (!mounted || failName == null) return;
    await _showStopped(failName, failMessage ?? 'Submission failed');
  }

  Future<void> _showStopped(String name, String message) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(name),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bucketsAsync = ref.watch(timesheetProjectBucketsProvider);
    _watchSite(bucketsAsync);
    final dayAsync = ref.watch(busAttendanceRangeProvider(_range));

    return TmScaffold(
      glassTitle: 'Bus Attendance',
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      bottomNavigationBar: _selected.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: _BusSubmitButton(
                  count: _selected.length,
                  busy: _submitting,
                  onPressed: _submit,
                ),
              ),
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeaderCard(
            freshAt: dayAsync.asData?.value.sourceFreshAt,
            onRefresh: _refresh,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _DateBox(
                  label: 'From',
                  value: DateFormat('d MMM yyyy').format(_from),
                  onTap: () => _pickBound(true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _DateBox(
                  label: 'To',
                  value: DateFormat('d MMM yyyy').format(_to),
                  onTap: () => _pickBound(false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _tabs(dayAsync.asData?.value),
          const SizedBox(height: 8),
          TmSearchField(
            hintText: 'Search name or file ID',
            onDebouncedChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: 8),
          Expanded(
              child: dayAsync.when(
            loading: () => const TimesheetLoadingState(
              style: TimesheetLoadingStyle.list,
            ),
            error: (_, __) => _scrollFill(
              onRefresh: _refresh,
              child: TimesheetErrorState(
                message: 'Could not load bus attendance',
                onRetry: _refresh,
              ),
            ),
            data: (day) {
              if (day.disabled) {
                return _scrollFill(
                  onRefresh: _refresh,
                  child: const TimesheetEmptyState(
                    message: 'Bus attendance is turned off',
                  ),
                );
              }
              if (day.hasError) {
                return _scrollFill(
                  onRefresh: _refresh,
                  child: TimesheetErrorState(
                    message: _errorMessage(day),
                    onRetry: _refresh,
                  ),
                );
              }
              if (day.labours.isEmpty) {
                return _scrollFill(
                  onRefresh: _refresh,
                  child: const TimesheetEmptyState(
                    message: 'No labours in your team',
                  ),
                );
              }
              return _list(day);
            },
          )),
        ],
      ),
    );
  }

  Widget _tabs(BusAttendanceDay? day) {
    final labours = day?.labours ?? const <BusAttendanceRow>[];
    final bus = labours.where((row) => _onTab(row, _BusTab.bus)).length;
    final missing = labours.where((row) => _onTab(row, _BusTab.missing)).length;
    final submitted =
        labours.where((row) => _onTab(row, _BusTab.submitted)).length;
    final visible =
        day == null ? const <BusAttendanceRow>[] : _visible(labours);
    final ready = visible.where(_ready).length;
    final showSelect = _tab != _BusTab.submitted && ready > 0;

    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _TabPill(
                  label: 'Bus ($bus)',
                  active: _tab == _BusTab.bus,
                  onTap: () => setState(() => _tab = _BusTab.bus),
                ),
                const SizedBox(width: 8),
                _TabPill(
                  label: 'Missing ($missing)',
                  active: _tab == _BusTab.missing,
                  onTap: () => setState(() => _tab = _BusTab.missing),
                ),
                const SizedBox(width: 8),
                _TabPill(
                  label: 'Submitted ($submitted)',
                  active: _tab == _BusTab.submitted,
                  onTap: () => setState(() => _tab = _BusTab.submitted),
                ),
              ],
            ),
          ),
        ),
        if (showSelect)
          TextButton(
            onPressed: () => _selectAllReady(visible),
            child: Text(
              'Select all ready',
              style: TimesheetModuleTypography.caption().copyWith(
                color: TimesheetModuleColors.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }

  String _emptyText() {
    if (_query.trim().isNotEmpty) return 'No matching labours';
    return switch (_tab) {
      _BusTab.bus => 'No one on the bus for these dates',
      _BusTab.missing => 'No missing records',
      _BusTab.submitted => 'Nothing submitted for these dates',
    };
  }

  Widget _list(BusAttendanceDay day) {
    final visible = _visible(day.labours);

    return RefreshIndicator(
      color: TimesheetModuleColors.accent,
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: TimesheetEmptyState(message: _emptyText()),
            )
          else
            for (final row in visible) _card(row),
          if (day.notInTeam.isNotEmpty) ...[
            const SizedBox(height: 8),
            _NotInTeamSection(
              open: _notInTeamOpen,
              rows: day.notInTeam,
              onToggle: () => setState(() => _notInTeamOpen = !_notInTeamOpen),
            ),
          ],
        ],
      ),
    );
  }

  Widget _card(BusAttendanceRow row) {
    final key = _key(row);
    final submitted = _submitted(row);
    final ready = _ready(row);
    final showCamera = key != null &&
        !submitted &&
        _withinSubmitWindow(row) &&
        !row.isComplete &&
        row.status != 'missing_out' &&
        !_captured.containsKey(key);
    return TmTimesheetEntryRow(
      homeLight: true,
      dimmed: submitted,
      showBreak: false,
      startLabel: _clock(row.busIn),
      subtitle: row.empId,
      leading: ready && key != null
          ? Checkbox(
              value: _selected.contains(key),
              activeColor: TimesheetModuleColors.accent,
              visualDensity: VisualDensity.compact,
              onChanged: (value) => _toggle(key, value ?? false),
            )
          : null,
      trailing: submitted
          ? const _SubmittedChip()
          : ready
              ? const _LiveTick()
              : row.status == 'missing_out'
                  ? const _WaitingOutChip()
                  : showCamera
                      ? _BusCameraButton(onTap: () => _capture(row))
                      : null,
      row: {
        'date': _rowYmd(row),
        'date_time_end': row.busOut,
        'employee': row.name.isEmpty ? row.empId : row.name,
        'unit_amount': row.hours,
      },
    );
  }
}

String _ymd(DateTime value) {
  final y = value.year.toString().padLeft(4, '0');
  final m = value.month.toString().padLeft(2, '0');
  final d = value.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

String _labourName(BusAttendanceRow row) =>
    row.name.isEmpty ? row.empId : row.name;

DateTime? _parseBus(String? raw) {
  if (raw == null) return null;
  final parts = raw.trim().split(' ');
  if (parts.length < 2) return null;
  final date = parts[0].split('-');
  final time = parts[1].split(':');
  if (date.length < 3 || time.length < 2) return null;
  final year = int.tryParse(date[0]);
  final month = int.tryParse(date[1]);
  final day = int.tryParse(date[2]);
  final hour = int.tryParse(time[0]);
  final minute = int.tryParse(time[1]);
  final second = time.length > 2 ? int.tryParse(time[2]) : 0;
  if (year == null ||
      month == null ||
      day == null ||
      hour == null ||
      minute == null ||
      second == null) {
    return null;
  }
  return DateTime(year, month, day, hour, minute, second);
}

String _clock(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '—';
  final parts = raw.trim().split(' ');
  if (parts.length >= 2 && parts[1].length >= 5) {
    return parts[1].substring(0, 5);
  }
  return raw;
}

String _freshAt(String raw) {
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  return DateFormat('HH:mm').format(parsed.toLocal());
}

String _errorMessage(BusAttendanceDay day) {
  final message = (day.errorMessage ?? '').trim();
  if (message.isNotEmpty) return message;
  return switch (day.errorCode) {
    'BUS_AUTH' => 'Bus attendance is not available',
    'BUS_TIMEOUT' => 'Bus attendance timed out',
    _ => 'Could not load bus attendance',
  };
}

Widget _scrollFill({
  required Future<void> Function() onRefresh,
  required Widget child,
}) {
  return LayoutBuilder(
    builder: (context, constraints) {
      return RefreshIndicator(
        color: TimesheetModuleColors.accent,
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: constraints.maxHeight, child: child),
          ],
        ),
      );
    },
  );
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.freshAt, required this.onRefresh});

  final String? freshAt;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final stamp = (freshAt ?? '').trim();
    final when = stamp.isEmpty ? '—' : _freshAt(stamp);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: TimesheetModuleColors.glassSurface,
        borderRadius: BorderRadius.circular(TimesheetModuleLayout.cardRadiusMd),
        border: Border.all(color: TimesheetModuleColors.glassBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bus Attendance',
                  style: TimesheetModuleTypography.h2().copyWith(
                    color: TimesheetModuleColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Bus data as of $when',
                  style: TimesheetModuleTypography.caption().copyWith(
                    color: TimesheetModuleColors.warmMuted,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => onRefresh(),
            icon: Icon(
              PhosphorIcons.arrowClockwise(),
              color: TimesheetModuleColors.accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _DateBox extends StatelessWidget {
  const _DateBox({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: TimesheetModuleColors.glassSurface,
      borderRadius: BorderRadius.circular(TimesheetModuleLayout.cardRadiusSm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TimesheetModuleLayout.cardRadiusSm),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius:
                BorderRadius.circular(TimesheetModuleLayout.cardRadiusSm),
            border: Border.all(color: TimesheetModuleColors.glassBorder),
          ),
          child: Row(
            children: [
              Icon(
                PhosphorIcons.calendarBlank(),
                size: 16,
                color: TimesheetModuleColors.accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$label $value',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TimesheetModuleTypography.caption().copyWith(
                    color: TimesheetModuleColors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active
          ? TimesheetModuleColors.accent
          : TimesheetModuleColors.glassSurface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active
                  ? TimesheetModuleColors.accent
                  : TimesheetModuleColors.glassBorder,
            ),
          ),
          child: Text(
            label,
            style: TimesheetModuleTypography.caption().copyWith(
              color: active
                  ? TimesheetModuleColors.surface
                  : TimesheetModuleColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _BusSubmitButton extends StatelessWidget {
  const _BusSubmitButton({
    required this.count,
    required this.busy,
    required this.onPressed,
  });

  final int count;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: busy ? null : onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            gradient: TimesheetModuleColors.warmButtonGradient,
            borderRadius: BorderRadius.circular(14),
            boxShadow: TimesheetModuleShadows.cardShadow,
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.25),
                  shape: BoxShape.circle,
                ),
                child: busy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        '$count',
                        style: TimesheetModuleTypography.cardTitle().copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Submit & Confirm ($count)',
                  style: TimesheetModuleTypography.cardTitle().copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveTick extends StatelessWidget {
  const _LiveTick();

  @override
  Widget build(BuildContext context) {
    const tick = Color(0xFF1E8E3E);
    return Tooltip(
      message: 'On the bus',
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tick.withValues(alpha: 0.15),
        ),
        child: const SizedBox(
          width: 36,
          height: 36,
          child: Icon(Icons.check_circle_rounded, size: 28, color: tick),
        ),
      ),
    );
  }
}

class _BusCameraButton extends StatelessWidget {
  const _BusCameraButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Capture attendance',
      onPressed: onTap,
      icon: Image.asset(
        'assets/png/capture_attendance.png',
        width: 30,
        height: 30,
      ),
    );
  }
}

class _WaitingOutChip extends StatelessWidget {
  const _WaitingOutChip();

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF8A5A00);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'In ✓ · waiting Out',
        style: TimesheetModuleTypography.caption().copyWith(
          color: ink,
          fontWeight: FontWeight.w700,
          fontSize: 10,
        ),
      ),
    );
  }
}

class _SubmittedChip extends StatelessWidget {
  const _SubmittedChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: TimesheetModuleColors.warmMuted.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'Submitted',
        style: TimesheetModuleTypography.caption().copyWith(
          color: TimesheetModuleColors.warmMuted,
          fontWeight: FontWeight.w700,
          fontSize: 10,
        ),
      ),
    );
  }
}

class _NotInTeamSection extends StatelessWidget {
  const _NotInTeamSection({
    required this.open,
    required this.rows,
    required this.onToggle,
  });

  final bool open;
  final List<BusAttendanceRow> rows;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Not in your team (${rows.length})',
                    style: TimesheetModuleTypography.caption().copyWith(
                      color: TimesheetModuleColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(
                  open ? PhosphorIcons.caretUp() : PhosphorIcons.caretDown(),
                  size: 16,
                  color: TimesheetModuleColors.warmMuted,
                ),
              ],
            ),
          ),
        ),
        if (open)
          for (final row in rows)
            TmTimesheetEntryRow(
              homeLight: true,
              showBreak: false,
              startLabel: _clock(row.busIn),
              subtitle: row.empId,
              row: {
                'date': (row.date ?? '').length >= 10
                    ? row.date!.substring(0, 10)
                    : '',
                'date_time_end': row.busOut,
                'employee': row.name.isEmpty ? row.empId : row.name,
                'unit_amount': row.hours,
              },
            ),
      ],
    );
  }
}
