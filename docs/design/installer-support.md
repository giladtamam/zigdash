# Remote support for installed Homes

Status: scope, rev 1 (2026-12-07). Not built. Not scored yet.
Goal (owner): support a customer's ZigGate install from away; a visit is the
last resort.

## 1. What goes wrong, and what can reach it

Every fault below happened on the owner's own SMHUB Nano between October and
December 2026, or in the two-phone People test.

| # | Fault | Zigbee2MQTT | Engine | Reachable through the relay? |
|---|---|---|---|---|
| F1 | Hub OS update or reset loses the Node library path; Zigbee2MQTT won't start | down | down | no |
| F2 | Hub reset regenerates Zigbee2MQTT's data folder (new network, no devices) | up, empty | up, no gates | no (the relay login is gone with the data) |
| F3 | Reset button line stuck: the hub factory-resets itself (21 of 32 boots) | down | down | no |
| F4 | Broker closed to the LAN, or its login changed, after a reboot | up or down | up or down | only if Zigbee2MQTT still reaches the broker |
| F5 | Broker restarted; retained bridge topics missing ("No devices found") | up | up | yes: a Zigbee2MQTT restart |
| F6 | Coordinator firmware half-flashed; radio in bootloader | looping | down | no |
| F7 | A device stops answering (weak link, flat battery, left the network) | up | up | seen: yes; fixed: sometimes (re-pair = visit) |
| F8 | Engine out of date, or stopped itself | up | old/stopped | yes |
| F9 | Customer changed a setting (Allow Anonymous off, People off, caps) | up | up | yes |
| F10 | Power or Wi-Fi at the house | – | – | no (seen only as "offline") |

Six of ten need a way into the hub that does not depend on Zigbee2MQTT.
So the plan has two channels, and the second is the larger half:

- **Channel A, through the Engine** (F5, F7, F8, F9, and seeing F10):
  a support login the hub itself limits.
- **Channel B, into the hub's OS** (F1–F4, F6): a path that works with
  Zigbee2MQTT down.

And one thing that removes faults instead of reaching them:

- **Install baseline** (F1, F3, part of F2/F4): what the installer sets on the
  hub before leaving.

## 2. Facts from the code (main 54e20891)

- The relay cannot read a Home: hub and phones seal everything with one
  Home key (hub/src/engine.js:222-248, lib/remote/remote_seal.dart).
- **Every phone holds the same key and the same broker role**
  (relay/verifier/server.mjs:437-447; remote_setup.dart:302). Commands go to
  one topic, `homes/<id>/c`, with no sender field the hub can trust
  (relay_mqtt_client.dart:144-152). The hub cannot tell phones apart, so
  **"a phone that cannot press" is impossible on today's channel.**
- Chat already has what is needed: a client enrolled **at home only**, with
  its own key, token hash, scope and topics `homes/<id>/x/<opaque>`, its own
  broker ACL, replay protection and an audit (hub/src/chat.js:158-171,
  326-345, 473-520; server.mjs:466-470). Chat refuses gates
  (chat.js:575-582).
- Gate guards that apply to every sender already exist: `gatesHit`
  (gates.js:1167-1177: names, endpoints, groups, and **every `bridge/`
  topic once a gate exists**) and the `command()`/`send()` wraps
  (gates.js:272-280).
- From away the allow-list has no `bridge/` at all (engine.js:255-262), and
  `bridge/state|info|devices` are not mirrored (engine.js:838-843). So
  today nobody away sees Zigbee2MQTT's version, state or device list, and
  nobody away can restart it.
- Unmarking a gate lifts every guard; it is home-only (gates.js:705).
- The verifier knows very little about a Home: kind, expiry, phone
  logins; for People Homes the last pong and the press log. It does not
  know whether a hub is online or its Engine version. Presence is published
  in plain text on `homes/<id>/hub` with a will (engine.js:742, 777), but
  the verifier does not subscribe to it.
- docs/design/support.md §1 says support never asks for remote access. It
  must be amended (§8).

## 3. Rules

1. **The hub decides.** A support login's limits are enforced in the
   Engine, not in the app and not only on the relay.
2. **Support never holds the Home key**, the relay phone login, the broker
   password, the People service key or the gate PIN hash, and nothing it
   can read contains them.
3. **Default deny.** Support can do only the verbs of §4.3. A verb is added
   only with a written argument that it cannot operate, unmark or re-wire a
   gate.
4. **The customer sees it and can end it**: one row in the app with a
   switch, and a log of every support action, readable on their phone.
5. **Enrolment is at home**, at the install, as Chat's is. Nobody can be
   made a support login from away, including us.
6. **Channel B is not "no-press".** Anything with a shell on the hub can
   publish to the gate's relay on the home broker. The plan says so to the
   customer in writing (install agreement) and limits Channel B by a fixed
   verb list where it can (§5).

## 4. Channel A: the support login

### 4.1 Shape

A third Engine client kind next to phones and Chat: `support`.

