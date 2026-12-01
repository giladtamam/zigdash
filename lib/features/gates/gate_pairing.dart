/// "Add a gate" (C5g): what the pairing sheet offers for a device that
/// joined, and what is done before its gate setup opens.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/daos/device_registry_dao.dart';
import '../../data/database/database.dart';
import '../../data/repositories/dashboard_repo.dart';
import '../../data/repositories/panel_repo.dart';
import '../../data/repositories/section_repo.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../devices/device_profile.dart';
import '../devices/device_tiles.dart';
import '../devices/devices_providers.dart';
import '../discovery/models/z2m_device.dart';
import 'gate.dart';
import 'gate_setup_entry.dart';

/// What the Gate chip offers for a device that is ready.
enum GatePairOffer {
  /// A relay that can become a gate: its card, Set up.
  setUp,
  alreadyGate,

  /// Anything else: a sensor, a light, a multi-gang relay.
  notRelay,
}

GatePairOffer gatePairOffer(Z2mDevice device, {required bool isGate}) {
  if (isGate) return GatePairOffer.alreadyGate;
  return gateRelayEndpoints(classifyExposes(device.rawExposes)).isEmpty
      ? GatePairOffer.notRelay
      : GatePairOffer.setUp;
}

/// The Home's device list shows [device] interviewed: a reset relay that
/// joins again skips the interview. Bridges before `interview_state` (2.3)
/// show a definition only once it was interviewed.
bool pairedBefore(Z2mDevice device) =>
    device.interviewState == 'SUCCESSFUL' ||
    (device.interviewState == null && device.model != null);

/// [base] ("Gate"), else "Gate 2", "Gate 3"…: the first that isn't one of
/// [taken] (in any case).
String nextGateName(String base, Iterable<String> taken) {
  final used = {for (final t in taken) t.trim().toLowerCase()};
  if (!used.contains(base.toLowerCase())) return base;
  for (var i = 2; ; i++) {
    final name = '$base $i';
    if (!used.contains(name.toLowerCase())) return name;
  }
}

/// After a rename with no answer, how long the device list has to show it.
const lateRenameWait = Duration(seconds: 2);

/// Before the setup of a relay picked in the pairing sheet: a [fresh] relay
/// (interviewed in the sheet) still named by its IEEE address gets
/// [preferredName] (the name its card showed) when that is still free,
/// else the next free [defaultName] among [taken] (refused, once more with
/// the next name; refused again, it keeps its name; unanswered, the name
/// the device list shows); a known relay keeps its name. The relay then gets a tile on
/// the Home's first dashboard, in the section called [sectionName] if there
/// is one, unless the Home has no dashboard or the relay already has a
/// tile.
/// Returns the name setup waits for. Reads through [container]: the sheet
/// closes right after.
Future<String> prepareGateRelay(
  ProviderContainer container, {
  required String connectionId,
  required String base,
  required Z2mDevice device,
  required bool fresh,
  required String defaultName,
  required Iterable<String> taken,
  String? preferredName,
  String? sectionName,
}) async {
  var name = device.friendlyName;
  final ieee = device.ieeeAddress;
  if (fresh && isIeeeName(name) && ieee != null) {
    final avoid = [...taken];
    try {
      final mgr = await container.read(
        mqttManagerProvider(connectionId).future,
      );
      for (var tries = 0; tries < 2; tries++) {
        final free =
            preferredName != null &&
            !avoid.any(
              (t) => t.trim().toLowerCase() == preferredName.toLowerCase(),
            );
        final to = free ? preferredName : nextGateName(defaultName, avoid);
        final error = await renameDeviceOn(mgr, base, from: name, to: to);
        if (error == null) {
          name = to;
        } else if (error.isEmpty) {
          // No answer in time: Zigbee2MQTT may have renamed it anyway, and
          // the tile needs the name it has.
          final now = await gateRelayNow(
            container,
            connectionId,
            base,
            ieee,
            expectName: to,
            wait: lateRenameWait,
          );
          name = now?.friendlyName ?? name;
        } else {
          // Refused: a group may have the name. Once more with the next.
          avoid.add(to);
          continue;
        }
        break;
      }
    } catch (_) {}
  }
  try {
    await _addTile(container, connectionId, _named(device, name), sectionName);
  } catch (_) {
    // No tile: the setup still opens.
  }
  return name;
}

Future<void> _addTile(
  ProviderContainer container,
  String connectionId,
  Z2mDevice device,
  String? sectionName,
) async {
  final ieee = device.ieeeAddress;
  if (ieee == null) return;
  final dashboard =
      (await container
              .read(dashboardRepoProvider)
              .getByConnection(connectionId))
          .firstOrNull;
  if (dashboard == null) return;
  final home = await DeviceRegistryDao(
    container.read(appDatabaseProvider),
  ).tilesOfHome(connectionId);
  if (home.any(
    (t) =>
        t.$1.deviceIeee != null &&
        normalizeIeee(t.$1.deviceIeee!) == normalizeIeee(ieee),
  )) {
    return;
  }
  final panels = container.read(panelRepoProvider);
  final tiles = await panels.getByDashboard(dashboard.id);
  final sections = await container
      .read(sectionRepoProvider)
      .getByDashboard(dashboard.id);
  await createDeviceTile(
    panels,
    dashboardId: dashboard.id,
    base: z2mBase(
      dashboard.topicPrefix,
      homeBase: container.read(baseTopicOverrideProvider(connectionId)),
    ),
    device: device,
    sectionId: sections.where((s) => s.name == sectionName).firstOrNull?.id,
    sortOrder:
        tiles.fold<int>(-1, (m, p) => p.sortOrder > m ? p.sortOrder : m) + 1,
  );
}

/// [d] as Zigbee2MQTT calls it after a rename.
Z2mDevice _named(Z2mDevice d, String name) => Z2mDevice(
  friendlyName: name,
  type: d.type,
  vendor: d.vendor,
  model: d.model,
  exposes: d.exposes,
  supported: d.supported,
  generated: d.generated,
  ieeeAddress: d.ieeeAddress,
  rawExposes: d.rawExposes,
  powerSource: d.powerSource,
  interviewState: d.interviewState,
  description: d.description,
);
