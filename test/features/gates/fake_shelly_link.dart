import 'dart:async';

import 'package:zigdash/features/gates/shelly.dart';
import 'package:zigdash/features/gates/shelly_link_api.dart';
import 'package:zigdash/features/gates/shelly_setup.dart';

const shellyTestId = 'shelly1g4-a0b1c2d3e4f5';
const shellyTestHost = '192.168.1.40';

/// A Shelly 1 Gen4 over HTTP for the app's setup tests, after the same
/// Gen2+ API docs as hub/test/fake-shelly.js: SetConfig merges and answers
/// `restart_required` (MQTT and BLE), GetConfig never shows `mqtt.pass`,
/// `Shelly.SetAuth` sets the password; only `Shelly.GetDeviceInfo` is
/// open without it. [ignore] lists the SetConfig and
/// SetAuth calls it answers but doesn't keep (a read-back mismatch).
/// `Switch.Set` with `toggle_after` flips the output back after that
/// many seconds, unless [stuck].
class FakeShellyLink implements ShellyLink {
  FakeShellyLink({this.password});

  /// The device's password; null: none.
  String? password;
  num? rssi = -60;
  var wifiReads = 0;
  final ignore = <String>{};

  /// No answer from here on.
  var gone = false;

  /// Called after `Shelly.SetAuth` is answered.
  void Function()? onSetAuth;

  /// `Shelly.SetAuth` answered with an RPC error.
  var authError = false;

  /// Called on `Shelly.Reboot`, after the answer.
  void Function()? onReboot;

  /// Called with each method, before it is answered.
  void Function(String method)? onCall;

  /// Methods answered with an RPC error.
  final rpcErrors = <String>{};

  final calls = <(String, Map<String, Object?>?)>[];

  /// `switch:0`'s output.
  var output = false;

  /// Its `toggle_after` timer never fires: the output stays on.
  var stuck = false;

  /// `Switch.Set` on:true is answered, but the output never closes.
  var neverOn = false;
  Timer? _toggle;

  final config = <String, Map<String, Object?>>{
    'switch': {
      'id': 0,
      'name': null,
      'in_mode': 'follow',
      'initial_state': 'match_input',
      'auto_on': false,
      'auto_on_delay': 60.0,
      'auto_off': false,
      'auto_off_delay': 60.0,
    },
    'cloud': {'enable': true, 'server': 'iot.shelly.cloud:6012/jrpc'},
    'ble': {
      'rpc': {'enable': true},
    },
    'matter': {'enable': true},
    'mqtt': {
      'enable': false,
      'server': null,
      'client_id': null,
      'user': null,
      'ssl_ca': null,
      'topic_prefix': shellyTestId,
      'rpc_ntf': true,
      'status_ntf': false,
      'use_client_cert': false,
      'enable_rpc': true,
      'enable_control': true,
    },
  };
  String? mqttPass;

  /// `MQTT.GetStatus` connected.
  var mqttConnected = false;
  var scripts = <Object?>[];
  var jobs = <Object?>[];
  var hooks = <Object?>[];

  /// Methods called that change something.
  List<String> get writes => [
    for (final (m, _) in calls)
      if (m.endsWith('.SetConfig') || m == 'Shelly.SetAuth') m,
  ];

  @override
  Future<Object?> info(String host) async {
    if (gone || host != shellyTestHost) throw Exception('no answer');
    return {
      'id': shellyTestId,
      'model': 'S4SW-001X16EU',
      'gen': 4,
      'ver': '1.4.4',
      'auth_en': password != null,
    };
  }

