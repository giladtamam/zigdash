import 'dart:async';

import '../alerts/alert_event.dart';
import '../alerts/alert_push.dart';
import '../alerts/alerts_service.dart';
import 'dart:convert';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analytics/analytics.dart';
import '../core/l10n/l10n_ext.dart';
import '../core/router/app_router.dart';
import '../core/router/routes.dart';
import '../data/database/daos/shortcut_dao.dart';
import '../data/database/database.dart';
import '../features/onboarding/setup/ha_handover.dart';
import '../features/onboarding/setup/ha_link.dart' show haLinksProvider;
import '../features/people/people_move_screen.dart' show PeopleMove;
import '../features/people/people_tap.dart';
import '../features/settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import '../l10n/app_localizations.dart';
import '../mqtt/providers/mqtt_manager_provider.dart';
import 'ios_widgets.dart';
import '../remote/remote_home.dart' show remoteHomeStoreProvider;
import 'shortcut_commander.dart';
import 'shortcut_service.dart';
import '../features/gates/gate_store.dart' show gateListChanged;
import 'shortcut_store.dart';
import 'shortcut_usage.dart';

/// Where a tap on an alert of [kind] about device [ieee] of Home
/// [connectionId] goes, pushed in order: a gate notice opens the gate's
/// history over its page (Back is the gate), any other the device.
List<String> alertTapLocations(
  String connectionId,
  String ieee,
  String? kind,
) => AlertEvent.gateKinds.contains(kind)
    ? [
        Routes.homeGate(connectionId, ieee),
        Routes.homeGateHistory(connectionId, ieee),
      ]
    : [Routes.homeDevice(connectionId, ieee)];

/// The tap on a People notification that started the app, if any (tests
/// replace it: the notifications plugin answers only on a phone).
final peopleLaunchTapProvider = Provider<Future<PeopleTap?> Function()>((ref) => AlertPush.takeLaunchPeopleTap);

