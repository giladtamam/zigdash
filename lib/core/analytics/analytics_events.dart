/// The only usage events ZigDash can send (ADR 0006). Every property value
/// is an enum name or a bucket label, never text the user typed or a broker
/// sent. The privacy policy lists this file's contents.
sealed class AnalyticsEvent {
  const AnalyticsEvent();

  String get name;
  Map<String, String> get props;
}

enum FormFactor { phone, tablet }

enum ThemeChoice { system, light, dark }

/// Once per launch, after consent.
class AppStarted extends AnalyticsEvent {
  const AppStarted({
    required this.form,
    required this.theme,
    required this.materialYou,
    required this.homes,
    required this.tiles,
    required this.demo,
    this.daysInstalled,
    this.automations = 0,
    this.scenes = 0,
    this.shortcuts = 0,
  });

  final FormFactor form;
  final ThemeChoice theme;
  final bool materialYou;
  final int homes;
  final int tiles;
  final bool demo;

  /// Whole days since ZigDash was installed on this phone (2.9.7), from
  /// Android's install time; null when it couldn't be read. Only the range
  /// is sent: it shows whether people come back, which a daily-changing
  /// anonymous id can't.
  final int? daysInstalled;

  /// What the real homes on this phone have set up (3.4.1), as ranges: the
  /// only way to read "share of homes with an automation", since every other
  /// event counts taps, not homes. [automations] is the rule count the
  /// Home's Engine last reported to this phone (0 where this phone never
  /// saw an Engine); [scenes] the saved scenes, without the built-in
  /// shutter ones; [shortcuts] the widgets and Quick Settings tiles
  /// (Device Controls keep no record). The demo home is left out.
  final int automations;
  final int scenes;
  final int shortcuts;

  @override
  String get name => 'app_started';

  @override
  Map<String, String> get props => {
    'form': form.name,
    'theme': theme.name,
    'material_you': materialYou ? 'on' : 'off',
    'homes': bucket(homes, const [0, 1], top: '2+'),
    'tiles': bucket(
      tiles,
      const [0],
      ranges: const [(1, 10), (11, 30)],
      top: '31+',
    ),
    'demo': demo ? 'yes' : 'no',
    'installed': switch (daysInstalled) {
      null => 'unknown',
      final d => bucket(
        d,
        const [0, 1],
        ranges: const [(2, 7), (8, 30)],
        top: '31+',
      ),
    },
    'automations': bucket(
      automations,
      const [0],
      ranges: const [(1, 3)],
      top: '4+',
    ),
    'scenes': bucket(scenes, const [0], top: '1+'),
    'shortcuts': bucket(shortcuts, const [0], top: '1+'),
  };
}

enum SetupStepKind {
  started,
  scanFound,
  scanEmpty,
  needsLogin,
  loginRejected,
  failed,
  review,
  complete,
  manual,
  demo,

  /// The address check on the empty result (2.6.2), with its [SetupStep.result].
  address,

  /// Test & connect on the broker form (2.7.2), with its
  /// [SetupStep.result]: connected, or the first step that failed.
  manualTest,

  /// Zigbee2MQTT's web page asked where its broker is (2.7.2), with its
  /// [SetupStep.result]: broker, local_only, unreachable or no_answer;
  /// from 2.10.4 also name_only (a name only that machine knows) and
  /// token_required (the page is protected by a token).
  z2mAsked,

  /// One of the three choices on the empty result (2.9.6), with its
  /// [SetupStep.choice].
  emptyChoice,

  /// "Remind me tomorrow" was tapped where setup stopped (2.9.7).
  remindLater,

  /// The app was opened from that reminder (2.9.7).
  reminderOpened,

  /// "No Zigbee2MQTT yet?" on the welcome screen (2.9.7): the demo home…
  welcomeDemo,

  /// …or the page of hubs that run Zigbee2MQTT.
  welcomeHubs,

  /// A try to connect through Home Assistant (2.10), with its
  /// [SetupStep.result]: ok, or why not (`HaConnectOutcome`).
  haConnect,

  /// The Home Assistant sign-in was opened from setup (3.1.3), with
  /// [SetupStep.choice] saying from where (a [HaSignInFrom]).
  haOpened,

  /// On the Home Assistant sign-in, where the user said they open Home
  /// Assistant (3.3.4), with [SetupStep.choice] (a [HaWhere]).
  haWhere,

  /// The Home Assistant sign-in's "couldn't find it" card (3.5.2,
  /// ha-nothing-found.md), with [SetupStep.choice] (a [HaNoneChoice]):
  /// shown once per look that found nothing (with [SetupStep.network],
  /// Wi-Fi or other), or which of its ways on was tapped.
  haNone,

  /// The Paste button on the Home Assistant sign-in (ha-share-paste.md),
  /// with [SetupStep.result] (a [HaHandover]): whether what was copied
  /// held an address. Never what was copied.
  haPaste,

  /// Text shared to ZigDash from another app (ha-share-paste.md), with
  /// [SetupStep.result] (a [HaHandover]): whether it held an address.
  /// Never the text.
  haShare,

  /// An answer to "where does Zigbee2MQTT run?" was picked (3.1.3), with
  /// [SetupStep.platform]; counted when given, not only with later steps.
  platformChosen,

  /// "Ask your AI" on a screen where setup is stuck (3.1.5): its
  /// [SetupStep.choice] says which screen (an `AiHelpFrom`), its
  /// [SetupStep.result] what was done (opened, shared, copied). Never the
  /// write-up itself.
  aiHelp,

  /// Back on the review asked first (3.1.6): its [SetupStep.result] is the
  /// answer (a `ReviewBackAnswer`): create, start over, or stay.
  reviewBack,

  /// Looking for Home Assistant on the network (3.1.8), with its
  /// [SetupStep.result] (a `HaDiscoveryOutcome`): one, several, by_name,
  /// by_sweep (3.3.1, found on port 8123 or 80 of the phone's `/24`) or none when
  /// the look ends; used when a sign-in goes to a found address.
  haDiscovery,

  /// The review was left without creating a dashboard (2.10.2): back, or
  /// setup started over. Carries [SetupStep.devices] and
  /// [SetupStep.selected], the state of the list when it was left.
  reviewLeft,

  /// The welcome question's "SMLIGHT" › which device (3.2.7), with
  /// [SetupStep.choice] (a [SmlightDevice]).
  smlightWhich,

  /// The answer to "Is Zigbee2MQTT already running?" on an empty result
  /// with no hub found (3.2.8), with [SetupStep.choice] (a [Z2mRunning]).
  z2mRunning,

  /// A step of the guide on an empty result (3.3.2), with
  /// [SetupStep.choice] (a [GuideRung]) and [SetupStep.result] (a
  /// [GuideAction]): its action was taken, it didn't help, or (for the
  /// last step, help) it was reached.
  guide,

  /// The "Nothing yet" screen (3.4): what to get when no hub runs
  /// Zigbee2MQTT yet. [SetupStep.choice] says where it was opened from (a
  /// [NoHubFrom]) and [SetupStep.result] what was done there (a
  /// [NoHubAction]). The first screen's hubs link ([welcomeHubs]) and demo
  /// link ([welcomeDemo]) are gone with it; the ZHA note's demo counts as
  /// [demo].
  noHub,

  /// A ZigDash connect link brought a Home Assistant address
  /// (docs/design/ha-link.md): [SetupStep.choice] says how it opened (a
  /// [HaLinkOpened]), [SetupStep.result] whether it held an address (a
  /// [HaHandover]) and [SetupStep.linkSrc] where the link came from. Never
  /// the address. On first run it waits for the usage-data answer.
  haLink,

  /// 3.7.1 only (3.8 counts the sheet as `zha_move`): "Moving from ZHA"
  /// was tapped where the Home Assistant check found
  /// devices in ZHA (zha-migration.md), with [SetupStep.choice]
  /// saying after which outcome (a `HaConnectOutcome`: no_mqtt or
  /// not_admin).
  zhaMove,
}

