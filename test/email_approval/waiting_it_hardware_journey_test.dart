import 'dart:async';
import 'dart:convert';

import 'package:el_race/core/timesheet/models/timesheet_approval.dart';
import 'package:el_race/core/timesheet/services/timesheet_approval_feature.dart';
import 'package:el_race/core/utils/shared_pref.dart';
import 'package:el_race/core/services/approval_count_service.dart';
import 'package:el_race/core/services/it_hardware_count_part.dart';
import 'package:el_race/ui/presentation/Email%20Approval/Approval.dart';
import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_approval_api.dart';
import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_request_repository.dart';
import 'package:el_race/ui/presentation/Email%20Approval/models/it_hardware_approval.dart';
import 'package:el_race/ui/presentation/Email%20Approval/widgets/stat_counter_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/it_hardware_approval_fixtures.dart';

/// IT repository double with state: processing a request removes it from the
/// waiting list, like the server would. Records every call.
class _FakeItRepository implements ItHardwareApprovalRepository {
  _FakeItRepository()
      : waiting = [
          const ItHardwareApprovalItem(
            id: 107,
            name: 'ITR/TEST/00107',
            state: 'submitted',
            stateLabel: 'Submitted',
            empName: 'SAMPLE EMPLOYEE A',
            empId: '9001',
            date: '2026-11-20',
          ),
          const ItHardwareApprovalItem(
            id: 108,
            name: 'ITR/TEST/00108',
            state: 'submitted',
            stateLabel: 'Submitted',
            empName: 'SAMPLE EMPLOYEE B',
            empId: '9002',
            date: '2026-11-21',
          ),
        ];

  final List<ItHardwareApprovalItem> waiting;
  Object? detailError;
  Object? actionError;
  Object? waitingError;
  Completer<void>? waitingGate;

  int waitingCalls = 0;
  int detailCalls = 0;
  final List<String> actions = [];

  @override
  Future<List<ItHardwareApprovalItem>> fetchWaiting() async {
    waitingCalls++;
    final gate = waitingGate;
    if (gate != null) await gate.future;
    final error = waitingError;
    if (error != null) throw error;
    return List.of(waiting);
  }

  @override
  Future<ItHardwareApprovalDetail> fetchDetail(int recordId) async {
    detailCalls++;
    final error = detailError;
    if (error != null) throw error;
    final item = waiting.firstWhere((e) => e.id == recordId);
    final data = itHardwareDetailData()
      ..['id'] = recordId
      ..['name'] = item.name
      ..['emp_name'] = item.empName
      ..['emp_id'] = item.empId
      ..['employee_image'] = null;
    return ItHardwareApprovalDetail.fromJson(data);
  }

  @override
  Future<void> approve(
    int recordId, {
    String? comment,
    bool commentRequired = false,
  }) async {
    actions.add('approve:$recordId:${comment ?? ''}');
    final error = actionError;
    if (error != null) throw error;
    waiting.removeWhere((e) => e.id == recordId);
  }

  @override
  Future<void> reject(
    int recordId, {
    required String comment,
    bool reasonRequired = true,
  }) async {
    actions.add('reject:$recordId:$comment');
    final error = actionError;
    if (error != null) throw error;
    waiting.removeWhere((e) => e.id == recordId);
  }
}

/// Serves the four existing categories (and 404s everything else, e.g. ROR),
/// counting every `my_approvals_grouped` call. A request can be held back to
/// observe the state while a reload is still in flight.
class _OtherCategoriesServer {
  final Map<String, int> fetches = {
    'hr': 0,
    'rfq': 0,
    'invoice': 0,
    'petty_cash': 0,
  };
  final Map<String, Completer<void>> hold = {};
  final List<String> otherRequests = [];

  static const _keys = {
    'hr': 'human_resources',
    'rfq': 'rfq',
    'invoice': 'invoices',
    'petty_cash': 'petty_cash',
  };

  static final Map<String, List<Map<String, dynamic>>> _rows = {
    'hr': [
      {'id': 107, 'name': 'HR TEST 107'},
    ],
    'rfq': [
      {'id': 55, 'name': 'RFQ/TEST/55'},
    ],
    'invoice': [
      {'id': 107, 'name': 'INV/TEST/107', 'vendor': 'Sample Vendor'},
    ],
    'petty_cash': [
      {'id': 9, 'name': 'PC/TEST/9'},
    ],
  };

