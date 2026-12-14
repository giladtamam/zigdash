# Gate: press with one tap (opt-in)

Status: built on feat/gate-one-tap (2026-12-11; plan scored 6, 8, 9).
D1 as written: the same at home and away, until the owner says otherwise.

## Why

On a step-by-step gate with no door sensor the app asks for a 1 s hold
on every press. First field feedback: the daily user wants one click,
like the gate's own remote. The hold is not a safety device (the gate's
photocells and force limit are); it only prevents slips. So the phone's
user may choose one tap, off by default.

## Scope

Only gates where `gateAppOnly(gate)` is true with `openUnconfirmed`
false: step-by-step input, no sensor (gate_shortcuts.dart:82). A gate
with a sensor keeps today's rules in full: there the app knows "open",
and one tap that closes a gate known to be open is not what was asked.

It changes the gate's button wherever the app draws it from
`gate_controls.dart`: the dashboard tile and the gate page's hero
(gate_page.dart, same `GateActionButton`). Nothing else: widgets, quick
settings, NFC, shortcuts and the car still cannot press such a gate
(shortcut_gates.dart:259 sends `hold: false`), and People's service
presses stay `expect: 'closed'` (hub/src/people.js:991).

## What the user sees

One switch row in the gate page's rows card (the card that holds "Gate
alerts", gate_page.dart:163), shown on Android and iOS, at home and
away, only for a gate in scope:

    Press with one tap            [ off ]

