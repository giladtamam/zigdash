import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/lifecycle/network_watcher.dart';
import 'package:zigdash/core/router/app_router.dart';
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_guard.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/gates/ziggate_lock.dart';
import 'package:zigdash/features/gates/ziggate_setting.dart';
import 'package:zigdash/features/gates/ziggate_view.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/net_switch.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/remote/remote_setup.dart';

import 'fake_hub.dart';

const _ieee = '0x00124b0012345678';

final _pinHash = {
  'v': 1,
  'salt': 'AAECAwQFBgcICQoLDA0ODw==',
  'iter': 20000,
  'hash': 'h0MGIi0q5Yg6v8canuFhgJi3oz+VBM6j4iE3OcidUnU=',
};

HomeGates _gates({bool removed = false}) => HomeGates()
  ..apply(
    GateTopics.gate(_ieee),
    jsonEncode(
      removed
          ? {'v': 1, 'removed': true}
          : {'v': 1, 'rev': 1, 'name': 'Gate', 'input': 'step'},
    ),
  );

HomeGatesView _view(HomeGates g) => HomeGatesView(g, const {});

Connection _home(String id, {String? remoteHost}) => Connection(
  transport: ConnectionTransport.mqtt,
  id: id,
  name: 'Home',
  host: '192.168.68.64',
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  remoteHost: remoteHost,
  createdAt: DateTime(2026, 11, 30),
  updatedAt: DateTime(2026, 11, 30),
);

/// The app's redirect, as the router asks it.
final _redirect = Provider.family<String?, String>(
  (ref, location) => appRedirect(ref, location),
);

class _Rig {
  _Rig(this.prefs, this.container);
  final SharedPreferences prefs;
  final ProviderContainer container;
  final homes = StreamController<List<Connection>>();
  final gates = StreamController<HomeGatesView>();
  final pin = StreamController<GatePinKnown>();
  final status = StreamController<MqttStatus>();

  /// The Homes the store itself has.
  final stored = <String>{};

  String? get viewHome => container.read(zigGateHomeProvider);
  ZigGateViewState get setting => container.read(zigGateViewProvider);
}

Future<_Rig> _rig(Map<String, Object> initial) async {
  SharedPreferences.setMockInitialValues(initial);
  final prefs = await SharedPreferences.getInstance();
  late _Rig rig;
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      connectionsStreamProvider.overrideWith((ref) => rig.homes.stream),
      homeGatesProvider.overrideWith((ref, _) => rig.gates.stream),
      gatePinKnownProvider.overrideWith((ref, _) => rig.pin.stream),
      connectionStatusProvider.overrideWith((ref, _) => rig.status.stream),
      connectionRepoProvider.overrideWith((ref) => _Repo(() => rig.stored)),
    ],
  );
  rig = _Rig(prefs, container);
  addTearDown(container.dispose);
  // Keep the router's view of it alive, as the router does.
  container.listen(zigGateHomeProvider, (_, __) {});
  return rig;
}

class _Repo implements ConnectionRepo {
  _Repo(this.stored);
  final Set<String> Function() stored;

