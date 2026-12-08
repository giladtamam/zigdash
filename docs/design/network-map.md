# Zigbee network map (plan, rev 3)

Owner request, 2026-12-08: a map that shows all Zigbee devices and how they connect.

Rev 3 (2026-12-08) adds **Share picture** (section 4.7), at the owner's request: the map is also a way for people to post their network, which brings installs. The design is on the Claude Design canvas https://claude.ai/artifact/4cRvX5ej3aR1JBqgWrYWp9 (boards: map, device tapped, first scan, shared picture) and uses the ZigDash design system. Rev 2.1 before it follows two independent reviews (5, then 8): rev 2.1 shows the map for Home Assistant sign-in homes too, counts the read in sessions, and keeps away out of scan success. Rev 2 before it: Zigbee2MQTT facts corrected from the source, parent rule replaced, Remote control and home types settled from the code, the read made measurable, version 1 cut down.

## 1. What the user gets

One new screen, **Network map**, for a Zigbee2MQTT home:

- A picture of the Zigbee network: the hub in the middle, routers (mains devices) around it, battery devices on the outside, each joined by a line to the device it talks through.
- A weak link is drawn red and dashed; every other link is plain.
- Tap a device: a small sheet with its name, what it connects through, signal, last seen, and **Open device**.
- Pinch to zoom, drag to pan.
- The last map is kept on the phone and shown at once next time, with its age and a **Refresh** button.

One action per screen: the screen shows the map and one button, Refresh. Share is an icon in the top bar, as on other screens.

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
- **Timing:** the scan is serial, about 1 s per router; a failing router costs a 5 s sleep, one retry, and the adapter's own request timeout each try. Several dead routers can pass 5 minutes. Step 0 reads that timeout in zigbee-herdsman and sets the app's wait to: routers × 1 s + (routers × worst case per failing router), capped at 15 minutes, never under 2 minutes. A neighbour table is read in several requests per router, so the per-router time is taken from the herdsman paging code in step 0, not assumed to be 1 s. Until a count is known (first scan), the router count comes from `bridge/devices`.
- Disabled devices and Green Power devices are skipped by the scan.

## 4. Design

### 4.1 Request (`lib/features/network_map/network_map_request.dart`)

Same shape as `requestHubBackup` (`lib/features/hub_backup/hub_backup.dart`): a sealed answer and one function over `HubLink`.

- Answers: `NetworkMapData(map, takenAt)`, `NetworkMapFailed` (error status or an answer that does not parse), `NetworkMapNoAnswer`, `NetworkMapAway` (the home is on the relay endpoint; nothing is published), `NetworkMapDropped` (the connection changed mid-scan).
- Calls `HubLink.ready()` before publishing; listens on the response topic before publishing; ignores answers with another transaction id; takes the same `abandoned` callback (connection generation) as the backup so a dropped connection ends the wait at once.
- **One scan per home, owned by a provider, not by the screen:** `networkMapScanProvider(homeId)` keeps the running request. Leaving and reopening the screen joins the running scan instead of starting a second one. Refresh is disabled while one runs.
- Never sent automatically. Only the user's first open (when nothing is cached) and Refresh send it.

### 4.2 Parsing and parent choice (`network_map_model.dart`)

Pure function from the JSON to `NetMap`:

- Unknown fields ignored. Dropped: a node without `ieeeAddr`; a link whose end is not in `nodes`; a link from a device to itself; a link whose address is all zeros.
- `lqi` first, `linkquality` as fallback; `relationship` read as a number only.
- Name: the app's own name for that `ieeeAddr` when it has one, else `friendlyName`, else the short address.
- **Parent of an end device:** among links where it is the `source`, the `target` of the one with `relationship == 1`; if none or several, the highest `lqi`.
- **Parent of a router:** breadth-first hop count from the coordinator over the links taken as undirected. The parent is a neighbour one hop nearer the hub with the best link, where a link heard in both directions counts as the lower of its two `lqi` values and a link heard in one direction counts as that value.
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
| Failed, no answer, or dropped | The old map if any, and one line: "Couldn't read the network. Try again." |
| Away (home reached through Remote control) | The cached map if any, Refresh disabled; with nothing cached: "Open this at home to read the network." |
| Some routers failed | Map shown; those routers greyed, "didn't answer" in their sheet |

