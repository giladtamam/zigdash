// The readers a page home reaches that wait on a subscription or tell kept
// messages from live ones (docs/design/plus-all-z2m.md, Stages 2): none of
// them may sit out a limit for something the page can never send.

import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/devices/z2m_bridge.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_shortcuts.dart';
import 'package:zigdash/mqtt/hub_clock.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import 'fake_z2m_page.dart';

/// A page whose Engine runs and has the door.
FakeZ2mPage _withEngine() {
  final page = FakeZ2mPage();
  page.extensions[engineExtensionName] = doorEngineSource('4.0.0');
  page
    ..restartTakes = Duration.zero
    ..up = true
    ..engine = (FakeEngine(page, doorEngineSource('4.0.0'))..start())
    ..kept['bridge/extensions'] = [
      {'name': engineExtensionName, 'code': ''},
    ];
  return page;
}

MqttManager _connect(FakeAsync async, FakeZ2mPage page) {
  final mgr = page.manager();
  unawaited(mgr.connect());
  async.flushMicrotasks();
  expect(mgr.status, MqttStatus.connected);
  expect(mgr.doorState, PageDoorState.open);
  return mgr;
}

void main() {
  test('HomeGateGuard: a tap on a page home is answered at once, as no gate', () {
    fakeAsync((async) {
      SharedPreferences.setMockInitialValues({});
      late SharedPreferences prefs;
      SharedPreferences.getInstance().then((p) => prefs = p);
      async.flushMicrotasks();
      final mgr = _connect(async, _withEngine());

      HomeGateGuard? guard;
      HomeGateGuard.open(prefs: prefs, connectionId: 'page-home', mgr: mgr).then((g) => guard = g);
      async.flushMicrotasks();
      expect(guard, isNotNull);

      // No time passes: neither the 3 s limit nor the quiet time after an
      // acknowledgement that can't come.
      GateShortcutVerdict? verdict;
      guard!.verdict(ieee: '0xrelay', command: null, toggleKey: 'state').then((v) => verdict = v);
      async.flushMicrotasks();
      expect(verdict, GateShortcutVerdict.plainSwitch);
      expect(guard!.listComplete, isFalse, reason: 'a refusal confirms nothing');

      // A second tap neither.
      verdict = null;
      guard!.verdict(ieee: '0xrelay', command: null, toggleKey: 'state').then((v) => verdict = v);
      async.flushMicrotasks();
      expect(verdict, GateShortcutVerdict.plainSwitch);

      unawaited(guard!.dispose());
      mgr.dispose();
      async.flushMicrotasks();
    });
  });

  test('HubClock: no hub clock on a page home, and nobody waits for one', () {
    fakeAsync((async) {
      final page = _withEngine();
      final mgr = _connect(async, page);

      var done = false;
      int? hub = 1;
      mgr.hubClock.hubTime(from: 'phone-a').then((v) {
        hub = v;
        done = true;
      });
      async.flushMicrotasks();
      expect(done, isTrue, reason: 'the refused pong ends the round at once');
      expect(hub, isNull);
      // The seal time falls back to the phone's clock.
      expect(mgr.hubClock.sealTime(), isNotNull);
      // No ping went through the door, and none to Zigbee2MQTT.
      async.elapse(const Duration(seconds: 5));
      expect(
        page.received.where((f) => jsonEncode(f.$2).contains(hubClockPingTopic)),
        isEmpty,
      );
      mgr.dispose();
      async.flushMicrotasks();
    });
  });

  test('bridge events: what the page replays at connect is not a new event', () {
    fakeAsync((async) {
      final page = _withEngine();
      // The frontend replays its last message of every topic to a new page.
      page.kept['bridge/event'] = {
        'type': 'device_joined',
        'data': {'friendly_name': 'Old relay', 'ieee_address': '0xold'},
      };
      final mgr = _connect(async, page);
      final box = ProviderContainer(
        overrides: [mqttManagerProvider.overrideWith((ref, _) async => mgr)],
      );
      final events = <BridgeEvent>[];
      const args = (connectionId: 'page-home', base: 'zigbee2mqtt');
      final sub = box.listen(bridgeEventsProvider(args), (_, next) {
        if (next.valueOrNull case final e?) events.add(e);
      });
      async.elapse(const Duration(seconds: 1));
      expect(events, isEmpty);

      page.publish('bridge/event', {
        'type': 'device_joined',
        'data': {'friendly_name': 'New relay', 'ieee_address': '0xnew'},
      });
      async.elapse(const Duration(milliseconds: 10));
      expect(events.map((e) => e.friendlyName), ['New relay']);

      sub.close();
      box.dispose();
      mgr.dispose();
      async.flushMicrotasks();
    });
  });
}
