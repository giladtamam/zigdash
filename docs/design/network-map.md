# Zigbee network map (plan, rev 3.3)

Owner request, 2026-12-08: a map that shows all Zigbee devices and how they connect.

Rev 3.3 follows the first scan of a real hub (2026-12-08): a router no longer hangs on a weak link when a way around exists (4.2), the GitHub star ask is in (4.8), and the Home Assistant path gets its test (5). Rev 3.2 follows the second review (8): an offline hub ends a scan only after 30 s, the request tests are listed, `offline` is its own reason. Rev 3.1 fixes the first review of the share part (6): what can be counted, names without addresses, tests that fit the repo, iPhone guard; and it records step 0 (source re-read, wait formula). Rev 3 (2026-12-08) adds **Share picture** (section 4.7), at the owner's request: the map is also a way for people to post their network, which brings installs. The design is on the Claude Design canvas https://claude.ai/artifact/4cRvX5ej3aR1JBqgWrYWp9 (boards: map, device tapped, first scan, shared picture) and uses the ZigDash design system. Rev 2.1 before it follows two independent reviews (5, then 8): rev 2.1 shows the map for Home Assistant sign-in homes too, counts the read in sessions, and keeps away out of scan success. Rev 2 before it: Zigbee2MQTT facts corrected from the source, parent rule replaced, Remote control and home types settled from the code, the read made measurable, version 1 cut down.

## 1. What the user gets

One new screen, **Network map**, for a Zigbee2MQTT home:

- A picture of the Zigbee network: the hub in the middle, routers (mains devices) around it, battery devices on the outside, each joined by a line to the device it talks through.
- A weak link is drawn red and dashed; every other link is plain.
- Tap a device: a small sheet with its name, what it connects through, signal, last seen, and **Open device**.
- Pinch to zoom, drag to pan.
- The last map is kept on the phone and shown at once next time, with its age and a **Refresh** button.

One action per screen: the screen shows the map and one button, Refresh, at the bottom beside the map's age. Share is a small icon with a tooltip in the top bar, like the settings gear on the gate page (`lib/features/gates/gate_page.dart`).

Out of scope in version 1: route tables, router-to-router mesh links, editing anything, floor plans, a list view, hiding labels by zoom level, any change to the relay or the Engine.

## 2. Where it lives

- **Entry:** Devices tab › ⋯ menu › "Network map". The menu exists (`lib/features/devices/screens/devices_screen.dart`, the `PopupMenuButton` near line 227) but its `onSelected` ignores the value and always refreshes; it becomes a switch on the value.
- **Shown** for homes on the `mqtt` and `homeAssistant` transports (`ConnectionTransport`); the Home Assistant client publishes to any topic and subscribes per pattern (`ha_mqtt_client.dart`), so the request works there. **Left out** only for `z2mPage` homes, which have no broker to ask (hub backup answers `noBroker` there, `hub_backup_providers.dart`). People homes open `PeopleHomeScreen`, which has no Devices tab, so nothing to do.
- **Demo home** (`isDemoConnection` / `demoServiceProvider`): shows a fixed sample map of the demo devices, no request sent, Refresh left out.
- **Free**, not Pro. Reason: it is a troubleshooting tool; its job is to keep people and cut support mail, and demand is unproven. Owner can overrule.

## 3. Data: what Zigbee2MQTT gives

Verified by the reviewer against Zigbee2MQTT 2.14.4 and 1.42.0 (`lib/extension/networkMap.ts`, `lib/types/api.ts` lines 303–334). Step 0 of the build re-reads the same files at the then-current tag and corrects this section if anything moved.

