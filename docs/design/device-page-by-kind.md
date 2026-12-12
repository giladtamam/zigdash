# Device page by kind: the plug first

Status: plan rev 1 (2026-12-12), not scored, nothing built.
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
   has 0 rows, ever. Phones open the page with `push` (devices_screen.dart:103,
   device_sheet.dart:120, tile_actions_sheet.dart:157,
   network_map_screen.dart:392, alerts_screen.dart:143,
   panel_form_screen.topics.dart:99, shortcut_app_bridge.dart:207). In
   go_router 14.8.1 a push doesn't change `currentConfiguration.uri`
   (`RouteMatchList.push` only copies `matches`, match.dart:584), so
   `featureForPath` (analytics_tracker.dart:44) still sees `.../devices`.
   That is the Devices tab, already counted once per session. Tablets
   swap the detail pane with no route at all (list_detail.dart:45).
   `initialIeee` is never passed, so the pane never selects a device on
   its own.

What we know, 30 days to 2026-12-12, in sessions unless noted (Play robot
and debug builds excluded):

- 1,335 sessions had a Home (2,838 in all). The Devices tab was opened in
  568.
- **Controlling a device: 621.** One event per session, so the kind is the
  *first* device controlled in the session: colour light 177, plug or
  switch 154, light 146, generic 110, cover 34.
- **Tiles added, counted as tiles:**
  - plug or switch: 72, in 26 sessions;
  - climate: 71, in 36 sessions;
  - light: 40, in 16;
  - colour light: 26, in 14.
- **History: 240.** This count includes device-page views:
  - The page builds its History card inline, and `HistorySheet.initState`
    sends `history` (history_sheet.dart:121-125).
  - `ListView` builds a card only when it comes near the screen.
  - So moving the card changes this count when nobody's behaviour has
    changed.

**Why the plug first:**
- The page gets the most wrong for it (items 1 and 2).
- It is the second most common first control.
- It has the most tiles added.
- Newer SONOFF plugs report their own daily and monthly use, which the
  page buries.

Climate wins on sessions (36 vs 26). "Most added" is true only when
counting tiles.

**"Plug" here** means `DeviceClass.switchPlug`, labelled "Switch or
plug". That class also covers wall switches, relays without metering and
multi-gang devices; each case is handled below.

## A page per kind, like the gate?

No separate pages, routes or modes. A gate has its own page because a
press can close a gate on someone, which is why it has the hold, the
sensor, People and notices. A plug needs none of that. There stays one
device page, and its **top card** follows the kind.

