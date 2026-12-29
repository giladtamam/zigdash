import 'package:flutter/material.dart';
import '../../../mqtt/endpoint.dart';
import '../../../core/theme/dashboard_accent.dart';
import '../wall_display.dart';
import '../../../core/theme/signal_colors.dart';
import '../../../core/theme/signal_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/l10n/l10n_ext.dart';
import '../../../core/update/update_banner.dart';
import '../../../core/utils/window_class.dart';
import '../../settings/screens/settings_screen.dart' show homeStatusLabel;
import '../../../core/review/review_prompt_trigger.dart';
import '../../history/history_sync.dart';
import '../../../core/router/last_dashboard_store.dart';
import '../../../core/router/routes.dart';
import '../../../core/utils/material_icon.dart';
import '../../../data/database/database.dart';
import '../../../data/repositories/backup_files.dart';
import '../../../data/repositories/backup_service.dart';
import '../../../data/repositories/connection_repo.dart';
import '../../../data/repositories/dashboard_repo.dart';
import '../../../mqtt/mqtt_status.dart';
import '../../../mqtt/providers/mqtt_manager_provider.dart';
import '../../devices/device_registry.dart';
import '../../devices/devices_providers.dart';
import '../../devices/screens/pairing_screen.dart' show openPairingScreen;
import '../../home/home_shell.dart';
import '../edit_mode.dart';
import '../../onboarding/demo_banner.dart';
import '../../onboarding/demo_service.dart' show isDemoConnection;
import '../../panels/widgets/panel_grid.dart';
import '../../ha_import/ha_import_offer.dart';
import '../widgets/analytics_consent_card.dart';
import '../../kiosk/kiosk.dart';
import '../../kiosk/wall_display_sheet.dart';
import '../widgets/export_dialog.dart';
import '../../../alerts/alerts_paused_banner.dart';
import '../../../engine/automations_paused_chip.dart';
import '../widgets/history_on_card.dart';
import '../../../remote/plan_payment_card.dart';
import '../../pro/pro.dart' show proFlavor;
import '../../pro/pro_trial_card.dart';
import '../widgets/poll_card.dart';
import '../../../remote/remote_door.dart';
import '../widgets/connection_status_banner.dart';
import '../widgets/top_bar_menu.dart';
import '../../weather/weather_card.dart';

/// Per-connection dashboards screen. Shows a TabBar of all dashboards
/// under [connectionId] and renders the selected dashboard's [PanelGrid].
class DashboardsScreen extends ConsumerWidget {
  const DashboardsScreen({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectionAsync = ref.watch(connectionByIdProvider(connectionId));
    final dashboardsAsync = ref.watch(
      dashboardsForConnectionProvider(connectionId),
    );
    final connectionStatus =
        ref.watch(connectionStatusProvider(connectionId)).valueOrNull ??
        MqttStatus.connecting;

    // Link tiles to devices and follow renames while this home is open.
    final base = ref.watch(homeBaseTopicProvider(connectionId));
    if (base != null) {
      ref.watch(
        homeDeviceSyncProvider((connectionId: connectionId, base: base)),
      );
    }

    // The name it has stays while the home is read again.
    final connectionName = connectionAsync.hasValue
        ? (connectionAsync.valueOrNull?.name ?? 'Connection')
        : '…';

    return dashboardsAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: HomeTitle(connectionId: connectionId)),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: HomeTitle(connectionId: connectionId)),
        body: Center(child: Text(context.l10n.dashLoadFailed(e.toString()))),
      ),
      data: (dashboards) {
        if (dashboards.isEmpty) {
          return Scaffold(
            appBar: AppBar(
              title: HomeTitle(connectionId: connectionId),
              actions: [
                RemoteDoor(connectionId: connectionId),
                const SettingsAction(),
                _DashboardMenu(connectionId: connectionId),
              ],
            ),
            body: Column(
              children: [
                ConnectionStatusBanner(
                  status: connectionStatus,
                  onReconnect: () => _reconnectNow(context, ref, connectionId),
                  onSettings: () =>
                      context.push('/connections/$connectionId/edit'),
                  onGetHelp: () => context.push(
                    Routes.getHelpFrom(
                      HelpFrom.homeUnreachable.name,
                      home: connectionId,
                    ),
                  ),
                ),
                AnalyticsConsentCard(connectionId: connectionId),
                const Expanded(child: _EmptyState()),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () =>
                  context.push('/connections/$connectionId/dashboards/form'),
              icon: const Icon(Icons.add),
              label: Text(context.l10n.dashAddDashboard),
            ),
          );
        }
        return _DashboardsTabbed(
          connectionId: connectionId,
          connectionName: connectionName,
          dashboards: dashboards,
          connectionStatus: connectionStatus,
        );
      },
    );
  }
}

