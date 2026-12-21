import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/database/tables/panels.dart';
import '../../alerts/alert_editor_screen.dart';
import '../../alerts/alert_push.dart' show AlertPush;
import '../../alerts/alerts_screen.dart';
import '../../engine/automations_screen.dart';
import '../../features/chat/chat_screen.dart';
import '../../features/nfc/nfc_tags_screen.dart';
import '../../features/people/people_account_screen.dart';
import '../../features/people/people_home_screen.dart';
import '../../features/people/people_homes.dart';
import '../../features/people/people_invite_screen.dart';
import '../../features/people/people_move_screen.dart';
import '../../features/people/people_route.dart';
import '../../features/share_home/join_home_screen.dart';
import '../../features/share_home/share_home_screen.dart';
import '../../remote/pair_phone_screen.dart';
import '../../remote/remote_screen.dart';
import '../../features/ha_import/ha_import_screen.dart';
import '../../features/hub_backup/hub_backup_screen.dart';
import '../../features/connections/screens/connection_form_screen.dart';
import '../../features/guided_connect/guided_connect_screen.dart';
import '../../features/onboarding/setup/ha_connect_screen.dart';
import '../../features/onboarding/setup/ha_link.dart';
import '../../features/onboarding/setup/no_hub_screen.dart';
import '../../features/onboarding/setup/setup_screen.dart';
import '../../features/dashboards/screens/dashboard_form_screen.dart';
import '../../features/dashboards/screens/dashboards_screen.dart';
import '../../features/onboarding/onboarding_provider.dart';
import '../../features/panels/screens/panel_form_screen.dart';
import '../../features/discovery/models/device_panel_suggestion.dart';
import '../../features/discovery/screens/device_picker_screen.dart';
import '../../features/panels/screens/add_tile_screen.dart';
import '../../features/devices/screens/device_page.dart';
import '../../features/gates/gate_history_screen.dart';
import '../../features/gates/gate_page.dart';
import '../../features/devices/screens/pairing_screen.dart';
import '../../features/network_map/network_map_screen.dart';
import '../../features/home/home_shell.dart';
import '../../features/home/list_detail.dart';
import '../../features/scenes/screens/scene_form_screen.dart';
import '../../features/help/screens/help_screen.dart';
import '../../features/onboarding/setup/setup_error_guidance.dart';
import '../../features/support/assistant_panel.dart' show AssistantHandoff;
import '../../features/support/get_help_screen.dart';
import '../../shortcuts/shortcut_tile_picker.dart';
import '../analytics/analytics_events.dart'
    show HaAddressFrom, HelpFrom, NoHubFrom, RemoteFrom;
import '../../features/settings/screens/home_settings_screen.dart';
import '../../features/settings/screens/language_screen.dart';
import '../../features/settings/screens/settings_screen.dart';
import '../../features/kiosk/kiosk.dart';
import 'first_run_redirect.dart';
import 'last_dashboard_store.dart';
import 'routes.dart';

/// Maps a `?type=` query token to a [PanelType]. Tokens are the enum's
/// `.name` (the panel picker pushes `PanelType.<x>.name`), so resolve by name
/// and fall back to [PanelType.toggle] for null/unknown values. Resolving by
/// name (rather than a hand-kept switch) means new panel types are routable
/// automatically — a missing case here previously sent `autoClose` to toggle.
@visibleForTesting
PanelType parsePanelTypeToken(String? s) {
  if (s == null) return PanelType.toggle;
  try {
    return PanelType.values.byName(s);
  } on ArgumentError {
    return PanelType.toggle;
  }
}

SliderPreset? _parseSliderPreset(String? s) => switch (s) {
  'brightness' => SliderPreset.brightness,
  'position' => SliderPreset.position,
  _ => null,
};

