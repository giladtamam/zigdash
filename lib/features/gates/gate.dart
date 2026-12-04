/// ZigGate: a relay that opens a gate (docs/design/gate-press.md). The hub's
/// Engine owns the gates; phones read its retained copies and ask it for
/// changes. This file is the wire format and a Home's set of gates.
library;

import 'dart:convert';

/// MQTT topics of the gate contract (§3.1, §3.3).
abstract final class GateTopics {
  /// Every gate's retained, read-only copy (written by the Engine only).
  static const String gatesFilter = 'zigdash/gates/#';
  static const String _gatesPrefix = 'zigdash/gates/';

  static String gate(String ieee) => '$_gatesPrefix$ieee';
  static String press(String ieee) => 'zigdash/gate/$ieee/press';
  static String mark(String ieee) => 'zigdash/gate/$ieee/mark';
  static String result(String ieee) => 'zigdash/gate/$ieee/result';
  static String state(String id) => 'zigdash/gate/$id/state';
  static const String ping = 'zigdash/gate/ping';
  static const String pong = 'zigdash/gate/pong';
  static const String pin = 'zigdash/gate/pin';
  static const String pinHash = 'zigdash/gate/pinhash';

  /// The gate history (Engine gates: 2, ziggate-history.md §2.1–2.2): the
  /// retained log and phones map, and this phone's own entry's changes.
  static const String log = 'zigdash/gate/log';
  static const String phones = 'zigdash/gate/phones';
  static const String phonesSet = 'zigdash/gate/phones/set';
  static const String phonesResult = 'zigdash/gate/phones/result';

  /// The ieee of a `zigdash/gates/<ieee>` topic, or null for any other.
  static String? ieeeOf(String topic) {
    if (!topic.startsWith(_gatesPrefix)) return null;
    final ieee = topic.substring(_gatesPrefix.length);
    return ieee.isEmpty || ieee.contains('/') ? null : ieee;
  }
}

/// The wire version this app reads. An entry with another `v` is still a
/// gate (it must never draw as a plain switch), but with presses off.
const int gateWireVersion = 1;

/// The gate board's input: a dedicated OPEN input, or one step-by-step
/// input (open → stop → close → stop) where a press can close the gate.
enum GateInput { open, step }

/// A dry-contact relay the hub pulses, a garage/gate controller that
/// makes its own pulse (§2b), or a Shelly Wi-Fi relay on the Home's broker,
/// keyed by its Shelly id.
enum GateKind { relay, trigger, shelly }

/// A Shelly gate's door sensor: its own wired input (the Engine's sensor
/// property for it).
const shellyGateInput = 'input:0';

/// What a Shelly gate's `zigdash/gate/<id>/state` says: each value null
/// until the hub has heard it.
class ShellyGateState {
  const ShellyGateState({this.output, this.input, this.online});

  final bool? output;
  final bool? input;
  final bool? online;

  /// Null for anything that isn't a v1 state.
  static ShellyGateState? parse(String payload) {
    Object? json;
    try {
      json = jsonDecode(payload);
    } catch (_) {
      return null;
    }
    if (json is! Map || json['v'] != gateWireVersion) return null;
    bool? flag(Object? v) => v is bool ? v : null;
    return ShellyGateState(
      output: flag(json['output']),
      input: flag(json['input']),
      online: flag(json['online']),
    );
  }
}

/// The door sensor that tells the hub whether the gate is closed.
class GateSensor {
  const GateSensor({
    required this.ieee,
    required this.property,
    required this.closedValue,
  });

  final String ieee;
  final String property;
  final Object? closedValue;

  Map<String, Object?> toJson() => {
    'ieee': ieee,
    'property': property,
    'closedValue': closedValue,
  };

  static GateSensor? fromJson(Object? json) {
    if (json is! Map) return null;
    final ieee = json['ieee'];
    final property = json['property'];
    if (ieee is! String || property is! String) return null;
    return GateSensor(
      ieee: normalizeIeee(ieee),
      property: property,
      closedValue: json['closedValue'],
    );
  }
}

final _endpointName = RegExp(r'^[a-z][a-z0-9_]*$');

/// One gate as the Engine publishes it.
class Gate {
  const Gate({
    required this.ieee,
    required this.name,
    this.endpoint,
    this.input = GateInput.step,
    this.kind = GateKind.relay,
    this.sensor,
    this.pressSeconds = 1,
  });

  final String ieee;

  /// The device's Zigbee2MQTT friendly name, kept current by the Engine.
  final String name;
  final String? endpoint;
  final GateInput input;
  final GateKind kind;
  final GateSensor? sensor;

  /// How long one press closes the contact, 0.5–3 s (layer 1 writes it to
  /// the relay as inching).
  final num pressSeconds;

