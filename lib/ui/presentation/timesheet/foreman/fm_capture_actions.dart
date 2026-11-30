import 'dart:async';

import 'package:el_race/core/timesheet/models/timesheet_models.dart';
import 'package:el_race/core/timesheet/models/timesheet_submit_request.dart';
import 'package:el_race/core/timesheet/models/timesheet_team_member.dart';
import 'package:el_race/core/timesheet/providers/timesheet_acting_session_provider.dart';
import 'package:el_race/core/timesheet/providers/timesheet_data_providers.dart';
import 'package:el_race/core/timesheet/services/capture_queue_service.dart';
import 'package:el_race/core/timesheet/services/timesheet_acting_guard.dart';
import 'package:el_race/core/timesheet/services/timesheet_capture_session_store.dart';
import 'package:el_race/core/timesheet/services/tm_project_location_notify_service.dart';
import 'package:el_race/core/timesheet/timesheet_defaults.dart';
import 'package:el_race/ui/presentation/timesheet/foreman/fm_timesheet_capture_submit_screen.dart';
import 'package:el_race/ui/presentation/timesheet/models/timesheet_capture_session_entry.dart';
import 'package:el_race/ui/presentation/timesheet/timesheet_route_args.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/face_recognition/tm_timesheet_capture_confirm_sheet.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_submit_geofence_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Capture and submit flow used by the foreman home.
///
/// Takes the screen's [WidgetRef] and [BuildContext]. Site location and the
/// pending-capture store stay on the dashboard and are passed in, so the home
/// screen keeps the same behaviour.
class FmCaptureActions {
  FmCaptureActions({
    required this.ref,
    required this.context,
    required Project? Function() readCaptureProject,
    required Future<void> Function(List<Project> inProgress, {bool force})
        resolveSiteLocation,
    required void Function() openSiteLocationPopup,
    required Future<TimesheetProjectDayArgs?> Function(
      TimesheetProjectBuckets buckets,
    ) resolveDefaultArgs,
    required Future<void> Function(
      TimesheetProjectDayArgs? args,
      List<TimesheetCaptureSessionEntry> captures,
    ) persistPending,
    required bool Function() readSubmitInFlight,
    required void Function(bool value) writeSubmitInFlight,
  })  : _readCaptureProject = readCaptureProject,
        _resolveSiteLocation = resolveSiteLocation,
        _openSiteLocationPopup = openSiteLocationPopup,
        _resolveDefaultArgs = resolveDefaultArgs,
        _persistPending = persistPending,
        _readSubmitInFlight = readSubmitInFlight,
        _writeSubmitInFlight = writeSubmitInFlight;

  final WidgetRef ref;
  final BuildContext context;

  final Project? Function() _readCaptureProject;
  final Future<void> Function(List<Project> inProgress, {bool force})
      _resolveSiteLocation;
  final void Function() _openSiteLocationPopup;
  final Future<TimesheetProjectDayArgs?> Function(
    TimesheetProjectBuckets buckets,
  ) _resolveDefaultArgs;
  final Future<void> Function(
    TimesheetProjectDayArgs? args,
    List<TimesheetCaptureSessionEntry> captures,
  ) _persistPending;
  final bool Function() _readSubmitInFlight;
  final void Function(bool value) _writeSubmitInFlight;

  /// Project chosen from the list when the location gate is off and no site
  /// is resolved. Kept for later captures and for submit on this screen.
  Project? _manualProject;

  Project? get _captureProject => _readCaptureProject();

  /// Located site, or the project picked while the location gate is off.
  Project? get projectForSubmit => _captureProject ?? _manualProject;

  bool get _submitInFlight => _readSubmitInFlight();

  set _submitInFlight(bool value) => _writeSubmitInFlight(value);