- **Remote control is settled, not a question:** `remoteCommandAllowed` in `hub/src/engine.js` rejects `bridge/` topics and `remoteUp` does not forward them. The screen reads `mgr.activeEndpoint == MqttEndpoint.relay`, the same check the hub backup uses. The entry stays in the menu when away so a cached map can be seen.
- **Cache:** the parsed map as JSON in the home's own folder under `getApplicationSupportDirectory()/<home id>`. Removal is added to the home's delete path (the `deleteHome` call at `lib/features/settings/screens/home_settings_screen.dart` near line 296), with a test. A cache file that does not parse is treated as no cache.

### 4.5 Texts

About 16 new strings, in all 13 languages (AI translations, per the standing rule). No footnotes; the only explanations are the lines in the table above.

### 4.6 Analytics and policy

One event `network_map`, with `step`:

- `opened` with `cached` yes/no and `demo` yes/no;
- `scan_started` with `from` first/refresh, sent only when a request is really published (never when away);
- `scan_done` with node count bucket (1–10, 11–30, 31–80, 80+), seconds bucket (under 10, 10–60, 1–5 min, over 5 min), routers failed (0, 1–2, 3+), unconnected (0, 1–3, 4+);
- `shared` with `result`: sent, cancelled, failed (once per tap on Share).
- `scan_failed` with `why`: error, no_answer, dropped. Away sends neither `scan_started` nor `scan_failed`; it shows as `opened` with no scan.

No names, no addresses. The privacy policy gets one line for this event; publishing it needs the owner's OK before the release.

### 4.7 Share picture

- **What:** the Share icon in the top bar makes one picture, 1080 × 1350, and opens the system share sheet with it. No preview screen, no options.
- **The picture** (canvas board "Shared picture"): the title "My Zigbee network", three counts (devices, routers, weak links; the weak-link tile only when there is one), the map, and at the bottom the ZigDash icon, the name and zigdash.app. Always the dark look, whatever the phone's theme, so shared pictures look alike. The title and count words are in the app's language.
- **Names:** the picture shows device names exactly as the screen does. They are the user's own names and the user chooses to share; the sheet is the confirmation. No hub address, no home name, no Zigbee addresses, no network key are ever drawn.
- **How it is drawn:** the same layout and painter as the screen, painted into a `PictureRecorder` at a fixed size (no screenshot of the widget tree, so zoom, pan and the open sheet do not matter). The map is scaled to fit its box; the unconnected row is left out of the picture and counted in "devices".
- **When Share is shown:** only when a map is on screen (cached or fresh). Not in the scanning state with nothing cached. Shown in the demo home too (the picture then says "Demo" under the title).
- **Sending it:** the app has `shareText` on the `zigdash/app` channel but nothing for images. Add `shareImage(path, text)`:
  - Dart writes the PNG to the app's cache folder (`getTemporaryDirectory()/share/network-map.png`, overwritten each time).
  - Android: a `FileProvider` limited to that one cache sub-folder (`cache-path name="share" path="share/"`, authority `${applicationId}.share`, not exported, read permission granted per share), `ACTION_SEND` with `image/png` and `EXTRA_TEXT`. Step 0 checks the manifest for an existing provider and reuses it if one exists.
  - iPhone: `UIActivityViewController` with the file URL and the text, anchored to the button on iPad. Follows with the next iOS merge.
  - The text that goes with it: "My Zigbee network, made with ZigDash https://zigdash.app/?utm_source=share&utm_campaign=network_map" (one string, translated; apps that take only an image drop it).
- **Failures:** a write or share error shows one line, "Couldn't share the picture."; nothing else changes.
- **Not in this plan:** asking for a GitHub star. The repository's README carries a GitHub Sponsors button, and the standing rule keeps Sponsors out of the store builds, so a link from the app to the repository needs its own decision.

## 5. Tests