/// Where the "Nothing yet" screen was opened from (3.4): the first
/// question's fourth answer, or the guide's "Zigbee2MQTT not set up yet".
enum NoHubFrom { welcome, guide }

/// What was done on the "Nothing yet" screen (3.4): it opened, one of the
/// three ways to a hub was read (an SMHUB, a Raspberry Pi, Home Assistant),
/// the hubs page was opened, the demo was started, a reminder for a week
/// later was set, or "I have one now" went back.
enum NoHubAction {
  opened,
  smhub,
  pi,
  homeAssistant,
  hubsPage,
  demo,
  remind,
  haveOne,
}

/// The steps of the guide on an empty result (3.3.2), in the order they
/// can appear; `setup_guide.dart` picks the ones that apply.
enum GuideRung {
  vpn,
  isolated,
  hub,
  which,
  homeAssistant,
  zha,
  running,
  notYet,
  z2mPage,
  wider,
  address,
  help,

  /// "No MQTT login? Make one" on the login step: opened (reached), or
  /// "Try without a login" (done).
  login,
}

/// What happened on a guide step (3.3.2): its action was taken, "That
/// didn't help" moved on, or the step was reached (counted for help only).
enum GuideAction { done, next, reached }

/// The SMLIGHT device named on the welcome question (3.2.7): an SMHUB runs
/// Zigbee2MQTT itself; an SLZB adapter is only the radio, with Zigbee2MQTT
/// on another machine.
enum SmlightDevice { smhub, slzb }

/// Whether Zigbee2MQTT already runs, asked on an empty result (3.2.8): most
/// empty scans had answered the welcome question, so what they had was
/// known, but not whether it was set up yet.
enum Z2mRunning { yes, notYet, notSure }

/// What the user tapped on an empty result with no hub found (2.9.6): no
/// hub yet (opens the Hubs page), Home Assistant (checks
/// homeassistant.local), or a hub on another network (the guest-network
/// note and usual names).
enum ScanEmptyChoice { noHub, homeAssistant, otherNetwork }

/// How setup succeeded (3.1.3), on [SetupStepKind.complete]: the scan and
/// its review, Home Assistant's sign-in (which also ends in the review), or
/// the broker form, which until 3.1.3 sent no complete at all.
/// [z2mPage] (3.2): through Zigbee2MQTT's own web page, no broker.
enum SetupVia { scan, homeAssistant, brokerForm, shared, z2mPage }

/// What the scan found encrypted, on [SetupStepKind.scanFound] (3.8.5):
/// a broker whose certificate the phone doesn't trust (also when setup
/// went on with the same machine's 1883), or else a trusted one on 8883.
/// Sent as `tls`. Never the address.
enum ScanTls { yes, untrusted }

/// Where a broker form was reached from (3.8.5), sent as `from`: on
/// [SetupStepKind.manualTest], [form] is the connection form's Test (the
/// guided form sends none); on [SetupStepKind.manual], [tlsEdit] is Edit
/// settings after a TLS failure in setup (the other ways in send none).
enum ManualFrom { form, tlsEdit }

/// Where setup opened the Home Assistant sign-in (3.1.3): while scanning,
/// the card on an empty result, the note under "I use Home Assistant",
/// the first button when Home Assistant was found without a broker, the
/// broker's login prompt, or the link on the broker form; from 3.1.9 also
/// the no-Wi-Fi screen ([noWifi]), where a remote address is the way in.
/// Where the user opens Home Assistant (3.3.4): the chips under the
/// sign-in's address when Home Assistant wasn't found. Never the address.
enum HaWhere { home, nabuCasa, duckDns, ownDomain }

/// How the address on the Home Assistant sign-in got into its field
/// (ha-share-paste.md): typed by hand, filled in by the look or the scan,
/// pasted with the Paste button, or shared from another app. Never the
/// address.
/// From ha-link.md also from a ZigDash connect link ([link]) or the link
/// opened before installing, through Google Play ([referrer]).
enum HaAddressFrom { typed, found, pasted, shared, link, referrer }

/// How a ZigDash connect link reached the app (ha-link.md): the link
/// itself (an App Link), the zigdash.app page's "Open in ZigDash" button,
/// or Google Play's install referrer on first start.
enum HaLinkOpened { appLink, intent, referrer }

/// Where a ZigDash connect link was made (ha-link.md): zigdash.app, or
/// the ZigDash integration in Home Assistant.
enum HaLinkSrc { site, haIntegration }

/// Whether pasted or shared text held a Home Assistant address.
enum HaHandover { address, noAddress }

enum HaSignInFrom {
  scanning,
  emptyCard,
  emptyChoice,
  haFound,
  login,
  manualForm,
  noWifi,

  /// The welcome question's "Home Assistant" › "Zigbee2MQTT add-on" (3.2).
  welcome,
}

/// How Test & connect on the broker form ended (2.7.2): connected, or the
/// first step that failed (name lookup, TCP connection, MQTT handshake,
/// login). Never the address. 2.9.3 splits out the cases with their own
/// message: a `.local` name, Home Assistant without a broker, Home
/// Assistant refusing the login. 2.9.5 adds a refused port on an SMLIGHT
/// hub (Allow External off) and on a Zigbee2MQTT machine whose broker
/// listens only locally.
enum ManualTestResult {
  connected,
  resolve,
  tcp,
  connack,
  auth,
  localName,
  haNoBroker,
  haLogin,
  smlightClosed,
  z2mNoBroker,

  /// A Zigbee2MQTT machine whose own settings name the broker elsewhere
  /// (2.10.4): another machine, or a container on this one.
  z2mBrokerElsewhere,

  /// The broker's TLS certificate isn't trusted by the phone (3.8.5).
  tlsUntrusted,

  /// The TLS handshake failed for another reason (3.8.5).
  tlsFailed,
}

/// The port typed on the broker form, as a class (2.10.4): the MQTT
/// ports, a web port (the Zigbee2MQTT page's, Home Assistant's), or other.
/// Never the address.
String portClassOf(int port) => switch (port) {
  1883 => '1883',
  8883 => '8883',
  80 || 443 || 8080 || 8081 || 8099 || 8123 || 8443 => 'web',
  _ => 'other',
};

/// Each step of first-run setup: where people get stuck. An empty scan
/// (2.5) also says what the scan saw: the user's platform answer, the hub
/// kind it found (or none), how many hosts it tried, whether it widened to
/// the /22, and the shape of the phone's subnet; from 2.6.2 also how many
/// hosts answered at all, whether a VPN was up and the kind of network. The
/// address check (2.6.2) reports only its outcome. Kinds and buckets only;
/// never an address.
class SetupStep extends AnalyticsEvent {
  const SetupStep(
    this.step, {
    this.error,
    this.devices,
    this.platform,
    this.hub,
    this.hostsTried,
    this.widened,
    this.subnet,
    this.aliveHosts,
    this.lateHosts,
    this.vpn,
    this.network,
    this.result,
    this.tidied,
    this.noNetwork,
    this.choice,
    this.selected,
    this.portClass,
    this.via,
    this.aiHelped,
    this.helpSeen,
    this.shape,
    this.addressFrom,
    this.haApps,
    this.zhaDevices,
    this.fromZha,
    this.linkSrc,
    this.tls,
    this.manualFrom,
  });

  /// What the scan found encrypted, on [SetupStepKind.scanFound] (3.8.5).
  final ScanTls? tls;

  /// Where a broker form was reached from, on [SetupStepKind.manualTest]
  /// and [SetupStepKind.manual] (3.8.5). Sent as `from`, without the
  /// `path` that [addressFrom] adds.
  final ManualFrom? manualFrom;

  /// Where the connect link came from (ha-link.md), on
  /// [SetupStepKind.haLink], and on [SetupStepKind.complete] when setup
  /// finished with the link's address unchanged. Sent as `link_src`.
  final HaLinkSrc? linkSrc;

  /// On [SetupStepKind.complete] (3.8): whether this setup followed "I'm
  /// moving" or a Home Assistant check that found ZHA devices, within 60
  /// days. Sent as `from_zha`.
  final FromZha? fromZha;

