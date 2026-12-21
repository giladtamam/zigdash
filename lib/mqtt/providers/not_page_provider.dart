import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/database.dart';
import '../../data/database/tables/connections.dart';
import '../../data/repositories/connection_repo.dart';

/// The Home is not reached through Zigbee2MQTT's page: its own broker, or
/// Home Assistant (docs/design/plus-all-z2m.md, Scope). Gates and Alerts
/// stay with these homes; on a page home their entries are not shown, even
/// with the Engine running there.
///
/// Read from the stored Home, never from its live connection: a screen
/// opened before the Home is connected (a link, a notification) knows as
/// much as one opened after, and asking never opens a connection. False
/// while the Home is being read and when there is none: what belongs to a
/// broker home is not offered, and nothing is subscribed, before it is
/// known. With the homes already read (every screen under the app's shell)
/// it is known on the first frame.
bool notPage(WidgetRef ref, String connectionId) =>
    pageHome(ref.watch(connectionByIdProvider(connectionId))) == false;

/// The same outside a widget's build: read once.
bool notPageIn(ProviderContainer container, String connectionId) =>
    pageHome(container.read(connectionByIdProvider(connectionId))) == false;

/// The same from a widget's callbacks: read once.
bool notPageNow(WidgetRef ref, String connectionId) =>
    pageHome(ref.read(connectionByIdProvider(connectionId))) == false;

/// The same once the stored Home has been read, for what must not be
/// skipped on a broker home only because it was asked early.
Future<bool> notPageSettled(WidgetRef ref, String connectionId) =>
    _settled(ref.read(connectionByIdProvider(connectionId).future));

/// [notPageSettled] outside a widget.
Future<bool> notPageSettledIn(
  ProviderContainer container,
  String connectionId,
) => _settled(container.read(connectionByIdProvider(connectionId).future));

Future<bool> _settled(Future<Connection?> home) async {
  try {
    return pageHome(AsyncData(await home)) == false;
  } catch (_) {
    return false;
  }
}

/// Not known yet whether the Home is a page home (see [pageHome]).
bool pageNotKnown(WidgetRef ref, String connectionId) =>
    pageHome(ref.watch(connectionByIdProvider(connectionId))) == null;

/// Whether [home] is a page home; null while it is not known (being read,
/// failed, or no such Home). For a screen that says something of its own
/// to a page home, and so must show neither side before it knows.
bool? pageHome(AsyncValue<Connection?> home) {
  final row = home.valueOrNull;
  if (row == null) return null;
  return transportOf(row.transport) == ConnectionTransport.z2mPage;
}
