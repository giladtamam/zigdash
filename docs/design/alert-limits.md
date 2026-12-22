# CO alarm and reading-limit alerts (plan, rev 3)

Add two alert kinds to ZigDash Alerts:
1. **Carbon monoxide (`co`)** — urgent safety alarm that rings on the phone like leak and smoke, triggered by a Zigbee CO detector's `carbon_monoxide` state (for example, the Moes ZC-HM).
2. **Reading limit (`limit`)** — alert when any readable numeric sensor reading rises above or falls below a limit chosen by the user (for example, VOC, PM2.5, formaldehyde, CO2, CO ppm, temperature or humidity on a Tuya TS0601 air-quality sensor).

**Status:**
- Plan only, on the local branch `plan/alert-limits` (cut from `origin/main` `67bf8562`). Nothing is built.
- Triggered by a German ZigDash user (2026-12-21, app 3.19.0 (172)) asking for preset-limit alarms on a Moes ZC-HM CO detector and a Tuya TS0601 air-quality box. Owner approved fixing it ("We will fix it for him"); a follow-up email is owed to the user once the release is live.
- **Scores (independent reviewer):** rev 1, 6/10; rev 2, 8/10; **rev 3, 9/10** (no blocking issues).
- **What rev 3 changes**, answering rev 2's blocking finding and nits:
  - fixes the re-entrant `_serialized` deadlock by keeping `enableThisPhone` (and `AlertPush.register`/`unregister`) outside `_serialized` so only leaf read-modify-write methods acquire the per-Home queue, plus adds a regression test;
  - makes `clearRules` clear broker retained `rules`, local `v2Alerts`, and `_pendingRules` inside `_serialized` (and runs before `ensure()` in fresh `_setUp()`);
  - routes `ShareAlertsSheet._update` through `commitConfig` for consistent away/offline guarding;
  - evaluates `engineView == null` → `checking` and `needsBroker`/`demo` before `!engineView.connected` in the §4.4 readiness table;
  - cleans up `"— , "` in `push.js` when `hideNames: true` renders `coValue`, and adds `hub/test/chat.test.js:153` to the version-bump list.
- **What rev 2 changes**, answering rev 1's 9 blocking issues and nits:
  - blocks saving, toggling, deleting, and turning off alerts while away (relay) or offline, and checks publish results before mutating local SQLite or popping the editor;
  - replaces `ensureEngine()` (a no-op on an installed outdated Engine) with `installEngineOn(...)` behind an explicit "Update hub" button whenever `report.alerts < 2 && !away`;
  - serializes all `AlertsService` SQLite read-modify-write paths per `connectionId`, adds a composite two-topic unsubscribe handle in `followRetained()`, and keeps subscribing while on relay so returning home syncs automatically;
  - populates `v2Text` in `ensure()` and on v2 rule saves (fixing upgraded users) plus English fallbacks and `hideNames` cleanup in `push.js`;
  - fixes IEEE 754 decimal reset comparisons (`EPS = 1e-9`) and backward hub-clock jumps in `limit` cooldown (`nowMs >= m2.lastAt && ...`);
  - replaces the flawed Node-RED heuristic with an explicit `HubEnginePhase` readiness table, adds immediate `publishState()` on `starting → node_red`, and watches `engineViewProvider` in both `AlertsScreen` and `AlertEditorScreen`;
  - clears orphaned `zigdash/alerts/rules` during fresh `_setUp()` and republishes `rules` in `_install()` when `v2Alerts` is non-empty;
  - wraps `JSON.parse` in `ingest.js` in `try/catch`, keeps v1 `store.index` intact, prevents v2-only devices from polluting v1 `mem`, validates `a.id` and `Object.prototype.hasOwnProperty`, and persists `{ mem, mem2, dead }` across all writers;
  - locks down 3-decimal number/unit formatting (with `_ltr` for RTL), selectable radio-list device picker in `AlertEditorScreen`, `Icons.warning_amber_rounded` for `co`, `AlertsScreen` list title, remaining l10n strings, and all affected existing tests;
  - fixes every file/line citation against `origin/main`.

---

## 1. Scope and what this is not