  final SetupStepKind step;

  /// Whether the Home Assistant has apps, on [SetupStepKind.haConnect]
  /// after no_mqtt or not_admin (3.7.1, zha-migration.md); sent as
  /// `install`.
  final bool? haApps;

  /// Devices in ZHA, in broad groups, on the same tries; sent as `zha`.
  final int? zhaDevices;

  /// The kind of address a Home Assistant try went to (an
  /// [HaAddressShape]), on [SetupStepKind.haConnect] (3.1.12). Never the
  /// address.
  final Enum? shape;

  /// How the address of a Home Assistant try got into the field (an
  /// [HaAddressFrom]), on [SetupStepKind.haConnect] (ha-share-paste.md).
  /// Sent as `from`, and with the result as `path` (`pasted/ok`), since
  /// the analytics service cannot cross two properties.
  final Enum? addressFrom;

  /// Whether "Ask your AI" was shared or copied earlier in this setup, on
  /// [SetupStepKind.complete] (3.1.5).
  final bool? aiHelped;

  /// Whether the assistant answered on Get help within the last 24 hours,
  /// on [SetupStepKind.complete] (3.5.0): the only way to read whether a
  /// setup that finished had the assistant's help first, since no
  /// identifier leaves the phone.
  final bool? helpSeen;

  /// How setup succeeded, on [SetupStepKind.complete] (3.1.3).
  final SetupVia? via;

  /// The choice tapped on the empty result (a [ScanEmptyChoice]), when
  /// [step] is emptyChoice; where the sign-in was opened from (a
  /// [HaSignInFrom]), when [step] is haOpened; a [HaWhere] when [step] is
  /// haWhere.
  final Enum? choice;

  /// The setup error kind's name, when [step] is failed.
  final Enum? error;

  /// How many scanned hosts answered at all, on an empty scan.
  final int? aliveHosts;

  /// How many answered only to the scan's second, slower look (2.9.3), on
  /// an empty scan and on a found one.
  final int? lateHosts;

  /// Why the phone had no home address, on a scan_failed (2.9.4): mobile
  /// data, no network, or unknown. Never an address or interface name.
  final Enum? noNetwork;

  /// Whether a VPN interface was up during the scan.
  final bool? vpn;

  /// 'Wi-Fi', 'Ethernet' or 'other', as Support details names the interface.
  final String? network;

  /// The address check's outcome (an [AddressOutcome]), when [step] is
  /// address.
  final Enum? result;

  /// Devices found, at review and complete.
  final int? devices;

  /// Devices ticked at review (2.10.2): the preselection when the list
  /// appears, the user's choice when the list is left. A 0 is a review
  /// whose button offered nothing.
  final int? selected;

  /// The user's answer to where Zigbee2MQTT runs, once given.
  final Enum? platform;

  /// The hub kind an empty scan found; null on an empty scan means none.
  /// At the login (3.4.1), what answers on the broker's machine.
  final Enum? hub;

  /// Whether the broker form cleaned up what was typed (a pasted browser
  /// link, a web port), on [SetupStepKind.manualTest].
  final bool? tidied;

  /// The class of the port typed ([portClassOf]), on
  /// [SetupStepKind.manualTest] (2.10.4); from 3.8.5 also the broker's
  /// port on a `failed` step that says no answer, a TLS failure or a
  /// closed port.
  final String? portClass;
  final int? hostsTried;
  final bool? widened;

  /// '192.168', '10', '172.16' or 'other'.
  final String? subnet;

  @override
  String get name => 'setup_step';

  @override
  Map<String, String> get props => {
    'step': _snake(step.name),
    if (error != null) 'error': _snake(error!.name),
    if (devices != null)
      'devices': bucket(
        devices!,
        const [0],
        ranges: const [(1, 5), (6, 20)],
        top: '21+',
      ),
    if (selected != null)
      'selected': bucket(
        selected!,
        const [0],
        ranges: const [(1, 5), (6, 20)],
        top: '21+',
      ),
    if (platform != null) 'platform': _snake(platform!.name),
    if (via != null) 'via': _snake(via!.name),
    if (aiHelped != null) 'ai': aiHelped! ? 'yes' : 'no',
    if (helpSeen != null) 'help_seen': helpSeen! ? 'yes' : 'no',
    if (step == SetupStepKind.scanEmpty ||
        step == SetupStepKind.needsLogin ||
        step == SetupStepKind.loginRejected)
      'hub': hub == null ? 'none' : _snake(hub!.name),
    if (hostsTried != null)
      'hosts': bucket(
        hostsTried!,
        const [0],
        ranges: const [(1, 253), (254, 1020)],
        top: '1021+',
      ),
    if (widened != null) 'widened': widened! ? 'yes' : 'no',
    if (subnet != null) 'subnet': subnet!,
    if (aliveHosts != null)
      'alive': bucket(
        aliveHosts!,
        const [0],
        ranges: const [(1, 5), (6, 20)],
        top: '21+',
      ),
    if (lateHosts != null)
      'late': bucket(
        lateHosts!,
        const [0],
        ranges: const [(1, 5), (6, 20)],
        top: '21+',
      ),
    if (vpn != null) 'vpn': vpn! ? 'yes' : 'no',
    if (network != null) 'net': networkLabel(network!),
    if (result != null) 'result': _snake(result!.name),
    if (tidied != null) 'tidied': tidied! ? 'yes' : 'no',
    if (portClass != null) 'port': portClass!,
    if (noNetwork != null) 'why': _snake(noNetwork!.name),
    if (choice != null) 'choice': _snake(choice!.name),
    if (shape != null) 'shape': _snake(shape!.name),
    if (addressFrom != null) 'from': _snake(addressFrom!.name),
    if (addressFrom != null && result != null)
      'path': '${_snake(addressFrom!.name)}/${_snake(result!.name)}',
    if (haApps != null) 'install': haApps! ? 'apps' : 'no_apps',
    if (fromZha != null) 'from_zha': fromZha!.name,
    if (linkSrc != null) 'link_src': _snake(linkSrc!.name),
    if (tls != null) 'tls': tls!.name,
    if (manualFrom != null) 'from': _snake(manualFrom!.name),
    if (zhaDevices != null)
      'zha': bucket(
        zhaDevices!,
        const [0],
        ranges: const [(1, 10), (11, 30), (31, 60)],
        top: '61+',
      ),
  };

  /// The interface kind as a fixed label: wifi, ethernet or other.
  static String networkLabel(String kind) => switch (kind) {
    'Wi-Fi' => 'wifi',
    'Ethernet' => 'ethernet',
    _ => 'other',
  };
}

/// Why a finished setup counts as a move from ZHA (3.8, zha-migration.md).
enum FromZha { moving, devices }

/// Where the Moving from ZHA sheet was opened (3.8).
enum ZhaMoveFrom { answer, demo, noMqtt, notAdmin, help, noZigbee2Mqtt }

/// What happened on the Moving from ZHA sheet (3.8).
enum ZhaMoveStep { opened, guide, moving, notNow }

/// The Moving from ZHA sheet (3.8, zha-migration.md): opened (with where
/// from), Read the steps, I'm moving, Not now. No names, addresses or
/// identifiers.
class ZhaMoveEvent extends AnalyticsEvent {
  const ZhaMoveEvent(this.step, this.from);
  final ZhaMoveStep step;
  final ZhaMoveFrom from;

  @override
  String get name => 'zha_move';

  @override
  Map<String, String> get props => {
    'step': _snake(step.name),
    'from': _snake(from.name),
  };
}

/// What happened on the Home Assistant "couldn't find it" card (3.5.2).
/// 3.6: `openApp` only when the app really opened, `openAppFailed` when it
/// didn't; `returned` once back from it, `returnedCold` when ZigDash had
/// been closed meanwhile and started again within 30 minutes.
enum HaNoneChoice {
  shown,
  openApp,
  lookAgain,
  assistant,
  openAppFailed,
  returned,
  returnedCold,

