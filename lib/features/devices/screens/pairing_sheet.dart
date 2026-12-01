import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/l10n_ext.dart';
import '../../../core/theme/signal_colors.dart';
import '../../../mqtt/mqtt_manager.dart';
import '../../../mqtt/providers/mqtt_manager_provider.dart';
import '../../discovery/models/z2m_device.dart';
import '../../discovery/providers/discovery_provider.dart';
import '../devices_providers.dart';
import '../z2m_bridge.dart';

/// Devices tab → Add device: Zigbee2MQTT lets devices join while it is
/// open.
Future<void> showPairingSheet(
  BuildContext context, {
  required String connectionId,
  required String base,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => PairingSheet(connectionId: connectionId, base: base),
);

/// An IEEE address as a key: Zigbee2MQTT may send it in either case.
String normalizeIeee(String ieee) => ieee.toLowerCase();

/// The Home's device list shows [device] interviewed: a reset relay that
/// joins again skips the interview. Bridges before `interview_state` (2.3)
/// show a definition only once it was interviewed.
bool pairedBefore(Z2mDevice device) =>
    device.interviewState == 'SUCCESSFUL' ||
    (device.interviewState == null && device.model != null);

/// The pairing itself, without its sheet: permit_join while it is shown,
/// a row per device that joins.
class PairingSheet extends ConsumerStatefulWidget {
  const PairingSheet({
    super.key,
    required this.connectionId,
    required this.base,
  });

  final String connectionId;
  final String base;

  @override
  ConsumerState<PairingSheet> createState() => _PairingSheetState();
}

enum _Join { interviewing, ready, failed }

/// A device that joined while the sheet was open, by IEEE address (its
/// name changes when it is renamed).
class _Paired {
  const _Paired({
    required this.key,
    required this.name,
    this.ieee,
    required this.join,
    this.definition,
    this.interviewed = false,
  });

  final String key;
  final String name;
  final String? ieee;
  final _Join join;

  /// From its interview, until the device list has it.
  final Map<String, Object?>? definition;

  /// Its interview started here: only that interview makes it ready.
  final bool interviewed;

  /// Joined, and the device list shows it interviewed before: a reset
  /// relay whose list entry came back after its join.
  _Paired knownReady() =>
      _Paired(key: key, name: name, ieee: ieee, join: _Join.ready);
}

class _PairingSheetState extends ConsumerState<PairingSheet> {
  Timer? _countdownTimer;
  int _secondsLeft = 254;
  final List<_Paired> _entries = [];
  MqttManager? _mgr;

  DiscoveryArgs get _args =>
      (connectionId: widget.connectionId, base: widget.base);

  @override
  void initState() {
    super.initState();
    _startPairing();
    // Kept for dispose, where ref can't be read.
    ref.listenManual(mqttManagerProvider(widget.connectionId), (_, next) {
      _mgr = next.valueOrNull;
    }, fireImmediately: true);
  }

  Future<void> _startPairing() async {
    final MqttManager mgr;
    try {
      mgr = await ref.read(mqttManagerProvider(widget.connectionId).future);
    } catch (_) {
      return;
    }
    // Closed before the broker was there: pairing never opens.
    if (!mounted) return;
    final start = permitJoinRequest(widget.base, enable: true);
    mgr.publish(start.topic, start.payload, '');
    _countdownTimer?.cancel();
    setState(() => _secondsLeft = 254);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        if (_secondsLeft > 0) _secondsLeft--;
      });
      // Zigbee2MQTT closes pairing at 0 by itself.
      if (_secondsLeft == 0) t.cancel();
    });
  }

  Future<void> _stopPairing() async {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    await setPermitJoin(ref, widget.connectionId, widget.base, enable: false);
  }

  /// Try again after a failed interview, or when nothing joined: failed
  /// entries go, pairing opens again.
  void _tryAgain() {
    setState(() => _entries.removeWhere((e) => e.join == _Join.failed));
    unawaited(_startPairing());
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    // Leaving closes pairing too. Through the manager kept from initState:
    // ref can't be read in dispose.
    final stop = permitJoinRequest(widget.base, enable: false);
    _mgr?.publish(stop.topic, stop.payload, '');
    super.dispose();
  }

  /// Ready: its interview succeeded, or it joined as a device the Home's
  /// list already shows interviewed (Zigbee2MQTT skips the interview of a
  /// reset relay). A bare announce is ignored: mains relays announce on
  /// every power cycle.
  void _handleEvent(BridgeEvent event) {
    final ieee = event.ieee;
    final name = event.friendlyName ?? ieee;
    if (name == null) return;
    final key = ieee == null ? name : normalizeIeee(ieee);
    final at = _entries.indexWhere((e) => e.key == key);
    final before = at < 0 ? null : _entries[at];
    _Paired? next;
    switch (event.type) {
      case BridgeEventType.deviceInterview:
        next = switch (event.interviewStatus) {
          'successful' => _Paired(
            key: key,
            name: name,
            ieee: ieee,
            join: _Join.ready,
            definition: event.definition,
          ),
          'failed' => _Paired(
            key: key,
            name: name,
            ieee: ieee,
            join: _Join.failed,
          ),
          'started' when before == null || before.join != _Join.ready =>
            _Paired(
              key: key,
              name: name,
              ieee: ieee,
              join: _Join.interviewing,
              interviewed: true,
            ),
          _ => null,
        };
      case BridgeEventType.deviceJoined:
        if (before != null && before.join != _Join.failed) return;
        final known = _listed(ieee, _devices());
        next = _Paired(
          key: key,
          name: name,
          ieee: ieee,
          join: known != null && pairedBefore(known)
              ? _Join.ready
              : _Join.interviewing,
        );
      case BridgeEventType.deviceLeave:
        // Gone: a rejoin starts over.
        if (at >= 0) setState(() => _entries.removeAt(at));
        return;
      default:
        return;
    }
    if (next == null) return;
    final entry = next;
    setState(() {
      if (at >= 0) {
        _entries[at] = entry;
      } else {
        _entries.add(entry);
      }
    });
  }

  List<Z2mDevice>? _devices() =>
      ref.read(bridgeDevicesStreamProvider(_args)).valueOrNull;

  static Z2mDevice? _listed(String? ieee, List<Z2mDevice>? devices) {
    if (ieee == null) return null;
    return devices
        ?.where(
          (d) =>
              d.ieeeAddress != null &&
              normalizeIeee(d.ieeeAddress!) == normalizeIeee(ieee),
        )
        .firstOrNull;
  }

  /// [e], or ready when it joined with no interview and the device list
  /// now shows it interviewed (a reset relay is dropped from the list on
  /// leave and back in it a moment after its join).
  static _Paired _readyNow(_Paired e, List<Z2mDevice>? devices) {
    if (e.join != _Join.interviewing || e.interviewed) return e;
    final listed = _listed(e.ieee, devices);
    return listed != null && pairedBefore(listed) ? e.knownReady() : e;
  }

  /// [e] as the device list shows it, else as its interview described it.
  static Z2mDevice? _deviceOf(_Paired e, List<Z2mDevice>? devices) {
    final listed = _listed(e.ieee, devices);
    final def = e.definition;
    if (e.ieee == null ||
        def == null ||
        (listed?.rawExposes.isNotEmpty ?? false)) {
      return listed;
    }
    String? text(String k) => def[k] is String ? def[k] as String : null;
    final exposes = def['exposes'];
    return Z2mDevice(
      friendlyName: listed?.friendlyName ?? e.name,
      type: listed?.type ?? 'Router',
      vendor: text('vendor'),
      model: text('model'),
      ieeeAddress: e.ieee,
      rawExposes: exposes is List ? exposes.cast<Object?>() : const [],
      description: text('description'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    ref.listen(bridgeEventsProvider(_args), (_, next) {
      next.whenData(_handleEvent);
    });

    final devices = ref.watch(bridgeDevicesStreamProvider(_args)).valueOrNull;
    final ended = _secondsLeft == 0;

    final rows = [
      for (final e in _entries.map((e) => _readyNow(e, devices)))
        (
          entry: e,
          device: e.join == _Join.ready ? _deviceOf(e, devices) : null,
        ),
    ];

    Widget entryRow(_Paired e, Z2mDevice? device) {
      final String? line = switch (e.join) {
        _Join.failed => l10n.pairFailed,
        _ => null,
      };
      final name = device?.displayName ?? e.name;
      return _PairedEntryTile(
        key: ValueKey('paired-${e.key}'),
        join: e.join,
        name: name,
        line: line,
      );
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.devicesPairingTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await _stopPairing();
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(l10n.devicesPairingStop),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (!ended)
              Text(
                l10n.devicesPairingHint(_secondsLeft),
                style: theme.textTheme.bodySmall,
              ),
            if (_entries.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(),
              for (final r in rows) entryRow(r.entry, r.device),
              // Failed, or the time ran out: pairing opens again.
              if (ended || _entries.any((e) => e.join == _Join.failed))
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton(
                    onPressed: _tryAgain,
                    child: Text(l10n.setupTryAgain),
                  ),
                ),
              const SizedBox(height: 8),
              Text(l10n.devicesPairedHint, style: theme.textTheme.bodySmall),
            ] else if (ended) ...[
              const SizedBox(height: 12),
              Text(l10n.pairNothingJoined, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _tryAgain,
                child: Text(l10n.setupTryAgain),
              ),
            ] else ...[
              const SizedBox(height: 24),
              const Center(child: CircularProgressIndicator()),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _PairedEntryTile extends StatelessWidget {
  const _PairedEntryTile({
    super.key,
    required this.join,
    required this.name,
    this.line,
  });

  final _Join join;
  final String name;
  final String? line;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final roles = SignalColors.of(context);
    return ListTile(
      contentPadding: EdgeInsetsDirectional.zero,
      leading: Icon(switch (join) {
        _Join.ready => Icons.check_circle,
        _Join.failed => Icons.error_outline,
        _Join.interviewing => Icons.hourglass_top,
      }, color: join == _Join.ready ? roles.onHealthy : roles.onAttention),
      title: Text(switch (join) {
        _Join.ready => l10n.devicesPaired(name),
        _Join.failed => name,
        _Join.interviewing => '$name — interviewing…',
      }),
      subtitle: line == null ? null : Text(line!),
    );
  }
}
