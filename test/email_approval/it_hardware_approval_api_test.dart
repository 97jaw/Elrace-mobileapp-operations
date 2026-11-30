import 'dart:async';
import 'dart:convert';

import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_approval_api.dart';
import 'package:el_race/ui/presentation/Email%20Approval/data/it_hardware_request_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/it_hardware_approval_fixtures.dart';

const _fakeToken = 'unit-test-token';

typedef _Handler = Future<http.Response> Function(http.Request request);

class _Harness {
  _Harness(_Handler handler, {Duration? timeout, String? token = _fakeToken}) {
    client = MockClient((request) async {
      requests.add(request);
      return handler(request);
    });
    api = ItHardwareApprovalApi(
      baseUri: Uri.parse('https://api.test.invalid'),
      client: client,
      tokenProvider: () => token,
      timeout: timeout ?? const Duration(seconds: 5),
    );
  }

  late final MockClient client;
  late final ItHardwareApprovalApi api;
  final List<http.Request> requests = [];

  Map<String, dynamic> bodyOf(int index) =>
      jsonDecode(requests[index].body) as Map<String, dynamic>;
}

http.Response _json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

http.Response _raw(String body, [int status = 200]) =>
    http.Response(body, status);

Future<http.Response> Function(http.Request) _always(http.Response response) =>
    (_) async => response;

Future<ItHardwareApprovalException> _failure(Future<Object?> call) async {
  try {
    await call;
  } on ItHardwareApprovalException catch (e) {
    return e;
  }
  fail('Expected an ItHardwareApprovalException.');
}

