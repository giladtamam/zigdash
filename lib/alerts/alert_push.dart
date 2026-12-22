import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show Locale;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unifiedpush_platform_interface/unifiedpush_platform_interface.dart';

import '../core/l10n/app_l10n.dart';
import '../features/people/people_homes.dart' show peopleHomeName;
import '../features/people/people_notice.dart';
import '../features/people/people_tap.dart';
import 'alert_event.dart';

/// Where this phone's notifications come from (docs/design/alerts-2.3.md,
/// "Notifications on this phone").
enum PushAvailability {
  /// Google's push, with ZigDash as its own distributor.
  push,

  /// No Google services: only the ntfy fallback can reach this phone.
  none,
}

/// A tap on an alert's notification: the writing phone's Home id, the
/// device, the Home's name (it finds the Home when the id isn't this
/// phone's) and the alert's kind (a gate notice opens the gate's history;
/// an ownership move, its cancel screen).
class AlertTap {
  const AlertTap(this.connectionId, this.ieee, this.home,
      [this.kind, this.masked, this.effective]);

  final String connectionId;
  final String? ieee;
  final String home;

  /// Null on a notification shown by a version before the kind was kept.
  final String? kind;

  /// An ownership move's masked number and date (ms), from its kind
  /// segment (people P19).
  final String? masked;
  final int? effective;

  /// The notification's payload `id|ieee|home|kind` (three parts before
  /// gate notices); null when it has no Home. A move's kind segment also
  /// carries its fields, `kind;masked;effective`: never in a `|` part of
  /// its own, since the Home's name may hold one.
  static AlertTap? parse(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    final parts = payload.split('|');
    if (parts.length < 2 || parts[0].isEmpty) return null;
    final ieee = parts[1].isEmpty ? null : parts[1];
    if (parts.length < 4) {
      return AlertTap(parts[0], ieee, parts.length > 2 ? parts[2] : '');
    }
    final segment = parts.last.split(';');
    final kind = segment.first;
    final masked =
        segment.length > 1 && segment[1].isNotEmpty ? segment[1] : null;
    return AlertTap(
      parts[0],
      ieee,
      parts.sublist(2, parts.length - 1).join('|'),
      kind.isEmpty ? null : kind,
      masked,
      segment.length > 2 ? AlertEvent.effectiveMs(int.tryParse(segment[2])) : null,
    );
  }

  /// The payload [parse] reads.
  static String payload(String? connectionId, AlertEvent event) {
    var kind = event.kind;
    if (AlertEvent.moveKinds.contains(kind)) {
      final ms = event.effective?.millisecondsSinceEpoch;
      kind = '$kind;${event.masked ?? ''};${ms ?? ''}';
    }
    return '${connectionId ?? ''}|${event.device ?? ''}|${event.home}|$kind';
  }
}

/// A registration's endpoint and keys, as the hub needs them.
class PushRegistration {
  const PushRegistration(
      {required this.endpoint, required this.p256dh, required this.auth});
  final String endpoint;
  final String p256dh;
  final String auth;
  Map<String, String> toJson() =>
      {'endpoint': endpoint, 'p256dh': p256dh, 'auth': auth};
  static PushRegistration? fromJson(String? raw) {
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map;
      return PushRegistration(
          endpoint: j['endpoint'] as String,
          p256dh: j['p256dh'] as String,
          auth: j['auth'] as String);
    } catch (_) {
      return null;
    }
  }
}

/// The phone side of alerts: registers with Google's push (UnifiedPush,
/// ZigDash being its own distributor, so no second app), and shows each
/// push as a ZigDash notification, also when the push starts the app
/// headless (`--unifiedpush-bg`). One registration per Home, since each
/// Home has its own keys.
abstract final class AlertPush {
  static const _phoneIdKey = 'alerts.phone.id';
  static String _endpointKey(String connectionId) =>
      'alerts.endpoint.$connectionId';
  static String _failedKey(String connectionId) =>
      'alerts.failed.$connectionId';
  static const urgentChannel = 'alerts';
  static const noticeChannel = 'notices';

  /// ZigGate people's one registration (people P15), made with the
  /// verifier's key rather than a Home's: its notices aren't a Home's alerts.
  static const peopleInstance = 'people';
  static const peopleChannel = 'people';
  static const _peopleEndpointKey = 'people.push.endpoint';

