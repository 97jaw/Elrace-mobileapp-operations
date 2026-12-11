import 'package:el_race/core/utils/responsive_breakpoints.dart';
import 'package:el_race/core/hr_management/hr_effective_view.dart';
import 'package:el_race/core/hr_management/providers/hr_management_providers.dart';
import 'package:el_race/core/hr_management/routing/hr_route_names.dart';
import 'package:el_race/core/theme/hr_module_colors.dart';
import 'package:el_race/core/theme/hr_module_layout.dart';
import 'package:el_race/core/theme/hr_module_typography.dart';
import 'package:el_race/core/widgets/hr_management/hr_module_glass_header.dart';
import 'package:el_race/ui/presentation/circular_announcement/data/circular_announcement_api_service.dart';
import 'package:el_race/core/utils/shared_pref.dart';
import 'package:el_race/ui/presentation/hr_management/employees_profile_screen.dart';
import 'package:el_race/ui/presentation/my_projects/presentation/utils/projects_dashboard_access.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Circulars + announcements dated in the current calendar year.
final hrCircularYearCountProvider =
    FutureProvider.autoDispose<int>((ref) async {
  final api = CircularAnnouncementApiService();
  final head = await api.fetchCircularAnnouncements(page: 1, pageSize: 1);
  if (head.currentYearCircularCount != null ||
      head.currentYearAnnouncementCount != null) {
    return head.currentYearTotal;
  }
  // Server without current_year_counters: count from the full list.
  return (await api.fetchCircularAnnouncements()).currentYearTotal;
});

void _openEmployeesProfile(BuildContext context, bool directory) {
  if (directory) {
    Navigator.of(context).pushNamed(HrRouteNames.employeesProfile);
    return;
  }
  final id = SharedPref.getLoginData().result?.data?.employee_id;
  if (id == null || id <= 0) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Your employee profile is not available.')),
    );
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => EmployeesProfileScreen(initialEmployeeId: id),
    ),
  );
}

/// First screen inside HR Management — pick a service (hub pattern).
class HrManagementHubScreen extends ConsumerWidget {
  const HrManagementHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(hrEffectiveViewProvider);
    final circularYearCount = ref.watch(hrCircularYearCountProvider).value ?? 0;
    final canSeeEmployeesProfile =
        ProjectsDashboardAccess.canAccessEmployeesProfile();
    final canSeeCompanyDocs =
        ProjectsDashboardAccess.canAccessCompanyDocuments();

