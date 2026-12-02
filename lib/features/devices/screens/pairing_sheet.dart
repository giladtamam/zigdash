import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/l10n_ext.dart';
import '../../../core/theme/signal_colors.dart';
import '../../../data/database/tables/connections.dart';
import '../../../l10n/app_localizations.dart';
import '../../../data/repositories/connection_repo.dart'
    show connectionsStreamProvider;
import '../../../mqtt/endpoint.dart';
import '../../../mqtt/mqtt_manager.dart';
import '../../../mqtt/mqtt_status.dart';
import '../../../mqtt/providers/mqtt_manager_provider.dart';
import '../../discovery/models/z2m_device.dart';
import '../../discovery/providers/discovery_provider.dart';
import '../../gates/gate.dart' show normalizeIeee;
import '../../gates/gate_pairing.dart';
import '../../gates/gate_setup_entry.dart';
import '../../gates/gates_providers.dart';
import '../../kiosk/kiosk.dart';
import '../../onboarding/demo_service.dart' show isDemoConnection;
import '../device_profile.dart';
import '../device_tiles.dart' show isIeeeName;
import '../devices_providers.dart';
import '../z2m_bridge.dart';
import '../../../core/theme/signal_icons.dart';
import '../widgets/pairing_look.dart';

/// The pairing inside the Add device screen (pairing_screen.dart):
/// Zigbee2MQTT lets devices join while it is open. The Gate chip (C5g)
/// offers a relay that joins as a gate: its card, Set up, and the gate
/// setup opens.
class PairingSheet extends ConsumerStatefulWidget {
  const PairingSheet({
    super.key,
    this.readyAction,
    this.onProgress,
    this.onClose,
    required this.connectionId,
    required this.base,
    this.openSetup = openGateSetup,
  });

  final String connectionId;
  final String base;
  final GateSetupOpener openSetup;

  /// The pairing screen's Add to dashboard on each Ready card.
  final PairReadyAction? readyAction;

  /// Told on every build what the session showed (the `pair` event).
  final ValueChanged<PairingProgress>? onProgress;

