# Device page by kind: the plug first

Status: step 1 built on `feat/device-page-count` (2026-12-12), not
released. Step 2 waits for the read (owner, D1). The plan (rev 2.1) was
scored 7 (rev 1), then 9 (rev 2); rev 2.1 adds the review's three
wording notes. The build was scored 8, 8, then 9 (2026-12-12): the two
8s asked for tests of three rules, not for code. "Step 1 as built"
lists where the build differs.
A second track behind setup (see "Where this sits").

## Why

The device page (devices-tablet-1.13.md §4, `device_page.dart`) has one
layout for every device. For a plug it hides or misorders what matters:

1. **Voltage is hidden on the page.** `_readings` drops `voltage` with
   battery and link quality (the `health` set, device_page.dart:466), and
   the health card doesn't show it either. The tile's sheet does show it
   (`profile.readings`, device_sheet.dart:454).
2. **The History card opens on a reading that isn't recorded.**
   `_DeviceHistory` starts on the first numeric reading in expose order
   (`_i = 0`, device_page.dart:618). The recorder keeps only the tile's
   first reading by rank (`historyShownOnDeviceTile`,
   history_config.dart:61; for a plug, `power`). A SONOFF S60ZBTPF exposes
   `energy` first, so its card opens on "not recorded" while `power` sits
   on the third chip.
3. **Device pages are never counted.** `feature_used` with `device_page`
   has 0 rows since the self-hosted table starts (2026-11-09).
   - **Phones** open the page with `push`: devices_screen.dart:103,
     device_sheet.dart:120, tile_actions_sheet.dart:157,
     network_map_screen.dart:392, alerts_screen.dart:143,
     panel_form_screen.topics.dart:99 and shortcut_app_bridge.dart:207.
   - **Why a push isn't seen.** In go_router 14.8.1 a push doesn't change
     `currentConfiguration.uri`: `RouteMatchList.push` copies only
     `matches` (match.dart:584). So `featureForPath`
     (analytics_tracker.dart:44) still sees `.../devices`, the Devices
     tab, which is already counted once per session.
   - **Tablets** swap the detail pane with no route at all
     (lib/features/home/list_detail.dart:45). `initialIeee` is never
     passed outside tests, so the pane never selects a device on its own.

**What we know.** 30 days to 2026-12-12, counted in sessions unless noted;
the Play robot and debug builds are excluded.

**Home sessions** are sessions whose app start had a real Home, or that
finished setup. Demo-only sessions are out. There were 1,483 of them
(2,838 sessions in all), and 29% were on tablets.
- **Devices tab:** 329.
- **Controlling a device:** 610. The app sends one event per session, so
  the kind is the *first* device controlled:
  - colour light 176;
  - plug or switch 149;
  - light 143;
  - generic 108;
  - cover 34.
- **Tiles added:**
  - plug or switch: 42 tiles in 17 sessions;
  - climate: 32 tiles in 15 sessions;
  - colour light: 20 in 13;
  - light: 20 in 6.
- **History: 172.** This includes device-page views.
  - The page builds its History card inline, and `HistorySheet.initState`
    sends `history` (history_sheet.dart:121-125).
  - `ListView` builds a card only when it comes near the screen, so moving
    the card changes this count even when nobody's behaviour changes.

**Why the plug first:**
- The page gets the most wrong for it (items 1 and 2).
- It is the second most common first control.
- It has the most tiles added, by tiles and about even with climate by
  sessions (17 vs 15).
- Newer SONOFF plugs report their own daily and monthly use, and the page
  buries it.

**"Plug" here** means `DeviceClass.switchPlug`, labelled "Switch or
plug". That class also covers wall switches, relays without metering and
multi-gang devices. Each case is handled below.

## A page per kind, like the gate?

No separate pages, routes or modes. A gate has its own page because a
press can close a gate on someone, which is why it has the hold, the
sensor, People and notices. A plug needs none of that. There stays one
device page, and its **top card** follows the kind.

