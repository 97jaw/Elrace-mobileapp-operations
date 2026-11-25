import 'dart:async';

import 'package:el_race/core/site_management/face_recognition/profile_photo_face_db.dart';
import 'package:el_race/core/theme/timesheet_module_theme.dart';
import 'package:el_race/core/timesheet/models/labor_transfer_models.dart';
import 'package:el_race/core/timesheet/models/timesheet_models.dart';
import 'package:el_race/core/timesheet/models/timesheet_team_member.dart';
import 'package:el_race/core/timesheet/providers/labor_transfer_providers.dart';
import 'package:el_race/core/timesheet/providers/timesheet_data_providers.dart';
import 'package:el_race/core/timesheet/services/timesheet_approval_feature.dart';
import 'package:el_race/core/timesheet/providers/timesheet_shadow_pilot_provider.dart'
    show TimesheetShadowPilotFlag;
import 'package:el_race/core/timesheet/services/tm_project_location_notify_service.dart';
import 'package:el_race/core/timesheet/providers/timesheet_enrollment_status_provider.dart';
import 'package:el_race/core/timesheet/providers/timesheet_hr_scope_provider.dart';
import 'package:el_race/core/timesheet/routing/timesheet_route_names.dart';
import 'package:el_race/core/timesheet/providers/timesheet_acting_session_provider.dart';
import 'package:el_race/core/timesheet/services/timesheet_capture_session_store.dart';
import 'package:el_race/core/widgets/timesheet/timesheet_widgets.dart';
import 'package:el_race/ui/presentation/timesheet/foreman/fm_capture_actions.dart';
import 'package:el_race/ui/presentation/timesheet/foreman/fm_timesheet_capture_submit_screen.dart';
import 'package:el_race/ui/presentation/timesheet/models/timesheet_capture_session_entry.dart';
import 'package:el_race/ui/presentation/timesheet/timesheet_async_state.dart';
import 'package:el_race/ui/presentation/timesheet/timesheet_route_args.dart';
import 'package:el_race/ui/presentation/home_screen/repository/location_reop.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_timesheet_documents_list_screen.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_active_sites_sheet.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_foreman_site_location_card.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_site_location_dialog.dart';
import 'package:el_race/ui/presentation/timesheet/widgets/tm_team_members_sheet.dart';
import 'package:el_race/ui/widgets/contextual_glass_chrome_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Foreman home — warm parchment glass tokens.
abstract final class _FmHomeTheme {
  static const Color canvas = TimesheetModuleColors.warmGradientStart;
  static const Color card = TimesheetModuleColors.glassSurface;
  static const Color cardBorder = Color(0xFFE4DCCB);
  static const Color divider = Color(0xFFE0D6C4);
  static const Color ink = Color(0xFF2A2A2A);
  static const Color mutedSlate = Color(0xFF7A7062);
  static const Color mutedGray = Color(0xFF9A8F7E);
  static const Color orange = Color(0xFFF97316);
  static const Color iconBadge = TimesheetModuleColors.iconSurface;
  static const double cardRadius = 12;
}

class Fm1ForemanDashboard extends ConsumerStatefulWidget {
  const Fm1ForemanDashboard({super.key});

  @override
  ConsumerState<Fm1ForemanDashboard> createState() =>
      _Fm1ForemanDashboardState();
}

class _Fm1ForemanDashboardState extends ConsumerState<Fm1ForemanDashboard> {
  /// Your Team stays in the tree so it can be turned back on. Hidden for now.
  static const _showYourTeam = false;

  TmForemanSiteLocation? _siteLocation;
  bool _siteLocLoading = false;
  String? _siteLocProjectsKey;
  bool _submitInFlight = false;