  /// Stop's way out on the pairing screen; else Stop pops.
  final VoidCallback? onClose;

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
    this.fresh = false,
    this.definition,
    this.interviewed = false,
  });

  final String key;
  final String name;
  final String? ieee;
  final _Join join;

  /// Interviewed in this sheet: a new device, not one that rejoined.
  final bool fresh;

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

  /// permit_join went out: until then it says Connecting…, still.
  var _opened = false;

  /// A start waiting for the connection; Try again can't begin a second.
  var _starting = false;

  /// Connecting… for [_slowAfter]: it says it can't reach the broker.
  var _slow = false;
  Timer? _slowTimer;
  static const _slowAfter = Duration(seconds: 18);

  /// Connected through the ZigDash relay: the Engine there passes on no
  /// Zigbee2MQTT command from an away phone (engine.js
  /// remoteCommandAllowed), so permit_join would vanish. Pairing waits for
  /// home and says At home only.
  var _relayOnly = false;

  /// Completes when the screen goes: ends a wait for the connection.
  final _gone = Completer<void>();
  PairingProgress? _reported;
  int _secondsLeft = 254;

  /// One card per device whose join or interview is heard while this
  /// screen is open, never one from before it ([bridgeEventsProvider]
  /// skips the event the broker connection replays). A relay that joined
  /// earlier and was never set up is not offered here: its device page
  /// has "This relay opens a gate", or it joins again after a reset.
  final List<_Paired> _entries = [];
  var _gateMode = false;

  /// The entry whose Set up is under way: its button says Setting up…,
  /// and every other button waits.
  String? _settingUp;
  bool get _busy => _settingUp != null;
  StreamSubscription<MqttEndpoint?>? _endpoint;
  MqttManager? _mgr;

  /// permit_join off went out: once per screen, from Set up or on leaving.
  var _stopSent = false;

  /// The connection's last endpoint: a reconnect blip (none for a moment)
  /// keeps what the sheet offers, for [_blipFor].
  MqttEndpoint? _lastEndpoint;
  Timer? _forget;
  static const _blipFor = Duration(seconds: 5);

  DiscoveryArgs get _args =>
      (connectionId: widget.connectionId, base: widget.base);

  @override
  void initState() {
    super.initState();
    _startPairing();
    // At home or away decides what the Gate chip offers.
    ref.listenManual(mqttManagerProvider(widget.connectionId), (_, next) {
      _endpoint?.cancel();
      _mgr = next.valueOrNull;
      _endpoint = _mgr?.endpoint$.listen(_onEndpoint);
    }, fireImmediately: true);
  }

  void _onEndpoint(MqttEndpoint? endpoint) {
    if (!mounted) return;
    // Home again after waiting on the relay: pairing opens now (after this
    // frame's state, never from inside it).
    final reopen =
        endpoint != null && _relayOnly && endpoint != MqttEndpoint.relay;
    setState(() {
      if (endpoint != null) {
        _forget?.cancel();
        _forget = null;
        _lastEndpoint = endpoint;
        // At home now: the wait that follows says its own word.
        if (reopen) _relayOnly = false;
      } else {
        // Down for longer than a blip: nothing is offered until it's back.
        _forget ??= Timer(_blipFor, () {
          if (!mounted) return;
          setState(() {
            _lastEndpoint = null;
            _forget = null;
          });
        });
      }
    });
    if (reopen) unawaited(_startPairing());
  }

  Future<void> _startPairing() async {
    if (_starting) return;
    _starting = true;
    try {
      await _openPairing();
    } finally {
      _starting = false;
      _slowTimer?.cancel();
    }
  }

  Future<void> _openPairing() async {
    final MqttManager mgr;
    try {
      mgr = await ref.read(mqttManagerProvider(widget.connectionId).future);
    } catch (_) {
      return;
    }
    // Closed before the broker was there: pairing never opens.
    if (!mounted) return;
    // Not connected yet (opened by a link at the app's start, or just back
    // in the app): a publish now would be lost while the screen counts
    // down. It says Connecting… until permit_join can go. The demo never
    // connects and stays quiet about it: it counts down as before.
    final demo = await _isDemo();
    if (!mounted) return;
    if (!demo) {
      // Every wait starts quiet: Can't reach is this wait's word only.
      _slowTimer?.cancel();
      if (_slow) setState(() => _slow = false);
      _slowTimer = Timer(_slowAfter, () {
        if (mounted && !_opened) setState(() => _slow = true);
      });
      if (!await _ready(mgr)) return;
    }
    if (!mounted) return;
    if (mgr.activeEndpoint == MqttEndpoint.relay) {
      setState(() => _relayOnly = true);
      return;
    }
    // A Set up began meanwhile: it stops pairing, never reopens it.
    if (_busy) return;
    final start = permitJoinRequest(widget.base, enable: true);
    mgr.publish(start.topic, start.payload, '');
    _stopSent = false;
    _countdownTimer?.cancel();
    setState(() {
      _opened = true;
      _slow = false;
      _relayOnly = false;
      _secondsLeft = 254;
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        if (_secondsLeft > 0) _secondsLeft--;
      });
      // Zigbee2MQTT closes pairing at 0 by itself.
      if (_secondsLeft == 0) t.cancel();
    });
  }

  /// Until [mgr] can take a command; false when the screen went first. It
  /// waits for the manager's own reconnects and never starts one: asking
  /// each round (readyForTap, then ensureConnected) skipped the reconnect
  /// backoff and retried back to back while the broker was away. Once
  /// connected it asks once, as a tap does: a socket left dead by a return
  /// to the app is replaced then.
  Future<bool> _ready(MqttManager mgr) async {
    while (mounted) {
      if (!mgr.isConnected) await _connected(mgr);
      if (!mounted) return false;
      if (mgr.isConnected && await mgr.readyForTap()) return mounted;
      if (!mounted) return false;
      // Down again in between, or a dead socket being replaced: a moment
      // before looking again.
      await Future.any([
        Future<void>.delayed(const Duration(seconds: 1)),
        _gone.future,
      ]);
    }
    return false;
  }

  /// When [mgr] says it is connected, or the screen goes.
  Future<void> _connected(MqttManager mgr) {
    final done = Completer<void>();
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    final sub = mgr.status$.listen(
      (s) {
        if (s == MqttStatus.connected) finish();
      },
      onDone: finish,
      onError: (_) => finish(),
    );
    unawaited(_gone.future.then((_) => finish()));
    if (mgr.isConnected) finish();
    return done.future.whenComplete(sub.cancel);
  }

  /// The demo home (demo_home.dart), which has no broker. Waits a moment
  /// for the homes to load.
  Future<bool> _isDemo() async {
    if (!mounted) return false;
    try {
      final homes = await ref
          .read(connectionsStreamProvider.future)
          .timeout(const Duration(seconds: 2));
      return isDemoConnection(
        homes.where((c) => c.id == widget.connectionId).firstOrNull?.host,
      );
    } catch (_) {
      return false;
    }
  }

  /// Pairing off, once per screen. Sent when the connection is ready for a
  /// tap ([MqttManager.readyForTap]): just back in the app, the socket may
  /// be a dead one for a moment, and a publish into it (or while it is
  /// replaced) is lost without a word. False when it couldn't go: then
  /// Zigbee2MQTT closes pairing when its time runs out. Needs no ref or
  /// widget (it runs from dispose).
  Future<bool> _sendStop(MqttManager mgr, String base) async {
    if (_stopSent) return true;
    if (!await mgr.readyForTap()) return false;
    // Through the relay it would vanish (see [_relayOnly]).
    if (mgr.activeEndpoint == MqttEndpoint.relay) return false;
    if (_stopSent) return true;
    // The countdown runs on until the screen goes (Setting up…).
    _stopSent = true;
    final stop = permitJoinRequest(base, enable: false);
    mgr.publish(stop.topic, stop.payload, '');
    return true;
  }

  /// Try again after a failed interview, or when nothing joined: failed
  /// entries go, pairing opens again.
  void _tryAgain() {
    setState(() {
      _entries.removeWhere((e) => e.join == _Join.failed);
      // The time ran out (Zigbee2MQTT closed pairing): Connecting… until
      // it opens again. Time left (a failed card): it stays open.
      if (_secondsLeft == 0) {
        _opened = false;
        _secondsLeft = 254;
      }
    });
    unawaited(_startPairing());
  }

  /// Tells the screen what the session shows, after the frame and once
  /// per change.
  void _report(PairingProgress progress) {
    if (widget.onProgress == null || progress == _reported) return;
    _reported = progress;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onProgress?.call(progress);
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _forget?.cancel();
    _slowTimer?.cancel();
    if (!_gone.isCompleted) _gone.complete();
    unawaited(_endpoint?.cancel());
    // Leaving closes pairing too, unless Set up did. Through the manager
    // kept from initState: ref can't be read in dispose.
    final mgr = _mgr;
    // Never opened (left while Connecting…): nothing to close.
    if (mgr != null && _opened) unawaited(_sendStop(mgr, widget.base));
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
            fresh: true,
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

  /// [action], with Add to dashboard waiting while a Set up works: dimmed,
  /// untappable, and out of a screen reader's reach (never read as a
  /// button that works).
  PairCardAction? _waiting(PairCardAction? action) {
    final below = action?.below;
    if (action == null || below == null || !_busy) return action;
    return (
      beside: action.beside,
      below: IgnorePointer(
        child: ExcludeSemantics(child: Opacity(opacity: 0.38, child: below)),
      ),
    );
  }

  /// Set up: pairing stops, a new relay is named and gets a tile, then the
  /// sheet closes and the gate setup opens through what was captured here.
  Future<void> _setUp(
    _Paired entry,
    Z2mDevice device,
    String? endpoint,
    List<Z2mDevice> devices, {
    String? shownName,
  }) async {
    final ieee = device.ieeeAddress;
    if (_busy || ieee == null) return;
    final l10n = context.l10n;
    final navigator = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() => _settingUp = entry.key);
    try {
      // Pairing stops first, and only over a working connection: a lost
      // stop left pairing open, and the rename after it waited out its
      // answer for nothing. No connection: nothing is sent, the screen
      // stays, and Set up can be tapped again.
      var sent = false;
      try {
        final mgr = await container.read(
          mqttManagerProvider(widget.connectionId).future,
        );
        sent = await _sendStop(mgr, widget.base);
      } catch (_) {}
      if (!mounted) return;
      if (!sent) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.controlNotSent)));
        // Tapped while Try again waited: that wait gave way to Set up.
        if (!_opened) unawaited(_startPairing());
        return;
      }
      final name = await prepareGateRelay(
        container,
        connectionId: widget.connectionId,
        base: widget.base,
        device: device,
        fresh: entry.fresh,
        defaultName: l10n.gateDefaultName,
        // The name its card showed, when it is still free.
        preferredName: shownName,
        taken: [for (final d in devices) d.friendlyName],
        sectionName: l10n.sectionSwitchesCovers,
      );
      // Closed meanwhile: the installer left, nothing opens.
      if (!mounted) return;
      // As Stop: a deep-linked screen goes to the dashboards.
      (widget.onClose ?? () => Navigator.pop(context))();
      // After the close's frame: a go() to the dashboards puts new pages
      // in, and a setup pushed before them would go with the old ones.
      await WidgetsBinding.instance.endOfFrame;
      unawaited(
        widget.openSetup(
          container: container,
          navigator: navigator,
          messenger: messenger,
          notSent: l10n.controlNotSent,
          connectionId: widget.connectionId,
          ieee: ieee,
          endpoint: endpoint,
          expectName: name,
        ),
      );
    } finally {
      if (mounted) setState(() => _settingUp = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);

    ref.listen(bridgeEventsProvider(_args), (_, next) {
      next.whenData(_handleEvent);
    });

    final devices = ref.watch(bridgeDevicesStreamProvider(_args)).valueOrNull;
    final homes = ref.watch(connectionsStreamProvider).valueOrNull;
    final home = homes?.where((c) => c.id == widget.connectionId).firstOrNull;
    // No gate on a kiosk, nor through Zigbee2MQTT's page (no Engine there).
    final gateChip =
        homes != null &&
        transportOf(home?.transport) != ConnectionTransport.z2mPage &&
        !ref.watch(kioskProvider).on;
    final MqttManager? mgr = ref
        .watch(mqttManagerProvider(widget.connectionId))
        .valueOrNull;
    final endpoint = mgr?.activeEndpoint ?? _lastEndpoint;
    final ended = _secondsLeft == 0;
    final atHome = endpoint == MqttEndpoint.local;
    final gateMode = gateChip && _gateMode;
    // Away through the relay; nothing said before the first connection.
    // Waiting on the relay, the radar says it instead.
    final awayLine = gateMode && endpoint != null && !atHome && !_relayOnly;
    final offers = gateChip && atHome;
    final gates = homeGatesNow(ref, widget.connectionId);

    final rows = [
      for (final e in _entries.map((e) => _readyNow(e, devices)))
        (
          entry: e,
          device: e.join == _Join.ready ? _deviceOf(e, devices) : null,
        ),
    ];
    GatePairOffer offerOf(Z2mDevice? d) => d == null
        ? GatePairOffer.notRelay
        : gatePairOffer(d, isGate: gates.gateOf(d.ieeeAddress) != null);
    // The Gate chip puts the relays to set up first.
    if (gateMode && offers) {
      final cards = [
        for (final r in rows)
          if (offerOf(r.device) == GatePairOffer.setUp) r,
      ];
      rows
        ..removeWhere(cards.contains)
        ..insertAll(0, cards);
    }

    // The name Set up gives a new relay (prepareGateRelay): Gate, then
    // Gate 2… for the next card, as they would be set up in this order.
    final gateTitles = <String, String>{};
    if (gateMode && offers) {
      final taken = [
        for (final d in devices ?? const <Z2mDevice>[]) d.friendlyName,
      ];
      for (final r in rows) {
        final d = r.device;
        if (d == null ||
            offerOf(d) != GatePairOffer.setUp ||
            !r.entry.fresh ||
            !isIeeeName(d.friendlyName)) {
          continue;
        }
        final name = nextGateName(l10n.gateDefaultName, taken);
        gateTitles[r.entry.key] = name;
        taken.add(name);
      }
    }

    Widget entryRow(_Paired e, Z2mDevice? device) {
      final offer = e.join == _Join.ready ? offerOf(device) : null;
      if (gateMode && offers && offer == GatePairOffer.setUp) {
        return _GateCard(
          key: ValueKey('gate-pair-${e.key}'),
          device: device!,
          title: gateTitles[e.key] ?? _shownName(device.displayName, l10n),
          busy: _busy,
          settingUp: _settingUp == e.key,
          onSetUp: (endpoint) => _setUp(
            e,
            device,
            endpoint,
            devices ?? const [],
            shownName: gateTitles[e.key],
          ),
        );
      }
      final String? line = switch (e.join) {
        _Join.failed => l10n.pairFailed,
        _Join.ready when gateMode && offers => switch (offer) {
          GatePairOffer.alreadyGate => l10n.gatePairAlreadyGate,
          GatePairOffer.notRelay => l10n.gatePairNotRelay,
          _ => null,
        },
        _ => null,
      };
      final name = _shownName(device?.displayName ?? e.name, l10n);
      return _PairedEntryTile(
        key: ValueKey('paired-${e.key}'),
        device: device,
        action: e.join == _Join.ready
            ? _waiting(widget.readyAction?.call(context, device))
            : null,
        onTryAgain: _busy ? null : _tryAgain,
        join: e.join,
        name: name,
        line: line,
        // An installer who forgot the Gate chip.
        gate: !gateMode && offers && offer == GatePairOffer.setUp,
        gateSettingUp: _settingUp == e.key,
        onGate: _busy
            ? null
            : () => _setUp(
                e,
                device!,
                gateRelayEndpoints(classifyExposes(device.rawExposes)).first,
                devices ?? const [],
              ),
      );
    }

    _report((
      ready: rows.any((r) => r.entry.join == _Join.ready),
      failed: rows.any((r) => r.entry.join == _Join.failed),
      ended: ended,
    ));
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
            // Device or Gate: above the radar.
            if (gateChip)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Wrap(
                  spacing: 8,
                  children: [
                    _ModeChip(
                      label: l10n.pairChipDevice,
                      selected: !_gateMode,
                      onSelected: () => setState(() => _gateMode = false),
                    ),
                    _ModeChip(
                      label: l10n.pairChipGate,
                      selected: _gateMode,
                      onSelected: () => setState(() => _gateMode = true),
                    ),
                  ],
                ),
              ),
            PairingRadar(
              secondsLeft: _secondsLeft,
              joined: _entries.isNotEmpty,
              // Waiting for home on the relay (also after a Try again on a
              // failed card, while pairing stays open): At home only, still.
              connecting: !_opened || _relayOnly,
              connectingLine: _relayOnly
                  ? l10n.gateChipAtHomeOnly
                  : _slow
                  ? l10n.statusCantReach
                  : null,
              // Away, the Gate chip offers nothing to press for.
              searching: !awayLine,
              // Closes at once, even before the broker is there; dispose
              // turns pairing off.
              onStop: () {
                final close = widget.onClose;
                if (close != null) {
                  close();
                } else {
                  Navigator.pop(context);
                }
              },
              // The time ran out; a failed card has its own Try again.
              onTryAgain: _busy || _entries.any((e) => e.join == _Join.failed)
                  ? null
                  : _tryAgain,
            ),
            if (awayLine)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  l10n.gateChipAtHomeOnly,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: SignalColors.of(context).onAttention,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (_entries.isNotEmpty) ...[
              const SizedBox(height: 20),
              for (final r in rows) entryRow(r.entry, r.device),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Device or Gate, as the canvas draws them: the chosen one filled in the
/// text colour (ink on ivory in light, ivory on ink in dark) with a check,
/// the other outlined in the quieter text colour. The theme's selected
/// chip (the raised surface) is barely apart from the ground here.
class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      selectedColor: scheme.onSurface,
      checkmarkColor: scheme.surface,
      side: selected ? BorderSide(color: scheme.onSurface) : null,
      labelStyle: (theme.chipTheme.labelStyle ?? theme.textTheme.labelLarge)
          ?.copyWith(
            color: selected ? scheme.surface : scheme.onSurfaceVariant,
          ),
    );
  }
}

