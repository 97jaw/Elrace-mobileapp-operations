import 'package:el_race/core/utils/responsive_breakpoints.dart';
import 'dart:async';

import 'package:el_race/core/access/feature_access.dart';
import 'package:el_race/core/ui/device_ui_capability.dart';
import 'package:el_race/core/utils/shared_pref.dart';
import 'package:el_race/ui/presentation/my_projects/data/datasources/project_remote_datasource.dart';
import 'package:el_race/ui/presentation/my_projects/data/models/projects_dashboard_summary_model.dart';
import 'package:el_race/ui/presentation/my_projects/data/models/user_project_model.dart';
import 'package:el_race/ui/presentation/my_projects/data/models/user_projects_response.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/bloc/project_list_bloc.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/map/projects_portfolio_map_screen.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/screens/project_documents_hub_screen.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/screens/project_list_screen.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/widgets/agreements_panel_controller.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/widgets/projects_agreements_expandable_panel.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/utils/projects_dashboard_aggregator.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/utils/projects_list_pagination.dart';
import 'package:el_race/ui/presentation/my_projects/domain/entities/project_entity.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/utils/client_in_progress_grouper.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/theme/projects_dashboard_theme.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/widgets/client_in_progress_bar_chart.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/widgets/projects_glass_chrome.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/widgets/projects_metallic_kpi_row.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/models/projects_group_hub_filters.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/utils/projects_dashboard_access.dart';
import 'package:el_race/ui/presentation/elrace_ai/elrace_ai_assistant_screen.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/widgets/projects_group_hub_screen.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/models/projects_list_context.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/widgets/projects_section_frame.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/widgets/projects_toolbar_icons_row.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/widgets/projects_view_switch_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_translate/flutter_translate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:el_race/ui/presentation/my_projects/projects_module.dart';

class MyProject extends StatefulWidget {
  const MyProject({super.key});

  @override
  State<MyProject> createState() => _MyProjectState();
}

class _MyProjectState extends State<MyProject> {
  final AgreementsPanelController _agreementsPanelController =
      AgreementsPanelController();
  bool _agreementsBackdropVisible = false;

  /// Ignores a second tap during the push animation (not for the whole
  /// time a child screen is open, so hub → list still works).
  bool _routePushInFlight = false;

  void _runGuardedNavigate(VoidCallback navigate) {
    if (_routePushInFlight) return;
    _routePushInFlight = true;
    navigate();
    Future<void>.delayed(const Duration(milliseconds: 700), () {
      if (mounted) _routePushInFlight = false;
    });
  }

  bool _isLoading = false;
  bool _chartLoading = false;
  bool _showContent = false;
  String? _error;
  List<UserProjectModel> _projects = [];
  /// Portfolio project sample for map/status helpers + client sheet rows.
  List<ProjectEntity> _portfolioProjects = [];
  /// Server `clients/list` group_by=client buckets (authoritative bar counts).
  List<UserProjectModel> _clientBuckets = [];
  ProjectsDashboardSummaryModel? _dashboardSummary;
  ProjectsViewMode _viewMode = ProjectsViewMode.dashboard;
  int? _selectedYear;

  ProjectListBloc _buildProjectsBloc() {
    return ProjectsModule.createListBloc();
  }

