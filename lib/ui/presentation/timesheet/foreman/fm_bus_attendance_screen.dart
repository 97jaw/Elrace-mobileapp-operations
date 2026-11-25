import 'package:el_race/core/theme/timesheet_module_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bus attendance for the foreman's team. The list is filled in the next step.
class FmBusAttendanceScreen extends ConsumerWidget {
  const FmBusAttendanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: TimesheetModuleColors.warmGradientEnd,
      appBar: AppBar(
        backgroundColor: TimesheetModuleColors.warmGradientStart,
        foregroundColor: TimesheetModuleColors.ink,
        elevation: 0,
        title: Text(
          'Bus Attendance',
          style: TimesheetModuleTypography.cardTitle().copyWith(
            color: TimesheetModuleColors.ink,
          ),
        ),
      ),
      body: const SizedBox.shrink(),
    );
  }
}