  /// The key that switches this gate: `trigger` on a controller, else
  /// `state`, or `state_<endpoint>` when the relay has gangs. A plain toggle
  /// of a device with no switch list (a controller) goes through it.
  String get ownKey => kind == GateKind.trigger
      ? 'trigger'
      : (endpoint == null ? 'state' : 'state_$endpoint');

  /// Whether a command key is this gate's own switch, the only one a tap
  /// may press: `trigger` on a controller, any state key on a whole-device
  /// relay, only `state_<endpoint>` on a one-gang gate. The device's other
  /// gangs are not plain switches either: they are refused (one gate per
  /// device, docs/design/gate-press.md §3.1, §3.5).
  bool switchesGate(String key) {
    if (kind == GateKind.trigger) return key == 'trigger';
    final ep = endpoint;
    if (ep == null) return key == 'state' || key.startsWith('state_');
    return key == 'state_$ep';
  }

  Map<String, Object?> toJson() => {
    'ieee': ieee,
    'name': name,
    if (endpoint != null) 'endpoint': endpoint,
    'input': input.name,
    'kind': kind.name,
    'sensor': sensor?.toJson(),
    'pressSeconds': pressSeconds,
  };

  /// Unknown or missing values fall to the safe side: step-by-step, relay.
  static Gate? fromJson(String ieee, Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    if (name is! String || name.isEmpty) return null;
    final seconds = json['pressSeconds'];
    // The endpoint is the expose suffix (`state_<endpoint>`, e.g. `l2`),
    // never a numeric id or `default`, which Zigbee2MQTT resolves to some
    // other gang; anything else makes the entry unreadable (presses off).
    final rawEndpoint = json['endpoint'];
    final String? endpoint;
    if (rawEndpoint == null) {
      endpoint = null;
    } else if (rawEndpoint is String &&
        _endpointName.hasMatch(rawEndpoint) &&
        rawEndpoint != 'default') {
      endpoint = rawEndpoint;
    } else {
      return null;
    }
    return Gate(
      ieee: ieee,
      name: name,
      endpoint: endpoint,
      input: json['input'] == 'open' ? GateInput.open : GateInput.step,
      kind: switch (json['kind']) {
        'trigger' => GateKind.trigger,
        'shelly' => GateKind.shelly,
        _ => GateKind.relay,
      },
      sensor: GateSensor.fromJson(json['sensor']),
      pressSeconds: seconds is num ? seconds.clamp(0.5, 3) : 1,
    );
  }
}

/// What a retained `zigdash/gates/<ieee>` says about one device.
enum GateStatus {
  /// A gate this app understands.
  active,

  /// A gate written by a newer Engine: still a gate, presses off.
  unknownVersion,

  /// Unmarked (a tombstone): a plain switch again.
  removed,
}

class GateEntry {
  const GateEntry({
    required this.ieee,
    required this.status,
    this.rev = 0,
    this.gate,
  });

  final String ieee;
  final GateStatus status;

  /// Only to spot a change; the latest retained copy always wins.
  final int rev;

  /// Set when [status] is [GateStatus.active].
  final Gate? gate;

  bool get isGate => status != GateStatus.removed;

  /// Parses a retained copy. Null for an empty payload (the broker deleting
  /// it), which says nothing: the Engine republishes what it owns.
  static GateEntry? parse(String rawIeee, String payload) {
    if (payload.isEmpty) return null;
    final ieee = normalizeIeee(rawIeee);
    Object? json;
    try {
      json = jsonDecode(payload);
    } catch (_) {
      json = null;
    }
    if (json is! Map) {
      // Unreadable: still a gate, presses off.
      return GateEntry(ieee: ieee, status: GateStatus.unknownVersion);
    }
    final rev = json['rev'] is int ? json['rev'] as int : 0;
    if (json['v'] != gateWireVersion) {
      return GateEntry(ieee: ieee, status: GateStatus.unknownVersion, rev: rev);
    }
    if (json['removed'] == true) {
      return GateEntry(ieee: ieee, status: GateStatus.removed, rev: rev);
    }
    final gate = Gate.fromJson(ieee, json);
    if (gate == null) {
      return GateEntry(ieee: ieee, status: GateStatus.unknownVersion, rev: rev);
    }
    return GateEntry(
      ieee: ieee,
      status: GateStatus.active,
      rev: rev,
      gate: gate,
    );
  }

  Map<String, Object?> toJson() => {
    'ieee': ieee,
    'status': status.name,
    'rev': rev,
    if (gate != null) 'gate': gate!.toJson(),
  };