void main() {
  group('requests', () {
    test('fetchWaiting sends GET with the JSON-RPC envelope', () async {
      final h = _Harness(_always(_json(itHardwareRpcSuccess({
        'it_hardware': <Object>[],
      }))));

      await h.api.fetchWaiting();

      expect(h.requests, hasLength(1));
      final request = h.requests.single;
      expect(request.method, 'GET');
      expect(request.url.toString(),
          'https://api.test.invalid/api/my_approvals_grouped');
      expect(h.bodyOf(0), {
        'jsonrpc': '2.0',
        'method': 'call',
        'params': {'group_type': 'it_hardware'},
        'id': 1,
      });
    });

    test('fetchDetail sends POST with an integer record_id', () async {
      final h = _Harness(_always(_json(itHardwareDetailResponse())));

      await h.api.fetchDetail(9001);

      final request = h.requests.single;
      expect(request.method, 'POST');
      expect(request.url.toString(),
          'https://api.test.invalid/api/v2/approvals/detail');
      expect(h.bodyOf(0), {
        'jsonrpc': '2.0',
        'method': 'call',
        'params': {'type': 'it_hardware', 'record_id': 9001},
        'id': 1,
      });
      expect((h.bodyOf(0)['params'] as Map)['record_id'], isA<int>());
    });

    test('approve and reject send the action body', () async {
      final h = _Harness(_always(_raw(itHardwareActionSuccessJson)));

      await h.api.approve(9001, comment: 'Looks good');
      await h.api.reject(9002, comment: 'Not budgeted');

      expect(h.requests.map((r) => r.method), ['POST', 'POST']);
      expect(
        h.requests.map((r) => r.url.path),
        ['/api/v2/approvals/action', '/api/v2/approvals/action'],
      );
      expect(h.bodyOf(0), {
        'jsonrpc': '2.0',
        'method': 'call',
        'params': {
          'type': 'it_hardware',
          'record_id': 9001,
          'action': 'approve',
          'comment': 'Looks good',
        },
        'id': 1,
      });
      expect(h.bodyOf(1)['params'], {
        'type': 'it_hardware',
        'record_id': 9002,
        'action': 'reject',
        'comment': 'Not budgeted',
      });
    });

    test('sends JSON headers and the Bearer token', () async {
      final h = _Harness(_always(_json(itHardwareDetailResponse())));

      await h.api.fetchDetail(9001);

      final headers = h.requests.single.headers;
      expect(headers['Authorization'], 'Bearer $_fakeToken');
      expect(headers['Content-Type'], startsWith('application/json'));
      expect(headers['Accept'], 'application/json');
    });

    test('uses only the injected base URI (path is replaced)', () async {
      final h = _Harness(_always(_json(itHardwareDetailResponse())));
      final api = ItHardwareApprovalApi(
        baseUri: Uri.parse('http://other.test.invalid:8069/ignored?x=1'),
        client: h.client,
        tokenProvider: () => _fakeToken,
      );

      await api.fetchDetail(1);

      expect(h.requests.single.url.toString(),
          'http://other.test.invalid:8069/api/v2/approvals/detail');
    });

    test('token provider may be asynchronous', () async {
      final h = _Harness(_always(_json(itHardwareDetailResponse())));
      final api = ItHardwareApprovalApi(
        baseUri: Uri.parse('https://api.test.invalid'),
        client: h.client,
        tokenProvider: () async => 'async-token',
      );

      await api.fetchDetail(1);

      expect(h.requests.single.headers['Authorization'], 'Bearer async-token');
    });
  });

  group('parsing', () {
    test('fetchWaiting parses result.data.it_hardware', () async {
      final h = _Harness(
        _always(_json(itHardwareRpcSuccess(itHardwareWaitingData()))),
      );

      final items = await h.api.fetchWaiting();

      expect(items.map((e) => e.id), [9001, 9002]);
      expect(items.first.name, 'ITR/TEST/09001');
    });

    test('an empty waiting list is valid', () async {
      final h = _Harness(_always(_json(itHardwareRpcSuccess({
        'it_hardware': <Object>[],
      }))));

      expect(await h.api.fetchWaiting(), isEmpty);
    });

    test('fetchDetail parses result.data', () async {
      final h = _Harness(_always(_json(itHardwareDetailResponse())));

      final detail = await h.api.fetchDetail(9001);

      expect(detail.recordId, 9001);
      expect(detail.canApprove, isTrue);
      expect(detail.approveCommentRequired, isFalse);
      expect(detail.lines.first.hardwareType, 'laptop');
    });

    test('fetchDetail parses a rejected request', () async {
      final h = _Harness(_always(_json(
        itHardwareDetailResponse(itHardwareRejectedDetailData()),
      )));

      final detail = await h.api.fetchDetail(9002);

      expect(detail.header.stateLabel, 'Rejected');
      expect(detail.canReject, isFalse);
    });

    test('a malformed list entry is reported, not hidden', () async {
      final h = _Harness(_always(_json(itHardwareRpcSuccess({
        'it_hardware': [
          {'name': 'no id'},
        ],
      }))));

      final e = await _failure(h.api.fetchWaiting());

      expect(e.kind, ItHardwareApprovalErrorKind.malformed);
    });

    test('a detail without an id is malformed', () async {
      final data = itHardwareDetailData()..remove('id');
      final h = _Harness(_always(_json(itHardwareRpcSuccess(data))));

      final e = await _failure(h.api.fetchDetail(1));

      expect(e.kind, ItHardwareApprovalErrorKind.malformed);
    });
  });

  group('action validation (no request is sent)', () {
    test('reject requires a non-empty comment by default', () async {
      final h = _Harness(_always(_raw(itHardwareActionSuccessJson)));

      for (final bad in ['', '   ', '\n\t']) {
        final e = await _failure(h.api.reject(9001, comment: bad));
        expect(e.kind, ItHardwareApprovalErrorKind.validation);
        expect(e.code, 'VALIDATION_ERROR');
        expect(e.message, 'A rejection reason is required.');
      }
      expect(h.requests, isEmpty);
    });

    test('reject may skip the comment only when not required', () async {
      final h = _Harness(_always(_raw(itHardwareActionSuccessJson)));

      await h.api.reject(9001, comment: '', reasonRequired: false);

      expect(h.requests, hasLength(1));
      expect((h.bodyOf(0)['params'] as Map)['comment'], '');
    });

    test('approve comment is optional by default', () async {
      final h = _Harness(_always(_raw(itHardwareActionSuccessJson)));

      await h.api.approve(9001);
      await h.api.approve(9001, comment: '   ');

      expect(h.requests, hasLength(2));
      expect((h.bodyOf(0)['params'] as Map)['comment'], '');
      expect((h.bodyOf(1)['params'] as Map)['comment'], '');
    });

    test('approve requires a comment when the flag says so', () async {
      final h = _Harness(_always(_raw(itHardwareActionSuccessJson)));

      final e = await _failure(
        h.api.approve(9001, comment: ' ', commentRequired: true),
      );

      expect(e.kind, ItHardwareApprovalErrorKind.validation);
      expect(h.requests, isEmpty);

      await h.api.approve(9001, comment: 'ok', commentRequired: true);
      expect(h.requests, hasLength(1));
    });

    test('comments are trimmed before sending', () async {
      final h = _Harness(_always(_raw(itHardwareActionSuccessJson)));

      await h.api.reject(9001, comment: '  Not budgeted \n');

      expect((h.bodyOf(0)['params'] as Map)['comment'], 'Not budgeted');
    });

    test('non-positive record ids are refused locally', () async {
      final h = _Harness(_always(_raw(itHardwareActionSuccessJson)));

      for (final id in [0, -5]) {
        expect(
          (await _failure(h.api.fetchDetail(id))).kind,
          ItHardwareApprovalErrorKind.validation,
        );
        expect(
          (await _failure(h.api.approve(id))).kind,
          ItHardwareApprovalErrorKind.validation,
        );
        expect(
          (await _failure(h.api.reject(id, comment: 'x'))).kind,
          ItHardwareApprovalErrorKind.validation,
        );
      }
      expect(h.requests, isEmpty);
    });
  });

  group('authentication', () {
    test('no token means no request', () async {
      for (final token in <String?>[null, '', '   ']) {
        final h = _Harness(
          _always(_json(itHardwareDetailResponse())),
          token: token,
        );

        final e = await _failure(h.api.fetchDetail(1));

        expect(e.kind, ItHardwareApprovalErrorKind.unauthenticated);
        expect(h.requests, isEmpty, reason: 'token=$token');
      }
    });

    test('HTTP 401 is reported as an expired session', () async {
      final h = _Harness(_always(_raw('{}', 401)));

      final e = await _failure(h.api.fetchWaiting());

      expect(e.kind, ItHardwareApprovalErrorKind.unauthenticated);
      expect(e.statusCode, 401);
    });

    test('errors never contain the token or the response body', () async {
      final h = _Harness(_always(_raw('secret-body $_fakeToken', 500)));

      final e = await _failure(h.api.fetchWaiting());

      expect(e.message, isNot(contains(_fakeToken)));
      expect(e.message, isNot(contains('secret-body')));
      expect(e.toString(), isNot(contains(_fakeToken)));
    });
  });

  group('failures', () {
    test('HTTP errors are not treated as success', () async {
      for (final status in [400, 403, 404, 500, 502]) {
        final h = _Harness(_always(_json(itHardwareDetailResponse(), status)));

        final e = await _failure(h.api.fetchDetail(1));

        expect(e.kind, ItHardwareApprovalErrorKind.http, reason: '$status');
        expect(e.statusCode, status);
        expect(e.message, contains('$status'));
      }
    });

    test('HTTP 200 with result.status error is a failure', () async {
      final h = _Harness(_always(_json({
        'jsonrpc': '2.0',
        'id': 1,
        'result': {'status': 'error', 'message': 'Record not found.'},
      })));

      final e = await _failure(h.api.fetchDetail(1));

      expect(e.kind, ItHardwareApprovalErrorKind.server);
      expect(e.message, 'Record not found.');
      expect(e.code, isNull);
    });

    test('server error codes are preserved', () async {
      final h = _Harness(_always(_json({
        'result': {
          'status': 'error',
          'message': 'You cannot approve this request.',
          'code': 'ACCESS_DENIED',
        },
      })));

      final e = await _failure(h.api.approve(1));

      expect(e.kind, ItHardwareApprovalErrorKind.server);
      expect(e.code, 'ACCESS_DENIED');
      expect(e.message, 'You cannot approve this request.');
    });

    test('the confirmed VALIDATION_ERROR response is a validation error',
        () async {
      final h = _Harness(_always(_raw(itHardwareActionValidationErrorJson)));

      final e = await _failure(
        h.api.reject(1, comment: 'x', reasonRequired: false),
      );

      expect(e.kind, ItHardwareApprovalErrorKind.validation);
      expect(e.code, 'VALIDATION_ERROR');
      expect(e.message, 'A rejection reason is required.');
    });

    test('result.status error without a message uses a readable fallback',
        () async {
      final h = _Harness(_always(_json({
        'result': {'status': 'error'},
      })));

      final e = await _failure(h.api.approve(1));

      expect(e.message, 'The request could not be completed.');
    });

    test('top-level JSON-RPC errors are surfaced without debug data', () async {
      final h = _Harness(_always(_json({
        'jsonrpc': '2.0',
        'id': 1,
        'error': {
          'code': 200,
          'message': 'Odoo Server Error',
          'data': {
            'message': 'Access denied.',
            'debug': 'Traceback (most recent call last): secret',
          },
        },
      })));

      final e = await _failure(h.api.fetchWaiting());

      expect(e.kind, ItHardwareApprovalErrorKind.rpc);
      expect(e.message, 'Access denied.');
      expect(e.message, isNot(contains('Traceback')));
    });

    test('JSON-RPC error falls back to error.message then a default', () async {
      var h = _Harness(_always(_json({
        'error': {'message': 'Session expired'},
      })));
      expect((await _failure(h.api.fetchWaiting())).message, 'Session expired');

      h = _Harness(_always(_json({'error': 'weird'})));
      expect(
        (await _failure(h.api.fetchWaiting())).message,
        'The server reported an error.',
      );
    });

    test('a JSON-RPC error wins over a result', () async {
      final h = _Harness(_always(_json({
        'error': {'message': 'Boom'},
        'result': {'status': 'success', 'data': {}},
      })));

      expect(
        (await _failure(h.api.fetchWaiting())).kind,
        ItHardwareApprovalErrorKind.rpc,
      );
    });

    test('very long server messages are truncated', () async {
      final h = _Harness(_always(_json({
        'result': {'status': 'error', 'message': 'x' * 1000},
      })));

      final e = await _failure(h.api.approve(1));

      expect(e.message.length, lessThanOrEqualTo(301));
    });
  });

  group('malformed responses', () {
    test('invalid or non-object bodies', () async {
      for (final body in ['', 'not json', '[]', '"text"', 'null', '123']) {
        final h = _Harness(_always(_raw(body)));

        final e = await _failure(h.api.fetchWaiting());

        expect(e.kind, ItHardwareApprovalErrorKind.malformed, reason: body);
        expect(e.message, 'The server response was not understood.');
      }
    });

    test('missing or invalid result / status / data', () async {
      for (final body in <Object>[
        <String, dynamic>{},
        {'result': 'x'},
        {'result': <String, dynamic>{}},
        {
          'result': {'status': 'weird'},
        },
        {
          'result': {'status': 'success'},
        },
        {
          'result': {'status': 'success', 'data': 'x'},
        },
        {
          'result': {'status': true, 'data': {}},
        },
      ]) {
        final h = _Harness(_always(_json(body)));

        final list = await _failure(h.api.fetchWaiting());
        final detail = await _failure(h.api.fetchDetail(1));

        expect(list.kind, ItHardwareApprovalErrorKind.malformed,
            reason: '$body');
        expect(detail.kind, ItHardwareApprovalErrorKind.malformed,
            reason: '$body');
      }
    });

    test('the waiting list key must be a list', () async {
      final h = _Harness(_always(_json(itHardwareRpcSuccess({
        'it_hardware': 'nope',
      }))));

      expect(
        (await _failure(h.api.fetchWaiting())).kind,
        ItHardwareApprovalErrorKind.malformed,
      );
    });

    test('action success needs result.status success but no data', () async {
      var h = _Harness(_always(_json({
        'result': {'status': 'success'},
      })));
      await h.api.approve(1);

      h = _Harness(_always(_json({
        'result': {'status': 'unknown'},
      })));
      expect(
        (await _failure(h.api.approve(1))).kind,
        ItHardwareApprovalErrorKind.malformed,
      );
    });

    test('an action is not successful just because HTTP is 200', () async {
      final h = _Harness(_always(_raw('{}')));

      expect(
        (await _failure(h.api.reject(1, comment: 'x'))).kind,
        ItHardwareApprovalErrorKind.malformed,
      );
    });
  });

  group('timeout and network failures', () {
    test('a slow server times out', () async {
      final h = _Harness(
        (request) => Completer<http.Response>().future,
        timeout: const Duration(milliseconds: 20),
      );

      final e = await _failure(h.api.fetchWaiting());

      expect(e.kind, ItHardwareApprovalErrorKind.timeout);
    });

    test('network exceptions become readable errors', () async {
      for (final error in <Exception>[
        http.ClientException('connection refused'),
        const FormatException('weird'),
        Exception('boom'),
      ]) {
        final h = _Harness((request) async => throw error);

        final e = await _failure(h.api.fetchWaiting());

        expect(e.kind, ItHardwareApprovalErrorKind.network, reason: '$error');
        expect(e.message, isNot(contains('connection refused')));
      }
    });
  });

  group('no automatic retries', () {
    test('a failing action is sent exactly once', () async {
      final scenarios = <_Handler>[
        (_) async => _raw('boom', 500),
        (_) async => throw http.ClientException('down'),
        (_) async => _raw(itHardwareActionValidationErrorJson),
        (_) async => _raw('not json'),
        (_) => Completer<http.Response>().future,
      ];

      for (final handler in scenarios) {
        final h = _Harness(handler, timeout: const Duration(milliseconds: 20));

        await _failure(h.api.reject(1, comment: 'x'));
        await _failure(h.api.approve(1, comment: 'x'));

        expect(h.requests, hasLength(2));
      }
    });

    test('reads are not retried either', () async {
      final h = _Harness(_always(_raw('boom', 503)));

      await _failure(h.api.fetchWaiting());
      await _failure(h.api.fetchDetail(1));

      expect(h.requests, hasLength(2));
    });
  });

  group('RemoteItHardwareApprovalRepository', () {
    test('delegates to the API with the same arguments', () async {
      final h = _Harness((request) async {
        final path = request.url.path;
        if (path.endsWith('my_approvals_grouped')) {
          return _json(itHardwareRpcSuccess(itHardwareWaitingData()));
        }
        if (path.endsWith('detail')) return _json(itHardwareDetailResponse());
        return _raw(itHardwareActionSuccessJson);
      });
      final repository = RemoteItHardwareApprovalRepository(h.api);

      expect((await repository.fetchWaiting()).length, 2);
      expect((await repository.fetchDetail(9001)).recordId, 9001);
      await repository.approve(9001, comment: 'ok');
      await repository.reject(9002, comment: 'no');

      expect(h.requests, hasLength(4));
      expect((h.bodyOf(2)['params'] as Map)['action'], 'approve');
      expect((h.bodyOf(3)['params'] as Map)['action'], 'reject');
    });

    test('repository enforces the permission flags', () async {
      final h = _Harness(_always(_raw(itHardwareActionSuccessJson)));
      final ItHardwareApprovalRepository repository =
          RemoteItHardwareApprovalRepository(h.api);

      expect(
        (await _failure(repository.reject(1, comment: ' '))).kind,
        ItHardwareApprovalErrorKind.validation,
      );
      expect(
        (await _failure(
          repository.approve(1, commentRequired: true),
        ))
            .kind,
        ItHardwareApprovalErrorKind.validation,
      );
      expect(h.requests, isEmpty);
    });
  });
}