    return HrModuleGlassShell(
      title: 'HR Management',
      accentTint: HrModuleHeaderTints.hub,
      trailing: kDebugMode
          ? [
              _HubDevViewMenu(
                current: view,
                onSelect: (v) =>
                    ref.read(hrDevViewOverrideProvider.notifier).setOverride(v),
                onClear: () => ref
                    .read(hrDevViewOverrideProvider.notifier)
                    .setOverride(null),
              ),
            ]
          : const [],
      body: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            HrModuleLayout.screenPaddingH.tw,
            HrModuleLayout.headerToContentGap.th,
            HrModuleLayout.screenPaddingH.tw,
            8.th,
          ),
          child: ListView(
            physics: const BouncingScrollPhysics(),
            children: [
              SizedBox(
                height: 110.th,
                child: _HubServiceTile(
                  icon: Icons.campaign_outlined,
                  title: 'Circulars & announcements',
                  subtitle: 'Official company circulars and HR announcements',
                  bgGradient: const [
                    Color(0xFF2F5A48),
                    Color(0xFF3A6B55),
                    Color(0xFF457C62),
                  ],
                  titleGradient: const [
                    Color(0xFFD4EBE0),
                    Color(0xFFFFFFFF),
                    Color(0xFFB8DFD0),
                  ],
                  badgeCount: circularYearCount,
                  onTap: () async {
                    await Navigator.of(context)
                        .pushNamed(HrRouteNames.circularAnnouncements);
                    ref.invalidate(hrCircularYearCountProvider);
                  },
                ),
              ),
              SizedBox(height: 8.th),
              SizedBox(
                height: 110.th,
                child: _HubServiceTile(
                  icon: Icons.folder_shared_outlined,
                  title: 'HR requests',
                  subtitle:
                      'My requests, team queue, new leave & asset requests',
                  bgGradient: const [
                    Color(0xFF283A5C),
                    Color(0xFF344864),
                    Color(0xFF3F5680),
                  ],
                  titleGradient: const [
                    Color(0xFFB8C4FF),
                    Color(0xFFFFFFFF),
                    Color(0xFFE8ECFF),
                  ],
                  onTap: () =>
                      Navigator.of(context).pushNamed(HrRouteNames.requests),
                ),
              ),
              SizedBox(height: 8.th),
              SizedBox(
                height: 110.th,
                child: _HubServiceTile(
                  icon: Icons.badge_outlined,
                  title: 'Employees Profile',
                  subtitle: canSeeEmployeesProfile
                      ? 'Search staff by name or file id — instant results'
                      : 'Your employee profile',
                  bgGradient: const [
                    Color(0xFF6E2A38),
                    Color(0xFF8B2635),
                    Color(0xFFA53D4C),
                  ],
                  titleGradient: const [
                    Color(0xFFFFD6DD),
                    Color(0xFFFFFFFF),
                    Color(0xFFF5C2CC),
                  ],
                  onTap: () => _openEmployeesProfile(context, canSeeEmployeesProfile),
                ),
              ),
              SizedBox(height: 8.th),
              SizedBox(
                height: 110.th,
                child: _HubServiceTile(
                  icon: Icons.work_outline_rounded,
                  title: 'Recruitment',
                  subtitle: view == HrEffectiveView.employee
                      ? 'Open positions and employee referrals'
                      : 'Requisitions, candidates, offers, referrals',
                  bgGradient: const [
                    Color(0xFF5A3D48),
                    Color(0xFF6B4A56),
                    Color(0xFF7D5865),
                  ],
                  titleGradient: const [
                    Color(0xFFFFD4DC),
                    Color(0xFFFFFFFF),
                    Color(0xFFF5B8C4),
                  ],
                  onTap: () =>
                      Navigator.of(context).pushNamed(HrRouteNames.recruitment),
                ),
              ),
              SizedBox(height: 8.th),
              SizedBox(
                height: 110.th,
                child: _HubServiceTile(
                  icon: Icons.fact_check_outlined,
                  title: 'Performance evaluation',
                  subtitle: view == HrEffectiveView.employee
                      ? 'Personal competencies and scores'
                      : 'Evaluations, status, and HR fields',
                  bgGradient: const [
                    Color(0xFF525862),
                    Color(0xFF5E646E),
                    Color(0xFF6A707A),
                  ],
                  titleGradient: const [
                    Color(0xFFE2E4EA),
                    Color(0xFFFFFFFF),
                    Color(0xFFC8CDD9),
                  ],
                  onTap: () =>
                      Navigator.of(context).pushNamed(HrRouteNames.performance),
                ),
              ),
              SizedBox(height: 8.th),
              SizedBox(
                height: 110.th,
                child: _HubServiceTile(
                  icon: Icons.receipt_long_outlined,
                  title: 'Payslips',
                  subtitle: view == HrEffectiveView.employee
                      ? 'View, filter, and download PDF'
                      : 'Pending queue and full list',
                  bgGradient: const [
                    Color(0xFF454066),
                    Color(0xFF504B74),
                    Color(0xFF5B5680),
                  ],
                  titleGradient: const [
                    Color(0xFFD4C4FF),
                    Color(0xFFFFFFFF),
                    Color(0xFFB8A8E8),
                  ],
                  onTap: () =>
                      Navigator.of(context).pushNamed(HrRouteNames.payslips),
                ),
              ),
              if (canSeeCompanyDocs) ...[
                SizedBox(height: 8.th),
                SizedBox(
                  height: 110.th,
                  child: _HubServiceTile(
                    icon: Icons.folder_copy_outlined,
                    title: 'Company Documents',
                    subtitle: 'Browse operating-unit folders and company files',
                    bgGradient: const [
                      Color(0xFF2A3F5C),
                      Color(0xFF334E70),
                      Color(0xFF3D5A80),
                    ],
                    titleGradient: const [
                      Color(0xFFC8D8F0),
                      Color(0xFFFFFFFF),
                      Color(0xFFAEC4E0),
                    ],
                    onTap: () => Navigator.of(context)
                        .pushNamed(HrRouteNames.companyDocuments),
                  ),
                ),
              ],
              SizedBox(height: 8.th),
            ],
          ),
        ),
      ),
    );
  }
}

