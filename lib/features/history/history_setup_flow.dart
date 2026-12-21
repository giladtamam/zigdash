import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics.dart';
import '../../data/database/tables/connections.dart';
import '../../data/repositories/connection_repo.dart';
import '../../engine/automation.dart' show Automation;
import '../../engine/engine_providers.dart';
import '../../engine/engine_sheet.dart' show WaitingRulesWatch;
import '../../engine/engine_setup.dart';
import '../../engine/engine_status.dart';
import '../../engine/engine_installer.dart'
    show EngineInstaller, HubAnswer, pageDoorSettled;
import '../../mqtt/endpoint.dart';
import '../../mqtt/mqtt_manager.dart';
import '../../mqtt/page_door.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import '../pro/pro_trial.dart' show ProTrialFrom, proTrialProvider;
import 'app_history_recorder.dart' show historyRecordHereProvider;
import 'history_service.dart';

/// Putting a History recorder on a Home (3.6, docs/design/pro-trial-360.md
/// §2), shared by the "Turn on History" card and the Automations screen.

/// Installs ZigDash Engine on the hub and counts it. The error text is
/// Zigbee2MQTT's own, for the Automations screen's message.
Future<(HubAnswer, String?)> installEngineOn(
  WidgetRef ref,
  String connectionId, {
  required EngineFrom from,
  String? z2m,
}) async {
  final installer = await _installer(ref, connectionId);
  final source = await ref.read(engineSourceProvider.future);
  final (answer, error) = await installer.install(source);
  ref
      .read(analyticsProvider)
      .track(
        EngineEvent(
          answer == HubAnswer.ok ? EngineStep.installed : EngineStep.failed,
          z2m: z2m,
          from: from,
          why: answer == HubAnswer.ok ? null : installWhy(answer),
        ),
      );
  return (answer, error);
}

/// The consent was given: forget an earlier "Not now", turn on external
/// JavaScript in Zigbee2MQTT and restart it. Install comes after.
Future<HubAnswer> allowEngineAndRestart(
  WidgetRef ref,
  String connectionId, {
  required EngineFrom from,
}) async {
  await setEngineDeclined(
    ref.read(sharedPreferencesProvider),
    connectionId,
    false,
  );
  ref
      .read(analyticsProvider)
      .track(EngineEvent(EngineStep.consented, from: from));
  final installer = await _installer(ref, connectionId);
  return installer.allowExtensionsAndRestart();
}

/// The installer, kept alive while it is fetched: the provider is
/// auto-disposed, and from a card nothing else may be watching it.
Future<EngineInstaller> _installer(WidgetRef ref, String connectionId) async {
  final keep = ref.listenManual(
    engineInstallerProvider(connectionId),
    (_, _) {},
  );
  try {
    return await ref.read(engineInstallerProvider(connectionId).future);
  } finally {
    keep.close();
  }
}

/// What "Turn on History" ended in.
enum HistoryOn {
  /// The Engine records (now or before); the readings were published.
  on,

  /// Zigbee2MQTT blocks add-ons: the card asks first, in its own words.
  needsConsent,

  /// A Home reached through Zigbee2MQTT's page whose hub can't run the
  /// Engine, or whose Engine can't serve the page: ask for the broker.
  needsBroker,

  /// A Home reached through Zigbee2MQTT's page whose connection dropped
  /// under the set-up: nothing was turned on; try again.
  failed,

  /// The Engine can't go on this hub (too old, refused, no answer): this
  /// phone can record instead, while ZigDash is open.
  phoneInstead,

  /// 3.6.2: the user stopped it (this phone instead while the hub was
  /// checked, or Not now on the rules waiting for the Engine).
  cancelled,
}