  static final _notes = FlutterLocalNotificationsPlugin();
  static SharedPreferences? _prefs;
  static bool _ready = false;

  /// A Home's registration arrived or changed: (connectionId, registration).
  static final endpoints =
      StreamController<(String, PushRegistration)>.broadcast();

  /// People's registration arrived or changed.
  static final peopleEndpoints = StreamController<PushRegistration>.broadcast();

  /// A notification was tapped while the app runs.
  static final taps = StreamController<AlertTap>.broadcast();

  /// A People notification was tapped while the app runs
  /// (people-navigation.md, change 7).
  static final peopleTaps = StreamController<PeopleTap>.broadcast();

  static bool get available => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Sets up notifications and the push callbacks. In the headless start
  /// ([background]) only messages matter.
  static Future<void> init(SharedPreferences prefs,
      {required bool background}) async {
    if (!available || _ready) return;
    _prefs = prefs;
    _ready = true;
    await _notes.initialize(
      settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_shortcut_tile')),
      onDidReceiveNotificationResponse: (r) {
        final t = AlertTap.parse(r.payload);
        if (t != null) taps.add(t);
        final p = PeopleTap.parse(r.payload);
        if (p != null) peopleTaps.add(p);
      },
    );
    final push = UnifiedPushPlatform.instance;
    await push.initializeCallback(
      onNewEndpoint: (endpoint, instance) {
        final conn = _connectionOf(instance);
        final keys = endpoint.pubKeySet;
        if (instance == peopleInstance && keys != null) {
          final reg = PushRegistration(endpoint: endpoint.url, p256dh: keys.pubKey, auth: keys.auth);
          prefs.setString(_peopleEndpointKey, jsonEncode(reg.toJson()));
          peopleEndpoints.add(reg);
          return;
        }
        if (conn == null || keys == null) return;
        final reg = PushRegistration(
            endpoint: endpoint.url, p256dh: keys.pubKey, auth: keys.auth);
        prefs.setString(_endpointKey(conn), jsonEncode(reg.toJson()));
        prefs.remove(_failedKey(conn));
        endpoints.add((conn, reg));
      },
      onRegistrationFailed: (reason, instance) {
        final conn = _connectionOf(instance);
        if (conn != null) prefs.setString(_failedKey(conn), reason.name);
        debugPrint('alerts: registration failed: $reason');
      },
      onUnregistered: (instance) {
        if (instance == peopleInstance) prefs.remove(_peopleEndpointKey);
        final conn = _connectionOf(instance);
        if (conn != null) prefs.remove(_endpointKey(conn));
      },
      onMessage: (message, instance) async {
        if (instance == peopleInstance) {
          final notice = PeoplePushNotice.decode(utf8.decode(message.content, allowMalformed: true));
          if (notice == null || !message.decrypted) {
            debugPrint('people: unreadable push');
            return;
          }
          return showPeople(notice);
        }
        final event = AlertEvent.decode(
            utf8.decode(message.content, allowMalformed: true));
        if (event == null || !message.decrypted) {
          debugPrint('alerts: unreadable push');
          return;
        }
        await show(event);
      },
    );
    await push.initializeOnTempUnavailable((_) {});
    if (background) return;
    await _channels();
  }

  /// This phone's own name for Home [connectionId], for notification titles.
  static Future<void> rememberHomeName(
          SharedPreferences prefs, String connectionId, String name) =>
      prefs.setString('alerts.home.$connectionId', name);

  /// Another phone's id for the same Home, as it appears in pushes.
  static Future<void> rememberAlias(
          SharedPreferences prefs, String theirId, String connectionId) =>
      prefs.setString('alerts.alias.$theirId', connectionId);

  /// Our id for the Home a push names, and our name for it.
  static (String?, String?) homeOf(SharedPreferences? prefs, String? pushedId) {
    if (prefs == null || pushedId == null) return (pushedId, null);
    final id = prefs.getString('alerts.alias.$pushedId') ?? pushedId;
    return (id, prefs.getString('alerts.home.$id'));
  }

  /// This phone's id in a Home's config if it has one yet (never makes
  /// one: a phone without it is in no Home's config).
  static String? knownPhoneId(SharedPreferences prefs) =>
      prefs.getString(_phoneIdKey);

