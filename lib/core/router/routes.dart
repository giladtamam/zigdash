import '../analytics/analytics_events.dart' show HaAddressFrom, RemoteFrom;

class Routes {
  Routes._();

  static const onboarding = '/onboarding';
  static const connections = '/connections';
  static const connectionForm = '/connections/form';
  // Setup and its manual entry sit outside the navigation shell.
  static const setup = '/setup';
  static const guidedConnect = '/setup/manual';

  /// Manual entry with the host and port filled in (a hub the scan found).
  static String guidedConnectTo(String host, int port) => Uri(
    path: guidedConnect,
    queryParameters: {'host': host, 'port': '$port'},
  ).toString();

  /// Connecting through Home Assistant (docs/design/ha-route.md), with
  /// the address filled in when the scan saw Home Assistant.
  /// "Nothing yet": what to get when no hub runs Zigbee2MQTT (3.4), with
  /// where it was opened from (a `NoHubFrom` name).
  static const setupNoHub = '/setup/no-hub';
  static String setupNoHubFrom(String from) =>
      Uri(path: setupNoHub, queryParameters: {'from': from}).toString();

  static const haConnect = '/setup/home-assistant';
  static String haConnectAt(String? host) => host == null
      ? haConnect
      : Uri(path: haConnect, queryParameters: {'host': host}).toString();

  /// Back from the Home Assistant app after ZigDash was closed meanwhile
  /// (3.6): the address screen, with Paste pointed out.
  static final haConnectBackFromApp = Uri(
    path: haConnect,
    queryParameters: {'paste': '1'},
  ).toString();

  /// The Home Assistant sign-in opened by text shared to ZigDash from
  /// another app (ha-share-paste.md), with the address it held, or with
  /// none when it held no address.
  static String haConnectShared(String? host) =>
      haConnectFrom(host, HaAddressFrom.shared);

  /// The Home Assistant sign-in with an address handed to ZigDash: shared
  /// from another app, or brought by a ZigDash connect link (ha-link.md).
  static String haConnectFrom(String? host, HaAddressFrom from) => Uri(
    path: haConnect,
    queryParameters: {'host': ?host, 'from': from.name},
  ).toString();

  /// A ZigDash connect link, `https://zigdash.app/c#ha=…` (ha-link.md).
  static const haLink = '/c';

  /// Connecting through Home Assistant from the no-Wi-Fi screen (3.1.9):
  /// no network to look on, so the address (a remote one) is typed.
  static final haConnectOffWifi = Uri(
    path: haConnect,
    queryParameters: {'wifi': 'off'},
  ).toString();

  /// Signing in again for a home that connects through Home Assistant
  /// (2.10.1): a new phone, or a token the user removed.
  static String haConnectAgain(String connectionId, String host) => Uri(
    path: haConnect,
    queryParameters: {'again': connectionId, 'host': host},
  ).toString();
  static const connectionEdit = '/connections/:id/edit';
  static const dashboards = '/dashboards';
  static const settings = '/settings';
  static const settingsLanguage = '/settings/language';

  /// Settings › Gate access (people P15): this phone's sign-in as a person.
  static const settingsGateAccess = '/settings/gate-access';
  static String settingsHome(String connectionId) =>
      '/settings/home/$connectionId';

  /// Remote control, saying how it was reached: the dashboard's door
  /// (3.4.4), People (3.14.3), else Settings.
  static String homeRemote(String connectionId, {RemoteFrom from = RemoteFrom.settings}) =>
      '/settings/home/$connectionId/remote${from == RemoteFrom.settings ? '' : '?from=${from.name}'}';

  /// People for a home (3.14.3): from the gate page's People row and from
  /// People notifications; the page decides what to show.
  static String homePeople(String connectionId) =>
      '/connections/$connectionId/people';

  /// The Automations tab (3.1.1): the fourth destination of a home.
  static String homeAutomations(String connectionId) =>
      '/connections/$connectionId/automations';

  /// The Automations tab starting a new automation (3.9, ⊕ Add automation):
  /// the screen takes the flag once it knows the Engine's state.
  static String homeAutomationsNew(String connectionId) =>
      '/connections/$connectionId/automations?new=1';

  /// Joining a home another phone shared (3.1.7): zigdash://home/join?c=…
  static const joinHome = '/join';

  /// A ZigGate invite (people P15): `https://zigdash.app/i/<token>`.
  static const peopleInvitePrefix = '/i/';
  static const peopleInvite = '$peopleInvitePrefix:token';

  /// Signing in without an invite: a person who has a gate already, on a new
  /// phone or after signing out.
  static const peopleSignIn = '/gate-sign-in';

  /// The same from Settings › Gate access while signed out (people-polish.md,
  /// D1 (a)): on a phone with a hub, it goes back to Settings once signed in.
  static const peopleSignInBack = '$peopleSignIn?back=1';

  /// Whether [uri] may open an invite: a link from `https://zigdash.app`,
  /// or the app going there itself (no scheme, no host). Any other host or
  /// scheme, `zigdash://` from outside included, opens nothing.
  static bool isPeopleInviteLink(Uri uri) =>
      (uri.scheme == 'https' && uri.host == 'zigdash.app' && !uri.hasPort) ||
      (uri.scheme.isEmpty && uri.host.isEmpty);

  /// The invite route's redirect: none for an invite link, else the start.
  static String? peopleInviteRedirect(Uri uri) =>
      isPeopleInviteLink(uri) ? null : start;