/// The recorder for [connectionId]: ZigDash Engine on the hub, however
/// the Home is connected. Where the hub can't run it, a Home on its broker
/// or Home Assistant is offered this phone instead; a Home reached through
/// Zigbee2MQTT's page is asked for its broker (this phone's recorder
/// writes topics the page does not carry; docs/design/plus-all-z2m.md §2).
///
/// 3.6.2: the hub check waits up to 20 s; [onChecked] runs when it ends,
/// [abandoned] is asked then (this phone was chosen meanwhile, or the card
/// left), and [beforeInstall] sees the rules waiting for the Engine.
Future<HistoryOn> turnOnHistory(
  WidgetRef ref,
  String connectionId, {
  required HistorySetupFrom from,
  void Function()? onChecked,
  bool Function()? abandoned,
  Future<bool> Function(List<Automation> waiting)? beforeInstall,
}) async {
  final home = await ref.read(connectionRepoProvider).getById(connectionId);
  if (abandoned?.call() ?? false) return HistoryOn.cancelled;
  final page = transportOf(home?.transport) == ConnectionTransport.z2mPage;
  // Away, through the relay, a page home has no door and the relay carries
  // no History: nothing is tried, marked or said (the card is not shown
  // there).
  if (page && _manager(ref, connectionId)?.activeEndpoint == MqttEndpoint.relay) {
    return HistoryOn.cancelled;
  }
  final rules = WaitingRulesWatch(ref, connectionId);
  try {
    final check = await checkEngine(ref, connectionId);
    if (abandoned?.call() ?? false) return HistoryOn.cancelled;
    onChecked?.call();
    final view = check.view;
    if (view != null && view.installed) {
      return await _publish(
        ref,
        connectionId,
        from,
        HistorySetupResult.installed,
      );
    }
    switch (view?.phase) {
      // "Not now" to add-ons on this phone is kept: this phone instead.
      case HubEnginePhase.needsConsent when view!.declined:
        _track(ref, HistorySetupResult.failed, from, why: EngineWhy.blocked);
        return page ? HistoryOn.needsBroker : HistoryOn.phoneInstead;
      case HubEnginePhase.needsConsent:
        return HistoryOn.needsConsent;
      case HubEnginePhase.needsBroker:
        return HistoryOn.needsBroker;
      // An Engine from before the page door is updated like one that is
      // not there.
      case HubEnginePhase.notInstalled || HubEnginePhase.needsUpdate:
        // On a page home the rules can't be read before the Engine is
        // there: nothing to ask about, and no 2 s wait for it.
        final waiting = page ? const <Automation>[] : await rules.rules();
        if (abandoned?.call() ?? false) return HistoryOn.cancelled;
        final go = await beforeInstall?.call(waiting) ?? true;
        if (!go || (abandoned?.call() ?? false)) return HistoryOn.cancelled;
        ref
            .read(analyticsProvider)
            .track(
              EngineEvent(
                EngineStep.installTapped,
                z2m: view?.hub?.version,
                from: EngineFrom.historyOn,
              ),
            );
        return await installThenPublish(
          ref,
          connectionId,
          from: from,
          z2m: view?.hub?.version,
        );
      default:
        _track(ref, HistorySetupResult.failed, from, why: engineWhy(check));
        if (!page) return HistoryOn.phoneInstead;
        // A hub that never said, or one reached from away: not a hub that
        // can't.
        return view == null || view.away
            ? HistoryOn.failed
            : HistoryOn.needsBroker;
    }
  } finally {
    rules.close();
  }
}