- Enrolled at home by the installer's phone from the customer's Home:
  the app makes a key and a token, sends
  `zigdash/support/set {v, name, key, hash}` on the **home broker**
  (refused when it arrives sealed from away), and asks the verifier for a
  login `support-<home>-<hex>` whose ACL allows only its two opaque topics
  under `homes/<id>/x/` (publish request, read answer) and denies `c`,
  `s/#`, `hub` and `svc/c`. It is not a row in `phones` and cannot use any
  phone route (add/remove phones, hub login, Chat tickets, People routes).
- One support login per Home. The Engine keeps it in
  `zigdash-support.json` (mode 600). A hub backup made by the app leaves
  this file out.
- The login works only while the Home is entitled (Pro), like every relay
  login.
- Turning it off (customer's switch, or `zigdash/support/set {off}` from a
  phone of the Home, at home or away) deletes the Engine's record at once;
  the verifier login is removed when the phone next reaches the verifier.

### 4.2 What support can read (request/answer, never the phones' mirror)

One request, `health`, answered with a fixed document the Engine builds:

- Engine: version, running/stopped and why, rules loaded/unknown, uptime,
  relay connected.
- Zigbee2MQTT: version, bridge state, permit-join state, coordinator type
  and firmware, channel. **Not** the network key, PAN ids or the config.
- Devices: friendly name, model, last seen, availability, link quality,
  battery, interview state; for gate devices also the gate's input kind,
  sensor state and "left open". **No** command topics, no other state
  values (support sees that a light exists, not whether it is on).
