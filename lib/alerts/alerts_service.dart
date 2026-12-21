import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/router/routes.dart';
import '../data/database/database.dart';
import '../features/settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import '../l10n/app_localizations.dart';
import '../mqtt/endpoint.dart';
import '../mqtt/mqtt_manager.dart';
import '../mqtt/providers/mqtt_manager_provider.dart';
import '../shortcuts/shortcut_service.dart' show appChannel;
import 'alert_push.dart';
import 'alerts_config.dart';

/// What the hub answered to a test notification.
class AlertTestResult {
  const AlertTestResult(
      {required this.ok, this.status, this.body, this.timedOut = false});
  final bool ok;
  final int? status;
  final String? body;
  final bool timedOut;
}

/// Result of attempting to save and publish an alerts change.
enum AlertPublishStatus { ok, away, offline }

/// Keeps a Home's alerts config (docs/design/alerts-2.3.md,
/// docs/design/alert-limits.md): this phone's copy in the database, and the
/// retained copies on the broker (`zigdash/alerts/config` for v1 and
/// `zigdash/alerts/rules` for v2). Registers this phone for pushes and puts
/// its endpoint into the config.
class AlertsService {
  AlertsService(this._db, this._prefs, this._managerOf);

  final AppDatabase _db;
  final SharedPreferences _prefs;
  final Future<MqttManager?> Function(String connectionId) _managerOf;

  /// Per-Home async serialization for leaf SQLite read-modify-write ops, so
  /// back-to-back retained messages on `config` and `rules` cannot race.
  final _queues = <String, Future<void>>{};

  /// Retained `zigdash/alerts/rules` payload received before `config` arrived
  /// on a fresh phone (no local row yet); applied as soon as `config` arrives.
  final _pendingRules = <String, String>{};