  /// "Use a computer" (ha-link.md): zigdash.app/connect makes a code there.
  computer,
}

enum Feature {
  devicesTab,

  /// A device's page was opened, with its kind in `tile`; sent by the page
  /// itself, once per kind in a session (device-page-by-kind.md).
  devicePage,
  scenes,
  editMode,
  wallDisplay,
  tileAdded,

  /// A history sheet or the device page's History card was opened (2.7).
  history,

  /// A device was controlled from the app (2.9.2), with its kind in `tile`.
  control,

  /// A new scene was saved (3.1.2). Never which scene or what it does.
  sceneCreated,

  /// A scene was run from the Scenes tab or a dashboard tile (3.1.2).
  /// Widget runs are `shortcut_used` with kind `scene_widget`.
  sceneRun,

  /// The Automations tab was opened (automation-reliability.md 1.7), the
  /// Demo home's too.
  automations,

  /// The weather card was switched on in Home settings (weather-card.md).
  /// Never the town.
  weatherCard,
}

/// The first use of a feature in a session; for a device page, the first
/// of each kind of device.
class FeatureUsed extends AnalyticsEvent {
  const FeatureUsed(this.feature, {this.tile});

  final Feature feature;

  /// The added tile's device class or panel type when [feature] is
  /// tileAdded; the device's class when it is control or devicePage.
  final Enum? tile;

  @override
  String get name => 'feature_used';

  @override
  Map<String, String> get props => {
    'feature': _snake(feature.name),
    if (tile != null) 'tile': _snake(tile!.name),
  };
}

/// Kiosk lock turned on (kiosk-2.6.md), with which options were chosen:
/// a PIN, Android screen pinning, and the dim delay as one of its fixed
/// choices. Sent as `feature_used` with feature `kiosk`.
class KioskStarted extends AnalyticsEvent {
  const KioskStarted({
    required this.pin,
    required this.osPinning,
    required this.dimMinutes,
    this.idleShow = 'dim',
    this.motion = false,
    this.night = false,
    this.alarms = false,
  });

  final bool pin;
  final bool osPinning;

  /// 0 for off, else one of the fixed choices (1, 5, 15).
  final int dimMinutes;

  /// From 2.9 (wall-tablet-2.9.md §11): what the idle screen shows (dim,
  /// clock, readings, black), and whether wake on motion, the night
  /// schedule and alarm takeover are on.
  final String idleShow;
  final bool motion;
  final bool night;
  final bool alarms;

  @override
  String get name => 'feature_used';

  @override
  Map<String, String> get props => {
    'feature': 'kiosk',
    'lock': pin ? 'pin' : 'none',
    'os_pin': osPinning ? 'yes' : 'no',
    'dim': dimMinutes == 0 ? 'off' : '${dimMinutes}m',
    'idle_show': idleShow,
    'motion': motion ? 'yes' : 'no',
    'night': night ? 'yes' : 'no',
    'alarms': alarms ? 'yes' : 'no',
  };
}

/// Alarm takeover showed on a wall display (2.9): only the kind of alarm,
/// never the device.
class AlarmShown extends AnalyticsEvent {
  const AlarmShown(this.kind);

  /// leak, smoke, gas or co.
  final String kind;

  @override
  String get name => 'alarm_shown';

  @override
  Map<String, String> get props => {'kind': kind};
}

/// Where Get help was opened from (docs/design/support.md §2).
enum HelpFrom {
  noConnection,
  setupError,
  manualConnect,

  /// The manual entry form itself, before any check ran (2.5).
  manualForm,
  homeUnreachable,
  deviceListMissing,
  settings,
  demo,

  /// The one-time community card on a dashboard (community_opened only).
  card,

  /// The warm button on the empty scan's guide (help-and-review-2026-11.md).
  scanEmpty,

  /// The help bubble on a connected home's dashboard (3.5.0,
  /// assistant-in-app-2026-11.md revision 5).
  bubble,

  /// "Not sure? Ask the assistant" on the Home Assistant sign-in when the
  /// look found nothing (3.5.2, ha-nothing-found.md).
  haConnect,
}

/// How Support details left the phone: a mail app, the clipboard (platforms
/// without a share sheet), or Android's share sheet (3.4.8, replaces copy).
enum ContactVia { email, copy, share }

/// What an in-app Send ended in (help-and-review-2026-11.md §2): delivered
/// to the support receiver, failed, or failed and then shared instead.
enum SupportSendResult { sent, failed, sharedAfterFailure }

/// The user tapped Send on Get help (3.4.8). Only where from and how it
/// ended; never the message.
class SupportSent extends AnalyticsEvent {
  const SupportSent(this.from, this.result);
  final HelpFrom from;
  final SupportSendResult result;
  @override
  String get name => 'support_sent';
  @override
  Map<String, String> get props => {
    'from': _snake(from.name),
    'result': _snake(result.name),
  };
}

/// What happened with the assistant on Get help (3.5.0,
/// assistant-in-app-2026-11.md): shown, answered, resting (over a limit),
/// refused, failed, a reply sent (with which turn, bucketed), "Did this
/// help?" yes or no, or Talk to a person tapped. Kinds and counts only;
/// never the text.
enum AssistantStep {
  shown,
  answered,
  resting,
  refused,
  failed,
  asked,
  helpedYes,
  helpedNo,
  escalated,

  /// Long-press › Hide on the home bubble (3.5.0).
  hidden,
}

class AssistantEvent extends AnalyticsEvent {
  const AssistantEvent(this.step, this.from, {this.nth, this.chip, this.state});
  final AssistantStep step;
  final HelpFrom from;

  /// Which of the user's replies this was, on [AssistantStep.asked].
  final int? nth;

  /// On the home bubble's [AssistantStep.asked]: which chip opened the
  /// conversation (device, tile, automations, unreachable) or `typed`.
  final String? chip;

  /// On the home bubble's [AssistantStep.shown]: which state was tapped,
  /// `pill` or `dot`.
  final String? state;
  @override
  String get name => 'assistant';
  @override
  Map<String, String> get props => {
    'step': _snake(step.name),
    'from': _snake(from.name),
    if (nth != null)
      'nth': bucket(
        nth!,
        const [1],
        ranges: const [(2, 3), (4, 9)],
        top: '10+',
      ),
    if (chip != null) 'chip': chip!,
    if (state != null) 'state': state!,
  };
}

/// Get help was opened.
class HelpOpened extends AnalyticsEvent {
  const HelpOpened(this.from);

  final HelpFrom from;

  @override
  String get name => 'help_opened';

  @override
  Map<String, String> get props => {'from': _snake(from.name)};
}

/// The "talk to a person" card was shown (2.9.2): after two failed checks
/// on the broker form. Only where from.
class HelpOffered extends AnalyticsEvent {
  const HelpOffered(this.from);

  final HelpFrom from;

  @override
  String get name => 'help_offered';

  @override
  Map<String, String> get props => {'from': _snake(from.name)};
}

/// The user sent or copied a support request from Get help.
class SupportContact extends AnalyticsEvent {
  const SupportContact(this.from, this.via);

  final HelpFrom from;
  final ContactVia via;

  @override
  String get name => 'support_contact';

  @override
  Map<String, String> get props => {'from': _snake(from.name), 'via': via.name};
}

/// The Telegram community link was opened, from Settings or Get help.
class CommunityOpened extends AnalyticsEvent {
  const CommunityOpened(this.from);

  final HelpFrom from;

  @override
  String get name => 'community_opened';

  @override
  Map<String, String> get props => {'from': _snake(from.name)};
}

/// Where a shortcut lives (docs/design/roadmap-post-2.0.md, 2.1 §7).
enum ShortcutEventKind {
  tile('tile'),
  control('control'),
  widget('widget'),
  sceneWidget('scene_widget'),
  groupWidget('group_widget');

  const ShortcutEventKind(this.wire);

  /// The value sent, and the native side's note key (`shortcut.used.<wire>`).
  final String wire;
}

