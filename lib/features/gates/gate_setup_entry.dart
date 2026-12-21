/// "This relay opens a gate" (docs/design/gate-press.md §3.1): where a
/// relay's sheet opens the gate setup, and what the phone keeps when it
/// ends.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/router/routes.dart';
import '../../engine/engine_providers.dart'
    show EngineView, engineSourceProvider, engineViewProvider;
import '../../engine/engine_status.dart' show HubEnginePhase;
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../mqtt/providers/not_page_provider.dart';
import '../devices/device_profile.dart';
import '../discovery/models/z2m_device.dart';
import '../discovery/providers/discovery_provider.dart';
import '../kiosk/kiosk.dart';
import '../people/people_hub.dart'
    show PeopleHubState, peopleHeard, peopleStateProvider;
import '../scenes/scenes_providers.dart' show homeBaseTopicFrom;
import '../settings/providers/settings_controller.dart';
import 'gate.dart';
import 'gate_buttons_screen.dart';
import 'gate_people_guard.dart';
import 'gate_phone.dart';
import 'gate_setup_port.dart';
import 'gate_setup_screen.dart';
import 'gate_store.dart';
import 'gates_providers.dart';

/// The gangs of a relay that can become a gate, by endpoint (null for the
/// whole device). For now only a one-gang relay, as the whole device: the
/// timed-press settings (inching, power-on) are written to the device, and
/// on a multi-gang relay they are per gang or would change the other
/// gangs. Empty for a garage or gate controller (`trigger`): it makes its
/// own pulse, so the relay's timed press and its test don't apply.
List<String?> gateRelayEndpoints(DeviceProfile profile) {
  if (profile.gateTrigger != null) return const [];
  final relays = [
    for (final f in profile.switches)
      if (f.parent != 'light') f,
  ];
  return relays.length == 1 && relays.single.property == 'state'
      ? const [null]
      : const [];
}

/// How a screen opens a relay's gate setup: [openGateSetup], or a fake in
/// tests (the pairing sheet, the gate page).
typedef GateSetupOpener =
    Future<GateSetupResult?> Function({
      required ProviderContainer container,
      required NavigatorState navigator,
      required ScaffoldMessengerState messenger,
      required String notSent,
      required String connectionId,
      required String ieee,
      String? endpoint,
      String? expectName,
      Gate? existing,
      GateSetupStart start,
      bool openUnconfirmed,
    });

/// Opens the setup for gang [endpoint] of the relay [ieee] and keeps its
/// result. A loading screen shows at once while the hub is reached; when
/// it can't be, the screen closes and the snackbar says so. Reads and
/// shows through what the caller captured, since the sheet that started it
/// is closed by then. [expectName]: the relay was just renamed, and setup
/// uses that name once the device list shows it ([gateRelayNow]).
/// [existing]: setup run again on that gate (the gate page), from [start],
/// with its own endpoint and press length; [openUnconfirmed] when this
/// phone holds its presses (GateSetupScreen.openUnconfirmed).
Future<GateSetupResult?> openGateSetup({
  required ProviderContainer container,
  required NavigatorState navigator,
  required ScaffoldMessengerState messenger,
  required String notSent,
  required String connectionId,
  required String ieee,
  String? endpoint,
  String? expectName,
  Gate? existing,
  GateSetupStart start = GateSetupStart.input,
  bool openUnconfirmed = false,
}) async {
  // Gates stay with homes on their broker: nothing opens on a page home,
  // whatever led here (docs/design/plus-all-z2m.md, Scope).
  // Asked of the stored Home, and waited for: a setup opened by a link
  // before the homes are read is neither refused nor let through unasked.
  // Where the Engine is turned on when setup can't (not in a kiosk).
  final router = GoRouter.maybeOf(navigator.context);
  if (!await notPageSettledIn(container, connectionId)) return null;
  MqttGateSetupPort? opened;
  var failed = false;
  final automations = router == null || container.read(kioskProvider).on
      ? null
      : () => router.go(Routes.homeAutomations(connectionId));
  final people = _GatePeopleReads(container, connectionId);
  final GateSetupResult? result;
  try {
    result = await navigator.push<GateSetupResult>(
      MaterialPageRoute(
        builder: (_) => _GateSetupOpening(
          onOpenAutomations: automations,
          existing: existing,
          start: start,
          openUnconfirmed: openUnconfirmed,
          open: () => _openPort(
            container,
            connectionId,
            ieee,
            // The Engine refuses another gang for a gate.
            existing == null ? endpoint : existing.endpoint,
            expectName: expectName,
            pressSeconds: existing?.pressSeconds ?? 1,
          ),
          beforeMark: people.beforeMark,
          onFailed: () => failed = true,
          onOpened: (port) => opened = port,
        ),
      ),
    );
  } finally {
    people.close();
  }
  if (failed) {
    messenger.showSnackBar(SnackBar(content: Text(notSent)));
    return null;
  }
  if (await rememberGateSetupResult(
    container.read(sharedPreferencesProvider),
    connectionId,
    ieee,
    result,
    // The copy the setup was left at (read after the route is gone: the
    // port keeps it after dispose).
    opened?.gateRev,
  )) {
    container.invalidate(gatesOpenUnconfirmedProvider(connectionId));
  }
  return result;
}

