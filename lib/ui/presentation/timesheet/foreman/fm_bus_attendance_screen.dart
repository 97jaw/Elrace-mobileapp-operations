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
import 'package:el_race/ui/presentation/timesheet/widgets/tm_paginated_list_view.dart';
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

class _TabTone {
  const _TabTone(this.color, this.background);

  final Color color;
  final Color background;
}

class _FmBusAttendanceScreenState extends ConsumerState<FmBusAttendanceScreen>
    with SingleTickerProviderStateMixin {
  late DateTime _from;
  late DateTime _to;
  late final TabController _tabs;
  String _query = '';
  final Set<String> _selected = {};
  final Map<String, TimesheetCaptureSessionEntry> _captured = {};
  final Set<String> _localSubmitted = {};
  bool _submitting = false;
  int _pageEpoch = 0;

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
    _tabs = TabController(length: _BusTab.values.length, vsync: this);
    _tabs.addListener(() {
      if (!mounted) return;
      setState(() {
        if (!_tabs.indexIsChanging) _pageEpoch++;
      });
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  _BusTab get _activeTab => _BusTab.values[_tabs.index];

  /// Ticking and submitting need a complete, healthy answer for the range
  /// and the server switch (`submit_enabled`) turned on.
  bool _submitAllowed(BusAttendanceDay? day) =>
      day != null && day.canStage && !day.truncated;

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
      helpText: 'Select date (up to $kBusAttendanceMaxDays days)',
    );
    if (picked == null || !mounted) return;
    final next = busRangeAfterPick(
      from: _from,
      to: _to,
      picked: picked,
      pickedFrom: isFrom,
      today: today,
    );
    setState(() {
      _from = next.fromDay;
      _to = next.toDay;
      _selected.clear();
      _captured.clear();
      _localSubmitted.clear();
    });
  }

  String _dayLabel(BusAttendanceRow row) {
    final parsed = DateTime.tryParse(_rowYmd(row));
    if (parsed == null) return _rowYmd(row);
    return DateFormat('EEE, d MMM yyyy').format(parsed);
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
    if (row.unknown ||
        key == null ||
        _submitted(row) ||
        !_withinSubmitWindow(row)) {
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
    if (row.missing) return tab == _BusTab.missing;
    if (row.status != 'none') return tab == _BusTab.bus;
    return false;
  }

  List<BusAttendanceRow> _visible(List<BusAttendanceRow> labours, _BusTab tab) {
    final onTab = [
      for (final row in labours)
        if (_onTab(row, tab)) row,
    ];
    final q = _query.trim().toLowerCase();
    final matched = List<BusAttendanceRow>.of(
      q.isEmpty
          ? onTab
          : onTab.where(
              (row) =>
                  row.name.toLowerCase().contains(q) ||
                  row.empId.toLowerCase().contains(q),
            ),
    );
    if (tab == _BusTab.missing) {
      matched.sort((a, b) {
        final byDate = _rowYmd(a).compareTo(_rowYmd(b));
        if (byDate != 0) return byDate;
        return _labourName(a).compareTo(_labourName(b));
      });
      return matched;
    }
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
    final allowed = _submitAllowed(
      ref.read(busAttendanceRangeProvider(_range)).asData?.value,
    );
    setState(() {
      for (final entry in entries) {
        if (entry.employeeId == id) {
          _captured[key] = entry;
          if (allowed) _selected.add(key);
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
    if (day == null || !_submitAllowed(day)) return;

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
      for (final row in _people(day))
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
      for (final row in _people(day))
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
      bottomNavigationBar:
          _selected.isEmpty || !_submitAllowed(dayAsync.asData?.value)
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
          _RangeRow(
            fromLabel: DateFormat('d MMM yyyy').format(_from),
            toLabel: DateFormat('d MMM yyyy').format(_to),
            onFrom: () => _pickBound(true),
            onTo: () => _pickBound(false),
            onRefresh: _refresh,
          ),
          const SizedBox(height: 10),
          TmSearchField(
            hintText: 'Search name or file ID',
            onDebouncedChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: 8),
          _tabBar(dayAsync.asData?.value),
          Expanded(
              child: dayAsync.when(
            loading: () => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Loading bus data…',
                    textAlign: TextAlign.center,
                    style: TimesheetModuleTypography.caption().copyWith(
                      color: TimesheetModuleColors.warmMuted,
                    ),
                  ),
                ),
                const Expanded(
                  child: TimesheetLoadingState(
                    style: TimesheetLoadingStyle.list,
                  ),
                ),
              ],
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
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!day.submitEnabled)
                    const _BusNotice(
                      icon: Icons.visibility_outlined,
                      text: 'Viewing only — submit opens after site arrival '
                          'data',
                      color: Color(0xFF475569),
                      background: Color(0xFFF1F5F9),
                    ),
                  if (day.truncated)
                    const _BusNotice(
                      icon: Icons.warning_amber_rounded,
                      text: 'Showing partial data. Choose a shorter date '
                          'range to see everyone. Submit is off for this '
                          'range.',
                      color: Color(0xFFB45309),
                      background: Color(0xFFFEF3C7),
                    ),
                  _resultLine(day),
                  Expanded(
                    child: TabBarView(
                      controller: _tabs,
                      children: [
                        for (final tab in _BusTab.values) _list(day, tab),
                      ],
                    ),
                  ),
                ],
              );
            },
          )),
        ],
      ),
    );
  }

  List<BusAttendanceRow> _people(BusAttendanceDay? day) {
    if (day == null) return const [];
    return [...day.labours, ...day.notInTeam];
  }

  Widget _tabBar(BusAttendanceDay? day) {
    final labours = _people(day);
    final bus = labours.where((row) => _onTab(row, _BusTab.bus)).length;
    final missing = labours.where((row) => _onTab(row, _BusTab.missing)).length;
    final submitted =
        labours.where((row) => _onTab(row, _BusTab.submitted)).length;
    final active = _activeTab;
    final activeTone = _tabTone(active);
    return Stack(
      children: [
        Positioned.fill(
          child: Row(
            children: [
              for (final tab in _BusTab.values)
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _tabTone(tab).background,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(10),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        TabBar(
          controller: _tabs,
          indicatorSize: TabBarIndicatorSize.label,
          indicatorWeight: 3,
          indicator: UnderlineTabIndicator(
            borderSide: BorderSide(width: 3, color: activeTone.color),
            borderRadius: const BorderRadius.all(Radius.circular(3)),
          ),
          dividerColor: TimesheetModuleColors.glassBorder,
          dividerHeight: 1,
          labelPadding: const EdgeInsets.symmetric(horizontal: 2),
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          tabs: [
            _statusTab(
              label: 'Bus ($bus)',
              icon: PhosphorIcons.bus(),
              tone: _tabTone(_BusTab.bus),
              selected: active == _BusTab.bus,
            ),
            _statusTab(
              label: 'Missing ($missing)',
              icon: PhosphorIcons.warningCircle(),
              tone: _tabTone(_BusTab.missing),
              selected: active == _BusTab.missing,
            ),
            _statusTab(
              label: 'Submitted ($submitted)',
              icon: PhosphorIcons.checkCircle(),
              tone: _tabTone(_BusTab.submitted),
              selected: active == _BusTab.submitted,
            ),
          ],
        ),
      ],
    );
  }

  _TabTone _tabTone(_BusTab tab) {
    return switch (tab) {
      _BusTab.bus => const _TabTone(
          Color(0xFF16A34A),
          Color(0xFFDCFCE7),
        ),
      _BusTab.missing => const _TabTone(
          Color(0xFFDC2626),
          Color(0xFFFEE2E2),
        ),
      _BusTab.submitted => const _TabTone(
          Color(0xFF64748B),
          Color(0xFFF1F5F9),
        ),
    };
  }

  Widget _statusTab({
    required String label,
    required IconData icon,
    required _TabTone tone,
    required bool selected,
  }) {
    final color = selected
        ? tone.color
        : Color.lerp(TimesheetModuleColors.warmMuted, tone.color, 0.28)!;
    return Tab(
      height: 40,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.fade,
            style: TimesheetModuleTypography.caption().copyWith(
              color: color,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultLine(BusAttendanceDay day) {
    final visible = _visible(_people(day), _activeTab);
    final showSelect = _submitAllowed(day) &&
        _activeTab != _BusTab.submitted &&
        visible.any(_ready);
    if (!showSelect) return const SizedBox(height: 4);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: () => _selectAllReady(visible),
          style: TextButton.styleFrom(
            foregroundColor: TimesheetModuleColors.accent,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            'Select all ready',
            style: TimesheetModuleTypography.caption().copyWith(
              color: TimesheetModuleColors.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  String _emptyText(_BusTab tab) {
    if (_query.trim().isNotEmpty) return 'No matching labours';
    return switch (tab) {
      _BusTab.bus => 'No one on the bus for these dates',
      _BusTab.missing => 'No missing records',
      _BusTab.submitted => 'Nothing submitted for these dates',
    };
  }

  Widget _list(BusAttendanceDay day, _BusTab tab) {
    final visible = _visible(_people(day), tab);
    final allowed = _submitAllowed(day);

    return RefreshIndicator(
      color: TimesheetModuleColors.accent,
      onRefresh: _refresh,
      child: TmPaginatedListView(
        key: ValueKey(
          '${tab.name}|$_query|${_ymd(_from)}|${_ymd(_to)}|$_pageEpoch',
        ),
        itemCount: visible.length,
        pageSize: 20,
        padding: EdgeInsets.zero,
        physics: const AlwaysScrollableScrollPhysics(),
        header: visible.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: TimesheetEmptyState(message: _emptyText(tab)),
              )
            : null,
        countFooter: (shown, total) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
          child: Text(
            'Showing $shown of $total',
            textAlign: TextAlign.center,
            style: TimesheetModuleTypography.caption().copyWith(
              color: TimesheetModuleColors.warmMuted,
            ),
          ),
        ),
        itemBuilder: (context, index) {
          final row = visible[index];
          final showDate = tab == _BusTab.missing &&
              (index == 0 || _rowYmd(visible[index - 1]) != _rowYmd(row));
          if (!showDate) return _card(row, allowed);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DayHeader(label: _dayLabel(row)),
              _card(row, allowed),
            ],
          );
        },
      ),
    );
  }

  Widget _card(BusAttendanceRow row, bool canSubmit) {
    final key = _key(row);
    final submitted = _submitted(row);
    final ready = _ready(row);
    final showCamera = key != null &&
        !row.unknown &&
        !submitted &&
        _withinSubmitWindow(row) &&
        !row.isComplete &&
        row.status != 'missing_out' &&
        !_captured.containsKey(key);
    final action = submitted
        ? const _SubmittedChip()
        : ready
            ? const _LiveTick()
            : row.status == 'missing_out'
                ? const _WaitingOutChip()
                : showCamera
                    ? _BusCameraButton(onTap: () => _capture(row))
                    : null;
    final membership = row.unknown
        ? const _MembershipChip(label: 'Not in Odoo')
        : row.inTeam
            ? null
            : const _MembershipChip(label: 'Not in team');
    return TmTimesheetEntryRow(
      homeLight: true,
      dimmed: submitted,
      showBreak: false,
      startLabel: _clock(row.busIn),
      subtitle: row.empId,
      leading: canSubmit && ready && key != null
          ? Checkbox(
              value: _selected.contains(key),
              activeColor: TimesheetModuleColors.accent,
              visualDensity: VisualDensity.compact,
              onChanged: (value) => _toggle(key, value ?? false),
            )
          : null,
      trailing: membership == null && action == null
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (membership != null) membership,
                if (membership != null && action != null)
                  const SizedBox(height: 4),
                if (action != null) action,
              ],
            ),
      row: {
        'date': _rowYmd(row),
        'date_time_end': row.busOut,
        'employee': _displayName(row),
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

String _displayName(BusAttendanceRow row) {
  final name = row.name.trim();
  return name.isEmpty ? 'Unknown' : name;
}

String _labourName(BusAttendanceRow row) => _displayName(row);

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

class _RangeRow extends StatelessWidget {
  const _RangeRow({
    required this.fromLabel,
    required this.toLabel,
    required this.onFrom,
    required this.onTo,
    required this.onRefresh,
  });

  final String fromLabel;
  final String toLabel;
  final VoidCallback onFrom;
  final VoidCallback onTo;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 2, 6),
      decoration: BoxDecoration(
        color: TimesheetModuleColors.glassSurface,
        borderRadius: BorderRadius.circular(TimesheetModuleLayout.cardRadiusMd),
        border: Border.all(color: TimesheetModuleColors.glassBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: _DateBox(label: 'From', value: fromLabel, onTap: onFrom),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _DateBox(label: 'To', value: toLabel, onTap: onTo),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Refresh',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: () => onRefresh(),
            icon: Icon(
              PhosphorIcons.arrowClockwise(),
              size: 18,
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
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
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

class _BusNotice extends StatelessWidget {
  const _BusNotice({
    required this.icon,
    required this.text,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(TimesheetModuleLayout.cardRadiusMd),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TimesheetModuleTypography.caption().copyWith(
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
      child: Text(
        label,
        style: TimesheetModuleTypography.caption().copyWith(
          color: TimesheetModuleColors.warmMuted,
          fontWeight: FontWeight.w700,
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
    const tick = Color(0xFF16A34A);
    return Tooltip(
      message: 'On the bus',
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tick.withValues(alpha: 0.16),
        ),
        child: const SizedBox(
          width: 42,
          height: 42,
          child: Icon(Icons.check_circle_rounded, size: 32, color: tick),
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
    const inColor = Color(0xFF16A34A);
    const outColor = Color(0xFFC2410C);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text.rich(
        TextSpan(
          style: TimesheetModuleTypography.caption().copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
          children: const [
            TextSpan(text: 'In ✓', style: TextStyle(color: inColor)),
            TextSpan(text: '  ·  ', style: TextStyle(color: Color(0xFF9A8F7E))),
            TextSpan(text: 'waiting Out', style: TextStyle(color: outColor)),
          ],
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

class _MembershipChip extends StatelessWidget {
  const _MembershipChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: TimesheetModuleColors.accentTint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TimesheetModuleTypography.caption().copyWith(
          color: TimesheetModuleColors.ink,
          fontWeight: FontWeight.w700,
          fontSize: 10,
        ),
      ),
    );
  }
}
