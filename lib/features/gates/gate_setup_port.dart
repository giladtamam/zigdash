/// The setup's link to the Home (GateSetupPort): the relay over MQTT, and
/// the Engine, which owns gates and the gate PIN
/// (docs/design/gate-press.md §3.1, §3.2, §3.4c). The Engine answers a
/// `/mark` on the gate's `result` topic and a `/pin` on `pin/result`,
/// `{id, ok: true}` or `{id, why}`, never retained; a retained copy that
/// changes after the request and shows what was asked
/// (`zigdash/gates/<ieee>`, `zigdash/gate/pinhash`) also counts as the
/// answer, so a request whose answer was lost isn't repeated.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import '../../engine/automation.dart';
import '../../engine/engine_installer.dart';
import '../../engine/engine_providers.dart' show EngineView, MqttHubLink;
import '../../engine/engine_status.dart' show EngineTopics, HubEnginePhase;
import '../../mqtt/endpoint.dart';
import '../../mqtt/mqtt_manager.dart';
import '../devices/device_profile.dart';
import '../discovery/models/z2m_device.dart';
import '../panels/services/auto_close_config_publisher.dart';
import '../panels/services/automation_config_publisher.dart';
import 'gate.dart';
import 'gate_phone.dart';
import 'gate_matcher.dart';
import 'gate_pin.dart';
import 'gate_relay_uses.dart';
import 'gate_setup.dart';
import 'gate_setup_screen.dart';
import 'shelly_setup.dart';

/// The Engine's `why` on a refused `/mark` or `/pin`. Anything this app
/// doesn't know stops setup at the blockers screen, never reads as "no
/// answer" (which invites another try).
GateSetupError gateSetupErrorOf(Object? why) => switch (why) {
  'wrong_pin' => GateSetupError.wrongPin,
  'not_home' => GateSetupError.notHome,
  'stopped' => GateSetupError.engineOff,
  'check_expired' => GateSetupError.checkExpired,
  'pin_exists' => GateSetupError.pinExists,
  // The no-file settle (§3.1): the same request works a moment later.
  'not_ready' => GateSetupError.noAnswer,
  // A rule, group or second gang uses it, and anything newer.
  _ => GateSetupError.blocked,
};

/// The Engine as gates need it: running, and saying it handles gates.
bool engineRunsGates(EngineView v) =>
    v.phase == HubEnginePhase.running && (v.report?.supportsGates ?? false);

/// [GateSetupPort] for the relay [ieee] (friendly name [name], gang
/// [endpoint], null for the whole device) under the Zigbee2MQTT [base].
/// With [shelly], a Shelly gate instead ([GateKind.shelly]): [ieee] is its
/// Shelly id and [name] its name; the settings and the test press go to it
/// over the local network, and its door sensor is its own input.
/// [knownGate] is this phone's own answer (the guard's cache, which counts
/// every device while it can't be read). [engineUntil] is the Home's first
/// Engine view that passes a test within a wait (else the last one, or it
/// throws); [engineSource] the Engine this app ships.
class MqttGateSetupPort implements GateSetupPort {
  MqttGateSetupPort({
    required MqttManager mgr,
    required this.base,
    required String ieee,
    required this.name,
    this.endpoint,
    this.pressSeconds = 1,
    ShellySetup? shelly,
    required Future<EngineView> Function() engine,
    required Future<bool> Function() knownGate,
    required Future<EngineView> Function(
      bool Function(EngineView) ok,
      Duration wait,
    )
    engineUntil,
    required Future<String> Function() engineSource,
    required this.phoneId,
    this.phoneName,
    DateTime Function() now = DateTime.now,
    Random? random,
    this.answerWait = const Duration(seconds: 5),
    this.listWait = const Duration(seconds: 3),
    this.quiet = const Duration(milliseconds: 300),
    this.engineStateWait = const Duration(seconds: 35),
    this.installWait = const Duration(seconds: 10),
    this.engineUpWait = const Duration(seconds: 20),
    this.clockWait = const Duration(seconds: 2),
  }) : _mgr = mgr,
       _shelly = shelly,
       ieee = normalizeIeee(ieee),
       _engine = engine,
       _engineUntil = engineUntil,
       _engineSource = engineSource,
       _knownGate = knownGate,
       _now = now,
       _random = random ?? Random.secure() {
    _follow(GateTopics.gate(this.ieee), (m) {
      _gateCopy = GateEntry.parse(this.ieee, m.payload) ?? _gateCopy;
      _copies.add(null);
    });
    _follow(GateTopics.pinHash, (m) {
      try {
        _pinHash = m.payload.isEmpty ? null : jsonDecode(m.payload);
        _pinHashHeard = true;
      } catch (_) {}
      _copies.add(null);
    });
  }