/// Keeps what this phone needs from how setup ended: left with an OPEN
/// input the check didn't confirm, every press is a hold here while the
/// hub's gate copy is still [rev]; saved, that ends. True when the kept
/// list may have changed.
Future<bool> rememberGateSetupResult(
  SharedPreferences prefs,
  String connectionId,
  String ieee,
  GateSetupResult? result,
  int? rev,
) async {
  switch (result) {
    case GateSetupResult.leftOpenUnconfirmed:
      // No copy heard (the answer came, the copy didn't): hold anyway.
      await setGateOpenUnconfirmed(
        prefs,
        connectionId,
        ieee,
        rev ?? gateRevUnknown,
      );
      return true;
    case GateSetupResult.saved:
      await setGateOpenUnconfirmed(prefs, connectionId, ieee, null);
      return true;
    default:
      return false;
  }
}

/// The relay [ieee] in the Home's device list, for its Zigbee2MQTT name:
/// the first list, or with [expectName] the first that shows that name (a
/// rename takes a moment to reach the list) and, when [wait] runs out, the
/// newest list. Null when the relay isn't in it.
Future<Z2mDevice?> gateRelayNow(
  ProviderContainer container,
  String connectionId,
  String base,
  String ieee, {
  String? expectName,
  Duration wait = const Duration(seconds: 6),
}) async {
  Z2mDevice? of(List<Z2mDevice> devices) => devices
      .where((d) => normalizeIeee(d.ieeeAddress ?? '') == normalizeIeee(ieee))
      .firstOrNull;
  final devices = await _value(
    container,
    bridgeDevicesStreamProvider((connectionId: connectionId, base: base)),
    expectName == null
        ? (_) => true
        : (List<Z2mDevice> l) => of(l)?.friendlyName == expectName,
    expectName == null ? const Duration(seconds: 4) : wait,
    orLast: expectName != null,
  );
  return of(devices);
}

Future<MqttGateSetupPort?> _openPort(
  ProviderContainer container,
  String connectionId,
  String ieee,
  String? endpoint, {
  String? expectName,
  num pressSeconds = 1,
}) async {
  try {
    final mgr = await container
        .read(mqttManagerProvider(connectionId).future)
        .timeout(const Duration(seconds: 6));
    final base = await homeBaseTopicFrom(container.read, connectionId);
    if (base == null) return null;
    // The topics use Zigbee2MQTT's name, not the tile's.
    final device = await gateRelayNow(
      container,
      connectionId,
      base,
      ieee,
      expectName: expectName,
    );
    if (device == null) return null;
    return MqttGateSetupPort(
      mgr: mgr,
      phoneId: gatePhoneId(container.read(sharedPreferencesProvider)),
      phoneName: gatePhoneName(container.read(sharedPreferencesProvider)),
      base: base,
      ieee: ieee,
      name: device.friendlyName,
      endpoint: endpoint,
      pressSeconds: pressSeconds,
      // Until the phase leaves checking, past the relay's 15.1 s; at once
      // while the manager isn't connected (automation-reliability.md 1.3).
      engine: () => _value(
        container,
        engineViewProvider(connectionId),
        (v) => engineSettled(v) || !mgr.isConnected,
        engineSettleWait,
        orLast: true,
      ),
      engineUntil: (ok, wait) => _value(
        container,
        engineViewProvider(connectionId),
        ok,
        wait,
        orLast: true,
      ),
      engineSource: () => container.read(engineSourceProvider.future),
      // This phone's cache: while it can't be read, every relay is a gate.
      knownGate: () async {
        final guard = await container.read(
          homeGateGuardProvider(connectionId).future,
        );
        return (await guard.gates()).isGate(ieee);
      },
    );
  } catch (_) {
    return null;
  }
}

/// A3 (docs/design/people-invite-simple.md): the hub's People state and the
/// Engine's report for a gate setup or Buttons route, kept alive until
/// [close] (both providers are autoDispose: a bare read would see only
/// "loading"), and the route's [beforeMark] built from them.
class _GatePeopleReads {
  _GatePeopleReads(ProviderContainer container, String connectionId)
    : _people = container.listen(peopleStateProvider(connectionId), (_, _) {}),
      _engine = container.listen(engineViewProvider(connectionId), (_, _) {});

  final ProviderSubscription<AsyncValue<PeopleHubState?>> _people;
  final ProviderSubscription<AsyncValue<EngineView>> _engine;