/// Where a shortcut was added from (3.3.3): the nudge after a device was
/// switched in a few sessions, a dashboard tile's long-press menu, a
/// device's page, a section's header, or outside the app (the launcher's
/// widget picker, the Quick Settings editor).
enum ShortcutFrom { nudge, tileMenu, devicePage, section, outside }

/// A Quick Settings tile or a home-screen widget was given a device, or
/// Device Controls were first set up.
class ShortcutAdded extends AnalyticsEvent {
  const ShortcutAdded(this.kind, {this.from});

  final ShortcutEventKind kind;

  /// Where it was added from; null for Device Controls.
  final ShortcutFrom? from;

  @override
  String get name => 'shortcut_added';

  @override
  Map<String, String> get props => {
    'kind': kind.wire,
    if (from != null) 'from': _snake(from!.name),
  };
}

/// What the user did with the shortcut nudge (3.3.3): it was [shown], or
/// answered with a home-screen widget, a Quick Settings tile, or Not now.
enum ShortcutNudgeStep { shown, widget, tile, later }

/// The "switch it without opening ZigDash" nudge, shown once per device
/// after it was switched from the app in a few sessions. Never which device.
class ShortcutNudge extends AnalyticsEvent {
  const ShortcutNudge(this.step);

  final ShortcutNudgeStep step;

  @override
  String get name => 'shortcut_nudge';

  @override
  Map<String, String> get props => {'step': step.name};
}

/// A shortcut was used, sent at most once per app session for each kind.
class ShortcutUsed extends AnalyticsEvent {
  const ShortcutUsed(this.kind);

  final ShortcutEventKind kind;

  @override
  String get name => 'shortcut_used';

  @override
  Map<String, String> get props => {'kind': kind.wire};
}

/// A gate pressed from a Quick Settings tile, a widget, Device Controls or
/// an NFC tag (docs/design/gate-press.md §6, C8), noted by the headless
/// engine and sent when the app next starts: the surface, whether it had
/// to connect first, the time from the tap to the hub's answer (in ranges:
/// <1s, 1-2s, 2-3s, 3-6s, 6-8s, >8s), and what the hub said. Never the gate
/// or the Home.
class GatePress extends AnalyticsEvent {
  const GatePress({
    required this.from,
    required this.cold,
    required this.ms,
    required this.result,
  });

  final String from;
  final bool cold;
  final String ms;
  final String result;

  @override
  String get name => 'gate_press';

  @override
  Map<String, String> get props => {
    'from': from,
    'cold': '$cold',
    'ms': ms,
    'result': result,
  };
}

/// "Press with one tap" switched on or off on a gate's page
/// (docs/design/gate-one-tap.md). Never the gate or the Home.
class GateOneTapChanged extends AnalyticsEvent {
  const GateOneTapChanged({required this.on});

  final bool on;

  @override
  String get name => 'gate_one_tap_changed';

  @override
  Map<String, String> get props => {'to': on ? 'on' : 'off'};
}

/// Zigbee2MQTT took new names for a device's switches (a wall panel's
/// lights) from the device page. Counted only: never a name, how many,
/// the device or the Home.
class SwitchNamesSaved extends AnalyticsEvent {
  const SwitchNamesSaved();

  @override
  String get name => 'switch_names_saved';

  @override
  Map<String, String> get props => const {};
}

/// A press the hub took from the app's own button on a step-by-step gate
/// with no sensor, the only gates "Press with one tap" applies to
/// (gate-one-tap.md, the read for the default). [oneTap] is the phone's
/// switch at that moment, not the gesture: with it on, the hold asked for
/// after an unanswered press still counts as `on`. An answer that comes
/// after the app stopped waiting isn't counted. Never the gate or the Home.
class GateAppPress extends AnalyticsEvent {
  const GateAppPress({required this.oneTap});

  final bool oneTap;

  @override
  String get name => 'gate_app_press';

  @override
  Map<String, String> get props => {'one_tap': oneTap ? 'on' : 'off'};
}

/// A step of setting alerts up (docs/design/alerts-2.3.md §4).
enum AlertsSetupStep {
  flowInstalled('flow_installed'),
  flowManual('flow_manual'),
  noNodeRed('no_node_red'),
  phoneRegistered('phone_registered'),
  noGoogleServices('no_google_services'),
  testSent('test_sent'),
  testFailed('test_failed');

  const AlertsSetupStep(this.wire);
  final String wire;
}

/// How a Home's alerts reach a phone.
enum AlertsChannel { push, ntfy, pushover }

class AlertsSetup extends AnalyticsEvent {
  const AlertsSetup(this.step, {this.channel = AlertsChannel.push});

  final AlertsSetupStep step;
  final AlertsChannel channel;

  @override
  String get name => 'alerts_setup';

  @override
  Map<String, String> get props => {'step': step.wire, 'channel': channel.name};
}

/// An alert was added: its kind (leak, smoke, opened, battery).
class AlertAdded extends AnalyticsEvent {
  const AlertAdded(this.kind);

  final String kind;

  @override
  String get name => 'alert_added';

  @override
  Map<String, String> get props => {'kind': kind};
}

/// The "What should ZigDash do next?" poll's choices (3.3.5; until 3.1.13
/// notifications, history graphs, kiosk mode and Zigbee groups, all built
/// since). [other] also opens Request a feature for the words.
enum PollChoice {
  pair('pair'),
  deviceSettings('device_settings'),
  zha('zha'),
  aiAssistant('ai_assistant'),
  other('other');

  const PollChoice(this.wire);
  final String wire;
}

/// Where the poll was answered: the one-time dashboard card, or its row in
/// Settings.
enum PollFrom { card, settings }

/// The poll was answered: one event for each choice picked.
class PollAnswer extends AnalyticsEvent {
  const PollAnswer(this.choice, this.from);

  final PollChoice choice;
  final PollFrom from;

  @override
  String get name => 'poll_answer';

  @override
  Map<String, String> get props => {'choice': choice.wire, 'from': from.name};
}

/// What made someone try ZigDash (3.1.10), from the one-time card after
/// setup.
enum WhyChoice {
  faster('faster'),
  family('family'),
  wallTablet('wall_tablet'),
  withoutHa('without_ha'),
  other('other');

  const WhyChoice(this.wire);
  final String wire;
}

/// The one-time "What made you try ZigDash?" card was answered.
class WhyAnswer extends AnalyticsEvent {
  const WhyAnswer(this.choice);

  final WhyChoice choice;

  @override
  String get name => 'why_zigdash';

  @override
  Map<String, String> get props => {'choice': choice.wire};
}

/// What happened when the review prompt policy allowed a request:
/// Play's in-app review dialog was requested, or the review flow was not
/// available on the device (not installed from Play, no Play Services).
enum ReviewPromptResult { requested, unavailable }

/// The local review prompt policy was satisfied (review_prompt_policy.dart).
/// Google gives no signal whether the dialog was then shown or answered, so
/// this is the only way to know the prompt fires at all.
/// What made the request (3.4.8): a command the user sent and saw
/// confirmed, a passive device report (sensor-only homes), or (3.6.1)
/// closing History after a week or month chart with data.
enum ReviewTrigger { command, report, history }

class ReviewPrompted extends AnalyticsEvent {
  const ReviewPrompted(this.result, {this.trigger});

  final ReviewPromptResult result;
  final ReviewTrigger? trigger;

  @override
  String get name => 'review_prompt';

  @override
  Map<String, String> get props => {
    'result': result.name,
    if (trigger != null) 'trigger': trigger!.name,
  };
}

/// What setting up the history recorder ended in (2.7).
enum HistorySetupResult {
  installed,
  updated,
  manual,
  noNodeRed,
  failed,

  /// 2.9.1: no Node-RED, so this device records while ZigDash is open.
  thisDevice,
}

/// Where the recorder was set up from (3.6): a History sheet, the
/// History card right after setup, or the same card later.
enum HistorySetupFrom { sheet, finish, card }

