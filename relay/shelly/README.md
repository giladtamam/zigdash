# A gate on a Shelly, with no hub

A Shelly 1 Gen4 closes its dry contact for a second, and the gate's controller
takes that as a press. The Shelly is on any Wi-Fi with a way out (the house's, or
a 4G stick's) and connects to our broker by itself; nothing connects to it. Two
small programs run on it, and `../verifier/box.mjs` is their other side on the
server.

The danger of a mobile link is a press that arrives late: someone taps, the link
freezes, they drive off, and the gate opens a minute later. A command over MQTT
doesn't expire. So nothing here is a command: the Shelly hands out a pass that is
good for 5 seconds by its own running time, and closes only for that.

| Part | What it is |
|---|---|
| `src/` | the two programs, in pieces: `press` (asking, pressing, limits, the list of closings, a button, the settings) and `guard` (keeps the first one running, and the link) |
| `build.mjs` | makes the two programs for one box: only the pieces it needs, with short names, since a program has only about 25 KB of memory and its own text counts |
| `install.mjs` | writes the settings and the programs to a Shelly over its web address, reads all of it back, and says what isn't right |
| `fake/` | a stand-in for a Shelly after its documentation, for the tests; `live.mjs` runs it in real time, as a simulated Shelly |
| `test/` | below |
| `../verifier/box.mjs`, `boxlink.mjs` | the server's part, and its way to the broker; `../verifier/boxhomes.mjs` makes each box a Home of the live server (`../README.md`, "Gates with no hub") |
| `../trial/` | the trial on the desk |

## The messages

All of it is JSON at QoS 0, and never kept by the broker, except `online`. `<id>` is
the box's own number, 16 hex characters. Each box has a login that reaches only its
own topics (`boxlink.mjs`).

| Topic | From | What |
|---|---|---|
| `zg/<id>/down/ask` | server | `{n}`: may this tap press? `n`: 16 random bytes in 22 characters |
| `zg/<id>/up/pass` | Shelly | `{n, pass, sensor}`, or `{n, bad}`: the settings that are wrong, and no pass |
| `zg/<id>/down/press` | server | `{n, pass}`, right after the pass, and only if that came within 3 s of the ask by the server's clock |
| `zg/<id>/up/done` | Shelly | `{n, ok: true}` once the contact is seen closed, or `{n, why}`: `late`, `busy`, `may_be_open`, `limit`, or `switch` (it didn't close) |
| `zg/<id>/up/alive` | Shelly | its status, each minute and soon after each change |
| `zg/<id>/down/ok` | server | the answer to each status: `{button, got}`: whether the button counts (left out if there is none), and the names of the closings it has written down |
| `zg/<id>/online` | Shelly | `true`, or `false` by its will. The broker keeps this one |

With no pass in 3 s nothing is ever sent for this tap. With no `done` 8.5 s after the
ask the answer is "couldn't confirm". Once the server has answered, that tap can't
close the contact any more. A message may come twice: the same ask gets the same pass,
and the same press does nothing more.

The Shelly's own limits, whatever the server says: no pass until it has read its
settings since its start and found them right; only the last pass, once; 20 presses
an hour; nothing within 3 s of any other closing, on a step-by-step gate within 60 s
and only while a wired sensor reads closed. Its start counts as a closing. The
button: a single press, 3 s after any other closing, 20 an hour, whatever the sensor
says.

**A status:** `v` the programs' version, `step` whether they are set up as
step-by-step, `fw` the firmware's version, `up` the running time
(ms), `from` the running time when the program started, `starts` how often it has
started, `guard` false: the guard was found stopped (or that couldn't be asked),
`err` the last error, until the server has answered a status that told it, `sensor`
`open`, `closed`, `unknown` or null (there is none), `batteries` in percent, of the
button and a Bluetooth sensor, `button` null (none), true, false (switched off) or
`lost` (not set up, or its store was wiped), `bad` the settings that are wrong, or
null (not read yet), `stored` false: the list can't be stored, `closed` how long the
contact has been closed (ms), `list` below, `tC`, `rssi`, `mem` (free memory).

**The list of closings.** Each closing of the contact is one entry, whoever caused
it, stored on the Shelly until the server has named it in an `ok`:

- `{id, by, at, ms}`, with `after` for a press of the app and `from` for `other`.
  `id`: the press's `n`, or a name of its own. `by`: `app`, `button` or `other`.
  `at`: the time, null while the Shelly has none. `ms`: how long; left out while it
  goes on, null if nobody saw its end. `after`: ms since its pass. `from`: what the
  Shelly says moved it, or `found closed`.
- `{id, many, odd}`: a sum. The list holds 8; past that the two oldest become one
  entry: so many closings, so many of them not right.
- `by: "other", from: "its own count"`, with `many`: the Shelly's own count went up by
  more than the program was told of.
- `by: "store"`: there was no list when the program started: the first time, or it was
  lost. The server tells of it only if it has heard the gate before.

A closing isn't right if nobody asked for it, if it lasted over 2.5 s, if nobody saw
its end, or if it is by a press that the server never sent, or that was refused.

## The server's alerts

`closing` (one for each that wasn't right), `program` (the guard started the first
program again), `firmware` (it is another than before: the Shelly may have updated
itself), and the states `silent` (connected, but no status for 3 minutes),
`settings` (a wrong setting, an error, a list that can't be stored, the guard stopped,
the button not set up, for which a new gate has a day, a button or a sensor that it was
added without, step-by-step on one side only), `heat`, `battery` (under 20%) and
`presses` (three in a row came to nothing though it was on, or came late). A state has
one row while it lasts; what goes wrong in it once that was marked seen, or is full, for
the first time or again, begins another.

## Putting it on a Shelly

The box's file holds secrets, so it stays outside every git checkout (the tools
refuse it there). What it has is at the top of `build.mjs` and `install.mjs`.

```sh
node relay/shelly/install.mjs <box.json> <address>          # writes all of it, restarts it, and looks
node relay/shelly/install.mjs <box.json> <address> check    # only looks
node relay/shelly/install.mjs <box.json> <address> button   # the button counts from now on: at the gate, with a newly made key
```

It needs firmware 2.2.0 or later. Where Shelly's documentation doesn't say how
something behaves, the programs are made to hold either way; what has to be looked at
on a real one is in `../trial/README.md`.

`<address>` is the Shelly's own in the Wi-Fi, or 192.168.33.1 in its own network. One
that left the factory with firmware 2.0 or later speaks only HTTPS, with a certificate
that nobody but Shelly can check; the installer takes the one it meets first and sends
nothing to another. An older one is written to in the clear. So do it in a network of
your own.

**Raise `VERSION` in `build.mjs` with each change that goes onto a Shelly.**

## Tests

```sh
node relay/shelly/test/run.mjs        # the cases
node relay/shelly/test/more.mjs       # more of them
node relay/shelly/test/install.mjs    # the installer
node relay/shelly/test/chain.mjs      # the whole way of a press: the server's part, a link that freezes, the program
node relay/shelly/test/fuzz.mjs       # random days, held against what really happened to the contact
(cd relay/verifier && pnpm test)      # the server's part, also on a real broker
node relay/trial/compare.test.mjs     # the judge of the desk trial, which reads its alerts
```

After a change of `relay/verifier/box.mjs` all of them, not only the server's: the
others run on it too. `chain.mjs` and `fuzz.mjs` take a seed and a number of rounds;
then run many seeds:
`for s in $(seq 24); do node relay/shelly/test/fuzz.mjs $s 300; done`.

`rules.json` is the table of what a press gets, after which others, from the hub, from
the server and from the Shelly. The tests of all three run it, so a limit or a wait
changed in one of them fails there until the others are looked at too.

`whole.mjs` goes the whole way in real time on this computer, in about five minutes: a
phone's signed tap, the live server, a real broker over TLS, a simulated Shelly set up
by the real installer, the admin's commands and the relay's watch; with a power cut, the
broker and the server away, a new password and the hour's limit. GitHub doesn't run it:
**run it by hand before any of this goes to the real server.** It needs mosquitto
with its mosquitto_pub, openssl and dash.

`break.mjs` sees that the tests pass, then puts about 2,000 small faults into the
programs and the server's part, one at a time, and runs the tests on each (about 20
minutes; with the name of a part only there). **A fault that nothing notices is a hole in
the tests, or code that isn't needed.** Those that change nothing that matters are in
`same.json`, with the reason.

`espruino.mjs` runs the built programs in the kind of interpreter a Shelly has, and in
Node, with the same things happening to them, and compares every message, command and
stored value, also past 25 days of running, where whole numbers of 32 bits end. It
needs an Espruino 2v24 built for this computer, with 4,000 blocks of memory: the
test's own stage takes most of them.