/// A relay ready to become a gate, on the Gate chip: a card like the other
/// joined devices', with the fence, [title] (the name it will have: Gate)
/// and Set up under it (never beside the name, where Added / On a dashboard
/// go).
class _GateCard extends StatelessWidget {
  const _GateCard({
    super.key,
    required this.device,
    required this.title,
    required this.busy,
    this.settingUp = false,
    required this.onSetUp,
  });

  final Z2mDevice device;
  final String title;
  final bool busy;

  /// This card's Set up is under way: Setting up…, still amber.
  final bool settingUp;
  final void Function(String? endpoint) onSetUp;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final endpoints = gateRelayEndpoints(classifyExposes(device.rawExposes));
    return PairCard(
      leading: Icon(Icons.fence, color: scheme.onSurface),
      title: title,
      below: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          for (final endpoint in endpoints)
            // The ⊕ amber, as Add to dashboard.
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                // Pressed: it stays amber while it works.
                disabledBackgroundColor: settingUp
                    ? scheme.primaryContainer
                    : null,
                disabledForegroundColor: settingUp
                    ? scheme.onPrimaryContainer
                    : null,
                minimumSize: const Size.fromHeight(44),
              ),
              onPressed: busy ? null : () => onSetUp(endpoint),
              child: settingUp
                  ? PairBusyLabel(l10n.gatePairSettingUp)
                  : Text([l10n.gatePairSetUp, ?endpoint].join(' · ')),
            ),
        ],
      ),
    );
  }
}

