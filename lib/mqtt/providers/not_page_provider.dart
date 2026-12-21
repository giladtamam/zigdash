import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'mqtt_manager_provider.dart';

/// The Home is not reached through Zigbee2MQTT's page: its own broker, or
/// Home Assistant (docs/design/plus-all-z2m.md, Scope). Gates and Alerts
/// stay with these homes; on a page home their entries are not shown, even
/// with the Engine running there.
///
/// Read from the Home's live connection, and only from one that is already
/// there: asking must never open a connection. True until it is known.
bool notPage(WidgetRef ref, String connectionId) {
  final provider = mqttManagerProvider(connectionId);
  if (!ref.exists(provider)) return true;
  return !(ref.watch(provider).valueOrNull?.config.viaZ2mPage ?? false);
}

/// The same outside a widget's build: read once.
bool notPageIn(ProviderContainer container, String connectionId) {
  final provider = mqttManagerProvider(connectionId);
  if (!container.exists(provider)) return true;
  return !(container.read(provider).valueOrNull?.config.viaZ2mPage ?? false);
}

/// The same from a widget's callbacks: read once.
bool notPageNow(WidgetRef ref, String connectionId) {
  final provider = mqttManagerProvider(connectionId);
  if (!ref.exists(provider)) return true;
  return !(ref.read(provider).valueOrNull?.config.viaZ2mPage ?? false);
}