final routerProvider = Provider<GoRouter>((ref) {
  // Read once: the app opens on the last-used home's dashboards.
  final startLocation = ref.read(lastDashboardStoreProvider).startLocation;
  final rootKey = GlobalKey<NavigatorState>();
  return GoRouter(
    navigatorKey: rootKey,
    // A new phone waiting for a gate's owner, with nothing else to open.
    initialLocation:
        ref.read(onboardingProvider).needsOnboarding &&
            ref.read(peopleHomesProvider).isEmpty &&
            ref.read(peopleHomesProvider.notifier).waiting
        ? Routes.peopleSignIn
        : startLocation,
    // First run lives in the router (not in MaterialApp's builder) so its
    // screens can navigate with context.go — an InheritedGoRouter is only
    // available below the Router.
    redirect: (context, state) =>
        firstRunRedirect(
          // A phone with only people Homes (people P15) never sets up Zigbee.
          needsSetup:
              ref.read(onboardingProvider).needsOnboarding &&
              ref.read(peopleHomesProvider).isEmpty,
          location: state.matchedLocation,
          startLocation: ref.read(lastDashboardStoreProvider).startLocation,
        ) ??
        // Kiosk (kiosk-2.6.md): nothing leaves the pinned Home's dashboards.
        kioskRedirect(
          kiosk: ref.read(kioskProvider),
          location: state.matchedLocation,
        ),
    routes: [
      // Retired carousel address; the redirect above always leaves it.
      GoRoute(path: Routes.onboarding, redirect: (_, __) => Routes.setup),
      // Remote control (3.1): another phone's QR code, opened by the camera app.
      // Share this home (3.1.7): another phone's QR code, opened by the camera app.
      GoRoute(
        path: Routes.joinHome,
        builder: (_, state) =>
            JoinHomeScreen(code: state.uri.queryParameters['c']),
      ),
      // A ZigDash connect link (ha-link.md), opened by the camera app or
      // the browser: taken in once, then on to the sign-in or setup.
      GoRoute(
        path: Routes.haLink,
        redirect: (_, state) => ref.read(haLinksProvider).route(state.uri),
      ),
      // A ZigGate invite, opened from its SMS (people P15): from
      // zigdash.app only; anything else goes to the start.
      GoRoute(
        path: Routes.peopleInvite,
        redirect: (_, state) => Routes.peopleInviteRedirect(state.uri),
        builder: (_, state) =>
            PeopleInviteScreen(token: state.pathParameters['token']!),
      ),
      GoRoute(
        path: Routes.peopleSignIn,
        builder: (_, state) => PeopleInviteScreen.signIn(state.uri),
      ),
      GoRoute(
        path: Routes.peopleHomePattern,
        builder: (_, state) =>
            PeopleHomeScreen(home: state.pathParameters['home']!),
      ),
      GoRoute(
        path: '/pair-phone',
        builder: (_, state) =>
            PairPhoneScreen(code: state.uri.queryParameters['c']),
      ),
      // First run and adding a home: outside the navigation shell.
      GoRoute(
        path: Routes.setup,
        builder: (_, __) => const SetupScreen(),
        routes: [
          GoRoute(
            path: 'manual',
            pageBuilder: (_, state) => _slideUp(
              GuidedConnectScreen(
                initialHost: state.uri.queryParameters['host'],
                initialPort: int.tryParse(
                  state.uri.queryParameters['port'] ?? '',
                ),
              ),
            ),
          ),
          GoRoute(
            path: 'no-hub',
            pageBuilder: (_, state) => _slideUp(
              NoHubScreen(
                from:
                    NoHubFrom.values
                        .asNameMap()[state.uri.queryParameters['from']] ??
                    NoHubFrom.welcome,
              ),
            ),
          ),
          GoRoute(
            path: 'home-assistant',
            pageBuilder: (_, state) => _slideUp(
              HaConnectScreen(
                initialHost: state.uri.queryParameters['host'],
                arrivedFrom: const {
                  'shared': HaAddressFrom.shared,
                  'link': HaAddressFrom.link,
                  'referrer': HaAddressFrom.referrer,
                }[state.uri.queryParameters['from']],
                again: state.uri.queryParameters['again'],
                offWifi: state.uri.queryParameters['wifi'] == 'off',
                highlightPaste: state.uri.queryParameters['paste'] == '1',
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: Routes.help,
        pageBuilder: (_, __) => _slideUp(const HelpScreen()),
      ),
      GoRoute(
        path: '/shortcuts/tile/:slot',
        pageBuilder: (_, state) => _slideUp(
          ShortcutTilePicker(
            slot: int.tryParse(state.pathParameters['slot'] ?? '') ?? 1,
          ),
        ),
      ),
      GoRoute(
        path: Routes.getHelp,
        pageBuilder: (_, state) {
          final q = state.uri.queryParameters;
          return _slideUp(
            GetHelpScreen(
              from: HelpFrom.values.asNameMap()[q['from']] ?? HelpFrom.settings,
              connectionId: q['home'],
              error: SetupErrorKind.values.asNameMap()[q['error']],
              platform: q['platform'],
              initialHandoff: state.extra is AssistantHandoff
                  ? state.extra as AssistantHandoff
                  : null,
            ),
          );
        },
      ),
      // One home at a time: Dashboards, Devices, Scenes and Automations share the bottom
      // bar; screens opened from them cover it (root navigator).
      ShellRoute(
        builder: (_, state, child) => HomeShell(
          connectionId: state.pathParameters['id']!,
          location: state.matchedLocation,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/connections/:id/dashboards',
            pageBuilder: (_, state) => NoTransitionPage(
              child: DashboardsScreen(
                connectionId: state.pathParameters['id']!,
              ),
            ),
            routes: [
              GoRoute(
                parentNavigatorKey: rootKey,
                path: 'form',
                pageBuilder: (_, state) => _slideUp(
                  DashboardFormScreen(
                    connectionId: state.pathParameters['id']!,
                  ),
                ),
              ),
              GoRoute(
                parentNavigatorKey: rootKey,
                path: ':dashboardId/edit',
                pageBuilder: (_, state) => _slideUp(
                  DashboardFormScreen(
                    connectionId: state.pathParameters['id']!,
                    dashboardId: state.pathParameters['dashboardId'],
                  ),
                ),
              ),
              GoRoute(
                parentNavigatorKey: rootKey,
                path: ':dashboardId/panels/new',
                pageBuilder: (_, state) => _slideUp(
                  PanelFormScreen(
                    connectionId: state.pathParameters['id']!,
                    dashboardId: state.pathParameters['dashboardId']!,
                    initialType: parsePanelTypeToken(
                      state.uri.queryParameters['type'],
                    ),
                    initialSliderPreset: _parseSliderPreset(
                      state.uri.queryParameters['preset'],
                    ),
                    suggestion: state.extra as PanelSuggestion?,
                  ),
                ),
              ),
              GoRoute(
                parentNavigatorKey: rootKey,
                path: ':dashboardId/add',
                pageBuilder: (_, state) {
                  final connectionId = state.pathParameters['id']!;
                  final dashboardId = state.pathParameters['dashboardId']!;
                  return _slideUp(
                    AddTileScreen(
                      connectionId: connectionId,
                      dashboardId: dashboardId,
                      onCustomTile: (context) => openCustomTilePicker(
                        context,
                        connectionId: connectionId,
                        dashboardId: dashboardId,
                      ),
                    ),
                  );
                },
              ),
              GoRoute(
                parentNavigatorKey: rootKey,
                path: ':dashboardId/discover',
                pageBuilder: (_, state) => _slideUp(
                  DevicePickerScreen(
                    connectionId: state.pathParameters['id']!,
                    dashboardId: state.pathParameters['dashboardId']!,
                  ),
                ),
              ),
              GoRoute(
                parentNavigatorKey: rootKey,
                path: ':dashboardId/panels/:panelId/edit',
                pageBuilder: (_, state) => _slideUp(
                  PanelFormScreen(
                    connectionId: state.pathParameters['id']!,
                    dashboardId: state.pathParameters['dashboardId']!,
                    panelId: state.pathParameters['panelId'],
                  ),
                ),
              ),
            ],
          ),
          GoRoute(
            path: Routes.devices,
            pageBuilder: (_, state) => NoTransitionPage(
              child: DevicesDestination(
                connectionId: state.pathParameters['id']!,
              ),
            ),
            routes: [
              // Before ':ieee', which would take it for a device.
              GoRoute(
                parentNavigatorKey: rootKey,
                path: Routes.networkMapPath,
                builder: (_, state) => NetworkMapScreen(
                  connectionId: state.pathParameters['id']!,
                ),
              ),
              GoRoute(
                parentNavigatorKey: rootKey,
                path: ':ieee',
                builder: (_, state) => DevicePage(
                  connectionId: state.pathParameters['id']!,
                  ieee: state.pathParameters['ieee']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: Routes.scenes,
            pageBuilder: (_, state) => NoTransitionPage(
              child: ScenesDestination(
                connectionId: state.pathParameters['id']!,
              ),
            ),
            routes: [
              GoRoute(
                parentNavigatorKey: rootKey,
                path: 'new',
                pageBuilder: (_, state) => _slideUp(
                  SceneFormScreen(connectionId: state.pathParameters['id']!),
                ),
              ),
              GoRoute(
                parentNavigatorKey: rootKey,
                path: ':sceneId/edit',
                pageBuilder: (_, state) => _slideUp(
                  SceneFormScreen(
                    connectionId: state.pathParameters['id']!,
                    sceneId: state.pathParameters['sceneId'],
                  ),
                ),
              ),
            ],
          ),
          GoRoute(
            path: Routes.automations,
            pageBuilder: (_, state) => NoTransitionPage(
              child: AutomationsScreen(
                connectionId: state.pathParameters['id']!,
                startNew: state.uri.queryParameters['new'] == '1',
              ),
            ),
          ),
        ],
      ),
      GoRoute(path: Routes.start, builder: (_, __) => const HomeStartScreen()),
      GoRoute(path: Routes.dashboards, redirect: (_, __) => Routes.start),
      // Homes are managed in Settings from 1.13; the old list's address
      // opens it. The connection form keeps its addresses.
      GoRoute(
        path: Routes.connections,
        redirect: (_, state) =>
            state.uri.path == Routes.connections ? Routes.settings : null,
        routes: [
          GoRoute(
            path: 'form',
            pageBuilder: (_, __) => _slideUp(const ConnectionFormScreen()),
          ),
          GoRoute(
            path: ':id/edit',
            pageBuilder: (_, state) => _slideUp(
              ConnectionFormScreen(connectionId: state.pathParameters['id']),
            ),
          ),
          // A gate's page, above the home's bottom bar (opened with push
          // from its tile; kioskRedirect keeps a kiosk out).
          GoRoute(
            path: ':id/gates/:ieee',
            builder: (_, state) => GatePage(
              connectionId: state.pathParameters['id']!,
              ieee: state.pathParameters['ieee']!,
            ),
          ),
          // Its history: a route of its own, not a child, so a push from
          // the page stacks one page on it (and a notice tap pushes both).
          GoRoute(
            path: ':id/gates/:ieee/history',
            builder: (_, state) => GateHistoryScreen(
              connectionId: state.pathParameters['id']!,
              ieee: state.pathParameters['ieee']!,
              // People's presses only (people P19): a filter, not a route.
              peopleOnly: state.uri.queryParameters['people'] == '1',
            ),
          ),
          peopleMoveRoute,
          // People for a Home (3.14.3): from the gate page's People row and
          // from People notifications; the page decides once what to show
          // (kioskRedirect keeps a kiosk out).
          GoRoute(
            path: ':id/people',
            builder: (_, state) =>
                PeopleRoutePage(connectionId: state.pathParameters['id']!),
          ),
          // Add device (3.9): above the home's bottom bar.
          GoRoute(
            path: ':id/pair',
            pageBuilder: (_, state) => _slideUp(
              PairingScreen(
                connectionId: state.pathParameters['id']!,
                dashboardId: state.uri.queryParameters['dashboard'],
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: Routes.settings,
        pageBuilder: (_, __) => _slideUp(const SettingsScreen()),
        routes: [
          GoRoute(path: 'language', builder: (_, __) => const LanguageScreen()),
          GoRoute(path: 'gate-access', builder: (_, __) => const PeopleAccountScreen()),
          GoRoute(
            path: 'home/:id',
            builder: (_, state) =>
                HomeSettingsScreen(connectionId: state.pathParameters['id']!),
            routes: [
              GoRoute(
                path: 'hub-backup',
                builder: (_, state) =>
                    HubBackupScreen(connectionId: state.pathParameters['id']!),
              ),
              GoRoute(
                path: 'ha-import',
                builder: (_, state) =>
                    HaImportScreen(connectionId: state.pathParameters['id']!),
              ),
              GoRoute(
                path: 'chat',
                builder: (_, state) =>
                    ChatScreen(connectionId: state.pathParameters['id']!),
              ),
              GoRoute(
                path: 'nfc-tags',
                builder: (_, state) =>
                    NfcTagsScreen(connectionId: state.pathParameters['id']!),
              ),
              GoRoute(
                path: 'remote',
                builder: (_, state) => RemoteScreen(
                  // A new page for each home: a "yes" to Start over
                  // never carries from one home to another.
                  key: ValueKey('remote-${state.pathParameters['id']}'),
                  connectionId: state.pathParameters['id']!,
                  from: RemoteFrom.values.asNameMap()[
                          state.uri.queryParameters['from']] ??
                      RemoteFrom.settings,
                ),
              ),
              GoRoute(
                path: 'share',
                builder: (_, state) =>
                    ShareHomeScreen(connectionId: state.pathParameters['id']!),
              ),
              // Automations were here before they became a tab (3.1.1).
              GoRoute(
                path: 'automations',
                redirect: (_, state) =>
                    Routes.homeAutomations(state.pathParameters['id']!),
              ),
              GoRoute(
                path: 'alerts',
                // No pushes on this phone (iPhone): a link lands on the home.
                redirect: (_, state) => AlertPush.available
                    ? null
                    : Routes.settingsHome(state.pathParameters['id']!),
                builder: (_, state) => AlertsScreen(
                  connectionId: state.pathParameters['id']!,
                  kind: state.uri.queryParameters['kind'],
                  ieee: state.uri.queryParameters['ieee'],
                ),
                routes: [
                  GoRoute(
                    path: ':alertId',
                    builder: (_, state) => AlertEditorScreen(
                      connectionId: state.pathParameters['id']!,
                      alertId: state.pathParameters['alertId']!,
                      kind: state.uri.queryParameters['kind'],
                      ieee: state.uri.queryParameters['ieee'],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

/// A pending ownership move (people P19), under /connections: only from its
/// notification, which pushes the move as `extra`. The address alone (a
/// `zigdash://` link any page can open) goes to the Home's start.
final peopleMoveRoute = GoRoute(
  path: ':id/people/move',
  redirect: (_, state) => PeopleMove.of(state.extra) == null
      ? Routes.homeDashboards(state.pathParameters['id']!)
      : null,
  builder: (_, state) {
    final move = PeopleMove.of(state.extra)!;
    return PeopleMoveScreen(
      connectionId: state.pathParameters['id']!,
      kind: move.kind,
      masked: move.masked,
      effective: move.effective,
    );
  },
);

Page<dynamic> _slideUp(Widget child) => CustomTransitionPage(
  child: child,
  transitionsBuilder: (context, animation, secondaryAnimation, child) =>
      SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.05),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
        child: FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
);
