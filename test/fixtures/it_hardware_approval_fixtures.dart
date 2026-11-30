/// Sanitized fixtures shaped like the staging-verified IT Hardware approval
/// responses. All names, ids, numbers and URLs are fictional; no real
/// employee data or authentication information is included.
library;

/// JSON-RPC envelope used by every confirmed response.
Map<String, dynamic> itHardwareRpcSuccess(Map<String, dynamic> data) =>
    <String, dynamic>{
      'jsonrpc': '2.0',
      'id': 1,
      'result': <String, dynamic>{'status': 'success', 'data': data},
    };

/// `result.data` of `GET /api/my_approvals_grouped` (`group_type: it_hardware`).
Map<String, dynamic> itHardwareWaitingData() => <String, dynamic>{
      'it_hardware': <Map<String, dynamic>>[
        <String, dynamic>{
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
        },
        <String, dynamic>{
          'id': 9002,
          'approval_type': 'it_hardware',
          'type': 'IT Hardware Request',
          'name': 'ITR/TEST/09002',
          'state': 'submitted',
          'state_label': 'Submitted',
          'employee_id': 502,
          'emp_name': 'SAMPLE EMPLOYEE TWO',
          'emp_id': '9502',
          'employee_image': false,
          'date': '2026-11-21',
          'create_date': '2026-11-21 09:30:00',
        },
      ],
    };

/// Full JSON-RPC response of the Waiting list call.
Map<String, dynamic> itHardwareWaitingResponse() => <String, dynamic>{
      'jsonrpc': '2.0',
      'id': 1,
      'result': <String, dynamic>{'data': itHardwareWaitingData()},
    };

/// `result.data` of `POST /api/v2/approvals/detail` for an actionable request
/// (header, flags, `requirements`, `approvals` and `details` at the top level).
Map<String, dynamic> itHardwareDetailData() => <String, dynamic>{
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
      'can_approve': true,
      'can_reject': true,
      'reject_reason_required': true,
      'approve_comment_required': false,
      'requirements': <String, dynamic>{},
      'approvals': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 7001,
          'sequence': 1,
          'description': 'Sample approver step',
          'approver_name': 'Sample Approver',
          'delegated_to': null,
          'approved': true,
          'skipped': false,
          'comments': 'Sample approval comment',
          'reject_reason': null,
          'approve_time': '2026-11-21 10:00:00',
        },
        <String, dynamic>{
          'id': 7002,
          'sequence': 2,
          'description': 'Second sample step',
          'approver_name': 'Sample Head',
          'delegated_to': 'Sample Delegate',
          'approved': false,
          'skipped': false,
          'comments': false,
          'reject_reason': false,
          'approve_time': false,
        },
        <String, dynamic>{
          'id': 7003,
          'sequence': 3,
          'description': 'Skipped sample step',
          'approver_name': false,
          'delegated_to': null,
          'approved': false,
          'skipped': true,
          'comments': null,
          'reject_reason': null,
          'approve_time': null,
        },
      ],
      'details': <String, dynamic>{
        'lines': <Map<String, dynamic>>[
          <String, dynamic>{'id': 8001, 'hardware_type': 'laptop'},
          <String, dynamic>{'id': 8002, 'hardware_type': 'laptop'},
        ],
        'project': null,
        'request_type': 'IT Hardware Request',
        'notes': 'Sample request notes',
      },
    };

/// Detail of a rejected request the caller can no longer act on.
Map<String, dynamic> itHardwareRejectedDetailData() => <String, dynamic>{
      'id': 9002,
      'approval_type': 'it_hardware',
      'type': 'IT Hardware Request',
      'name': 'ITR/TEST/09002',
      'state': 'rejected',
      'state_label': 'Rejected',
      'employee_id': 502,
      'emp_name': 'SAMPLE EMPLOYEE TWO',
      'emp_id': '9502',
      'employee_image': 'https://example.invalid/employee/image/502',
      'date': '2026-11-21',
      'create_date': '2026-11-21 09:30:00',
      'can_approve': false,
      'can_reject': false,
      'reject_reason_required': true,
      'approve_comment_required': false,
      'requirements': <String, dynamic>{},
      'approvals': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 7101,
          'sequence': 1,
          'description': 'Sample approver step',
          'approver_name': 'Sample Approver',
          'delegated_to': null,
          'approved': false,
          'skipped': false,
          'comments': null,
          'reject_reason': 'Sample rejection reason',
          'approve_time': null,
        },
      ],
      'details': <String, dynamic>{
        'lines': <Map<String, dynamic>>[
          <String, dynamic>{'id': 8101, 'hardware_type': 'laptop'},
        ],
        'project': null,
        'request_type': 'IT Hardware Request',
        'notes': 'Sample rejected request notes',
      },
    };

/// Full JSON-RPC response of the detail call.
Map<String, dynamic> itHardwareDetailResponse([Map<String, dynamic>? data]) =>
    itHardwareRpcSuccess(data ?? itHardwareDetailData());

/// Confirmed successful `POST /api/v2/approvals/action` response
/// (consumed from Phase 2).
const String itHardwareActionSuccessJson = '''
{"jsonrpc":"2.0","id":1,"result":{"status":"success","message":"Action completed successfully.","data":{}}}
''';

/// Confirmed reject-without-comment response (consumed from Phase 2).
const String itHardwareActionValidationErrorJson = '''
{"jsonrpc":"2.0","id":1,"result":{"status":"error","message":"A rejection reason is required.","code":"VALIDATION_ERROR"}}
''';