  @override
  Future<Object?> rpc(
    String host,
    String method, {
    String? password,
    String? realm,
    Map<String, Object?>? params,
  }) async {
    if (gone || host != shellyTestHost) throw Exception('no answer');
    if (realm != null && realm != shellyTestId) throw StateError('realm');
    // Shelly.GetDeviceInfo is open even with a password, as on the device.
    if (this.password != null &&
        password != this.password &&
        method != 'Shelly.GetDeviceInfo') {
      throw const ShellyUnauthorized();
    }
    calls.add((method, params));
    onCall?.call(method);
    if (rpcErrors.contains(method)) throw ShellyRpcError(-103, method);
    final dot = method.indexOf('.');
    final component = method.substring(0, dot).toLowerCase();
    final verb = method.substring(dot + 1);
    switch (method) {
      case 'Wifi.GetStatus':
        wifiReads++;
        return {
          'status': rssi == null ? 'disconnected' : 'got ip',
          'rssi': rssi,
        };
      case 'Script.List':
        return {'scripts': scripts};
      case 'Schedule.List':
        return {'jobs': jobs, 'rev': 0};
      case 'Webhook.List':
        return {'hooks': hooks, 'rev': 0};
      case 'Shelly.GetDeviceInfo':
        return {'id': shellyTestId, 'auth_en': this.password != null};
      case 'Sys.GetConfig':
        return {
          'device': {'name': null},
        };
      case 'Shelly.SetAuth':
        if (authError) throw const ShellyRpcError(-103, 'Invalid argument');
        onSetAuth?.call();
        if (!ignore.contains(method)) {
          _check(params!['user'], shellyUser);
          _check(params['realm'], shellyTestId);
          // The password whose HA1 this is: the tests' only candidates.
          for (final p in candidates) {
            if (shellyHa1(shellyTestId, p) == params['ha1']) this.password = p;
          }
        }
        return null;
      case 'MQTT.GetStatus':
        return {'connected': mqttConnected};
      case 'Shelly.Reboot':
        scheduleMicrotask(() => onReboot?.call());
        return null;
      case 'Switch.GetStatus':
        _check(params?['id'], 0);
        return {'id': 0, 'source': 'HTTP_in', 'output': output};
      case 'Switch.Set':
        _check(params!['id'], 0);
        final wasOn = output;
        output = params['on'] == true && !neverOn;
        _toggle?.cancel();
        final after = params['toggle_after'];
        if (after is num && !stuck) {
          final on = output;
          _toggle = Timer(
            Duration(milliseconds: (after * 1000).round()),
            () => output = !on,
          );
        }
        return {'was_on': wasOn};
    }
    final c = config[component];
    if (c == null) throw ShellyRpcError(-114, 'no $method');
    if (component == 'switch') _check(params?['id'], 0);
    if (verb == 'GetConfig') {
      return {...c}..remove('pass');
    }
    if (verb == 'SetConfig') {
      if (!ignore.contains(method)) {
        final set = params!['config']! as Map<String, Object?>;
        for (final e in set.entries) {
          if (e.key == 'pass') {
            mqttPass = e.value as String?;
          } else if (e.value is Map) {
            c[e.key] = {...c[e.key]! as Map, ...e.value! as Map};
          } else {
            c[e.key] = e.value;
          }
        }
      }
      return {'restart_required': component == 'mqtt' || component == 'ble'};
    }
    throw ShellyRpcError(-114, 'no $method');
  }

  /// Passwords a test may set.
  static const candidates = ['gate-pass', 'new-gate-pass'];
}

void _check(Object? actual, Object? matcher) {
  if (actual != matcher) throw StateError('$actual != $matcher');
}

/// The Home for the setup tests: [onlineMessages] is `zg/<id>/online`.
class FakeShellyHome implements ShellyHome {
  FakeShellyHome({this.broker = defaultBroker});

  static const ShellyBroker defaultBroker = (
    server: '192.168.1.10:1883',
    user: 'zigdash',
    pass: 'broker-pass',
  );

  @override
  final ShellyBroker? broker;

  /// The retained copy each subscribe hands over first.
  ShellyOnline? kept;
  final _live = StreamController<ShellyOnline>.broadcast();
  var listeners = 0;

  /// The Shelly publishing its online now.
  void say(bool online) =>
      _live.add((online: online, kept: false, at: DateTime.now()));

  @override
  Stream<ShellyOnline> online(String id) {
    if (id != shellyTestId) throw StateError(id);
    return Stream.multi((c) {
      listeners++;
      final copy = kept;
      if (copy != null) scheduleMicrotask(() => c.add(copy));
      final sub = _live.stream.listen(c.add);
      c.onCancel = () {
        listeners--;
        return sub.cancel();
      };
    });
  }
}
