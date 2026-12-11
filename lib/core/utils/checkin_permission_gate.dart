import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

class CheckinPermissionGate {
  /// Returns true if granted. Handles request + settings redirect.
  static Future<bool> ensure(
    BuildContext context,
    Permission perm,
    String label,
  ) async {
    var status = await perm.status;
    if (status.isGranted) return true;
    if (status.isDenied) status = await perm.request();
    if (status.isGranted) return true;
    if (status.isPermanentlyDenied || status.isRestricted) {
      final go = await showModalBottomSheet<bool>(
        context: context,
        builder: (_) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$label permission needed',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Please enable $label to continue check-in.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Open Settings'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      if (go == true) await openAppSettings();
      return (await perm.status).isGranted;
    }
    return false;
  }
}