/// Connects the running app to its shortcuts: opens the tile picker when an
/// unassigned tile is tapped, writes the native side's words in the app's
/// language, and keeps shortcuts current while the app is open.
class ShortcutAppBridge extends ConsumerStatefulWidget {
  const ShortcutAppBridge({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ShortcutAppBridge> createState() => _ShortcutAppBridgeState();
}

class _ShortcutAppBridgeState extends ConsumerState<ShortcutAppBridge> {
  String? _wordsFor;
  StreamSubscription<Object?>? _dashboardChanges;
  Timer? _resync;

  StreamSubscription<Object?>? _alertTaps;
  StreamSubscription<Object?>? _peopleTaps;
  StreamSubscription<Object?>? _alertEndpoints;
  StreamSubscription<Object?>? _alertConfigs;
  final _alertFollows = <String, StreamSubscription<Object?>?>{};

  @override
  void dispose() {
    gateListChanged.removeListener(_shareIosSoon);
    _dashboardChanges?.cancel();
    _resync?.cancel();
    _alertTaps?.cancel();
    _peopleTaps?.cancel();
    _alertEndpoints?.cancel();
    _alertConfigs?.cancel();
    for (final s in _alertFollows.values) {
      s?.cancel();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // A device marked as a gate leaves the iOS widgets at once.
    gateListChanged.addListener(_shareIosSoon);
    appChannel.setMethodCallHandler((call) async {
      if (call.method == 'action') _handle(call.arguments);
      return null;
    });
    // ZigDash is in other apps' share sheets only until a home exists
    // (ha-share-paste.md); Android's list of share targets follows.
    ref.listenManual(haShareTargetProvider, (_, next) {
      final on = next.value;
      if (on != null) syncShareTarget(on);
    }, fireImmediately: true);
    // People (people-navigation.md, change 7): a tap opens People on its
    // hub, while the app runs and, at the end of the start below, the tap
    // that started it.
    _peopleTaps = AlertPush.peopleTaps.stream.listen(_openFromPeople);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final peopleLaunch = ref.read(peopleLaunchTapProvider);
      final service = ref.read(shortcutServiceProvider);
      unawaited(service
          .syncWidgets()
          .then((_) => service.resyncTiles())
          .then((_) => refreshShortcutTiles()));
      unawaited(service.resyncControls());
      unawaited(service.resyncGates());
      unawaited(service.resyncScenes());
      unawaited(service.resyncGroups());
      // Uses noted by tiles and Device Controls while the app was closed.
      unawaited(reportShortcutUsage(
          ref.read(sharedPreferencesProvider), ref.read(analyticsProvider)));
      // Gate presses from tiles, widgets and tags (gate-press.md §6).
      unawaited(reportGatePresses(
          ref.read(sharedPreferencesProvider), ref.read(analyticsProvider)));
      // Device Controls and tiles show what's on the dashboards: follow
      // changes.
      final db = ref.read(appDatabaseProvider);
      _dashboardChanges = db
          .tableUpdates(TableUpdateQuery.onAllTables(
              [db.panels, db.dashboards, db.connections, db.shortcuts,
                db.scenes, db.sections]))
          .listen((_) {
        _resync?.cancel();
        _resync = Timer(const Duration(seconds: 1), () async {
          await service.resyncControls();
          await service.resyncScenes();
          await service.resyncGroups();
          await _shareIos();
          // Tiles follow renames and deleted Homes without a restart.
          await service.resyncTiles();
          await refreshShortcutTiles();
        });
      });
      Object? action;
      try {
        action = await appChannel.invokeMethod<Object?>('takeAction');
      } on MissingPluginException {
        // Not Android.
      }
      // The app's root may be gone after any wait here: nothing more is
      // started for it, nor followed.
      if (!mounted) return;
      _handle(action);
      // ha-link.md: a connect link, or a ZigGate invite (people P16c),
      // opened before ZigDash was installed, through Google Play, on the
      // first start only.
      final linked = await ref.read(haLinksProvider).takeReferrer();
      if (!mounted) return;
      if (linked != null) ref.read(routerProvider).go(linked);
      // Alerts (alerts-2.3.md): a tap on a notification opens the device;
      // a push registration lands in the Home's config; the broker's copy
      // of each Home's config is followed while connected.
      final alerts = ref.read(alertsServiceProvider);
      final launched = await AlertPush.takeLaunchTap();
      if (!mounted) return;
      if (launched != null) _openFromAlert(launched);
      _alertTaps = AlertPush.taps.stream.listen(_openFromAlert);
      _alertEndpoints = AlertPush.endpoints.stream
          .listen((e) => alerts.onEndpoint(e.$1, e.$2));
      _alertConfigs = db.select(db.alertConfigs).watch().listen((rows) async {
        final wanted = {for (final r in rows) r.connectionId};
        for (final id in _alertFollows.keys.toList()) {
          if (!wanted.contains(id)) await _alertFollows.remove(id)?.cancel();
        }
        for (final id in wanted) {
          if (_alertFollows.containsKey(id)) continue;
          _alertFollows[id] = null;
          final sub = await alerts.followRetained(id);
          if (_alertFollows.containsKey(id)) _alertFollows[id] = sub;
        }
      });
      final people = await peopleLaunch();
      if (people != null && mounted) unawaited(_openFromPeople(people));
    });
  }

  Future<void> _openFromAlert(AlertTap tap) async {
    final AlertTap(connectionId: id, :ieee, home: name, :kind) = tap;
    // An ownership move has no device: its cancel screen, on its Home.
    final move = AlertEvent.moveScreenKinds.contains(kind);
    if (ieee == null && !move) return;
    // The id is the writing phone's Home id; find ours by it, else by name.
    // A move only by its id: its cancel must never land on another Home.
    final homes = await ref.read(appDatabaseProvider).select(ref.read(appDatabaseProvider).connections).get();
    final home = homes.where((c) => c.id == id).firstOrNull ??
        (move
            ? null
            : homes.where((c) => c.name == name).firstOrNull ??
                (homes.length == 1 ? homes.single : null));
    if (home == null || !mounted) return;
    final router = ref.read(routerProvider);
    if (move) {
      router.push(
        Routes.homePeopleMove(home.id),
        extra: PeopleMove(kind!, masked: tap.masked, effective: tap.effective),
      );
      return;
    }
    if (ieee == null) return;
    for (final to in alertTapLocations(home.id, ieee, kind)) {
      router.push(to);
    }
  }

  /// The latest People tap: one still looking up its hub when another
  /// comes gives way to it.
  var _peopleTap = 0;

  /// People on the hub whose remote login is [tap]'s Home
  /// ([peopleTapConnection]), over the screen, so People always has a page
  /// to go back to; otherwise the app opens as it is. People already on top
  /// for that hub (a second notice) is opened again in its place, so the
  /// page under it stays the one Back leads to.
  Future<void> _openFromPeople(PeopleTap tap) async {
    final seq = ++_peopleTap;
    final db = ref.read(appDatabaseProvider);
    final store = ref.read(remoteHomeStoreProvider);
    final homes = await db.select(db.connections).get();
    final id = await peopleTapConnection(tap, [for (final c in homes) c.id], store.read);
    if (id == null || !mounted || seq != _peopleTap) return;
    final router = ref.read(routerProvider);
    final to = Routes.homePeople(id);
    if (router.routerDelegate.currentConfiguration.isNotEmpty && router.state.matchedLocation == to) {
      unawaited(router.pushReplacement(to));
    } else {
      unawaited(router.push(to));
    }
  }

  void _handle(Object? args) {
    if (args is! Map) return;
    if (args['action'] == 'assignTile') {
      final slot = args['slot'] as int? ?? 1;
      ref.read(routerProvider).push(Routes.shortcutTile(slot));
    } else if (args['action'] == 'shareText') {
      // Another app shared text to ZigDash (ha-share-paste.md): a Home
      // Assistant address, handed over instead of typed.
      openSharedHaText(
        ref.read(routerProvider),
        ref.read(analyticsProvider),
        args['text'] as String? ?? '',
      );
    } else if (args['action'] == 'openDevice') {
      // A long-press on a Device Controls card.
      final home = args['connectionId'] as String?;
      final ieee = args['ieee'] as String?;
      if (home != null && ieee != null) {
        ref.read(routerProvider).push(Routes.homeDevice(home, ieee));
      }
    }
  }

  AppLocalizations? _l10n;

  void _shareIosSoon() => unawaited(_shareIos());

  bool _sharingIos = false;
  bool _shareIosAgain = false;

  /// The iOS widgets' copy of the dashboards (ios_widgets.dart). One at a
  /// time, and once more when asked meanwhile: an older read never lands
  /// after a newer one (a gate would be back in the widgets).
  Future<void> _shareIos() async {
    final l10n = _l10n;
    if (l10n == null || !mounted) return;
    if (_sharingIos) {
      _shareIosAgain = true;
      return;
    }
    _sharingIos = true;
    try {
      do {
        _shareIosAgain = false;
        await shareIosWidgets(
            ref.read(appDatabaseProvider), ref.read(sharedPreferencesProvider), l10n);
      } while (_shareIosAgain && mounted);
    } finally {
      _sharingIos = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = l10n.localeName;
    _l10n = l10n;
    if (_wordsFor != locale) {
      _wordsFor = locale;
      unawaited(ref.read(shortcutServiceProvider).writeStrings(l10n));
      unawaited(_shareIos());
    }
    ref.watch(shortcutLiveStateProvider(l10n));
    return widget.child;
  }
}

/// While the app runs, every tile shortcut's device is followed on the app's
/// own connection and its state written for the native side, so a tile shows
/// the current state, not the one from its last tap.
final shortcutLiveStateProvider =
    Provider.autoDispose.family<void, AppLocalizations>((ref, l10n) {
  final db = ref.watch(appDatabaseProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  final commander = ShortcutCommander(l10n: l10n);
  // The devices currently followed; replaced whenever the shortcuts change.
  var following = <StreamSubscription<Object?>>[];
  var release = <void Function()>[];
  var generation = 0;
  Timer? redraw;

  void stopFollowing() {
    for (final s in following) {
      s.cancel();
    }
    for (final r in release) {
      r();
    }
    following = [];
    release = [];
  }

  Future<void> follow(List<Shortcut> rows) async {
    final mine = ++generation;
    stopFollowing();
    final seen = <String>{};
    for (final row in rows) {
      for (final ieee in shortcutTargets(row)) {
        if (!seen.add('${row.connectionId}/$ieee')) continue;
        final device = await resolveShortcutDevice(db, row.connectionId, ieee);
        if (device == null) continue;
        final mgr =
            await ref.read(mqttManagerProvider(row.connectionId).future);
        if (mine != generation) return; // shortcuts changed meanwhile
        following.add(mgr.subscribe(device.subscribeTopic).listen((m) {
          if (m.payload.isEmpty) return;
          final r = commander.describe(device, m.payload, m.receivedAt);
          debugPrint('shortcut live: ${device.name} on=${r.on} ${r.line}');
          prefs.setString(shortcutStateKey(row.connectionId, ieee),
              jsonEncode(r.toJson()));
          redraw?.cancel();
          redraw = Timer(const Duration(milliseconds: 300), refreshShortcutTiles);
        }));
        release.add(() => mgr.unsubscribe(device.subscribeTopic));
      }
    }
  }

  final rows = ShortcutDao(db).watchAll().listen(follow);
  ref.onDispose(() {
    generation++;
    rows.cancel();
    redraw?.cancel();
    stopFollowing();
  });
});