  /// Resolves the capture task without going through the autoDispose
  /// [timesheetMaintenanceTaskProvider], which can be disposed mid-await when
  /// a session refresh rebuilds dependents (camera then never opens).
  ///
  /// Real foreman login still requires a real Odoo task id. While a PM is
  /// acting as a foreman, capture is browse-only (submit is blocked), so we
  /// open the camera with a stub task when none is configured on the site.
  Future<Task> resolveCaptureTask(String projectId) async {
    final acting = ref.read(tmActingSessionProvider);
    final profile = ref.read(timesheetLoginProfileProvider);
    final client = ref.read(timesheetApiClientProvider);
    final env = await client.getTimesheetTaskForProject(
      projectId,
      displayName: acting?.foremanName ?? profile.displayName,
      odooUserId: acting?.odooUserId,
      preferLoginUser: acting == null,
    );
    final task = env.data;
    if (task != null && TimesheetDefaults.isOdooIntegerId(task.id)) {
      return task;
    }

    if (acting != null) {
      // Prefer any real task on the project so the preview looks correct;
      // otherwise a non-numeric stub — submit is already blocked while acting.
      try {
        final tasksEnv = await client.getProjectTasks(projectId: projectId);
        for (final candidate in tasksEnv.data ?? const <Task>[]) {
          if (TimesheetDefaults.isOdooIntegerId(candidate.id)) {
            return candidate;
          }
        }
      } catch (_) {
        // Fall through to stub.
      }
      return Task(
        id: 'acting-preview',
        projectId: projectId,
        name: TimesheetDefaults.maintenanceTaskName,
        description: 'Preview only — needs a real foreman login to submit',
        plannedStart: null,
        plannedEnd: null,
        status: 'IN_PROGRESS',
        percentComplete: 0,
        assignedForemanId: acting.foremanEmployeeId.toString(),
        workerIds: const [],
      );
    }

    throw Exception(env.error ?? 'Foreman or maintenance task not found');
  }

  /// Ensures a site is resolved within threshold; otherwise shows the map
  /// popup and returns null (camera must not open).
  ///
  /// When `capture_location_required` is false, a missing site opens the
  /// in-progress project list instead of the map. A missing key keeps the gate.
  Future<Project?> requireCaptureProject(
    TimesheetProjectBuckets buckets,
  ) async {
    if (buckets.inProgress.isEmpty) {
      if (!context.mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No active sites available')),
      );
      return null;
    }
    final locationRequired = await ref
        .read(timesheetApiClientProvider)
        .fetchCaptureLocationRequired();
    if (!context.mounted) return null;
    if (!locationRequired) {
      final located = _captureProject;
      if (located != null) return located;
      final remembered = _manualProject;
      if (remembered != null &&
          buckets.inProgress.any((project) => project.id == remembered.id)) {
        return remembered;
      }
      final picked = await tmPickTimesheetProject(
        context,
        projects: buckets.inProgress,
        selectedId: remembered?.id,
      );
      if (picked == null) return null;
      _manualProject = picked;
      return picked;
    }
    var project = _captureProject;
    if (project == null) {
      await _resolveSiteLocation(buckets.inProgress, force: true);
      project = _captureProject;
    }
    if (project != null) return project;
    if (!context.mounted) return null;
    _openSiteLocationPopup();
    return null;
  }

