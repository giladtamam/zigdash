# Automations: reliability fixes (rev 7.1)

A Neon review (2026-12-06, main d6b05408) scored automation reliability
5.5/10. Data, 30 days, Play robot excluded: the Engine was offered on the
Automations tab 45 times (43 sessions) and installed from there twice;
from the History card 18 of 19 installs worked, from a first Save 2 of 2.
Hub checks timed out 15 times (11 "no connection"), "paused" showed 10
times (5 on 3.8.8, 3 on 3.10.0, the versions that updated the Engine),
installs got no answer 4 times, and 7 automations were saved, all
time-of-day with no conditions.

Rev 1 scored 7/10: restricting the age check to retained messages would
let a cached state (last-known store, replay) show a dead Engine as
running; the 10 s grace had no timer of its own; waiting for the base topic
hangs homes with no dashboards; the alert repair needed every language and
must not run on cached or relay messages; installer gaps; the share-home
call that must not be migrated blindly; 18 test fakes; the silent update
using a disposed `ref`; the Engine version bump's files. Rev 2 answered
each and scored 8/10: a replayed state older than 90 s from before this
visit would show a healthy Engine as paused; Gate setup's 6 s Engine wait
ends inside the new 10 s grace; `saveWithin` must carry Gate setup's
`installWait`. Rev 3 answered those and scored 8.5/10: the 90 s replay
filter assumed every subscribe sends a new SUBSCRIBE, but a topic already
subscribed (Gate's session-long Engine watch) gets no fresh retained copy,
so a silent Engine would show `no_report`. Rev 4 filters only new
subscriptions. Rev 4 scored 8.5/10 (Fable, Neon out of quota):
"already subscribed" is true a moment after another watcher's fresh
SUBSCRIBE (the gate watch subscribes first), and a frozen message after a
drop still matches the generation. Rev 5 uses one rule: when the pattern's
SUBSCRIBE last went on the wire, and `checking` while not connected.
Rev 5 scored 8.5/10 (Fable): after every reconnect the grace had long run
out, so a living Engine showed `paused` (`no_report`) until the broker's
copy came (relay too, from `startedAt`); "checking while not connected"
didn't say which phases it replaces; a frozen app's late tick judged
before the manager noticed the dead link. Rev 6 restarts the grace on each
SUBSCRIBE, holds the phase while not connected, and holds it on a late
tick. Rev 6 scored 8.5/10 (Fable): the 35 s slow-clock hold kept a dead
Engine from ever reading `paused` inside any check; the 19 s grace cap
would end every later grace at once; the late-tick hold had no end. Rev 7
drops the slow-clock hold, caps only the first grace and re-arms the timers
per SUBSCRIBE, bounds the late-tick hold, and keeps the held phase through
a reconnect's grace. Rev 7 scored 8.5/10 (Fable) and "9 with one
clause": a first list arriving after 19 s (relay → home, slow first
connect) got a zero-length grace. Rev 7.1 adds that clause, the state
machine in one sentence, and the review's suggestions.

Three steps, each its own branch and release. This file is step 1 in
full; steps 2 and 3 are outlined and get their own plan.

## Step 1: what the phone sends and what it shows (app only)

Checked in the code before writing:

- `MqttManager.publish(topic, template, value)` always runs
  `template.replaceAll('{value}', value)` (`lib/mqtt/mqtt_manager.dart:1265`).
  About 45 callers pass a finished payload with `''` as the value
  (`MqttHubLink.publish`, `AutomationsRepo`, alerts, gates, scenes, chat,
  history, remote, shortcuts, pairing, device requests). Every `{value}`
  inside such a payload becomes empty:
  - the Engine's own code on every install and update: its alert line
    `.replace('{value}', …)` arrives as `.replace('', …)`, so alert texts
    get the reading put in front and keep a literal `{value}`;
  - the alert texts the app saves (`alerts_service.dart:107`, e.g.
    "{name} battery at {value}%") lose `{value}`;
  - any automation, scene or gate name a user typed with `{value}`.
- `EngineHealth.phase` (`engine_status.dart:231`) says `paused` the moment
  `bridge/extensions` lists the Engine while its state hasn't arrived, and
  when the Engine's `stop()` clears its retained state
  (`hub/src/engine.js:476`), which every update does.