  late final MockClient client = MockClient((request) async {
    if (!request.url.path.endsWith('/api/my_approvals_grouped')) {
      otherRequests.add(request.url.path);
      return http.Response('{}', 404);
    }
    final params = (jsonDecode(request.body) as Map)['params'] as Map;
    final group = params['group_type'] as String;
    if (!fetches.containsKey(group)) {
      fail('Unexpected group_type $group (IT must use its own repository).');
    }
    fetches[group] = fetches[group]! + 1;
    final gate = hold.remove(group);
    if (gate != null) await gate.future;
    return http.Response(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'result': {
          'data': {_keys[group]!: _rows[group]},
        },
      }),
      200,
    );
  });
}

/// JSON-RPC server double for the IT Hardware endpoints, used through the real
/// [ItHardwareApprovalApi] and [RemoteItHardwareApprovalRepository]. Processing
/// an action removes the record, like the backend. Records every call and
/// counts `close()`.
class _ItServer extends http.BaseClient {
  final List<Map<String, dynamic>> waiting = [
    {
      'id': 107,
      'approval_type': 'it_hardware',
      'type': 'IT Hardware Request',
      'name': 'ITR/TEST/00107',
      'state': 'submitted',
      'state_label': 'Submitted',
      'employee_id': 501,
      'emp_name': 'SAMPLE EMPLOYEE A',
      'emp_id': '9001',
      'employee_image': false,
      'date': '2026-11-20',
      'create_date': '2026-11-20 08:15:00',
    },
    {
      'id': 108,
      'approval_type': 'it_hardware',
      'type': 'IT Hardware Request',
      'name': 'ITR/TEST/00108',
      'state': 'submitted',
      'state_label': 'Submitted',
      'employee_id': 502,
      'emp_name': 'SAMPLE EMPLOYEE B',
      'emp_id': '9002',
      'employee_image': false,
      'date': '2026-11-21',
      'create_date': '2026-11-21 09:30:00',
    },
  ];
  final List<String> calls = [];
  final List<Map<String, dynamic>> actionParams = [];
  final List<String> problems = [];
  int closeCount = 0;

  static http.Response _ok(Map<String, dynamic> data) => http.Response(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'result': {'status': 'success', 'data': data},
        }),
        200,
      );

  late final MockClient _inner = MockClient((request) async {
    final body = jsonDecode(request.body) as Map;
    final params = Map<String, dynamic>.from(body['params'] as Map);
    if (body['jsonrpc'] != '2.0' || body['method'] != 'call') {
      problems.add('bad envelope for ${request.url.path}');
    }
    if (request.headers['Authorization'] != 'Bearer unit-test-token') {
      problems.add('missing auth for ${request.url.path}');
    }
    switch (request.url.path) {
      case '/api/my_approvals_grouped':
        if (request.method != 'GET' || params['group_type'] != 'it_hardware') {
          problems.add('bad list request');
        }
        calls.add('list');
        return _ok({'it_hardware': List.of(waiting)});
      case '/api/v2/approvals/detail':
        final id = params['record_id'];
        if (request.method != 'POST' || id is! int) {
          problems.add('bad detail request');
        }
        calls.add('detail:$id');
        final row = waiting.firstWhere((r) => r['id'] == id);
        return _ok(
          itHardwareDetailData()
            ..['id'] = id
            ..['name'] = row['name']
            ..['emp_name'] = row['emp_name']
            ..['emp_id'] = row['emp_id']
            ..['employee_image'] = null,
        );
      case '/api/v2/approvals/action':
        calls.add('action:${params['action']}:${params['record_id']}');
        actionParams.add(params);
        waiting.removeWhere((r) => r['id'] == params['record_id']);
        return http.Response(itHardwareActionSuccessJson, 200);
    }
    problems.add('unexpected ${request.method} ${request.url.path}');
    return http.Response('{}', 404);
  });

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _inner.send(request);

  @override
  void close() => closeCount++;
}

