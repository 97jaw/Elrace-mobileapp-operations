import 'dart:async';
import 'dart:convert';

import 'package:el_race/core/services/approval_count_service.dart';
import 'package:el_race/core/services/it_hardware_count_part.dart';
import 'package:el_race/core/utils/shared_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _login({int employeeId = 1, String token = 'unit-test-token'}) =>
    jsonEncode({
      'result': {
        'token': token,
        'data': {'employee_id': employeeId},
      },
    });

void main() {
  var enabled = true;
  String? owner = 'employee:1';
  var clock = DateTime(2026, 1, 1, 12);
  late List<Completer<int>> itFetches;
  late int notifications;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'loginResponse': _login(),
    });
    await SharedPref().instantiatePreferences();
  });

  setUp(() async {
    enabled = true;
    owner = 'employee:1';
    clock = DateTime(2026, 1, 1, 12);
    itFetches = [];
    notifications = 0;
    await SharedPref.sharedPreferences.setString('loginResponse', _login());
    ItHardwareCountPart.debugReset();
    ItHardwareCountPart.debugConfigure(
      enabled: () => enabled,
      ownerKey: () => owner,
      fetcher: () {
        final completer = Completer<int>();
        itFetches.add(completer);
        return completer.future;
      },
      now: () => clock,
    );
    ApprovalCountService.invalidateCache();
    ApprovalCountService.clearSignDocumentPart();
    ApprovalCountService.removeListener(#svc_test);
  });

  tearDown(() {
    ApprovalCountService.removeListener(#svc_test);
    ItHardwareCountPart.debugReset();
    ApprovalCountService.invalidateCache();
    ApprovalCountService.clearSignDocumentPart();
  });

  void countNotifications() {
    ApprovalCountService.addListener(#svc_test, () => notifications++);
  }

  group('total composition', () {
    test('Odoo + Sign Document + IT, each counted once', () {
      ApprovalCountService.updateCachedCount(10);
      ApprovalCountService.updateSignDocumentCount(2);
      ItHardwareCountPart.update(3);

      expect(ApprovalCountService.cachedCount, 15);
      expect(ApprovalCountService.cachedCountOrZero, 15);
    });

    test('the Odoo part no longer carries IT, so nothing is double counted',
        () {
      ApprovalCountService.updateCachedCount(10);
      ItHardwareCountPart.update(3);
      expect(ApprovalCountService.cachedCount, 13);

      ItHardwareCountPart.update(2);
      expect(ApprovalCountService.cachedCount, 12);
    });

    test('Sign Document handling is unchanged (flag off contributes 0)', () {
      ApprovalCountService.updateCachedCount(10);
      ApprovalCountService.updateSignDocumentCount(4, flagOn: false);
      ItHardwareCountPart.update(3);

      expect(ApprovalCountService.cachedCount, 13);
    });

    test('an unknown IT count adds nothing', () {
      ApprovalCountService.updateCachedCount(10);
      ApprovalCountService.updateSignDocumentCount(2);

      expect(ApprovalCountService.cachedCount, 12);
      expect(ItHardwareCountPart.isKnown, isFalse);
    });

    test('flag off: totals are exactly the previous Odoo + Sign Document', () {
      enabled = false;
      ApprovalCountService.updateCachedCount(10);
      ApprovalCountService.updateSignDocumentCount(2);
      ItHardwareCountPart.update(3);

      expect(ApprovalCountService.cachedCount, 12);
      expect(ApprovalCountService.cachedCountOrZero, 12);
    });
  });

  group('invalidation', () {
    test('invalidating the Odoo cache keeps the IT part', () {
      ApprovalCountService.updateCachedCount(10);
      ApprovalCountService.updateSignDocumentCount(2);
      ItHardwareCountPart.update(3);

      ApprovalCountService.invalidateCache();

      expect(ApprovalCountService.cachedCount, isNull);
      expect(ApprovalCountService.cachedCountOrZero, 5);
      expect(ItHardwareCountPart.cached, 3);
    });

    test('repeated invalidation and resume reads cause no IT request',
        () async {
      ItHardwareCountPart.update(3);

      for (var i = 0; i < 5; i++) {
        ApprovalCountService.invalidateCache();
        ApprovalCountService.updateCachedCount(10);
        expect(await ApprovalCountService.getTotalApprovalCount(), 13);
      }

      expect(itFetches, isEmpty);
    });
  });

  group('non-blocking IT refresh (cache hit)', () {
    test('1. the total resolves while the IT request is still pending',
        () async {
      ApprovalCountService.updateCachedCount(10);
      ApprovalCountService.updateSignDocumentCount(2);

      final total = await ApprovalCountService.getTotalApprovalCount();

      expect(total, 12); // IT still unknown, so it adds 0
      expect(itFetches, hasLength(1));
      expect(itFetches.single.isCompleted, isFalse);
    });

    test('2. IT completion updates the badge through one notification',
        () async {
      ApprovalCountService.updateCachedCount(10);
      countNotifications();
      await ApprovalCountService.getTotalApprovalCount();

      itFetches.single.complete(4);
      await pumpEventQueue();

      expect(notifications, 1);
      expect(ApprovalCountService.cachedCountOrZero, 14);
      expect(await ApprovalCountService.getTotalApprovalCount(), 14);
      expect(itFetches, hasLength(1));
    });

    test('a header re-reading on notification does not loop', () async {
      ApprovalCountService.updateCachedCount(10);
      final seen = <int>[];
      ApprovalCountService.addListener(#svc_test, () async {
        notifications++;
        seen.add(await ApprovalCountService.getTotalApprovalCount());
      });
      await ApprovalCountService.getTotalApprovalCount();

      itFetches.single.complete(4);
      await pumpEventQueue();

      expect(notifications, 1);
      expect(seen, [14]);
      expect(itFetches, hasLength(1));
    });

    test('3. concurrent header requests share one IT fetch', () async {
      ApprovalCountService.updateCachedCount(10);

      final totals = await Future.wait(
        List.generate(5, (_) => ApprovalCountService.getTotalApprovalCount()),
      );

      expect(totals, everyElement(10));
      expect(itFetches, hasLength(1));
    });

    test('no second request inside the freshness window, one after it',
        () async {
      ApprovalCountService.updateCachedCount(10);
      await ApprovalCountService.getTotalApprovalCount();
      itFetches.single.complete(4);
      await pumpEventQueue();

      clock = clock.add(const Duration(seconds: 29));
      await ApprovalCountService.getTotalApprovalCount();
      expect(itFetches, hasLength(1));

      clock = clock.add(const Duration(seconds: 2));
      expect(await ApprovalCountService.getTotalApprovalCount(), 14);
      expect(itFetches, hasLength(2));
    });

    test('4. a stale IT response cannot overwrite a newer local value',
        () async {
      ApprovalCountService.updateCachedCount(10);
      await ApprovalCountService.getTotalApprovalCount();

      ItHardwareCountPart.update(5); // local approve / reject result
      itFetches.single.complete(9); // older response
      await pumpEventQueue();

      expect(ApprovalCountService.cachedCountOrZero, 15);
      expect(await ApprovalCountService.getTotalApprovalCount(), 15);
    });

    test('a failed IT refresh keeps the last known value', () async {
      ApprovalCountService.updateCachedCount(10);
      ItHardwareCountPart.update(3);
      clock = clock.add(const Duration(seconds: 31));

      expect(await ApprovalCountService.getTotalApprovalCount(), 13);
      itFetches.single.completeError(StateError('network'));
      await pumpEventQueue();

      expect(await ApprovalCountService.getTotalApprovalCount(), 13);
    });

    test('6. flag off: the cache-hit total is unchanged and makes no request',
        () async {
      enabled = false;
      ApprovalCountService.updateCachedCount(10);
      ApprovalCountService.updateSignDocumentCount(2);

      expect(await ApprovalCountService.getTotalApprovalCount(), 12);
      expect(itFetches, isEmpty);
    });
  });

  group('non-blocking IT refresh (cache miss)', () {
    late List<String> groupTypes;
    Completer<void>? holdOdoo;

    http.Client oldCategoriesServer() => MockClient((request) async {
          final params = (jsonDecode(request.body) as Map)['params'] as Map;
          final group = params['group_type'] as String;
          groupTypes.add(group);
          final gate = holdOdoo;
          if (gate != null) await gate.future;
          const keys = {
            'hr': 'human_resources',
            'rfq': 'rfq',
            'invoice': 'invoices',
            'petty_cash': 'petty_cash',
          };
          final rows =
              {'hr': 1, 'rfq': 2, 'invoice': 3, 'petty_cash': 4}[group]!;
          return http.Response(
            jsonEncode({
              'result': {
                'data': {
                  keys[group]!: List.generate(rows, (i) => {'id': i}),
                },
              },
            }),
            200,
          );
        });

    setUp(() {
      groupTypes = [];
      holdOdoo = null;
    });

    test('keeps the four-category fetch and does not wait for IT', () async {
      ApprovalCountService.updateSignDocumentCount(2);

      final total = await http.runWithClient(
        ApprovalCountService.getTotalApprovalCount,
        oldCategoriesServer,
      );

      expect(total, 1 + 2 + 3 + 4 + 2);
      expect(itFetches, hasLength(1));
      expect(itFetches.single.isCompleted, isFalse);
      expect(groupTypes.toSet(), {'hr', 'rfq', 'invoice', 'petty_cash'});
      expect(groupTypes, hasLength(4));
    });

    test('5. an IT update during the Odoo refresh is in the final total',
        () async {
      ItHardwareCountPart.update(3);
      holdOdoo = Completer<void>();

      final total = http.runWithClient(
        ApprovalCountService.getTotalApprovalCount,
        oldCategoriesServer,
      );
      await pumpEventQueue();

      ItHardwareCountPart.update(7); // published while Odoo is still loading
      holdOdoo!.complete();

      expect(await total, 10 + 7);
    });

    test('an IT refresh finishing during the Odoo refresh is in the total',
        () async {
      holdOdoo = Completer<void>();
      countNotifications();

      final total = http.runWithClient(
        ApprovalCountService.getTotalApprovalCount,
        oldCategoriesServer,
      );
      await pumpEventQueue();
      itFetches.single.complete(6);
      await pumpEventQueue();

      // Suppressed while the Odoo part is invalidated; the pending total
      // reads the new value when it returns.
      expect(notifications, 0);

      holdOdoo!.complete();
      expect(await total, 10 + 6);
    });

    test('6. flag off: same four requests and the same total as before',
        () async {
      enabled = false;

      final total = await http.runWithClient(
        ApprovalCountService.getTotalApprovalCount,
        oldCategoriesServer,
      );

      expect(total, 10);
      expect(groupTypes, hasLength(4));
      expect(itFetches, isEmpty);
    });
  });

  group('default owner key (memoised, no token cached)', () {
    setUp(() {
      ItHardwareCountPart.debugReset();
      ItHardwareCountPart.debugConfigure(enabled: () => true);
    });

    test('is derived from the stored employee', () {
      expect(ItHardwareCountPart.currentOwnerKey(), 'employee:1');
      expect(ItHardwareCountPart.currentOwnerKey(), 'employee:1');
    });

    test('follows an account switch', () async {
      expect(ItHardwareCountPart.currentOwnerKey(), 'employee:1');

      await SharedPref.sharedPreferences.setString(
        'loginResponse',
        _login(employeeId: 2),
      );

      expect(ItHardwareCountPart.currentOwnerKey(), 'employee:2');
    });

    test('follows logout', () async {
      expect(ItHardwareCountPart.currentOwnerKey(), 'employee:1');

      await SharedPref.sharedPreferences.remove('loginResponse');

      expect(ItHardwareCountPart.currentOwnerKey(), isNull);
    });

    test('a session without a token has no owner', () async {
      await SharedPref.sharedPreferences.setString(
        'loginResponse',
        _login(token: ' '),
      );

      expect(ItHardwareCountPart.currentOwnerKey(), isNull);
    });

    test('logout resets the cached IT count', () async {
      ItHardwareCountPart.update(4);
      expect(ItHardwareCountPart.cached, 4);

      await SharedPref.sharedPreferences.remove('loginResponse');
      expect(ItHardwareCountPart.cached, 0);

      await SharedPref.sharedPreferences.setString('loginResponse', _login());
      expect(ItHardwareCountPart.isKnown, isFalse);
    });
  });
}