/// After the install (or the consent and restart): publish the readings,
/// or offer this phone when the hub said no.
Future<HistoryOn> installThenPublish(
  WidgetRef ref,
  String connectionId, {
  required HistorySetupFrom from,
  String? z2m,
}) async {
  final page = await _pageHome(ref, connectionId);
  try {
    final (answer, _) = await installEngineOn(
      ref,
      connectionId,
      from: EngineFrom.historyOn,
      z2m: z2m,
    );
    if (answer != HubAnswer.ok) {
      _track(ref, HistorySetupResult.failed, from, why: installWhy(answer));
      if (!page) return HistoryOn.phoneInstead;
      // Only Zigbee2MQTT's own "no" means this hub can't: a save that was
      // never answered was not reached, and is tried again.
      return answer == HubAnswer.refused
          ? HistoryOn.needsBroker
          : HistoryOn.failed;
    }
  } catch (_) {
    _track(ref, HistorySetupResult.failed, from, why: EngineWhy.other);
    // Thrown before the install was answered: not reached, tried again.
    return page ? HistoryOn.failed : HistoryOn.phoneInstead;
  }
  // On a page home the Engine is there only once its door is open
  // (docs/design/plus-all-z2m.md §2b): nothing is published, marked or
  // said before that.
  if (page) {
    final mgr = _manager(ref, connectionId);
    final door = mgr?.pageDoor;
    if (door == null || await pageDoorSettled(door) != PageDoorState.open) {
      _track(ref, HistorySetupResult.failed, from, why: EngineWhy.noAnswer);
      return _pageFailure(mgr);
    }
  }
  return _publish(ref, connectionId, from, HistorySetupResult.installed);
}

/// This phone records while ZigDash is open (app_history_recorder.dart).
Future<void> recordOnThisPhone(
  WidgetRef ref,
  String connectionId, {
  required HistorySetupFrom from,
}) async {
  await ref.read(historyRecordHereProvider(connectionId).notifier).set(true);
  _track(ref, HistorySetupResult.thisDevice, from);
  await markHistoryTurnedOn(ref, from);
}

Future<HistoryOn> _publish(
  WidgetRef ref,
  String connectionId,
  HistorySetupFrom from,
  HistorySetupResult result,
) async {
  final page = await _pageHome(ref, connectionId);
  final ok = await ref.read(historyServiceProvider).publishConfig(connectionId);
  // On a page home the answer is the Engine's, through the page door:
  // History is on only once its config is on the broker. On every other
  // Home a false means "not connected just now" and HistorySync publishes
  // again, as before.
  if (page) {
    final mgr = _manager(ref, connectionId);
    if (!ok || mgr?.pageDoor == null) {
      _track(ref, HistorySetupResult.failed, from, why: EngineWhy.noAnswer);
      return _pageFailure(mgr);
    }
  }
  _track(ref, result, from);
  await markHistoryTurnedOn(ref, from);
  return HistoryOn.on;
}

/// Whether the stored Home is reached through Zigbee2MQTT's page.
Future<bool> _pageHome(WidgetRef ref, String connectionId) async {
  final home = await ref.read(connectionRepoProvider).getById(connectionId);
  return transportOf(home?.transport) == ConnectionTransport.z2mPage;
}

/// The Home's live connection, when there is one: asked only where the
/// page door stands.
MqttManager? _manager(WidgetRef ref, String connectionId) {
  final provider = mqttManagerProvider(connectionId);
  if (!ref.exists(provider)) return null;
  return ref.read(provider).valueOrNull;
}

/// After a step failed on a page home: "try again", unless the page is
/// connected and its door said no (no Engine that serves it).
bool pageHistoryRetry(MqttManager mgr) =>
    !(mgr.isConnected &&
        mgr.pageDoor != null &&
        mgr.doorState == PageDoorState.noDoor);

HistoryOn _pageFailure(MqttManager? mgr) => mgr == null || pageHistoryRetry(mgr)
    ? HistoryOn.failed
    : HistoryOn.needsBroker;

/// This install turned History on itself: the 14-day trial starts when a
/// recorder first reports online (pro_trial.dart).
Future<void> markHistoryTurnedOn(WidgetRef ref, HistorySetupFrom from) => ref
    .read(proTrialProvider.notifier)
    .markOwnAction(switch (from) {
      HistorySetupFrom.finish => ProTrialFrom.finish,
      HistorySetupFrom.card => ProTrialFrom.card,
      HistorySetupFrom.sheet => ProTrialFrom.sheet,
    });

void _track(
  WidgetRef ref,
  HistorySetupResult r,
  HistorySetupFrom from, {
  EngineWhy? why,
}) => ref.read(analyticsProvider).track(HistorySetup(r, from: from, why: why));