class _HubDevViewMenu extends StatelessWidget {
  const _HubDevViewMenu({
    required this.current,
    required this.onSelect,
    required this.onClear,
  });

  final HrEffectiveView current;
  final void Function(HrEffectiveView?) onSelect;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: Icon(
        Icons.tune_rounded,
        color: Colors.white.withValues(alpha: 0.95),
        size: 22.tsp,
      ),
      color: HrModuleColors.surface,
      onSelected: (id) {
        switch (id) {
          case 'emp':
            onSelect(HrEffectiveView.employee);
            break;
          case 'mgr':
            onSelect(HrEffectiveView.manager);
            break;
          case 'hr':
            onSelect(HrEffectiveView.hrManager);
            break;
          case 'clear':
            onClear();
            break;
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'emp',
          child: Text(
              'View: Employee (${current == HrEffectiveView.employee ? '✓' : ''})'),
        ),
        PopupMenuItem(
          value: 'mgr',
          child: Text(
              'View: Manager (${current == HrEffectiveView.manager ? '✓' : ''})'),
        ),
        PopupMenuItem(
          value: 'hr',
          child: Text(
              'View: HR (${current == HrEffectiveView.hrManager ? '✓' : ''})'),
        ),
        const PopupMenuItem(value: 'clear', child: Text('Clear override')),
      ],
    );
  }
}

/// Hub picker tiles — filled dark gradients (lighter than original), light text.
class _HubServiceTile extends StatelessWidget {
  const _HubServiceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.bgGradient,
    required this.titleGradient,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> bgGradient;
  final List<Color> titleGradient;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16.tr),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16.tr),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16.tr),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: bgGradient,
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                offset: Offset(0, 4.th),
                blurRadius: 10,
              ),
            ],
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12.tw, vertical: 8.th),
            child: Row(
              children: [
                Container(
                  width: 44.tw,
                  height: 44.tw,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                  child: Icon(
                    icon,
                    color: Colors.white.withValues(alpha: 0.94),
                    size: 22.tsp,
                  ),
                ),
                SizedBox(width: 12.tw),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShaderMask(
                        blendMode: BlendMode.srcIn,
                        shaderCallback: (bounds) => LinearGradient(
                          colors: titleGradient,
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ).createShader(bounds),
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: HrModuleTypography.cardTitle().copyWith(
                            fontSize: 15.tsp,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      SizedBox(height: 2.th),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: HrModuleTypography.caption().copyWith(
                          fontSize: 11.tsp,
                          height: 1.25,
                          color: Colors.white.withValues(alpha: 0.82),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                if (badgeCount > 0) ...[
                  _HubBellBadge(count: badgeCount),
                  SizedBox(width: 6.tw),
                ],
                Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white.withValues(alpha: 0.65),
                  size: 22.tsp,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HubBellBadge extends StatelessWidget {
  const _HubBellBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 36.tw,
      height: 36.tw,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 36.tw,
            height: 36.tw,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.16),
            ),
            child: Icon(
              Icons.notifications_rounded,
              color: Colors.white,
              size: 20.tsp,
            ),
          ),
          Positioned(
            top: -4.th,
            right: -4.tw,
            child: Container(
              constraints: BoxConstraints(minWidth: 18.tw, minHeight: 18.tw),
              padding: EdgeInsets.symmetric(horizontal: 4.tw),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFE53935),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: Text(
                count > 99 ? '99+' : '$count',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10.tsp,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