  /// An invite token as the verifier mints it (its `TOKEN_RE`).
  static final peopleInviteToken = RegExp(r'^[A-Za-z0-9_-]{22}$');

  /// The invite for Google Play's install referrer `zigdash_invite=<token>`
  /// (people P16c), or null for anything else.
  static String? peopleInviteFromReferrer(String referrer) {
    for (final pair in referrer.split('&')) {
      if (!pair.startsWith('zigdash_invite=')) continue;
      final token = pair.substring('zigdash_invite='.length);
      return peopleInviteToken.hasMatch(token)
          ? '$peopleInvitePrefix$token'
          : null;
    }
    return null;
  }

  /// A Home this person opens gates in (people P15): only its gates.
  static const peopleHomePattern = '/people/:home';
  static String peopleHome(String home) =>
      '/people/${Uri.encodeComponent(home)}';

  /// Share this home with another phone at home (3.1.7).
  static String homeShare(String connectionId) =>
      '/settings/home/$connectionId/share';

  /// ZigDash Chat (3.7.0, chat-linking.md §3).
  static String homeChat(String connectionId) =>
      '/settings/home/$connectionId/chat';
  static String homeNfcTags(String connectionId) =>
      '/settings/home/$connectionId/nfc-tags';
  static String homeAlerts(String connectionId) =>
      '/settings/home/$connectionId/alerts';

  /// The Alerts screen from a device's Notify me… on a Home without alerts:
  /// once this phone sets them up, it opens that device's alert.
  static String homeAlertsFor(String connectionId, String kind, String ieee) =>
      '/settings/home/$connectionId/alerts?kind=$kind&ieee=${Uri.encodeQueryComponent(ieee)}';

  /// Copies of Zigbee2MQTT's data folder (docs/design/hub-backup.md).
  static String homeHubBackup(String connectionId) =>
      '/settings/home/$connectionId/hub-backup';

  /// Importing names and rooms from Home Assistant (docs/design/ha-import.md).
  static String homeHaImport(String connectionId) =>
      '/settings/home/$connectionId/ha-import';
  static String homeAlertEdit(String connectionId, String alertId) =>
      '/settings/home/$connectionId/alerts/$alertId';

  /// The editor for a new alert of [kind] with [ieee] already ticked, or
  /// the alert that device is already in (Notify me… on a device page).
  static String homeAlertFor(String connectionId, String kind, String ieee) =>
      '/settings/home/$connectionId/alerts/new?kind=$kind&ieee=${Uri.encodeQueryComponent(ieee)}';
  static const help = '/help';
  static const getHelp = '/get-help';

  /// Choosing the device a Quick Settings tile slot controls.
  static String shortcutTile(int slot) => '/shortcuts/tile/$slot';

  /// Get help, opened [from] a place (an `HelpFrom` name), for a home or a
  /// setup error (a `SetupErrorKind` name) when there is one.
  static String getHelpFrom(
    String from, {
    String? home,
    String? error,
    String? platform,
  }) => Uri(
    path: getHelp,
    queryParameters: {
      'from': from,
      if (home != null) 'home': home,
      if (error != null) 'error': error,
      // 3.5.0: the setup platform answer, for the assistant's triage.
      if (platform != null) 'platform': platform,
    },
  ).toString();
  static const deviceDiscovery =
      '/connections/:id/dashboards/:dashboardId/discover';
  static const devices = '/connections/:id/devices';
  static const scenes = '/connections/:id/scenes';
  static const automations = '/connections/:id/automations';

  /// Opens the first home, or setup when there is none.
  static const start = '/start';

  static String homeDevices(String connectionId) =>
      '/connections/$connectionId/devices';

  /// The Zigbee network map of a home (3.13.0), under its Devices tab.
  static const networkMapPath = 'network-map';
  static String homeNetworkMap(String connectionId) =>
      '/connections/$connectionId/devices/$networkMapPath';

  /// The device page, by IEEE address so it follows renames.
  static String homeDevice(String connectionId, String ieee) =>
      '/connections/$connectionId/devices/$ieee';

  /// A gate's page (the gate release): its state, press and setup, by IEEE
  /// like the device page.
  static String homeGate(String connectionId, String ieee) =>
      '/connections/$connectionId/gates/$ieee';

  /// A gate's history (ziggate-history.md §1): from its page, or a gate
  /// notice; with [people], only People's presses (nothing sets it now).
  static String homeGateHistory(
    String connectionId,
    String ieee, {
    bool people = false,
  }) =>
      '/connections/$connectionId/gates/$ieee/history${people ? '?people=1' : ''}';

  /// A pending ownership move of a Home (people P19), opened only from its
  /// notification, with the move as the push's `extra` (a PeopleMove):
  /// never in the address, which any page's link can open.
  static String homePeopleMove(String connectionId) =>
      '/connections/$connectionId/people/move';

  /// Add device, full screen (3.9): pairing, then Add to dashboard on
  /// [dashboardId] when given (add-menu-device-pages.md §3).
  static String homePair(String connectionId, {String? dashboardId}) => Uri(
    path: '/connections/$connectionId/pair',
    queryParameters: dashboardId == null ? null : {'dashboard': dashboardId},
  ).toString();

  static String homeScenes(String connectionId) =>
      '/connections/$connectionId/scenes';

  /// The dashboards of home (connection) [connectionId].
  static String homeDashboards(String connectionId) =>
      '/connections/$connectionId/dashboards';
}