  Future<T> _serialized<T>(String connectionId, Future<T> Function() fn) {
    final prev = _queues[connectionId] ?? Future<void>.value();
    final next = prev.catchError((Object _) {}).then((_) => fn());
    _queues[connectionId] = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  String get phoneId => AlertPush.phoneId(_prefs);

  Future<AlertsConfig?> load(String connectionId) async {
    final row = await (_db.select(_db.alertConfigs)
          ..where((t) => t.connectionId.equals(connectionId)))
        .getSingleOrNull();
    return row == null ? null : AlertsConfig.decode(row.config);
  }

  /// Where a device page's Notify me… goes: the alert editor, or the
  /// Alerts screen first while alerts aren't set up on this Home.
  Future<String> notifyMeLocation(
          String connectionId, String kind, String ieee) async =>
      await load(connectionId) == null
          ? Routes.homeAlertsFor(connectionId, kind, ieee)
          : Routes.homeAlertFor(connectionId, kind, ieee);

  Stream<AlertsConfig?> watch(String connectionId) =>
      (_db.select(_db.alertConfigs)
            ..where((t) => t.connectionId.equals(connectionId)))
          .watchSingleOrNull()
          .map((row) => row == null ? null : AlertsConfig.decode(row.config));

  Future<void> save(AlertsConfig config) async {
    await _db.into(_db.alertConfigs).insertOnConflictUpdate(
        AlertConfigsCompanion.insert(
            connectionId: config.connectionId,
            config: config.encodeLocal(),
            updatedAt: DateTime.now()));
    // The notification's title is this phone's own name for the Home.
    final conn = await (_db.select(_db.connections)
          ..where((c) => c.id.equals(config.connectionId)))
        .getSingleOrNull();
    if (conn != null) {
      await AlertPush.rememberHomeName(_prefs, config.connectionId, conn.name);
    }
  }

  /// The Home's config, made from the Connection on first use (with a fresh
  /// key pair, the Home's name, base topic and this phone's time zone).
  Future<AlertsConfig> ensure(
      String connectionId, AppLocalizations l10n) =>
      _serialized(connectionId, () async {
        final existing = await load(connectionId);
        if (existing != null && existing.vapid != null) return existing;
        final conn = await (_db.select(_db.connections)
              ..where((c) => c.id.equals(connectionId)))
            .getSingle();
        final keys = await _native<Map>('generateVapidKeys');
        final zone = await _native<String>('timeZoneId');
        final config = (existing ??
                AlertsConfig(
                    connectionId: connectionId,
                    home: conn.name,
                    base: conn.z2mBaseTopic ?? 'zigbee2mqtt',
                    timeZone: zone ?? 'UTC'))
            .copyWith(
          vapid: existing?.vapid ??
              VapidKeys.fromJson(Map<String, dynamic>.from(keys ?? {})),
          text: textsFor(l10n),
          v2Text: v2TextsFor(l10n),
        );
        await save(config);
        return config;
      });

  /// The raw-text phrases for ntfy and Pushover (v1), in the app's language.
  static Map<String, String> textsFor(AppLocalizations l10n) => {
        'leak': l10n.alertLeak('{name}'),
        'leakCleared': l10n.alertLeakCleared('{name}'),
        'smoke': l10n.alertSmoke('{name}'),
        'smokeCleared': l10n.alertSmokeCleared('{name}'),
        'opened': l10n.alertOpened('{name}'),
        'battery': l10n.alertBattery('{name}', '{value}'),
        'test': l10n.alertTest,
      };

  /// The raw-text phrases for ntfy and Pushover (v2: CO and reading limits).
  static Map<String, String> v2TextsFor(AppLocalizations l10n) => {
        'co': l10n.alertCo('{name}'),
        'coValue': l10n.alertCoValue('{name}', '{value}'),
        'coCleared': l10n.alertCoCleared('{name}'),
        'limitAbove':
            l10n.alertLimitAbove('{name}', '{reading}', '{value}', '{limit}'),
        'limitBelow':
            l10n.alertLimitBelow('{name}', '{reading}', '{value}', '{limit}'),
      };

  static const _v2TextKeys = {
    'co',
    'coValue',
    'coCleared',
    'limitAbove',
    'limitBelow',
  };

  /// True when [text] already holds every v2 template key.
  static bool hasAllV2Texts(Map<String, String> text) =>
      _v2TextKeys.every((k) => (text[k] ?? '').isNotEmpty);

  Future<(AlertPublishStatus, MqttManager?)> _publishTarget(
      String connectionId) async {
    final mgr = await _managerOf(connectionId);
    // A page home has no Alerts (docs/design/plus-all-z2m.md, Scope):
    // nothing is written, nor saved as if it were.
    if (mgr == null || !mgr.isConnected || mgr.config.viaZ2mPage) {
      return (AlertPublishStatus.offline, null);
    }
    if (mgr.activeEndpoint == MqttEndpoint.relay) {
      return (AlertPublishStatus.away, null);
    }
    return (AlertPublishStatus.ok, mgr);
  }

  /// Publishes the Home's v1 config retained for the hub (`zigdash/alerts/config`).
  /// False when disconnected or away on the relay. Never touches `rules`.
  Future<bool> publish(String connectionId) => publishConfig(connectionId);

  Future<bool> publishConfig(String connectionId) async {
    final config = await load(connectionId);
    final (status, mgr) = await _publishTarget(connectionId);
    if (status != AlertPublishStatus.ok || mgr == null) return false;
    mgr.publishRaw(AlertsConfig.configTopic, config?.encodeV1() ?? '',
        qos: mc.MqttQos.atLeastOnce, retain: true);
    return true;
  }

  /// Publishes the Home's v2 rules retained for the hub (`zigdash/alerts/rules`).
  /// False when disconnected or away on the relay.
  Future<bool> publishRules(String connectionId) async {
    final config = await load(connectionId);
    final (status, mgr) = await _publishTarget(connectionId);
    if (status != AlertPublishStatus.ok || mgr == null) return false;
    mgr.publishRaw(AlertsConfig.rulesTopic, config?.encodeV2() ?? '',
        qos: mc.MqttQos.atLeastOnce, retain: true);
    return true;
  }

  /// Applies [transform] to the latest local config inside [_serialized] and
  /// publishes only `zigdash/alerts/config`. Refuses without mutating SQLite
  /// when away (relay) or offline.
  Future<AlertPublishStatus> mutateConfig(
          String connectionId, AlertsConfig Function(AlertsConfig) transform) =>
      _serialized(connectionId, () async {
        final (status, mgr) = await _publishTarget(connectionId);
        if (status != AlertPublishStatus.ok || mgr == null) return status;
        final current = await load(connectionId);
        if (current == null) return AlertPublishStatus.offline;
        final updated = transform(current);
        await save(updated);
        mgr.publishRaw(AlertsConfig.configTopic, updated.encodeV1(),
            qos: mc.MqttQos.atLeastOnce, retain: true);
        return AlertPublishStatus.ok;
      });

  /// Applies [transform] to the latest local config inside [_serialized] and
  /// publishes only `zigdash/alerts/rules`. Refuses without mutating SQLite
  /// when away (relay) or offline.
  Future<AlertPublishStatus> mutateRules(
          String connectionId, AlertsConfig Function(AlertsConfig) transform) =>
      _serialized(connectionId, () async {
        final (status, mgr) = await _publishTarget(connectionId);
        if (status != AlertPublishStatus.ok || mgr == null) return status;
        final current = await load(connectionId);
        if (current == null) return AlertPublishStatus.offline;
        final updated = transform(current);
        await save(updated);
        mgr.publishRaw(AlertsConfig.rulesTopic, updated.encodeV2(),
            qos: mc.MqttQos.atLeastOnce, retain: true);
        return AlertPublishStatus.ok;
      });

  /// Applies [transform] to the latest local config inside [_serialized] and
  /// publishes both `rules` and `config` (used when an edited rule switches
  /// kind across v1 ↔ v2). Refuses when away or offline.
  Future<AlertPublishStatus> mutateBoth(
          String connectionId, AlertsConfig Function(AlertsConfig) transform) =>
      _serialized(connectionId, () async {
        final (status, mgr) = await _publishTarget(connectionId);
        if (status != AlertPublishStatus.ok || mgr == null) return status;
        final current = await load(connectionId);
        if (current == null) return AlertPublishStatus.offline;
        final updated = transform(current);
        await save(updated);
        mgr.publishRaw(AlertsConfig.rulesTopic, updated.encodeV2(),
            qos: mc.MqttQos.atLeastOnce, retain: true);
        mgr.publishRaw(AlertsConfig.configTopic, updated.encodeV1(),
            qos: mc.MqttQos.atLeastOnce, retain: true);
        return AlertPublishStatus.ok;
      });

  /// Saves [updated] and publishes only `zigdash/alerts/config`. Refuses
  /// without mutating SQLite when away (relay) or offline.
  Future<AlertPublishStatus> commitConfig(
          String connectionId, AlertsConfig updated) =>
      _serialized(connectionId, () async {
        final (status, mgr) = await _publishTarget(connectionId);
        if (status != AlertPublishStatus.ok || mgr == null) return status;
        await save(updated);
        mgr.publishRaw(AlertsConfig.configTopic, updated.encodeV1(),
            qos: mc.MqttQos.atLeastOnce, retain: true);
        return AlertPublishStatus.ok;
      });

  /// Saves [updated] and publishes only `zigdash/alerts/rules`. Refuses
  /// without mutating SQLite when away (relay) or offline.
  Future<AlertPublishStatus> commitRules(
          String connectionId, AlertsConfig updated) =>
      _serialized(connectionId, () async {
        final (status, mgr) = await _publishTarget(connectionId);
        if (status != AlertPublishStatus.ok || mgr == null) return status;
        await save(updated);
        mgr.publishRaw(AlertsConfig.rulesTopic, updated.encodeV2(),
            qos: mc.MqttQos.atLeastOnce, retain: true);
        return AlertPublishStatus.ok;
      });

  /// Saves [updated] and publishes both `config` and `rules` (used when an
  /// edited rule switches kind across v1 ↔ v2). Refuses when away or offline.
  Future<AlertPublishStatus> commitBoth(
          String connectionId, AlertsConfig updated) =>
      _serialized(connectionId, () async {
        final (status, mgr) = await _publishTarget(connectionId);
        if (status != AlertPublishStatus.ok || mgr == null) return status;
        await save(updated);
        mgr.publishRaw(AlertsConfig.rulesTopic, updated.encodeV2(),
            qos: mc.MqttQos.atLeastOnce, retain: true);
        mgr.publishRaw(AlertsConfig.configTopic, updated.encodeV1(),
            qos: mc.MqttQos.atLeastOnce, retain: true);
        return AlertPublishStatus.ok;
      });

  /// Clears any orphaned retained `zigdash/alerts/rules` (for example after an
  /// older phone turned alerts off), clears `_pendingRules`, and empties local
  /// `v2Alerts` if a row exists. Checks connectivity before mutating state.
  Future<AlertPublishStatus> clearRules(String connectionId) =>
      _serialized(connectionId, () async {
        final (status, mgr) = await _publishTarget(connectionId);
        if (status != AlertPublishStatus.ok || mgr == null) return status;
        _pendingRules.remove(connectionId);
        final local = await load(connectionId);
        if (local != null && local.v2Alerts.isNotEmpty) {
          await save(local.copyWith(v2Alerts: const []));
        }
        mgr.publishRaw(
            AlertsConfig.rulesTopic, '{"version":2,"text":{},"alerts":[]}',
            qos: mc.MqttQos.atLeastOnce, retain: true);
        return AlertPublishStatus.ok;
      });

  /// Turns alerts off for the Home: clears both `rules` and `config` on the
  /// broker and deletes the local row. Refuses while away or offline so we
  /// never drop local state while leaving the hub firing.
  Future<AlertPublishStatus> turnOff(String connectionId) async {
    final status = await _serialized(connectionId, () async {
      final (s, mgr) = await _publishTarget(connectionId);
      if (s != AlertPublishStatus.ok || mgr == null) return s;
      _pendingRules.remove(connectionId);
      await (_db.delete(_db.alertConfigs)
            ..where((t) => t.connectionId.equals(connectionId)))
          .go();
      // Clear rules first, config second (so hub never sees rules cleared after
      // config, and config remains the last broker publish).
      mgr.publishRaw(AlertsConfig.rulesTopic, '',
          qos: mc.MqttQos.atLeastOnce, retain: true);
      mgr.publishRaw(AlertsConfig.configTopic, '',
          qos: mc.MqttQos.atLeastOnce, retain: true);
      return AlertPublishStatus.ok;
    });
    if (status == AlertPublishStatus.ok) {
      await AlertPush.unregister(connectionId);
    }
    return status;
  }

  bool thisPhoneIn(AlertsConfig config) =>
      config.phones.any((p) => p.id == phoneId);

  /// Registers this phone for the Home's pushes; its endpoint lands in the
  /// config through [onEndpoint] when Google answers. Kept outside
  /// [_serialized] so calling [ensure], [onEndpoint], and [AlertPush.register]
  /// can never re-entrantly deadlock the per-Home queue.
  Future<void> enableThisPhone(
      String connectionId, AppLocalizations l10n) async {
    final config = await ensure(connectionId, l10n);
    final key = config.vapid?.publicKey;
    if (key == null) return;
    final known = AlertPush.registration(_prefs, connectionId);
    if (known != null) await onEndpoint(connectionId, known);
    await AlertPush.register(connectionId, key);
  }

  Future<void> disableThisPhone(String connectionId) async {
    await _serialized(connectionId, () async {
      final config = await load(connectionId);
      if (config != null) {
        await save(config.withoutPhone(phoneId));
        await publishConfig(connectionId);
      }
    });
    await AlertPush.unregister(connectionId);
  }

  /// A registration arrived: put this phone into the Home's config.
  Future<void> onEndpoint(String connectionId, PushRegistration reg) =>
      _serialized(connectionId, () async {
        final config = await load(connectionId);
        if (config == null) return;
        final mine = config.phones.where((p) => p.id == phoneId).firstOrNull;
        if (mine != null &&
            mine.endpoint == reg.endpoint &&
            mine.p256dh == reg.p256dh &&
            mine.auth == reg.auth) {
          return;
        }
        await save(config.withPhone(AlertPhone(
            id: phoneId,
            name: mine?.name ?? await AlertPush.phoneName(),
            endpoint: reg.endpoint,
            p256dh: reg.p256dh,
            auth: reg.auth)));
        await publishConfig(connectionId);
      });

  /// The broker's retained v1 config arrived (maybe from another phone): take
  /// it as the truth, keeping this phone's own entry and local v2 rules.
  Future<void> onRetained(String connectionId, String raw) =>
      _serialized(connectionId, () => _applyRetainedConfig(connectionId, raw));

  Future<void> _applyRetainedConfig(String connectionId, String raw) async {
    final retained = AlertsConfig.decode(raw);
    final local = await load(connectionId);
    // Pushes name the Home by the writing phone's id: map it to ours.
    if (retained != null && retained.connectionId != connectionId) {
      await AlertPush.rememberAlias(_prefs, retained.connectionId, connectionId);
    }
    if (retained == null) {
      // Another phone turned alerts off.
      _pendingRules.remove(connectionId);
      if (local != null) {
        await (_db.delete(_db.alertConfigs)
              ..where((t) => t.connectionId.equals(connectionId)))
            .go();
      }
      return;
    }
    // The broker's copy carries the Home id of the phone that wrote it; here
    // it lives under this phone's id for the same Home.
    var merged = (local ??
            AlertsConfig(
                connectionId: connectionId,
                home: retained.home,
                base: retained.base,
                timeZone: retained.timeZone))
        .mergedFrom(retained, myPhoneId: phoneId);
    final pending = _pendingRules.remove(connectionId);
    if (pending != null) {
      final v2 = AlertsConfig.decodeV2(pending);
      if (v2 != null) {
        merged = merged.copyWith(
          v2Alerts: v2.alerts,
          v2Text: v2.text.isEmpty ? merged.v2Text : v2.text,
        );
      }
    }
    if (local == null || merged.encodeLocal() != local.encodeLocal()) {
      await save(merged);
    }
  }

  /// The broker's retained v2 rules (`zigdash/alerts/rules`) arrived: merge
  /// them into this phone's local copy, or buffer until `config` arrives.
  Future<void> onRetainedV2(String connectionId, String raw) =>
      _serialized(connectionId, () => _applyRetainedV2(connectionId, raw));

  Future<void> _applyRetainedV2(String connectionId, String raw) async {
    final v2 = AlertsConfig.decodeV2(raw);
    if (v2 == null) return;
    final local = await load(connectionId);
    if (local == null) {
      _pendingRules[connectionId] = raw;
      return;
    }
    final updated = local.copyWith(
      v2Alerts: v2.alerts,
      v2Text: v2.text.isEmpty ? local.v2Text : v2.text,
    );
    if (updated.encodeLocal() != local.encodeLocal()) await save(updated);
  }

  /// Follows the broker's retained copies of both `zigdash/alerts/config` and
  /// `zigdash/alerts/rules` while the Home is connected, so another phone's
  /// changes reach this one. Keeps subscribing while on relay so switching
  /// back to direct Wi-Fi at home syncs automatically; battery-text repair
  /// republishes only on a direct connection.
  Future<StreamSubscription<Object?>?> followRetained(
      String connectionId) async {
    final mgr = await _managerOf(connectionId);
    if (mgr == null) return null;
    // A page home has no Alerts (docs/design/plus-all-z2m.md, Scope):
    // nothing is subscribed there.
    if (mgr.config.viaZ2mPage) return null;
    final controller = StreamController<Object?>();
    final subConfig = mgr.subscribe(AlertsConfig.configTopic).listen((m) {
      final repaired =
          m.connectionGeneration >= 0 && mgr.activeEndpoint != MqttEndpoint.relay
              ? repairBatteryText(m.payload)
              : null;
      unawaited(_followedConfig(connectionId, repaired ?? m.payload,
          republish: repaired != null));
    });
    final subRules = mgr.subscribe(AlertsConfig.rulesTopic).listen((m) {
      unawaited(onRetainedV2(connectionId, m.payload));
    });
    controller.onCancel = () async {
      await subConfig.cancel();
      await subRules.cancel();
      mgr.unsubscribe(AlertsConfig.configTopic);
      mgr.unsubscribe(AlertsConfig.rulesTopic);
    };
    return controller.stream.listen(null);
  }

  Future<void> _followedConfig(String connectionId, String raw,
      {required bool republish}) =>
      _serialized(connectionId, () async {
        await _applyRetainedConfig(connectionId, raw);
        if (republish) await publishConfig(connectionId);
      });

  /// [raw] with its battery text put back when it is some language's
  /// default with `{value}` erased (the template bug before 3.10.3), in
  /// that same language; null when there is nothing to repair (a custom
  /// text, a whole one, or no config).
  static String? repairBatteryText(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      final text = j['text'];
      if (text is! Map) return null;
      final battery = text['battery'];
      if (battery is! String || battery.contains('{value}')) return null;
      for (final locale in AppLocalizations.supportedLocales) {
        final l10n = lookupAppLocalizations(locale);
        if (battery == l10n.alertBattery('{name}', '')) {
          text['battery'] = l10n.alertBattery('{name}', '{value}');
          return jsonEncode(j);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Asks the hub to push a test alert to this phone and waits for its
  /// answer on the result topic.
  Future<AlertTestResult> sendTest(String connectionId,
      {Duration within = const Duration(seconds: 15)}) async {
    final mgr = await _managerOf(connectionId);
    if (mgr == null || !mgr.isConnected) {
      return const AlertTestResult(ok: false);
    }
    final answer = Completer<AlertTestResult>();
    final sub = mgr.subscribe(AlertsConfig.testResultTopic).listen((m) {
      if (m.payload.isEmpty || answer.isCompleted) return;
      try {
        final j = jsonDecode(m.payload) as Map;
        if (j['phone'] != null && j['phone'] != phoneId) return;
        answer.complete(AlertTestResult(
            ok: j['ok'] == true,
            status: (j['status'] as num?)?.toInt(),
            body: j['body'] as String?));
      } catch (_) {}
    });
    try {
      mgr.publishRaw(AlertsConfig.testTopic, jsonEncode({'phone': phoneId}),
          qos: mc.MqttQos.atLeastOnce);
      return await answer.future.timeout(within,
          onTimeout: () =>
              const AlertTestResult(ok: false, timedOut: true));
    } finally {
      unawaited(sub.cancel());
      mgr.unsubscribe(AlertsConfig.testResultTopic);
    }
  }

  Future<T?> _native<T>(String method) async {
    try {
      return await appChannel.invokeMethod<T>(method);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

final alertsServiceProvider = Provider<AlertsService>((ref) => AlertsService(
      ref.watch(appDatabaseProvider),
      ref.watch(sharedPreferencesProvider),
      (id) => ref.read(mqttManagerProvider(id).future),
    ));

/// This phone's copy of a Home's alerts config.
final alertsConfigProvider =
    StreamProvider.family<AlertsConfig?, String>((ref, connectionId) =>
        ref.watch(alertsServiceProvider).watch(connectionId));