/// The history recorder was set up from a history sheet or, from 3.6, the
/// "Turn on History" card.
class HistorySetup extends AnalyticsEvent {
  const HistorySetup(
    this.result, {
    this.from = HistorySetupFrom.sheet,
    this.why,
  });

  final HistorySetupResult result;
  final HistorySetupFrom from;

  /// 3.6.2: why a `failed` failed.
  final EngineWhy? why;

  @override
  String get name => 'history_setup';

  @override
  Map<String, String> get props => {
    'result': _snake(result.name),
    'from': from.name,
    if (why != null) 'why': _snake(why!.name),
  };
}

/// A step of the import from Home Assistant (2.8): the offer after setup
/// answered, a read that failed (with why), the preview, or the import
/// done. Counts only, in buckets; never an address, a name or the token.
enum HaImportStep {
  offerAccepted,
  offerDeclined,
  failed,
  preview,
  imported,

  /// The sign-in at Home Assistant (2.9.7), with [HaImportEvent.method]
  /// and [HaImportEvent.outcome]: every Home Assistant route depends on it.
  signIn,
}

/// How the user signed in: Home Assistant's login page, or a pasted token.
enum HaSignInMethod { page, token }

/// How the sign-in ended.
enum HaSignInOutcome { ok, cancelled, refused, failed }

class HaImportEvent extends AnalyticsEvent {
  const HaImportEvent(
    this.step, {
    this.error,
    this.devices,
    this.rooms,
    this.renamed,
    this.dashboards,
    this.zhaOnly,
    this.method,
    this.outcome,
    this.fromZha,
  });

  final HaImportStep step;

  /// At the preview (3.8): devices whose name or room came from their old
  /// ZHA entry, in the same groups as [devices].
  final int? fromZha;
  final HaSignInMethod? method;
  final HaSignInOutcome? outcome;

  /// Why the read failed (an `HaImportProblem`), on [HaImportStep.failed].
  final Enum? error;
  final int? devices;
  final int? rooms;
  final int? renamed;
  final int? dashboards;
  final bool? zhaOnly;

  @override
  String get name => 'ha_import';

  @override
  Map<String, String> get props {
    String count(int n) =>
        bucket(n, const [0], ranges: const [(1, 5), (6, 20)], top: '21+');
    return {
      'step': _snake(step.name),
      if (error != null) 'error': _snake(error!.name),
      if (devices != null) 'devices': count(devices!),
      if (rooms != null) 'rooms': count(rooms!),
      if (renamed != null) 'renamed': count(renamed!),
      if (dashboards != null) 'dashboards': count(dashboards!),
      if (zhaOnly != null) 'zha_only': zhaOnly! ? 'yes' : 'no',
      if (fromZha != null) 'from_zha': count(fromZha!),
      if (method != null) 'method': method!.name,
      if (outcome != null) 'outcome': outcome!.name,
    };
  }
}

/// A step of ZigDash Pro in the Play build (2.7): a locked view was shown,
/// the Pro screen opened (2.9.6), Unlock was tapped, or Play reported Pro
/// unlocked afterwards. From pro-billing-fixes.md: what a purchase ended
/// with ([ProStep.buyResult]), an acknowledgement Play kept refusing
/// ([ProStep.ackFailed]) and what Restore found ([ProStep.restore]).
/// Nothing about the payment: no token, price or id.
enum ProStep {
  lockedShown,
  screenShown,
  unlockTapped,
  unlocked,
  buyResult,
  ackFailed,
  restore,

  /// Play build (pro-subscription.md): a subscriber Play no longer lists.
  lapsed,

  /// Plus is held again after [lapsed], or a failed payment went through.
  fixed,
}

/// The Play code names a `pro` event may carry; anything else is `other`.
const proCodeNames = {
  'service_timeout',
  'feature_not_supported',
  'service_disconnected',
  'user_canceled',
  'service_unavailable',
  'billing_unavailable',
  'item_unavailable',
  'developer_error',
  'error',
  'item_already_owned',
  'item_not_owned',
  'network_error',
  // ZigDash's own: no connection to Play, the sheet failed to open, the
  // screen was gone, or Play's answer took too long.
  'no_connection',
  'launch_failed',
  'activity_gone',
  'timeout',
};

/// [code] when it is on [proCodeNames], else `other`.
String proCodeName(String? code) =>
    code != null && proCodeNames.contains(code) ? code : 'other';

/// Where the Pro screen was opened from (3.4.4).
enum ProFrom {
  remoteDoor,
  remoteSettings,
  settings,
  history,
  automations,
  wall,
  saleCard,

  /// 3.6: the card two days before the trial ends.
  trialEnd,
}

class ProEvent extends AnalyticsEvent {
  const ProEvent(
    this.step, {
    this.from,
    this.sale,
    this.trial,
    this.result,
    this.code,
    this.plan,
  });

  final ProStep step;

  /// 3.6: the 14-day trial at the time: none, running or ended, so a
  /// purchase on day 20 from Settings still shows it came after a trial.
  /// Play build with Plus: `store` when Play's own free trial was on the
  /// button tapped.
  final String? trial;

  /// Play build with Plus: the base plan tapped (`month`, `year`), or
  /// `owner` for someone who holds today's one-time Pro.
  final String? plan;

  /// The view that led to the Pro screen; null for a locked view.
  final ProFrom? from;

  /// Whether a sale price was on the button when it was tapped.
  final bool? sale;

  /// `buy_result`: a purchase answer of the contract; `restore`: unlocked,
  /// none, pending, unavailable or failed.
  final String? result;

  /// A Play code name, already passed through [proCodeName].
  final String? code;

  @override
  String get name => 'pro';

  /// `path` is `from/step`: the service lists one property at a time, so
  /// "bought after coming from the remote door" has to be one value.
  @override
  Map<String, String> get props => {
    'step': _snake(step.name),
    if (from != null) 'from': _snake(from!.name),
    if (from != null) 'path': '${_snake(from!.name)}/${_snake(step.name)}',
    if (sale != null) 'sale': sale! ? 'yes' : 'no',
    if (trial != null) 'trial': trial!,
    if (plan != null) 'plan': plan!,
    if (result != null) 'result': result!,
    if (code != null) 'code': code!,
  };
}

/// The sale card on the Devices tab (3.4.6, devices-sale-card.md): counted
/// once when shown for a sale, then opened or put away. Nothing else.
enum SaleCardStep { shown, opened, closed }

class SaleCardEvent extends AnalyticsEvent {
  const SaleCardEvent(this.step);

  final SaleCardStep step;

  @override
  String get name => 'sale_card';

  @override
  Map<String, String> get props => {'step': step.name};
}

/// Hub backup (3.3, hub-backup.md): a backup was made (automatically or
/// by hand), Zigbee2MQTT refused or never answered, a copy was saved, or a
/// backup was restored (or the restore stopped). From 3.5.3 also how long
/// it took (a bucket), which automatic try it was, and why a failed one
/// ended: no answer, the app left the screen, or the connection dropped.
/// Never a size, a file name or anything inside the backup.
enum HubBackupStep {
  made,
  failed,
  unsupported,
  savedCopy,
  restored,
  restoreFailed,
}

/// Why a backup failed: no answer (and what happened meanwhile), or
/// Zigbee2MQTT answered with an error other than "can't back up".
enum HubBackupWhy { noAnswer, background, disconnected, hubError }

class HubBackupEvent extends AnalyticsEvent {
  const HubBackupEvent(
    this.step, {
    this.auto,
    this.took,
    this.attempt,
    this.why,
  });

  final HubBackupStep step;
  final bool? auto;

  /// A bucket from hubBackupTook.
  final String? took;

  /// The automatic try in this connection (1 or 2).
  final int? attempt;
  final HubBackupWhy? why;

  @override
  String get name => 'hub_backup';

  @override
  Map<String, String> get props => {
    'step': _snake(step.name),
    if (auto != null) 'auto': auto! ? 'yes' : 'no',
    if (took != null) 'took': took!,
    if (attempt != null) 'try': '$attempt',
    if (why != null) 'why': _snake(why!.name),
  };
}