- `staleReport` (10 min by the hub's clock) is checked on live heartbeats
  too, so a hub clock 10+ min slow shows `paused` forever.
- `EngineInstaller.request` publishes without checking the connection or
  waiting for its subscription, accepts an answer with no transaction, and
  gives `extension/save` (the ~225 KB Engine) 10 s.
- The Demo home never connects, so Automations waits 20 s, logs
  `check_timeout no_connection` and points to broker settings.
- `engineViewProvider` reads `homeBaseTopicProvider` once (`ref.read`); if
  the dashboards haven't loaded yet it stays on `zigbee2mqtt`.

### Changes

| # | What | Test |
|---|---|---|
| 1.1 | `MqttManager.publishRaw(topic, payload, {qos, retain})` sends the payload as is; `publish` keeps the template behaviour and calls it. Every caller with a finished payload moves to `publishRaw` **by hand, one by one** (no script). Only the 3 real templates keep `publish`: `slider_panel.dart:60`, `cover_panel.dart:77`, `text_input_panel.dart:41`. `share_home_screen.dart:51` becomes `publishRaw(topic, '', retain: true)` and `:79` `publishRaw(topic, dashboards, retain: true)` (its `'{value}'` workaround goes). The `MqttManager` test fakes (19 override `publish`; re-count all 27 subclasses before the by-hand migration) (those recording `(template, value)` for sliders keep their assertions on `publish`; the others assert the payload) override `publishRaw` (which `publish` goes through). | unit: a payload holding `{value}` arrives unchanged; the Engine source sent by `MqttHubLink` equals the asset; alert config keeps `{value}`; slider still fills `{value}`; share-home clear sends `''` |
| 1.2 | **Repair what was already damaged.** Engine: bump to **3.10.3** so every hub re-saves a clean copy (`node hub/build.mjs`, `engineSourceUrl` tag, the 3 version-pinned tests: `hub/test/chat.test.js`, `test/engine/engine_test.dart`, `engine_on_save_test.dart`); the tag must match the release that ships it (if step 1 rides in 3.12.0, the bump is 3.12.0 and merged with `feat/people`'s Engine). Alerts: only `text['battery']` holds `{value}`. In `followRetained`, a battery text equal to some supported language's stripped default (`lookupAppLocalizations(l).alertBattery('{name}', '')`) is replaced by that **same language's** full default and re-published; custom text untouched. Runs only for a live message (`connectionGeneration >= 0`) on a direct connection (not the relay, which drops alert config). | unit: a stripped Hebrew text on an English phone is repaired in Hebrew; custom text untouched; a cached (`-1`) or relay message publishes nothing |
| 1.3 | **No false "paused", no false "running".** The state topic is followed through `mgr.subscribe` (unsubscribed on dispose). Messages from the last-known store or an older connection (`connectionGeneration < 0` or `!= mgr.connectionGeneration`) are ignored for health, as `gate_live.dart` does. **One freshness rule:** `MqttManager` records, per pattern, when its SUBSCRIBE last went on the wire on the current connection (`subscribeSentAt(pattern)`: set in `subscribe` when it sends, and in `_adopt` when it re-sends every entry; null while not connected). On a direct connection a message received before that time and already older than 90 s is ignored for health (the broker's retained copy follows that SUBSCRIBE), whoever subscribed first, so a gate watch subscribing one tick earlier changes nothing, and a watch that has been subscribed all along trusts what it heard since. **Not connected: hold, don't judge.** While not connected (or `subscribeSentAt` is null) the view keeps the phase it last showed (the list and the add button stay; the 20 s check is not restarted; a view that never had a phase stays `checking`) and never moves into `paused`, `running` or `unreachable`; it judges again after reconnect, under the grace below. The held set includes `notInstalled` too. **Late timers:** inside `view()`, any emission (ticker, grace timer, relay timer) more than 30 s after the previous emission means the app was frozen; then only the silence judgement (`running` → `paused` `silent`) is held, until the next state message, a status change, or a 35 s one-shot (one heartbeat period, `hub/src/engine.js:62`), whichever comes first. **One state machine:** `view()` computes the raw phase from `EngineHealth` plus one grace deadline; it emits the last view instead when not connected / `subscribeSentAt` is null, inside the reconnect hold, or (for `silent` only) inside the late hold; a single deadline timer is re-armed in `emit()`. `subscribeSentAt` stays unset when `client.subscribe` throws. Through the relay, which never unsubscribes, an old message on this connection really is silence. `heardAt` and `clockOff` use `m.receivedAt`, not now. `staleReport` applies to a retained report in both the direct and relay branches; a live heartbeat with an old hub time is running + `clockOff`. With the Engine listed and no report, `checking` for 10 s from the later of `engineListedAt` (set on first listing or when the state is cleared; not reset by a repeated list; cleared if unlisted) and `subscribeSentAt(state)` (so every reconnect gets its own 10 s for the broker's copy), with its own one-shot timer (10 s + 100 ms), re-armed for every new grace (each `subscribeSentAt`, each clear), then `paused`. Only the first grace of a provider (the one a late extensions list starts) is capped, and with a floor: it ends at min(start + 10 s, max(providerStart + 19 s, start + 3 s)), so a first list arriving after 19 s (relay → home, a slow first connect) still gets 3 s for the state. **Reconnect hold:** while the raw phase is `checking`, at most 10 s (direct) or 15 s (relay) after the first reconnect since the last judgement (a flapping link doesn't extend it), the view re-emits the last `EngineView` whole (`report`, `pausedWhy`, `clockOff`, `graceOver`), updating only `connected` and `away`: no spinner, `installed` unchanged, the screen's 20 s check not restarted; it judges when the broker's copy lands or the hold ends. The same hold covers a running Engine whose state is cleared (every update stops it): the last view stays for that 10 s grace, so the list doesn't vanish behind a spinner on the update every hub gets with this release; a cleared Engine that never comes back is `paused` (`no_report`) at 10 s. The relay's `unreachable` wait counts from the later of `startedAt` and the manager's existing `connectedAt` (`mqtt_manager.dart:258`), and its timer is re-armed on each new `connectedAt`. A retained report that is stale by hub time is `paused` (`stale`) at once, as today, unless this provider has already seen a live heartbeat with `clockOff` on this home (a known slow clock: then it waits for the next heartbeat, ≤30 s, under the reconnect hold); a first-seen slow clock flips to running + `clockOff` on its first live heartbeat. Gate setup: `engineSettled` (`gate_setup_entry.dart:254`) accepts `paused` with no report once the grace has run (`EngineView.graceOver`), and its wait (`:225`, 6 s) becomes "until the phase leaves `checking`, at most 16 s" (past the relay's 15.1 s), and returns at once when the manager isn't connected; so a slow extensions list (up to ~5 s) still ends on `paused` and offers the reinstall, and a later one ends in `checking` with `notSent`, as today. Fakes: `FakeHub` and `FakeHubManager` gain `subscribeSentAt` and replay their stored value on a first subscribe, as the real manager does (`mqtt_manager.dart:1141`). | unit: extensions before state → checking → running; cleared and back within 10 s → never paused; a last-known (`-1`) state never yields running; retained 20-min-old → paused; live old-clock heartbeat → running + clockOff; the grace timer fires inside the 20 s check; a late list caps the grace; gate watch subscribes a tick before the view with a stale `_latest` → checking until the broker's copy; a watch subscribed all along with a silent Engine → paused `silent` at once; "Try again" while disconnected → checking; long-lived view running → drop → phase held (not paused) → reconnect → no `paused` within 10 s, running when the copy lands (direct and relay); frozen 60–90 s then a late tick while still "connected" → phase held, then judged on the next on-time tick 35 s later (an Engine that died meanwhile → paused); slow hub clock with only a retained report → paused `stale`, then running + clockOff on the first heartbeat; a grace after 9 s of provider life still lasts 10 s; first list at 25 s and state 200 ms later → never paused; relay → home → never paused; running → drop → Engine cleared → reconnect → paused at 10 s (direct) / unreachable at 15 s (relay); a known slow clock doesn't flip on reconnect; a link flapping every 5 s doesn't hold for ever; late-hold ends at 35 s; reconnect keeps the list (no spinner); Gate setup: no state → reinstall offered, slow list (3 s) → still offered |
| 1.4 | **Installer.** `HubLink` gains `connected` and `Future<bool> ready(topic)` (MqttHubLink: `subscribedOn` with a 3 s limit; false on timeout or refused subscription). `request` and `allowExtensionsAndRestart` check `connected` before and after `ready`, return `noAnswer` without publishing when either fails, and accept only their own transaction. `EngineInstaller` gets `saveWithin` (default 30 s) for `install`; `gate_setup_port.dart` passes its `installWait` (now 30 s) as `saveWithin`, so its 300 ms test still works; `engine_test.dart:153` passes a short `saveWithin`. Every `HubLink` fake gets the two members: `test/engine/engine_test.dart`, `test/features/hub_backup/hub_backup_test.dart` and `hub_restore_test.dart` (on main already; PR #99's new tests too if it merges first). | unit: not connected → no publish; refused subscription → noAnswer, no publish; drop during ready → noAnswer; answer without transaction ignored; restart waits for `bridge/state` ready |
| 1.5 | **Demo home.** `engineViewProvider` yields a new `demo` phase for a demo connection (both exhaustive switches in `automations_screen.dart` handle it); Automations shows one line ("Automations run on your own hub.") and sends no `engine_setup` event. `feature_used: automations` still counts the visit, as for other tabs. | widget test |
| 1.6 | **Base topic.** `engineViewProvider` watches `homeBaseTopicProvider`; while it is null it waits only as long as connections or the home's dashboards are still loading, then uses `zigbee2mqtt` (a home with no dashboards). `engineInstallerProvider` awaits both loads the same way (as `scenes_providers.dart` does). The editor's `_devices()` watches it too. | unit: loaded empty dashboards → `zigbee2mqtt`, no hang |
| 1.7 | **Analytics.** `EngineView` carries `pausedWhy` (`no_report`, `stale` checked before `silent`), sent with `seen_paused`. The silent update takes `analytics` before its first await (the provider can be gone after a 30 s save) and logs `engine_setup` `updated` / `failed` with `from: update`, `why` and `z2m`. `feature_used` gains `automations`. Privacy policy lines for the new values (published only with the owner's OK). | event tests |

### Not in step 1

Minifying the Engine; Engine code changes (step 2); the editor (step 3).

### Release

App-only, built from `main`. Version and number decided at release with
the owner: 3.12.0 (People) is planned as 146, so this either goes first as
3.10.3+146 (People moves to 147) or rides inside 3.12.0. The hub backup
fix (`fix/hub-backup-flow`) can ship with it. Emulator check of the
Automations tab (connected, demo, paused) before upload.

### Read after release (2 weeks)

`seen_paused` per `why` (expect `no_report` near 0), `failed no_answer`
from automations, `check_timeout no_connection` (demo gone, and a drop
no longer restarts the check), `seen_paused stale` (stopped Engines, plus up
to 30 s on hubs with a slow clock), Engine `updated` count.

## Step 2 (outline): the Engine keeps its own state

Engine change, so after the People branch's Engine work is merged
(`feat/people` changes `hub/src/engine.js` too).

- `firedOn` keyed by date and trigger time, cleared on edit and delete;
  `offAfter` timers cancelled when a rule is deleted, turned off or edited.
- Rules, meta, `recent`, `firedOn` and pending `offAfter` deadlines saved
  to `ZIGBEE2MQTT_DATA/zigdash-automations.json`; loaded on start,
  re-published if the broker lost them.
- `meta` (town, time zone) read before it is written, so a second phone
  doesn't erase the town; allowed over the relay.
- Sun offset clamped to ±2 h and compared with the full date; a missed
  minute (stall, DST) caught up within 5 min.
- `stop()` no longer clears the retained state (Zigbee2MQTT gives no
  reason for a stop, so removal and shutdown then rely on 1.3's
  retained-age check).

## Step 3 (outline): getting to a first automation

The Automations tab gets 3 one-tap starters and its own install button;
the editor lists only useful triggers (occupancy, contact, action, state,
temperature, water leak) and shows progress while it checks the hub;
editor funnel analytics (`opened`, `save_tapped`, `abandoned`) and the
Engine sheet (`shown`, `dismissed`).