  /// This phone's id in a Home's config, made once.
  static String phoneId(SharedPreferences prefs) {
    var id = prefs.getString(_phoneIdKey);
    if (id == null) {
      final r = Random.secure();
      id = List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
      prefs.setString(_phoneIdKey, id);
    }
    return id;
  }

  /// "Galaxy S24 FE", for the Home's list of phones.
  static Future<String> phoneName() async {
    try {
      final a = await DeviceInfoPlugin().androidInfo;
      return a.model.isEmpty ? 'Android' : a.model;
    } catch (_) {
      return 'Android';
    }
  }

  static Future<PushAvailability> availability() async {
    if (!available) return PushAvailability.none;
    try {
      final own = (await PackageInfo.fromPlatform()).packageName;
      final list = await UnifiedPushPlatform.instance.getDistributors(const []);
      return list.contains(own) ? PushAvailability.push : PushAvailability.none;
    } on UnimplementedError {
      return PushAvailability.none; // no push plugin (tests, other platforms)
    } on MissingPluginException {
      return PushAvailability.none;
    }
  }

  static Future<bool> askPermission() async {
    final android = _notes.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? false;
  }

  /// Registers this phone for [connectionId]'s alerts with the Home's VAPID
  /// public key. The endpoint comes back on [endpoints].
  static Future<void> register(String connectionId, String vapidPublicKey) async {
    try {
      final own = (await PackageInfo.fromPlatform()).packageName;
      final push = UnifiedPushPlatform.instance;
      await push.saveDistributor(own);
      await push.register(_instance(connectionId), const [], null, vapidPublicKey);
    } on UnimplementedError {
      // No push plugin (tests, other platforms).
    } on MissingPluginException {
      // Same.
    }
  }

  static Future<void> unregister(String connectionId) async {
    try {
      await UnifiedPushPlatform.instance.unregister(_instance(connectionId));
    } on UnimplementedError {
      // No push plugin (tests, other platforms).
    } on MissingPluginException {
      // Same.
    }
    await _prefs?.remove(_endpointKey(connectionId));
  }

  /// Registers this phone for People's notices with the verifier's VAPID
  /// public key. The endpoint comes back on [peopleEndpoints].
  static Future<void> registerPeople(String vapidPublicKey) async {
    try {
      final own = (await PackageInfo.fromPlatform()).packageName;
      final push = UnifiedPushPlatform.instance;
      await push.saveDistributor(own);
      await push.register(peopleInstance, const [], null, vapidPublicKey);
    } on UnimplementedError {
      // No push plugin (tests, other platforms).
    } on MissingPluginException {
      // Same.
    }
  }

  static Future<void> unregisterPeople() async {
    try {
      await UnifiedPushPlatform.instance.unregister(peopleInstance);
    } on UnimplementedError {
      // No push plugin (tests, other platforms).
    } on MissingPluginException {
      // Same.
    }
    await _prefs?.remove(_peopleEndpointKey);
  }

  /// People's registration on this phone, if any.
  static PushRegistration? peopleRegistration(SharedPreferences prefs) =>
      PushRegistration.fromJson(prefs.getString(_peopleEndpointKey));

  /// The registration this phone holds for [connectionId], if any.
  static PushRegistration? registration(SharedPreferences prefs, String connectionId) =>
      PushRegistration.fromJson(prefs.getString(_endpointKey(connectionId)));

  static String? registrationFailure(SharedPreferences prefs, String connectionId) =>
      prefs.getString(_failedKey(connectionId));

  /// If the app was started by a tap on a notification.
  static Future<AlertTap?> takeLaunchTap() async {
    if (!available) return null;
    final d = await _notes.getNotificationAppLaunchDetails();
    if (d == null || !d.didNotificationLaunchApp) return null;
    return AlertTap.parse(d.notificationResponse?.payload);
  }

  /// If the app was started by a tap on a People notification.
  static Future<PeopleTap?> takeLaunchPeopleTap() async {
    if (!available) return null;
    final d = await _notes.getNotificationAppLaunchDetails();
    if (d == null || !d.didNotificationLaunchApp) return null;
    return PeopleTap.parse(d.notificationResponse?.payload);
  }

