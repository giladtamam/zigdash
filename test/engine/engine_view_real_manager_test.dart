import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:typed_data/typed_data.dart' as typed;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/devices_providers.dart' show homeBaseTopicProvider;
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import 'engine_view_connected_test.dart' show NoHomeRepo;

class _Broker {
  final retained = <String, String>{};
  Duration retainDelay = Duration.zero;
  final clients = <_Client>[];
  _Client get now => clients.last;
}

class _Client extends mc.MqttClient {
  _Client(this.broker) : super.withPort('h', 'c', 1883);
  final _Broker broker;
  final _status = mc.MqttClientConnectionStatus();
  late final _updates = StreamController<List<mc.MqttReceivedMessage<mc.MqttMessage>>>(onCancel: () => Future<void>.value());
  final subs = <String>[];
  final sent = <(String, String)>[];

  @override
  Future<mc.MqttClientConnectionStatus?> connect([String? u, String? p]) {
    _status.state = mc.MqttConnectionState.connected;
    return Future.value(_status);
  }

  @override
  mc.MqttClientConnectionStatus? get connectionStatus => _status;
  @override
  void disconnect() => _status.state = mc.MqttConnectionState.disconnected;
  @override
  Stream<List<mc.MqttReceivedMessage<mc.MqttMessage>>>? get updates => _updates.stream;
  @override
  mc.Subscription? subscribe(String topic, mc.MqttQos qosLevel) {
    subs.add(topic);
    Timer(broker.retainDelay, () {
      if (_status.state != mc.MqttConnectionState.connected) return;
      onSubscribed?.call(topic);
      final r = broker.retained[topic];
      if (r != null) emit(topic, r, retain: true);
    });
    return null;
  }

  @override
  void unsubscribe(String topic, {expectAcknowledge = false}) {}
  @override
  int publishMessage(String topic, mc.MqttQos q, typed.Uint8Buffer data, {bool retain = false}) {
    sent.add((topic, utf8.decode(data)));
    return 1;
  }

  void emit(String topic, String payload, {bool retain = false}) {
    final msg = mc.MqttPublishMessage();
    msg.header!.retain = retain;
    msg.payload.message.addAll(utf8.encode(payload));
    _updates.add([mc.MqttReceivedMessage(topic, msg)]);
  }

  void die() {
    _status.state = mc.MqttConnectionState.disconnected;
    onDisconnected?.call();
  }
}

