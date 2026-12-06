# Automations: reliability fixes (rev 1)

A Neon review (2026-12-06, main d6b05408) scored automation reliability
5.5/10. Data, 30 days, Play robot excluded: the Engine was offered on the
Automations tab 45 times (43 sessions) and installed from there twice;
from the History card 18 of 19 installs worked, from a first Save 2 of 2.
Hub checks timed out 15 times (11 "no connection"), "paused" showed 10
times (5 on 3.8.8, 3 on 3.10.0, the versions that updated the Engine),
installs got no answer 4 times, and 7 automations were saved, all
time-of-day with no conditions.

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
| 1.1 | `MqttManager.publishRaw(topic, payload, {qos, retain})` sends the payload as is; `publish` keeps the template behaviour and calls it. Every caller that passes a finished payload with `''` moves to `publishRaw` (list from a script over `lib/`). Panels with a user template and a real value (slider, cover position, text input, share-home `'{value}'`) keep `publish`. | unit: a payload holding `{value}` arrives unchanged; the Engine source sent by `MqttHubLink` equals the asset byte for byte; alert config keeps `{value}`; a slider template still fills `{value}` |
| 1.2 | **Repair what was already damaged.** The Engine: the next silent update re-sends it intact (bump the bundled Engine to 3.10.3 so every hub updates; no Engine code change beyond the version). Alert texts on hubs: when the app next reads an alerts config whose built-in texts lack `{value}`, it re-publishes them from the current translations (only the app's own default texts; user-typed text is left alone). | unit: a stripped default battery text is re-published with `{value}`; a custom text isn't touched |
| 1.3 | **No false "paused".** `phase` gets `engineListedAt` (when the extensions list first showed the Engine, or the state was cleared): with no report it stays `checking` for 10 s, then `paused`. `staleReport` is applied only to a retained state message (the provider subscribes to the state topic through `mgr.subscribe` to see `retained`). | unit: extensions before state → checking, then running when state comes; state cleared then back within 10 s → never paused; a live heartbeat with an old hub time → running + clockOff; a retained 20-min-old state → paused |
| 1.4 | **Installer.** `HubLink` gains `connected` and `ready(topic)` (MqttHubLink: `isConnected`, `subscribedOn` bounded to 3 s). `request` returns `noAnswer` at once when not connected, waits for `ready`, and accepts only its own transaction (an answer without one is ignored). `extension/save` gets 30 s. | unit: not connected → no publish; answer without transaction ignored; publish only after ready |
| 1.5 | **Demo home.** `engineViewProvider` yields a new `demo` phase for a demo connection; Automations shows one line ("Automations run on your own hub.") and logs nothing. | widget test |
| 1.6 | **Base topic.** `engineViewProvider` and `engineInstallerProvider` watch `homeBaseTopicProvider` and wait (checking) while it is null. | unit |
| 1.7 | **Analytics.** `seen_paused` gets `why`: `no_report`, `silent` (no heartbeat 90 s), `stale` (retained, old). The silent update logs `engine_setup` `updated` / `failed` with `from: update`. `feature_used` gains `automations` for the tab. Privacy policy lines for the new values (published only with the owner's OK). | event tests |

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
from automations, `check_timeout no_connection` (demo gone), Engine
`updated` count.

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
- `stop()` no longer clears the retained state on an update.

## Step 3 (outline): getting to a first automation

The Automations tab gets 3 one-tap starters and its own install button;
the editor lists only useful triggers (occupancy, contact, action, state,
temperature, water leak) and shows progress while it checks the hub;
editor funnel analytics (`opened`, `save_tapped`, `abandoned`) and the
Engine sheet (`shown`, `dismissed`).
