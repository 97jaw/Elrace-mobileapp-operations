import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// Why the check-in map has no location, in words a user can act on.
enum CheckinLocationIssue {
  /// Device-wide Location Services are switched off.
  servicesOff,

  /// The app was refused location access (may be asked again).
  denied,

  /// Location access is blocked for the app; only Settings can change it.
  blocked,

  /// No fix arrived in time (indoors, weak GPS).
  timeout,

  /// Anything else; the raw error is not shown to the user.
  other,
}

class CheckinLocationFailure {
  const CheckinLocationFailure(this.issue);

  final CheckinLocationIssue issue;

  /// Maps what geolocator, the repo and iOS/Android throw to an issue.
  /// `kCLErrorDomain error 1` is the iOS "permission denied" error.
  factory CheckinLocationFailure.from(Object error) {
    if (error is LocationServiceDisabledException) {
      return const CheckinLocationFailure(CheckinLocationIssue.servicesOff);
    }
    if (error is PermissionDeniedException) {
      return const CheckinLocationFailure(CheckinLocationIssue.denied);
    }
    if (error is TimeoutException) {
      return const CheckinLocationFailure(CheckinLocationIssue.timeout);
    }
    final text = error.toString().toLowerCase();
    if (text.contains('location services are disabled') ||
        text.contains('location service is disabled') ||
        text.contains('location services are off')) {
      return const CheckinLocationFailure(CheckinLocationIssue.servicesOff);
    }
    if (text.contains('permanently denied') ||
        text.contains('denied forever')) {
      return const CheckinLocationFailure(CheckinLocationIssue.blocked);
    }
    if (RegExp(r'kclerrordomain\D{0,10}error\s+1(?!\d)').hasMatch(text) ||
        (text.contains('permission') && text.contains('denied'))) {
      return const CheckinLocationFailure(CheckinLocationIssue.denied);
    }
    if (text.contains('timeoutexception') || text.contains('time limit')) {
      return const CheckinLocationFailure(CheckinLocationIssue.timeout);
    }
    return const CheckinLocationFailure(CheckinLocationIssue.other);
  }

  String get message => switch (issue) {
        CheckinLocationIssue.servicesOff =>
          'Location Services are off. Turn them on to check in.',
        CheckinLocationIssue.denied =>
          'Location access is needed to check in. Allow it in Settings.',
        CheckinLocationIssue.blocked =>
          'Location access is blocked for this app. Allow it in Settings to '
              'check in.',
        CheckinLocationIssue.timeout =>
          "Can't get your location yet. Move to an open area and wait a "
              'moment.',
        CheckinLocationIssue.other =>
          'Could not get your location. Check your Location settings.',
      };

  /// Settings can fix these; a timeout or unknown error it cannot.
  bool get canOpenSettings =>
      issue == CheckinLocationIssue.servicesOff ||
      issue == CheckinLocationIssue.denied ||
      issue == CheckinLocationIssue.blocked;

  Future<void> openSettings() async {
    if (issue == CheckinLocationIssue.servicesOff) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is CheckinLocationFailure && other.issue == issue;

  @override
  int get hashCode => issue.hashCode;
}