On: the button reads "Press" and takes one tap. The line under it
("May stop or close the gate", today's `GateWarning.mayClose` line)
stays, so the tile keeps its height and the screen-reader label still
says it. After the press the chip is "Pressed", as after a hold.

## Decisions

1. **Per phone.** No hub format change, no Engine change; works with
   Engine 3.12.0 as installed. Each phone turns it on itself.
2. **A tap goes out as a hold on the wire.** The Engine refuses
   `expect: 'closed'` on a sensorless step gate (`may_be_open`,
   hub/src/gates.js:961, :1008-1010); only `expect: 'any'` skips the
   sensor check, and tap and hold differ in nothing else on the hub. So
   the one-tap button calls `press(hold: true)`; the answer maps to
   `pressedHold`.
3. **Same at home and away.** The hold works away today (the hub takes
   `any` from away); one tap does too. One rule, nothing to explain.
   OWNER DECISION D1: confirm, or ask for "hold when away".
4. **A retry after an uncertain press stays a hold.** After `noAnswer`
   (the ON went out, the gate may be moving), `pressedElsewhere`
   (another phone pressed < 3 s ago) and `unreachable`, a second pulse
   would stop or reverse the gate: the button is the hold, as today.
5. **Default off.** Read after the first installs (below).

## Button rules (gate_tile_view.dart)

`gateTileView` gets `oneTap` (bool, default false; the caller passes
true only for a gate in scope). New `GateAction.tapPress`: one tap,
sends `hold: true`, keeps the warning.

| Branch (gate in scope, so `sensor == null`) | Today | oneTap on |
|---|---|---|
| idle (`:278`) | hold, No sensor | **tapPress**, No sensor |
| last = `maybeOpen` | hold, Not pressed | **tapPress**, Not pressed |
| last = `late`, `notSent` (nothing went out) | hold, Not pressed | **tapPress**, Not pressed |
| last = `noAnswer`, `pressedElsewhere`, `unreachable` | hold | hold (unchanged) |
| `openUnconfirmed` | hold | hold (out of scope) |

Everything else is unchanged, including the 3 s "Pressed" state in
which the button is disabled (`pressedFor`, gate_press_client.dart:76):
a quick double tap sends nothing. A tap after those 3 s while the gate
still travels presses again, exactly as a hold or the remote would.

## Code

- `gate_store.dart`: `gatesOneTapKey(connectionId)` =
  `'gates.oneTap.$connectionId'`, a JSON list of normalised ieees
  (the `gatesOpenUnconfirmed` pattern, :130-162, as a list); get/set +
  provider.
  Add the key to `forgetHomeGates` (:57-75). No other pruning: an
  entry for a gate that was removed, or that later got a sensor or an
  OPEN input, is inert (out of scope → no row, no tapPress). A relay
  removed and marked again on the same Home keeps this phone's choice;
  that is accepted (same phone, same relay).
- `gate_tile_view.dart`: `oneTap`, `GateAction.tapPress`, as the table.
- `gate_controls.dart`: read the pref, pass
  `oneTap: pref && gateAppOnly(gate) && !openUnconfirmed`. `onPress`
  stays `hold: false` and `onHoldPress` stays `hold: true`, always.
- `gate_tile.dart:149` (the one exhaustive switch): tapPress = the
  normal FilledButton whose tap calls `onHoldPress` (never `onPress`), label `gateActionPress` ("Press"), semantics
  `gatePressSemantics(warning)` ("Press the gate. {warning}"), and the
  `GateWarningLine` under it as for a hold.
- `gate_page.dart` rows card + `gate_page_rows.dart`: the switch row.
- Analytics (typed events, lib/core/analytics/analytics_events.dart).
  Today an in-app press sends no event (`GatePress` is only the
  headless surfaces' replay, shortcut_usage.dart:79-97, and stays as it
  is). Two new events, no gate or Home ids:
  `GateOneTapChanged(on)` when the switch changes; and
  `GateAppPress(oneTap: on|off)`, sent by `gateControls`
  (gate_controls.dart, which knows the scope and the pref) from its
  `onHoldPress` wrapper, only for a gate in scope, once per press the
  hub accepted (the result `pressedHold`).
- l10n, 13 languages: `gateOneTap`, `gateActionPress`,
  `gatePressSemantics`.

No change in hub/, relay/, lib/shortcuts/, People.

## Tests

- `gate_tile_view_test.dart`: every table row, oneTap on and off; a
  sensor gate and an OPEN-input gate ignore oneTap.
- `gate_store_test.dart`: per connection and ieee, default off, gone
  after `forgetHomeGates`; a stale entry for a gate with a sensor gives
  no tapPress (with the view test).
- New `gate_controls_test.dart`: pref on + gate in scope → view is
  tapPress; pref on a sensor gate → not; `GateAppPress` sent with the
  right value only for a gate in scope.
- `gate_tile_test.dart`: a tap on the tapPress button calls
  `onHoldPress`, not `onPress`.
- `gate_tile_test.dart`: label "Press", warning line present, semantics
  label carries the warning; golden (Linux, via the CI branch).
- `gate_page_test.dart` / `gate_page_rows_test.dart`: row only for a
  gate in scope, on iOS too; the hero button follows the switch.
- `gate_press_client_test.dart`: `busy` from a second phone still maps
  to `pressedElsewhere` (unit; no emulator step needs two phones).
- Emulator against the bench hub (bench relay only): switch on → one
  tap presses, chip "Pressed", button disabled 3 s.

## Read (for the default)

Four weeks after release, from `GateAppPress` (sensorless step gates
only): the share of presses, and of daily users as the analytics tool
counts them, with `oneTap: on`.
`GateOneTapChanged` shows how many turned it on and back off. Most
phones on → propose flipping the default. The privacy policy lists
every event by name: `store/PRIVACY.md` gains the two rows and the gates
section names them (the owner approves the text before it is published;
the "From 3.14" in the rows follows the release's real number).

On a wall display or kiosk that has dimmed, the touch that wakes the
screen does not press from the tile (`wallDimmedProvider`); the next tap
does.

## Release

Owed before the release, each with the owner's go: the Press tile golden
(Linux CI only), the emulator step against the bench hub, a test that
motion at night dims the tiles' flag too, and the owner's approval of
the privacy policy text.

App-only, next ZigDash release (Android + iOS). Building and releasing
need the owner's go: a new gate feature before the first installs are
done (the 2026-12-08 rule is his to lift).

## Not in this plan

A hub-wide per-gate setting; one tap on gates with a sensor; widgets,
NFC, shortcuts, the car or People pressing a sensorless gate.