No ZigGate mode either. It was removed on 2026-12-01 (f76d8834, "one
app, gates are dashboard devices"). People stays as it is.

## Where this sits

Setup is where value is lost: 14% of setups finish overall, and 50% once
a hub is reached (value-research and setup-ceiling reads, Dec 2026).
Nothing here changes setup. This track serves the people who got
through. Step 1 is small and fixes a blind spot; step 2 waits for its
read.

## Step 1: count, voltage, History order (ships alone)

1. **Count the page in the page.**
   - **What is sent.** `DevicePage` sends
     `FeatureUsed(Feature.devicePage, tile: profile.deviceClass)` once the
     device and its Home are known (the page has only `connectionId`, and
     the demo check needs the Home's host): in a post-frame callback on
     the first build that has both, guarded by a flag on the State. That covers phones
     (pushed) and tablets, where each selection is a new State through
     `ValueKey(selected)`.
   - **What isn't.** Nothing is sent for the demo Home
     (`isDemoConnection(host)`, as `app_started` counts real Homes only).
     Nothing is sent for a relay that is a gate either: its page is the
     gate page, even though the network map can still open its device
     page.
   - **The address rule goes.** `featureForPath` stops answering
     `devicePage` and returns null for anything below `/devices`. A later
     router change can then never count `/devices/network-map` as a
     device page.
   - **Once per kind per session.** `Analytics.track`
     (analytics.dart:188-195) keys its once-per-session check by feature
     and kind for `devicePage`, so one session can count a plug page and
     a climate page. Every other feature keeps its key.
   - **Policy (owner approves, D2).** The `feature_used` row
     (store/PRIVACY.md:247) changes "device page" to "device page (from
     <release>, once per kind of device in a session, with only the kind,
     such as "light" or "switch or plug"; never which device)".
   - **`history`** keeps its meaning; the read splits it instead.
2. **Voltage on mains devices.** `voltage` leaves the hidden set when all
   three hold:
   - its unit is `V`;
   - the device has no battery expose (`profile.battery == null`);
   - its power source doesn't start with "Battery".

   Battery voltage stays hidden: it comes in mV with a diagnostic
   category, or from a battery device.

   The row is hidden while it has no value, and the page sends no `/get`.
   The S60ZBTPF doesn't set up reporting for voltage, so on some plugs
   the row may stay hidden. Mains voltage barely moves, so a
   last-reported value is fine.
3. **The History card opens on the recorded reading.**
   - **Order:** its numeric chips sort by the rank `profile.readings`
     already uses (temperature, humidity, power, energy, pressure,
     illuminance, voltage, current). Unknown readings come after those,
     and ties keep expose order: the sort compares rank, then index,
     since Dart's sort isn't stable.
   - **Shared rank:** it moves out of the getter
     (device_profile.dart:160-183) into a shared `readingRank(property)`.
   - **Result:** on a plug the first chip is `power`, the recorded one; on
     a climate sensor, temperature. This follows what a device tile
     records. A reading tile that records something else, say `energy`,
     still opens on the rank's first chip. Opening on whatever the
     recorder keeps is out of scope.
   - **Unchanged:** the Readings card keeps its order, so a motion
     sensor's Motion row stays above its illuminance. No new strings.

**Tests, each failing first where it fixes a bug:**
- **The real router.** Pushing `Routes.homeDevice` sends one
  `feature_used` `device_page` with `tile: switch_plug`.
- **The tablet pane.** At expanded width, selecting a row sends one
  event. A second plug in the same session sends none, and a climate
  sensor sends one.
- **Sends none:**
  - pushing `Routes.homeNetworkMap`;
  - the demo Home's plug (run first against the page count without the
    demo check, where it must fail);
  - a gate relay's device page.
- **`featureForPath`.** `/devices/0x1` gives null, and `/devices` still
  gives `devicesTab` (analytics_ui_test.dart:576-577 changes).
- **Voltage, from an S60ZBTPF-shaped fixture.** The fixture's exposes, in
  order: energy, the switch, `power_on_behavior` (config), current,
  voltage (V), power, then the three counters.
  - Voltage shows.
  - It is hidden with no value.
  - It is hidden on an Aqara-shaped sensor (mV with a battery), and on a
    battery device whose voltage is in V.
- **History order.** The S60ZBTPF fixture opens on Power, and a climate
  fixture on Temperature.
- **Readings order.** A motion sensor with illuminance keeps its Readings
  order.
- Not checked on a real S60ZBTPF: the owner has none (2026-12-12), so
  step 1 rests on fixtures with its exposes.

### Step 1 as built (2026-12-12)

Where the build differs from the text above, or adds to it:

- **Voltage with no value.** Only the Readings row is hidden. The
  History chip stays, so a late first report can't move the chosen chip.
- **When the page counts.** It waits for the device and for the Home's
  row to be found, so a Home that isn't known sends nothing.
- **One page, one count.** The page's flag fixes the kind it first drew.
  A device still being interviewed lists nothing yet and counts as
  generic, also when its exposes arrive while the page is open. The flag
  resets when the same page is given another device or Home.
