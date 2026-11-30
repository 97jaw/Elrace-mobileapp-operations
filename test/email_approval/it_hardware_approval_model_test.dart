import 'dart:convert';

import 'package:el_race/ui/presentation/Email%20Approval/models/it_hardware_approval.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/it_hardware_approval_fixtures.dart';

void main() {
  group('ItHardwareApprovalItem', () {
    test('parses every confirmed list field', () {
      final items =
          ItHardwareApprovalItem.listFromData(itHardwareWaitingData());

      expect(items, hasLength(2));
      final item = items.first;
      expect(item.id, 9001);
      expect(item.approvalType, 'it_hardware');
      expect(item.type, 'IT Hardware Request');
      expect(item.name, 'ITR/TEST/09001');
      expect(item.state, 'submitted');
      expect(item.stateLabel, 'Submitted');
      expect(item.employeeId, 501);
      expect(item.empName, 'SAMPLE EMPLOYEE ONE');
      expect(item.empId, '9501');
      expect(item.employeeImage, 'https://example.invalid/employee/image/501');
      expect(item.date, '2026-11-20');
      expect(item.createDate, '2026-11-20 08:15:00');
    });

    test('treats Odoo false as no value', () {
      final item = ItHardwareApprovalItem.listFromData(
        itHardwareWaitingData(),
      )[1];

      expect(item.employeeImage, isNull);
    });

    test('parses id from integral number and numeric string', () {
      expect(ItHardwareApprovalItem.fromJson({'id': 12.0}).id, 12);
      expect(ItHardwareApprovalItem.fromJson({'id': ' 13 '}).id, 13);
    });

    test('throws when id is missing, false or not an integer', () {
      for (final bad in <Object?>[
        null,
        false,
        'abc',
        1.5,
        <int>[1]
      ]) {
        expect(
          () => ItHardwareApprovalItem.fromJson({'id': bad}),
          throwsFormatException,
          reason: 'id=$bad',
        );
      }
      expect(() => ItHardwareApprovalItem.fromJson({}), throwsFormatException);
    });

    test('preserves unknown states without inventing labels', () {
      final item = ItHardwareApprovalItem.fromJson({
        'id': 1,
        'state': 'brand_new_state',
        'state_label': false,
      });

      expect(item.state, 'brand_new_state');
      expect(item.stateLabel, isNull);
      expect(item.displayState, 'brand_new_state');
    });

    test('displayState prefers the server label and handles no state', () {
      expect(
        ItHardwareApprovalItem.fromJson({
          'id': 1,
          'state': 'it_review',
          'state_label': 'IT Review',
        }).displayState,
        'IT Review',
      );
      expect(ItHardwareApprovalItem.fromJson({'id': 1}).displayState, '');
    });

    test('empty strings and non-scalar values become null', () {
      final item = ItHardwareApprovalItem.fromJson({
        'id': 1,
        'name': '',
        'emp_name': <String>['a'],
        'employee_id': <int>[1, 2],
      });

      expect(item.name, isNull);
      expect(item.empName, isNull);
      expect(item.employeeId, isNull);
    });
  });

  group('ItHardwareApprovalItem list parsing', () {
    test('missing, null or false it_hardware yields an empty list', () {
      expect(ItHardwareApprovalItem.listFromData(<String, dynamic>{}), isEmpty);
      expect(
        ItHardwareApprovalItem.listFromData({'it_hardware': null}),
        isEmpty,
      );
      expect(
        ItHardwareApprovalItem.listFromData({'it_hardware': false}),
        isEmpty,
      );
      expect(
        ItHardwareApprovalItem.listFromData({'it_hardware': <Object>[]}),
        isEmpty,
      );
    });

    test('ignores other categories in the same data object', () {
      final items = ItHardwareApprovalItem.listFromData({
        'hr': [
          {'id': 1},
        ],
        'it_hardware': [
          {'id': 2},
        ],
      });

      expect(items.map((e) => e.id), [2]);
    });

    test('rejects malformed shapes instead of hiding them', () {
      expect(
        () => ItHardwareApprovalItem.listFromData('nope'),
        throwsFormatException,
      );
      expect(
        () => ItHardwareApprovalItem.listFromData({'it_hardware': 'x'}),
        throwsFormatException,
      );
      expect(
        () => ItHardwareApprovalItem.listFromData({
          'it_hardware': [1],
        }),
        throwsFormatException,
      );
      expect(
        () => ItHardwareApprovalItem.listFromData({
          'it_hardware': [
            {'name': 'no id'},
          ],
        }),
        throwsFormatException,
      );
    });

    test('returned list is unmodifiable', () {
      final items =
          ItHardwareApprovalItem.listFromData(itHardwareWaitingData());

      expect(
        () => items.add(const ItHardwareApprovalItem(id: 3)),
        throwsUnsupportedError,
      );
    });

    test('parses a full JSON-RPC response (result.data.it_hardware)', () {
      final decoded = jsonDecode(jsonEncode(itHardwareWaitingResponse()));

      final items = ItHardwareApprovalItem.listFromResponse(decoded);

      expect(items.map((e) => e.id), [9001, 9002]);
    });

    test('rejects a malformed list envelope', () {
      expect(
        () => ItHardwareApprovalItem.listFromResponse('x'),
        throwsFormatException,
      );
      expect(
        () => ItHardwareApprovalItem.listFromResponse({'jsonrpc': '2.0'}),
        throwsFormatException,
      );
      expect(
        () => ItHardwareApprovalItem.listFromResponse({
          'result': {'data': 'nope'},
        }),
        throwsFormatException,
      );
    });
  });

  group('ItHardwareApprovalDetail', () {
    test('parses header fields directly from result.data', () {
      final detail = ItHardwareApprovalDetail.fromJson(itHardwareDetailData());

      expect(detail.header.id, 9001);
      expect(detail.header.approvalType, 'it_hardware');
      expect(detail.header.type, 'IT Hardware Request');
      expect(detail.header.name, 'ITR/TEST/09001');
      expect(detail.header.state, 'submitted');
      expect(detail.header.stateLabel, 'Submitted');
      expect(detail.header.employeeId, 501);
      expect(detail.header.empName, 'SAMPLE EMPLOYEE ONE');
      expect(detail.header.empId, '9501');
      expect(detail.header.date, '2026-11-20');
      expect(detail.header.createDate, '2026-11-20 08:15:00');
    });

    test('recordId comes from the response field id', () {
      final detail = ItHardwareApprovalDetail.fromJson(itHardwareDetailData());

      expect(detail.recordId, 9001);
      expect(detail.recordId, detail.header.id);
    });

    test('a detail without id is rejected', () {
      final data = itHardwareDetailData()..remove('id');

      expect(
        () => ItHardwareApprovalDetail.fromJson(data),
        throwsFormatException,
      );
    });

    test('parses permission flags from the top level of result.data', () {
      final detail = ItHardwareApprovalDetail.fromJson(itHardwareDetailData());

      expect(detail.canApprove, isTrue);
      expect(detail.canReject, isTrue);
      expect(detail.rejectReasonRequired, isTrue);
      expect(detail.approveCommentRequired, isFalse);
    });

    test('parses requirements, details info and counts', () {
      final detail = ItHardwareApprovalDetail.fromJson(itHardwareDetailData());

      expect(detail.requirements, isEmpty);
      expect(detail.project, isNull);
      expect(detail.requestType, 'IT Hardware Request');
      expect(detail.notes, 'Sample request notes');
      expect(detail.approvals, hasLength(3));
      expect(detail.lines, hasLength(2));
    });

    test('approvals are read from the top level, not from details', () {
      final data = itHardwareDetailData();
      final details = data['details'] as Map<String, dynamic>;
      details['approvals'] = [
        {'id': 1},
      ];

      final detail = ItHardwareApprovalDetail.fromJson(data);

      expect(detail.approvals.map((a) => a.id), [7001, 7002, 7003]);
    });

    test('flags nested under details are ignored', () {
      final data = itHardwareDetailData()
        ..remove('can_approve')
        ..remove('can_reject');
      (data['details'] as Map<String, dynamic>)
        ..['can_approve'] = true
        ..['can_reject'] = true;

      final detail = ItHardwareApprovalDetail.fromJson(data);

      expect(detail.canApprove, isFalse);
      expect(detail.canReject, isFalse);
    });

    test('parses approval steps including false and null values', () {
      final steps =
          ItHardwareApprovalDetail.fromJson(itHardwareDetailData()).approvals;

      final done = steps[0];
      expect(done.id, 7001);
      expect(done.sequence, 1);
      expect(done.description, 'Sample approver step');
      expect(done.approverName, 'Sample Approver');
      expect(done.delegatedTo, isNull);
      expect(done.approved, isTrue);
      expect(done.skipped, isFalse);
      expect(done.comments, 'Sample approval comment');
      expect(done.rejectReason, isNull);
      expect(done.approveTime, '2026-11-21 10:00:00');

      final pending = steps[1];
      expect(pending.delegatedTo, 'Sample Delegate');
      expect(pending.approved, isFalse);
      expect(pending.comments, isNull);
      expect(pending.approveTime, isNull);

      final skipped = steps[2];
      expect(skipped.skipped, isTrue);
      expect(skipped.approverName, isNull);
    });

    test('parses a rejected request with its reject reason', () {
      final detail = ItHardwareApprovalDetail.fromJson(
        itHardwareRejectedDetailData(),
      );

      expect(detail.header.state, 'rejected');
      expect(detail.header.stateLabel, 'Rejected');
      expect(detail.canApprove, isFalse);
      expect(detail.canReject, isFalse);
      expect(detail.approvals.single.approved, isFalse);
      expect(detail.approvals.single.rejectReason, 'Sample rejection reason');
      expect(detail.approvals.single.comments, isNull);
    });

    test('parses hardware lines with only confirmed fields', () {
      final lines =
          ItHardwareApprovalDetail.fromJson(itHardwareDetailData()).lines;

      expect(lines.map((l) => l.id), [8001, 8002]);
      expect(lines.map((l) => l.hardwareType), ['laptop', 'laptop']);
    });

    test('lines are read from details.lines only', () {
      final data = itHardwareDetailData()
        ..['lines'] = [
          {'id': 1, 'hardware_type': 'laptop'},
        ];

      final detail = ItHardwareApprovalDetail.fromJson(data);

      expect(detail.lines.map((l) => l.id), [8001, 8002]);
    });

    test('missing flags fall back to the safe defaults', () {
      final detail = ItHardwareApprovalDetail.fromJson({'id': 1});

      expect(detail.canApprove, isFalse);
      expect(detail.canReject, isFalse);
      expect(detail.rejectReasonRequired, isTrue);
      expect(detail.approveCommentRequired, isTrue);
      expect(detail.requirements, isEmpty);
      expect(detail.approvals, isEmpty);
      expect(detail.lines, isEmpty);
      expect(detail.project, isNull);
      expect(detail.notes, isNull);
    });

    test('non-boolean flags never enable an action', () {
      final detail = ItHardwareApprovalDetail.fromJson({
        'id': 1,
        'can_approve': 'true',
        'can_reject': 1,
        'reject_reason_required': 'false',
        'approve_comment_required': 0,
      });

      expect(detail.canApprove, isFalse);
      expect(detail.canReject, isFalse);
      expect(detail.rejectReasonRequired, isTrue);
      expect(detail.approveCommentRequired, isTrue);
    });

    test('false or malformed approvals and details are tolerated', () {
      expect(
        ItHardwareApprovalDetail.fromJson({
          'id': 1,
          'approvals': false,
          'details': false,
          'requirements': false,
        }).approvals,
        isEmpty,
      );
      final detail = ItHardwareApprovalDetail.fromJson({
        'id': 1,
        'approvals': 'x',
        'details': {'lines': 'x'},
      });
      expect(detail.approvals, isEmpty);
      expect(detail.lines, isEmpty);
    });

    test('non-object entries inside lists are skipped', () {
      final detail = ItHardwareApprovalDetail.fromJson({
        'id': 1,
        'approvals': [
          1,
          'x',
          {'id': 5},
        ],
        'details': {
          'lines': [
            null,
            {'id': 6, 'hardware_type': 'laptop'},
          ],
        },
      });

      expect(detail.approvals.map((a) => a.id), [5]);
      expect(detail.lines.map((l) => l.id), [6]);
    });

    test('collections are unmodifiable', () {
      final detail = ItHardwareApprovalDetail.fromJson({
        'id': 1,
        'requirements': {'k': 'v'},
        'approvals': [
          {'id': 1},
        ],
        'details': {
          'lines': [
            {'id': 2},
          ],
        },
      });

      expect(detail.requirements['k'], 'v');
      expect(() => detail.requirements['x'] = 1, throwsUnsupportedError);
      expect(
        () => detail.approvals.add(const ItHardwareApprovalStep()),
        throwsUnsupportedError,
      );
      expect(
        () => detail.lines.add(const ItHardwareLine()),
        throwsUnsupportedError,
      );
    });
  });

  group('ItHardwareApprovalDetail.fromResponse (JSON-RPC envelope)', () {
    test('parses a decoded success response', () {
      final decoded = jsonDecode(jsonEncode(itHardwareDetailResponse()));

      final detail = ItHardwareApprovalDetail.fromResponse(decoded);

      expect(detail.recordId, 9001);
      expect(detail.canApprove, isTrue);
      expect(detail.lines.first.hardwareType, 'laptop');
    });

    test('parses the rejected sample through the envelope', () {
      final detail = ItHardwareApprovalDetail.fromResponse(
        itHardwareDetailResponse(itHardwareRejectedDetailData()),
      );

      expect(detail.header.stateLabel, 'Rejected');
      expect(detail.canApprove, isFalse);
    });

    test('rejects a non-success status', () {
      final response = <String, dynamic>{
        'jsonrpc': '2.0',
        'id': 1,
        'result': {
          'status': 'error',
          'message': 'Not found.',
          'code': 'NOT_FOUND',
        },
      };

      expect(
        () => ItHardwareApprovalDetail.fromResponse(response),
        throwsFormatException,
      );
    });

    test('rejects the confirmed action response as a detail', () {
      expect(
        () => ItHardwareApprovalDetail.fromResponse(
          jsonDecode(itHardwareActionSuccessJson),
        ),
        throwsFormatException,
      );
    });

    test('rejects malformed envelopes', () {
      for (final bad in <Object?>[
        null,
        'x',
        <String, dynamic>{},
        {'result': 'x'},
        {
          'result': {'status': 'success'},
        },
        {
          'result': {'status': 'success', 'data': 'x'},
        },
      ]) {
        expect(
          () => ItHardwareApprovalDetail.fromResponse(bad),
          throwsFormatException,
          reason: '$bad',
        );
      }
    });
  });

  group('parsing helpers', () {
    test('itHardwareParseInt', () {
      expect(itHardwareParseInt(7), 7);
      expect(itHardwareParseInt(7.0), 7);
      expect(itHardwareParseInt(7.5), isNull);
      expect(itHardwareParseInt('7'), 7);
      expect(itHardwareParseInt('x'), isNull);
      expect(itHardwareParseInt(false), isNull);
      expect(itHardwareParseInt(true), isNull);
      expect(itHardwareParseInt(null), isNull);
    });

    test('itHardwareParseString', () {
      expect(itHardwareParseString('a'), 'a');
      expect(itHardwareParseString(''), isNull);
      expect(itHardwareParseString(false), isNull);
      expect(itHardwareParseString(true), isNull);
      expect(itHardwareParseString(null), isNull);
      expect(itHardwareParseString(5), '5');
    });

    test('itHardwareParseBool', () {
      expect(itHardwareParseBool(true, fallback: false), isTrue);
      expect(itHardwareParseBool(false, fallback: true), isFalse);
      expect(itHardwareParseBool(null, fallback: true), isTrue);
      expect(itHardwareParseBool('true', fallback: false), isFalse);
    });
  });
}