  final MqttManager _mgr;
  final String base;
  final String ieee;
  final String name;
  final String? endpoint;
  final ShellySetup? _shelly;

  @override
  GateKind get kind => _shelly == null ? GateKind.relay : GateKind.shelly;

  /// The press length every mark carries: a gate's own when setup is run
  /// again (the Engine stores what the mark says), else the default 1 s.
  final num pressSeconds;
  final Future<EngineView> Function() _engine;
  final Future<EngineView> Function(bool Function(EngineView), Duration)
  _engineUntil;
  final Future<String> Function() _engineSource;
  final Future<bool> Function() _knownGate;
  final DateTime Function() _now;
  final Random _random;

  /// How long the Engine has to answer a request.
  final Duration answerWait;

  /// How long a retained list (devices, groups, configs, rules) may take.
  final Duration listWait;

  /// No new retained message for this long: the list has all come.
  final Duration quiet;

  /// The Engine states every 30 s, each after its gates (§3.1).
  final Duration engineStateWait;

  /// How long Zigbee2MQTT has to answer the Engine's save.
  final Duration installWait;

  /// After the save, how long the Engine has to run with gates.
  final Duration engineUpWait;

  /// How long the guided press waits for the hub's clock (§3.3).
  final Duration clockWait;

  /// This phone's gate id (gatePhoneId): the `from` of its pings and
  /// presses.
  final String phoneId;

  /// This phone's name (gatePhoneName): the guided press's `n`, so its
  /// history row names the phone as any other press does.
  final String? phoneName;

  final _subs = <StreamSubscription<Object?>>[];
  final _topics = <String>[];
  var _disposed = false;

  /// Fires after a retained gate copy or PIN hash was taken in.
  final _copies = StreamController<void>.broadcast();

  GateEntry? _gateCopy;
  Object? _pinHash;
  var _pinHashHeard = false;
  var _sensors = const <GateSensorChoice>[];

  String get _stateTopic => '$base/$name';
  String get _switchKey => endpoint == null ? 'state' : 'state_$endpoint';
  bool get _atHome => _mgr.activeEndpoint == MqttEndpoint.local;

  /// The `rev` of the gate copy last heard, for what the phone keeps when
  /// setup ends.
  int? get gateRev => _gateCopy?.rev;

  void _follow(String topic, void Function(MqttRxMessage) onMessage) {
    // A check still running when setup closed opens nothing new.
    if (_disposed) return;
    _topics.add(topic);
    _subs.add(_mgr.subscribe(topic).listen(onMessage));
  }

  /// Follows [topic] for the port's life and completes once the broker
  /// has sent what it keeps for it (SUBACK, then the quiet time): only
  /// messages after that are the device answering.
  Future<void> _ready(String topic) => _readyTopics.putIfAbsent(topic, () {
    _follow(topic, (_) {});
    return () async {
      try {
        await _mgr.subscribedOn(topic).timeout(listWait);
      } catch (_) {}
      await Future<void>.delayed(quiet);
    }();
  });

  final _readyTopics = <String, Future<void>>{};