- **Gates.** The gate check reads the same list the page draws by
  (`homeGatesNow`). A phone that hasn't heard of a gate yet draws its
  relay as a switch, and counts it as one.
- **Rank.** `readingRank(property)` and `byReadingRank(features)` in
  device_profile.dart. `profile.readings` gives what it gave before for
  up to 32 readings. Above that the old sort wasn't stable; readings
  without a rank now keep the device's order.
- **Voltage's edge.** A battery device with no battery reading and no
  battery power source, whose voltage is in V, shows that voltage. The
  three conditions allow it. Zigbee2MQTT's `battery_voltage` (the
  property `voltage`) is in mV, so this should be rare. That is from
  research/z2m-health-data.md, not checked again against the converters.
- **A voltage the tile records and the page hides.** On a battery device
  whose only ranked reading is a voltage in V, the tile records that
  voltage, the page hides it, and History opens on another reading. That
  was so before this step.
- **Files.** Five, not four: analytics_events.dart changed too (comments
  only).
- **Policy row.** It says "from 3.14.1" until the release sets the real
  number, with the policy's date.
- **Tests.**
  - Each rule was also run against the code with the rule taken out, and
    its test failed there.
  - The network map is checked through the real router by its address
    (`go`), not by a push: a push changes no address at all.
  - One guard has no test: the `mounted` check before sending. Nothing a
    user or the count sees changes without it.
- **Emulator check** (debug copy, a fake hub with the S60ZBTPF's
  exposes, usage data on):
  - Phone width: the plug, a climate sensor and a light each sent one
    `device_page` row with their kind. Opening the plug again sent none.
  - Expanded width, a new session: the plug and the climate sensor in
    the pane each sent one row. Selecting the plug again sent none.
  - The plug's page showed Voltage 231 V and opened History on Power.
    Started with no voltage reported, it showed no Voltage row. The row
    came when a voltage arrived.
  - The climate sensor's page opened History on Temperature, with no
    row for its battery's voltage.

## Read after step 1 (decides step 2)

- **Set:** Home sessions (defined above) on the release with step 1 or
  newer.
- **When:** once that set reaches 900 sessions, about three weeks at
  today's roughly 300 a week.
- **What:** sessions with a device page, by kind, per 100 Home sessions.
  Phones and tablets are read apart, because a wall tablet's app can run
  for days and counts once per run.
- **Bar for step 2:**
  - plug or switch pages in **at least 3 of every 100** Home sessions (27
    of 900): build step 2;
  - **under 1 in 100** (9 of 900): stop this track, because people don't
    look at device pages;
  - in between: the owner decides (D1).

  The bar is read on all Home sessions together. The phone and tablet
  split is reported beside it and doesn't decide.

  The plug count is an upper bound: "switch or plug" also counts
  multi-gang devices, which step 2 leaves as they are, and unmetered
  wall switches, which get the top without numbers. It also counts a
  gate's relay opened on a phone that hasn't heard of the gate yet.
- **Also reported:**
  - History sessions with and without a device page in the same session,
    so the History-to-Pro count can be read apart from the page's
    layout;
  - the order of the other kinds, which picks the next top.

## Step 2: the plug's top card

**Who.**
- **Gets the top:** a `switchPlug` device with exactly one switch, that
  isn't a gate (`gate == null`, device_page.dart:307) and isn't
  unsupported.
- **Without metering** (wall switches, plain relays): the same top,
  without numbers.
- **Multi-gang devices:** keep today's control card, one row per
  endpoint.
- **A kiosk** can't reach the page (`kioskRedirect`, app_router.dart:104).

**What the user sees.** One card at the top, in place of the control
card:

          45 W                     ← power now; only if metered
    0.42 kWh today · 7.3 kWh this month   ← only if the plug reports them
    [        Turn off        ]     ← the one action; amber when on

**Numbers.** Only what the device reports:
- **`power`, as "now".** Hidden while the device is offline or has no
  value, so a stale "45 W" never shows. The header already says Offline.
  "Offline" is known only when Zigbee2MQTT tracks availability
  (`offline` is `online == false`, device_health.dart:69). Without it, a
  dead plug keeps its last watts. That is the same limit as the
  header's state line, accepted, not a bug.
- **`energy_today` and `energy_month`, when exposed.** Of the converters
  checked (SONOFF, Tuya, IKEA, Philips), only these newer SONOFF plugs
  and relays report a day and a month: S60ZBTPF, S60ZBTPG, MINI-ZB1GP,
  MINI-ZB1GSP, BASIC-ZB1GSP and S61SZBTPB. Two Tuya heater thermostats
  report a day, but they aren't plugs.