  GateBeforeMark beforeMark(MqttGateSetupPort port) => gatePeopleBeforeMark(
    atHome: () => port.atHome,
    state: () => peopleHeard(_people.read()),
    engineVersion: () => _engine.read().valueOrNull?.report?.version,
    old: () => port.gateCopyNow,
    next: port.markGate,
  );

  void close() {
    _people.close();
    _engine.close();
  }
}

/// How long setup waits for the Engine's phase to leave checking: past the
/// relay's 15.1 s (automation-reliability.md 1.3).
const engineSettleWait = Duration(seconds: 16);

/// Whether [v] is the Engine's settled phase for setup. The hub's extension
/// list comes a moment before the Engine's own report, and in between the
/// view reads checking (the grace). `paused` with no report is an answer
/// once the grace has run ([EngineView.graceOver]): the Engine is listed
/// but not running, and setup offers the reinstall.
bool engineSettled(EngineView v) =>
    v.phase != HubEnginePhase.checking &&
    !(v.phase == HubEnginePhase.paused && v.report == null && !v.graceOver);

/// The setup's route: a loading screen until the port opens, then the
/// setup. Disposes the port when the route goes.
class _GateSetupOpening extends StatefulWidget {
  const _GateSetupOpening({
    required this.open,
    required this.onFailed,
    required this.onOpened,
    this.onOpenAutomations,
    this.existing,
    this.start = GateSetupStart.input,
    this.openUnconfirmed = false,
    this.beforeMark,
  });

  final Future<MqttGateSetupPort?> Function() open;

  /// The setup's [GateSetupScreen.beforeMark], for the port once open.
  final GateBeforeMark Function(MqttGateSetupPort port)? beforeMark;
  final Gate? existing;
  final GateSetupStart start;
  final bool openUnconfirmed;
  final VoidCallback? onOpenAutomations;
  final VoidCallback onFailed;
  final void Function(MqttGateSetupPort port) onOpened;

  @override
  State<_GateSetupOpening> createState() => _GateSetupOpeningState();
}

class _GateSetupOpeningState extends State<_GateSetupOpening> {
  MqttGateSetupPort? _port;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    final port = await widget.open();
    if (!mounted) {
      port?.dispose();
      return;
    }
    if (port == null) {
      widget.onFailed();
      Navigator.of(context).pop();
      return;
    }
    widget.onOpened(port);
    setState(() => _port = port);
  }

  @override
  void dispose() {
    _port?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final port = _port;
    if (port == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return GateSetupScreen(
      port: port,
      onOpenAutomations: widget.onOpenAutomations,
      existing: widget.existing,
      start: widget.start,
      openUnconfirmed: widget.openUnconfirmed,
      pressSeconds: widget.existing?.pressSeconds ?? 1,
      beforeMark: widget.beforeMark?.call(port),
    );
  }
}

/// [provider]'s first value that passes [ok], kept alive while waiting.
/// With [orLast], the last value seen when the time runs out (if any).
Future<T> _value<T>(
  ProviderContainer container,
  ProviderListenable<AsyncValue<T>> provider,
  bool Function(T) ok,
  Duration wait, {
  bool orLast = false,
}) {
  final done = Completer<T>();
  T? last;
  var seen = false;
  final sub = container.listen<AsyncValue<T>>(provider, (_, next) {
    if (next case AsyncData(:final value)) {
      last = value;
      seen = true;
      if (ok(value) && !done.isCompleted) done.complete(value);
    } else if (next case AsyncError(:final error)) {
      if (!done.isCompleted) done.completeError(error);
    }
  }, fireImmediately: true);
  return done.future
      .timeout(
        wait,
        onTimeout: () => orLast && seen
            ? last as T
            : throw TimeoutException('no value', wait),
      )
      .whenComplete(sub.close);
}

/// B1: opens the gate's Buttons screen ([GateButtonsScreen]) for [gate],
/// through the same port as setup (marks at home only). When the hub can't
/// be reached, the snackbar says so.
Future<void> openGateButtons({
  required ProviderContainer container,
  required NavigatorState navigator,
  required ScaffoldMessengerState messenger,
  required String notSent,
  required String connectionId,
  required Gate gate,
}) async {
  // From the start: the state has the port's opening to arrive in.
  final people = _GatePeopleReads(container, connectionId);
  try {
    final base = await homeBaseTopicFrom(container.read, connectionId);
    final port = base == null
        ? null
        : await _openPort(
            container,
            connectionId,
            gate.ieee,
            gate.endpoint,
            pressSeconds: gate.pressSeconds,
          );
    if (port == null || base == null) {
      messenger.showSnackBar(SnackBar(content: Text(notSent)));
      return;
    }
    final mgr = await container.read(mqttManagerProvider(connectionId).future);
    await navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => GateButtonsScreen(
          port: port,
          mgr: mgr,
          connectionId: connectionId,
          base: base,
          gate: gate,
          beforeMark: people.beforeMark(port),
        ),
      ),
    );
    port.dispose();
  } finally {
    people.close();
  }
}