**In:**
- `co` alert kind (binary `carbon_monoxide`), treated as an urgent alarm alongside `leak` and `smoke` (rings on Android's urgent channel, ntfy priority 5, Pushover emergency priority 2, notifies on start and clear).
- `limit` alert kind (numeric reading `above` or `below` a user-chosen threshold) for any read-only, non-diagnostic top-level numeric sensor expose except `battery` and `linkquality`.
- Automatic hysteresis (deadband) and a 5-minute re-trigger cooldown for `limit` alerts so chatty sensors (such as Tuya TS0601 air-quality boxes that publish several times a second) cannot spam notifications or retained broker writes.
- Backward-compatible storage on a separate retained MQTT topic (`zigdash/alerts/rules`) so older phones in the same Home cannot corrupt new rules when they republish `zigdash/alerts/config`.
- Explicit away/offline publish guards so editing or toggling alerts while on the relay or disconnected never pretends to succeed.
- Hub capability gating (`alerts: 2` and `alerts_runner` in the Engine's state) so the app never lets a user save CO or limit rules onto an older Engine or legacy Node-RED flow that would silently ignore them.
- "Notify me…" shortcut on device pages updated for CO detectors and numeric-only sensors; `carbon_monoxide` added to `DeviceProfile` (`DeviceClass.leakSmoke`) and device tiles; `co`, `formaldehyd`, `formaldehyde`, `pm10`, `aqi` added to automation `_numericTriggers` (with clean reading labels in `automation_text.dart`).
- Deterministic notification IDs so multiple alerts on the same device (e.g. VOC and PM2.5 on one air-quality sensor, or CO and low battery on one detector) never overwrite each other and cleared events reliably replace their alarm across headless restarts.
- All 13 app languages (including German).

**Not in this change:**
- **Editing alerts away from home (over the relay):** the relay deliberately does not carry `zigdash/alerts/*` (`hub/src/engine.js:269-272`, `hub/test/engine.test.js:702`); pushes still deliver anywhere in the world. Editing requires a direct (at-home) connection and says so honestly when away.
- **iOS background pushes:** existing Alerts push delivery is Android (UnifiedPush/FCM) plus ntfy/Pushover; iOS push is separate.
- **Device rename tracking in alerts:** alerts continue to match device state topics via `AlertDevice.topic` (portable between the Engine and Node-RED). Re-saving an alert refreshes its topic, same as v1.
- **Custom hysteresis or repeat timers in the UI:** omitted to keep the editor simple (one action per screen, short chips, no footnotes).
- **Rate-of-change alerts or multi-condition alerts.**
- **Older phones receiving a `co` or `limit` push:** an older app (`<= 3.19.0`) in the same Home still receives pushes from the hub, shows only the device name (`AlertEvent.text` falls through to `_ => name`, `lib/alerts/alert_event.dart:193`), and does not ring (`urgent` checks only `leak` and `smoke`, `lib/alerts/alert_event.dart:159`). Tapping the notification still opens the device page. Once that phone updates, it formats and rings normally.

---

## 2. Where alerts run: ZigDash Engine (and Node-RED in lockstep)

Alerts **already run inside the ZigDash Engine (`hub/zigdash-engine.js`)**:
- `hub/build.mjs:20-33` compiles `node-red/alerts/*.js` directly into `FLOWS.alerts` inside `hub/zigdash-engine.js`.
- `AlertsScreen._install()` (`lib/alerts/alerts_screen.dart:246-268`) installs the Engine via `ensureEngine(..., from: EngineFrom.alerts)`. `NodeRedInstaller` is no longer called for alerts (`lib/features/history/history_service.dart:33` is its only remaining caller).
- `engineViewProvider` (`lib/engine/engine_providers.dart:403-406, 480-495`) silently updates an outdated Engine whenever the phone is at home and connected.
- `node-red/alerts/build.mjs` builds `node-red/alerts-flow.json` from the exact same `node-red/alerts/*.js` files.

**Decision:** Keep the single source of truth in `node-red/alerts/*.js`, wire the new retained topic in both `hub/build.mjs` and `node-red/alerts/build.mjs`, and rebuild both `hub/zigdash-engine.js` and `node-red/alerts-flow.json`.

**Passive-Engine case:** While a legacy Node-RED alerts tab still beats `'online'` on `zigdash/alerts/bridge/state`, the Engine stays passive (`hub/src/engine.js:613-639`, `FLOW_TAKEOVER_MS = 90000` at `:195`) and does not run alerts. A hub with a newly updated Engine can also sit in `passive` for the first 40 s after startup (`FLOW_OBSERVE_MS = 40000` at `hub/src/engine.js:196`) while checking for Node-RED. Section 4.4 handles both cleanly so fresh installs do not flash a false warning while genuine Node-RED conflicts are surfaced immediately.

---

## 3. What exists today (`origin/main` `67bf8562`)

Verified facts and traps in the current code:
1. **Old phones corrupt unknown alert kinds in `zigdash/alerts/config`:**
   - `AlertRule.fromJson` (`lib/alerts/alerts_config.dart:283-294`) maps any unknown `kind` string to `AlertKind.leak` (`AlertKind.values.asNameMap()[j['kind']] ?? AlertKind.leak`) and discards unknown fields.
   - `AlertsConfig.toJson` (`lib/alerts/alerts_config.dart:50-63`) writes only fixed top-level fields (`version`, `connection`, `home`, `base`, `timeZone`, `vapid`, `phones`, `ntfy`, `pushover`, `hideNames`, `text`, `alerts`), discarding any new top-level key.
   - Because every phone runs `followRetained()` (`lib/shortcuts/shortcut_app_bridge.dart:180`) and republishes `AlertsConfig` on push-endpoint refresh (`onEndpoint`, `lib/alerts/alerts_service.dart:156-173`) or any setting change, placing `co` or `limit` inside `zigdash/alerts/config` would let any older phone in the Home turn them into broken `leak` rules or erase them.
2. **Away (relay) and offline edits silently pretend to succeed:**
   - `AlertsService.publish()` (`lib/alerts/alerts_service.dart:114-121`) checks only `mgr.isConnected`, which is `true` over the relay — even though the relay drops `zigdash/alerts/*` (`hub/src/engine.js:255-272`).
   - `AlertsScreen._update()` (`lib/alerts/alerts_screen.dart:214-218`) and `AlertEditorScreen._save()` (`lib/alerts/alert_editor_screen.dart:223-232`) save to SQLite first and ignore the `bool` returned by `publish()`. An away phone (which *does* receive `zigdash/automations/state` over the relay) or offline phone would show a CO alarm as saved and active while the hub never received it.
3. **`ensureEngine()` does not update an already-installed outdated Engine:**
   - `ensureEngine()` (`lib/engine/engine_setup.dart:56`) returns `EngineSetup.ready` immediately whenever `view.installed` is `true` (`lib/engine/engine_providers.dart:121-124`). Updating an older Engine requires calling `installEngineOn(...)` (as `lib/engine/automations_screen.dart:239` and `lib/engine/engine_sheet.dart:230` do).
   - `EngineView` does not expose whether `_updateIfOutdated()` (`lib/engine/engine_providers.dart:405, 480-495`) is running or failed.
4. **Hub `ingest.js` prunes `mem` immediately and lacks `JSON.parse` guard:**
   - `node-red/alerts/ingest.js:13` calls `JSON.parse` without `try/catch`; in `hub/src/engine.js:321-339`, three uncaught errors within an hour set `stoppedSelf = true`, stopping all automations and gates.
   - `node-red/alerts/ingest.js:30-37` deletes every key in `mem` absent from `index` and republishes `zigdash/alerts/state`. Sharing `mem` across two retained topics would let startup arrival order (`config` before `rules`) wipe restored v2 memory.
   - `node-red/alerts/watch.js:18-20, 66` unconditionally initializes `mem[topic] = {}` and `fresh = true` for any watched topic; v2-only devices must not pollute `mem`.
5. **Notification ID collides per device (`lib/alerts/alert_push.dart:393-400`):**
   - `notificationId` returns `event.device?.hashCode` for non-move alerts. Dart's `String.hashCode` is process-randomized across headless restarts (so a `cleared` event may not replace the alarm notification) and two alerts on the same device (e.g. VOC and PM2.5 on a 6-in-1 air sensor, or CO and low battery on a Moes ZC-HM) overwrite each other.
6. **`AlertsScreen` and `AlertEditorScreen` do not watch `engineViewProvider`:**
   - Opening Settings → Home → Alerts or deep-linking from `DevicePage` ("Notify me…") straight to `AlertEditorScreen` does not trigger `_updateIfOutdated()` and does not read the Engine's capability or passive/active state.
7. **Moes ZC-HM & Tuya TS0601 exposes:**
   - Moes ZC-HM exposes binary `carbon_monoxide` (`true`/`false`), numeric `co` (ppm), and `battery`. Today `DeviceProfile` (`lib/features/devices/device_profile.dart:152, 345`) checks only `{'water_leak', 'smoke', 'gas'}` (missing `carbon_monoxide`, though `lib/features/dashboards/wall_sensors.dart:60` already maps `'carbon_monoxide': WallAlarmKind.co`). `alertKindFor()` returns `'battery'` for a Moes ZC-HM instead of CO.
   - Tuya TS0601 air-quality box exposes `temperature`, `humidity`, `co2`, `voc`, `formaldehyd` (Z2M's spelling without trailing `e`), and `pm25`, with no battery. Today `alertKindFor()` returns `null`, so "Notify me…" does not appear on its device page at all. The hardware is also notorious for publishing multiple updates per second.
   - `lib/engine/automation.dart:264-266` (`_numericTriggers`) lists `temperature`, `humidity`, `illuminance`, `illuminance_lux`, `co2`, `pm25`, `voc`, `power`, `battery`, `soil_moisture` — missing `co` and `formaldehyd`.
8. **Chained `.replace()` in `node-red/alerts/push.js:15-17`:**
   - Sequential `.replace('{name}', ...).replace('{home}', ...).replace('{value}', ...)` can substitute tokens inside a device name if the name literally contains `{value}` or `$&`.
9. **Engine subscription filter already covers new topics:**
   - `hub/src/engine.js:445` subscribes to `zigdash/alerts/#`, so adding `zigdash/alerts/rules` requires no change to the Engine's MQTT subscription list (`hub/test/engine.test.js:452`, `hub/test/chat.test.js:162`).
10. **German decimal input:**
    - On German Android keyboards, decimal numbers are entered with `,` (e.g. `0,08` for formaldehyde). `double.tryParse` rejects commas unless normalized.

---

## 4. Contracts and backward compatibility

### 4.1 Retained MQTT topics

| Topic | Retained | Owner | Purpose |
|---|---|---|---|
| `zigdash/alerts/config` | yes | v1 + v2 apps | **Unchanged v1 schema.** Holds `vapid`, `phones`, `ntfy`, `pushover`, `hideNames`, `timeZone`, `text` (v1 keys), and ONLY v1 rules (`leak`, `smoke`, `opened`, `battery`). Older phones read and write this safely. |
| `zigdash/alerts/rules` | yes | v2 apps only | **New v2 rules topic.** Holds `co` and `limit` rules plus v2 ntfy/Pushover text templates. Older phones never subscribe to or publish this topic. Empty payload `""` clears v2 rules. |
| `zigdash/alerts/state` | yes | hub | `{ "mem": {...}, "mem2": {...}, "dead": {...} }`. Old hubs ignore `mem2`; new hubs keep v1 memory in `mem` and v2 memory in `mem2`. |
| `zigdash/alerts/recent` | yes | hub | Last 20 events (unchanged topic; now also includes `co` and `limit` events). |
| `zigdash/alerts/bridge/state` | yes | hub | Unchanged `'online'` / `'offline'` heartbeat. |

**`zigdash/alerts/rules` payload schema:**
```json
{
  "version": 2,
  "text": {
    "co": "⚠️ Carbon monoxide — {name}",
    "coValue": "⚠️ Carbon monoxide — {name}, {value} ppm",
    "coCleared": "✅ No more carbon monoxide at {name}",
    "limitAbove": "📈 {name} — {reading} {value} (above {limit})",
    "limitBelow": "📉 {name} — {reading} {value} (below {limit})"
  },
  "alerts": [
    {
      "id": "a1b2c3d4e5f6",
      "kind": "co",
      "devices": [{ "ieee": "0x...", "topic": "zigbee2mqtt/Hallway CO", "name": "Hallway CO" }],
      "enabled": true
    },
    {
      "id": "f6e5d4c3b2a1",
      "kind": "limit",
      "devices": [{ "ieee": "0x...", "topic": "zigbee2mqtt/Air sensor", "name": "Air sensor" }],
      "property": "voc",
      "reading": "VOC",
      "direction": "above",
      "limit": 50,
      "unit": "ppb",
      "enabled": true
    }
  ]
}
```
- `reading` is the human-readable reading label in the saving phone's language (used by `push.js` for ntfy/Pushover, which cannot run app l10n). The ZigDash app always renders the reading label in the receiving phone's own language from `property`, falling back to `ev.reading` or `ev.property`.
- For `limit` rules, `devices` always has length 1 (same `{ ieee, topic, name }` array shape as other rules so `ingest.js` stays uniform).

### 4.2 Local persistence, serialized multi-phone sync, and away/offline safety (`AlertsConfig` & `AlertsService`)

- **No Drift schema migration required.** The local SQLite `alert_configs.config` column (`lib/data/database/tables/alert_configs.dart`) is read only by this phone's installed version.
  - `AlertsConfig` holds `alerts` (v1 rules), `v2Alerts` (v2 rules: `co`, `limit`), `v2Text` (v2 ntfy/Pushover templates), and convenience getter `allAlerts => [...alerts, ...v2Alerts]`.
  - `encodeLocal()` stores the full local state (`version: 1` fields plus `v2Alerts` and `v2Text`) in Drift. `AlertsConfig.decode()` reads both `alerts` and optional `v2Alerts`/`v2Text` (skipping any unknown future `kind` instead of silently turning it into `AlertKind.leak`).
  - `encodeV1()` writes **only** v1 fields and v1 `alerts` to `zigdash/alerts/config`.
  - `encodeV2()` writes `{ version: 2, text: v2Text, alerts: v2Alerts }` to `zigdash/alerts/rules` (or `''` when `v2Alerts.isEmpty`).
- **Populating `v2Text` for both new and upgraded users:**
  - Add `static Map<String, String> v2TextsFor(AppLocalizations l10n)` (`co`, `coValue`, `coCleared`, `limitAbove`, `limitBelow`).
  - Populate `v2Text` in `ensure()` for fresh configs, **and** refresh `v2Text = v2TextsFor(l10n)` whenever saving a v2 rule if `v2Text` is empty or missing any of the 5 keys (so every upgraded 3.19.0 user immediately gets localized ntfy/Pushover templates on their first CO or limit rule).
- **Per-Home async serialization (eliminates SQLite read-modify-write races without re-entrant deadlocks):**
  - `AlertsService` keeps `final _queues = <String, Future<void>>{};` and `final _pendingRules = <String, String>{};`, with helper `Future<T> _serialized<T>(String connectionId, Future<T> Function() fn)` that chains only the **leaf** read-modify-write methods (`ensure`, `onRetained`, `onRetainedV2`, `onEndpoint`, `disableThisPhone` DB+publish step, `commitConfig`, `commitRules`, `commitBoth`, `clearRules`, `turnOff` DB+publish step) per `connectionId`. Errors inside `fn` propagate to the caller without wedging subsequent queued operations.
  - **No re-entrancy:** `enableThisPhone` (which calls `ensure`, `onEndpoint`, and `AlertPush.register`) is **never** wrapped in `_serialized`, and `AlertPush.register` / `AlertPush.unregister` always run outside `_serialized` so UnifiedPush callbacks (`onEndpoint`) can never deadlock the queue.
  - Because `ShortcutAppBridge` (`:180`) and `AlertsScreen` (`:62`) share the same `AlertsService` instance, back-to-back MQTT retained messages on `config` and `rules` in the same tick execute strictly sequentially and can never overwrite each other.
- **Publish guards and atomic commit helpers (eliminates away/offline fake saves):**
  - `enum AlertPublishStatus { ok, away, offline }`
  - `Future<AlertPublishStatus> _publishStatus(String connectionId)`: returns `offline` if `mgr == null || !mgr.isConnected`, `away` if `mgr.activeEndpoint == MqttEndpoint.relay`, else `ok`.
  - `publishConfig(connectionId)` and `publishRules(connectionId)` check `_publishStatus` first and refuse to publish (returning `false`) when `away` or `offline`.
  - `commitConfig(connectionId, AlertsConfig updated)`, `commitRules(connectionId, AlertsConfig updated)`, and `commitBoth(connectionId, AlertsConfig updated)` run inside `_serialized`: they check `_publishStatus` **before** writing SQLite. If `away` or `offline`, they leave SQLite untouched and return the status so the UI shows an honest SnackBar (`l10n.alertsNeedHome` / `l10n.alertsNotConnected`) without popping the editor or flipping a switch. When `ok`, they save to SQLite and publish only the relevant topic(s) (`config`, `rules`, or both when a rule's kind switches across v1↔v2). `ShareAlertsSheet._update` (`lib/alerts/share_alerts_sheet.dart:172-176`) also uses `commitConfig` so ntfy/Pushover edits follow the same away/offline guard.
  - `publishConfig` (used by `onEndpoint`, `enableThisPhone`, `disableThisPhone`, `repairBatteryText`, and v1 saves) **never** touches `zigdash/alerts/rules`.
  - `turnOff(connectionId)` runs its `_publishStatus` check, SQLite delete, `_pendingRules` removal, and broker clears inside `_serialized` (refusing while `away`/`offline` instead of deleting local state while leaving the hub firing); when `ok`, it publishes empty retained `''` to `zigdash/alerts/rules` **first** and `zigdash/alerts/config` **second** (so the hub never sees `rules` cleared after `config` and `test/alerts/alerts_service_test.dart:188`'s `broker.sent.last` check remains true), then calls `AlertPush.unregister` outside `_serialized`.
- **Zombie `rules` cleanup on fresh setup and broker-recovery republish:**
  - If an older phone (`<= 3.19.0`) turned alerts off, `zigdash/alerts/config` is empty while an old `zigdash/alerts/rules` may still sit retained on the broker. When `AlertsScreen._setUp()` creates a fresh config from scratch (after settling confirms `config == null`), it calls `service.clearRules(_id)` **before** `ensure()` (so `ShortcutAppBridge`'s DB watcher cannot resurrect old `rules` onto the new row). Inside `_serialized`, `clearRules(_id)` removes `_pendingRules[_id]`, clears `v2Alerts` on any existing local row, and publishes `''` retained to `zigdash/alerts/rules`.
  - In `AlertsScreen._install()`, after `ensureEngine` succeeds, publish `config` **and** (if `config.v2Alerts.isNotEmpty`) publish `rules` so a broker that lost retained state recovers both topics.
- **Arrival-order-independent `followRetained(connectionId)` with clean unsubscribe:**
  - Always subscribes to **both** `AlertsConfig.configTopic` and `AlertsConfig.rulesTopic` (do **not** skip subscribing while on relay — that way switching from relay back to direct Wi-Fi at home automatically delivers retained messages without restarting the app; only `repairBatteryText` / republish stays guarded against `MqttEndpoint.relay`).
  - Returns a `StreamSubscription<Object?>?` backed by a `StreamController<Object?>` whose `onCancel` cancels **both** underlying subscriptions and calls `mgr.unsubscribe(AlertsConfig.configTopic)` and `mgr.unsubscribe(AlertsConfig.rulesTopic)`.
  - Inside `_serialized(connectionId, ...)`:
    - When `zigdash/alerts/config` arrives:
      - If empty → delete local row and remove `_pendingRules[connectionId]`.
      - If non-empty → `mergedFrom(retained, myPhoneId: phoneId)` preserves existing local `v2Alerts`/`v2Text`; if `_pendingRules.remove(connectionId)` is present, apply that v2 payload immediately before saving.
    - When `zigdash/alerts/rules` arrives:
      - If local row exists → decode v2 (`empty` clears `v2Alerts` to `[]`) and save updated row.
      - If local row does not exist yet → store raw payload in `_pendingRules[connectionId]`.

### 4.3 Startup safety and state separation on the hub (`ingest.js`, `restore.js`, `watch.js`, `result.js`)

- `ingest.js` keeps two independent indexes: `index` (v1, from `zigdash/alerts/config` — preserving `store.index` for `node-red/alerts/test/harness.mjs:67`) and `index2` (v2, from `zigdash/alerts/rules`), plus `cfg` and `v2`.
- Wrap `JSON.parse` in `try/catch` with `node.warn('alerts: bad ' + ...)` and `return null` on both topics so malformed MQTT payloads can never throw out of `ingest.js` and trip the Engine's `stoppedSelf` (`hub/src/engine.js:321-339`).
- When `msg.topic === 'zigdash/alerts/rules'`:
  - Empty payload → `flow.set('v2', null); flow.set('index2', {});`, clear `mem2` if non-empty, and publish `{ mem, mem2, dead }` to `zigdash/alerts/state`.
  - Non-empty payload → parse JSON, validate each rule:
    - skip if `a.enabled === false` or `typeof a.id !== 'string' || a.id.length === 0`;
    - for `kind === 'co'`: require non-empty `devices` array;
    - for `kind === 'limit'`: require `typeof a.property === 'string' && a.property.length > 0`, `a.direction === 'above' || a.direction === 'below'`, `typeof a.limit === 'number' && Number.isFinite(a.limit)`, and non-empty `devices` array;
    - ignore any malformed rule with `node.warn`.
  - Rebuild `index2`, prune **only** `mem2` keys whose `ruleId + '\0' + topic` is no longer in `index2` (never touching `mem`!), and if `mem2` changed publish `{ mem, mem2, dead }` to `zigdash/alerts/state`.
- When `msg.topic === 'zigdash/alerts/config'` (default branch when `msg.topic !== 'zigdash/alerts/rules'`):
  - Empty payload → `flow.set('cfg', null); flow.set('index', {}); return null;` (`watch.js` exits early on `!cfg`, so v2 rules also stop firing immediately when alerts are turned off).
  - Non-empty payload → rebuild `index`, clear `jwts`, prune **only** `mem` against `index` (never touching `mem2`!), and if `mem` changed publish `{ mem, mem2, dead }` to `zigdash/alerts/state`.
- `restore.js` restores `mem`, `mem2` (defaulting to `{}`), and `dead` from `zigdash/alerts/state`.
- **Every** writer of `zigdash/alerts/state` (`ingest.js` both branches, `watch.js`, `result.js`) always serializes `{ mem: flow.get('mem') || {}, mem2: flow.get('mem2') || {}, dead: flow.get('dead') || {} }`.
- **Result:** Whether `state`, `config`, and `rules` arrive in any permutation on hub restart, restored `mem` and `mem2` are never clobbered.

### 4.4 Hub capability gating (`hub/src/engine.js` & `lib/engine/engine_status.dart`)

- In `hub/src/engine.js:publishState()` (`:393-407`), add two fields beside `gates: 2`:
  ```js
  alerts: 2,
  alerts_runner: this.flowState.alerts.active
    ? 'engine'
    : (this.flowState.alerts.foreignAt && Date.now() - this.flowState.alerts.foreignAt < FLOW_TAKEOVER_MS)
      ? 'node_red'
      : 'starting',
  ```
- In `hub/src/engine.js:onHeartbeat()` (`:613-625`), publish state immediately not only on `active → passive`, but also on the first foreign beat during the 40 s observe window (`starting → node_red`), so the app never waits up to 30 s to learn that Node-RED is active:
  ```js
  const wasForeign = !f.active && f.foreignAt > 0 && now - f.foreignAt < FLOW_TAKEOVER_MS;
  f.foreignAt = now;
  if (f.active) {
    f.active = false;
    this.log('info', `${name}: Node-RED is running this flow too; ZigDash stays passive`);
    this.publishState();
  } else if (!wasForeign) {
    this.publishState();
  }
  ```
- Bump `ENGINE_VERSION` in `hub/src/engine.js:57` (and `hub/test/chat.test.js:138, 141, 153, 163`, `lib/engine/engine_providers.dart:engineSourceUrl`) to the release version this ships in (`feat/all-z2m` currently bumps `3.17.0` → `3.20.0`; whichever merges second takes the next version).
- In `EngineReport` (`lib/engine/engine_status.dart`), parse:
  - `final int alerts` (default `0`)
  - `final String? alertsRunner` (`'engine'`, `'starting'`, `'node_red'`, or `null` on older Engines)
  - `bool get supportsAlertLimits => alerts >= 2 && alertsRunner != 'node_red';`
- **Complete hub-readiness state table (evaluated top-to-bottom in both `AlertsScreen` and `AlertEditorScreen`):**

| Condition (`engineView`, `alertsBridgeOnline`) | Readiness | UI behavior |
|---|---|---|
| `engineView == null \|\| phase == checking` | `checking` | Save disabled while hub status resolves (covers initial `AsyncLoading` as well; no false warning). |
| `phase == needsBroker \|\| phase == demo` | `hubNotReady` | Evaluated before `!connected` (since `engine_providers.dart:164, 169` leave `connected == false` for these phases). Save disabled; direct user to broker settings / real Home. |
| `engineView.away == true` | `away` | Editing/saving/toggling/turning off disabled; one-line message: `"Connect at home to change alerts."` |
| `!engineView.connected` | `offline` | Editing/saving/toggling/turning off disabled; one-line message: `l10n.alertsNotConnected`. |
| `(phase == running \|\| phase == stoppedSelf) && report != null && report.supportsAlertLimits` | `ready` | CO and Reading limit enabled. (`stoppedSelf` only stops automations/gates; `FLOWS.alerts` keeps running in the Engine.) |
| `(phase == running \|\| phase == stoppedSelf) && report != null && report.alerts < 2` | `needsHubUpdate` | Save disabled for `co`/`limit`. Inline banner with explicit **"Update hub"** button that calls `installEngineOn(ref, id, from: EngineFrom.update, z2m: view.hub?.version)` directly (never `ensureEngine`, which is a no-op when `view.installed == true`), showing a spinner while running. Once updated, `engineViewProvider` emits `alerts: 2` and Save unlocks automatically. |
| `(phase == running \|\| phase == stoppedSelf) && report?.alertsRunner == 'node_red'` | `nodeRedRunning` | Save disabled for `co`/`limit`. One-line explanation: `"Alerts are running in Node-RED. Stop the ZigDash alerts tab in Node-RED so ZigDash Engine can take over."` |
| `(phase == notInstalled \|\| phase == needsConsent \|\| phase == tooOld) && online == true` | `nodeRedRunning` | Same Node-RED explanation (no Engine installed, external Node-RED flow is beating `'online'`). |
| `phase == paused` | `paused` | Save disabled for `co`/`limit`; existing "Alerts are paused" state explains the Engine is not reporting (never mislabeled as Node-RED). |
| `phase == notInstalled \|\| needsConsent \|\| tooOld` (and `online != true`) | `hubNotReady` | Save disabled for `co`/`limit`; direct user to set up ZigDash Engine on the hub (`AlertsScreen` / Automations). |

- If the Home **already has** `v2Alerts` and state is `needsHubUpdate` or `nodeRedRunning` while connected at home, `AlertsScreen` shows a prominent warning card (with the **"Update hub"** button for `needsHubUpdate`) so a user is never misled into thinking a saved CO alarm is active on an incompatible runner.

---

## 5. Hub evaluation and push logic (`node-red/alerts/*.js`)

### 5.1 Separating v1 and v2 watch evaluation (`watch.js`)
- Read `const hits1 = index[topic];` and `const hits2 = index2[topic];`.
- Exit early if `!hits1 && !hits2`.
- **v1 block (`if (hits1)`):** runs existing `leak`, `smoke`, `opened`, `battery` logic using `mem[topic]` and `fresh = !mem[topic]`. When `hits1` is falsy (e.g. the user's Tuya TS0601 with only a `limit` rule), `mem` is never touched and `mem[topic]` is never created.
- **v2 block (`if (hits2)`):** reads `const mem2 = flow.get('mem2') || {};` and evaluates each `co` and `limit` hit independently.
- On `changed`, publishes `{ mem, mem2, dead: flow.get('dead') || {} }` to `zigdash/alerts/state`.

### 5.2 Carbon monoxide (`kind: 'co'`)
For each matching `hits2` entry with `h.kind === 'co'`:
- Read `const v = state.carbon_monoxide;`
- Ignore if `typeof v !== 'boolean'`.
- Key in `mem2`: `const key = h.id + '\0' + topic;`
- `const prev = mem2[key];` (`undefined` on first sight since rule creation / fresh hub).
- Optional numeric concentration: `const ppm = (typeof state.co === 'number' && Number.isFinite(state.co)) ? state.co : null;`
- Firing rule (matches `leak` and `smoke` safety semantics):
  - If `prev === undefined`: if `v === true`, emit `{ v: 1, kind: 'co', ..., cleared: false, value: ppm }`. Record `mem2[key] = { active: v }`; `changed = true`.
  - Else if `v !== prev.active`: emit `{ v: 1, kind: 'co', ..., cleared: !v, value: ppm }`. Update `mem2[key] = { active: v }`; `changed = true`.
  - Else (republish of same state): silent, `changed` stays `false`.
- No cooldown: every genuine `false → true` transition fires immediately.

### 5.3 Reading limit (`kind: 'limit'`)
For each matching `hits2` entry with `h.kind === 'limit'`:
- Guard prototype keys: `if (!Object.prototype.hasOwnProperty.call(state, h.property)) break;`
- Read `const v = state[h.property];`
- Ignore if `typeof v !== 'number' || !Number.isFinite(v)`.
- Rule signature: `const sig = h.property + '|' + h.direction + '|' + h.limit;`
- Key in `mem2`: `const key = h.id + '\0' + topic;`
- `let m2 = mem2[key];`
- If `m2 && m2.sig !== sig`: the user edited the rule's property, direction, or limit — reset `m2 = undefined` so it evaluates cleanly against the new threshold.
- **Exceed check:**
  - `above`: `const exceeded = v > h.limit;`
  - `below`: `const exceeded = v < h.limit;`
- **Automatic hysteresis (deadband) `band` with IEEE 754 epsilon:**
  ```js
  const EPS = 1e-9;
  function deadband(prop, limit, unit) {
    if (prop === 'temperature') return unit === '°F' || unit === 'F' ? 1 : 0.5;
    if (prop === 'humidity' || prop === 'soil_moisture') return 2;
    const abs = Math.abs(limit);
    const minStep = abs < 1 ? 0.01 : abs < 10 ? 0.1 : 1;
    return Math.max(abs * 0.05, minStep);
  }
  ```
  - **Reset check** (only evaluated when currently latched `active === true`):
    - For `above`:
      - `let resetAt = h.limit - band;`
      - Non-negative clamp (prevents impossible negative reset on `co > 0` or `formaldehyd > 0.005`): `if (h.limit >= 0 && h.property !== 'temperature' && resetAt < 0) resetAt = 0;`
      - `isReset = v <= resetAt + EPS;` (so `0.07 <= (0.08 - 0.01) + 1e-9` evaluates `true`).
    - For `below`:
      - `isReset = v >= (h.limit + band) - EPS;`
  - Sanity table:
    | Example | Triggers | Resets |
    |---|---|---|
    | `temperature` above `28 °C` | `> 28` | `<= 27.5` |
    | `temperature` below `0 °C` | `< 0` | `>= 0.5` |
    | `humidity` above `70 %` | `> 70` | `<= 68` |
    | `co2` above `1000 ppm` | `> 1000` | `<= 950` |
    | `pm25` above `35 µg/m³` | `> 35` | `<= 33.25` |
    | `co` above `30 ppm` | `> 30` | `<= 28.5` |
    | `co` above `0 ppm` | `> 0` | `<= 0` |
    | `formaldehyd` above `0.08 mg/m³` | `> 0.08` | `<= 0.07` |
- **Cooldown (backward-clock-safe):** `const LIMIT_COOLDOWN_MS = 5 * 60 * 1000;` (5 minutes).
  - `const nowMs = now.getTime();`
  - `const cooling = typeof m2?.lastAt === 'number' && nowMs >= m2.lastAt && nowMs - m2.lastAt < LIMIT_COOLDOWN_MS;`
  - Matching `hub/src/gates.js:1987`: if the hub clock jumps backward (`nowMs < m2.lastAt`), `cooling` is `false` so alerts are never permanently suppressed.
  - When suppressed by cooldown, `active` does **not** latch to `true` (so once the 5-minute cooldown expires and a reading still exceeds the limit, the user gets notified).
- **State transitions & zero-spam retained writes:**
  - `m2 === undefined` (first sight of this rule+device):
    - If `exceeded`: emit event, set `mem2[key] = { active: true, sig, lastAt: nowMs }`, `changed = true`.
    - Else: seed `mem2[key] = { active: false, sig }`, `changed = true`.
  - `m2.active === false && exceeded`:
    - If `!cooling`: emit event, set `m2.active = true; m2.lastAt = nowMs; changed = true`.
  - `m2.active === true && isReset`:
    - Set `m2.active = false; changed = true` (no cleared notification by default — see D2).
  - All other messages (e.g. a chatty Tuya air sensor publishing 3 times/sec while steady below or above limit): `changed` stays `false` → **zero MQTT writes to `zigdash/alerts/state`**.
- **Limit event payload:**
  ```json
  {
    "v": 1,
    "kind": "limit",
    "connection": "home-1",
    "device": "0x...",
    "name": "Air sensor",
    "home": "My Home",
    "cleared": false,
    "value": 62,
    "property": "voc",
    "reading": "VOC",
    "direction": "above",
    "limit": 50,
    "unit": "ppb",
    "at": "2026-12-21T12:00:00.000Z"
  }
  ```

### 5.4 Push delivery & exact number formatting (`node-red/alerts/push.js`)
- **Number and unit formatting (shared exact contract between `push.js` and `alert_event.dart`):**
  - `fmtNum(n)`: if `typeof n !== 'number' || !Number.isFinite(n)` return `''`; otherwise round to at most 3 decimals and strip trailing fractional zeros: `String(Number(n.toFixed(3)))` (handles `0` → `'0'`, `0.08` → `'0.08'`, `50.0` → `'50'`, `16.5` → `'16.5'`, avoids truncating `0.08 mg/m³` to `0.1`).
  - `fmtWithUnit(n, unit)`: `const s = fmtNum(n); if (!s) return ''; if (!unit) return s; return (unit === '%' || unit === '°C' || unit === '°F') ? s + unit : s + ' ' + unit;`
- **Template lookup with English fallbacks:**
  ```js
  const FALLBACK = {
    co: '⚠️ Carbon monoxide — {name}',
    coValue: '⚠️ Carbon monoxide — {name}, {value} ppm',
    coCleared: '✅ No more carbon monoxide at {name}',
    limitAbove: '📈 {name} — {reading} {value} (above {limit})',
    limitBelow: '📉 {name} — {reading} {value} (below {limit})',
  };
  const textMap = { ...FALLBACK, ...(cfg.text || {}), ...((flow.get('v2') || {}).text || {}) };
  ```
  - Template key:
    - `'test'` → `'test'`
    - `'co'` → `ev.cleared ? 'coCleared' : (ev.value != null && ev.value > 0 ? 'coValue' : 'co')`
    - `'limit'` → `ev.direction === 'below' ? 'limitBelow' : 'limitAbove'`
    - existing v1 kinds unchanged.
  - Placeholder values:
    - For `limit`: `value: fmtWithUnit(ev.value, ev.unit)`, `limit: fmtWithUnit(ev.limit, ev.unit)`.
    - For `co` and `battery`: `value: fmtNum(ev.value)` (templates already include `ppm` / `%`, preventing double units).
- **Single-pass template replacement + `hideNames` cleanup:**
  ```js
  const vals = {
    name: cfg.hideNames ? '' : (ev.name || ''),
    home: ev.home || '',
    reading: ev.reading || ev.property || '',
    value: ev.kind === 'limit' ? fmtWithUnit(ev.value, ev.unit) : fmtNum(ev.value),
    limit: ev.kind === 'limit' ? fmtWithUnit(ev.limit, ev.unit) : '',
  };
  return t
    .replace(/\{(name|home|reading|value|limit)\}/g, (_, k) => vals[k])
    .replace(/\s+/g, ' ')
    .replace(/\(\s*\)/g, '')
    .replace(/—\s*,\s*/u, '— ')
    .replace(/\s*—\s*$/u, '')
    .replace(/^(\S+\s+)—\s+/u, '$1')
    .trim();
  ```
- **Urgency:**
  - `const urgent = ev.kind === 'leak' || ev.kind === 'smoke' || ev.kind === 'co';` (adjusted if D1 marks `limit` on `co` urgent).
  - Web Push: `Urgency: 'high'` unchanged for all alerts (required for Android Doze, `alerts-2.3.md §5`).
  - ntfy: `Priority: urgent && !ev.cleared ? '5' : '4'`.
  - Pushover: `priority: urgent && !ev.cleared ? 2 : 1` (with `retry: 60, expire: 3600` for priority 2).

---

## 6. App changes (`lib/alerts/`, `lib/features/devices/`, `lib/engine/`, `lib/l10n/`)

### 6.1 Models & notification handling
- `lib/alerts/alerts_config.dart`:
  - Extend `enum AlertKind { leak, smoke, co, opened, limit, battery }`.
  - Add `enum LimitDirection { above, below }`.
  - Add `bool get isV2 => this == AlertKind.co || this == AlertKind.limit;`.
  - Extend `AlertRule` with optional `property`, `reading`, `direction`, `limit` (`double?`), `unit`.
  - Change `AlertRule.fromJson` to return `AlertRule?` (returning `null` for unknown future kinds rather than defaulting to `AlertKind.leak`).
  - Add `v2Alerts`, `v2Text`, `allAlerts`, `encodeLocal()`, `encodeV1()`, `encodeV2()`, `decodeV2()` on `AlertsConfig`.
- `lib/alerts/alert_event.dart`:
  - Add optional fields: `property` (`String?`), `reading` (`String?`), `direction` (`String?`), `limit` (`double?`), `unit` (`String?`) to `AlertEvent` (`decode` and `toJson`).
  - Update `urgent`: `(kind == 'leak' || kind == 'smoke' || kind == 'co') && !cleared` (adjusted if D1 marks `limit` on `co` urgent).
  - Use the same 3-decimal `formatAlertNumber` / `formatAlertValue` helper as `push.js`, wrapped in `_ltr(...)` (`lib/alerts/alert_event.dart:249`) so numeric values and units keep LTR order in Hebrew notifications.
  - Add `text(l10n)` cases for `'co'` (`alertCo` / `alertCoValue` when `value != null && value > 0` / `alertCoCleared`) and `'limit'` (`alertLimitAbove` / `alertLimitBelow`).
  - Add pure helper `readingLabel(AppLocalizations l10n, String property, {String? fallback})` covering `co`, `co2`, `voc`, `formaldehyd`/`formaldehyde`, `pm25`, `pm10`, `aqi`, `temperature`, `humidity`, `power`, `energy`, `pressure`, `illuminance`/`illuminance_lux`, `voltage`, `current`, `soil_moisture` (fallback: `fallback ?? property.replaceAll('_', ' ')`).
- `lib/alerts/alert_push.dart`:
  - Update `notificationId(String? homeId, AlertEvent event)` (`:393-400`):
    - Keep existing move-ID logic unchanged.
    - For all other device events (`event.device != null`), return `_stableId('alert|${homeId ?? ''}|${event.device}|${event.kind}|${event.property ?? ''}|${event.direction ?? ''}')`; otherwise `event.at.millisecondsSinceEpoch ~/ 1000`.
    - Guarantees: `co` cleared replaces `co` alarm across headless isolate restarts; two `limit` rules on the same air sensor (e.g. VOC and PM2.5) get separate notifications; a `battery` notice never clobbers a `co` alarm.

### 6.2 Screens & UX (keeping it simple)
- `lib/alerts/alerts_screen.dart`:
  - Watch `engineViewProvider(_id)` so opening Alerts at home triggers silent Engine update and evaluates the §4.4 readiness table.
  - Show a warning card when `config.v2Alerts.isNotEmpty` and hub readiness is `needsHubUpdate` (with **"Update hub"** button calling `installEngineOn(ref, _id, from: EngineFrom.update, z2m: view.hub?.version)`) or `nodeRedRunning` (with Node-RED stop instructions).
  - List `config.allAlerts` under "Your alerts":
    - For `limit` rules: **title** is `<Reading> above/below <limit><unit>` (e.g. `VOC above 50 ppb`, scannable at a glance); **subtitle** is `<Device>`.
    - Toggling a rule's switch calls `service.commitRules` for v2 rules and `service.commitConfig` for v1 rules, showing an honest SnackBar if `away` or `offline`.
  - `_Suggestions`: add `AlertKind.co` (1-tap Turn on for CO detectors; writes to `v2Alerts` + refreshes `v2Text` + calls `service.commitRules`); skip `co` suggestion unless hub readiness is `ready`; do **not** auto-suggest `limit` (needs user-chosen reading + limit). Show `_Suggestions` only when `config.allAlerts.isEmpty`.
  - Icons: `co` → `Icons.warning_amber_rounded` (matching `lib/features/dashboards/widgets/wall_alarm_screen.dart:41`; never `Icons.co2`); `limit` → `Icons.tune_outlined`.
- `lib/alerts/alert_editor_screen.dart`:
  - Watch `engineViewProvider(widget.connectionId)` directly (because `DevicePage` deep-links straight here without opening `AlertsScreen`).
  - Lookup, `isNew`, save, and `remove: true` operate across `config.allAlerts` / `config.v2Alerts` (not only `config.alerts`).
  - Kind selector: existing `Wrap` of `ChoiceChip`s, adding **Carbon monoxide** and **Reading limit**. All chips remain selectable (including deep-links), and when `rule.kind.isV2` and hub readiness is not `ready`, show one inline status card explaining why (with the **"Update hub"** `installEngineOn` button for `needsHubUpdate`) and disable **Save**. When `away` or `offline`, disable **Save** for all kinds with the one-line reason.
  - For **`co`**: identical to `smoke`/`leak` — checkbox list of devices with `carbon_monoxide`.
  - For **`limit`**:
    1. **Device:** single-select list (`RadioListTile` / selectable `ListTile` matching the existing `CheckboxListTile` style — avoids `DropdownButtonFormField` assertions while `devices` is still loading or if an edited rule's device was removed/renamed; if the saved device isn't in `candidates` yet, still show its saved name cleanly). Changing device resets `property`/`reading`/`unit` to the new device's first reading.
    2. **Reading:** `Wrap` of `ChoiceChip`s for `alertReadingsOf(profile)` (localized via `readingLabel`). Auto-selected when only one reading exists.
    3. **Limit:** `SegmentedButton<LimitDirection>` (**Above** / **Below**, capitalized) + numeric `TextField` with `suffixText: selectedFeature.unit`. Normalizes `text.trim().replaceAll(',', '.')` before `double.tryParse` and requires `value.isFinite`.
    4. **Save** enabled only when device, reading, valid finite limit, and hub readiness (`ready`) are all satisfied.
  - Saving a rule:
    - If v1 only → `commitConfig`.
    - If v2 only → refresh `v2Text = AlertsService.v2TextsFor(l10n)` if missing any key, then `commitRules`.
    - If an existing rule switched kind across v1↔v2 → remove from old list, add to new list, and call `commitBoth`.
    - Pop only if `commit*` returns `AlertPublishStatus.ok`; otherwise keep the screen open and show a SnackBar.
  - `Notify me…` from `DevicePage`:
    - `alertReadingsOf(DeviceProfile p)`: `p.readings.where((f) => !f.settable).toList()`.
    - `alertKindsOf(DeviceProfile p)`: adds `AlertKind.co` if `p.feature('carbon_monoxide') != null`, and `AlertKind.limit` if `alertReadingsOf(p).isNotEmpty`.
    - `alertKindFor(DeviceProfile p)`: priority order `leak, smoke, co, opened, limit, battery`.
      - Moes ZC-HM → opens `co`.
      - Tuya TS0601 air sensor → opens `limit`.
    - When `AlertEditorScreen` opens with `widget.kind == 'limit'` and `widget.ieee != null`, always start a **new** rule for that device (pre-selecting the first reading that does not already have a limit rule on that device, else the first reading) so users can add VOC, PM2.5, and formaldehyde limits one after another from the device page.

### 6.3 Device profile, tiles, automations & l10n
- `lib/features/devices/device_profile.dart` & `lib/features/panels/widgets/device_tile_panel.dart`:
  - Add `'carbon_monoxide'` to `DeviceProfile.alarm` (`:152`) and `classifyExposes` (`:345`) so CO detectors classify as `DeviceClass.leakSmoke`.
  - Add `p == 'carbon_monoxide' ? l10n.deviceCoDetected` in `device_tile_panel.dart:422-426`.
- `lib/engine/automation.dart:264-266` & `lib/engine/automation_text.dart:44-45`:
  - Add `'co'`, `'formaldehyd'`, `'formaldehyde'`, `'pm10'`, `'aqi'` to `_numericTriggers`.
  - Use `readingLabel(l10n, t.property)` in `automation_text.dart:44-45` so `'formaldehyd'` renders as "Formaldehyde" / "Formaldehyd" instead of the raw Z2M typo.
- `lib/l10n/app_*.arb` (all 13 languages: `en`, `de`, `he`, `fr`, `es`, `it`, `nl`, `pl`, `pt`, `ru`, `sv`, `cs`, `nb`):
  - Update existing strings:
    - `alertsChannelDescription`: `"Leaks, smoke and carbon monoxide"`
    - `noticesChannelDescription`: `"Doors, windows, batteries and reading limits"`
    - `alertsPushoverBody`: mention smoke, leak, and carbon monoxide
    - `alertsIntro`, `alertsHintBody`: include CO and reading limits
  - Add new strings: `alertKindCo`, `alertKindLimit`, `alertCo`, `alertCoValue`, `alertCoCleared`, `alertLimitAbove`, `alertLimitBelow`, `alertsReading`, `alertsLimitAbove`, `alertsLimitBelow` (capitalized `"Above"` / `"Below"` for `SegmentedButton`), `alertsLimitValue`, `alertsNeedHome`, `alertsHubNeedsUpdate`, `alertsUpdateHub`, `alertsNodeRedRunning`, `deviceCoDetected`, plus localized reading names (`readingTemperature`, `readingHumidity`, `readingFormaldehyde`, `readingPower`, `readingEnergy`, `readingPressure`, `readingLight`, `readingVoltage`, `readingCurrent`, `readingSoilMoisture`, `readingAirQuality`; chemical symbols `CO`, `CO₂`, `VOC`, `PM2.5`, `PM10` stay standard).

---

## 7. Verification and test plan

1. **Hub flow tests (`node-red/alerts/test/harness.mjs`):**
   - `co`: false → true fires urgent push (ntfy Priority 5, Pushover Priority 2, Web Push `kind: 'co'`, `value: 45`); republish silent; true → false fires cleared (`cleared: true`, ntfy Priority 4, Pushover Priority 1); fresh hub with `carbon_monoxide: true` fires immediately.
   - `limit`:
     - `above` crosses (`49 → 51` fires, `51 → 55` silent, `55 → 49` stays latched within deadband, `49 → 47` resets, next `47 → 52` after 5 min fires).
     - `below` crosses (`19 → 17` fires, `17 → 18.2` latched, `18.2 → 18.6` resets).
     - IEEE 754 decimal boundaries: `formaldehyd > 0.08` triggers at `0.09`, resets at exact `0.07`, formats as `0.08 mg/m³` (never truncated to `0.1`); `0.3` resets at `0.2`; `0.1` below resets at `0.2`.
     - Zero limit (`co > 0`: triggers at `1`, resets at `0`, never stuck at `-0.01`) and negative limit (`temperature < -5`: triggers `-5.5`, resets `-4.5`).
     - Cooldown: rapid swing `10 → 60 → 10 → 60` within 5 min fires only once; fires again once 5 min elapse and reading still exceeds limit.
     - Backward hub clock jump (`nowMs < m2.lastAt`): does **not** suppress future limit triggers.
     - Chatty Tuya sensor: 50 consecutive updates hovering below or above limit produce **zero** `zigdash/alerts/state` publishes after the initial seed/trip.
     - Editing rule threshold changes `sig` and re-evaluates cleanly.
     - Startup ordering: `state` → `config` → `rules` AND `state` → `rules` → `config` both preserve `mem` and `mem2` without wiping either.
     - v2-only device (Tuya TS0601 with only a `limit` rule): leaves `store.mem` empty (`{}`) and survives subsequent `config` arrivals without pruning `mem2`.
     - Turning alerts off (`config` empty `""`) stops `rules` from firing even if `zigdash/alerts/rules` is still retained.
     - Malformed `limit` rule (`NaN` limit, bad direction, missing `id` or `property`), prototype property key (`"__proto__"` / `"constructor"`), and non-numeric sensor payload (`"unknown"`, `null`, `NaN`) are ignored without throwing.
     - `push.js`: single-pass template replacement with device named `"Sensor {value} $&"`, `hideNames: true` produces no stray `"—"`, and missing `v2.text` uses English fallbacks (never literal `"co"`/`"limitAbove"`).
2. **Engine tests (`hub/test/engine.test.js`, `hub/test/chat.test.js`, `hub/test/dormant.test.js`):**
   - Engine reports `alerts: 2` and `alerts_runner: 'starting' | 'engine' | 'node_red'`.
   - First foreign Node-RED heartbeat during the 40 s observe window immediately publishes `alerts_runner: 'node_red'`.
   - Five consecutive malformed JSON payloads on `zigdash/alerts/rules` (or `config`) do **not** increment `crashTimes` or trigger `stoppedSelf`.
   - Engine ingests `zigdash/alerts/rules`, fires CO and limit pushes, writes `zigdash/alerts/recent`, and stays passive when Node-RED beats.
   - Update hardcoded `'3.17.0'` assertions in `hub/test/chat.test.js:138, 141, 153, 163`.
   - `env -u NODE_OPTIONS node hub/build.mjs --check` passes and `node-red/alerts-flow.json` matches `node-red/alerts/build.mjs`.
3. **Flutter unit & widget tests (`test/alerts/*`, `test/features/devices/device_profile_test.dart`, `test/engine/automation_test.dart`):**
   - Backward-compatibility round-trip: `encodeV1()` contains zero `co` or `limit` rules; old-app decoder cannot corrupt `v2Alerts`; `onEndpoint` does not publish `zigdash/alerts/rules`.
   - Same-tick retained arrival race (`test/alerts/alerts_service_test.dart`): emit `config` and `rules` synchronously in both orders, with and without an existing local row, and verify neither overwrites the other; verify composite unsubscribe cancels and unsubscribes both topics.
   - `enableThisPhone` non-deadlock test (`test/alerts/alerts_service_test.dart`): call `enableThisPhone` with a cached `PushRegistration` in `SharedPreferences` (exercising `enableThisPhone` → `ensure` → `onEndpoint`) and verify it completes without hanging.
   - Away (relay) & offline guards: `commitConfig` / `commitRules` / `turnOff` return `away`/`offline` without mutating SQLite or popping the editor.
   - Zombie `rules` cleanup: old phone clears `config` leaving `rules` retained; new phone `_setUp()` clears `zigdash/alerts/rules`.
   - `v2Text` populated for upgraded configs on first v2 save.
   - `AlertPush.notificationId` (`test/alerts/alert_event_test.dart`, updating line 246): distinct stable IDs for VOC vs PM2.5 on the same device; identical stable ID for `co` alarm vs `co` cleared.
   - Hebrew RTL notification text (`test/alerts/alert_event_test.dart`): `_ltr(...)` wraps numeric values + units in `limit` alerts; German notification text for the user's exact devices; `0.08 mg/m³` renders with exact precision.
   - `AlertEditorScreen`: Moes ZC-HM opens `co`; Tuya TS0601 opens `limit` with 6 readings (writable config expose excluded); German comma input `0,08` parses to `0.08`; opening an existing `limit` rule before `devices` loads or after device removal does not crash; editing, deleting, and switching a rule across v1↔v2 publishes the right topic(s); hub-readiness gate blocks saving on `alerts < 2` (with "Update hub" calling `installEngineOn`) and `node_red`, allows saving on `'starting'`, `'engine'`, and `stoppedSelf` with `alerts == 2`.
   - `AlertsScreen`: lists v1 + v2 rules with `<Reading> above/below <limit><unit>` title; shows `co` suggestion (not `limit`) and tapping it writes to `v2Alerts` + `v2Text` + `commitRules`; shows incompatible-hub warning card when `v2Alerts` exist on `needsHubUpdate` / `nodeRedRunning`.
4. **Emulator UI check before release:**
   - Screenshots of `AlertsScreen` and `AlertEditorScreen` (CO + Reading limit) on an Android emulator before asking the owner to release.

---

## 8. Effort, build order, and coordination

**Effort:** ~3–4 focused sessions (~2–3 evenings).
1. **Hub flow & Engine (`node-red/alerts/*`, `hub/src/engine.js`, `hub/build.mjs`):** rebuild `hub/zigdash-engine.js` and `node-red/alerts-flow.json`, pass `harness.mjs` and `hub/test/*`.
2. **App models, serialized sync, away/offline guards & push (`lib/alerts/alerts_config.dart`, `alert_event.dart`, `alerts_service.dart`, `alert_push.dart`, `lib/engine/engine_status.dart`):** full unit tests.
3. **App UI, device profile & automations (`alert_editor_screen.dart`, `alerts_screen.dart`, `device_profile.dart`, `device_tile_panel.dart`, `automation.dart`, `automation_text.dart`):** widget tests + 13 languages.
4. **Independent code review (≥9/10) + emulator screenshots + release approval.**
5. **Follow-up email to the user** once live on Play (same thread subject `"Re: ZigDash: Funktionswunsch"`, Resend from `support@zigdash.app`).

**Coordination with `feat/all-z2m`:**
- `feat/all-z2m` (currently in progress for Android) bumps `ENGINE_VERSION` to `3.20.0` and adds page-home guards in `lib/alerts/alerts_screen.dart` and `lib/alerts/alerts_service.dart`. Whichever branch merges second rebases onto `main` and takes the next `ENGINE_VERSION` and version code (currently `>= 173`).

---

## 9. Owner decisions

| # | Question | Recommendation |
|---|---|---|
| **D1** | Should a **Reading limit** alert on `co` (ppm) ring on the urgent alarm channel like `carbon_monoxide`, or should **all** reading-limit alerts use the normal notice channel (only binary `carbon_monoxide` rings)? | **Keep all `limit` alerts on the normal notice channel** (and ring only for binary `leak`, `smoke`, `co`). Predictable, matches the channel description ("Leaks, smoke and carbon monoxide"), and avoids ringing on noisy early-warning ppm thresholds. |
| **D2** | Should a **Reading limit** alert also send a "back to normal" notification when the value drops back past the deadband? | **No — trigger only** (same as `battery` and `opened`). Keeps notifications quiet on fluctuating air-quality sensors. |
| **D3** | Should **Reading limit** alerts have the optional "Only between" hours toggle (like Door/window opened)? | **No in v1** (simpler editor). Easy to add later if users ask. |
| **D4** | Should we include `carbon_monoxide` in `DeviceProfile` (`DeviceClass.leakSmoke`) + tile alarm status (`deviceCoDetected`) and add `co` / `formaldehyd` to automation `_numericTriggers` in this same change? | **Yes.** Tiny, low-risk changes (~20 lines) that make the user's Moes ZC-HM and Tuya air sensor work seamlessly across tiles, automations, and alerts. |
| **D5** | Release timing: ship this **with** or **after** the Android `feat/all-z2m` release (or independently ahead of it)? | **Ship after `feat/all-z2m` merges** (or bundle into the same release if `feat/all-z2m` finishes first) so we only push one Engine version update (`3.20.0` or `3.21.0`) to hubs. |
