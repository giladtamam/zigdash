import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/support/assistant_client.dart';

/// An HttpClient whose connect never finishes, the way a DNS lookup or a
/// connect to a dead address can hang (help-chat-fixes.md A2).
class _StuckClient implements HttpClient {
  int closed = 0;
  bool force = false;

  @override
  Future<HttpClientRequest> postUrl(Uri url) =>
      Completer<HttpClientRequest>().future;

  @override
  void close({bool force = false}) {
    closed++;
    this.force = this.force || force;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Fails only after the call has already ended: a late socket error.
class _LateErrorClient extends _StuckClient {
  final _late = Completer<HttpClientRequest>();

  @override
  Future<HttpClientRequest> postUrl(Uri url) => _late.future;

  @override
  void close({bool force = false}) {
    super.close(force: force);
    if (!_late.isCompleted) _late.completeError(const SocketException('reset'));
  }
}

const _request = AssistantRequest(
  details: 'ZigDash 3.10.3 (146) · Android 15',
  triage: AssistantTriage(),
  locale: 'en',
  appVersion: '3.10.3',
  build: '146',
);

void main() {
  test(
    'the default limit is one 30 s timer, longer than the Worker\'s 25 s',
    () {
      expect(assistantTimeout, const Duration(seconds: 30));
    },
  );

  test(
    'a connect that never finishes fails on time and closes the client',
    () async {
      final client = _StuckClient();
      final sw = Stopwatch()..start();
      final call = postAssistant(
        _request,
        timeout: const Duration(milliseconds: 200),
        clientFactory: () => client,
      );
      final reply = await call.reply;
      expect(reply.outcome, AssistantOutcome.failed);
      expect(sw.elapsedMilliseconds, lessThan(2000));
      expect(client.force, isTrue);
    },
  );

  test('cancel ends a stuck call at once', () async {
    final client = _StuckClient();
    final call = postAssistant(
      _request,
      timeout: const Duration(seconds: 30),
      clientFactory: () => client,
    );
    call.cancel();
    final reply = await call.reply.timeout(const Duration(seconds: 1));
    expect(reply.outcome, AssistantOutcome.failed);
    expect(client.force, isTrue);
  });

  test('a socket error after the call ended throws nothing', () async {
    final errors = <Object>[];
    await runZonedGuarded(() async {
      final client = _LateErrorClient();
      final call = postAssistant(
        _request,
        timeout: const Duration(milliseconds: 50),
        clientFactory: () => client,
      );
      expect((await call.reply).outcome, AssistantOutcome.failed);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }, (e, _) => errors.add(e));
    expect(errors, isEmpty);
  });

  group('against a local server', () {
    late HttpServer server;
    late Uri url;
    var status = 200;
    Object body = {'text': 'Check the Wi-Fi.', 'truncated': true};
    Map<String, Object?>? received;

    // flutter_test answers every HttpClient with 400; these talk to a real
    // local server.
    setUpAll(() => HttpOverrides.global = null);

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      url = Uri.parse('http://127.0.0.1:${server.port}/v1/chat');
      server.listen((req) async {
        received =
            jsonDecode(await utf8.decodeStream(req)) as Map<String, Object?>;
        req.response.statusCode = status;
        req.response.write(body is String ? body : jsonEncode(body));
        await req.response.close();
      });
    });
    tearDown(() => server.close(force: true));

    test('an answer parses, truncated included', () async {
      status = 200;
      body = {'text': ' Check the Wi-Fi. ', 'truncated': true};
      final reply = await postAssistant(_request, url: url).reply;
      expect(reply.outcome, AssistantOutcome.answered);
      expect(reply.text, 'Check the Wi-Fi.');
      expect(reply.truncated, isTrue);
      expect(received!['details'], 'ZigDash 3.10.3 (146) · Android 15');
    });

    test('503 is resting, refused is refused, 502 and junk fail', () async {
      status = 503;
      body = 'resting';
      expect(
        (await postAssistant(_request, url: url).reply).outcome,
        AssistantOutcome.resting,
      );
      status = 200;
      body = {'refused': true, 'text': null};
      expect(
        (await postAssistant(_request, url: url).reply).outcome,
        AssistantOutcome.refused,
      );
      status = 502;
      body = 'upstream';
      expect(
        (await postAssistant(_request, url: url).reply).outcome,
        AssistantOutcome.failed,
      );
      status = 200;
      body = 'not json';
      expect(
        (await postAssistant(_request, url: url).reply).outcome,
        AssistantOutcome.failed,
      );
    });
  });
}
