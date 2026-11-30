import 'dart:async';

import 'package:el_race/ui/presentation/attendance_checkin/providers/checkin_activity_controller.dart';
import 'package:el_race/ui/presentation/attendance_checkin/utils/checkin_location_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

CheckinLocationIssue issueOf(Object error) =>
    CheckinLocationFailure.from(error).issue;

void main() {
  group('CheckinLocationFailure.from', () {
    test('iOS kCLErrorDomain error 1 is a permission problem', () {
      expect(
        issueOf(
          Exception('The operation couldn’t be completed. '
              '(kCLErrorDomain error 1.)'),
        ),
        CheckinLocationIssue.denied,
      );
      expect(
        issueOf('PlatformException(Error, kCLErrorDomain error 1, null)'),
        CheckinLocationIssue.denied,
      );
    });

    test('kCLErrorDomain error 10 or 11 is not read as denied', () {
      expect(
        issueOf('kCLErrorDomain error 10'),
        CheckinLocationIssue.other,
      );
      expect(
        issueOf('kCLErrorDomain error 11'),
        CheckinLocationIssue.other,
      );
    });

    test('geolocator exceptions map to the right issue', () {
      expect(
        issueOf(const LocationServiceDisabledException()),
        CheckinLocationIssue.servicesOff,
      );
      expect(
        issueOf(const PermissionDeniedException('denied')),
        CheckinLocationIssue.denied,
      );
      expect(issueOf(TimeoutException('x')), CheckinLocationIssue.timeout);
    });

    test('repo strings map to the right issue', () {
      expect(
        issueOf('Location services are disabled.'),
        CheckinLocationIssue.servicesOff,
      );
      expect(
        issueOf('Location permissions are denied'),
        CheckinLocationIssue.denied,
      );
      expect(
        issueOf(
          'Location permissions are permanently denied, we cannot request '
          'permissions.',
        ),
        CheckinLocationIssue.blocked,
      );
    });

    test('unknown errors never leak raw text', () {
      final failure = CheckinLocationFailure.from(
        Exception('SocketException: boom 0xDEADBEEF'),
      );
      expect(failure.issue, CheckinLocationIssue.other);
      expect(failure.message, isNot(contains('0xDEADBEEF')));
      expect(failure.message, isNot(contains('Exception')));
    });
  });

  group('messages and Open Settings', () {
    test('settings button only where Settings can help', () {
      bool can(CheckinLocationIssue i) =>
          CheckinLocationFailure(i).canOpenSettings;
      expect(can(CheckinLocationIssue.servicesOff), isTrue);
      expect(can(CheckinLocationIssue.denied), isTrue);
      expect(can(CheckinLocationIssue.blocked), isTrue);
      expect(can(CheckinLocationIssue.timeout), isFalse);
      expect(can(CheckinLocationIssue.other), isFalse);
    });

    test('every message is plain text without error codes', () {
      for (final issue in CheckinLocationIssue.values) {
        final text = CheckinLocationFailure(issue).message;
        expect(text.toLowerCase(), isNot(contains('kclerror')));
        expect(text, isNotEmpty);
      }
    });
  });

  group('CheckinActivityState location failure', () {
    const denied = CheckinLocationFailure(CheckinLocationIssue.denied);

    test('is kept apart from the screen error', () {
      final state = const CheckinActivityState().copyWith(
        locationFailure: denied,
      );
      expect(state.locationFailure, denied);
      expect(state.error, isNull);
    });

    test('survives unrelated updates and clears on request', () {
      final state = const CheckinActivityState()
          .copyWith(locationFailure: denied)
          .copyWith(loading: false, clearError: true);
      expect(state.locationFailure, denied);
      expect(
        state.copyWith(clearLocationFailure: true).locationFailure,
        isNull,
      );
    });
  });
}
