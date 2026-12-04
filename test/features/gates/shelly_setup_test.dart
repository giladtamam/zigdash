import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/gates/gate_setup.dart';
import 'package:zigdash/features/gates/shelly.dart';
import 'package:zigdash/features/gates/shelly_setup.dart';
import 'package:zigdash/mqtt/broker_config.dart';

import 'fake_shelly_link.dart';

ShellySetup _setup(FakeShellyLink link, {String? password}) => ShellySetup(
  link: link,
  host: shellyTestHost,
  id: shellyTestId,
  password: password,
  onlineWait: const Duration(milliseconds: 200),
);

void main() {
  group('refusal', () {
    test('none on it: nothing to refuse, nothing written', () async {
      final link = FakeShellyLink();
      expect(await _setup(link).refusal(FakeShellyHome()), isNull);
      expect(link.writes, isEmpty);
    });

    for (final (what, stop, fill)
        in <(String, ShellySetupStop, void Function(FakeShellyLink))>[
          (
            'scripts',
            ShellySetupStop.scripts,
            (l) => l.scripts = [
              {'id': 1},
            ],
          ),
          (
            'schedules',
            ShellySetupStop.schedules,
            (l) => l.jobs = [
              {'id': 1},
            ],
          ),
          (
            'webhooks',
            ShellySetupStop.webhooks,
            (l) => l.hooks = [
              {'id': 1},
            ],
          ),
        ]) {
      test('$what: refused', () async {
        final link = FakeShellyLink();
        fill(link);
        expect(await _setup(link).refusal(FakeShellyHome()), stop);
        expect(link.writes, isEmpty);
      });
    }

    test('a list it can\'t read: no answer', () async {
      final link = FakeShellyLink()..gone = true;
      expect(
        await _setup(link).refusal(FakeShellyHome()),
        ShellySetupStop.noAnswer,
      );
    });

    test('a Home without a usable broker: refused first', () async {
      final link = FakeShellyLink();
      expect(
        await _setup(link).refusal(FakeShellyHome(broker: null)),
        ShellySetupStop.noBroker,
      );
      expect(link.calls, isEmpty);
    });

    test('its password stopped working: locked', () async {
      final link = FakeShellyLink(password: 'gate-pass');
      expect(
        await _setup(link, password: 'old').refusal(FakeShellyHome()),
        ShellySetupStop.locked,
      );
    });
  });

  group('password', () {
    test('written as its HA1, read back, then used', () async {
      final link = FakeShellyLink();
      final setup = _setup(link);
      expect(await setup.setPassword('new-gate-pass'), isNull);
      expect(link.password, 'new-gate-pass');
      expect(setup.password, 'new-gate-pass');
      final (_, params) = link.calls.firstWhere(
        (c) => c.$1 == 'Shelly.SetAuth',
      );
      expect(params, {
        'user': 'admin',
        'realm': shellyTestId,
        'ha1': shellyHa1(shellyTestId, 'new-gate-pass'),
      });
      // Read back with a protected read, not the open GetDeviceInfo.
      expect(link.calls.last.$1, 'Sys.GetConfig');
      // Every read after it carries the password.
      expect(await setup.harden(), isNull);
    });

    test('auth on, but the new password doesn\'t open it: stops', () async {
      final link = _WrongAuth();
      final setup = _setup(link);
      expect(
        await setup.setPassword('new-gate-pass'),
        ShellySetupStop.password,
      );
    });

    test('taken, then no answer: the new password is kept', () async {
      final link = FakeShellyLink();
      final setup = _setup(link);
      link.onSetAuth = () => link.gone = true;
      expect(
        await setup.setPassword('new-gate-pass'),
        ShellySetupStop.noAnswer,
      );
      expect(setup.password, 'new-gate-pass');
    });

    test('refused with an RPC error: stops', () async {
      final link = FakeShellyLink()..authError = true;
      expect(
        await _setup(link).setPassword('new-gate-pass'),
        ShellySetupStop.password,
      );
    });

    test('not kept on read-back: stops with the reason', () async {
      final link = FakeShellyLink()..ignore.add('Shelly.SetAuth');
      final setup = _setup(link);
      expect(
        await setup.setPassword('new-gate-pass'),
        ShellySetupStop.password,
      );
    });
  });

  group('hardening', () {
    test('Cloud, Bluetooth RPC and Matter off, each read back', () async {
      final link = FakeShellyLink(password: 'gate-pass');
      expect(await _setup(link, password: 'gate-pass').harden(), isNull);
      expect(link.config['cloud']!['enable'], false);
      expect(link.config['ble']!['rpc'], {'enable': false});
      expect(link.config['matter']!['enable'], false);
      expect(link.calls.map((c) => c.$1), [
        'Cloud.SetConfig',
        'Cloud.GetConfig',
        'BLE.SetConfig',
        'BLE.GetConfig',
        'Matter.SetConfig',
        'Matter.GetConfig',
      ]);
      expect(link.calls.first.$2, {
        'config': {'enable': false},
      });
    });

    for (final (method, stop) in const [
      ('Cloud.SetConfig', ShellySetupStop.cloud),
      ('BLE.SetConfig', ShellySetupStop.ble),
      ('Matter.SetConfig', ShellySetupStop.matter),
    ]) {
      test('$method not kept: stops with ${stop.name}', () async {
        final link = FakeShellyLink()..ignore.add(method);
        expect(await _setup(link).harden(), stop);
      });
    }

    test('a write refused with an RPC error: stops with its reason', () async {
      final link = FakeShellyLink();
      link.config.remove('matter');
      expect(await _setup(link).harden(), ShellySetupStop.matter);
    });
  });

  group('the Home\'s broker', () {
    test('written as the Engine reads it, read back, reboot, online', () async {
      final link = FakeShellyLink();
      final home = FakeShellyHome();
      link.onReboot = () => home.say(true);
      final setup = _setup(link);
      expect(await setup.harden(), isNull);
      var waiting = 0;
      expect(await setup.joinHome(home, onWaiting: () => waiting++), isNull);
      expect(waiting, 1);
      final mqtt = link.config['mqtt']!;
      expect(mqtt['enable'], true);
      expect(mqtt['server'], '192.168.1.10:1883');
      expect(mqtt['user'], 'zigdash');
      expect(link.mqttPass, 'broker-pass');
      expect(mqtt['topic_prefix'], 'zg/$shellyTestId');
      expect(mqtt['rpc_ntf'], true);
      expect(mqtt['status_ntf'], true);
      expect(mqtt['enable_rpc'], true);
      expect(mqtt['enable_control'], false);
      expect(mqtt['ssl_ca'], isNull);
      expect(
        link.calls.firstWhere((c) => c.$1 == 'MQTT.SetConfig').$2,
        containsPair('config', containsPair('ssl_ca', null)),
      );
      expect(link.calls.map((c) => c.$1).skip(6), [
        'MQTT.SetConfig',
        'MQTT.GetConfig',
        'Shelly.Reboot',
      ]);
      expect(home.listeners, 0);
    });

    test('settings not kept: stops before the reboot', () async {
      final link = FakeShellyLink()..ignore.add('MQTT.SetConfig');
      final home = FakeShellyHome();
      expect(await _setup(link).joinHome(home), ShellySetupStop.mqtt);
      expect(link.calls.map((c) => c.$1), isNot(contains('Shelly.Reboot')));
    });

    test('a field read back different: stops', () async {
      final link = FakeShellyLink();
      final home = FakeShellyHome();
      final setup = _setup(link);
      // The device drops the prefix it was given.
      link.ignore.add('MQTT.SetConfig');
      link.config['mqtt']!
        ..['enable'] = true
        ..['server'] = '192.168.1.10:1883'
        ..['user'] = 'zigdash'
        ..['status_ntf'] = true
        ..['enable_control'] = false;
      expect(await setup.joinHome(home), ShellySetupStop.mqtt);
    });

    test('after a reboot, a kept online true doesn\'t count', () async {
      final link = FakeShellyLink();
      final home = FakeShellyHome()
        ..kept = (online: true, kept: true, at: DateTime.now());
      expect(await _setup(link).joinHome(home), ShellySetupStop.offline);
      expect(link.calls.last.$1, 'Shelly.Reboot');
    });

    test('an old live true from before this doesn\'t count', () async {
      final link = FakeShellyLink();
      final home = FakeShellyHome()
        ..kept = (
          online: true,
          kept: false,
          at: DateTime.now().subtract(const Duration(minutes: 5)),
        );
      final setup = ShellySetup(
        link: _NoRestart(link),
        host: shellyTestHost,
        id: shellyTestId,
        onlineWait: const Duration(milliseconds: 200),
      );
      expect(await setup.joinHome(home), ShellySetupStop.offline);
    });

    test('online false then true after the reboot: through', () async {
      final link = FakeShellyLink();
      final home = FakeShellyHome();
      link.onReboot = () {
        home.say(false);
        home.say(true);
      };
      expect(await _setup(link).joinHome(home), isNull);
    });

    test('never online: offline', () async {
      final link = FakeShellyLink();
      expect(
        await _setup(link).joinHome(FakeShellyHome()),
        ShellySetupStop.offline,
      );
    });

    test('no reboot asked: its online as kept counts', () async {
      final link = FakeShellyLink();
      link.config['ble'] = {
        'rpc': {'enable': false},
      };
      // A Shelly that applies MQTT at once.
      final setup = ShellySetup(
        link: _NoRestart(link),
        host: shellyTestHost,
        id: shellyTestId,
        onlineWait: const Duration(milliseconds: 200),
      );
      final home = FakeShellyHome()
        ..kept = (online: true, kept: true, at: DateTime.now());
      // Not connected by its own word: an old kept true.
      expect(await setup.joinHome(home), ShellySetupStop.offline);
      link.mqttConnected = true;
      // Try again after offline reboots it, so the kept copy no longer
      // counts; a live true does.
      link.onReboot = () => home.say(true);
      expect(await setup.joinHome(home), isNull);
      expect(link.calls.where((c) => c.$1 == 'Shelly.Reboot'), hasLength(1));
    });

    test(
      'no reboot asked, connected by its own word: kept true counts',
      () async {
        final link = FakeShellyLink()..mqttConnected = true;
        final setup = ShellySetup(
          link: _NoRestart(link),
          host: shellyTestHost,
          id: shellyTestId,
          onlineWait: const Duration(milliseconds: 200),
        );
        final home = FakeShellyHome()
          ..kept = (online: true, kept: true, at: DateTime.now());
        expect(await setup.joinHome(home), isNull);
        expect(link.calls.map((c) => c.$1), isNot(contains('Shelly.Reboot')));
      },
    );

    test('a Home without a usable broker: nothing written', () async {
      final link = FakeShellyLink();
      expect(
        await _setup(link).joinHome(FakeShellyHome(broker: null)),
        ShellySetupStop.noBroker,
      );
      expect(link.writes, isEmpty);
    });
  });

  group('shellyBrokerOf', () {
    BrokerConfig config({
      String host = '192.168.1.10',
      MqttProtocol protocol = MqttProtocol.tcp,
      String? username,
      ConnectionTransport transport = ConnectionTransport.mqtt,
    }) => BrokerConfig(
      id: 'c1',
      host: host,
      port: 1883,
      protocol: protocol,
      username: username,
      transport: transport,
    );

    test('plain MQTT: its address and login', () {
      expect(shellyBrokerOf(config(username: ' zd '), 'pw'), (
        server: '192.168.1.10:1883',
        user: 'zd',
        pass: 'pw',
      ));
      expect(shellyBrokerOf(config(), 'pw'), (
        server: '192.168.1.10:1883',
        user: null,
        pass: null,
      ));
      expect(
        shellyBrokerOf(config(host: 'fd00::10'), '')!.server,
        '[fd00::10]:1883',
      );
    });

    test('TLS, WebSocket, Home Assistant, Zigbee2MQTT page: none', () {
      for (final p in [
        MqttProtocol.tcpSsl,
        MqttProtocol.ws,
        MqttProtocol.wss,
      ]) {
        expect(shellyBrokerOf(config(protocol: p), 'pw'), isNull);
      }
      for (final t in [
        ConnectionTransport.homeAssistant,
        ConnectionTransport.z2mPage,
      ]) {
        expect(shellyBrokerOf(config(transport: t), 'pw'), isNull);
      }
    });
  });

  group('no-stick config', () {
    test('written to switch:0 and read back', () async {
      final link = FakeShellyLink();
      expect(await _setup(link).noStick(1.5), isNull);
      expect(
        [link.calls.first.$1, link.calls.first.$2],
        [
          'Switch.SetConfig',
          {
            'id': 0,
            'config': {
              'auto_off': true,
              'auto_off_delay': 1.5,
              'initial_state': 'off',
              'in_mode': 'detached',
            },
          },
        ],
      );
      expect(
        [link.calls.last.$1, link.calls.last.$2],
        [
          'Switch.GetConfig',
          {'id': 0},
        ],
      );
    });

    test('read back different: stopped', () async {
      final link = FakeShellyLink()..ignore.add('Switch.SetConfig');
      expect(await _setup(link).noStick(1), ShellySetupStop.output);
    });

    test('one field drifted: stopped', () async {
      final link = FakeShellyLink();
      final setup = _setup(link);
      link.onCall = (method) {
        if (method == 'Switch.GetConfig') {
          link.config['switch']!['in_mode'] = 'follow';
        }
      };
      expect(await setup.noStick(1), ShellySetupStop.output);
    });

    test('refused by the Shelly: stopped', () async {
      final link = FakeShellyLink()..rpcErrors.add('Switch.SetConfig');
      expect(await _setup(link).noStick(1), ShellySetupStop.output);
    });

    test('its password stopped working: locked', () async {
      final link = FakeShellyLink(password: 'gate-pass');
      expect(
        await _setup(link, password: 'old').noStick(1),
        ShellySetupStop.locked,
      );
    });
  });

  group('the test press', () {
    test('Switch.Set with toggle_after; off by itself', () async {
      final link = FakeShellyLink();
      final r = await _setup(
        link,
      ).testPress(0.3, poll: const Duration(milliseconds: 20));
      expect(
        [link.calls.first.$1, link.calls.first.$2],
        [
          'Switch.Set',
          {'id': 0, 'on': true, 'toggle_after': 0.3},
        ],
      );
      expect(r.onAt, isNotNull);
      expect(r.offAt, isNotNull);
      expect(
        judgeTestPress(onAt: r.onAt, offAt: r.offAt, pressSeconds: 0.3),
        GateTestResult.works,
      );
      expect(link.output, isFalse);
    });

    test('an output that stays on: not ended, switched off here', () async {
      final link = FakeShellyLink()..stuck = true;
      final r = await _setup(
        link,
      ).testPress(0.1, poll: const Duration(milliseconds: 50));
      expect(r.onAt, isNotNull);
      expect(r.offAt, isNull);
      expect(
        judgeTestPress(onAt: r.onAt, offAt: r.offAt, pressSeconds: 0.1),
        GateTestResult.didNotEnd,
      );
      expect(
        [link.calls.last.$1, link.calls.last.$2],
        [
          'Switch.Set',
          {'id': 0, 'on': false},
        ],
      );
      expect(link.output, isFalse);
    });

    test('an output never read on does not pass', () async {
      final link = FakeShellyLink()..neverOn = true;
      final r = await _setup(
        link,
      ).testPress(0.5, poll: const Duration(milliseconds: 20));
      expect(
        judgeTestPress(onAt: r.onAt, offAt: r.offAt, pressSeconds: 0.5),
        GateTestResult.noAnswer,
      );
      expect(link.output, isFalse);
    });

    test('refused by the Shelly: no answer', () async {
      final link = FakeShellyLink()..rpcErrors.add('Switch.Set');
      final r = await _setup(link).testPress(0.1);
      expect(
        judgeTestPress(onAt: r.onAt, offAt: r.offAt, pressSeconds: 0.1),
        GateTestResult.noAnswer,
      );
    });

    test('nothing answers: throws', () async {
      final link = FakeShellyLink()..gone = true;
      await expectLater(_setup(link).testPress(0.1), throwsException);
    });
  });
}

/// A Shelly that takes `Shelly.SetAuth` with another password than the
/// one asked.
class _WrongAuth extends FakeShellyLink {
  @override
  Future<Object?> rpc(
    String host,
    String method, {
    String? password,
    String? realm,
    Map<String, Object?>? params,
  }) async {
    final r = await super.rpc(
      host,
      method,
      password: password,
      realm: realm,
      params: params,
    );
    if (method == 'Shelly.SetAuth') this.password = 'gate-pass';
    return r;
  }
}

/// [FakeShellyLink] whose writes never ask for a restart.
class _NoRestart extends FakeShellyLink {
  _NoRestart(this.inner);

  final FakeShellyLink inner;

  @override
  Future<Object?> info(String host) => inner.info(host);

  @override
  Future<Object?> rpc(
    String host,
    String method, {
    String? password,
    String? realm,
    Map<String, Object?>? params,
  }) async {
    final r = await inner.rpc(
      host,
      method,
      password: password,
      realm: realm,
      params: params,
    );
    return r is Map && r.containsKey('restart_required')
        ? {'restart_required': false}
        : r;
  }
}