  /// Opens the camera to capture a single labor and returns the captured
  /// entries so the Your Team sheet can accumulate them.
  Future<List<TimesheetCaptureSessionEntry>> captureForMember(
    TimesheetProjectBuckets buckets,
    TimesheetTeamMember member,
    Set<int> alreadyCapturedIds,
  ) async {
    final project = await requireCaptureProject(buckets);
    if (project == null) return const [];

    try {
      final task = await resolveCaptureTask(project.id);
      if (!context.mounted) return const [];
      final today = DateTime.now();
      final result = await FmTimesheetCaptureSubmitScreen.pushOnce<
          List<TimesheetCaptureSessionEntry>>(
        context,
        FmTimesheetCaptureSubmitScreen(
          returnCaptures: true,
          expectedEmployeeId: member.employeeId,
          expectedEmployeeName: member.name,
          alreadyCapturedEmployeeIds: alreadyCapturedIds,
          args: TimesheetProjectDayArgs(
            projectId: project.id,
            projectName: project.name,
            taskId: task.id,
            taskName: task.name,
            date: DateTime(today.year, today.month, today.day),
          ),
        ),
      );
      return result ?? const [];
    } catch (error, stack) {
      debugPrint('Fm1ForemanDashboard._captureForMember: $error\n$stack');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.toString().contains('task')
                  ? 'Could not open camera: no timesheet task on this site for the foreman.'
                  : 'Could not open timesheet capture',
            ),
          ),
        );
      }
      return const [];
    }
  }

  /// Confirm + submit accumulated captures. Returns true on success.
  Future<bool> submitCaptures(
    TimesheetProjectBuckets buckets,
    List<TimesheetCaptureSessionEntry> captures,
  ) async {
    if (TimesheetActingGuard.blockWrite(
      context,
      ref,
      action: 'Submitting attendance',
    )) {
      return false;
    }
    if (captures.isEmpty) return false;

    final projects = buckets.inProgress;
    if (projects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No active sites available')),
      );
      return false;
    }

    // Mutable working copy so the confirm sheet can drop captured labors, with
    // removals persisted live so the floating submit counter updates too.
    final working = List.of(captures);
    final pendingArgs = await _resolveDefaultArgs(buckets);
    if (!context.mounted) return false;

    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    var start = DateTime(day.year, day.month, day.day, today.hour, today.minute)
        .subtract(const Duration(hours: 9));
    var end = DateTime(day.year, day.month, day.day, today.hour, today.minute);
    var breakHours = 1;
    Project? selectedProject =
        _captureProject ?? _manualProject ?? projects.first;

    final confirmed = await TmTimesheetCaptureConfirmSheet.show(
      context,
      captures: List.unmodifiable(working),
      startDateTime: start,
      endDateTime: end,
      breakHours: breakHours,
      onStartChanged: (v) => start = v,
      onEndChanged: (v) => end = v,
      onBreakChanged: (v) => breakHours = v,
      projects: projects,
      initialProject: selectedProject,
      onProjectChanged: (project) => selectedProject = project,
      onRemoveCapture: (entry) {
        working.remove(entry);
        unawaited(_persistPending(pendingArgs, List.of(working)));
      },
      onReloadProjects: () =>
          TmProjectLocationNotifyService.reloadInProgressProjects(ref),
      onNotifyMissingLocation: (project) =>
          TmProjectLocationNotifyService.notifyStaff(
        client: ref.read(timesheetApiClientProvider),
        project: project,
      ),
    );
    if (!confirmed || !context.mounted) return false;
    if (working.isEmpty) return false;
    await PendingCaptureWrites.flush();
    if (!context.mounted) return false;

    var submitProjectId = selectedProject?.id ?? projects.first.id;
    String submitTaskId;
    try {
      final task = await resolveCaptureTask(submitProjectId);
      submitTaskId = task.id;
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not resolve task for selected project'),
          ),
        );
      }
      return false;
    }

    if (_submitInFlight) return false;
    _submitInFlight = true;
    try {
      final client = ref.read(timesheetApiClientProvider);
      Future<TimesheetSubmitResult> doSubmit() {
        final ids = working.map((e) => e.employeeId).toList(growable: false);
        final names = working.map((e) => e.employee.name).join(', ');
        final coords = working
            .map(
              (e) => TimesheetSubmitCoord(
                employeeId: e.employeeId,
                lat: e.draft.lat,
                lon: e.draft.lon,
              ),
            )
            .toList(growable: false);
        return client.submitTimesheet(
          TimesheetSubmitRequest(
            projectId: submitProjectId,
            taskId: submitTaskId,
            employeeIds: ids,
            employeeName: names,
            date: day,
            dateTime: start,
            dateTimeEnd: end,
            breakTimeHours: breakHours,
            coords: coords,
            faceAudits: [
              for (final e in working)
                if (TimesheetSubmitFaceAudit.fromDraft(e.employeeId, e.draft)
                    case final audit?)
                  audit,
            ],
          ),
        );
      }

      if (!context.mounted) return false;
      // Location already enforced at camera open; submit shows result only.
      final success = await TmTimesheetSubmitDialog.run(
        context,
        projectName: selectedProject?.name,
        submit: doSubmit,
      );
      if (success) {
        await TimesheetCaptureSessionStore.clear();
        ref.invalidate(timesheetPendingCaptureProvider);
      }
      return success;
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Submission failed')),
        );
      }
      return false;
    } finally {
      _submitInFlight = false;
    }
  }
}