  /// Shows [event] as a ZigDash notification in the app's language.
  static Future<void> show(AlertEvent event) async {
    final prefs = _prefs;
    final code = prefs?.getString('locale');
    final l10n = appL10n(code == null || code.isEmpty ? null : Locale(code));
    // People's dates (a move's), also in a headless start.
    await initializeDateFormatting(l10n.localeName);
    final urgent = event.urgent;
    final (homeId, homeName) = homeOf(prefs, event.connectionId);
    await _channels();
    await _notes.show(
      id: notificationId(homeId, event),
      title: homeName ?? (event.home.isEmpty ? 'ZigDash' : event.home),
      body: event.text(l10n, oneHome: true),
      payload: AlertTap.payload(homeId, event),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          urgent ? urgentChannel : noticeChannel,
          urgent ? l10n.alertsChannel : l10n.noticesChannel,
          channelDescription:
              urgent ? l10n.alertsChannelDescription : l10n.noticesChannelDescription,
          importance: urgent ? Importance.max : Importance.high,
          priority: urgent ? Priority.max : Priority.high,
          category: urgent ? AndroidNotificationCategory.alarm : AndroidNotificationCategory.status,
          when: event.at.millisecondsSinceEpoch,
        ),
      ),
    );
  }

  /// [event]'s notification id: an ownership move's (and its cancel's) from
  /// the Home and the move's date, so a cancel replaces only its own move;
  /// any other device alert stably from Home + device + kind + property +
  /// direction (so a cleared alarm replaces its alarm across headless restarts
  /// and multiple limits on one sensor keep distinct notifications); otherwise
  /// by its time.
  static int notificationId(String? homeId, AlertEvent event) {
    final effective = event.effective;
    if (AlertEvent.moveKinds.contains(event.kind) && effective != null) {
      final ms = effective.millisecondsSinceEpoch;
      return _stableId('move|${homeId ?? ''}|$ms');
    }
    if (event.device != null) {
      return _stableId(
          'alert|${homeId ?? ''}|${event.device}|${event.kind}|${event.property ?? ''}|${event.direction ?? ''}');
    }
    return event.at.millisecondsSinceEpoch ~/ 1000;
  }

  /// FNV-1a of [text], 31 bits: the same in every isolate and run, unlike
  /// Object.hash, so a cancel shown days later still finds its move.
  static int _stableId(String text) {
    var h = 0x811c9dc5;
    for (final b in utf8.encode(text)) {
      h = ((h ^ b) * 0x01000193) & 0xffffffff;
    }
    return h & 0x7fffffff;
  }

  /// Shows a People notice; titled by the people Home's name when this
  /// phone keeps one. A tap opens People on its hub ([PeopleTap]).
  static Future<void> showPeople(PeoplePushNotice notice) async {
    final prefs = _prefs;
    final code = prefs?.getString('locale');
    final l10n = appL10n(code == null || code.isEmpty ? null : Locale(code));
    // A move's date, also in a headless start.
    await initializeDateFormatting(l10n.localeName);
    await _channels();
    await _notes.show(
      id: Object.hash(notice.kind, notice.home, notice.at) & 0x7fffffff,
      title: peopleHomeName(prefs, notice.home) ?? 'ZigDash',
      body: notice.text(l10n),
      // A tap opens People on its hub (people-navigation.md, change 7).
      payload: PeopleTap.payload(notice),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          peopleChannel,
          l10n.peopleNoticesChannel,
          channelDescription: l10n.peopleNoticesChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.status,
          when: notice.at.millisecondsSinceEpoch,
        ),
      ),
    );
  }

  static Future<void> _channels() async {
    final prefs = _prefs;
    final code = prefs?.getString('locale');
    final l10n = appL10n(code == null || code.isEmpty ? null : Locale(code));
    final android = _notes.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    await android.createNotificationChannel(AndroidNotificationChannel(
        urgentChannel, l10n.alertsChannel,
        description: l10n.alertsChannelDescription, importance: Importance.max));
    await android.createNotificationChannel(AndroidNotificationChannel(
        noticeChannel, l10n.noticesChannel,
        description: l10n.noticesChannelDescription, importance: Importance.high));
    await android.createNotificationChannel(AndroidNotificationChannel(
        peopleChannel, l10n.peopleNoticesChannel,
        description: l10n.peopleNoticesChannelDescription, importance: Importance.high));
  }

  static String _instance(String connectionId) => 'alerts:$connectionId';
  static String? _connectionOf(String instance) =>
      instance.startsWith('alerts:') ? instance.substring(7) : null;
}