class _DashboardsTabbed extends ConsumerWidget {
  const _DashboardsTabbed({
    required this.connectionId,
    required this.connectionName,
    required this.dashboards,
    required this.connectionStatus,
  });

  final String connectionId;
  final String connectionName;
  final List<Dashboard> dashboards;
  final MqttStatus connectionStatus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Reopen the dashboard last used in this home.
    final store = ref.read(lastDashboardStoreProvider);
    final last = store.lastDashboardOf(connectionId);
    final initial = dashboards.indexWhere((d) => d.id == last);
    return DefaultTabController(
      length: dashboards.length,
      initialIndex: initial < 0 ? 0 : initial,
      child: Builder(
        builder: (tabCtx) {
          final l10n = context.l10n;
          final editingId = ref.watch(editModeProvider);
          final editing = dashboards
              .where((d) => d.id == editingId)
              .firstOrNull;
          final edit = ref.read(editModeProvider.notifier);
          Dashboard current() =>
              dashboards[DefaultTabController.of(tabCtx).index];
          final wide = WindowClass.of(context).hasRail;
          // The demo has no broker and stays quiet about it (demo_home.dart).
          final demo = isDemoConnection(
            ref.watch(connectionByIdProvider(connectionId)).valueOrNull?.host,
          );
          final chromeHidden = ref.watch(wallChromeHiddenProvider);
          // Kiosk (kiosk-2.6.md): a title to long-press, tabs, tiles; no more.
          final kiosk = ref.watch(kioskProvider).on;
          return AnimatedBuilder(
            animation: DefaultTabController.of(tabCtx),
            builder: (_, child) => WallDisplayScope(
              dashboardId: current().id,
              active: editing == null,
              child: child!,
            ),
            child: PopScope(
              // System back leaves Edit mode first.
              canPop: editing == null && !kiosk,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop && editing != null) edit.exit();
              },
              child: Scaffold(
                appBar: chromeHidden && editing == null
                    ? null
                    : editing != null
                    ? AppBar(
                        automaticallyImplyLeading: false,
                        title: Text(l10n.editEditing),
                        actions: [
                          // With a rail there is no bottom bar: add from here.
                          if (wide) ...[
                            TextButton.icon(
                              icon: const Icon(Icons.add),
                              label: Text(l10n.dashAddTile),
                              onPressed: () => tabCtx.push(
                                '/connections/$connectionId/dashboards/'
                                '${editing.id}/add',
                              ),
                            ),
                            TextButton.icon(
                              icon: const Icon(Icons.segment),
                              label: Text(l10n.editAddSection),
                              onPressed: () =>
                                  addSection(tabCtx, ref, editing.id),
                            ),
                          ],
                          TextButton.icon(
                            icon: const Icon(Icons.tune),
                            label: Text(l10n.editDashboard),
                            onPressed: () => tabCtx.push(
                              '/connections/$connectionId/dashboards/'
                              '${editing.id}/edit',
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: FilledButton(
                              onPressed: edit.exit,
                              child: Text(l10n.editDone),
                            ),
                          ),
                        ],
                      )
                    : AppBar(
                        title: kiosk
                            ? Semantics(
                                onLongPressHint: l10n.a11yKioskLeave,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onLongPress: () => leaveKiosk(tabCtx, ref),
                                  child: Text(
                                    connectionName,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                            : HomeTitle(connectionId: connectionId),
                        // The design's 8 dp end gutter: ⋯ and its lifted ×
                        // clear the screen's edge.
                        actionsPadding: const EdgeInsetsDirectional.only(
                          end: 8,
                        ),
                        actions: kiosk
                            ? const []
                            : [
                                if (wide && !demo)
                                  _StatusChip(
                                    status: connectionStatus,
                                    endpoint: ref
                                        .watch(
                                          connectionEndpointProvider(
                                            connectionId,
                                          ),
                                        )
                                        .valueOrNull,
                                  ),
                                // 3.9 (add-menu-device-pages.md §1–2): the
                                // pencil and the gear moved into ⋯.
                                RemoteDoor(connectionId: connectionId),
                                _AddMenu(
                                  connectionId: connectionId,
                                  current: current,
                                  demo: demo,
                                ),
                                _MoreMenu(
                                  connectionId: connectionId,
                                  current: current,
                                ),
                              ],
                        bottom: dashboards.length < 2 || editing != null
                            ? null
                            : wide
                            ? _DashboardChips(
                                dashboards: dashboards,
                                onPick: (i) => store
                                    .rememberDashboard(
                                      connectionId,
                                      dashboards[i].id,
                                    )
                                    .ignore(),
                              )
                            : TabBar(
                                isScrollable: dashboards.length > 3,
                                onTap: (i) => store
                                    .rememberDashboard(
                                      connectionId,
                                      dashboards[i].id,
                                    )
                                    .ignore(),
                                tabs: dashboards.map((d) {
                                  return Tab(
                                    icon: Icon(materialIcon(d.iconCodepoint)),
                                    text: d.name,
                                  );
                                }).toList(),
                              ),
                      ),
                body: Column(
                  children: [
                    // Pinned above the tab content (weather-card.md, "Where it
                    // shows"); in kiosk too, never while editing or in the
                    // demo home.
                    if (editing == null && !demo)
                      WeatherCard(connectionId: connectionId),
                    ReviewPromptTrigger(connectionId: connectionId),
                    HistorySync(connectionId: connectionId),
                    RememberHome(connectionId: connectionId),
                    DemoBanner(connectionId: connectionId),
                    if (!kiosk) ...[
                      const UpdateBanner(),
                      // Plus (Play build): the Home's payment didn't go
                      // through. Nothing for anyone else.
                      PlanPaymentCard(connectionId: connectionId),
                      HaImportOfferCard(connectionId: connectionId),
                      AnalyticsConsentCard(connectionId: connectionId),
                      // 3.6: Turn on History first; the next one-time card
                      // waits for its answer (cards never stack).
                      HistoryOnCard(connectionId: connectionId),
                      // 3.6: the 14-day Pro trial's card (it also starts
                      // the trial when History first records).
                      ProTrialCard(connectionId: connectionId),
                      // On Play the poll's slot stays empty (the Chat
                      // early-access card had it, 3.5.4–3.8.8); the poll
                      // stays in Settings.
                      if (historyOnPending(ref, connectionId) ||
                          proTrialCardFor(ref, connectionId) != null ||
                          proFlavor == 'play')
                        const SizedBox.shrink()
                      else
                        PollCard(connectionId: connectionId),
                    ],
                    AlertsPausedBanner(connectionId: connectionId),
                    AutomationsPausedBanner(connectionId: connectionId),
                    ConnectionStatusBanner(
                      status: connectionStatus,
                      onReconnect: () =>
                          _reconnectNow(tabCtx, ref, connectionId),
                      onSettings: () =>
                          tabCtx.push('/connections/$connectionId/edit'),
                      onGetHelp: () => tabCtx.push(
                        Routes.getHelpFrom(
                          HelpFrom.homeUnreachable.name,
                          home: connectionId,
                        ),
                      ),
                    ),
                    Expanded(
                      child: TabBarView(
                        // Edit mode works on one dashboard: no swiping away.
                        physics: editing != null
                            ? const NeverScrollableScrollPhysics()
                            : null,
                        children: dashboards.map((d) {
                          // The dashboard's colour is an accent only (Signal).
                          final base = Theme.of(tabCtx);
                          final dashboardTheme = base.copyWith(
                            extensions: [
                              ...base.extensions.values,
                              DashboardAccent.fromSeed(
                                d.colorSeed,
                                base.brightness,
                              ),
                            ],
                          );
                          return Theme(
                            data: dashboardTheme,
                            child: PanelGrid(
                              connectionId: connectionId,
                              dashboard: d,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
                // In Edit mode the bottom bar offers Add tile and Add section.
                floatingActionButton: editing != null || chromeHidden || kiosk
                    ? null
                    : FloatingActionButton.extended(
                        onPressed: () => tabCtx.push(
                          '/connections/$connectionId/dashboards/'
                          '${current().id}/add',
                        ),
                        icon: const Icon(Icons.add),
                        label: Text(l10n.dashAddTile),
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Dashboard switching with a rail: a chip per dashboard under the header.
class _DashboardChips extends StatelessWidget implements PreferredSizeWidget {
  const _DashboardChips({required this.dashboards, required this.onPick});

  final List<Dashboard> dashboards;
  final ValueChanged<int> onPick;

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              for (final (i, d) in dashboards.indexed)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    avatar: controller.index == i
                        ? null
                        : Icon(materialIcon(d.iconCodepoint), size: 18),
                    label: Text(d.name),
                    selected: controller.index == i,
                    onSelected: (_) {
                      controller.animateTo(i);
                      onPick(i);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The connection state at the end of a wide header.
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status, this.endpoint});

  final MqttStatus status;
  final MqttEndpoint? endpoint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ok = status == MqttStatus.connected;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ok
                  ? SignalColors.of(context).onHealthy
                  : theme.colorScheme.error,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            homeStatusLabel(status, context.l10n, endpoint: endpoint),
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _reconnectNow(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
) async {
  final failureMessage = context.l10n.connectionFailed;
  try {
    final manager = await ref.read(mqttManagerProvider(connectionId).future);
    manager.reconnectNow();
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(failureMessage)));
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.grid_view_rounded,
              size: 64,
              color: theme.colorScheme.primary.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 24),
            Text(
              context.l10n.dashEmpty,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The Custom MQTT tile type list, opened from Add tile. The chosen type's
/// form replaces Add tile, so saving returns to the dashboard.
Future<void> openCustomTilePicker(
  BuildContext context, {
  required String connectionId,
  required String dashboardId,
}) async {
  final type = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (sheetCtx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                sheetCtx.l10n.panelPickerTitle,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                sheetCtx.l10n.panelPickerSectionControl,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.toggle_on),
              title: Text(sheetCtx.l10n.panelPickerToggleTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerToggleSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'toggle'),
            ),
            ListTile(
              leading: const Icon(Icons.tune),
              title: Text(sheetCtx.l10n.panelPickerSliderBrightnessTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerSliderBrightnessSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'slider'),
            ),
            ListTile(
              leading: const Icon(Icons.blinds),
              title: Text(sheetCtx.l10n.panelPickerSliderPositionTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerSliderPositionSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'slider:position'),
            ),
            ListTile(
              leading: const Icon(Icons.blinds_closed),
              title: Text(sheetCtx.l10n.panelPickerCoverTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerCoverSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'cover'),
            ),
            ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(sheetCtx.l10n.panelPickerScheduleTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerScheduleSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'schedule'),
            ),
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: Text(sheetCtx.l10n.panelPickerAutoCloseTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerAutoCloseSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'autoClose'),
            ),
            ListTile(
              leading: const Icon(Icons.view_week),
              title: Text(sheetCtx.l10n.panelPickerMultiStateTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerMultiStateSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'multiState'),
            ),
            ListTile(
              leading: const Icon(Icons.arrow_drop_down_circle_outlined),
              title: Text(sheetCtx.l10n.panelPickerComboTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerComboSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'combo'),
            ),
            ListTile(
              leading: const Icon(Icons.radio_button_checked),
              title: Text(sheetCtx.l10n.panelPickerRadioTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerRadioSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'radio'),
            ),
            ListTile(
              leading: const Icon(Icons.send),
              title: Text(sheetCtx.l10n.panelPickerButtonTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerButtonSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'button'),
            ),
            ListTile(
              leading: const Icon(Icons.keyboard),
              title: Text(sheetCtx.l10n.panelPickerTextInputTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerTextInputSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'textInput'),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                sheetCtx.l10n.panelPickerSectionState,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            ListTile(
              leading: Icon(
                Icons.circle,
                color: SignalColors.of(sheetCtx).onHealthy,
              ),
              title: Text(sheetCtx.l10n.panelPickerLedTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerLedSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'led'),
            ),
            ListTile(
              leading: const Icon(Icons.cloud_done),
              title: Text(sheetCtx.l10n.panelPickerNodeStatusTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerNodeStatusSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'nodeStatus'),
            ),
            ListTile(
              leading: const Icon(Icons.battery_5_bar),
              title: Text(sheetCtx.l10n.panelPickerProgressTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerProgressSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'progress'),
            ),
            ListTile(
              leading: const Icon(Icons.notes),
              title: Text(sheetCtx.l10n.panelPickerTextLogTitle),
              subtitle: Text(sheetCtx.l10n.panelPickerTextLogSubtitle),
              onTap: () => Navigator.pop(sheetCtx, 'textLog'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
  if (type != null && context.mounted) {
    // Tokens like "slider:position" carry an additional preset hint; split here.
    final parts = type.split(':');
    final t = parts.first;
    final preset = parts.length > 1 ? '&preset=${parts[1]}' : '';
    context.pushReplacement(
      '/connections/$connectionId/dashboards/$dashboardId/panels/new?type=$t$preset',
    );
  }
}

/// The ⊕ Add menu (3.9, add-menu-device-pages.md §1): new things for this
/// home. Add tile stays the dashboard's own button: it adds to the
/// dashboard on screen.
class _AddMenu extends ConsumerWidget {
  const _AddMenu({
    required this.connectionId,
    required this.current,
    required this.demo,
  });

  final String connectionId;

  /// The dashboard on screen: where Add device's Add to dashboard adds.
  final Dashboard Function() current;

  /// The demo home (demo_home.dart): nothing to share.
  final bool demo;

  void _picked(BuildContext context, WidgetRef ref, AddMenuItem item) {
    ref.read(analyticsProvider).track(AddMenuEvent(item));
    switch (item) {
      case AddMenuItem.device:
        openPairingScreen(context, connectionId, dashboardId: current().id);
      case AddMenuItem.scene:
        // Above the Dashboards tab: Back comes here.
        context.push('/connections/$connectionId/scenes/new');
      case AddMenuItem.automation:
        // The Automations tab decides, once it knows the Engine's state.
        context.go(Routes.homeAutomationsNew(connectionId));
      case AddMenuItem.dashboard:
        context.push('/connections/$connectionId/dashboards/form');
      case AddMenuItem.shareHome:
        context.push(Routes.homeShare(connectionId));
      case AddMenuItem.addHome:
        context.push(Routes.setup);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return TopBarMenuButton<AddMenuItem>(
      key: const Key('add-menu'),
      menuKey: const Key('add-menu-card'),
      amber: true,
      icon: Symbols.add,
      tooltip: l10n.topBarAdd,
      onSelected: (item) => _picked(context, ref, item),
      rows: [
        TopBarMenuRow(
          key: const Key('add-menu-device'),
          value: AddMenuItem.device,
          label: l10n.devicesAddButton,
          icon: Symbols.devicesOther,
        ),
        TopBarMenuRow(
          key: const Key('add-menu-scene'),
          value: AddMenuItem.scene,
          label: l10n.addMenuScene,
          icon: Symbols.autoAwesome,
        ),
        TopBarMenuRow(
          key: const Key('add-menu-automation'),
          value: AddMenuItem.automation,
          label: l10n.addMenuAutomation,
          icon: Symbols.bolt,
        ),
        TopBarMenuRow(
          key: const Key('add-menu-dashboard'),
          value: AddMenuItem.dashboard,
          label: l10n.dashAddDashboard,
          icon: Symbols.dashboard,
        ),
        // The demo has no broker login to share.
        if (!demo)
          TopBarMenuRow(
            key: const Key('add-menu-share'),
            value: AddMenuItem.shareHome,
            label: l10n.addMenuShareHome,
            icon: Symbols.share,
          ),
        TopBarMenuRow(
          key: const Key('add-menu-home'),
          value: AddMenuItem.addHome,
          label: l10n.homeAdd,
          icon: Symbols.addHome,
        ),
      ],
    );
  }
}

/// The ⋯ menu (3.9, §2): the dashboard on screen and this home's
/// dashboards, and Settings.
class _MoreMenu extends ConsumerWidget {
  const _MoreMenu({required this.connectionId, required this.current});

  final String connectionId;

  /// The dashboard on screen.
  final Dashboard Function() current;

  void _picked(BuildContext context, WidgetRef ref, MoreMenuItem item) {
    final analytics = ref.read(analyticsProvider)..track(MoreMenuEvent(item));
    switch (item) {
      case MoreMenuItem.edit:
        // A locked dashboard opens its form, where the lock switch is.
        final d = current();
        if (d.locked) {
          context.push('/connections/$connectionId/dashboards/${d.id}/edit');
        } else {
          ref.read(editModeProvider.notifier).enter(d.id);
        }
      case MoreMenuItem.wall:
        showWallDisplaySheet(context, connectionId, current());
      case MoreMenuItem.exportImport:
        _exportOrImport(context, ref, connectionId);
      case MoreMenuItem.settings:
        analytics.track(const SettingsOpened(SettingsFrom.more));
        context.push(Routes.settings);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return TopBarMenuButton<MoreMenuItem>(
      key: const Key('more-menu'),
      menuKey: const Key('more-menu-card'),
      icon: Symbols.moreVert,
      tooltip: l10n.topBarManage,
      onSelected: (item) => _picked(context, ref, item),
      rows: [
        TopBarMenuRow(
          key: const Key('more-menu-edit'),
          value: MoreMenuItem.edit,
          label: l10n.dashEditDashboard,
          icon: Symbols.edit,
        ),
        TopBarMenuRow(
          key: const Key('more-menu-wall'),
          value: MoreMenuItem.wall,
          label: l10n.dashWallDisplay,
          icon: Symbols.tv,
        ),
        TopBarMenuRow(
          key: const Key('more-menu-export-import'),
          value: MoreMenuItem.exportImport,
          label: l10n.moreMenuExportImport,
          icon: Symbols.swapVert,
        ),
        TopBarMenuRow(
          key: const Key('more-menu-settings'),
          value: MoreMenuItem.settings,
          label: l10n.navSettings,
          icon: Symbols.settings,
        ),
      ],
    );
  }
}

/// Export and import (⋯): today's two, as a choice.
Future<void> _exportOrImport(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
) async {
  final l10n = context.l10n;
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.file_upload_outlined),
            title: Text(l10n.dashExportMenu),
            onTap: () => Navigator.pop(ctx, 'export'),
          ),
          ListTile(
            leading: const Icon(Icons.file_download_outlined),
            title: Text(l10n.dashImportMenu),
            onTap: () => Navigator.pop(ctx, 'import'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  switch (choice) {
    case 'export':
      await showExportDashboardsDialog(context, ref, connectionId);
    case 'import':
      await _importDashboards(context, ref, connectionId);
  }
}

/// The empty home's overflow menu: Add dashboard, Add a home, and the JSON
/// export and import of this home's dashboards (backup, copy to another
/// phone). With dashboards, ⊕ and ⋯ have these.
class _DashboardMenu extends ConsumerWidget {
  const _DashboardMenu({required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // With one home the header has no switcher: "Add a home" lives here.
    final homes = ref.watch(connectionsStreamProvider).valueOrNull?.length ?? 0;
    return PopupMenuButton<String>(
      onSelected: (v) {
        switch (v) {
          case 'addDashboard':
            context.push('/connections/$connectionId/dashboards/form');
          case 'addHome':
            context.push(Routes.setup);
          case 'export':
            showExportDashboardsDialog(context, ref, connectionId);
          case 'import':
            _importDashboards(context, ref, connectionId);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'addDashboard',
          child: Text(l10n.dashAddDashboard),
        ),
        if (homes < 2)
          PopupMenuItem(value: 'addHome', child: Text(l10n.homeAdd)),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'export', child: Text(l10n.dashExportMenu)),
        PopupMenuItem(value: 'import', child: Text(l10n.dashImportMenu)),
      ],
    );
  }
}

Future<void> _importDashboards(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
) async {
  final controller = TextEditingController();
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.dashImportTitle),
      content: TextField(
        controller: controller,
        maxLines: 8,
        decoration: InputDecoration(
          hintText: l10n.dashImportHint,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(l10n.cancel),
        ),
        // Fills the box from a saved .json backup; Import still confirms.
        TextButton.icon(
          icon: const Icon(Icons.file_open_outlined),
          label: Text(l10n.dashImportChooseFile),
          onPressed: () async {
            try {
              final text = await ref.read(backupFilesProvider).open();
              if (text != null) controller.text = text;
            } on FormatException {
              messenger.showSnackBar(
                SnackBar(content: Text(l10n.dashImportFileUnreadable)),
              );
            }
          },
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(l10n.dashImportButton),
        ),
      ],
    ),
  );
  if (confirmed != true) {
    controller.dispose();
    return;
  }
  try {
    final n = await ref
        .read(backupServiceProvider)
        .importToConnection(connectionId, controller.text);
    messenger.showSnackBar(SnackBar(content: Text(l10n.dashImportSuccess(n))));
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.dashImportFailed(e.toString()))),
    );
  } finally {
    controller.dispose();
  }
}