- **Request:** `<base>/bridge/request/networkmap` with `{"type":"raw","routes":false,"transaction":"<id>"}`. `transaction` is echoed in the answer (ok and error) because the request is an object.
- **Answer:** `<base>/bridge/response/networkmap`, `data = {type, routes, value: {nodes, links}}`, plus `status`.
- **Nodes:** `ieeeAddr`, `friendlyName`, `type` (Coordinator, Router, EndDevice), `networkAddress`, `manufacturerName`, `modelID`, `failed[]`, `lastSeen`, `definition{…}`.
- **Links:** `source{ieeeAddr, networkAddress}`, `target{…}`, `relationship`, `depth`, `lqi`, `routes[]`, `deviceType`, `rxOnWhenIdle`, `permitJoining`; deprecated twins `linkquality`, `sourceIeeeAddr`, `targetIeeeAddr`. 1.42 has the same link fields, including `lqi`.
- **Direction:** `target` is the router whose neighbour table was read; `source` is an entry in that table; `lqi` is measured at the target. End devices are never asked, so they only ever appear as `source`.
- **`relationship` is a number:** 0 parent, 1 child, 2 sibling, 3 none (higher values are dropped by Zigbee2MQTT). `depth` is the neighbour's self-reported depth, 255 when unknown; this plan does not use it.
- **Errors:** `status: "error"` only for an unsupported `type`. A router that did not answer is not an error: its node carries `failed: ["lqi"]`.
- **No guard in Zigbee2MQTT:** every request starts another scan, even while one runs.
- **Step 0 done (2026-12-08):** Zigbee2MQTT is still 2.14.4 (zigbee-herdsman 11.3.0); `networkMap.ts` is unchanged from what section 3 says, and `routes:false` skips the routing-table request.
- **Who is asked:** every device that is not an end device and not Green Power and not disabled. That is the coordinator, the routers, and devices of unknown type (not interviewed yet). The app counts these from `bridge/devices` as *asked*.
- **Timing:** serial. Per asked device: 1 s sleep, then the neighbour table, read a few entries per request until complete. If any request fails, the whole table is tried once more after a 5 s sleep. A failed request ends at the adapter's own timeout: 10 s on Z-Stack (`znp.ts` `timeouts.default`), 15 s on Ember and ZigBee on Host (`DEFAULT_REQUEST_TIMEOUT`); deCONZ, ZBOSS, ZiGate and the old EZSP adapter were not pinned down and are taken as 15 s. So a dead device costs up to 1 + 15 + 5 + 15 = 36 s.
- **The app's wait** = asked × 40 s + 60 s, never under 2 minutes, capped at 15 minutes. With no device list yet: 5 minutes.
- **A stopped Zigbee2MQTT is not waited for:** the request also listens to `<base>/bridge/state` (retained; `bridgeOnlineOf` in `z2m_device.dart` reads both the old plain text and the JSON form). Offline before asking: nothing is published, answer offline. How it is known before asking: after the state topic's subscription is acknowledged the request waits up to half a second for the broker's retained state (it follows the acknowledgement) and goes by the newest value, so neither a late retained offline nor an old value the app kept decides wrongly. Offline during the wait ends the scan only if online has not come back within 30 s, because offline is also Zigbee2MQTT's last will: when only its broker connection drops for a moment, it reconnects and the scan inside it carries on. Accepted cost: a real restart in the middle of a scan that comes back within 30 s waits the full limit. No retained state at all: the scan just waits.
- **Counting asked devices:** `Z2mDevice` gets a `disabled` field (from `bridge/devices`); the count is every listed device that is not an end device, Green Power or disabled, plus one for the coordinator, which the list parser leaves out.
- Disabled devices and Green Power devices are skipped by the scan.

## 4. Design

### 4.1 Request (`lib/features/network_map/network_map_request.dart`)

Same shape as `requestHubBackup` (`lib/features/hub_backup/hub_backup.dart`): a sealed answer and one function over `HubLink`.