class _PairedEntryTile extends StatelessWidget {
  const _PairedEntryTile({
    super.key,
    this.device,
    this.action,
    this.onTryAgain,
    required this.join,
    required this.name,
    this.line,
    this.gate = false,
    this.gateSettingUp = false,
    this.onGate,
  });

  final _Join join;
  final String name;
  final String? line;

  /// A relay in Device mode: its Gate action, [onGate] (null while a Set
  /// up is under way; [gateSettingUp] when it is this one's).
  final bool gate;
  final bool gateSettingUp;
  final VoidCallback? onGate;

  /// Ready: as the device list or its interview shows it.
  final Z2mDevice? device;
  final PairCardAction? action;
  final VoidCallback? onTryAgain;

  /// A Ready card's buttons: Add to dashboard, and beside it the relay's
  /// Gate action (an installer who forgot the Gate chip).
  Widget? _readyBelow(BuildContext context) {
    final add = action?.below;
    if (!gate) return add;
    final l10n = context.l10n;
    return Row(
      children: [
        if (add != null) ...[Expanded(child: add), const SizedBox(width: 8)],
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 44),
            disabledForegroundColor: gateSettingUp
                ? Theme.of(context).colorScheme.onSurface
                : null,
          ),
          onPressed: onGate,
          child: gateSettingUp
              ? PairBusyLabel(l10n.gatePairSettingUp)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    const Icon(Icons.fence, size: 18),
                    Text(l10n.pairChipGate),
                  ],
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final roles = SignalColors.of(context);
    return PairCard(
      leading: SignalIcon(
        switch (join) {
          _Join.ready => Symbols.checkCircle,
          _Join.failed => Symbols.error,
          _Join.interviewing => Symbols.hourglassTop,
        },
        active: join == _Join.ready,
        color: switch (join) {
          _Join.ready => roles.onHealthy,
          _Join.failed => roles.onAttention,
          _Join.interviewing => Theme.of(context).colorScheme.onSurfaceVariant,
        },
      ),
      title: switch (join) {
        _Join.ready => l10n.devicesPaired(name),
        _Join.failed => name,
        _Join.interviewing => l10n.pairJoining,
      },
      subtitle: switch (join) {
        _Join.ready => line ?? pairModelLine(device),
        // Its name, once it has one (never a raw address).
        _Join.interviewing => isIeeeName(name) ? null : name,
        _Join.failed => line,
      },
      subtitleColor: join == _Join.failed ? roles.onAttention : null,
      // Added / On a dashboard; the Gate action goes below, never here.
      trailing: action?.beside,
      below: join == _Join.failed
          ? PairTryAgainButton(onPressed: onTryAgain)
          : _readyBelow(context),
    );
  }
}

/// [name], or for a raw IEEE address (0x…, never shown) "Device 5678":
/// its last four, so unnamed devices stay apart.
String _shownName(String name, AppLocalizations l10n) => isIeeeName(name)
    ? '${l10n.pairChipDevice} ${name.substring(name.length - 4)}'
    : name;
