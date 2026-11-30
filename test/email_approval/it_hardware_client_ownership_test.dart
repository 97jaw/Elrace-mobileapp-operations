import 'dart:async';
import 'dart:convert';

import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_approval_api.dart';
import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_request_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../fixtures/it_hardware_approval_fixtures.dart';

/// Client that records `close()` and can hold a request in flight. Closing
/// fails the held request, like `IOClient.close(force: true)` does.
class _TrackingClient extends http.BaseClient {
  int closeCount = 0;
  int sendCount = 0;
  Completer<http.StreamedResponse>? gate;

  static http.StreamedResponse _ok() => http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode(
              itHardwareRpcSuccess({'it_hardware': <Object>[]}),
            ),
          ),
        ),
        200,
        headers: {'content-type': 'application/json'},
      );

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    sendCount++;
    final held = gate;
    if (held != null) return held.future;
    return Future.value(_ok());
  }

  @override
  void close() {
    closeCount++;
    final held = gate;
    if (held != null && !held.isCompleted) {
      held.completeError(http.ClientException('client closed'));
    }
  }
}

ItHardwareApprovalApi _api(_TrackingClient client, {bool owns = false}) {
  return ItHardwareApprovalApi(
    baseUri: Uri.parse('https://api.test.invalid'),
    client: client,
    tokenProvider: () => 'unit-test-token',
    ownsClient: owns,
  );
}

Future<ItHardwareApprovalException> _failure(Future<Object?> call) async {
  try {
    await call;
  } on ItHardwareApprovalException catch (e) {
    return e;
  }
  fail('Expected an ItHardwareApprovalException.');
}

void main() {
  group('ItHardwareApprovalApi.close', () {
    test('an owned client is closed exactly once, even if closed twice', () {
      final client = _TrackingClient();
      final api = _api(client, owns: true);

      api.close();
      api.close();
      api.close();

      expect(client.closeCount, 1);
    });

    test('an injected client is never closed and the API stays usable',
        () async {
      final client = _TrackingClient();
      final api = _api(client);

      api.close();
      api.close();

      expect(client.closeCount, 0);
      expect(await api.fetchWaiting(), isEmpty);
      expect(client.sendCount, 1);
    });

    test('calls after closing an owned API are cancelled without a request',
        () async {
      final client = _TrackingClient();
      final api = _api(client, owns: true)..close();

      for (final call in <Future<Object?>>[
        api.fetchWaiting(),
        api.fetchDetail(1),
        api.approve(1),
        api.reject(1, comment: 'x'),
      ]) {
        final e = await _failure(call);
        expect(e.kind, ItHardwareApprovalErrorKind.cancelled);
        expect(e.message, 'The request was cancelled.');
      }
      expect(client.sendCount, 0);
    });

    test('closing mid-request cancels it gracefully', () async {
      final client = _TrackingClient()..gate = Completer();
      final api = _api(client, owns: true);

      final pending = _failure(api.fetchDetail(1));
      await Future<void>.delayed(Duration.zero);
      expect(client.sendCount, 1);

      api.close();
      final e = await pending;

      expect(e.kind, ItHardwareApprovalErrorKind.cancelled);
      expect(client.closeCount, 1);
    });

    test('an in-flight action is not retried after cancellation', () async {
      final client = _TrackingClient()..gate = Completer();
      final api = _api(client, owns: true);

      final pending = _failure(api.reject(1, comment: 'reason'));
      await Future<void>.delayed(Duration.zero);
      api.close();
      await pending;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(client.sendCount, 1);
    });

    test('a network failure on an open client is still a network error',
        () async {
      final client = _TrackingClient()..gate = Completer();
      final api = _api(client, owns: true);

      final pending = _failure(api.fetchWaiting());
      await Future<void>.delayed(Duration.zero);
      client.gate!.completeError(http.ClientException('socket'));
      final e = await pending;

      expect(e.kind, ItHardwareApprovalErrorKind.network);
      expect(client.closeCount, 0);
    });
  });

  group('RemoteItHardwareApprovalRepository.close', () {
    test('delegates to the API, so an owned client is closed once', () {
      final client = _TrackingClient();
      final repository = RemoteItHardwareApprovalRepository(
        _api(client, owns: true),
      );

      repository.close();
      repository.close();

      expect(client.closeCount, 1);
    });

    test('never closes an injected client', () {
      final client = _TrackingClient();
      final repository = RemoteItHardwareApprovalRepository(_api(client));

      repository.close();

      expect(client.closeCount, 0);
    });
  });

  group('createItHardwareApprovalRepository', () {
    test('an injected client stays open after the repository is closed', () {
      final client = _TrackingClient();
      final repository = createItHardwareApprovalRepository(
        enabled: true,
        client: client,
      ) as RemoteItHardwareApprovalRepository;

      repository.close();
      repository.close();

      expect(client.closeCount, 0);
    });

    test('a factory-created client can be closed repeatedly without error', () {
      final repository = createItHardwareApprovalRepository(enabled: true)
          as RemoteItHardwareApprovalRepository;

      repository.close();
      repository.close();
    });

    test('the disabled repository creates no client', () {
      final repository = createItHardwareApprovalRepository(enabled: false);

      expect(repository, isA<DisabledItHardwareApprovalRepository>());
      expect(repository, isNot(isA<RemoteItHardwareApprovalRepository>()));
    });
  });
}
