import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../devices/switch_names.dart';
import '../../../remote/remote_setup.dart';
import '../../../remote/z2m_seen.dart';

import '../../chat/chat_screen.dart' show ChatSettingsRow;
import '../../nfc/nfc_tags.dart' show NfcState, nfcStateProvider;
import '../../../data/database/tables/connections.dart';
import '../../ha_import/ha_auth.dart';
import '../../../mqtt/ha_token.dart';
import '../../../mqtt/ha_address.dart';
import '../../../mqtt/providers/mqtt_manager_provider.dart';
import '../../../core/l10n/l10n_ext.dart';
import '../../panels/widgets/device_tile_panel.dart' show ltr;
import '../../../core/router/last_dashboard_store.dart';
import '../../../core/router/routes.dart';
import '../../../data/database/database.dart';
import '../../../data/last_known/last_known_store.dart';
import '../../../data/repositories/connection_repo.dart';
import '../../../data/repositories/dashboard_repo.dart';
import '../home_rename.dart';
import '../../../alerts/alert_push.dart' show AlertPush;
import '../../devices/devices_providers.dart';
import '../../hub_backup/hub_backup_providers.dart';
import '../../network_map/network_map_providers.dart';
import '../../pro/pro.dart' show plusWordsProvider;
import '../../network_map/network_map_share.dart' show clearSharedPictures;
import '../../gates/gate_store.dart' show forgetHomeGates;
import '../../gates/gates_providers.dart'
    show gatePressClientProvider, homeGateGuardProvider;
import '../providers/settings_controller.dart' show sharedPreferencesProvider;
import '../../onboarding/demo_service.dart' show isDemoConnection;
import '../../weather/weather_provider.dart' show weatherSettingsProvider;
import '../../weather/weather_settings_row.dart';
import '../../weather/weather_store.dart' show forgetHomeWeather;

