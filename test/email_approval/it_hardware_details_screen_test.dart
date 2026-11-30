import 'dart:async';

import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_approval_api.dart';
import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_request_repository.dart';
import 'package:el_race/ui/presentation/Email%20Approval/models/it_hardware_approval.dart';
import 'package:el_race/ui/presentation/Email%20Approval/screens/it_hardware_request_details_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import '../fixtures/it_hardware_approval_fixtures.dart';

class _ApproveCall {
  const _ApproveCall(this.id, this.comment, this.commentRequired);
  final int id;
  final String? comment;
  final bool commentRequired;
}

class _RejectCall {
  const _RejectCall(this.id, this.comment, this.reasonRequired);
  final int id;
  final String comment;
  final bool reasonRequired;
}

class _FakeRepository implements ItHardwareApprovalRepository {
  _FakeRepository(this.data);

  Map<String, dynamic> data;
  Object? detailError;
  Object? actionError;
  Completer<void>? actionGate;
  Completer<ItHardwareApprovalDetail>? detailGate;

  int detailCalls = 0;
  int waitingCalls = 0;
  final approvals = <_ApproveCall>[];
  final rejections = <_RejectCall>[];

  @override
  Future<List<ItHardwareApprovalItem>> fetchWaiting() async {
    waitingCalls++;
    return const [];
  }

  @override
  Future<ItHardwareApprovalDetail> fetchDetail(int recordId) {
    detailCalls++;
    final gate = detailGate;
    if (gate != null) return gate.future;
    final error = detailError;
    if (error != null) return Future.error(error);
    return Future.value(ItHardwareApprovalDetail.fromJson(data));
  }

  @override
  Future<void> approve(
    int recordId, {
    String? comment,
    bool commentRequired = false,
  }) async {
    approvals.add(_ApproveCall(recordId, comment, commentRequired));
    final gate = actionGate;
    if (gate != null) await gate.future;
    final error = actionError;
    if (error != null) throw error;
  }

  @override
  Future<void> reject(
    int recordId, {
    required String comment,
    bool reasonRequired = true,
  }) async {
    rejections.add(_RejectCall(recordId, comment, reasonRequired));
    final gate = actionGate;
    if (gate != null) await gate.future;
    final error = actionError;
    if (error != null) throw error;
  }
}

/// Detail data without a network image, with the permission flags set.
Map<String, dynamic> _detail({
  bool canApprove = true,
  bool canReject = true,
  bool approveCommentRequired = false,
  bool rejectReasonRequired = true,
}) {
  return itHardwareDetailData()
    ..['employee_image'] = null
    ..['can_approve'] = canApprove
    ..['can_reject'] = canReject
    ..['approve_comment_required'] = approveCommentRequired
    ..['reject_reason_required'] = rejectReasonRequired;
}

Finder _dialogButton(String label) => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(FilledButton, label),
    );

