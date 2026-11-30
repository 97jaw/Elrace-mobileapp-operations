import 'dart:async';

import 'package:el_race/core/services/approval_count_service.dart';
import 'package:el_race/core/services/it_hardware_count_part.dart';
import 'package:flutter_test/flutter_test.dart';

/// Deterministic tests: every fetch is a Completer the test completes, and
/// time is a fake clock. Nothing depends on real delays.
void main() {
  var enabled = true;
  String? owner = 'employee:1';
  var clock = DateTime(2026, 1, 1, 12);
  late List<Completer<int>> fetches;
  late int notifications;

  void advance(Duration d) => clock = clock.add(d);

  setUp(() {
    enabled = true;
    owner = 'employee:1';
    clock = DateTime(2026, 1, 1, 12);
    fetches = [];
    notifications = 0;
    ItHardwareCountPart.debugReset();
    ItHardwareCountPart.debugConfigure(
      enabled: () => enabled,
      ownerKey: () => owner,
      fetcher: () {
        final completer = Completer<int>();
        fetches.add(completer);
        return completer.future;
      },
      now: () => clock,
    );
    ApprovalCountService.invalidateCache();
    ApprovalCountService.clearSignDocumentPart();
    ApprovalCountService.removeListener(#it_part_test);
  });

  tearDown(() {
    ApprovalCountService.removeListener(#it_part_test);
    ItHardwareCountPart.debugReset();
  });

  /// Makes `ApprovalCountService.cachedCount` non-null (so notifications are
  /// allowed) and starts counting them.
  void listen() {
    ApprovalCountService.updateCachedCount(1);
    ApprovalCountService.addListener(#it_part_test, () => notifications++);
  }

  group('flag and authentication', () {
    test('flag off: no request, no count, updates ignored', () async {
      enabled = false;

      expect(await ItHardwareCountPart.ensureFresh(), 0);
      ItHardwareCountPart.update(5);

      expect(fetches, isEmpty);
      expect(ItHardwareCountPart.cached, 0);
      expect(ItHardwareCountPart.isKnown, isFalse);
    });

    test('no authenticated employee: nothing is fetched or stored', () async {
      owner = null;

      expect(await ItHardwareCountPart.ensureFresh(), 0);
      ItHardwareCountPart.update(5);

      expect(fetches, isEmpty);
      expect(ItHardwareCountPart.cached, 0);
      expect(ItHardwareCountPart.isKnown, isFalse);
    });
  });

  group('unknown vs zero', () {
    test('unknown contributes 0 but is not a confirmed zero', () async {
      expect(ItHardwareCountPart.isKnown, isFalse);
      expect(ItHardwareCountPart.cached, 0);

      final pending = ItHardwareCountPart.ensureFresh();
      expect(ItHardwareCountPart.isKnown, isFalse);

      fetches.single.complete(0);
      expect(await pending, 0);
      expect(ItHardwareCountPart.isKnown, isTrue);
      expect(ItHardwareCountPart.cached, 0);
    });
  });

  group('freshness and sharing', () {
    test('concurrent readers share exactly one fetch', () async {
      final readers = [
        ItHardwareCountPart.ensureFresh(),
        ItHardwareCountPart.ensureFresh(),
        ItHardwareCountPart.ensureFresh(),
      ];
      await pumpEventQueue();
      expect(fetches, hasLength(1));

      fetches.single.complete(4);

      expect(await Future.wait(readers), [4, 4, 4]);
      expect(fetches, hasLength(1));
    });

    test('a fresh value is returned without a request', () async {
      final first = ItHardwareCountPart.ensureFresh();
      fetches.single.complete(4);
      await first;

      advance(const Duration(seconds: 29));
      expect(await ItHardwareCountPart.ensureFresh(), 4);
      expect(fetches, hasLength(1));
    });

    test('an expired value is refreshed once', () async {
      final first = ItHardwareCountPart.ensureFresh();
      fetches.single.complete(4);
      await first;

      advance(const Duration(seconds: 31));
      final second = ItHardwareCountPart.ensureFresh();
      final third = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();
      expect(fetches, hasLength(2));

      fetches.last.complete(6);
      expect(await Future.wait([second, third]), [6, 6]);
    });

    test('the old value is still served while a refresh is pending', () async {
      final first = ItHardwareCountPart.ensureFresh();
      fetches.single.complete(4);
      await first;

      advance(const Duration(seconds: 31));
      final refresh = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();

      expect(ItHardwareCountPart.cached, 4);
      fetches.last.complete(5);
      await refresh;
      expect(ItHardwareCountPart.cached, 5);
    });
  });

  group('failures', () {
    test('a failed refresh keeps the last known count', () async {
      final first = ItHardwareCountPart.ensureFresh();
      fetches.single.complete(3);
      await first;

      advance(const Duration(seconds: 31));
      final failing = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();
      fetches.last.completeError(StateError('network'));

      expect(await failing, 3);
      expect(ItHardwareCountPart.isKnown, isTrue);
      expect(ItHardwareCountPart.cached, 3);
    });

    test('a failure is never turned into a confirmed zero', () async {
      final pending = ItHardwareCountPart.ensureFresh();
      fetches.single.completeError(StateError('network'));

      expect(await pending, 0);
      expect(ItHardwareCountPart.isKnown, isFalse);
    });

    test('a failing server is not asked again within the window', () async {
      final pending = ItHardwareCountPart.ensureFresh();
      fetches.single.completeError(StateError('network'));
      await pending;

      await ItHardwareCountPart.ensureFresh();
      await ItHardwareCountPart.ensureFresh();
      expect(fetches, hasLength(1));

      advance(const Duration(seconds: 31));
      final retry = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();
      expect(fetches, hasLength(2));
      fetches.last.complete(2);
      expect(await retry, 2);
    });

    test('values are never negative', () async {
      final pending = ItHardwareCountPart.ensureFresh();
      fetches.single.complete(-5);
      await pending;
      expect(ItHardwareCountPart.cached, 0);
      expect(ItHardwareCountPart.isKnown, isTrue);

      ItHardwareCountPart.update(-3);
      expect(ItHardwareCountPart.cached, 0);
    });
  });

  group('race protection', () {
    test('a stale response cannot overwrite a newer local update', () async {
      final reader = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();

      ItHardwareCountPart.update(5); // e.g. after an approve / reject
      fetches.single.complete(9); // older, already in flight

      expect(await reader, 5);
      expect(ItHardwareCountPart.cached, 5);
    });

    test('a local decrement wins over an older in-flight refresh', () async {
      ItHardwareCountPart.update(4);
      advance(const Duration(seconds: 31));
      final reader = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();

      ItHardwareCountPart.update(3); // a request was just approved
      fetches.single.complete(4); // the old server answer

      expect(await reader, 3);
    });

    test('after a local update a stale reader starts a new fetch', () async {
      final stale = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();
      ItHardwareCountPart.update(5);

      advance(const Duration(seconds: 31));
      final next = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();
      expect(fetches, hasLength(2));

      fetches.last.complete(6);
      expect(await next, 6);

      fetches.first.complete(99); // the superseded response
      await stale;
      expect(ItHardwareCountPart.cached, 6);
    });

    test('employee A then B: A\'s response never updates B', () async {
      final forA = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();

      owner = 'employee:2';
      expect(ItHardwareCountPart.cached, 0);
      final forB = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();
      expect(fetches, hasLength(2));

      fetches.first.complete(11); // A's late answer
      await forA;
      expect(ItHardwareCountPart.cached, 0);
      expect(ItHardwareCountPart.isKnown, isFalse);

      fetches.last.complete(4);
      expect(await forB, 4);
      expect(ItHardwareCountPart.cached, 4);
    });

    test('A -> logout -> B: nothing of A survives', () async {
      final first = ItHardwareCountPart.ensureFresh();
      fetches.single.complete(7);
      await first;
      expect(ItHardwareCountPart.cached, 7);

      owner = null;
      expect(ItHardwareCountPart.cached, 0);
      expect(await ItHardwareCountPart.ensureFresh(), 0);

      owner = 'employee:2';
      expect(ItHardwareCountPart.cached, 0);
      expect(ItHardwareCountPart.isKnown, isFalse);
    });

    test('a response that arrives after logout is discarded', () async {
      final reader = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();

      owner = null; // logged out while the request was in flight
      fetches.single.complete(7);
      await reader;

      owner = 'employee:1'; // the same employee signs in again
      expect(ItHardwareCountPart.cached, 0);
      expect(ItHardwareCountPart.isKnown, isFalse);
    });

    test('a local update for another employee is ignored', () {
      ItHardwareCountPart.update(5);
      final startedFor = ItHardwareCountPart.currentOwnerKey();

      owner = 'employee:2';
      ItHardwareCountPart.update(9, ownerAtStart: startedFor);

      expect(ItHardwareCountPart.cached, 0);
      expect(ItHardwareCountPart.isKnown, isFalse);
    });

    test('a result started while signed out is not published later', () {
      final startedFor = ItHardwareCountPart.currentOwnerKey();
      owner = null;
      final signedOutStart = ItHardwareCountPart.currentOwnerKey();

      owner = 'employee:2';
      ItHardwareCountPart.update(9, ownerAtStart: signedOutStart);

      expect(startedFor, 'employee:1');
      expect(ItHardwareCountPart.isKnown, isFalse);
    });

    test('concurrent refreshes never start a second fetch per generation',
        () async {
      final readers = List.generate(
        10,
        (_) => ItHardwareCountPart.ensureFresh(),
      );
      await pumpEventQueue();
      expect(fetches, hasLength(1));

      fetches.single.complete(2);
      await Future.wait(readers);
      expect(fetches, hasLength(1));
    });
  });

  group('notifications', () {
    test('only an effective change notifies', () async {
      listen();

      ItHardwareCountPart.update(2);
      expect(notifications, 1);

      ItHardwareCountPart.update(2);
      expect(notifications, 1);

      ItHardwareCountPart.update(3);
      expect(notifications, 2);

      // A refresh confirming the same value stays silent.
      advance(const Duration(seconds: 31));
      final reader = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();
      fetches.single.complete(3);
      await reader;
      expect(notifications, 2);
    });

    test('a refreshed different value notifies once', () async {
      listen();
      ItHardwareCountPart.update(2);
      notifications = 0;

      advance(const Duration(seconds: 31));
      final reader = ItHardwareCountPart.ensureFresh();
      await pumpEventQueue();
      fetches.single.complete(5);
      await reader;

      expect(notifications, 1);
    });

    test('unknown to confirmed zero changes nothing, so it is silent',
        () async {
      listen();

      final reader = ItHardwareCountPart.ensureFresh();
      fetches.single.complete(0);
      await reader;

      expect(notifications, 0);
    });

    test('no notification while the Odoo part is invalidated', () {
      listen();
      ApprovalCountService.invalidateCache();

      ItHardwareCountPart.update(9);

      expect(notifications, 0);
      expect(ItHardwareCountPart.cached, 9);
    });
  });

  group('refreshIfStale', () {
    test('starts one background fetch and returns immediately', () {
      ItHardwareCountPart.refreshIfStale();
      ItHardwareCountPart.refreshIfStale();

      expect(fetches, hasLength(1));
      expect(fetches.single.isCompleted, isFalse);
      expect(ItHardwareCountPart.cached, 0);
    });

    test('publishes the result when it arrives', () async {
      ItHardwareCountPart.refreshIfStale();
      fetches.single.complete(3);
      await pumpEventQueue();

      expect(ItHardwareCountPart.cached, 3);
      expect(ItHardwareCountPart.isKnown, isTrue);
    });

    test('does nothing while fresh, and refreshes once after expiry', () async {
      ItHardwareCountPart.update(2);
      ItHardwareCountPart.refreshIfStale();
      expect(fetches, isEmpty);

      advance(const Duration(seconds: 31));
      ItHardwareCountPart.refreshIfStale();
      ItHardwareCountPart.refreshIfStale();
      expect(fetches, hasLength(1));
    });

    test('flag off or nobody signed in: no request', () {
      enabled = false;
      ItHardwareCountPart.refreshIfStale();
      enabled = true;
      owner = null;
      ItHardwareCountPart.refreshIfStale();

      expect(fetches, isEmpty);
    });

    test('a background result for a previous employee is discarded', () async {
      ItHardwareCountPart.refreshIfStale();
      owner = 'employee:2';
      ItHardwareCountPart.refreshIfStale();
      expect(fetches, hasLength(2));

      fetches.first.complete(8);
      await pumpEventQueue();
      expect(ItHardwareCountPart.isKnown, isFalse);

      fetches.last.complete(1);
      await pumpEventQueue();
      expect(ItHardwareCountPart.cached, 1);
    });
  });
}