const _info = 'zigbee2mqtt/bridge/info';
const _ext = 'zigbee2mqtt/bridge/extensions';

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  void run(String name, void Function(FakeAsync a, _Broker b, MqttManager mgr, DateTime Function() now,
      List<EngineView> views, ProviderContainer c) body) {
    test(name, () {
      fakeAsync((a) {
        final start = DateTime(2026, 12, 6, 12);
        DateTime now() => start.add(a.elapsed);
        final b = _Broker();
        final mgr = MqttManager(
          config: const BrokerConfig(id: 'home', host: 'h', port: 1883, protocol: MqttProtocol.tcp),
          password: '',
          now: now,
          clientFactory: (c, id, {host}) {
            final cl = _Client(b);
            b.clients.add(cl);
            return cl;
          },
        );
        b.retained[_info] = jsonEncode({'version': '2.14.3', 'config': {'advanced': {'enable_external_js': true}}});
        b.retained[_ext] = jsonEncode([{'name': 'zigdash-engine.js'}]);
        String report() => jsonEncode({'engine': '3.10.3', 'rules_loaded': 1, 'at': now().toUtc().toIso8601String()});
        b.retained[EngineTopics.state] = report();
        mgr.ensureConnected();
        a.flushMicrotasks();
        a.elapse(Duration.zero);
        final c = ProviderContainer(overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          connectionRepoProvider.overrideWithValue(NoHomeRepo()),
          homeBaseTopicProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
          mqttManagerProvider.overrideWith((ref, _) async => mgr),
          engineSourceProvider.overrideWith((ref) async => "const ENGINE_VERSION = '3.0.0';"),
        ]);
        final views = <EngineView>[];
        body(a, b, mgr, now, views, c);
        c.dispose();
        mgr.disconnect();
        a.elapse(const Duration(seconds: 5));
      });
    });
  }

  void watch(ProviderContainer c, List<EngineView> views, FakeAsync a) {
    c.listen<AsyncValue<EngineView>>(engineViewProvider('c1'), (_, next) {
      final v = next.valueOrNull;
      if (v != null && !next.isLoading) views.add(v);
    }, fireImmediately: true);
    a.flushMicrotasks();
    a.elapse(Duration.zero);
  }

  String rep(DateTime at) => jsonEncode({'engine': '3.10.3', 'rules_loaded': 1, 'at': at.toUtc().toIso8601String()});

  run('real manager: stamps', (a, b, mgr, now, views, c) {
    expect(mgr.isConnected, isTrue);
    expect(mgr.subscribeSentAt('x'), isNull);
    mgr.subscribe('x').listen((_) {});
    expect(mgr.subscribeSentAt('x'), now());
    a.elapse(const Duration(seconds: 5));
    b.now.die();
    expect(mgr.subscribeSentAt('x'), isNull);
    a.elapse(const Duration(seconds: 3));
    // ignore: avoid_print
    expect(mgr.isConnected, isTrue);
    expect(b.clients.length, 2);
    expect(mgr.subscribeSentAt('x'), isNotNull);
    expect(now().difference(mgr.subscribeSentAt('x')!), lessThan(const Duration(seconds: 3)));
    mgr.unsubscribe('x');
    a.elapse(const Duration(seconds: 4));
    expect(mgr.subscribeSentAt('x'), isNull);
  });

  run('real manager: running, drop, reconnect, copy lands late', (a, b, mgr, now, views, c) {
    watch(c, views, a);
    a.elapse(const Duration(milliseconds: 100));
    expect(views.last.phase, HubEnginePhase.running);
    final from = views.length;
    a.elapse(const Duration(seconds: 40));
    b.retained[EngineTopics.state] = rep(now());
    b.now.emit(EngineTopics.state, rep(now()));
    a.elapse(const Duration(seconds: 5));
    b.now.die();
    a.elapse(const Duration(milliseconds: 100));
    expect(views.last.connected, isFalse);
    expect(views.last.phase, HubEnginePhase.running);
    b.retainDelay = const Duration(seconds: 4);
    a.elapse(const Duration(seconds: 3));
    expect(mgr.isConnected, isTrue);
    expect(views.last.connected, isTrue);
    a.elapse(const Duration(seconds: 6));
    expect(views.skip(from).map((v) => v.phase).toSet(), {HubEnginePhase.running});
  });

  run('real manager: watch all along, silent Engine, then view opens', (a, b, mgr, now, views, c) {
    mgr.subscribe(EngineTopics.state).listen((_) {});
    a.elapse(const Duration(seconds: 200));
    watch(c, views, a);
    a.elapse(const Duration(milliseconds: 200));
    // ignore: avoid_print
    expect(views.last.phase, HubEnginePhase.paused);
  });

  run('real manager: view closes, reopens after release with Engine dead and cleared', (a, b, mgr, now, views, c) {
    final sub = c.listen<AsyncValue<EngineView>>(engineViewProvider('c1'), (_, __) {});
    a.elapse(const Duration(milliseconds: 200));
    sub.close();
    a.elapse(const Duration(seconds: 200));
    b.retained.remove(EngineTopics.state);
    watch(c, views, a);
    a.elapse(const Duration(seconds: 1));
    // ignore: avoid_print
    expect(views.last.phase, HubEnginePhase.checking);
    a.elapse(const Duration(seconds: 10));
    expect(views.last.phase, HubEnginePhase.paused);
  });

  run('real manager: silent update on a running Engine (every hub on 3.10.3)', (a, b, mgr, now, views, c) {
    watch(c, views, a);
    a.elapse(const Duration(milliseconds: 100));
    expect(views.last.phase, HubEnginePhase.running);
    // Zigbee2MQTT stops the Engine (clears its state), 2 s later it reports.
    final from = views.length;
    b.now.emit(EngineTopics.state, '');
    a.elapse(const Duration(seconds: 2));
    // Held on the last view: no spinner, the list stays.
    expect(views.skip(from).map((v) => v.phase), everyElement(HubEnginePhase.running));
    expect(views.last.installed, isTrue);
    b.now.emit(EngineTopics.state, rep(now()));
    a.elapse(const Duration(milliseconds: 100));
    expect(views.last.phase, HubEnginePhase.running);
  });

  run('real manager: a cleared Engine that never comes back is paused at 10 s', (a, b, mgr, now, views, c) {
    watch(c, views, a);
    a.elapse(const Duration(milliseconds: 100));
    expect(views.last.phase, HubEnginePhase.running);
    b.now.emit(EngineTopics.state, '');
    a.elapse(const Duration(seconds: 9));
    expect(views.last.phase, HubEnginePhase.running);
    a.elapse(const Duration(seconds: 2));
    expect(views.last.phase, HubEnginePhase.paused);
    expect(views.last.pausedWhy, PausedWhy.noReport);
  });
}
