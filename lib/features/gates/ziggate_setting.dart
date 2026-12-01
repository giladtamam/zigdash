/// The ZigGate view's per-phone setting (docs/design/gate-press.md §3.4b):
/// one Home whose dashboard this phone replaces with the gate view, kept
/// like kiosk's pinned Home. Stored on this phone, so a phone that
/// restarts comes back in the view.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/router/routes.dart';
import '../../remote/remote_pairing.dart' show RemotePairing;
import '../kiosk/kiosk.dart';
import '../settings/providers/settings_controller.dart';

const zigGateViewKey = 'ziggate_view';
/// Set while [zigGateViewKey]'s Home waits for its gates and PIN.
const zigGateViewWaitingKey = 'ziggate_view_waiting';

class ZigGateViewState {
  const ZigGateViewState({this.connectionId, this.waiting = false});

  /// The Home in the view, or null when off.
  final String? connectionId;

  /// Taken from a shared home ("Share this home" with the view): the view
  /// turns on once this phone has heard the Home's gates and gate PIN,
  /// until then the dashboard shows.
  final bool waiting;

  bool get on => connectionId != null;
}

class ZigGateViewController extends Notifier<ZigGateViewState> {
  @override
  ZigGateViewState build() {
    // Read by the router and every gate screen, so widget tests that never
    // touch it need no preferences: no store means off.
    final SharedPreferences prefs;
    try {
      prefs = ref.read(sharedPreferencesProvider);
    } on UnimplementedError {
      return const ZigGateViewState();
    }
    final id = prefs.getString(zigGateViewKey);
    return ZigGateViewState(
      connectionId: id,
      waiting: id != null && (prefs.getBool(zigGateViewWaitingKey) ?? false),
    );
  }

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  // Kiosk holds the screen: nothing turns the view on meanwhile.
  bool get _kiosk => ref.read(kioskProvider).on;

  /// On for [connectionId] now (the Home settings switch).
  Future<void> turnOn(String connectionId) async {
    if (_kiosk) return;
    await _prefs.setString(zigGateViewKey, connectionId);
    await _prefs.remove(zigGateViewWaitingKey);
    state = ZigGateViewState(connectionId: connectionId);
  }

  /// On for [connectionId] once its gates and gate PIN are heard (a shared
  /// home). A view already on for it stays on.
  Future<void> turnOnWhenReady(String connectionId) async {
    if (state.connectionId == connectionId && !state.waiting) return;
    await _prefs.setString(zigGateViewKey, connectionId);
    await _prefs.setBool(zigGateViewWaitingKey, true);
    state = ZigGateViewState(connectionId: connectionId, waiting: true);
  }

  /// The waiting view's Home is ready: on.
  Future<void> ready(String connectionId) async {
    if (state.connectionId != connectionId || !state.waiting || _kiosk) {
      return;
    }
    await _prefs.remove(zigGateViewWaitingKey);
    state = ZigGateViewState(connectionId: connectionId);
  }

  Future<void> turnOff() async {
    if (!state.on) return;
    await _prefs.remove(zigGateViewKey);
    await _prefs.remove(zigGateViewWaitingKey);
    state = const ZigGateViewState();
  }
}

final zigGateViewProvider =
    NotifierProvider<ZigGateViewController, ZigGateViewState>(
      ZigGateViewController.new,
    );

final _zigGatePath = RegExp(r'^/home/([^/]+)/ziggate$');

/// Router redirect for the ZigGate view: while it shows for [viewHome],
/// every address other than its view goes there, except adding this
/// phone's remote login (`/pair-phone`, another phone's "Add a phone"
/// code). Back presses, notification taps, widgets and links all pass
/// through here. A view address while the view is off (or waiting for its
/// Home's gates) opens that Home's dashboards.
String? zigGateRedirect({required String? viewHome, required String location}) {
  if (viewHome == null) {
    final other = _zigGatePath.firstMatch(location)?.group(1);
    return other == null ? null : Routes.homeDashboards(other);
  }
  final view = Routes.homeZigGate(viewHome);
  if (location == view || location == RemotePairing.linkPath) return null;
  return view;
}

/// Opens [location] over the current screen, or, while the ZigGate view
/// shows ([on]: every address leads back to it), in its place, so no
/// copies of the view stack up (shortcuts, widgets, notification taps).
void zigGateOpen(GoRouter router, String location, {required bool on}) {
  if (on) {
    router.go(location);
  } else {
    router.push(location);
  }
}