bool _enabled(WidgetTester tester, Finder button) =>
    tester.widget<FilledButton>(button).onPressed != null;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  bool? popResult;
  var popped = false;

  Future<void> openScreen(
    WidgetTester tester,
    _FakeRepository repository,
  ) async {
    popResult = null;
    popped = false;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        minTextAdapt: true,
        builder: (_, __) => MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    popResult = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => ItHardwareRequestDetailsScreen(
                          requestId: 9001,
                          repository: repository,
                          chromeBuilder: (chromeContext, title) => Row(
                            children: [
                              Text('chrome:$title'),
                              // Mirrors the real header: back uses maybePop.
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(chromeContext).maybePop(),
                                child: const Text('header back'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                    popped = true;
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  group('loading and content', () {
    testWidgets('shows a spinner while loading, then the details',
        (tester) async {
      final repository = _FakeRepository(_detail())
        ..detailGate = Completer<ItHardwareApprovalDetail>();

      await openScreen(tester, repository);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      repository.detailGate!.complete(
        ItHardwareApprovalDetail.fromJson(repository.data),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('SAMPLE EMPLOYEE ONE'), findsWidgets);
    });

    testWidgets('renders reference, state, employee, date, type and notes',
        (tester) async {
      final repository = _FakeRepository(_detail());

      await openScreen(tester, repository);

      expect(find.text('ITR/TEST/09001'), findsWidgets);
      expect(find.text('Submitted'), findsWidgets);
      expect(find.text('SAMPLE EMPLOYEE ONE'), findsWidgets);
      expect(find.text('9501'), findsOneWidget);
      expect(find.text('2026-11-20'), findsOneWidget);
      expect(find.text('IT Hardware Request'), findsOneWidget);
      expect(find.text('Sample request notes'), findsOneWidget);
    });

    testWidgets('renders approval steps from the confirmed fields',
        (tester) async {
      final repository = _FakeRepository(_detail());

      await openScreen(tester, repository);
      await tester.scrollUntilVisible(
        find.text('Sample Delegate'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text('Sample approver step'), findsOneWidget);
      expect(find.text('Sample Approver'), findsOneWidget);
      expect(find.text('Sample approval comment'), findsOneWidget);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('Sample Delegate'), findsOneWidget);
      expect(find.text('Skipped'), findsOneWidget);
    });

    testWidgets('renders hardware lines by hardware_type only', (tester) async {
      final repository = _FakeRepository(_detail());

      await openScreen(tester, repository);
      await tester.scrollUntilVisible(
        find.text('Item 2'),
        300,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text('Item 1'), findsOneWidget);
      expect(find.text('Item 2'), findsOneWidget);
      expect(find.text('Hardware Type'), findsNWidgets(2));
      expect(find.text('laptop'), findsNWidgets(2));
      expect(find.text('Quantity'), findsNothing);
      expect(find.text('Specifications'), findsNothing);
    });

    testWidgets('does not show a project when it is absent', (tester) async {
      final repository = _FakeRepository(_detail());

      await openScreen(tester, repository);

      expect(find.text('Project'), findsNothing);
    });

    testWidgets('loads the detail exactly once', (tester) async {
      final repository = _FakeRepository(_detail());

      await openScreen(tester, repository);
      await tester.pump(const Duration(seconds: 1));

      expect(repository.detailCalls, 1);
      expect(repository.waitingCalls, 0);
    });
  });

  group('errors', () {
    testWidgets('shows the readable API message and retries on demand',
        (tester) async {
      final repository = _FakeRepository(_detail())
        ..detailError = const ItHardwareApprovalException(
          ItHardwareApprovalErrorKind.http,
          'The server returned an error (HTTP 500). Please try again.',
          statusCode: 500,
        );

      await openScreen(tester, repository);

      expect(
        find.text('The server returned an error (HTTP 500). Please try again.'),
        findsOneWidget,
      );
      expect(repository.detailCalls, 1);

      repository.detailError = null;
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(repository.detailCalls, 2);
      expect(find.text('SAMPLE EMPLOYEE ONE'), findsWidgets);
    });

    testWidgets('unexpected errors never expose the raw exception text',
        (tester) async {
      final repository = _FakeRepository(_detail())
        ..detailError = StateError('secret internal detail');

      await openScreen(tester, repository);

      expect(
        find.text('Something went wrong. Please try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('secret internal detail'), findsNothing);
    });
  });

  group('permission-controlled actions', () {
    testWidgets('both permitted: both buttons are shown', (tester) async {
      await openScreen(tester, _FakeRepository(_detail()));

      expect(find.text('Approve'), findsOneWidget);
      expect(find.text('Reject'), findsOneWidget);
    });

    testWidgets('only approve permitted', (tester) async {
      await openScreen(
        tester,
        _FakeRepository(_detail(canReject: false)),
      );

      expect(find.text('Approve'), findsOneWidget);
      expect(find.text('Reject'), findsNothing);
    });

    testWidgets('only reject permitted', (tester) async {
      await openScreen(
        tester,
        _FakeRepository(_detail(canApprove: false)),
      );

      expect(find.text('Reject'), findsOneWidget);
      expect(find.text('Approve'), findsNothing);
    });

    testWidgets('neither permitted: the action bar is hidden', (tester) async {
      await openScreen(
        tester,
        _FakeRepository(_detail(canApprove: false, canReject: false)),
      );

      expect(find.text('Approve'), findsNothing);
      expect(find.text('Reject'), findsNothing);
      expect(find.text('SAMPLE EMPLOYEE ONE'), findsWidgets);
    });

    testWidgets('a rejected request has no actions', (tester) async {
      final repository = _FakeRepository(
          itHardwareRejectedDetailData()..['employee_image'] = null);

      await openScreen(tester, repository);

      expect(find.text('Approve'), findsNothing);
      expect(find.text('Reject'), findsNothing);
      expect(find.text('Rejected'), findsWidgets);
    });
  });

  group('approve', () {
    testWidgets('is one tap without a dialog when no comment is required',
        (tester) async {
      final repository = _FakeRepository(_detail());
      await openScreen(tester, repository);

      await tester.tap(find.text('Approve'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(AlertDialog), findsNothing);
      expect(repository.approvals, hasLength(1));
      expect(repository.approvals.single.id, 9001);
      expect(repository.approvals.single.comment, isNull);
      expect(repository.approvals.single.commentRequired, isFalse);
      expect(popped, isTrue);
      expect(popResult, isTrue);
      expect(repository.detailCalls, 1);
    });

    testWidgets('asks for a comment only when approve_comment_required',
        (tester) async {
      final repository = _FakeRepository(_detail(approveCommentRequired: true));
      await openScreen(tester, repository);

      await tester.tap(find.text('Approve'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Approval Comment'), findsOneWidget);
      expect(_enabled(tester, _dialogButton('Approve')), isFalse);

      await tester.enterText(find.byType(TextField), '  Looks good  ');
      await tester.pump();
      expect(_enabled(tester, _dialogButton('Approve')), isTrue);

      await tester.tap(_dialogButton('Approve'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(repository.approvals, hasLength(1));
      expect(repository.approvals.single.comment, 'Looks good');
      expect(repository.approvals.single.commentRequired, isTrue);
      expect(popResult, isTrue);
    });

    testWidgets('cancelling the required comment sends nothing',
        (tester) async {
      final repository = _FakeRepository(_detail(approveCommentRequired: true));
      await openScreen(tester, repository);

      await tester.tap(find.text('Approve'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repository.approvals, isEmpty);
      expect(popped, isFalse);
    });
  });

  group('reject', () {
    testWidgets('requires a reason when reject_reason_required',
        (tester) async {
      final repository = _FakeRepository(_detail());
      await openScreen(tester, repository);

      await tester.tap(find.text('Reject'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Reject Comment'), findsOneWidget);
      expect(_enabled(tester, _dialogButton('Reject')), isFalse);

      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(_enabled(tester, _dialogButton('Reject')), isFalse);

      await tester.enterText(find.byType(TextField), ' Not budgeted ');
      await tester.pump();
      expect(_enabled(tester, _dialogButton('Reject')), isTrue);

      await tester.tap(_dialogButton('Reject'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(repository.rejections, hasLength(1));
      expect(repository.rejections.single.id, 9001);
      expect(repository.rejections.single.comment, 'Not budgeted');
      expect(repository.rejections.single.reasonRequired, isTrue);
      expect(popResult, isTrue);
    });

    testWidgets('cancel sends nothing', (tester) async {
      final repository = _FakeRepository(_detail());
      await openScreen(tester, repository);

      await tester.tap(find.text('Reject'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repository.rejections, isEmpty);
      expect(popped, isFalse);
    });

    testWidgets('the reason is optional when the flag says so', (tester) async {
      final repository = _FakeRepository(_detail(rejectReasonRequired: false));
      await openScreen(tester, repository);

      await tester.tap(find.text('Reject'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(_enabled(tester, _dialogButton('Reject')), isTrue);
      await tester.tap(_dialogButton('Reject'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(repository.rejections.single.comment, '');
      expect(repository.rejections.single.reasonRequired, isFalse);
      expect(popResult, isTrue);
    });
  });

  group('failures', () {
    testWidgets(
        'a failed approve shows the message, stays open and is not retried',
        (tester) async {
      final repository = _FakeRepository(_detail())
        ..actionError = const ItHardwareApprovalException(
          ItHardwareApprovalErrorKind.server,
          'You cannot approve this request.',
          code: 'ACCESS_DENIED',
        );
      await openScreen(tester, repository);

      await tester.tap(find.text('Approve'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('You cannot approve this request.'), findsOneWidget);
      expect(repository.approvals, hasLength(1));
      expect(popped, isFalse);
      expect(find.text('Approve'), findsOneWidget);

      // The user may try again; nothing is retried automatically.
      await tester.pump(const Duration(seconds: 5));
      expect(repository.approvals, hasLength(1));
    });

    testWidgets('unexpected action errors show a generic message',
        (tester) async {
      final repository = _FakeRepository(_detail())
        ..actionError = StateError('secret internal detail');
      await openScreen(tester, repository);

      await tester.tap(find.text('Approve'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.text('Something went wrong. Please try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('secret internal detail'), findsNothing);
    });

    testWidgets('a failed reject keeps the screen and re-enables the buttons',
        (tester) async {
      final repository = _FakeRepository(_detail())
        ..actionError = const ItHardwareApprovalException(
          ItHardwareApprovalErrorKind.validation,
          'A rejection reason is required.',
          code: 'VALIDATION_ERROR',
        );
      await openScreen(tester, repository);

      await tester.tap(find.text('Reject'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(find.byType(TextField), 'reason');
      await tester.pump();
      await tester.tap(_dialogButton('Reject'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('A rejection reason is required.'), findsOneWidget);
      expect(popped, isFalse);
      expect(repository.rejections, hasLength(1));

      // The failure SnackBar covers the action bar until it times out.
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 500));

      repository.actionError = null;
      await tester.tap(find.text('Approve'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(repository.approvals, hasLength(1));
      expect(popResult, isTrue);
    });
  });

  group('navigation while an action is in flight', () {
    Future<void> tapApprove(WidgetTester tester) async {
      await tester.tap(find.text('Approve'));
      await tester.pump();
    }

    testWidgets('system back and the header back are blocked while pending',
        (tester) async {
      final repository = _FakeRepository(_detail())
        ..actionGate = Completer<void>();
      await openScreen(tester, repository);

      await tapApprove(tester);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('header back'));
      await tester.pump(const Duration(milliseconds: 400));

      expect(popped, isFalse);
      expect(find.text('Sample request notes'), findsOneWidget);

      repository.actionGate!.complete();
      await tester.pump(const Duration(milliseconds: 400));
      expect(popResult, isTrue);
    });

    testWidgets('back works again after a failed action', (tester) async {
      final repository = _FakeRepository(_detail())
        ..actionGate = Completer<void>()
        ..actionError = const ItHardwareApprovalException(
          ItHardwareApprovalErrorKind.server,
          'You cannot approve this request.',
        );
      await openScreen(tester, repository);

      await tapApprove(tester);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
      expect(popped, isFalse);

      repository.actionGate!.complete();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('You cannot approve this request.'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));

      expect(popped, isTrue);
      expect(popResult, isNull);
      expect(repository.approvals, hasLength(1));
    });

    testWidgets('the header back works again after a failed action',
        (tester) async {
      final repository = _FakeRepository(_detail())
        ..actionError = const ItHardwareApprovalException(
          ItHardwareApprovalErrorKind.network,
          'Could not reach the server. Check your connection and try again.',
        );
      await openScreen(tester, repository);

      await tapApprove(tester);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('header back'));
      await tester.pump(const Duration(milliseconds: 400));

      expect(popped, isTrue);
      expect(popResult, isNull);
    });

    testWidgets('a successful action still returns true', (tester) async {
      final repository = _FakeRepository(_detail())
        ..actionGate = Completer<void>();
      await openScreen(tester, repository);

      await tapApprove(tester);
      repository.actionGate!.complete();
      await tester.pump(const Duration(milliseconds: 400));

      expect(popped, isTrue);
      expect(popResult, isTrue);
    });

    testWidgets('the action runs exactly once despite repeated taps and backs',
        (tester) async {
      final repository = _FakeRepository(_detail())
        ..actionGate = Completer<void>();
      await openScreen(tester, repository);

      await tapApprove(tester);
      await tester.tap(find.text('Approve'), warnIfMissed: false);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.tap(find.text('Approve'), warnIfMissed: false);
      await tester.pump();

      repository.actionGate!.complete();
      await tester.pump(const Duration(milliseconds: 400));

      expect(repository.approvals, hasLength(1));
      expect(popResult, isTrue);
    });
  });
}