- **Parser fixtures:** a 2.x answer; a 1.42 answer; only `linkquality`; numeric relationships including 2 and 3; missing names; failed routers; link to an unknown node; link to self; all-zero address; hub only; 250 nodes (parses and lays out under 200 ms in the test).
- **Parent choice (table tests):** end device heard by two routers with and without `relationship == 1`; router chain three deep; router heard in one direction only; a link heard in both directions with different values; an island with no path to the hub.
- **Merge:** a sleeping device added as "not seen"; a disabled device and a Green Power device left out.
- **Layout:** same input gives the same positions; no two nodes on one ring overlap for 5, 40 and 150 nodes.
- **Request:** `ready()` awaited before publish; wrong transaction ignored; error status; no answer at the computed wait; connection drop mid-scan ends at once; relay endpoint answers away without publishing; reopening the screen joins the running scan (one publish only); the same request over the Home Assistant client, where `ready()` has no test yet.
- **Screen (widget tests):** each row of the table in 4.4; entry present for `mqtt` and `homeAssistant`, absent for `z2mPage`; the ⋯ menu's Refresh still refreshes; demo map publishes nothing; tap opens the sheet and Open device navigates.
- **Home delete:** removes the cache file.
- **Share picture:** the picture renders at 1080 × 1350 for 1, 16 and 150 nodes without throwing; it has the title, the counts and the footer and no unconnected row; the weak-link tile is absent with no weak link; the demo picture says Demo; Share is absent while scanning with nothing cached; the channel is called with a path inside the cache `share/` folder; a failing channel shows the one line and sends `shared failed`. Android: an instrumented check on the emulator that the share sheet opens with an `image/png` stream and that the provider refuses a path outside `share/`.
- No golden images (they only render on Linux CI).
- **Real run before release:** the scratch fake hub, then the owner's hub (one scan, a read; asked first) and the Home Assistant home on the Pi, on the Android emulator and a real phone, with screenshots for the owner.

## 6. Steps

| # | Step | Size |
|---|---|---|
| 0 | Re-read the Zigbee2MQTT files at the current tag; read the herdsman request timeout and fix the wait formula; update section 3 | 0.5 day |
| 1 | Request, scan provider, parser, parent choice, merge, with tests | 1.5 days |
| 2 | Layout, painter, screen states, sheet | 2.5 days |
| 3 | Menu entry, demo map, cache and delete, texts in 13 languages, analytics event, policy line | 1 day |
| 3b | Share picture: renderer, `shareImage` on Android, tests | 1 day |
| 4 | Independent code score to 9, emulator and real-hub run, screenshots | 0.5 day |

About 7 days. Ships as Android 3.13.0; iOS follows with the next iOS merge. Each release step (internal testing, production, policy, merge) asks the owner as usual.

## 7. Risks

| Risk | Answer |
|---|---|
| The scan loads a large network for minutes | Never automatic; one per home held by a provider; the text says it takes minutes |
| Two phones in one home scan at once | Accepted: Zigbee2MQTT runs both; each phone gets its own answer by transaction id |
| Big networks are crowded on a phone | Parent links only, rings that grow, zoom; crowding of fans accepted in version 1 |
| Sleepy devices missing from the scan | Added from the device list as "not seen in this scan" |
| Zigbee2MQTT 3.0 removes `linkquality` | `lqi` is read first; unknown fields ignored; one fixture per version |
| A shared picture shows something private | Only names the user typed and already sees; no addresses, keys or home name are drawn; a test pins the list of things drawn |
| The file provider exposes app files | It covers one cache sub-folder only, is not exported, and a test proves a path outside it is refused |
| Nobody uses it | The read below decides |

## 8. Read after release

Three weeks after it is live on Android, from the `network_map` event and `app_started`:

- The unit is the **session** (`session_id`, which every event carries; the analytics keep no install or user id).
- **Reach** = sessions with at least one `network_map opened` where `demo = no`, divided by sessions with `app_started` where `demo = no`, on 3.13.0 or later. (`app_started` carries no transport, so `z2mPage` homes, which cannot open the map, are in the denominator; accepted.)
- **Shares** = sessions with `shared sent`. Installs that follow a share are read from Play acquisition and the site's visits with `utm_campaign=network_map`.
- **Scan success** = `scan_done` divided by `scan_started`. It is counted over events, not sessions: a scan can end after the user left, and a scan cut short by an app kill counts as not done.

Decision:

- **Extend** (router links toggle, weak-link list) at reach of 3% of sessions or more and scan success of 80% or more.
- **Leave as is** at reach between 1% and 3%.
- **Under 1%:** no more work on it; it stays in the menu.
- If scan success is under 80%, fix that before anything else, whatever the reach.
- **Share:** keep it whatever the count (it costs nothing to keep); if there are at least 10 shares and any install with the campaign tag in three weeks, make the picture better (themes, a caption). No shares at all: leave it.
