import 'package:el_race/ui/presentation/Email%20Approval/widgets/approval_rejected_banner.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _form(List<String> statuses, {Map<String, dynamic>? extra}) {
  return {
    'approvals': [
      for (final s in statuses) {'id': 1, 'name': 'X', 'validation_status': s},
    ],
    ...?extra,
  };
}

void main() {
  group('ApprovalAlreadyApprovedBanner.isAlreadyApproved', () {
    test('true when every review step is approved', () {
      expect(
        ApprovalAlreadyApprovedBanner.isAlreadyApproved(
            _form(['approved', 'approved'])),
        isTrue,
      );
    });

    test('false while a step is still pending or waiting', () {
      expect(
        ApprovalAlreadyApprovedBanner.isAlreadyApproved(
            _form(['approved', 'pending'])),
        isFalse,
      );
      expect(
        ApprovalAlreadyApprovedBanner.isAlreadyApproved(
            _form(['approved', 'waiting'])),
        isFalse,
      );
    });

    test('false without review steps or without the approvals key', () {
      expect(ApprovalAlreadyApprovedBanner.isAlreadyApproved(_form([])), isFalse);
      expect(ApprovalAlreadyApprovedBanner.isAlreadyApproved({}), isFalse);
    });

    test('false when the request is rejected', () {
      expect(
        ApprovalAlreadyApprovedBanner.isAlreadyApproved(
            _form(['approved'], extra: {'rejected': true})),
        isFalse,
      );
      expect(
        ApprovalAlreadyApprovedBanner.isAlreadyApproved(
            _form(['approved', 'rejected'])),
        isFalse,
      );
    });
  });
}
