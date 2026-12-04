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
import '../../mqtt/mqtt_manager.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../devices/device_profile.dart';
import '../discovery/models/z2m_device.dart';
import '../discovery/providers/discovery_provider.dart';
import '../kiosk/kiosk.dart';
import '../scenes/scenes_providers.dart' show homeBaseTopicFrom;
import '../settings/providers/settings_controller.dart';
import 'gate.dart';
import 'gate_phone.dart';
import 'gate_setup_port.dart';
import 'gate_setup_screen.dart';
import 'gate_store.dart';
import 'gates_providers.dart';
import 'shelly_home.dart';
import 'shelly_link.dart';
import 'shelly_setup.dart';
import 'shelly_setup_screen.dart';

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
}) => _runGateSetup(
  container: container,
  navigator: navigator,
  messenger: messenger,
  notSent: notSent,
  connectionId: connectionId,
  ieee: ieee,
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
);

/// "Add a gate" › Wi-Fi (Shelly): the Shelly screens ([ShellySetupScreen])
/// over [link], then the gate setup on the Shelly they set up: its
/// no-stick config and test press, the input check, the check press, its
/// own input as the door sensor, and the save as a `shelly` gate keyed by
/// its Shelly id. Null when left before the gate setup, or when the Home
/// can't be reached (the snackbar says [notSent]).
Future<GateSetupResult?> openShellyGateSetup({
  required ProviderContainer container,
  required NavigatorState navigator,
  required ScaffoldMessengerState messenger,
  required String notSent,
  required String connectionId,
  required ShellyLink link,
}) async {
  MqttManager mgr;
  try {
    mgr = await container
        .read(mqttManagerProvider(connectionId).future)
        .timeout(const Duration(seconds: 6));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(notSent)));
    return null;
  }
  final found = await navigator.push<ShellyGateFound>(
    MaterialPageRoute(
      builder: (_) => ShellySetupScreen(link: link, home: MqttShellyHome(mgr)),
    ),
  );
  if (found == null) return null;
  return openShellyGateSetupOn(
    container: container,
    navigator: navigator,
    messenger: messenger,
    notSent: notSent,
    connectionId: connectionId,
    link: link,
    found: found,
  );
}

/// The gate setup on the Shelly the Shelly screens [found] (the second
/// half of [openShellyGateSetup]).
Future<GateSetupResult?> openShellyGateSetupOn({
  required ProviderContainer container,
  required NavigatorState navigator,
  required ScaffoldMessengerState messenger,
  required String notSent,
  required String connectionId,
  required ShellyLink link,
  required ShellyGateFound found,
}) => _runGateSetup(
  container: container,
  navigator: navigator,
  messenger: messenger,
  notSent: notSent,
  connectionId: connectionId,
  ieee: found.info.id,
  open: () => _openShellyPort(container, connectionId, link, found),
);

/// Pushes the gate setup on the port [open] makes, and keeps its result.
Future<GateSetupResult?> _runGateSetup({
  required ProviderContainer container,
  required NavigatorState navigator,
  required ScaffoldMessengerState messenger,
  required String notSent,
  required String connectionId,
  required String ieee,
  required Future<MqttGateSetupPort?> Function() open,
  Gate? existing,
  GateSetupStart start = GateSetupStart.input,
  bool openUnconfirmed = false,
}) async {
  MqttGateSetupPort? opened;
  var failed = false;
  // Where the Engine is turned on when setup can't (not in a kiosk).
  final router = GoRouter.maybeOf(navigator.context);
  final automations = router == null || container.read(kioskProvider).on
      ? null
      : () => router.go(Routes.homeAutomations(connectionId));
  final result = await navigator.push<GateSetupResult>(
    MaterialPageRoute(
      builder: (_) => _GateSetupOpening(
        onOpenAutomations: automations,
        existing: existing,
        start: start,
        openUnconfirmed: openUnconfirmed,
        open: open,
        onFailed: () => failed = true,
        onOpened: (port) => opened = port,
      ),
    ),
  );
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
    return _port(
      container,
      connectionId,
      mgr,
      base: base,
      ieee: ieee,
      name: device.friendlyName,
      endpoint: endpoint,
      pressSeconds: pressSeconds,
    );
  } catch (_) {
    return null;
  }
}

/// The port for the Shelly the Shelly screens [found]: its name as its
/// owner gave it (else its id), the default press length.
Future<MqttGateSetupPort?> _openShellyPort(
  ProviderContainer container,
  String connectionId,
  ShellyLink link,
  ShellyGateFound found,
) async {
  try {
    final mgr = await container
        .read(mqttManagerProvider(connectionId).future)
        .timeout(const Duration(seconds: 6));
    final base = await homeBaseTopicFrom(container.read, connectionId);
    if (base == null) return null;
    final id = found.info.id;
    return _port(
      container,
      connectionId,
      mgr,
      base: base,
      ieee: id,
      name: found.info.name ?? id,
      shelly: ShellySetup(
        link: link,
        host: found.host,
        id: id,
        password: found.password,
      ),
    );
  } catch (_) {
    return null;
  }
}

MqttGateSetupPort _port(
  ProviderContainer container,
  String connectionId,
  MqttManager mgr, {
  required String base,
  required String ieee,
  required String name,
  String? endpoint,
  num pressSeconds = 1,
  ShellySetup? shelly,
}) => MqttGateSetupPort(
  mgr: mgr,
  phoneId: gatePhoneId(container.read(sharedPreferencesProvider)),
  phoneName: gatePhoneName(container.read(sharedPreferencesProvider)),
  base: base,
  ieee: ieee,
  name: name,
  endpoint: endpoint,
  pressSeconds: pressSeconds,
  shelly: shelly,
  engine: () => _value(
    container,
    engineViewProvider(connectionId),
    engineSettled,
    const Duration(seconds: 6),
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

/// Whether [v] is the Engine's settled phase for setup. The hub's extension
/// list comes a moment before the Engine's own report, and in between the
/// phase reads `paused`: a running Engine would look off. So `paused` with
/// no report yet is not an answer (the wait ends on the report, or keeps
/// the last view when the time runs out).
bool engineSettled(EngineView v) =>
    v.phase != HubEnginePhase.checking &&
    !(v.phase == HubEnginePhase.paused && v.report == null);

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
  });

  final Future<MqttGateSetupPort?> Function() open;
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