  Future<void> _openGroupByHub() async {
    if (!mounted) return;
    _runGuardedNavigate(() {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (hubContext) => ProjectsGroupHubScreen(
            initialMode: ProjectsGroupByMode.projectManager,
            onHome: () => Navigator.of(hubContext).pop(),
            onItemTap: (item, mode, hubFilters) {
              final listContext = switch (mode) {
                ProjectsGroupByMode.projectManager =>
                  ProjectsListContext.projectManager,
                ProjectsGroupByMode.client => ProjectsListContext.client,
                ProjectsGroupByMode.city => ProjectsListContext.city,
              };
              final projectManagerId =
                  mode == ProjectsGroupByMode.projectManager && item.id > 0
                      ? item.id
                      : null;
              final partnerId = mode == ProjectsGroupByMode.client && item.id > 0
                  ? item.id
                  : null;
              final cityId = mode == ProjectsGroupByMode.city && item.id > 0
                  ? item.id
                  : null;
              final bucketName = item.id <= 0 ? item.name : null;
              _openGroupedProjectList(
                projectManagerId: projectManagerId,
                partnerId: partnerId,
                cityId: cityId,
                title: item.name,
                photoUrl: item.photoUrl,
                listContext: listContext,
                hubFilters: hubFilters,
                bucketName: bucketName,
              );
            },
          ),
        ),
      );
    });
  }

  void _openProjectDocumentsHub() {
    _runGuardedNavigate(() {
      ProjectDocumentsHubScreen.open(
        context,
        fromPortfolioHub: true,
      );
    });
  }

  void _openAiAssistant() {
    _runGuardedNavigate(() {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => const ProjectsAiAssistantScreen(),
        ),
      );
    });
  }

  void _openGroupedProjectList({
    int? partnerId,
    int? projectManagerId,
    int? cityId,
    required String title,
    String? photoUrl,
    required ProjectsListContext listContext,
    ProjectsGroupHubFilters? hubFilters,
    String? bucketName,
    String? initialKeyword,
  }) {
    // Nested from Group-by hub — do not share the dashboard tap lock, or a
    // quick hub item tap would be ignored while the hub push is still gated.
    final bloc = _buildProjectsBloc();
    final dashboardContext = context;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (listRouteContext) => BlocProvider.value(
          value: bloc,
          child: ProjectListScreen(
            bloc: bloc,
            partnerId: partnerId,
            projectManagerId: projectManagerId,
            cityId: cityId,
            partnerName: title,
            partnerPhoto: photoUrl ?? '',
            listContext: listContext,
            hubFilters: hubFilters,
            bucketName: bucketName,
            initialKeyword: initialKeyword,
            onHome: () {
              Navigator.of(listRouteContext).pop();
              Navigator.of(dashboardContext).pop();
            },
          ),
        ),
      ),
    );
  }

  Future<void> _openPortfolioMapScreen() async {
    if (!mounted) return;
    setState(() => _viewMode = ProjectsViewMode.maps);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => const ProjectsPortfolioMapScreen(),
      ),
    );
    if (mounted) {
      setState(() => _viewMode = ProjectsViewMode.dashboard);
    }
  }

  Map<String, dynamic>? get _widgetRecordMap {
    final data = SharedPref.getLoginData().result?.data?.defaultWidgets?.data;
    return data?.myProjectsWidget?.recordMap;
  }

  /// Agreements from `clients/list` — domain is applied server-side from the
  /// auth token (v2 portfolio: management sees all; staff sees project access).
  List<UserProjectModel> get _domainAgreements => _projects;

  ProjectsDashboardBoxStats get _boxStats =>
      ProjectsDashboardAggregator.resolveBoxStats(
        agreements: _domainAgreements,
        domainProjects: _portfolioProjects,
        summary: _dashboardSummary,
        widgetRecordMap: _widgetRecordMap,
      );

  List<int> get _availableYears {
    final years = <int>{DateTime.now().year};
    for (final p in _portfolioProjects) {
      final y = _projectYear(p);
      if (y != null) years.add(y);
    }
    final list = years.toList()..sort((a, b) => b.compareTo(a));
    return list;
  }

  int? _projectYear(ProjectEntity p) {
    for (final raw in [p.dateStart, p.date]) {
      if (raw.isEmpty) continue;
      final d = DateTime.tryParse(raw);
      if (d != null) return d.year;
    }
    return null;
  }

  List<ClientInProgressBarData> get _clientBars =>
      ClientInProgressGrouper.fromClientBuckets(
        _clientBuckets,
        projectsForSheets: _portfolioProjects,
      );

  void _openAgreement(UserProjectModel project) {
    final bloc = _buildProjectsBloc();
    final agreementId = project.agreementId ?? project.projectId;
    final name = (project.agreementName?.trim().isNotEmpty == true)
        ? project.agreementName!.trim()
        : project.projectName;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: ProjectListScreen(
            bloc: bloc,
            agreementId: agreementId,
            partnerName: name,
            partnerPhoto: project.photoUrl ?? '',
            agreementNo: project.agreementNo,
            listContext: ProjectsListContext.agreement,
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = true;
      _chartLoading = true;
      _showContent = false;
      _error = null;
    });

    final ds = ProjectsModule.remote;

    try {
      final clientsFuture = ds.fetchClientsList(groupBy: 'agreement');
      final clientBarsFuture = ds.fetchClientsList(
        groupBy: 'client',
        year: _selectedYear,
      );
      final summaryFuture = ds.fetchProjectsDashboardSummary();

      final UserProjectsResponse response = await clientsFuture;
      ProjectsDashboardSummaryModel? summary;
      try {
        summary = await summaryFuture;
      } catch (_) {
        summary = null;
      }

      List<UserProjectModel> clientBuckets = const [];
      try {
        clientBuckets = (await clientBarsFuture).projects;
      } catch (_) {
        clientBuckets = const [];
      }

      if (!mounted) return;
      setState(() {
        _projects = response.projects;
        _clientBuckets = clientBuckets;
        _dashboardSummary = summary;
        _isLoading = false;
      });

      if (!mounted) return;
      setState(() => _showContent = true);

      // Defer chart fetch so group-by / list screens are not competing for connections.
      unawaited(_loadChartProjects(ds));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
        _chartLoading = false;
      });
    }
  }

  Future<void> _loadClientEngagementBars() async {
    try {
      final response = await ProjectsModule.remote.fetchClientsList(
        groupBy: 'client',
        year: _selectedYear,
      );
      if (!mounted) return;
      setState(() => _clientBuckets = response.projects);
    } catch (_) {
      // Keep previous bars on year-filter failure.
    }
  }

  Future<void> _loadChartProjects(ProjectRemoteDataSource ds) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    try {
      final isManagement = ProjectsDashboardAccess.bypassesDomainScope;
      final maxItems = isManagement
          ? kProjectsDashboardManagementMaxProjects
          : kProjectsDashboardMaxProjects;
      final projects = await ds.fetchDashboardChartProjects(
        maxItems: maxItems,
      );
      if (!mounted) return;
      final visible = projects.where((p) => !p.isGeneralWo).toList();
      setState(() {
        if (ProjectsDashboardAccess.shouldApplyDomainScope &&
            !ds.projectsHubV2Available) {
          _portfolioProjects =
              ProjectsDashboardAggregator.filterProjectsForAccessibleAgreements(
            projects: visible,
            agreements: _domainAgreements,
          );
        } else {
          _portfolioProjects = visible;
        }
        _chartLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _portfolioProjects = [];
        _chartLoading = false;
      });
    }
  }

  Widget _buildDashboardBody() {
    final agreementsCount = _domainAgreements.length;
    final panelCollapsedH = ProjectsAgreementsExpandablePanel.collapsedHeight(
      context,
      hasAgreements: agreementsCount > 0 || _isLoading,
      agreementCount: agreementsCount,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ProjectsGlassChromeHeader(
          transparentGlassBar: true,
        ),
        Expanded(
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Positioned.fill(
                child: RefreshIndicator(
                  color: ProjectsDashboardTheme.maroon,
                  backgroundColor: ProjectsDashboardTheme.greyPanel,
                  onRefresh: _loadDashboard,
                  child: ListView(
                    physics: _agreementsBackdropVisible
                        ? const NeverScrollableScrollPhysics()
                        : const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                    // Keep content clear of the pinned agreements panel.
                    padding: EdgeInsets.only(bottom: panelCollapsedH + 8.th),
                    children: [
                      AnimatedOpacity(
                        opacity: _showContent ? 1 : 0.88,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOut,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ProjectsSectionFrame(
                              child: ProjectsToolbarIconsRow(
                                viewMode: _viewMode,
                                onDashboardTap: () => setState(
                                  () =>
                                      _viewMode = ProjectsViewMode.dashboard,
                                ),
                                onMapsTap: _openPortfolioMapScreen,
                                onGroupByTap: _openGroupByHub,
                                onDocumentsTap: _openProjectDocumentsHub,
                                showDocumentsButton: FeatureAccess.allows(
                                      AppFeature.projectsDocumentsHub,
                                      legacy: true,
                                    ) ||
                                    FeatureAccess.allows(
                                      AppFeature.projectsDocumentsHubAdmin,
                                      legacy: false,
                                    ),
                                // AI toolbar entry hidden for now.
                                showAiButton: false,
                                onAiTap: _openAiAssistant,
                              ),
                            ),
                            SizedBox(height: 10.th),
                            ProjectsMetallicKpiRow(
                              stats: _boxStats,
                              isLoading: _isLoading,
                              agreementsLabel: translate(
                                'projects_dashboard.agreements',
                              ),
                              totalProjectsLabel: translate(
                                'projects_dashboard.total_projects',
                              ),
                            ),
                            ClientInProgressBarChart(
                              clients: _clientBars,
                              isLoading: _chartLoading || _isLoading,
                              title: translate(
                                'projects_dashboard.client_engagement',
                              ),
                              yearPickerTitle: translate(
                                'projects_dashboard.select_year',
                              ),
                              yearAllLabel: translate(
                                'projects_dashboard.filter_all',
                              ),
                              selectedYear: _selectedYear,
                              availableYears: _availableYears,
                              onYearChanged: (y) {
                                setState(() => _selectedYear = y);
                                unawaited(_loadClientEngagementBars());
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !_agreementsBackdropVisible,
                  child: AnimatedOpacity(
                    opacity: _agreementsBackdropVisible ? 1 : 0,
                    duration: DeviceUiCapability.adaptiveDuration(
                      const Duration(milliseconds: 220),
                    ),
                    curve: Curves.easeOut,
                    child: GestureDetector(
                      onTap: _agreementsPanelController.collapse,
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.48),
                      ),
                    ),
                  ),
                ),
              ),
              // Pinned to bottom (outside scroll) so header drag / arrow toggle work.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ProjectsAgreementsExpandablePanel(
                  agreements: _domainAgreements,
                  controller: _agreementsPanelController,
                  onAgreementTap: _openAgreement,
                  title: translate('projects_dashboard.agreements_section'),
                  emptyMessage: translate('projects_dashboard.no_agreements'),
                  isLoading: _isLoading,
                  onExpansionChanged: (expanded) {
                    if (expanded != _agreementsBackdropVisible) {
                      setState(() => _agreementsBackdropVisible = expanded);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: ProjectsDashboardTheme.screenGradient,
        ),
        child: _error != null && !_isLoading
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(24.tw),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _error!,
                            style: GoogleFonts.poppins(
                              color: ProjectsDashboardTheme.white,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          SizedBox(height: 16.th),
                          TextButton(
                            onPressed: _loadDashboard,
                            child: Text(
                              translate('projects_dashboard.retry'),
                              style: GoogleFonts.poppins(
                                color: ProjectsDashboardTheme.greyPanel,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : _buildDashboardBody(),
      ),
    );
  }
}