  late final FmCaptureActions _captureActions = FmCaptureActions(
    ref: ref,
    context: context,
    readCaptureProject: () => _captureProject,
    resolveSiteLocation: _resolveSiteLocation,
    openSiteLocationPopup: _openSiteLocationPopup,
    resolveDefaultArgs: _resolveDefaultArgs,
    persistPending: _persistPending,
    readSubmitInFlight: () => _submitInFlight,
    writeSubmitInFlight: (value) => _submitInFlight = value,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.invalidate(laborTransferCountsProvider);
    });
  }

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
      debugPrint('Fm1ForemanDashboard._resolveSiteLocation: $e\n$st');
      if (mounted) setState(() => _siteLocLoading = false);
    }
  }

  void _openSiteLocationPopup() {
    final loc = _siteLocation ?? const TmForemanSiteLocation();
    unawaited(TmSiteLocationDialog.show(context, location: loc));
  }

  /// Capture / walk-up project: matched site only (within threshold).
  Project? get _captureProject => _siteLocation?.matched;

  @override
  Widget build(BuildContext context) {
    final bucketsAsync = ref.watch(timesheetProjectBucketsProvider);
    ref.listen<AsyncValue<TimesheetProjectBuckets>>(
      timesheetProjectBucketsProvider,
      (prev, next) {
        next.whenData((buckets) {
          unawaited(_resolveSiteLocation(buckets.inProgress));
        });
      },
    );
    // First paint (listen does not fire for the current value).
    final initialBuckets = bucketsAsync.asData?.value;
    if (initialBuckets != null) {
      final key = initialBuckets.inProgress.map((p) => p.id).join(',');
      if (key != _siteLocProjectsKey && !_siteLocLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(_resolveSiteLocation(initialBuckets.inProgress));
        });
      }
    }
    final laborsAsync = ref.watch(timesheetForemanLaborsProvider);
    final pendingCaptures =
        ref.watch(timesheetPendingCaptureProvider).maybeWhen(
              data: (value) => value,
              orElse: () => const <TimesheetCaptureSessionEntry>[],
            );
    ref.watch(timesheetForemanEnrollmentMapProvider);

    if (ProfilePhotoMatchTest.enabled) {
      final team = laborsAsync.value;
      // No-op when the team is unchanged; builds missing faces in background.
      if (team != null && team.isNotEmpty) {
        scheduleMicrotask(() => ProfilePhotoFaceDb.instance.setTeam(team));
      }
    }

    final laborCount = laborsAsync.maybeWhen(
      data: (list) => list.length,
      orElse: () => 0,
    );
    final labors = laborsAsync.maybeWhen(
      data: (list) => list,
      orElse: () => const <TimesheetTeamMember>[],
    );

    final pdfEnabled =
        ref.watch(timesheetApprovalEnabledProvider).asData?.value == true;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: _FmHomeTheme.canvas,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: TimesheetModuleColors.warmGradientEnd,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: TimesheetModuleColors.warmGradientEnd,
        bottomNavigationBar: TmBottomNavBar(
          homeLight: true,
          fabIcon: PhosphorIcons.users(),
          items: [
            TmBottomNavItem(label: 'Home', icon: PhosphorIcons.house()),
            if (pdfEnabled)
              TmBottomNavItem(
                label: 'PDF',
                icon: PhosphorIcons.filePdf(),
                color: _FmHomeTheme.orange,
              ),
          ],
          currentIndex: 0,
          onItemTap: (index) {
            if (index == 1) {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TmTimesheetDocumentsListScreen(),
                ),
              );
            }
          },
          onFabTap: () => unawaited(_openYourTeam()),
        ),
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: TimesheetModuleColors.warmGradient,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _FmHomeHeader(),
              // Fm1 uses its own header (not TmScaffold), so the acting banner
              // must be inserted here. Renders nothing for a real foreman login.
              const TmActingBanner(),
              Expanded(
                child: SafeArea(
                  top: false,
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: TimesheetModuleLayout.screenPaddingH,
                      vertical: 12,
                    ),
                    child: bucketsAsync.when(
                      loading: () => const Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: _FmHomeTheme.orange,
                          ),
                        ),
                      ),
                      error: (_, __) => TimesheetErrorState(
                        message: 'Could not load projects',
                        warm: true,
                        onRetry: () =>
                            ref.invalidate(timesheetProjectBucketsProvider),
                      ),
                      data: (buckets) {
                        final activeCount = buckets.inProgress.length;
                        if (activeCount == 0 && laborCount == 0) {
                          return const Center(
                            child: Text(
                              'No projects assigned',
                              style: TextStyle(
                                color: _FmHomeTheme.mutedGray,
                                fontSize: 14,
                              ),
                            ),
                          );
                        }

                        final content = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _HomeStatCard(
                                      value: '$activeCount',
                                      label: 'Active Sites',
                                      icon: PhosphorIcons.briefcase(),
                                      onTap: () => TmActiveSitesSheet.show(
                                        context,
                                        projects: buckets.inProgress,
                                        onReload: () =>
                                            TmProjectLocationNotifyService
                                                .reloadInProgressProjects(ref),
                                        onNotify: (project) =>
                                            TmProjectLocationNotifyService
                                                .notifyStaff(
                                          client: ref.read(
                                            timesheetApiClientProvider,
                                          ),
                                          project: project,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(
                                    width: TimesheetModuleLayout.cardSpacing,
                                  ),
                                  Expanded(
                                    child: TmForemanSiteLocationCard(
                                      location: _siteLocation,
                                      loading: _siteLocLoading,
                                      onReload: () => unawaited(
                                        _resolveSiteLocation(
                                          buckets.inProgress,
                                          force: true,
                                        ),
                                      ),
                                      onOpen: _openSiteLocationPopup,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_showYourTeam) ...[
                              const SizedBox(
                                height: TimesheetModuleLayout.sectionGap,
                              ),
                              _YourTeamBox(
                                laborCount: laborCount,
                                labors: labors,
                                onTap: () => _showLabors(buckets),
                              ),
                            ],
                            const SizedBox(
                              height: TimesheetModuleLayout.sectionGap,
                            ),
                            _HomeEntryCard(
                              title: 'Labor transfer',
                              subtitle: 'Request or approve team moves',
                              icon: PhosphorIcons.arrowsLeftRight(),
                              badgeCount: ref
                                      .watch(laborTransferCountsProvider)
                                      .asData
                                      ?.value
                                      .toApprove ??
                                  0,
                              onTap: () => Navigator.of(context).pushNamed(
                                TimesheetRouteNames.laborTransferList,
                                arguments: LtListAudience.foreman,
                              ),
                            ),
                            const SizedBox(
                              height: TimesheetModuleLayout.sectionGap,
                            ),
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _HomeShortcutCard(
                                      title: 'Attendance',
                                      subtitle: 'Team bus in/out',
                                      icon: PhosphorIcons.bus(),
                                      gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFF16A34A),
                                          Color(0xFF4ADE80),
                                        ],
                                      ),
                                      onTap: () =>
                                          Navigator.of(context).pushNamed(
                                        TimesheetRouteNames
                                            .foremanBusAttendance,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(
                                    width: TimesheetModuleLayout.cardSpacing,
                                  ),
                                  Expanded(
                                    child: _HomeShortcutCard(
                                      title: 'My Timesheets',
                                      subtitle: 'Submitted timesheets',
                                      icon: PhosphorIcons.listBullets(),
                                      gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFF94A3B8),
                                          Color(0xFF93C5FD),
                                        ],
                                      ),
                                      onTap: () =>
                                          Navigator.of(context).pushNamed(
                                        TimesheetRouteNames.foremanMyTimesheets,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(
                              height: TimesheetModuleLayout.sectionGap,
                            ),
                            _HomeActionButton(
                              label: 'Print Timesheet',
                              icon: Icons.print_rounded,
                              onPressed: () => Navigator.of(context).pushNamed(
                                TimesheetRouteNames.foremanTimesheetRecords,
                              ),
                            ),
                            const Spacer(),
                            if (pendingCaptures.isNotEmpty)
                              const SizedBox(height: 72),
                          ],
                        );

                        if (pendingCaptures.isEmpty) return content;
                        return Stack(
                          children: [
                            content,
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 12,
                              child: _FloatingSubmitButton(
                                count: pendingCaptures.length,
                                onPressed: () => _submitFromStore(
                                  buckets,
                                  pendingCaptures,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Pulls the foreman's current x_labor_ids from the server so HR changes show
  /// up without signing out.
  Future<List<TimesheetTeamMember>> _reloadLabors() {
    ref.read(timesheetApiClientProvider).clearCache();
    ref.invalidate(timesheetHrScopeProvider);
    return ref.refresh(timesheetForemanLaborsProvider.future);
  }

  Future<void> _openYourTeam() async {
    TimesheetProjectBuckets? buckets =
        ref.read(timesheetProjectBucketsProvider).asData?.value;
    if (buckets == null) {
      try {
        buckets = await ref.read(timesheetProjectBucketsProvider.future);
      } catch (_) {
        buckets = null;
      }
    }
    if (!mounted) return;
    if (buckets == null || buckets.inProgress.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No active sites available')),
      );
      return;
    }
    await _showLabors(buckets);
  }

  Future<void> _showLabors(TimesheetProjectBuckets buckets) async {
    final members = ref.read(timesheetForemanLaborsProvider).maybeWhen(
          data: (value) => value,
          orElse: () => <TimesheetTeamMember>[],
        );
    final enrollment =
        ref.read(timesheetForemanEnrollmentMapProvider).maybeWhen(
              data: (value) => value,
              orElse: () => const <int, bool>{},
            );

    final pending = ref.read(timesheetPendingCaptureProvider).maybeWhen(
          data: (value) => value,
          orElse: () => const <TimesheetCaptureSessionEntry>[],
        );
    final defaultArgs = await _resolveDefaultArgs(buckets);
    if (!mounted) return;

    await TmTeamMembersSheet.show(
      context,
      title: 'Your Team',
      members: members,
      enrollmentByEmployeeId: enrollment,
      watchForemanEnrollment: true,
      initialCaptures: pending,
      onEnroll: (member) => _openEnroll(member),
      onCaptureAttendance: (member, alreadyCapturedIds) =>
          _captureForMember(buckets, member, alreadyCapturedIds),
      onWalkUpCapture: (alreadyCapturedIds, {onSessionCapturesChanged}) =>
          _captureWalkUp(
        buckets,
        members,
        alreadyCapturedIds,
        onSessionCapturesChanged: onSessionCapturesChanged,
      ),
      onPendingChanged: (captures) => _persistPending(defaultArgs, captures),
      onSubmitCaptures: (captures) => _submitCaptures(buckets, captures),
      onReload: _reloadLabors,
    );

    if (mounted) {
      ref.invalidate(timesheetForemanEnrollmentMapProvider);
      ref.invalidate(timesheetPendingCaptureProvider);
    }
  }

  Future<Task> _resolveCaptureTask(String projectId) {
    return _captureActions.resolveCaptureTask(projectId);
  }

  Future<TimesheetProjectDayArgs?> _resolveDefaultArgs(
    TimesheetProjectBuckets buckets,
  ) async {
    final project = _captureProject;
    if (project == null) return null;
    try {
      final task = await _resolveCaptureTask(project.id);
      final today = DateTime.now();
      return TimesheetProjectDayArgs(
        projectId: project.id,
        projectName: project.name,
        taskId: task.id,
        taskName: task.name,
        date: DateTime(today.year, today.month, today.day),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _persistPending(
    TimesheetProjectDayArgs? args,
    List<TimesheetCaptureSessionEntry> captures,
  ) async {
    if (captures.isEmpty) {
      await TimesheetCaptureSessionStore.clear();
    } else if (args != null) {
      await TimesheetCaptureSessionStore.save(args: args, captures: captures);
    }
    ref.invalidate(timesheetPendingCaptureProvider);
  }

  Future<void> _submitFromStore(
    TimesheetProjectBuckets buckets,
    List<TimesheetCaptureSessionEntry> captures,
  ) async {
    await _submitCaptures(buckets, captures);
  }

  Future<void> _openEnroll(TimesheetTeamMember member) async {
    // Camera opens while acting; the enroll upload is blocked at submit time.
    // Employee is already known from the team list — skip the file-ID step and
    // go straight to pose capture.
    await Navigator.of(context).pushNamed(
      TimesheetRouteNames.faceEnrollCapture,
      arguments: TimesheetFaceEnrollCaptureArgs(
        projectId: '',
        employee: member.toOdooEmployee(),
      ),
    );
    if (mounted) {
      ref.invalidate(timesheetForemanEnrollmentMapProvider);
    }
  }

  Future<Project?> _requireCaptureProject(TimesheetProjectBuckets buckets) {
    return _captureActions.requireCaptureProject(buckets);
  }

  Future<List<TimesheetCaptureSessionEntry>> _captureForMember(
    TimesheetProjectBuckets buckets,
    TimesheetTeamMember member,
    Set<int> alreadyCapturedIds,
  ) {
    return _captureActions.captureForMember(
      buckets,
      member,
      alreadyCapturedIds,
    );
  }

  /// Walk-up: camera for the GPS-resolved in-threshold site (not first list).
  Future<List<TimesheetCaptureSessionEntry>> _captureWalkUp(
    TimesheetProjectBuckets buckets,
    List<TimesheetTeamMember> members,
    Set<int> alreadyCapturedIds, {
    void Function(List<TimesheetCaptureSessionEntry> sessionCaptures)?
        onSessionCapturesChanged,
  }) async {
    final project = await _requireCaptureProject(buckets);
    if (project == null) return const [];
    debugPrint(
      'WalkUp: opening camera for resolved site '
      'project=${project.id} (${project.name})',
    );
    try {
      final task = await _resolveCaptureTask(project.id);
      if (!mounted) return const [];
      final today = DateTime.now();
      final result = await FmTimesheetCaptureSubmitScreen.pushOnce<
          List<TimesheetCaptureSessionEntry>>(
        context,
        FmTimesheetCaptureSubmitScreen(
          returnCaptures: true,
          walkUpMode: true,
          alreadyCapturedEmployeeIds: alreadyCapturedIds,
          onSessionCapturesChanged: onSessionCapturesChanged,
          teamEmployeeIds: {for (final m in members) m.employeeId},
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
      debugPrint('Fm1ForemanDashboard._captureWalkUp: $error\n$stack');
      if (mounted) {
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

  Future<bool> _submitCaptures(
    TimesheetProjectBuckets buckets,
    List<TimesheetCaptureSessionEntry> captures,
  ) {
    return _captureActions.submitCaptures(buckets, captures);
  }
}

class _FmHomeHeader extends ConsumerWidget {
  const _FmHomeHeader();

  void _onBack(BuildContext context, WidgetRef ref) {
    // Leaving Timesheet for app Home closes any acting-as-foreman session.
    // PopScope on TimesheetModuleHomeScreen also clears it; this covers the
    // case where the user expects the feature to end the moment they tap back.
    ref.read(tmActingSessionProvider.notifier).exit();
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canPop = Navigator.of(context).canPop();
    return DecoratedBox(
      decoration: const BoxDecoration(color: Colors.transparent),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ContextualGlassChromeHeader(
            onLightSurface: true,
            scrimColor: _FmHomeTheme.canvas,
            scrimTopOpacity: 0.28,
            logoOpacity: 1,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              TimesheetModuleLayout.screenPaddingH,
              4,
              TimesheetModuleLayout.screenPaddingH,
              14,
            ),
            child: Row(
              children: [
                if (canPop) ...[
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    onPressed: () => _onBack(context, ref),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                      color: _FmHomeTheme.ink,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: ShaderMask(
                    shaderCallback: (bounds) => TimesheetModuleColors
                        .warmButtonGradient
                        .createShader(bounds),
                    blendMode: BlendMode.srcIn,
                    child: const Text(
                      'Timesheet Dashboard',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: TimesheetShadowPilotFlag.active,
                  builder: (context, pilot, _) {
                    if (!pilot) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _FmHomeTheme.orange.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _FmHomeTheme.orange),
                        ),
                        child: const Text(
                          'PILOT',
                          style: TextStyle(
                            color: _FmHomeTheme.orange,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const Divider(
            height: 1,
            thickness: 1,
            color: _FmHomeTheme.divider,
          ),
        ],
      ),
    );
  }
}

/// Persistent home-screen submit button for captured-but-unsubmitted labors.
class _FloatingSubmitButton extends StatelessWidget {
  const _FloatingSubmitButton({
    required this.count,
    required this.onPressed,
  });

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(25),
        onTap: onPressed,
        child: Ink(
          height: 52,
          decoration: BoxDecoration(
            gradient: TimesheetModuleColors.warmButtonGradient,
            borderRadius: BorderRadius.circular(25),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$count',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Submit timesheet',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              Icon(
                PhosphorIcons.paperPlaneTilt(PhosphorIconsStyle.fill),
                color: Colors.white,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeActionButton extends StatelessWidget {
  const _HomeActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Ink(
          decoration: BoxDecoration(
            gradient: TimesheetModuleColors.warmButtonGradient,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 16, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeStatCard extends StatelessWidget {
  const _HomeStatCard({
    required this.value,
    required this.label,
    required this.icon,
    this.onTap,
  });

  final String value;
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(_FmHomeTheme.cardRadius),
        child: Ink(
          decoration: BoxDecoration(
            color: _FmHomeTheme.card,
            borderRadius: BorderRadius.circular(_FmHomeTheme.cardRadius),
            border: Border.all(color: _FmHomeTheme.cardBorder),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 118),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _FmHomeTheme.iconBadge,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _FmHomeTheme.cardBorder),
                    ),
                    child: Icon(
                      icon,
                      size: 22,
                      color: _FmHomeTheme.orange,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  value,
                  style: const TextStyle(
                    color: _FmHomeTheme.orange,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label.toUpperCase(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _FmHomeTheme.ink,
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Half-width home box. Same footprint as [_HomeStatCard]: radius 12,
/// minimum height 118, icon badge on top and the label underneath.
class _HomeShortcutCard extends StatelessWidget {
  const _HomeShortcutCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradient,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Gradient gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(_FmHomeTheme.cardRadius),
        child: Ink(
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(_FmHomeTheme.cardRadius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 118),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(icon, size: 22, color: Colors.white),
                  ),
                ),
                const Spacer(),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeEntryCard extends StatelessWidget {
  const _HomeEntryCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.badgeCount = 0,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(_FmHomeTheme.cardRadius),
        child: Ink(
          decoration: BoxDecoration(
            color: _FmHomeTheme.card,
            borderRadius: BorderRadius.circular(_FmHomeTheme.cardRadius),
            border: Border.all(color: _FmHomeTheme.cardBorder),
          ),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: _FmHomeTheme.iconBadge,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _FmHomeTheme.cardBorder),
                ),
                child: Icon(icon, size: 26, color: _FmHomeTheme.orange),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _FmHomeTheme.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: _FmHomeTheme.mutedSlate,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              if (badgeCount > 0) ...[
                Container(
                  constraints:
                      const BoxConstraints(minWidth: 20, minHeight: 20),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: const BoxDecoration(
                    color: TimesheetModuleColors.danger,
                    borderRadius: BorderRadius.all(Radius.circular(999)),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    badgeCount > 99 ? '99+' : '$badgeCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              const Icon(
                Icons.chevron_right_rounded,
                color: _FmHomeTheme.mutedSlate,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _YourTeamBox extends StatelessWidget {
  const _YourTeamBox({
    required this.laborCount,
    required this.labors,
    required this.onTap,
  });

  final int laborCount;
  final List<TimesheetTeamMember> labors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final preview = labors.take(5).toList();
    final labels = preview
        .map((m) => m.name.trim().isEmpty ? '?' : m.name.trim())
        .toList();
    final images = preview.map((m) => m.imageUrl).toList();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(_FmHomeTheme.cardRadius),
        child: Ink(
          decoration: BoxDecoration(
            color: _FmHomeTheme.card,
            borderRadius: BorderRadius.circular(_FmHomeTheme.cardRadius),
            border: Border.all(color: _FmHomeTheme.cardBorder),
          ),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: _FmHomeTheme.iconBadge,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _FmHomeTheme.cardBorder),
                ),
                child: Icon(
                  PhosphorIcons.usersThree(),
                  size: 26,
                  color: _FmHomeTheme.orange,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Your Team',
                      style: TextStyle(
                        color: _FmHomeTheme.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$laborCount labors',
                      style: const TextStyle(
                        color: _FmHomeTheme.orange,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              if (preview.isNotEmpty)
                TmAvatarStack(
                  labels: labels,
                  imageUrls: images,
                  maxVisible: 5,
                  size: 36,
                )
              else
                const Icon(
                  Icons.chevron_right_rounded,
                  color: _FmHomeTheme.mutedSlate,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
