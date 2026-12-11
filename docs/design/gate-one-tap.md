# Gate tile: press with one tap (opt-in)

Status: plan, rev 1 (2026-12-11). Nothing built.

## Why

On a step-by-step gate with no sensor, the tile asks for a 1 s hold on
every press. First field feedback: the daily user wants one click, like
the gate's own remote. The hold is not a safety device (the gate's
photocells and force limit are); it only prevents slips. So: let the
phone's user choose one tap, off by default.

## What changes for the user

One switch on the gate's page (the gear sheet, next to "Gate alerts"):

    Press with one tap            [ off ]

Off: today's behaviour, unchanged. On: wherever the tile would ask for
a hold *because the gate may be open*, it takes one tap instead. The
button's word is "Press" (never "Open"), the chip after it is "Pressed".
No extra text, no footnote.

## Decisions

1. **Per phone, not per gate on the hub.** Stored in SharedPreferences,
   keyed by connection id + gate ieee (as "Gate alerts" is per phone).
   No hub format change, no Engine change, works on Engine 3.12.0 as
   installed. Cost: each phone turns it on itself. A hub-wide owner
   decision can come later if owners ask.
2. **A tap goes out as a hold on the wire.** The Engine refuses
   `expect: 'closed'` on a sensorless step-by-step gate (`may_be_open`,
   hub/src/gates.js gatesPress + gatesSensorWhy); only `expect: 'any'`
   skips the sensor check, and the Engine cannot tell a hold from a tap.
   So in one-tap mode the tile's tap calls `press(hold: true)`. The
   answer maps to `pressedHold` → chip "Pressed", which is the honest
   word. All other Engine refusals (late, busy 3 s, stopped, blocked)
   stay as they are; the 3 s busy gap already swallows a double tap.
3. **In-app tile only.** Widgets, quick settings, NFC, shortcuts and the
   car keep today's rule (lib/shortcuts/shortcut_gates.dart sends
   `hold: false`; gate_shortcuts.dart keeps sensorless step gates
   app-only). People's service presses (hub/src/people.js: `expect`
   must be 'closed') are untouched. Not in this change.
4. **Default off.** Read after the first installs: if most phones with a
   sensorless gate turn it on, flip the default in a later release.

## Tile rules (lib/features/gates/gate_tile_view.dart)

`gateTileView` gets one new input, `oneTap` (bool, default false). A new
action `GateAction.tapPress` = one tap that sends `hold: true`.
With `oneTap` on, each of today's `hold(...)` results becomes:

| Today's branch | Today | With oneTap |
|---|---|---|
| idle, `sensor == null` | hold, chip No sensor | tapPress, chip No sensor |
| idle, sensor says open / unknown / silent | hold, sensor's chip | tapPress, same chip |
| last = `maybeOpen` (step gate) | hold, chip Not pressed | tapPress, chip Not pressed |
| last = late / unreachable / noAnswer / notSent / pressedElsewhere, not tapSafe | hold, that chip | tapPress, that chip |
| `openUnconfirmed` (setup left with an unconfirmed OPEN input) | hold | **hold (unchanged)** |

Unchanged with oneTap on: every `GateAction.tap` (OPEN input, or sensor
closed and fresh: still `hold: false`, chip "Opening"), `tryAgain`,
`pressing`, `pressed`, all `_cantReach`/`checking`/`updateApp` states.
The `GateWarning.mayClose` line is not shown for tapPress (the user
chose it; no warning text under a one-tap button).

## Code

- `gate_store.dart` (or gate_phone.dart, where per-phone gate prefs
  live): `gateOneTap(prefs, connectionId, ieee)` get/set + a provider.
- `gate_tile_view.dart`: the `oneTap` input and `GateAction.tapPress`,
  as the table.
- `gate_controls.dart`: pass `oneTap`; `onPress` for tapPress calls
  `live.press!(hold: true)`.
- `gate_tile.dart`: tapPress renders the normal tap button with the
  label "Press"; semantics label "Press the gate".
- `gate_page_rows.dart` / gate page sheet: the switch row. Shown only
  for a step-by-step gate (on an OPEN-input gate every press is already
  one tap).
- Analytics: one event `gate_one_tap` {on: true|false} when the switch
  changes (no ids), for the default-flip read.
- l10n: `gateOneTap` ("Press with one tap"), `gatePressLabel`
  ("Press"), `gatePressSemantics`; 13 languages.

No change in hub/, relay/, shortcuts/, People.

## Tests

- gate_tile_view tests: each row of the table with oneTap on and off;
  openUnconfirmed stays hold; OPEN-input and sensor-closed stay
  `tap` + `hold: false`.
- gate_controls test: tapPress sends `hold: true`; tap sends
  `hold: false`.
- Pref test: per connection + ieee; another gate and another Home are
  not affected; default false.
- Widget test: the switch is absent on an OPEN-input gate.
- Goldens: tile with "Press" (Linux goldens via the CI branch).
- On the emulator against the bench hub (bench relay only): sensorless
  step gate, switch on → one tap presses, chip "Pressed"; second tap
  within 3 s → "Not pressed" (busy), no second pulse.

## Release

App-only, in the next ZigDash release (Android + iOS). Building and
releasing need the owner's go: it is a new gate feature before the
first installs are done (the 2026-12-08 rule is his to lift).

## Not in this plan

- A hub-wide (per gate) setting.
- One tap for widgets, NFC, shortcuts, the car, or People's presses on
  a sensorless gate (today those cannot press such a gate at all; worth
  its own look).