  static GateEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final rawIeee = json['ieee'];
    if (rawIeee is! String) return null;
    final ieee = normalizeIeee(rawIeee);
    final status =
        GateStatus.values.where((s) => s.name == json['status']).firstOrNull ??
        GateStatus.unknownVersion;
    final gate = Gate.fromJson(ieee, json['gate']);
    return GateEntry(
      ieee: ieee,
      status: status == GateStatus.active && gate == null
          ? GateStatus.unknownVersion
          : status,
      rev: json['rev'] is int ? json['rev'] as int : 0,
      gate: gate,
    );
  }
}

/// Ieees compare case-insensitively (Zigbee2MQTT writes them lower-case).
String normalizeIeee(String ieee) => ieee.toLowerCase();

/// A Home's gates, as last read from the hub. Cached per Home (also for the
/// headless shortcut engine), so a gate tile never draws as a plain switch
/// while the broker reconnects.
///
/// A cache that can't be read is [suspect]: every device may be a gate until
/// [confirm] is called. The wiring confirms once it has heard the Engine
/// live (the Engine republishes every gate before its state on each 30 s
/// tick, docs/design/gate-press.md §3.1, so a live state means the gates
/// have just been sent), or, when the Engine is absent (no state at all),
/// once the broker's retained `zigdash/gates/#` burst has arrived: with
/// the Engine off there are no presses, and the retained copies are then
/// the best the Home has.
class HomeGates {
  /// Entries are keyed by their own (normalised) ieee, whatever key the
  /// caller used.
  HomeGates([Map<String, GateEntry>? entries, bool suspect = false])
    : _entries = _byIeee(entries?.values ?? const []),
      _suspect = suspect;

  /// Two entries for one ieee: the gate side wins, as in [decode].
  static Map<String, GateEntry> _byIeee(Iterable<GateEntry> entries) {
    final out = <String, GateEntry>{};
    for (final e in entries) {
      final key = normalizeIeee(e.ieee);
      final before = out[key];
      if (before == null || !before.isGate) out[key] = e;
    }
    return out;
  }

  final Map<String, GateEntry> _entries;
  bool _suspect;

  bool get suspect => _suspect;

  void confirm() => _suspect = false;

  /// Applies one retained message. Returns true when something changed.
  bool apply(String topic, String payload) {
    final raw = GateTopics.ieeeOf(topic);
    if (raw == null) return false;
    final entry = GateEntry.parse(raw, payload);
    if (entry == null) return false;
    final before = _entries[entry.ieee];
    _entries[entry.ieee] = entry;
    return before == null ||
        jsonEncode(before.toJson()) != jsonEncode(entry.toJson());
  }

  /// Every device that must not be switched as a plain relay.
  Iterable<GateEntry> get gates => _entries.values.where((e) => e.isGate);

  /// True for a gate, and for any device while the cache is [suspect].
  bool isGate(String ieee) =>
      _suspect || (_entries[normalizeIeee(ieee)]?.isGate ?? false);

  GateEntry? operator [](String ieee) => _entries[normalizeIeee(ieee)];

  /// No gates, and the cache can be trusted.
  bool get isEmpty => !_suspect && gates.isEmpty;

  /// A copy marked [suspect]: every device may be a gate.
  HomeGates asSuspect() => HomeGates(_entries, true);

  /// Drops [ieee] on this phone only ("Forget on this phone", §3.1).
  void forget(String ieee) => _entries.remove(normalizeIeee(ieee));

  /// Keeps [suspect], so a cache that lost an entry stays distrusted.
  String encode() => jsonEncode({
    'suspect': _suspect,
    'entries': [for (final e in _entries.values) e.toJson()],
  });

  /// Null or empty [raw] is a Home with no gates yet. Anything unreadable,
  /// an entry that can't be read, or a saved suspect flag makes the result
  /// [suspect].
  static HomeGates decode(String? raw) {
    // Only a missing key is "no gates yet"; encode never writes ''.
    if (raw == null) return HomeGates();
    Object? json;
    try {
      json = jsonDecode(raw);
    } catch (_) {
      json = null;
    }
    // Only the map form is written; anything else is distrusted.
    final list = json is Map ? json['entries'] : null;
    if (list is! List) return HomeGates(null, true);
    final entries = <String, GateEntry>{};
    var suspect = json is Map && json['suspect'] != false;
    for (final item in list) {
      final e = GateEntry.fromJson(item);
      if (e == null || entries.containsKey(e.ieee)) {
        // Unreadable, or a duplicate encode never writes: distrust it all.
        suspect = true;
        if (e != null && e.isGate) entries[e.ieee] = e;
      } else {
        entries[e.ieee] = e;
      }
    }
    return HomeGates(entries, suspect);
  }
}