  @override
  Future<Connection?> getById(String id) async =>
      stored().contains(id) ? _home(id) : null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Lets streams deliver and the setting's own writes run.
Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

const _on = {zigGateViewKey: 'c1', 'onboarding_complete': true};
const _waiting = {
  zigGateViewKey: 'c1',
  'ziggate_view_waiting': true,
  'onboarding_complete': true,
};

void main() {
  group('the setting', () {
    test('set and cleared, kept on the phone', () async {
      final rig = await _rig({});
      final setting = rig.container.read(zigGateViewProvider.notifier);
      expect(rig.setting.on, isFalse);
      await setting.turnOn('c1');
      expect(rig.setting.connectionId, 'c1');
      expect(rig.setting.waiting, isFalse);
      expect(rig.prefs.getString(zigGateViewKey), 'c1');
      await setting.turnOff();
      expect(rig.setting.on, isFalse);
      expect(rig.prefs.getString(zigGateViewKey), isNull);

      await setting.turnOnWhenReady('c1');
      expect(rig.setting.waiting, isTrue);
      expect(rig.prefs.getBool('ziggate_view_waiting'), isTrue);
      await setting.ready('c2');
      expect(rig.setting.waiting, isTrue, reason: 'another Home: nothing');
      await setting.ready('c1');
      expect(rig.setting.waiting, isFalse);
      expect(rig.prefs.getBool('ziggate_view_waiting'), isNull);
      // A view already on stays on when the same Home is shared again.
      await setting.turnOnWhenReady('c1');
      expect(rig.setting.waiting, isFalse);
    });

    test('a stored view comes back on the next start', () async {
      final rig = await _rig(_waiting);
      expect(rig.setting.connectionId, 'c1');
      expect(rig.setting.waiting, isTrue);
    });
  });

  group('zigGateRedirect', () {
    const view = '/home/c1/ziggate';

    test('every address goes to the view', () {
      for (final location in [
        '/connections/c1/dashboards',
        '/connections/c1/devices',
        '/connections/c1/devices/0x1',
        '/connections/c2/dashboards',
        '/settings',
        '/settings/home/c1',
        '/settings/home/c1/remote',
        '/setup',
        '/start',
        '/join',
        '/get-help',
        '/shortcuts/tile/1',
        '/home/c2/ziggate',
      ]) {
        expect(
          zigGateRedirect(viewHome: 'c1', location: location),
          view,
          reason: location,
        );
      }
    });

    test('the view itself, and adding a remote login, stay', () {
      expect(zigGateRedirect(viewHome: 'c1', location: view), isNull);
      expect(zigGateRedirect(viewHome: 'c1', location: '/pair-phone'), isNull);
    });

    test('off: a view address opens its dashboards, nothing else moves', () {
      expect(
        zigGateRedirect(viewHome: null, location: '/home/c2/ziggate'),
        Routes.homeDashboards('c2'),
      );
      expect(
        zigGateRedirect(viewHome: null, location: Routes.homeDashboards('c2')),
        isNull,
        reason: 'no loop',
      );
      expect(zigGateRedirect(viewHome: null, location: '/settings'), isNull);
    });
  });

  group('when the view shows', () {
    test('cold start: the view while the connection list loads', () async {
      final rig = await _rig({..._on, homeGatesKey('c1'): _gates().encode()});
      expect(rig.viewHome, 'c1');
      expect(
        rig.container.read(_redirect(Routes.homeDashboards('c1'))),
        '/home/c1/ziggate',
      );
    });

    test('a loaded list without the Home drops the setting', () async {
      final rig = await _rig({..._on, homeGatesKey('c1'): _gates().encode()});
      rig.homes.add([_home('c2')]);
      await _settle();
      expect(rig.viewHome, isNull);
      expect(rig.setting.on, isFalse);
      expect(rig.prefs.getString(zigGateViewKey), isNull);
      expect(
        rig.container.read(_redirect(Routes.homeDashboards('c2'))),
        isNull,
        reason: 'no loop',
      );
    });

    test(
      '0 gates: the dashboard, the setting kept; a gate back: the view',
      () async {
        final rig = await _rig(_on);
        rig.homes.add([_home('c1')]);
        rig.gates.add(_view(_gates()));
        await _settle();
        expect(rig.viewHome, 'c1');
        rig.gates.add(_view(_gates(removed: true)));
        await _settle();
        expect(rig.viewHome, isNull);
        expect(rig.prefs.getString(zigGateViewKey), 'c1');
        expect(
          rig.container.read(_redirect('/home/c1/ziggate')),
          Routes.homeDashboards('c1'),
        );
        rig.gates.add(_view(_gates()));
        await _settle();
        expect(rig.viewHome, 'c1');
      },
    );

    test('a gate cache that can\'t be read counts as gates', () async {
      final rig = await _rig({..._on, homeGatesKey('c1'): 'garbled'});
      rig.homes.add([_home('c1')]);
      await _settle();
      expect(rig.viewHome, 'c1');
    });

    test('first run: no view, the setting kept', () async {
      final rig = await _rig({
        zigGateViewKey: 'c1',
        homeGatesKey('c1'): _gates().encode(),
      });
      expect(rig.container.read(_redirect('/settings')), Routes.setup);
      expect(rig.container.read(_redirect(Routes.joinHome)), isNull);
      expect(rig.prefs.getString(zigGateViewKey), 'c1');
    });
  });

  group('a shared view (zg)', () {
    test('joining: a list that still lacks the new Home keeps it', () async {
      final rig = await _rig({
        zigGateViewKey: 'new',
        'ziggate_view_waiting': true,
        'onboarding_complete': true,
      });
      rig.stored.add('new');
      // The list from before the join, then the one with the new Home.
      rig.homes.add(const []);
      await _settle();
      expect(rig.viewHome, isNull);
      expect(rig.setting.connectionId, 'new', reason: 'the store has it');
      rig.homes.add([_home('new')]);
      rig.gates.add(_view(_gates()));
      rig.pin.add(const GatePinNone());
      await _settle();
      expect(rig.viewHome, 'new');
      expect(rig.prefs.getString(zigGateViewKey), 'new');
    });

    test('waits for the gates and the gate PIN, then turns on', () async {
      final rig = await _rig(_waiting);
      rig.homes.add([_home('c1')]);
      rig.status.add(MqttStatus.connected);
      rig.gates.add(_view(HomeGates()));
      await _settle();
      expect(rig.viewHome, isNull);
      rig.gates.add(_view(_gates()));
      await _settle();
      expect(rig.viewHome, isNull, reason: 'no gate PIN heard yet');
      rig.pin.add(const GatePinUnknown());
      await _settle();
      expect(rig.viewHome, isNull);
      expect(
        rig.container.read(_redirect(Routes.homeDashboards('c1'))),
        isNull,
        reason: 'until then the dashboards',
      );
      rig.pin.add(GatePinKnown.fromJson(_pinHash));
      await _settle();
      expect(rig.viewHome, 'c1');
      expect(rig.setting.waiting, isFalse);
      expect(rig.prefs.getBool('ziggate_view_waiting'), isNull);
      // On for good: a PIN not heard later doesn't let go of it.
      rig.pin.add(const GatePinUnknown());
      await _settle();
      expect(rig.viewHome, 'c1');
    });

    test('a hub with no gate PIN counts as heard', () async {
      final rig = await _rig(_waiting);
      rig.homes.add([_home('c1')]);
      rig.gates.add(_view(_gates()));
      rig.pin.add(const GatePinNone());
      await _settle();
      expect(rig.viewHome, 'c1');
    });

    test('turns on at a later connect once gates and PIN arrive', () async {
      final rig = await _rig(_waiting);
      rig.homes.add([_home('c1')]);
      rig.status.add(MqttStatus.error);
      await _settle();
      expect(rig.viewHome, isNull);
      rig.status.add(MqttStatus.connected);
      rig.gates.add(_view(_gates()));
      rig.pin.add(GatePinKnown.fromJson(_pinHash));
      await _settle();
      expect(rig.viewHome, 'c1');
    });

    test('an invite to a broker that never answers never locks', () async {
      final rig = await _rig(_waiting);
      rig.homes.add([_home('c1')]);
      rig.status.add(MqttStatus.error);
      await _settle();
      expect(rig.viewHome, isNull);
      for (final location in [
        Routes.homeDashboards('c1'),
        '/settings',
        '/settings/home/c1',
      ]) {
        expect(rig.container.read(_redirect(location)), isNull);
      }
    });
  });

  group('gatePinKnownProvider', () {
    Future<ProviderContainer> withManager(MqttManager mgr) async {
      final container = ProviderContainer(
        overrides: [mqttManagerProvider.overrideWith((ref, _) async => mgr)],
      );
      addTearDown(container.dispose);
      container.listen(gatePinKnownProvider('c1'), (_, __) {});
      return container;
    }

    test('the copy kept from an earlier session, until the hub\'s', () async {
      final mgr = MqttManager(
        config: const BrokerConfig(
          id: 'c1',
          host: 'x',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );
      addTearDown(mgr.dispose);
      mgr.seedLastKnown([
        MqttRxMessage(
          topic: GateTopics.pinHash,
          payload: jsonEncode(_pinHash),
          receivedAt: DateTime(2026, 11, 1),
          connectionGeneration: -1,
        ),
      ]);
      final container = await withManager(mgr);
      await _settle();
      expect(
        container.read(gatePinKnownProvider('c1')).valueOrNull,
        isA<GatePinSet>(),
      );
    });

    test('the hub\'s copy replaces the kept one', () async {
      final hub = FakeHub();
      addTearDown(hub.dispose);
      final container = await withManager(hub);
      await _settle();
      expect(container.read(gatePinKnownProvider('c1')).valueOrNull, isNull);
      hub.send(GateTopics.pinHash, _pinHash, gen: -1);
      await _settle();
      expect(
        container.read(gatePinKnownProvider('c1')).valueOrNull,
        isA<GatePinSet>(),
      );
      hub.send(GateTopics.pinHash, {'v': 1, 'none': true});
      await _settle();
      expect(
        container.read(gatePinKnownProvider('c1')).valueOrNull,
        isA<GatePinNone>(),
      );
      hub.send(GateTopics.pinHash, {'v': 2, 'x': 1});
      await _settle();
      expect(
        container.read(gatePinKnownProvider('c1')).valueOrNull,
        isA<GatePinUnreadable>(),
      );
      for (final garbled in ['', 'not json']) {
        hub.send(GateTopics.pinHash, garbled);
        await _settle();
        expect(
          container.read(gatePinKnownProvider('c1')).valueOrNull,
          isA<GatePinUnknown>(),
          reason: garbled,
        );
      }
      container.dispose();
      expect(hub.open, isEmpty);
    });
  });

  group('kiosk', () {
    const kiosk = {'kiosk_connection': 'c1', 'kiosk_dashboard': 'd1'};

    test('both set: kiosk wins, no loop', () async {
      final rig = await _rig({
        ..._on,
        ...kiosk,
        homeGatesKey('c1'): _gates().encode(),
      });
      rig.homes.add([_home('c1')]);
      await _settle();
      expect(rig.viewHome, isNull);
      final dashboards = Routes.homeDashboards('c1');
      expect(rig.container.read(_redirect(dashboards)), isNull);
      for (final location in ['/home/c1/ziggate', '/settings']) {
        final to = rig.container.read(_redirect(location));
        expect(to, dashboards, reason: location);
        expect(rig.container.read(_redirect(to!)), isNull, reason: 'no loop');
      }
    });

    test('nothing turns the view on while kiosk is on', () async {
      final rig = await _rig({...kiosk, 'onboarding_complete': true});
      final setting = rig.container.read(zigGateViewProvider.notifier);
      await setting.turnOn('c1');
      expect(rig.setting.on, isFalse);
      await setting.turnOnWhenReady('c1');
      await setting.ready('c1');
      expect(rig.setting.waiting, isTrue);
      expect(rig.viewHome, isNull);
    });
  });

  group('turning on and leaving', () {
    test('turned on only with a gate and the gate PIN heard', () {
      final set = GatePinKnown.fromJson(_pinHash);
      expect(zigGateCanTurnOn(_gates(), set), isTrue);
      expect(zigGateCanTurnOn(_gates(), const GatePinNone()), isTrue);
      expect(zigGateCanTurnOn(_gates(), null), isFalse);
      expect(zigGateCanTurnOn(_gates(), const GatePinUnknown()), isFalse);
      expect(zigGateCanTurnOn(_gates(), const GatePinUnreadable()), isFalse);
      expect(zigGateCanTurnOn(HomeGates(), set), isFalse);
      expect(zigGateCanTurnOn(HomeGates.decode('garbled'), set), isFalse);
    });

    test('no gate and no PIN known: a plain confirm', () {
      final set = GatePinKnown.fromJson(_pinHash);
      expect(zigGateLeavePin(null, HomeGates()), isA<GatePinNone>());
      expect(
        zigGateLeavePin(const GatePinUnreadable(), HomeGates.decode('x')),
        isA<GatePinNone>(),
      );
      expect(zigGateLeavePin(null, _gates()), isA<GatePinUnknown>());
      expect(zigGateLeavePin(set, HomeGates()), same(set));
      expect(zigGateLeavePin(set, _gates()), same(set));
    });
  });

  group('At home only', () {
    Future<bool> atHomeOnly({
      RemoteHome? login,
      String? remoteHost,
      MqttStatus status = MqttStatus.error,
      NetworkKind? network = NetworkKind.mobile,
    }) async {
      final container = ProviderContainer(
        overrides: [
          remoteHomeProvider.overrideWith((ref, _) async => login),
          connectionsStreamProvider.overrideWith(
            (ref) => Stream.value([_home('c1', remoteHost: remoteHost)]),
          ),
          connectionStatusProvider.overrideWith(
            (ref, _) => Stream.value(status),
          ),
          // The network watcher's reading.
          networkKindProvider.overrideWith((ref) => Stream.value(network)),
        ],
      );
      addTearDown(container.dispose);
      container.listen(gateAtHomeOnlyProvider('c1'), (_, __) {});
      await _settle();
      return container.read(gateAtHomeOnlyProvider('c1'));
    }

    test('on mobile data, without a remote login: At home only', () async {
      expect(await atHomeOnly(), isTrue);
    });

    test("on Wi-Fi (maybe the home's, its hub off): Can't reach home",
        () async {
      expect(await atHomeOnly(network: NetworkKind.wifiOrEthernet), isFalse);
    });

    test("a VPN, no network or not read yet: Can't reach home", () async {
      for (final n in [NetworkKind.unknown, NetworkKind.none, null]) {
        expect(await atHomeOnly(network: n), isFalse, reason: '$n');
      }
    });

    test('on mobile data but connected (a remote way in): not', () async {
      expect(await atHomeOnly(status: MqttStatus.connected), isFalse);
    });

    test('a remote login or the home\'s own remote address: not', () async {
      expect(
        await atHomeOnly(
          login: RemoteHome(
            homeId: 'h',
            url: 'wss://relay',
            username: 'u',
            password: 'p',
            key: Uint8List(32),
          ),
        ),
        isFalse,
      );
      expect(await atHomeOnly(remoteHost: 'home.example.com'), isFalse);
    });

    test('connected: not', () async {
      expect(await atHomeOnly(status: MqttStatus.connected), isFalse);
    });
  });
}