No ZigGate mode either. It was removed on 2026-12-01 (f76d8834, "one
app, gates are dashboard devices"). People stays as it is.

## Where this sits

Setup is where value is lost (14% of setups finish overall, 50% once a
hub is reached; value-research and setup-ceiling reads, Dec 2026).
Nothing here changes setup. This track serves the people who got
through, about 1,335 Home sessions a month. Step 1 is small and fixes a
blind spot; step 2 waits for its read.

## Step 1: count, voltage, order (ships alone)

1. **Count the page in the page.**
   - **What is sent.** `DevicePage` sends
     `FeatureUsed(Feature.devicePage, tile: profile.deviceClass)` once the
     device is known: in a post-frame callback on the first build with a
     device, guarded by a flag on the State. That covers phones (pushed)
     and tablets: each selection is a new State through
     `ValueKey(selected)`.
   - **The address rule goes.** `featureForPath` stops answering
     `devicePage` and returns null for anything below `/devices`. A
     future router change can then never count `/devices/network-map` as
     a device page.
   - **One per kind per session.** `Analytics.track` (analytics.dart:188-195)
     keys the once-per-session check by feature and kind for
     `devicePage`, so one session can count a plug page and a climate
     page. Every other feature keeps its key.
   - **Policy (owner approves the text, D2).** The `feature_used` row
     (store/PRIVACY.md:247) changes "device page" to "device page (from
     <release>, with only the kind of device, such as "light" or "switch
     or plug"; never which device)".
   - `history` keeps its meaning. The read splits it instead (below).
2. **Voltage on mains devices.** `voltage` leaves the hidden set when all
   three hold:
   - its unit is `V`;
   - the device has no battery expose (`profile.battery == null`);
   - its power source doesn't start with "Battery".

   Battery voltage (mV, or any battery device) stays hidden.
3. **Numbers in the tile's order.** The Readings card and the History
   chips sort by the rank `profile.readings` already uses:
   - the order is temperature, humidity, power, energy, pressure,
     illuminance, voltage, current;
   - unknown readings come last, in expose order;
   - the sort is stable;
   - the rank moves out of the getter (device_profile.dart:160-183) into
     a shared `readingRank(property)`.

   On a plug the first chip is then `power`, the recorded one, and on a
   climate sensor it is temperature. No new strings.

**Tests, each failing first where it fixes a bug:**
- **The real router.** Pushing `Routes.homeDevice` sends one
  `feature_used` `device_page` with `tile: switch_plug`.
- **The tablet pane.** At expanded width, selecting a row sends one;
  selecting a second plug in the same session sends none, and a climate
  sensor sends one.
- **The network map.** Pushing `Routes.homeNetworkMap` sends no
  `device_page`.
- **`featureForPath`.** `/devices/0x1` gives null, and `/devices` still
  gives `devicesTab` (analytics_ui_test.dart:576-577 changes).
- **Voltage, from an S60ZBTPF-shaped fixture.** That fixture puts energy
  first, then the switch, `power_on_behavior` (config), current, voltage
  (V), power and the three counters. On it, voltage shows.
  - Hidden on an Aqara-shaped sensor (voltage in mV with a battery).
  - Hidden on a battery device whose voltage is in V.
- **History.** The S60ZBTPF fixture's History card opens on Power, and a
  climate fixture's opens on Temperature.
- **Readings order.** Power, energy, voltage, current, then the counters.

## Read after step 1 (decides step 2)

- **When:** 3 weeks after step 1 is live. Count only sessions on that
  version, and wait until it has at least 300 Home sessions (extend to 5
  weeks if needed).
- **What:** sessions with a device page, by kind, per 100 Home sessions
  on that version.
- **Bar for step 2:**
  - plug or switch pages in **at least 3 of every 100** Home sessions
    (about 40 a month at today's traffic): build step 2;
  - **under 1 in 100** (about 13 a month): stop this track, because people
    don't look at device pages and nothing more should be built here;
  - in between: the owner decides (D1).
- **Also reported:**
  - History sessions with and without a device page in the same session,
    so the History-to-Pro count can be read apart from page layout;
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

**What the user sees.** One card at the top, in place of the control
card:

          45 W                     ← power now; only if metered
    0.42 kWh today · 7.3 kWh this month   ← only if the plug reports them
    [        Turn off        ]     ← the one action; amber when on

- **Numbers.** Only what the device reports:
  - `power` as "now";
  - `energy_today` and `energy_month` when exposed. Of the converters
    checked, the newer SONOFF models report them (S60ZBTPF, S60ZBTPG,
    MINI-ZB1GP, MINI-ZB1GSP, BASIC-ZB1GSP, S61SZBTPB), as do 2 Tuya
    models. IKEA and Philips don't.
  - The lifetime `energy` total stays in Readings; a counter since
    install isn't an at-a-glance number.
  - Numbers the top shows leave the Readings card. Voltage and current
    stay there.
- **The button.** It sends through `sendDeviceCommand` with
  `DeviceCommand.toggle`, as the switch row does today, so control
  counting is unchanged. Its label:
  - on: "Turn off";
  - off: "Turn on";
  - not reported yet: "Turn on or off" (`deviceToggle`), which sends
    TOGGLE.
- **What stays where it is:**
  - the header (icon, state line, model);
  - "This relay opens a gate", under the top;
  - the History card, which now opens on power (step 1);
  - Health and Dashboards.
- **Accessibility.** Hebrew mirrors. At text scale 2.0 the numbers wrap
  under each other. The screen reader reads "45 watts now".

**Code.**
- **The card:** `PlugTop` in `devices/widgets/device_top.dart`.
- **The choice:** `deviceTopFor(profile, gate, health)` returns the plug
  top or null, and null keeps today's layout. `_DeviceBody` draws its
  result in place of the control card.
- **Readings:** `_readings` leaves out what the top shows.
- **Strings, 13 languages:** `deviceNow`, `deviceToday`,
  `deviceThisMonth`, `deviceTurnOn`, `deviceTurnOff`.
- **Untouched:** hub/, the Engine and the tile sheet.

**Tests.**
- **When the top shows:** for a single-switch plug only. Not for
  multi-gang devices, a gate, an unsupported device, a light or a cover.
- **Metered:** the big watts show, and the counter line appears only with
  `energy_today` or `energy_month`.
- **Readings card:** no duplicate of what the top shows.
- **The button:** each label sends its command.
- **Goldens:** plug on, plug off, unmetered relay, Hebrew, 2.0 text, dark.
  CI images, plus Linux images through the throwaway `ci/update-goldens`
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
  read.
- **D2.** Approve the policy text for the kind on `device_page`.
- **D3 (later).** Put the same plug top in the tile's sheet. That is where
  a tile tap goes, so it reaches far more people than the page, which
  is why it waits until the page proves the design.
- **D4 (later).** Usage for plugs without counters. Two sources:
  - Today's kWh from History: the recorder would have to record `energy`
    too, and only Homes with a recorder have History.
  - "On 3 h today" from the Engine's tallies: recorded since 3.2.2 for
    lights, plugs, doors and motion with a tile, but shown nowhere.

  Both reach only Homes whose hub records History. In 30 days, 25
  sessions finished the hub recorder setup and 27 chose this phone.

## Not in this plan

- **The tile sheet** (D3).
- **Settings the page hides.** Config exposes such as power-on behaviour,
  LED and child lock are hidden; the sheet shows them read-only under
  "More".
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
  - three app files and the analytics key;
  - tests;
  - one policy line;
  - no strings and no goldens.

  It rides with the next release.
- **Step 2:**
  - one widget and 5 strings in 13 languages (cs, de, en, es, fr, he, it,
    nb, nl, pl, pt, ru, sv);
  - goldens, including the Linux CI branch;
  - emulator screenshots;
  - an independent score of the build.

  iOS gets both with the next iOS merge.

Building and releasing either step needs the owner's go.
