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
  static const String ping = 'zigdash/gate/ping';
  static const String pong = 'zigdash/gate/pong';
  static const String pin = 'zigdash/gate/pin';
  static const String pinHash = 'zigdash/gate/pinhash';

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

/// A dry-contact relay the hub pulses, or a garage/gate controller that
/// makes its own pulse (§2b).
enum GateKind { relay, trigger }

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
      ieee: ieee,
      property: property,
      closedValue: json['closedValue'],
    );
  }
}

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
  final num pressSeconds;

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
  static Gate? fromJson(String ieee, Map json) {
    final name = json['name'];
    if (name is! String || name.isEmpty) return null;
    final seconds = json['pressSeconds'];
    return Gate(
      ieee: ieee,
      name: name,
      endpoint: json['endpoint'] is String ? json['endpoint'] as String : null,
      input: json['input'] == 'open' ? GateInput.open : GateInput.step,
      kind: json['kind'] == 'trigger' ? GateKind.trigger : GateKind.relay,
      sensor: GateSensor.fromJson(json['sensor']),
      pressSeconds: seconds is num ? seconds : 1,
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
  static GateEntry? parse(String ieee, String payload) {
    if (payload.isEmpty) return null;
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
    final ieee = json['ieee'];
    if (ieee is! String) return null;
    final status =
        GateStatus.values.where((s) => s.name == json['status']).firstOrNull ??
        GateStatus.unknownVersion;
    final gateJson = json['gate'];
    final gate = gateJson is Map ? Gate.fromJson(ieee, gateJson) : null;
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

/// A Home's gates, as last read from the hub. Cached per Home (also for the
/// headless shortcut engine), so a gate tile never draws as a plain switch
/// while the broker reconnects.
class HomeGates {
  HomeGates([Map<String, GateEntry>? entries]) : _entries = {...?entries};

  final Map<String, GateEntry> _entries;

  /// Applies one retained message. Returns true when something changed.
  bool apply(String topic, String payload) {
    final ieee = GateTopics.ieeeOf(topic);
    if (ieee == null) return false;
    final entry = GateEntry.parse(ieee, payload);
    if (entry == null) return false;
    final before = _entries[ieee];
    _entries[ieee] = entry;
    return before == null ||
        before.rev != entry.rev ||
        before.status != entry.status ||
        jsonEncode(before.toJson()) != jsonEncode(entry.toJson());
  }

  /// Every device that must not be switched as a plain relay.
  Iterable<GateEntry> get gates => _entries.values.where((e) => e.isGate);

  bool isGate(String ieee) => _entries[ieee]?.isGate ?? false;

  GateEntry? operator [](String ieee) => _entries[ieee];

  bool get isEmpty => gates.isEmpty;

  /// Drops [ieee] on this phone only ("Forget on this phone", §3.1).
  void forget(String ieee) => _entries.remove(ieee);

  String encode() => jsonEncode([for (final e in _entries.values) e.toJson()]);

  static HomeGates decode(String? raw) {
    if (raw == null || raw.isEmpty) return HomeGates();
    try {
      final list = jsonDecode(raw);
      if (list is! List) return HomeGates();
      return HomeGates({
        for (final e in list.map(GateEntry.fromJson).whereType<GateEntry>())
          e.ieee: e,
      });
    } catch (_) {
      return HomeGates();
    }
  }
}