/// Remote control: it was turned on or off (3.1.11), its page was opened
/// (3.4.4, once per app start and home), or "See Pro" was tapped there
/// (once per app start). [pro] is whether this phone has Pro. Nothing about
/// the home or the relay. The offer steps were sent until 3.4.3, by the
/// one-time card the door replaced.
enum RemoteStep {
  offerShown,
  offerOpened,
  offerNotNow,
  turnedOn,
  turnedOff,
  opened,
  seePro,

  /// From 3.12.1: "yes" to starting a home's remote control over.
  startOver,
}

/// How the Remote control page was reached. From 3.14.3, [people]: from
/// the gate page's People row (its People page's one button, or the
/// route's fallback for a phone that can't open People).
enum RemoteFrom { door, settings, people }

/// What the Remote control page had to show when it opened.
enum RemoteState {
  noPro,
  noProOffline,
  noEngine,
  away,
  ready,
  on,
  proOffline,
  unfit,
  notSold,

  /// A founder's pass ended, or the relay deleted its Home
  /// (founders-pass.md). Counted as [on]: the pass adds no analytics.
  passEnded,
  deleted,

  /// From 3.12.1: the hub already has remote control and this phone has
  /// no login for it (remote-setup-fix.md).
  already,
}

class RemoteEvent extends AnalyticsEvent {
  const RemoteEvent(this.step, {this.pro, this.from, this.state});

  final RemoteStep step;
  final bool? pro;

  /// With [RemoteStep.opened] and [RemoteStep.seePro].
  final RemoteFrom? from;

  /// With [RemoteStep.opened].
  final RemoteState? state;

  @override
  String get name => 'remote';

  /// `open` is `from/state` and `went` is where "See Pro" was tapped from:
  /// each number the read needs is one value of one property.
  @override
  Map<String, String> get props => {
    'step': _snake(step.name),
    if (pro != null) 'pro': pro! ? 'yes' : 'no',
    if (step == RemoteStep.opened && from != null && state != null)
      'open': '${from!.name}/${_snake(state!.name)}',
    if (step == RemoteStep.seePro && from != null) 'went': from!.name,
  };
}

/// [n] as a coarse label: an exact value from [exact], a "lo-hi" range from
/// [ranges], else [top].
String bucket(
  int n,
  List<int> exact, {
  List<(int, int)> ranges = const [],
  required String top,
}) {
  if (exact.contains(n)) return '$n';
  for (final (lo, hi) in ranges) {
    if (n >= lo && n <= hi) return '$lo-$hi';
  }
  return top;
}

String _snake(String camel) =>
    camel.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

/// The ZigDash Engine on the hub (3.0, zigdash-3.0.md §2): a step of
/// putting it there or of its health as the app saw it. Never an address;
/// Zigbee2MQTT's version as major.minor only.
enum EngineStep {
  offered,
  installed,
  consentShown,
  consented,
  declined,
  tooOld,
  failed,
  removed,
  startedAgain,
  seenPaused,
  seenStopped,

  /// 3.6.2: an Install button was tapped (offered → tapped → installed).
  installTapped,

  /// 3.8.8: the hub check on the Automations screen gave up after 20 s,
  /// with why.
  checkTimeout,

  /// The app silently re-saved an older Engine (automation-reliability.md
  /// 1.7), `from: update`.
  updated,
}

/// Which screen led to the Engine: Automations, Alerts or History; from
/// 3.6.2 also saving an Automation; `update`: the app's silent update of an
/// older Engine (automation-reliability.md 1.7).
enum EngineFrom { automations, alerts, history, historyOn, save, update }

/// Why the Engine couldn't go on the hub (3.6.2): away through the relay,
/// no broker connection, no `bridge/info`, info but no `bridge/extensions`,
/// Zigbee2MQTT too old, add-ons blocked, Zigbee2MQTT refused, no answer to
/// the install, or anything else.
enum EngineWhy {
  relay,
  noConnection,
  noInfo,
  noExtensions,
  tooOld,
  blocked,
  refused,
  noAnswer,
  other,

  /// Why `seen_paused` (automation-reliability.md 1.7): listed with no
  /// report, a kept report stale by the hub's clock, or silent for 90 s.
  noReport,
  stale,
  silent,
}

class EngineEvent extends AnalyticsEvent {
  const EngineEvent(
    this.step, {
    this.z2m,
    this.from = EngineFrom.automations,
    this.why,
  });

  final EngineStep step;

  /// Zigbee2MQTT's version string; reported as "major.minor".
  final String? z2m;
  final EngineFrom from;

  /// 3.6.2: why a `failed` failed; 3.8.8: why a `check_timeout` gave up;
  /// why `seen_paused` (automation-reliability.md 1.7).
  final EngineWhy? why;

  @override
  String get name => 'engine_setup';

  @override
  Map<String, String> get props => {
    'step': _snake(step.name),
    'from': _snake(from.name),
    if (z2mMinor(z2m) != null) 'z2m': z2mMinor(z2m)!,
    if (why != null) 'why': _snake(why!.name),
  };
}

/// "2.14.1" → "2.14"; null when unreadable.
String? z2mMinor(String? version) {
  final m = RegExp(r'^(\d+)\.(\d+)').firstMatch(version ?? '');
  return m == null ? null : '${m[1]}.${m[2]}';
}

/// An Automation was saved (3.0): its shape, never a device, a name or a
/// time.
class AutomationSaved extends AnalyticsEvent {
  const AutomationSaved({
    required this.trigger,
    required this.conditions,
    required this.action,
    required this.offAfter,
    required this.isNew,
    required this.homeCount,
    required this.running,
  });

  /// device_state, device_action, device_reading, clock or sun.
  final String trigger;
  final int conditions;

  /// device or scene.
  final String action;
  final bool offAfter;
  final bool isNew;

  /// How many Automations the Home has after saving.
  final int homeCount;

  /// 3.6.2: ZigDash Engine runs it (no: saved before the Engine is on the
  /// hub).
  final bool running;

  @override
  String get name => 'automation_saved';

  @override
  Map<String, String> get props => {
    'trigger': trigger,
    'conditions': bucket(conditions, const [0, 1], top: '2+'),
    'action': action,
    'off_after': offAfter ? 'yes' : 'no',
    'new': isNew ? 'yes' : 'no',
    'count': bucket(
      homeCount,
      const [1, 2, 3],
      ranges: const [(4, 10)],
      top: '11+',
    ),
    'running': running ? 'yes' : 'no',
  };
}

/// "Share this home" (3.1.7): a phone showed its code, another joined, and
/// whether the dashboards arrived. Never the home, the address or a login.
enum HomeShareStep { codeShown, joined, dashboardsImported, dashboardsMissing }

class HomeShareEvent extends AnalyticsEvent {
  const HomeShareEvent(this.step);

  final HomeShareStep step;

  @override
  String get name => 'home_share';

  @override
  Map<String, String> get props => {'step': _snake(step.name)};
}

/// ZigDash Chat (3.7.0, chat-linking.md §4): the Chat screen was opened on
/// a Home that can link (intro), a Telegram account was linked or removed,
/// or a step failed, and why (not at home, Engine too old, unreachable,
/// login, purchase, too many tries, code expired, wrong code, refused).
/// Counts only: never a name, a code or the Telegram account.
enum ChatLinkStep { intro, linked, removed, failed }

class ChatLinkEvent extends AnalyticsEvent {
  const ChatLinkEvent(this.step, {this.why});

  final ChatLinkStep step;
  final String? why;

  @override
  String get name => 'chat_link';

  @override
  Map<String, String> get props => {
    'step': step.name,
    if (why != null) 'why': why!,
  };
}

/// The "Turn on History" card (3.6, pro-trial-360.md §2): shown (once per
/// Home), tapped, put off, the consent shown or declined, this phone chosen,
/// or a broker asked for. `from`: right after setup (finish) or later
/// (card).
enum HistoryOnStep {
  shown('shown'),
  tapped('tapped'),
  later('later'),
  consentShown('consent_shown'),
  declined('declined'),
  phone('phone'),
  broker('broker');