/// One home's page in Settings (devices-tablet-1.13.md §6): its name, its
/// connection, its Zigbee2MQTT base topic, switching to it, and deleting it.
class HomeSettingsScreen extends ConsumerWidget {
  const HomeSettingsScreen({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final homes = ref.watch(connectionsStreamProvider).valueOrNull;
    final home = homes?.where((c) => c.id == connectionId).firstOrNull;
    if (home == null) {
      return Scaffold(
        appBar: AppBar(),
        body: homes == null
            ? const Center(child: CircularProgressIndicator())
            : const SizedBox.shrink(),
      );
    }
    final current =
        ref.watch(lastDashboardStoreProvider).lastConnectionId == home.id;
    final base = ref.watch(homeBaseTopicProvider(home.id)) ?? 'zigbee2mqtt';
    final error = Theme.of(context).colorScheme.error;

    return Scaffold(
      appBar: AppBar(title: Text(home.name)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            children: [
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: Text(l10n.connName),
                subtitle: Text(home.name),
                onTap: () => _rename(context, ref, home),
              ),
              ListTile(
                leading: const Icon(Icons.lan_outlined),
                title: Text(l10n.homeConnection),
                subtitle: Text(ltr('${home.host}:${home.port}')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/connections/${home.id}/edit'),
              ),
              ListTile(
                leading: const Icon(Icons.tag),
                title: Text(l10n.discoverBaseTopic),
                subtitle: Text(base),
                onTap: () => _editBase(context, ref, home, base),
              ),
              // 3.1.7: one QR code adds this home to another phone at home.
              ListTile(
                key: const Key('home-share'),
                leading: const Icon(Icons.qr_code_2),
                title: Text(l10n.shareHomeTitle),
                subtitle: Text(l10n.shareHomeSubtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(Routes.homeShare(home.id)),
              ),
              // 3.4.4: not for a home the relay can't serve, unless a
              // remote login is stored here: then it is the way to remove it.
              if (remoteFits(home, ref.watch(haZ2mSeenProvider)) ||
                  ref.watch(remoteHomeProvider(home.id)).valueOrNull != null)
                ListTile(
                  key: const Key('home-remote'),
                  leading: const Icon(Icons.public),
                  title: Text(l10n.remoteTitle),
                  subtitle: Text(
                    ref.watch(plusWordsProvider)
                        ? l10n.plusRemoteSettingsSubtitle
                        : l10n.remoteSettingsSubtitle,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(Routes.homeRemote(home.id)),
                ),
              // 3.7.0: ZigDash Chat, Play build with Pro only.
              ChatSettingsRow(connectionId: home.id),
              // The weather card's switch and town, on this phone only
              // (docs/design/weather-card.md). Not for the demo home.
              if (!isDemoConnection(home.host))
                WeatherSettingsRow(connectionId: home.id),
              ListTile(
                leading: const Icon(Icons.bolt_outlined),
                title: Text(l10n.automationsTitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go(Routes.homeAutomations(home.id)),
              ),
              // Alerts arrive through Android's push (alerts-2.3.md); iOS
              // gets them over APNs in a later release (docs/design/ios.md).
              // Not for a page home: Alerts stay with homes on their broker.
              if (AlertPush.available &&
                  transportOf(home.transport) != ConnectionTransport.z2mPage)
                ListTile(
                  leading: const Icon(Icons.notifications_outlined),
                  title: Text(l10n.alertsTitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(Routes.homeAlerts(home.id)),
                ),
              // 3.3: the NFC tags this phone wrote for the Home.
              if (ref.watch(nfcStateProvider).valueOrNull case final nfc?
                  when nfc != NfcState.none)
                ListTile(
                  key: const Key('home-nfc-tags'),
                  leading: const Icon(Icons.nfc),
                  title: Text(l10n.nfcTagsTitle),
                  subtitle: Text(l10n.nfcTagsSubtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(Routes.homeNfcTags(home.id)),
                ),
              ListTile(
                leading: const Icon(Icons.backup_outlined),
                title: Text(l10n.hubBackupTitle),
                subtitle: Text(l10n.hubBackupSettingsSubtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(Routes.homeHubBackup(home.id)),
              ),
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: Text(l10n.haImportTitle),
                subtitle: Text(l10n.haImportSettingsSubtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(Routes.homeHaImport(home.id)),
              ),
              if (!current)
                ListTile(
                  leading: const Icon(Icons.swap_horiz),
                  title: Text(l10n.homeSwitchTo),
                  onTap: () => context.go(Routes.homeDashboards(home.id)),
                ),
              const Divider(),
              ListTile(
                leading: Icon(Icons.delete_outline, color: error),
                title: Text(l10n.homeDelete, style: TextStyle(color: error)),
                onTap: () => _delete(context, ref, home, current),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<String?> _ask(
    BuildContext context, {
    required String title,
    required String initial,
  }) async {
    final controller = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(MaterialLocalizations.of(ctx).okButtonLabel),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    Connection home,
  ) async {
    final v = (await _ask(
      context,
      title: context.l10n.connName,
      initial: home.name,
    ))?.trim();
    if (v == null || v.isEmpty || v.length > 64) return;
    await renameHome(
      ref.read(connectionRepoProvider),
      ref.read(dashboardRepoProvider),
      home,
      v,
    );
  }

  Future<void> _editBase(
    BuildContext context,
    WidgetRef ref,
    Connection home,
    String base,
  ) async {
    final v = await _ask(
      context,
      title: context.l10n.discoverBaseTopic,
      initial: base,
    );
    if (v == null) return;
    await ref.read(connectionRepoProvider).setBaseTopic(home.id, v);
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Connection home,
    bool current,
  ) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.connDeleteTitle),
        content: Text(l10n.connDeleteContent(home.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final repo = ref.read(connectionRepoProvider);
    final store = ref.read(lastDashboardStoreProvider);
    final remaining = [
      for (final c
          in ref.read(connectionsStreamProvider).valueOrNull ??
              const <Connection>[])
        if (c.id != home.id) c.id,
    ];
    // A home connected through Home Assistant signs out there too, so the
    // refresh token stops working even if this phone is lost (best effort:
    // the home goes either way).
    if (transportOf(home.transport) == ConnectionTransport.homeAssistant) {
      final stored = await repo.readPassword(home.id);
      final base = haBaseUri(home.host);
      if (stored != null && isHaRefresh(stored) && base != null) {
        try {
          await revokeHaSignIn(
            base,
            stored.substring(haRefreshPrefix.length),
          ).timeout(const Duration(seconds: 5));
        } catch (_) {}
      }
    }
    await repo.delete(home.id);
    // Its broker connection closes now, not when the app restarts.
    ref.invalidate(mqttManagerProvider(home.id));
    await store.forget(home.id);
    await ref.read(haZ2mSeenProvider.notifier).remove(home.id);
    // Its last-known values go with it.
    await ref.read(lastKnownStoreProvider).keepOnly(remaining.toSet());
    // The names it kept for its switches. No live copy can write them back:
    // a deleted home has no broker connection to hear names from.
    await forgetSwitchNames(ref.read(sharedPreferencesProvider), home.id);
    // Its gates on this phone (the phone's own id and name stay). Their
    // followers are closed first, so none writes them back; a write
    // already on its way is caught by a second pass once the screens are
    // gone.
    final prefs = ref.read(sharedPreferencesProvider);
    ref
      ..invalidate(homeGateGuardProvider(home.id))
      ..invalidate(gatePressClientProvider(home.id));
    Future<void> forgetGates() async {
      try {
        await forgetHomeGates(prefs, home.id);
      } catch (_) {}
    }

    await forgetGates();
    unawaited(Future<void>.delayed(const Duration(seconds: 1), forgetGates));
    // Its weather switch, town and forecast on this phone. A town picked
    // while the home was being removed is caught by a second pass, as
    // with the gates.
    Future<void> forgetWeather() async {
      try {
        await forgetHomeWeather(prefs, home.id);
      } catch (_) {}
    }

    await forgetWeather();
    ref.invalidate(weatherSettingsProvider(home.id));
    unawaited(Future<void>.delayed(const Duration(seconds: 1), forgetWeather));
    // And its hub backups (3.3): they hold its network key.
    try {
      await (await ref.read(hubBackupStoreProvider.future)).deleteHome(home.id);
    } catch (_) {}
    // And its network map (3.13.0): it holds its device names.
    try {
      await (await ref.read(networkMapStoreProvider.future)).deleteHome(home.id);
    } catch (_) {}
    await clearSharedPictures();
    ref.invalidate(networkMapProvider(home.id));
    if (!context.mounted) return;
    // The current home's screens are gone: open the next home, or setup.
    if (current) {
      context.go(Routes.start);
    } else {
      context.pop();
    }
  }
}