- **Stays in Readings:** `energy_yesterday` and the lifetime `energy`
  total (a counter since install isn't an at-a-glance number), and
  voltage and current.
- **Leaves Readings:** what the top shows leaves only the Readings card.
  The History chips and "Add as reading tile" keep it.

**The button.** It says what it will do, and sends exactly that:
- on: "Turn off" sends `value_off`;
- off: "Turn on" sends `value_on`;
- not reported yet: "Turn on or off" (`deviceToggle`), which sends
  `DeviceCommand.toggle` as today: `value_toggle`, or ON without one.

So a stale "on" sends OFF to a plug that is already off and nothing
changes, where a toggle would turn it on. The commands go through
`sendDeviceCommand` with a new `DeviceCommand.set(f, on:)`, so control
counting is unchanged.

**What stays where it is:**
- the header (icon, state line, model);
- "This relay opens a gate", under the top;
- the History card, now opening on power (step 1);
- Health and Dashboards.

**Accessibility.** Hebrew mirrors. At text scale 2.0 the numbers wrap
under each other. The screen reader says "45 watts now".

**Code.**
- **The card:** `PlugTop` in `devices/widgets/device_top.dart`.
- **The choice:** `deviceTopFor(profile, gate, health)` returns the plug
  top or null, and null keeps today's layout. `_DeviceBody` draws its
  result in place of the control card. The Readings card, alone, leaves
  out what the top shows.
- **Strings, 13 languages:** `deviceNow`, `deviceToday`,
  `deviceThisMonth`, `deviceTurnOn`, `deviceTurnOff`.
- **Untouched:** hub/, the Engine and the tile sheet.

**Tests.**
- **When the top shows:** for a single-switch plug only. Not for
  multi-gang devices, a gate, an unsupported device, a light or a cover.
- **Metered:**
  - the big watts show;
  - they are hidden when offline or with no value;
  - the counter line appears only with `energy_today` or `energy_month`.
- **No duplicates.** The Readings card has none; the History chips still
  include Power.
- **The button:**
  - each label sends its command;
  - with state on, it sends OFF, never a toggle;
  - with no state, it toggles.
- **Goldens:**
  - plug on, plug off and unmetered relay;
  - Hebrew, 2.0 text and dark;
  - CI images, plus Linux images through the throwaway `ci/update-goldens`
    branch.
- **Emulator:** the Demo home's "Kitchen plug" (demo_home.dart:54), with
  screenshots before asking for a release.

## Later kinds (named only)

Each needs its own plan, ordered by the read:
- **Climate:** big temperature, then humidity.
- **Door, motion and leak:** the state word and when it last changed.
- **Light:** a big switch, then brightness.
- **Cover:** position, then open, stop and close.

## Owner decisions

- **D1.** Build step 2 now, or after the read? Recommended: after the
  read. **Decided 2026-12-12: after the read.**
- **D2.** Approve the policy text for the kind on `device_page`.
  **Approved 2026-12-12, as written.**
- **D3 (later).** The same plug top in the tile's sheet. That is where a
  tile tap goes, so it reaches far more people than the page, which is
  why it waits until the page proves the design.
- **D4 (later).** Usage for plugs without counters. Two sources:
  - Today's kWh from History: the recorder would have to record `energy`
    too.
  - "On 3 h today" from the Engine's tallies: recorded since 3.2.2 for
    lights, plugs, doors and motion with a tile, but shown nowhere.

  Both reach only Homes whose hub records History. In 30 days, 25
  sessions finished the hub recorder's setup and 27 chose this phone.

## Not in this plan

- **The tile sheet** (D3).
- **Settings the page hides.** Config exposes such as power-on behaviour,
  LED and child lock; the sheet shows them read-only under "More".
- **Also out:**
  - energy prices;
  - bar charts;
  - tops for multi-gang devices;
  - computed usage (D4);
  - any hub or Engine change;
  - new routes;
  - setup.

## Cost and release

- **Step 1:**
  - five app files (analytics.dart, analytics_events.dart,
    analytics_tracker.dart, device_page.dart, device_profile.dart);
  - tests;
  - the policy row;
  - no strings and no goldens.

  It rides with the next release.
- **Step 2:**
  - one widget, one command and 5 strings in 13 languages (cs, de, en,
    es, fr, he, it, nb, nl, pl, pt, ru, sv);
  - goldens, including the Linux CI branch;
  - emulator screenshots;
  - an independent score of the build.

  iOS gets both with the next iOS merge.

Building and releasing either step needs the owner's go.