- Gates: the last 20 history rows as the app shows them.
- People: on/off, caps, counts. No names, emails or numbers.
- Hub backups: when the last one was taken (if the app's hub backup is on).

A second request, `log`, returns the last 100 Zigbee2MQTT log lines of
level warning and above, with any line containing `key`, `password` or
`token` dropped.

### 4.3 What support can do (verbs)

| Verb | Fixes | Why it cannot operate a gate |
|---|---|---|
| `z2m_restart` | F5 | Zigbee2MQTT restores relay state as it was; Engine's OFF watchdog covers an ON left over (gates.js). Refused while a gate press is in flight. |
| `engine_update` | F8 | The **hub** fetches the Engine of a version tag from the fixed release URL (as the app's `engineSourceUrl`), checks its SHA-256 against a list signed with a release key whose public half is built into the Engine (new: the Engine pins no key today; the private half stays off the relay host), and installs it. Support names a version, never sends code. Downgrades refused. |
| `engine_start` | F8 | Starts the Engine's rules after `stopped_self`. No device command. |
| `device_ping` | F7 | A `get` of `linkquality` on a non-gate device; `gatesHit` refuses gate devices. |
| `permit_join {seconds ≤ 254}` | F7 | Opens joining so the customer can re-pair with support on the phone. A joined device is not a gate until marked, which is home-only. Refused unless the customer's phone confirmed within 10 minutes (`zigdash/support/ok` from a phone of the Home). |

Not verbs, on purpose: any `set`, device rename or remove, bind, groups,
`bridge/request/options`, `extension/save`, automations, People settings,
phones, gate mark/unmark, gate press or ping, backups restore. Each either
can operate a gate, re-wire one, or lift a guard.

Enforcement: support requests arrive only on the support topics and are
handled only by `supportRequest()`, which has the verb table above and
nothing else; it never calls `remoteApply`, `gatesDown` or `gatesAsk`.
Rate limit: 6 verbs an hour, 30 reads an hour. Every request (verb, read,
refusal) is a row in `zigdash/support/log` (retained, last 200, mirrored to
the Home's phones).

### 4.4 The app

- **Customer's side**: Settings › Remote control › "Installer support":
  on/off and the log. Shown only when a support login exists.
- **Installer's side**: a Home added as "support" appears in the Home list
  with a tool icon. It opens one screen: the health document as a page
  (Hub, Zigbee2MQTT, Devices, Gate, Log) and the five verbs as buttons.
  None of the normal Home screens are used, so no existing screen gets a
  second transport.
- Installer mode is turned on by importing a support file made at
  enrolment; there is no installer secret or flag in the public repo.

## 5. Channel B: into the hub's OS

Known: the hub runs OpenRC, has SSH on 22, a static Tailscale install
worked on it in October (in /opt/bin), `/etc` is an overlay lost on resets,
`/opt` mostly survives a reset but a full flash wipes it; homes are behind
NAT, sometimes double.

Two candidates, decided by spike T0:

- **B1, mesh VPN + SSH** (Tailscale or equal), on a tailnet that holds only
  the installer's computer and customers' hubs, each hub tagged so it can
  be reached but can reach nothing. Full shell: fixes F1–F4 and F6. Not
  limited; rule 6 applies.
- **B2, a small agent** started from `/opt` by OpenRC, outbound-only to the
  relay, with a fixed verb list: `status`, `logs`, `z2m_start|stop|restart`,
  `fix_node_path` (the wrapper), `broker_open` (re-apply the listener and
  login from Zigbee2MQTT's own config), `restore_factory_backup` (the
  recipe of 2026-12-06), `reboot`. Limited and auditable; much more to
  build; cannot fix what its verbs did not foresee.

Recommendation before the spike: **B1 for the pilots**, with the customer's
written consent and the hub's SSH set to key-only; B2 only if installs grow
past what one trusted installer covers.

T0 must answer, on the owner's hub (needs the owner at home with the sudo
password):

1. What survives a factory reset and an OS update: `/opt/bin`, the OpenRC
   service, the VPN's state. If the state is lost, can a pre-authorised,
   tagged key in the SMHUB's own backup bring it back unattended?
2. Does it connect from behind double NAT with no port forward?
3. Idle memory and CPU on the Nano.
4. Does SMHUB OS 1.0.2 let us pin SSH to key-only and survive a reset?

If (1) fails, Channel B cannot fix F2/F3 and the install baseline carries
them alone.

## 6. Install baseline (no code)

Set by the installer before leaving; written into the installer guide:

- The `factory-reset-button` service off (F3), re-checked by `health`
  (Channel B `status`).
- The Node wrapper in place (F1).
- Hub OS auto-update off; updates only by the installer after the "sold
  hub baseline" check (business plan rule).
- The app's hub backup on, plus one off-hub copy of the full data folder
  taken at install (it holds the network key: stored encrypted, never in
  the repo).
- Broker with a login, Zigbee2MQTT given the same login (People's guide).
- Channel A enrolled; Channel B installed and tested from outside the
  house before leaving.

## 7. Fleet page (private)

- The verifier subscribes to `homes/+/hub` (plain `online`/`offline`) and
  keeps, per Home, the state and the time it changed.
- A new admin command `homes status` (cli.mjs, admin socket) lists Homes
  with: online since / offline since, Home kind, People on, last People
  press. No customer names: those live in the installer's own records,
  keyed by Home id, outside the repo and outside the server.
- The existing monitor (deploy/monitor.sh, Telegram) gains one check:
  an installed Home offline for more than 30 minutes → one message.
  "Installed" = a list of Home ids in the monitor's env file.
- A web page is not built in this plan; the CLI and the alert are enough
  for the pilots.

## 8. Privacy, consent, documents

- docs/design/support.md §1: add that an installed Home may have installer
  support, enrolled at the house with the customer present, limited as
  §4, switchable by the customer.
- store/PRIVACY.md: a section "Installer support" (what the installer can
  see and do, the log, the switch, that it exists only where an installer
  set it up), and that the relay keeps each Home's online/offline time.
  Published only with the owner's OK.
- Install agreement (outside the repo): Channel A as above; Channel B in
  plain words: the installer can sign in to the hub to repair it, and a
  person with that access could operate the gate.

## 9. Stages

| Stage | What | Evenings | Removes or reaches |
|---|---|---|---|
| S0 | Install baseline in the installer guide; verifier presence + `homes status` + offline alert | 2 | F1, F3; sees F10 and every "hub down" |
| S1 | T0 spike, then Channel B1 set up on the owner's hub and written as an install step | 2–3 | F1–F4, F6 |
| S2 | Channel A read side: Engine support client, enrolment, verifier login + ACL, `health` and `log`, customer row + log, installer screen | 7–9 | sees F5, F7, F8, F9 |
| S3 | Channel A verbs (five), customer confirm for `permit_join`, signed Engine list | 4–5 | fixes F5, F8, part of F7 |

S0 + S1 (4–5 evenings) cover what the first three pilots need; with them a
visit is left for dead hardware, house power or Wi-Fi, and re-pairing.
S2 + S3 (11–14 evenings) make support possible **without** shell access to
the customer's hub, which is what a second installer or a cautious customer
would need.

## 10. Risks

1. **Channel B is a standing shell into customers' homes.** A stolen
   installer computer is every customer's gate. Mitigations: disk
   encryption, key with a passphrase, tailnet ACL, per-hub expiry so access
   lapses unless renewed, and S2/S3 as the way to stop needing it.
2. **A verb that turns out to operate a gate.** Default deny, the written
   argument per verb, and tests that run each verb against a Home whose
   every device is a gate.
3. **Engine update by support** is code execution on the hub. Only a
   pinned, signed, tagged release; never a URL or body from the request.
4. **The support log is on the hub.** A reset loses it. The verifier keeps
   a count of support requests per Home per day (no content) so a gap is
   visible.
5. **SMHUB resets wipe Channel B** (T0 question 1).

## 11. Owner decisions

- **O1** Pilots on S0 + S1 only (recommended), with S2/S3 built after the
  pilots show which faults really occur; or build S2/S3 first.
- **O2** Channel B for pilots: full shell with written consent
  (recommended), or wait for the limited agent (B2).
- **O3** Channel A: standing access the customer can switch off
  (recommended), or off by default and switched on by the customer per
  case.
