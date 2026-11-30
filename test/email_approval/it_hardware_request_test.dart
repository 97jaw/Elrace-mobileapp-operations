import 'package:el_race/core/config/feature_flags.dart';
import 'package:el_race/ui/presentation/Email%20Approval/Approval.dart';
import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_approval_api.dart';
import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_request_repository.dart';
import 'package:el_race/ui/presentation/Email%20Approval/models/it_hardware_approval.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

import '../fixtures/it_hardware_approval_fixtures.dart';

void main() {
  group('feature flag', () {
    test('ENABLE_IT_HARDWARE_API is off by default', () {
      expect(FeatureFlags.enableItHardwareApi, isFalse);
    });

    test('default repository is the disabled one', () {
      expect(
        createItHardwareApprovalRepository(),
        isA<DisabledItHardwareApprovalRepository>(),
      );
    });

    test('disabled mode never touches the injected client', () async {
      final client = MockClient((request) async {
        fail('No request may be sent while the flag is off.');
      });
      final repository = createItHardwareApprovalRepository(
        enabled: false,
        client: client,
      );

      expect(await repository.fetchWaiting(), isEmpty);
      await expectLater(repository.fetchDetail(1), throwsA(isA<Exception>()));
      await expectLater(repository.approve(1), throwsA(isA<Exception>()));
      await expectLater(
        repository.reject(1, comment: 'x'),
        throwsA(isA<Exception>()),
      );
    });

    test('enabled mode uses the remote repository', () {
      final repository = createItHardwareApprovalRepository(
        enabled: true,
        client: MockClient((request) async => throw StateError('unused')),
      );

      expect(repository, isA<RemoteItHardwareApprovalRepository>());
    });
  });

  group('DisabledItHardwareApprovalRepository', () {
    const repository = DisabledItHardwareApprovalRepository();

    test('the waiting list is empty', () async {
      expect(await repository.fetchWaiting(), isEmpty);
    });

    test('detail and actions fail with a readable disabled error', () async {
      final calls = <Future<Object?>>[
        repository.fetchDetail(1),
        repository.approve(1),
        repository.reject(1, comment: 'x'),
      ];

      for (final call in calls) {
        try {
          await call;
          fail('Expected an exception.');
        } on ItHardwareApprovalException catch (e) {
          expect(e.code, 'DISABLED');
          expect(e.message, 'IT Hardware approvals are not available yet.');
        }
      }
    });
  });

  group('ItHardwareApprovalItem.toMap', () {
    test('emits exactly the confirmed backend fields', () {
      final item = ItHardwareApprovalItem.listFromData(
        itHardwareWaitingData(),
      ).first;

      expect(item.toMap(), {
        'id': 9001,
        'approval_type': 'it_hardware',
        'type': 'IT Hardware Request',
        'name': 'ITR/TEST/09001',
        'state': 'submitted',
        'state_label': 'Submitted',
        'employee_id': 501,
        'emp_name': 'SAMPLE EMPLOYEE ONE',
        'emp_id': '9501',
        'employee_image': 'https://example.invalid/employee/image/501',
        'date': '2026-11-20',
        'create_date': '2026-11-20 08:15:00',
      });
    });

    test('absent values are omitted, not defaulted', () {
      final map = const ItHardwareApprovalItem(id: 5).toMap();

      expect(map, {'id': 5});
    });

    test('false values from the server stay omitted', () {
      final item = ItHardwareApprovalItem.listFromData(
        itHardwareWaitingData(),
      )[1];

      expect(item.toMap().containsKey('employee_image'), isFalse);
    });
  });

  group('ApprovalsScreen', () {
    test('stays constructible without arguments', () {
      const screen = ApprovalsScreen();

      expect(screen.itHardwareRepository, isNull);
    });

    test('accepts an injected IT repository', () {
      const repository = DisabledItHardwareApprovalRepository();
      const screen = ApprovalsScreen(itHardwareRepository: repository);

      expect(screen.itHardwareRepository, same(repository));
    });
  });
}