  const HistoryOnStep(this.wire);
  final String wire;
}

class HistoryOnEvent extends AnalyticsEvent {
  const HistoryOnEvent(this.step, this.from);

  final HistoryOnStep step;
  final HistorySetupFrom from;

  @override
  String get name => 'history_on';

  @override
  Map<String, String> get props => {'step': step.wire, 'from': from.name};
}

/// Saving an MQTT broker for a Home that connects through the Zigbee2MQTT
/// page (3.8.6, broker-no-devices-386.md §6): saved, the page kept, saved
/// anyway or cancelled (also by leaving the form); whether the broker
/// answered the check, refused the login, or it gave up after 15 s; how
/// many devices it had, in buckets.
enum PageBrokerResult {
  saved('saved'),
  keptPage('kept_page'),
  savedAnyway('saved_anyway'),
  cancelled('cancelled');

  const PageBrokerResult(this.wire);
  final String wire;
}

enum PageBrokerAnswered { yes, no, refused, timeout }

class PageBrokerEvent extends AnalyticsEvent {
  const PageBrokerEvent(this.result, {this.answered, this.devices});

  final PageBrokerResult result;
  final PageBrokerAnswered? answered;
  final int? devices;

  @override
  String get name => 'page_broker';

  @override
  Map<String, String> get props => {
    'result': result.wire,
    if (answered != null) 'answered': answered!.name,
    if (devices != null)
      'devices': bucket(
        devices!,
        const [0],
        ranges: const [(1, 5), (6, 20)],
        top: '21+',
      ),
  };
}

/// The 14-day Pro trial (3.6, pro-trial-360.md §5): started (from where,
/// the Home's platform, the install's first-open week), declined (the
/// offer), a feature used (once each), the ending card shown, ended, or
/// kept (Pro bought while it ran or within a week after).
enum ProTrialStep {
  started('started'),
  declined('declined'),
  used('used'),
  endingShown('ending_shown'),
  ended('ended'),
  kept('kept');

  const ProTrialStep(this.wire);
  final String wire;
}

class ProTrialEvent extends AnalyticsEvent {
  const ProTrialEvent(this.step, {this.from, this.hub, this.week, this.what});

  final ProTrialStep step;
  final String? from;
  final String? hub;
  final String? week;
  final String? what;

  @override
  String get name => 'pro_trial';

  @override
  Map<String, String> get props => {
    'step': step.wire,
    if (from != null) 'from': from!,
    if (hub != null) 'hub': hub!,
    if (week != null) 'week': week!,
    if (what != null) 'what': what!,
  };
}

/// A row of the dashboards' ⊕ Add menu (3.9, add-menu-device-pages.md §1).
enum AddMenuItem {
  device('device'),
  scene('scene'),
  automation('automation'),
  dashboard('dashboard'),
  shareHome('share_home'),
  addHome('add_home');

  const AddMenuItem(this.wire);
  final String wire;
}

class AddMenuEvent extends AnalyticsEvent {
  const AddMenuEvent(this.item);

  final AddMenuItem item;

  @override
  String get name => 'add_menu';

  @override
  Map<String, String> get props => {'item': item.wire};
}

/// A row of the dashboards' ⋯ menu (3.9, §2), Settings included: the read
/// in §4 asks whether Settings is still found there.
enum MoreMenuItem {
  edit('edit'),
  wall('wall'),
  exportImport('export_import'),
  settings('settings');

  const MoreMenuItem(this.wire);
  final String wire;
}

class MoreMenuEvent extends AnalyticsEvent {
  const MoreMenuEvent(this.item);

  final MoreMenuItem item;

  @override
  String get name => 'more_menu';

  @override
  Map<String, String> get props => {'item': item.wire};
}

/// Settings was opened (3.9, §4): from a tab's gear, the dashboards' ⋯
/// menu, or the home switcher's Manage homes.
enum SettingsFrom { gear, more, switcher }

class SettingsOpened extends AnalyticsEvent {
  const SettingsOpened(this.from);

  final SettingsFrom from;

  @override
  String get name => 'settings_opened';

  @override
  Map<String, String> get props => {'from': from.name};
}

/// How a pairing screen ended (3.9, add-menu-device-pages.md §4).
enum PairOutcome {
  /// At least one device was Ready.
  joined,

  /// The time ran out with none Ready or failed (one may still have been
  /// joining; a Try again after it doesn't undo this).
  nothing,

  /// None was Ready, and at least one device failed its interview.
  failed,

  /// Left before the time ran out, with none Ready or failed (one may
  /// still have been joining).
  stopped,
}

/// The full-screen pairing (3.9, §3–4) was left: once per screen, with
/// [added] whether its Add to dashboard made a tile. A gate's Set up makes
/// a tile without it: no.
class PairEvent extends AnalyticsEvent {
  const PairEvent({required this.outcome, required this.added});

  final PairOutcome outcome;
  final bool added;

  @override
  String get name => 'pair';

  @override
  Map<String, String> get props => {
    'outcome': outcome.name,
    'added': added ? 'yes' : 'no',
  };
}

/// The Zigbee network map (3.13.0, docs/design/network-map.md): the screen
/// was opened, a scan was asked for, how it ended, and the picture was
/// shared. Counts in buckets only: no names, no addresses.
enum NetworkMapStep {
  opened,
  scanStarted,
  scanDone,
  scanFailed,
  shared,

  /// The star ask was shown (once per install) / its button was tapped.
  starShown,
  starOpened,
}

class NetworkMapEvent extends AnalyticsEvent {
  const NetworkMapEvent(
    this.step, {
    this.cached,
    this.demo,
    this.first,
    this.nodes,
    this.took,
    this.routersFailed,
    this.unconnected,
    this.why,
    this.result,
  });

  final NetworkMapStep step;

  /// opened: a map from before was shown at once.
  final bool? cached;

  /// opened: the demo home's sample map.
  final bool? demo;

  /// scanStarted: the first scan (nothing kept), or Refresh.
  final bool? first;

  /// scanDone: buckets from networkMapNodesBucket and the like.
  final String? nodes;
  final String? took;
  final String? routersFailed;
  final String? unconnected;

  /// scanFailed: error, no_answer, offline or dropped.
  final String? why;

  /// shared: opened or failed.
  final String? result;

  @override
  String get name => 'network_map';

  @override
  Map<String, String> get props => {
    'step': _snake(step.name),
    if (cached != null) 'cached': cached! ? 'yes' : 'no',
    if (demo != null) 'demo': demo! ? 'yes' : 'no',
    if (first != null) 'from': first! ? 'first' : 'refresh',
    if (nodes != null) 'nodes': nodes!,
    if (took != null) 'took': took!,
    if (routersFailed != null) 'routers_failed': routersFailed!,
    if (unconnected != null) 'unconnected': unconnected!,
    if (why != null) 'why': why!,
    if (result != null) 'result': result!,
  };
}

/// What MET Norway said that the owner must see before cards go blank
/// (weather-card.md, "Measuring"): a 203 (this API version is deprecated) or
/// a 403 (blocked).
enum WeatherSourceIssue { deprecated, blocked }

/// Sent at most once per process per local day for each issue. No town,
/// coordinates or temperatures.
class WeatherSource extends AnalyticsEvent {
  const WeatherSource(this.issue);

  final WeatherSourceIssue issue;

  @override
  String get name => 'weather_source';

  @override
  Map<String, String> get props => {'issue': issue.name};
}

/// The weather card was drawn (weather-card.md, "Measuring"): at most once
/// per process per local day, also on its 30-minute tick, so a wall tablet
/// left on for weeks counts once a day. Only the form; no town, coordinates
/// or temperatures.
class WeatherShown extends AnalyticsEvent {
  const WeatherShown(this.form);

  final FormFactor form;

  @override
  String get name => 'weather_shown';

  @override
  Map<String, String> get props => {'form': form.name};
}
