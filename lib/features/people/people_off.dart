/// People off for a Home, the same wherever it is offered (People's ⋯ menu,
/// the switch on Remote control): asked first, then [peopleTurnOff], then
/// what shows People's state is read again (people-navigation.md, change 4).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../remote/remote_home.dart';
import '../settings/providers/settings_controller.dart' show sharedPreferencesProvider;
import 'people_client.dart';
import 'people_hub.dart';

/// How a People off went.
enum PeopleOff {
  /// Off at the hub, and nothing left for the server (or nothing it would
  /// take from this phone).
  done,

  /// Off at the hub; the server wasn't reached and is told at the next start.
  serverLater,

  /// Off at the hub; the server refused to drop its keys.
  serverRefused,

  /// The hub didn't answer: People is still on.
  hubNoAnswer,

  /// No Home login on this phone: nothing was sent.
  noLogin;

  /// The hub was told: People is off.
  bool get told => this == done || this == serverLater || this == serverRefused;
}

/// "Turn People off?": whether the answer was yes.
Future<bool> peopleAskOff(BuildContext context) async {
  final l10n = context.l10n;
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.peopleTurnOff),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel)),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.peopleTurnOffYes)),
      ],
    ),
  );
  return yes == true;
}

/// People off for the Home on [connectionId]: [peopleTurnOff], which needs
/// no People server (it talks to the hub). Then, before anything closes,
/// what shows People's state is read again: the hub's state (away, an off
/// goes through the relay and the hub's new state never comes back), People
/// on, the off still waiting for the server, and the broker warning, also
/// when this phone failed on the way. No connection to the hub to be had:
/// as the hub not answering, so People can be tried again.
/// [container], not a widget's ref: the screen that asked may be gone.
Future<PeopleOff> peopleOff(ProviderContainer container, String connectionId) async {
  RemoteHome? login;
  try {
    login = await container.read(remoteHomeStoreProvider).read(connectionId);
  } catch (_) {
    // Unreadable: as no login.
  }
  if (login == null) return PeopleOff.noLogin;
  try {
    final PeopleCall? r;
    try {
      final mgr = await container.read(mqttManagerProvider(connectionId).future);
      r = await peopleTurnOff(
        mgr: mgr,
        login: login,
        client: container.read(peopleClientProvider),
        prefs: container.read(sharedPreferencesProvider),
        connectionId: connectionId,
      );
    } catch (_) {
      return PeopleOff.hubNoAnswer;
    }
    return switch (r) {
      null => PeopleOff.hubNoAnswer,
      // A phone that isn't the owner's can't drop the keys, and needn't.
      PeopleCall.ok || PeopleCall.notOwner || PeopleCall.signedOut => PeopleOff.done,
      PeopleCall.unreachable => PeopleOff.serverLater,
      _ => PeopleOff.serverRefused,
    };
  } finally {
    container
      ..invalidate(peopleStateProvider(connectionId))
      ..invalidate(peopleOnProvider(connectionId))
      ..invalidate(peopleDropWaitingProvider(connectionId))
      ..invalidate(peopleBrokerOpenProvider(connectionId));
  }
}
