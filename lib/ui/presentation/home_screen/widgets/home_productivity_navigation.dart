import 'package:el_race/ui/presentation/my_documents/screens/shared_documents_screen.dart';
import 'package:el_race/ui/presentation/productivity/widgets/productivity_coming_soon.dart';
import 'package:flutter/material.dart';

/// Home Productivity widgets. Task Management is parked under maintenance.
class HomeProductivityNavigation {
  HomeProductivityNavigation._();

  static const taskManagementMaintenanceMessage =
      'Task Management is under maintenance';

  static void openTaskManagement(BuildContext context) {
    showHomeBottomNoticeSnackBar(
      context,
      message: taskManagementMaintenanceMessage,
    );
  }

  static void openTickets(BuildContext context) {
    showHomeBottomNoticeSnackBar(
      context,
      message: taskManagementMaintenanceMessage,
    );
  }

  static void openSharedDocuments(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const SharedDocumentsScreen(),
      ),
    );
  }
}
