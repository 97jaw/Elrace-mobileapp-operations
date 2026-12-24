import 'package:el_race/ui/presentation/purchase_management/widgets/purchase_coming_soon_plate.dart';
import 'package:flutter/material.dart';

/// Purchase hub AI tab — parked until Elrace AI ships.
class PurchaseManagementAiView extends StatelessWidget {
  const PurchaseManagementAiView({super.key, this.bottomPadding = 24});

  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return PurchaseComingSoonPlate(
      title: 'Purchase AI',
      message: 'Elrace Ai features coming soon',
      illustration: const Icon(Icons.auto_awesome, size: 48),
      bottomPadding: bottomPadding,
    );
  }
}