- Answers: `NetworkMapData(value)` (the answer's `{nodes, links}`; the provider parses it with the device list), `NetworkMapFailed` (error status or an answer that does not parse), `NetworkMapNoAnswer`, `NetworkMapOffline` (`bridge/state` says Zigbee2MQTT is not running), `NetworkMapAway` (the home is on the relay endpoint; nothing is published), `NetworkMapDropped` (the connection changed mid-scan).
- Listens on the response topic, then waits for `HubLink.ready(topic)` before publishing, handling `false` the way `engine_installer.dart` does (no publish, answer no-answer); the backup request does not do this, so it gets its own test. Takes only an answer whose `transaction` is exactly ours and whose `data.type` is `raw` (other clients, such as the Zigbee2MQTT page, can ask on the same topic, and an answer without a transaction is never taken); takes the same `abandoned` callback (connection generation) as the backup so a dropped connection ends the wait at once.
- **One scan per home, owned by a provider, not by the screen:** `networkMapScanProvider(homeId)` keeps the running request. Leaving and reopening the screen joins the running scan instead of starting a second one. Refresh is disabled while one runs.
- Never sent automatically. Only the user's first open (when nothing is cached) and Refresh send it.

### 4.2 Parsing and parent choice (`network_map_model.dart`)

Pure function from the JSON to `NetMap`:

- Unknown fields ignored. Dropped: a node without `ieeeAddr`; a link whose end is not in `nodes`; a link from a device to itself; a link whose address is all zeros.
- `lqi` first, `linkquality` as fallback; `relationship` read as a number only.
- Name: the app's own name for that `ieeeAddr` when it has one, else `friendlyName`, else the short address.
- **Parent of an end device:** among links where it is the `source`, the `target` of the one with `relationship == 1` (several such: the one of them with the highest `lqi`); if none, the highest `lqi` of all.
- **Parent of a router:** fewest steps from the coordinator, and a weak link is used only when nothing else reaches the router. The links are taken as undirected; a link heard in both directions counts as the lower of its two `lqi` values, a link heard in one direction as that value. A value of 0 next to a real value in the other direction counts as not measured (the real scan has a router that reports only 0 or 255), so the other value is used.
  - First pass: breadth-first from the coordinator over the links that are not weak (30 and up). The parent is a neighbour one step nearer the hub with the best link (equal: the lower address).
  - Then, while routers are left that the first pass did not reach: the one best weak link from a placed router to one not placed is taken (equal: the placed one nearer the hub, then the lower addresses), and the first pass goes on from the router it reached. So a group behind a weak link costs one weak link, not one per router.
  - Why (real scan, 2026-12-08, 4 routers): one router's direct link to the hub read 7, while it reaches the hub in two steps over 128 and 58. Fewest steps alone drew it on the 7 and the picture said "1 weak link". Zigbee itself avoids such a link (a bad link costs up to 7 good ones). A plain "strongest path" rule was tried on the same scan and rejected: it moved two more routers behind a neighbour for 150 against 116 and 77 against 58, and small changes in the numbers would reshuffle the picture.
  - Accepted: the rule turns at 30, the same number the picture draws as weak, so a link reading 29 in one scan and 31 in the next moves a router.
  - A network with no weak link between routers draws exactly as before. It is still a guess: the scan does not ask for routes.
  - The ring a router sits on is its number of steps along its parents, which can now be more than the fewest possible.
- **No path to the hub:** the device goes to an "unconnected" row under the picture, never hidden.
- **Merge with the device list:** devices in `bridge/devices` that the scan did not return are added to the unconnected row as "not seen in this scan", except disabled devices and Green Power devices, which are left out.
- **Signal:** two steps. Weak is below `weakLinkQuality` (30, the existing constant in `lib/features/devices/device_health.dart`); everything else is plain. No new threshold.

### 4.3 Layout and drawing (`network_map_layout.dart`, `network_map_screen.dart`)

- Layout is a pure, deterministic function: hub at the centre; routers on rings by hop count; end devices fanned out next to their parent. Angles are ordered by `ieeeAddr`, so the same network always draws the same way. Ring radius grows with the number of nodes on the ring so icons do not overlap on a ring; overlap between an end-device fan and a neighbour's fan is accepted in version 1 (zoom solves it).
- Drawing: `CustomPainter` inside `InteractiveViewer`. No new package. Only parent links are drawn.
- Icons: hub, plug (router), battery (end device), with the name on one line under each, always shown.
- Accessibility: every node is a semantics node "name, connects through X, weak signal" (the last part only when weak). Weak is red and dashed, so it does not rely on colour alone.
- Right-to-left: the picture is not mirrored; texts and the sheet follow the language.

### 4.4 States of the screen

| State | Shows |
|---|---|
| Nothing cached, scan running | Progress and "Reading your Zigbee network. This can take a few minutes." |
| Cached | The map at once, "12 min ago", Refresh |
| Refresh running | The old map stays, thin progress bar on top, Refresh disabled |
| Failed, no answer, offline, or dropped | The old map if any, and one line: "Couldn't read the network. Try again." |
| Away (home reached through Remote control) | The cached map if any, Refresh disabled; with nothing cached: "Open this at home to read the network." |
| Some routers failed | Map shown; those routers greyed, "didn't answer" in their sheet |

- **Remote control is settled, not a question:** `remoteCommandAllowed` in `hub/src/engine.js` rejects `bridge/` topics and `remoteUp` does not forward them. The screen reads `mgr.activeEndpoint == MqttEndpoint.relay`, the same check the hub backup uses. The entry stays in the menu when away so a cached map can be seen.
- **Cache:** the parsed map as JSON at `getApplicationSupportDirectory()/network-map/<home id>.json` (the same shape as `hub-backups/<home id>`). Removal is added to the home's delete path (the `deleteHome` call at `lib/features/settings/screens/home_settings_screen.dart` near line 296), with a test. A cache file that does not parse is treated as no cache.

### 4.5 Texts

26 new strings (24 built, 2 for the star ask), in all 13 languages (AI translations, per the standing rule). No footnotes; the only explanations are the lines in the table above.

### 4.6 Analytics and policy

One event `network_map`, with `step`:

- `opened` with `cached` yes/no and `demo` yes/no;
- `scan_started` with `from` first/refresh, sent only when a request is really published (never when away);
- `scan_done` with node count bucket (1–10, 11–30, 31–80, 80+), seconds bucket (under 10, 10–60, 1–5 min, over 5 min), routers failed (0, 1–2, 3+), unconnected (0, 1–3, 4+);
- `shared` with `result`: opened (the share sheet was shown) or failed, once per tap on Share. Android does not tell an app whether the user then sent or cancelled, so that is not claimed;
- `scan_failed` with `why`: error, no_answer, offline, dropped. Offline before asking sends `scan_failed offline` without a `scan_started`, so it stays out of scan success. Away sends neither `scan_started` nor `scan_failed`; it shows as `opened` with no scan.

The events carry no names and no addresses. The privacy policy gets the event row and one sentence beside its existing sharing lines (`store/PRIVACY.md`): the picture is made on the phone, holds device names and counts, and leaves the phone only through the share sheet. Publishing the policy needs the owner's OK before the release.

### 4.7 Share picture

- **What:** the Share icon makes one picture, 1080 × 1350, and opens the system share sheet with it. No preview screen, no options. The icon is disabled while the picture is being made, so a double tap sends one.
- **When Share is shown:** only when a map is on screen (cached or fresh), in the demo home too. Not while scanning with nothing cached. **Android only in this release:** the icon is not built on iPhone until `shareImage` exists there (see iPhone below).
- **The picture** (canvas board "Shared picture"): the title "My Zigbee network", three counts (devices, routers, weak links; the weak-link tile only when there is one), the map, and at the bottom the ZigDash icon, the name and zigdash.app. Always the dark look. The demo picture says "Demo" under the title.
- **A pure model first:** `SharePictureModel` (title, demo flag, the count tiles, the node labels, the links, the footer) is built from `NetMap` by a pure function. The painter only draws the model. Tests assert on the model, so "what is drawn" is pinned without comparing pixels.
- **Names in the picture:** a device the user named is drawn with that name. A device never renamed (decided from its Zigbee2MQTT `friendlyName` being an address, `0x` and 16 hex digits, not from the shown name, so a user's "Lamp cafe" is kept; such a device shows in the app as "Motion sensor f66f") is drawn with its description or model only, without the digits; with neither, "Router" or "Device". The short-address fallback of section 4.2 is never used in the picture. So no address, whole or part, is drawn. Also never drawn: hub address, home name, network key.
- **Crowding** (a picture cannot be zoomed): the map is scaled to fit its box. Up to 40 nodes every node has a label; above 40 only the hub and the routers; labels are never under 20 px and are cut with an ellipsis at their slot's width. The unconnected row is left out of the picture and counted in "devices".
- **Drawing:** the same layout function as the screen, painted into a `PictureRecorder` at the fixed size (not a screenshot, so zoom, pan and the open sheet do not matter). There is no `Theme` or `Directionality` there, so every `TextPainter` gets its font family with `SignalFonts.fallback` (which carries IBM Plex Sans Hebrew) and an explicit direction taken from the string itself. The picture's layout is not mirrored in right-to-left languages, same as the map. `toImage` and the PNG encoding run off the build (async).
- **The icon:** a 192 px copy of the launcher icon is added as `assets/share/icon.png`, listed in `pubspec.yaml`, and decoded before painting.
- **Sending it (Android):** new method `shareImage(name, text)` on the existing `zigdash/app` channel, beside `shareText`.
  - Dart writes the PNG to `getTemporaryDirectory()/share/network-map.png` (overwritten each time; the folder is emptied when a home is deleted).
  - Native takes a **file name only**, never a path. A pure Kotlin function resolves it under `cacheDir/share/` and refuses anything whose canonical path is outside that folder; it has a JVM test in `android/app/src/test`.
  - `ShareFileProvider : FileProvider` (our own subclass, so a plugin that declares the stock class later cannot clash; the app has no provider today), authority `${applicationId}.share`, not exported, `res/xml/share_paths.xml` with `cache-path name="share" path="share/"`.
  - `ACTION_SEND`, `image/png`, `EXTRA_STREAM`, `EXTRA_TEXT`, with `ClipData.newRawUri` and `FLAG_GRANT_READ_URI_PERMISSION` so the sheet's preview and every target can read it.
  - `androidx.core` is named in `build.gradle.kts` (today it only arrives through other libraries). The release build is checked to still contain the provider after shrinking.
  - The text that goes with it is one translated string with the link as a placeholder, so a translation cannot break it: "My Zigbee network, made with ZigDash {link}", link `https://zigdash.app/?utm_source=share&utm_campaign=network_map`.
- **iPhone:** `shareText` for iPhone lives in `ios/Runner/AppChannel.swift` on the iOS branch, which is not merged into main. `shareImage` goes there (`UIActivityViewController` with the file and the text, anchored bottom-centre on iPad like the existing share) in the next iOS merge, about a quarter day, and the icon is switched on for iPhone in that same change.
- **Failures:** a write or share error shows one line, "Couldn't share the picture."; nothing else changes.

### 4.8 Star ask

- **What:** one line at the bottom of the map screen, "Like ZigDash? Give it a star on GitHub." with one button, "Star". The button opens `https://github.com/giladtamam/zigdash` in the browser.
- **When:** Android cannot tell an app whether a share was sent. So: the share sheet was opened from the map, the app left the front, and it came back to the map screen (the call that opens the sheet returns while the app is still in front, so that moment does not count). Shown once per install, ever (a flag in the app's local settings, set when the line is shown). Not in the demo home. Android only, because Share is.
- **How it looks and goes away:** the app's usual bottom message (a snackbar) with the one button, for 8 seconds; it also goes when the screen is left. It covers nothing that is needed at that moment.
- **No Sponsors link in the app.** The repository page has a Sponsors button; the owner accepted that on 2026-12-08. The app already opens the same repository for the privacy text.
- **Events:** two more steps of `network_map`: `star_shown` and `star_opened`. The policy's event row lists them.
- **Texts:** 2 strings, 13 languages.
- **Not built:** no second ask, no star count in the app, nothing on iPhone.

## 5. Tests

- **Parser fixtures:** a 2.x answer; a 1.42 answer; only `linkquality`; numeric relationships including 2 and 3; missing names; failed routers; link to an unknown node; link to self; all-zero address; hub only; 250 nodes (parses and lays out under 200 ms in the test).
- **Parent choice (table tests):** end device heard by two routers with and without `relationship == 1`; router chain three deep; router heard in one direction only; a link heard in both directions with different values; an island with no path to the hub.
- **Merge:** a sleeping device added as "not seen"; a disabled device and a Green Power device left out.
- **Layout:** same input gives the same positions; no two nodes on one ring overlap for 5, 40 and 150 nodes.
- **Request:** `ready()` awaited before publish, and `ready()` false or a broker not connected publishes nothing and answers no-answer; another transaction, an answer with no transaction, junk and an empty payload are ignored; our transaction with an error status, a `data.type` other than `raw`, or no node list is failed; retained offline before asking publishes nothing and answers offline; offline during the wait ends it after 30 s, and does not when online returns first; an unreadable state changes nothing; the wait formula (0 asked 2 minutes, 5 asked 260 s, 30 asked 15 minutes, no device list 5 minutes); no answer at the computed wait; connection drop mid-scan ends at once; relay endpoint answers away without publishing; reopening the screen joins the running scan (one publish only); the same request over the Home Assistant client, where `ready()` has no test yet.
- **Screen (widget tests):** each row of the table in 4.4; entry present for `mqtt` and `homeAssistant`, absent for `z2mPage`; the ⋯ menu's Refresh still refreshes; demo map publishes nothing; tap opens the sheet and Open device navigates.
- **Home delete:** removes the cache file and empties the `share/` folder.
- **Share picture, model:** title, counts and footer are present; no weak-link tile without a weak link; Demo flag in the demo home; no unconnected row; 41 nodes gives labels for hub and routers only; an unrenamed device (address name, and the "Motion sensor f66f" form) is drawn without any hex digits, and across a whole sample network no label matches an address pattern.
- **Share picture, drawing:** the painter draws models of 1, 16 and 150 nodes at 1080 × 1350 without throwing, with a Hebrew title (`tester.runAsync` around `toImage`).
- **Share picture, screen:** the icon is absent while scanning with nothing cached and absent on iPhone; it is disabled while a picture is being made; the channel gets the file name `network-map.png` and the text with the link; a failing channel shows the one line and sends `shared failed`; success sends `shared opened`.
- **Share picture, Android (JVM):** the resolver accepts `network-map.png` and refuses `../x`, an absolute path and a name with a separator.
- **Share picture, by hand on the emulator** (step 4, with screenshots): the share sheet opens with the picture's preview; the picture arrives whole in one target app.
- No golden images (they only render on Linux CI).
- **Real run before release:** the scratch fake hub, then the owner's hub (one scan, a read; asked first; done 2026-12-08 through the app's request code, 5 asked, answer in 6 s), on the Android emulator and a real phone, with screenshots for the owner. The Home Assistant home is covered by the test below, not by a real scan.

Added in rev 3.3:

- **Parent rule:** a fixture with the real scan's link table and invented addresses and names: only the weak router moves behind its neighbour, the other three stay on the hub, no weak link is left; a 0 beside a real value is not weak. A router that only a weak link reaches stays on it and is weak. A network without weak links gives the same parents as the old rule (the existing tests stay as they are). A chain reached through a weak link gets steps along its parents.
- **Star ask:** shown after the share sheet opened, the app left the front and came back; not shown when the app never left the front; not shown a second time; not in the demo home; not when the share failed; the button opens the link and sends `star_opened`.
- **Home Assistant path:** homes reached through Home Assistant use the same request over `MqttManager`. One test over the Home Assistant client with a fake socket: the subscription is acknowledged, the retained `bridge/state` arrives inside the half-second settle, the request goes out unchanged through `publishRaw`, the answer comes back as a map; and one with the state offline, where nothing is published. No scan was run on a real Home Assistant: the test rig's Zigbee2MQTT is stopped. A real scan through Home Assistant was run on 2026-12-08: a throwaway Home Assistant (current stable, in Docker) whose MQTT pointed at a local relay broker that reads the owner's hub and lets only the map request out; the app's own Home Assistant client asked, the answer came in 6 s, 5 nodes. The offline case was not run for real (it would mean stopping Zigbee2MQTT).
- **Home deleted:** the store's delete and a delete during a scan are already tested; the three lines in Settings that call them are checked by hand on the emulator (delete a home, the file is gone).

## 6. Steps

| # | Step | Size |
|---|---|---|
| 0 | Re-read the Zigbee2MQTT files at the current tag; read the herdsman request timeout and fix the wait formula; update section 3; check the manifest for a file provider (done 2026-12-08: none) | done |
| 1 | Request, scan provider, parser, parent choice, merge, with tests | 1.5 days |
| 2 | Layout, painter, screen states, sheet | 2.5 days |
| 3 | Menu entry, demo map, cache and delete, texts in 13 languages, analytics event, policy line | 1 day |
| 3b | Share picture: model, painter, `shareImage` on Android, texts, tests | 1.5 days |
| 4 | Independent code score to 9, emulator and real-hub run, screenshots | 0.5 day |

About 7.5 days. Ships as Android 3.13.0; iOS follows with the next iOS merge (plus a quarter day there for `shareImage`). Each release step (internal testing, production, policy, merge) asks the owner as usual.

## 7. Risks

| Risk | Answer |
|---|---|
| The scan loads a large network for minutes | Never automatic; one per home held by a provider; the text says it takes minutes |
| Two phones in one home scan at once | Accepted: Zigbee2MQTT runs both; each phone gets its own answer by transaction id |
| Big networks are crowded on a phone | Parent links only, rings that grow, zoom; crowding of fans accepted in version 1 |
| Sleepy devices missing from the scan | Added from the device list as "not seen in this scan" |
| Zigbee2MQTT 3.0 removes `linkquality` | `lqi` is read first; unknown fields ignored; one fixture per version |
| A shared picture shows something private | Only names the user typed; unrenamed devices are drawn by model, never by address; no keys or home name; the model tests in section 5 pin this |
| The file provider exposes app files | It covers one cache sub-folder only and is not exported; native accepts a file name, not a path, with a JVM test; `FileProvider` itself throws for a file outside its folder |
| Nobody uses it | The read below decides |

## 8. Read after release

Three weeks after it is live on Android, from the `network_map` event and `app_started`:

- The unit is the **session** (`session_id`, which every event carries; the analytics keep no install or user id).
- **Reach** = sessions with at least one `network_map opened` where `demo = no`, divided by sessions with `app_started` where `demo = no`, on 3.13.0 or later. (`app_started` carries no transport, so `z2mPage` homes, which cannot open the map, are in the denominator; accepted.)
- **Shares** = sessions with `shared opened`. What a share brings is read as site visits with the campaign `network_map` (GoatCounter counts campaigns). Installs cannot be tied to a share: the site's Play button sends its own fixed referrer, and this plan does not change the site.
- **Star ask** = `star_opened` divided by `star_shown`, and the repository's star count on the release day and three weeks later. Read only; no decision hangs on it.
- **Scan success** = `scan_done` divided by `scan_started`. It is counted over events, not sessions: a scan can end after the user left, and a scan cut short by an app kill counts as not done.

Decision:

- **Extend** (router links toggle, weak-link list) at reach of 3% of sessions or more and scan success of 80% or more.
- **Leave as is** at reach between 1% and 3%.
- **Under 1%:** no more work on it; it stays in the menu.
- If scan success is under 80%, fix that before anything else, whatever the reach.
- **Share:** if three weeks bring at least 10 sessions with a share and at least 20 site visits with the campaign, make the picture better (a caption, a light look). Under that: leave it as it is.