/// A client that only counts `close()`.
class _TrackingClient extends http.BaseClient {
  int closeCount = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(
      Stream.value(
        utf8.encode(
            jsonEncode(itHardwareRpcSuccess({'it_hardware': <Object>[]}))),
      ),
      200,
    );
  }

  @override
  void close() => closeCount++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await SharedPref().instantiatePreferences();
  });

  setUp(ApprovalCountService.invalidateCache);

  Future<void> settle(WidgetTester tester, [int steps = 12]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpScreen(
    WidgetTester tester,
    ItHardwareApprovalRepository? repository, {
    ItHardwareApprovalRepository Function()? factory,
  }) async {
    tester.view.physicalSize = const Size(1170, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          timesheetApprovalEnabledProvider.overrideWith((ref) async => false),
        ],
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          minTextAdapt: true,
          builder: (_, __) => MaterialApp(
            home: ApprovalsScreen(
              itHardwareRepository: repository,
              itHardwareRepositoryFactory: factory,
              chromeBuilder: (_, title) => Text('chrome:$title'),
              signDocumentStream: () =>
                  Stream<List<TimesheetApproval>>.value(const []),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Finder card(String title) => find
      .descendant(
        of: find.byType(StatCounterCard),
        matching: find.text(title),
      )
      .first;

  Finder countOnCard(String title, String count) => find.descendant(
        of: find.ancestor(
          of: find.text(title),
          matching: find.byType(StatCounterCard),
        ),
        matching: find.text(count),
      );

  Future<void> openItSheet(WidgetTester tester) async {
    await tester.tap(card('IT Request'));
    await settle(tester, 6);
  }

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.tapAt(const Offset(195, 20));
    await settle(tester, 6);
  }

  Future<void> tearDownScreen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  Finder dialogButton(String label) => find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, label),
      );

  Future<void> rejectWith(WidgetTester tester, String reason) async {
    await tester.tap(find.text('Reject'));
    await settle(tester, 4);
    await tester.enterText(find.byType(TextField), reason);
    await tester.pump();
    await tester.tap(dialogButton('Reject'));
    await settle(tester, 8);
  }

  Future<void> withServer(
    _OtherCategoriesServer server,
    Future<void> Function() body,
  ) {
    return http.runWithClient(body, () => server.client);
  }

  testWidgets('journey: list, sheet, details, reject, refresh', (tester) async {
    final repository = _FakeItRepository();
    final server = _OtherCategoriesServer();

    await withServer(server, () async {
      await pumpScreen(tester, repository);

      // 1-2. IT requests are loaded once and counted on the IT card.
      expect(repository.waitingCalls, 1);
      expect(server.fetches.values, everyElement(1));
      expect(countOnCard('IT Request', '2'), findsOneWidget);

      // 3. The sheet lists the IT records.
      await openItSheet(tester);
      expect(find.text('ITR/TEST/00107'), findsOneWidget);
      expect(find.text('ITR/TEST/00108'), findsOneWidget);
      expect(find.textContaining('SAMPLE EMPLOYEE A'), findsOneWidget);
      expect(find.text('ID 9001'), findsOneWidget);

      // 4-5. Tapping a request opens its details, fetched exactly once.
      await tester.tap(find.text('ITR/TEST/00107'));
      await settle(tester, 8);
      expect(find.text('chrome:ITR/TEST/00107'), findsOneWidget);
      expect(find.text('Sample request notes'), findsOneWidget);
      expect(repository.detailCalls, 1);

      // 6. Reject runs exactly once.
      await rejectWith(tester, 'Not budgeted');
      expect(repository.actions, ['reject:107:Not budgeted']);

      // 7. Back on Waiting, the existing forced refresh reloaded every
      // category exactly once more, and IT once.
      expect(find.text('Sample request notes'), findsNothing);
      expect(repository.waitingCalls, 2);
      expect(repository.detailCalls, 1);
      expect(server.fetches.values, everyElement(2));

      // 8. The processed request is gone from the list.
      expect(find.text('ITR/TEST/00107'), findsNothing);
      expect(find.text('ITR/TEST/00108'), findsOneWidget);

      await closeSheet(tester);
      expect(countOnCard('IT Request', '1'), findsOneWidget);

      // 9. Other categories still show their own record 107.
      await tester.tap(card('Invoice'));
      await settle(tester, 6);
      expect(find.text('INV/TEST/107'), findsOneWidget);

      await tearDownScreen(tester);
    });
    expect(
        server.otherRequests.where((p) => p.contains('it_hardware')), isEmpty);
  });

  testWidgets(
      'IT optimistic removal leaves HR/Invoice 107 alone while the reload '
      'is still in flight', (tester) async {
    final repository = _FakeItRepository();
    final server = _OtherCategoriesServer();

    await withServer(server, () async {
      await pumpScreen(tester, repository);
      await openItSheet(tester);
      await tester.tap(find.text('ITR/TEST/00107'));
      await settle(tester, 8);

      // Hold the other categories' reload so only the optimistic removal of
      // IT 107 has happened.
      server.hold['invoice'] = Completer<void>();
      final release = server.hold['invoice']!;
      await rejectWith(tester, 'Not budgeted');

      // The records sheet repaints only once the awaited reload finishes, so
      // the IT row is not asserted here; what matters is that the optimistic
      // removal never touched another category's record 107.
      expect(repository.actions, ['reject:107:Not budgeted']);
      await closeSheet(tester);

      await tester.tap(card('Invoice'));
      await settle(tester, 6);
      expect(find.text('INV/TEST/107'), findsOneWidget);

      release.complete();
      await settle(tester, 6);
      expect(find.text('INV/TEST/107'), findsOneWidget);

      await tearDownScreen(tester);
    });
  });

  testWidgets('journey: approve is one tap and refreshes the list',
      (tester) async {
    final repository = _FakeItRepository();
    final server = _OtherCategoriesServer();

    await withServer(server, () async {
      await pumpScreen(tester, repository);
      await openItSheet(tester);
      await tester.tap(find.text('ITR/TEST/00108'));
      await settle(tester, 8);

      await tester.tap(find.text('Approve'));
      await settle(tester, 8);

      expect(find.byType(AlertDialog), findsNothing);
      expect(repository.actions, ['approve:108:']);
      expect(repository.waitingCalls, 2);
      expect(find.text('ITR/TEST/00108'), findsNothing);
      expect(find.text('ITR/TEST/00107'), findsOneWidget);

      await tearDownScreen(tester);
    });
  });

  group('error and cancellation paths', () {
    testWidgets(
        'a failed action reports the error, stays on the details '
        'and is not repeated automatically', (tester) async {
      final repository = _FakeItRepository()
        ..actionError = const ItHardwareApprovalException(
          ItHardwareApprovalErrorKind.server,
          'You cannot reject this request.',
          code: 'ACCESS_DENIED',
        );
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);
        await openItSheet(tester);
        await tester.tap(find.text('ITR/TEST/00107'));
        await settle(tester, 8);

        await rejectWith(tester, 'Not budgeted');
        expect(find.text('You cannot reject this request.'), findsOneWidget);
        expect(find.text('Sample request notes'), findsOneWidget);

        await settle(tester, 40);
        expect(repository.actions, hasLength(1));
        // No success, so no refresh was triggered.
        expect(repository.waitingCalls, 1);
        expect(server.fetches.values, everyElement(1));

        await tearDownScreen(tester);
      });
    });

    testWidgets(
        'cancelling the reason dialog sends nothing and refreshes '
        'nothing', (tester) async {
      final repository = _FakeItRepository();
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);
        await openItSheet(tester);
        await tester.tap(find.text('ITR/TEST/00107'));
        await settle(tester, 8);

        await tester.tap(find.text('Reject'));
        await settle(tester, 4);
        await tester.tap(find.text('Cancel'));
        await settle(tester, 6);

        expect(repository.actions, isEmpty);
        expect(repository.waitingCalls, 1);
        expect(find.text('Sample request notes'), findsOneWidget);

        await tearDownScreen(tester);
      });
    });

    testWidgets('a details error is readable and retried only on demand',
        (tester) async {
      final repository = _FakeItRepository()
        ..detailError = const ItHardwareApprovalException(
          ItHardwareApprovalErrorKind.http,
          'The server returned an error (HTTP 500). Please try again.',
          statusCode: 500,
        );
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);
        await openItSheet(tester);
        await tester.tap(find.text('ITR/TEST/00107'));
        await settle(tester, 8);

        expect(
          find.text(
              'The server returned an error (HTTP 500). Please try again.'),
          findsOneWidget,
        );
        await settle(tester, 30);
        expect(repository.detailCalls, 1);
        expect(repository.actions, isEmpty);

        repository.detailError = null;
        await tester.tap(find.text('Retry'));
        await settle(tester, 8);
        expect(repository.detailCalls, 2);
        expect(find.text('Sample request notes'), findsOneWidget);

        await tearDownScreen(tester);
      });
    });

    testWidgets(
        'closing the screen mid-journey does not act or rebuild '
        'afterwards', (tester) async {
      final repository = _FakeItRepository();
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);
        await tearDownScreen(tester);
        await tester.pump(const Duration(seconds: 2));

        expect(repository.actions, isEmpty);
        expect(tester.takeException(), isNull);
      });
    });
  });

  group('HTTP client ownership', () {
    testWidgets('disposing the screen never closes an injected client',
        (tester) async {
      final client = _TrackingClient();
      final repository = RemoteItHardwareApprovalRepository(
        ItHardwareApprovalApi(
          baseUri: Uri.parse('https://api.test.invalid'),
          client: client,
          tokenProvider: () => 'unit-test-token',
        ),
      );
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);
        await tearDownScreen(tester);
      });

      expect(client.closeCount, 0);
    });
  });

  group('IT count part', () {
    var ownerKey = 'employee:1';
    var countFetches = 0;

    setUp(() {
      ownerKey = 'employee:1';
      countFetches = 0;
      ItHardwareCountPart.debugReset();
      ItHardwareCountPart.debugConfigure(
        enabled: () => true,
        ownerKey: () => ownerKey,
        // The Waiting screen must publish its own count; the count service's
        // own IT request is never expected here.
        fetcher: () {
          countFetches++;
          return Completer<int>().future;
        },
      );
    });

    tearDown(() {
      ItHardwareCountPart.debugReset();
      ApprovalCountService.invalidateCache();
    });

    testWidgets('a successful load publishes the IT count', (tester) async {
      final repository = _FakeItRepository();
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);

        expect(ItHardwareCountPart.isKnown, isTrue);
        expect(ItHardwareCountPart.cached, 2);
        expect(countFetches, 0);

        await tearDownScreen(tester);
      });
    });

    testWidgets('a reject lowers the badge by exactly one (no double count)',
        (tester) async {
      final repository = _FakeItRepository();
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);
        final before = ApprovalCountService.cachedCount!;

        await openItSheet(tester);
        await tester.tap(find.text('ITR/TEST/00107'));
        await settle(tester, 8);
        await rejectWith(tester, 'Not budgeted');

        expect(ItHardwareCountPart.cached, 1);
        expect(ApprovalCountService.cachedCount, before - 1);
        expect(countFetches, 0);

        await tearDownScreen(tester);
      });
    });

    testWidgets('an approve lowers the badge by exactly one', (tester) async {
      final repository = _FakeItRepository();
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);
        final before = ApprovalCountService.cachedCount!;

        await openItSheet(tester);
        await tester.tap(find.text('ITR/TEST/00108'));
        await settle(tester, 8);
        await tester.tap(find.text('Approve'));
        await settle(tester, 8);

        expect(ItHardwareCountPart.cached, 1);
        expect(ApprovalCountService.cachedCount, before - 1);

        await tearDownScreen(tester);
      });
    });

    testWidgets('a failed IT list load never publishes a zero', (tester) async {
      final repository = _FakeItRepository()
        ..waitingError = const ItHardwareApprovalException(
          ItHardwareApprovalErrorKind.http,
          'The server returned an error (HTTP 500). Please try again.',
          statusCode: 500,
        );
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);

        expect(ItHardwareCountPart.isKnown, isFalse);
        expect(ItHardwareCountPart.cached, 0);

        await tearDownScreen(tester);
      });
    });

    testWidgets('a failed reload keeps the last known IT count',
        (tester) async {
      final repository = _FakeItRepository();
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);
        expect(ItHardwareCountPart.cached, 2);

        repository.waitingError = const ItHardwareApprovalException(
          ItHardwareApprovalErrorKind.network,
          'Could not reach the server. Check your connection and try again.',
        );
        await openItSheet(tester);
        await tester.tap(find.text('ITR/TEST/00107'));
        await settle(tester, 8);
        await rejectWith(tester, 'Not budgeted');

        // The local removal published 1; the failed reload did not reset it.
        expect(ItHardwareCountPart.isKnown, isTrue);
        expect(ItHardwareCountPart.cached, 1);

        await tearDownScreen(tester);
      });
    });

    testWidgets('a list result for a different employee is not published',
        (tester) async {
      final repository = _FakeItRepository()..waitingGate = Completer<void>();
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);
        expect(ItHardwareCountPart.isKnown, isFalse);

        ownerKey = 'employee:2'; // signed out / switched while loading
        repository.waitingGate!.complete();
        await settle(tester, 6);

        expect(ItHardwareCountPart.isKnown, isFalse);
        expect(ItHardwareCountPart.cached, 0);

        await tearDownScreen(tester);
      });
    });

    testWidgets('invalidation and a resume refresh keep IT without a request',
        (tester) async {
      final repository = _FakeItRepository();
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);
        await tearDownScreen(tester);

        ApprovalCountService.invalidateCache();
        expect(ApprovalCountService.cachedCountOrZero, greaterThanOrEqualTo(2));

        final total = await ApprovalCountService.getTotalApprovalCount();

        // No login token in this test, so only the IT part is added; the
        // point is that it survives and needs no request.
        expect(total, 2);
        expect(ItHardwareCountPart.cached, 2);
        expect(countFetches, 0);
        expect(server.otherRequests.where((p) => p.contains('it_hardware')),
            isEmpty);
      });
    });
  });

  group('real repository over mocked JSON-RPC', () {
    testWidgets('list, details, reject and refresh through the real API',
        (tester) async {
      final itServer = _ItServer();
      final repository = RemoteItHardwareApprovalRepository(
        ItHardwareApprovalApi(
          baseUri: Uri.parse('https://api.test.invalid'),
          client: itServer,
          tokenProvider: () => 'unit-test-token',
        ),
      );
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(tester, repository);
        expect(itServer.calls, ['list']);
        expect(countOnCard('IT Request', '2'), findsOneWidget);

        await openItSheet(tester);
        expect(find.text('ITR/TEST/00107'), findsOneWidget);
        expect(find.text('ITR/TEST/00108'), findsOneWidget);
        expect(find.text('ID 9001'), findsOneWidget);
        expect(find.text('SUBMITTED'), findsNWidgets(2));

        await tester.tap(find.text('ITR/TEST/00107'));
        await settle(tester, 8);
        expect(find.text('chrome:ITR/TEST/00107'), findsOneWidget);
        expect(find.text('Sample request notes'), findsOneWidget);
        expect(itServer.calls, ['list', 'detail:107']);

        await rejectWith(tester, 'Not budgeted');

        expect(itServer.actionParams.single, {
          'type': 'it_hardware',
          'record_id': 107,
          'action': 'reject',
          'comment': 'Not budgeted',
        });
        // Exactly: initial list, one detail, one action, one refresh.
        expect(
          itServer.calls,
          ['list', 'detail:107', 'action:reject:107', 'list'],
        );
        expect(find.text('ITR/TEST/00107'), findsNothing);
        expect(find.text('ITR/TEST/00108'), findsOneWidget);

        await closeSheet(tester);
        expect(countOnCard('IT Request', '1'), findsOneWidget);

        await tearDownScreen(tester);
      });

      expect(itServer.problems, isEmpty);
      // The repository was injected, so the screen never closes its client.
      expect(itServer.closeCount, 0);
    });
  });

  group('factory-created client lifecycle', () {
    testWidgets(
        'details borrow the client; disposing the screen closes it '
        'exactly once', (tester) async {
      await SharedPref.sharedPreferences.setString(
        'loginResponse',
        jsonEncode({
          'result': {
            'token': 'unit-test-token',
            'data': {'employee_id': 1},
          },
        }),
      );
      addTearDown(() => SharedPref.sharedPreferences.remove('loginResponse'));
      final itServer = _ItServer();
      final server = _OtherCategoriesServer();

      await withServer(server, () async {
        await pumpScreen(
          tester,
          null,
          factory: () => createItHardwareApprovalRepository(
            enabled: true,
            clientFactory: () => itServer,
          ),
        );
        expect(itServer.calls, ['list']);

        await openItSheet(tester);
        await tester.tap(find.text('ITR/TEST/00107'));
        await settle(tester, 8);
        expect(itServer.calls, ['list', 'detail:107']);

        await tester.binding.handlePopRoute(); // leave the details screen
        await settle(tester, 6);
        expect(find.text('Sample request notes'), findsNothing);
        expect(itServer.closeCount, 0);

        await tearDownScreen(tester);
        expect(itServer.closeCount, 1);

        await tester.pump(const Duration(seconds: 1));
        expect(itServer.closeCount, 1);
      });

      expect(itServer.problems, isEmpty);
    });
  });
}