  /// This session's new messages on [topic] only: never a replay of a
  /// stored one (a stale OFF would pass a relay that never moved).
  Stream<MqttRxMessage> _live(String topic) =>
      _mgr.messages.where((m) => m.topic == topic);

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    for (final t in _topics) {
      _mgr.unsubscribe(t);
    }
    unawaited(_copies.close());
  }

  // PIN and gate ------------------------------------------------------------

  @override
  bool get homeHasPin =>
      GatePinHash.fromJson(_pinHash) != null || GatePinHash.isNewer(_pinHash);

  @override
  bool get isGate => _gateCopy?.isGate ?? false;

  /// [isGate], also from the manager's newest message on the gate's topic
  /// (set before any listener runs, so it doesn't hang on which stream
  /// delivered first).
  bool get _gateNow {
    final topic = GateTopics.gate(ieee);
    for (final m in _mgr.liveUnder(topic)) {
      if (m.topic == topic &&
          (GateEntry.parse(ieee, m.payload)?.isGate ?? false)) {
        return true;
      }
    }
    return isGate;
  }

  /// Right before each direct relay command: still at home, still not a
  /// gate.
  void _stillFree() {
    if (!_atHome || _gateNow) {
      throw StateError('direct relay commands: not a gate, at home only');
    }
  }

  @override
  Future<bool> checkPin(String pin) async {
    if (!_pinHashHeard) {
      await _mgr
          .subscribe(GateTopics.pinHash)
          .first
          .timeout(answerWait)
          .whenComplete(() => _mgr.unsubscribe(GateTopics.pinHash));
    }
    // A newer hash format: the PIN step says to update ZigDash.
    if (GatePinHash.isNewer(_pinHash)) throw const GatePinFormatNewer();
    return _verify(_pinHash, pin);
  }

  /// PBKDF2 (20,000 rounds on the Engine) off the UI thread.
  static Future<bool> _verify(Object? json, String pin) async {
    final hash = GatePinHash.fromJson(json);
    if (hash == null) return false;
    return Isolate.run(() => hash.verify(pin));
  }

  @override
  Future<GateSetupError?> mark({
    required GateInput input,
    required GateSensor? sensor,
    String? pin,
  }) {
    if (!_atHome) return Future.value(GateSetupError.notHome);
    final gate = Gate(
      ieee: ieee,
      name: name,
      endpoint: endpoint,
      input: input,
      kind: kind,
      sensor: sensor,
      pressSeconds: pressSeconds,
    );
    return _ask(
      topic: GateTopics.mark(ieee),
      resultTopic: GateTopics.result(ieee),
      body: {'gate': gate.toJson(), 'pin': ?pin},
      version: () => _gateCopy?.rev,
      stored: () async {
        final copy = _gateCopy;
        final now = copy?.gate;
        return now != null &&
            copy!.status == GateStatus.active &&
            now.endpoint == endpoint &&
            now.input == input &&
            jsonEncode(now.sensor?.toJson()) == jsonEncode(sensor?.toJson());
      },
    );
  }

  /// Sends [body] with a fresh id and waits for the Engine's answer with
  /// that id, or for the retained copy to change ([version]) to what was
  /// asked ([stored]). With neither in time, a copy that already shows it
  /// counts too (the answer was lost; the hub has what was asked).
  Future<GateSetupError?> _ask({
    required String topic,
    required String resultTopic,
    required Map<String, Object?> body,
    required Object? Function() version,
    required Future<bool> Function() stored,
  }) async {
    final id = _newId();
    final answer = Completer<GateSetupError?>();
    void settle(GateSetupError? e) {
      if (!answer.isCompleted) answer.complete(e);
    }

    final before = version();
    final subs = [
      _mgr.subscribe(resultTopic).listen((m) {
        final r = _decode(m.payload);
        // Another phone's request, or one this phone has given up on.
        if (r == null || r['id'] != id) return;
        settle(r['ok'] == true ? null : gateSetupErrorOf(r['why']));
      }),
      _copies.stream.listen((_) async {
        if (version() != before && await stored()) settle(null);
      }),
    ];
    try {
      // The answer comes once, right after the request: be subscribed
      // first.
      try {
        await _mgr.subscribedOn(resultTopic).timeout(listWait);
      } catch (_) {}
      if (!_mgr.isConnected) return GateSetupError.noAnswer;
      _mgr.publish(topic, jsonEncode({'id': id, ...body}), '');
      try {
        return await answer.future.timeout(answerWait);
      } on TimeoutException {
        return await stored() ? null : GateSetupError.noAnswer;
      }
    } finally {
      _mgr.unsubscribe(resultTopic);
      for (final s in subs) {
        unawaited(s.cancel());
      }
    }
  }

  // The hub press (guided check) -------------------------------------------

  @override
  Future<bool> press() async {
    if (!_atHome) return false;
    final id = _newId();
    final resultTopic = GateTopics.result(ieee);
    final answer = Completer<bool>();
    final listener = _mgr.subscribe(resultTopic).listen((m) {
      final r = _decode(m.payload);
      if (r == null || r['id'] != id || answer.isCompleted) return;
      // Late by the hub's clock: ask it again, so a retry is on time.
      if (r['why'] == 'late') _mgr.hubClock.late();
      answer.complete(r['ok'] == true);
    });
    try {
      try {
        await _mgr.subscribedOn(resultTopic).timeout(listWait);
      } catch (_) {}
      if (!_mgr.isConnected) return false;
      // In the hub's clock, as every press (§3.3): no answer to the ping,
      // no press; never the phone's clock.
      if (await _mgr.hubClock.hubTime(from: phoneId, wait: clockWait) == null) {
        return false;
      }
      final at = _mgr.hubClock.hubNow();
      if (at == null || !_mgr.isConnected) return false;
      _mgr.publish(
        GateTopics.press(ieee),
        jsonEncode({
          'id': id,
          'at': at,
          'expect': 'any',
          'check': true,
          'from': phoneId,
          if (phoneName != null && phoneName!.isNotEmpty) 'n': phoneName,
          'h': GateHow.app.name,
        }),
        '',
      );
      return await answer.future.timeout(answerWait, onTimeout: () => false);
    } finally {
      _mgr.unsubscribe(resultTopic);
      unawaited(listener.cancel());
    }
  }

  // Layer 1: the relay times itself ---------------------------------------

  /// A Zigbee relay: judged on the first live report that shows the
  /// settings, else the last one that came (a report sent just before the
  /// write still shows the old values); throws when the relay sent none.
  ///
  /// A Shelly: its no-stick config, written and read back over the local
  /// network; any other stop (no answer, its password) throws.
  @override
  Future<bool> writeRelaySettings(num pressSeconds) async {
    final shelly = _shelly;
    if (shelly != null) {
      await _refuseUnlessFree();
      _stillFree();
      return switch (await shelly.noStick(pressSeconds)) {
        null => true,
        ShellySetupStop.output => false,
        final stop => throw StateError('no-stick config: ${stop.name}'),
      };
    }
    await _ready(_stateTopic);
    await _refuseUnlessFree();
    Map<String, Object?>? last;
    final report = _waitForState((s) {
      last = s;
      return gateRelaySettingsReadBack(s);
    }, listWait);
    _stillFree();
    _mgr.publish(
      '$_stateTopic/set',
      jsonEncode(gateRelaySettings(pressSeconds)),
      '',
    );
    final state = await report ?? last;
    if (state == null) throw TimeoutException('no state after the settings');
    return gateRelaySettingsReadBack(state);
  }

  @override
  Future<({DateTime? onAt, DateTime? offAt})> testPress(
    num pressSeconds,
  ) async {
    final shelly = _shelly;
    if (shelly != null) {
      // Switch.Set with toggle_after over the local network: the Shelly
      // isn't a gate yet, and the wire to the board is off.
      await _refuseUnlessFree();
      _stillFree();
      return shelly.testPress(pressSeconds);
    }
    await _ready(_stateTopic);
    await _refuseUnlessFree();
    final limit = Duration(milliseconds: ((pressSeconds + 1) * 1000).round());
    DateTime? onAt;
    DateTime? offAt;
    final done = Completer<void>();
    Timer? deadline;
    // Up to the limit for ON to come, then the limit again from ON (timers
    // run on the monotonic clock: a clock step changes nothing).
    void arm() {
      deadline?.cancel();
      deadline = Timer(limit, () {
        if (!done.isCompleted) done.complete();
      });
    }

    final sub = _live(_stateTopic).listen((m) {
      final v = _decode(m.payload)?[_switchKey];
      if (v == 'ON' && onAt == null) {
        onAt = _now();
        arm();
      }
      if (v == 'OFF' && onAt != null) {
        offAt ??= _now();
        if (!done.isCompleted) done.complete();
      }
    });
    try {
      // A direct ON with no on_time and no hub OFF: the relay isn't a gate
      // yet, and the wire to the board is off (§3.2 layer 1).
      _stillFree();
      _mgr.publish('$_stateTopic/set', jsonEncode({_switchKey: 'ON'}), '');
      arm();
      await done.future;
    } finally {
      deadline?.cancel();
      await sub.cancel();
    }
    if (offAt == null) {
      // It didn't end the press itself: end it here (safe with the wire
      // off), and it can't be a gate.
      _mgr.publish('$_stateTopic/set', jsonEncode({_switchKey: 'OFF'}), '');
    }
    return (onAt: onAt, offAt: offAt);
  }

  /// The direct relay commands are only for a relay that is surely not a
  /// gate, at home (§3.1, §3.2): this connection's retained copy of it has
  /// had its chance to arrive (SUBACK, then the quiet time), the Engine
  /// has stated itself on this connection (it sends its gates before each
  /// state, so a broker that lost them has them again), and neither that
  /// copy nor this phone's cache says gate.
  Future<void> _refuseUnlessFree() async {
    if (!_atHome) throw StateError('direct relay commands: at home only');
    await _mgr.subscribedOn(GateTopics.gate(ieee)).timeout(listWait);
    await Future<void>.delayed(quiet);
    await _engineStatedNow();
    if (await _knownGate()) {
      throw StateError('direct relay commands: not on a gate');
    }
    _stillFree();
  }

  /// Waits for an Engine state from this connection (not one saved from
  /// an earlier session); throws after [engineStateWait].
  Future<void> _engineStatedNow() async {
    final gen = _mgr.connectionGeneration;
    bool current(MqttRxMessage m) =>
        m.topic == EngineTopics.state && m.connectionGeneration == gen;
    if (_mgr.liveUnder(EngineTopics.state).any(current)) return;
    final keep = _mgr.subscribe(EngineTopics.state).listen((_) {});
    try {
      await _mgr.messages.firstWhere(current).timeout(engineStateWait);
    } finally {
      _mgr.unsubscribe(EngineTopics.state);
      unawaited(keep.cancel());
    }
  }

  /// The relay's next live state report that passes [test], or null.
  /// (The state topic is followed by [_ready].)
  Future<Map<String, Object?>?> _waitForState(
    bool Function(Map<String, Object?>) test,
    Duration wait,
  ) => _live(_stateTopic)
      .map((m) => _decode(m.payload))
      .where((s) => s != null && test(s))
      .cast<Map<String, Object?>?>()
      .first
      .timeout(wait, onTimeout: () => null);

  // Door sensors ------------------------------------------------------------

  @override
  List<GateSensorChoice> get sensors => _sensors;

  /// Where [sensor] reports, and its value's key there: a Shelly gate's
  /// own input in the Engine's `zigdash/gate/<id>/state` (a Shelly isn't in
  /// Zigbee2MQTT's device list), else the device's Zigbee2MQTT topic.
  (String, String) _sensorAt(GateSensorChoice sensor) =>
      sensor.property == shellyGateInput
      ? (GateTopics.state(normalizeIeee(sensor.ieee)), 'input')
      : ('$base/${sensor.name}', sensor.property);

  @override
  Object? sensorValueNow(GateSensorChoice sensor) {
    final (topic, key) = _sensorAt(sensor);
    for (final m in _mgr.liveUnder(topic)) {
      if (m.topic == topic) return _decode(m.payload)?[key];
    }
    return null;
  }

  @override
  Stream<Object?> sensorReadings(GateSensorChoice sensor) async* {
    final (topic, key) = _sensorAt(sensor);
    await _ready(topic);
    // A Shelly's input is null while the hub hasn't heard it: no reading.
    final shelly = sensor.property == shellyGateInput;
    yield* _live(topic)
        .map((m) => _decode(m.payload))
        .where(
          (s) => s != null && s.containsKey(key) && (!shelly || s[key] != null),
        )
        .map((s) => s![key]);
  }

  // What blocks setup -------------------------------------------------------

  /// Throws when the Engine, the device or group list can't be read: the
  /// screen then says the hub didn't answer, and nothing is cleared. With
  /// [hubOnly] a missing list is no failure: the Engine's question can
  /// still be answered and its install sent.
  @override
  Future<Set<GateSetupBlocker>> blockers({bool hubOnly = false}) async {
    final out = <GateSetupBlocker>{};
    if (!_atHome) out.add(GateSetupBlocker.notHome);
    // The Home's PIN hash as the broker keeps it, before setup goes on: a
    // hash heard late would send the first mark without the PIN, and the
    // refusal back through the PIN step (a run on a gate would then press
    // twice again).
    final pinHash = _ready(GateTopics.pinHash);
    final view = await _engine();
    final report = view.report;
    if (view.phase == HubEnginePhase.running && report != null) {
      if (!report.supportsGates) out.add(GateSetupBlocker.engineOutdated);
    } else {
      out.add(GateSetupBlocker.engineOff);
    }
    await pinHash;
    if (GatePinHash.isNewer(_pinHash)) out.add(GateSetupBlocker.appOutdated);

    final (devicesRaw, groupsRaw, autoCloses, schedules, rules) = await (
      _retained('$base/bridge/devices'),
      _retained('$base/bridge/groups'),
      _retainedUnder(AutoCloseConfigPublisher.configTopic('+')),
      _retainedUnder(AutomationConfigPublisher.configTopic('+')),
      _retainedUnder(EngineTopics.rule('+')),
    ).wait;
    final devices = devicesRaw == null ? null : parseBridgeDevices(devicesRaw);
    final groups = groupsRaw == null ? null : parseBridgeGroups(groupsRaw);
    final uses = relayUses(
      ieee: ieee,
      name: name,
      base: base,
      ieeeByName: devices == null
          ? null
          : {
              for (final d in devices)
                if (d.ieeeAddress != null) d.friendlyName: d.ieeeAddress!,
            },
      groups: groups,
      rules: [
        for (final e in rules.entries)
          if (Automation.decode(e.key.split('/').last, e.value) case final r?)
            r,
      ],
      autoCloses: [
        for (final p in autoCloses.values)
          if (parseAutomationConfig(p) case final c?) c,
      ],
      schedules: [
        for (final p in schedules.values)
          if (parseAutomationConfig(p) case final c?) c,
      ],
    );
    // A Shelly isn't in Zigbee2MQTT: no rule or group reaches it there.
    if (_shelly != null) {
      _listShellySensor();
    } else if (uses == null && !hubOnly) {
      throw StateError('the device or group list is missing');
    }
    _engineInstallable =
        _atHome &&
        switch (view.phase) {
          HubEnginePhase.running ||
          HubEnginePhase.paused ||
          HubEnginePhase.stoppedSelf => true,
          // 3.6.2: rules waiting for the Engine are asked about first.
          HubEnginePhase.notInstalled => rules.isEmpty,
          _ => false,
        };
    if (_shelly == null) {
      if (uses != null && uses.usedByRule) {
        out.add(GateSetupBlocker.usedByRule);
      }
      if (uses != null && uses.inGroup) out.add(GateSetupBlocker.inGroup);
      if (devices != null) _listSensors(devices);
    }
    return out;
  }

  var _engineInstallable = false;

  @override
  bool get engineInstallable => _engineInstallable;

  /// Saves the Engine this app ships over Zigbee2MQTT's bridge (it
  /// installs, updates and restarts it), then waits for it to run with
  /// gates: the blockers' own 6 s wait would still see the old phase. A
  /// first install while rules wait for the Engine is the 3.6.2 question,
  /// asked in Automations; a hub with external JavaScript off needs the
  /// consent there too.
  @override
  Future<GateEngineInstall> installEngine() async {
    if (!_atHome || !_mgr.isConnected) return GateEngineInstall.notSent;
    try {
      final view = await _engine();
      switch (view.phase) {
        case HubEnginePhase.notInstalled:
          final rules = await _retainedUnder(EngineTopics.rule('+'));
          if (rules.isNotEmpty) return GateEngineInstall.needsUser;
        case HubEnginePhase.running ||
            HubEnginePhase.paused ||
            HubEnginePhase.stoppedSelf:
          break;
        default:
          return GateEngineInstall.notSent;
      }
      final installer = EngineInstaller(
        MqttHubLink(_mgr),
        base: base,
        answerWithin: installWait,
      );
      final (answer, _) = await installer.install(await _engineSource());
      if (answer != HubAnswer.ok) return GateEngineInstall.notSent;
    } catch (_) {
      return GateEngineInstall.notSent;
    }
    try {
      await _engineUntil(engineRunsGates, engineUpWait);
    } catch (_) {
      // Not up yet: the check says what is left.
    }
    return GateEngineInstall.installed;
  }

  /// A Shelly gate's only door sensor: its own input (the Engine replaces
  /// any other).
  void _listShellySensor() {
    unawaited(_ready(GateTopics.state(ieee)));
    _sensors = [(ieee: ieee, name: name, property: shellyGateInput)];
  }

  void _listSensors(List<Z2mDevice> devices) {
    final choices = <GateSensorChoice>[];
    for (final d in devices) {
      final dIeee = d.ieeeAddress;
      if (dIeee == null || normalizeIeee(dIeee) == ieee) continue;
      for (final f in classifyExposes(d.rawExposes).doorContacts) {
        choices.add((ieee: dIeee, name: d.friendlyName, property: f.property));
      }
    }
    // Followed for the sensor step: its value now and its new readings.
    for (final c in choices) {
      unawaited(_ready('$base/${c.name}'));
    }
    _sensors = choices;
  }

  /// A retained message's payload, or null when none comes in [listWait].
  Future<String?> _retained(String topic) async {
    try {
      final m = await _mgr.subscribe(topic).first.timeout(listWait);
      return m.payload;
    } on TimeoutException {
      return null;
    } finally {
      _mgr.unsubscribe(topic);
    }
  }

  /// Every retained message under a `…/+/…` [pattern], by topic: this
  /// session's, then what comes by the subscription's SUBACK plus [quiet]
  /// (at most [listWait] twice). Empty payloads are deletions.
  Future<Map<String, String>> _retainedUnder(String pattern) async {
    final plus = pattern.indexOf('+');
    final prefix = pattern.substring(0, plus);
    final match = RegExp(
      '^${RegExp.escape(prefix)}[^/]+'
      '${RegExp.escape(pattern.substring(plus + 1))}\$',
    );
    final payloads = <String, String>{
      for (final m in _mgr.liveUnder(prefix))
        if (match.hasMatch(m.topic)) m.topic: m.payload,
    };
    var seen = 0;
    final sub = _mgr.subscribe(pattern).listen((m) {
      payloads[m.topic] = m.payload;
      seen++;
    });
    try {
      // No SUBACK, or the broker dropped: the list can't be told (a rule
      // missed here would be cleared).
      await _mgr.subscribedOn(pattern).timeout(listWait);
      if (!_mgr.isConnected) throw StateError('disconnected: $pattern');
      // A quiet time with nothing new, at most twice [listWait] in all.
      final rounds = max(
        1,
        (listWait * 2).inMicroseconds ~/ max(1, quiet.inMicroseconds),
      );
      for (var i = 0; i < rounds; i++) {
        final before = seen;
        await Future<void>.delayed(quiet);
        if (seen == before) break;
      }
    } finally {
      _mgr.unsubscribe(pattern);
      unawaited(sub.cancel());
    }
    payloads.removeWhere((_, p) => p.isEmpty);
    return payloads;
  }

  // -------------------------------------------------------------------------

  String _newId() =>
      List.generate(12, (_) => _random.nextInt(16).toRadixString(16)).join();

  static Map<String, Object?>? _decode(String payload) {
    try {
      final j = jsonDecode(payload);
      return j is Map<String, Object?> ? j : null;
    } catch (_) {
      return null;
    }
  }
}
