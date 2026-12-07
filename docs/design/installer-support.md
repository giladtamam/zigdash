# Remote support for installed Homes

Status: scope, rev 2 (2026-12-07). Rev 1 scored 5/10; §12 lists where each
finding went. Not built.
Goal (owner): support a customer's ZigGate install from away; a visit is the
last resort.

**What rev 2 changes.** Rev 1 tried to scope four stages at once. The review
confirmed the order (baseline and hub access first, for three pilot
installs) and showed the in-app support login to be two to three times
larger than estimated and full of open safety questions. Rev 2 is therefore
a build-ready scope for **stages S0 and S1 only**. The in-app support login
("Channel A") is reduced to §10: a decision gate after the pilots and the
requirements its own plan must meet. Nothing of Channel A is built from
this document.

## 1. What goes wrong

Every fault below happened on the owner's SMHUB Nano between October and
December 2026, or in the two-phone People test, except F11–F13 (known from
the code).

| # | Fault | Zigbee2MQTT | Fixed by |
|---|---|---|---|
| F1 | OS update or reset loses the Node library path; Zigbee2MQTT won't start | down | baseline; hub access |
| F2 | Reset regenerates Zigbee2MQTT's data folder (new network, no devices) | up, empty | hub access (restore) |
| F3 | Reset button line stuck: the hub factory-resets itself (21 of 32 boots) | down | baseline |
| F4 | Broker closed to the LAN or its login changed (a reboot; or the customer turned Allow Anonymous off while Zigbee2MQTT has no login) | up, cut off | hub access |
| F5 | Broker restarted; retained bridge topics missing ("No devices found") | up | hub access (restart Zigbee2MQTT) |
| F6 | Coordinator firmware half-flashed; radio in bootloader | looping | hub access |
| F7 | A device stops answering (weak link, flat battery, left the network) | up | seen by hub access; a sensor can be re-paired with the customer on the phone; **the gate's relay is re-paired only on a visit** (a reset relay loses its inching and power-on settings, gate-press.md layer 1) |
| F8 | Engine out of date or stopped itself; or removed / external JS off / failed to load | up | the customer's app at home (it installs the Engine); hub access to see why |
| F9 | Customer changed People, caps or remote settings | up | the customer's app, guided by phone |
| F10 | Power or Wi-Fi at the house | – | seen as "offline"; the customer |
| F11 | Relay login refused (pass ended, Home deleted) | up | the verifier's CLI |
| F12 | Hub clock wrong after a reset (1970): presses, People and TLS fail | up | hub access |
| F13 | Disk full, or a damaged `zigdash-*.json` | up or down | hub access |

Nine of thirteen need a way into the hub's OS that does not depend on
Zigbee2MQTT, and that same way also covers the rest. Hub access is the
whole of remote support for the pilots.

## 2. Facts this scope rests on

- The relay cannot read a Home's devices: hub and phones seal them with the
  Home key (hub/src/engine.js:222-248). People and Chat use their own
  channels.
- Hub presence is plain text: `homes/<id>/hub` = `online` / `offline`,
  retained, with an MQTT will (engine.js:742, 777). The verifier does not
  read it today; its broker logins are `admin` (dynamic-security control
  only, relay/verifier/server.mjs:1320-1327) and `zigdash-svc`
  (`homes/+/svc/*` only, off without `PEOPLE_KEY_FILE`,
  relay/verifier/svc.mjs:241-265).
- store/PRIVACY.md says the relay "keeps no connection or access logs"
  (lines 783, 822). S0 changes that for installed Homes only (§7).
- The monitor is relay/deploy/monitor.sh (Telegram to the owner).
- Zigbee2MQTT's data folder holds every secret of the Home:
  `zigdash-remote.json` (Home key, hub relay login), `configuration.yaml`
  (broker password, Zigbee network key), `zigdash-people-key.json`,
  `zigdash-gates.json` (PIN hash).
- The SMHUB (owner's unit, OS 1.0.2): OpenRC; SSH on 22; a web console that
  needs the sudo password; `/etc` is an overlay lost at a reset; `/opt` is
  ext4 but a reset replaced `/opt/bin/node`; a reset leaves a **full**
  backup of the data folder at `/mnt/user/.factory-backup/` (found
  2026-12-06, and used to repair the hub with nothing re-paired); logs are
  RAM-only; SSH host keys change at every reset; the settings UI has a
  Tailscale switch ("Not Enabled" on 2026-10-17); a hand-installed static
  Tailscale in `/opt/bin` worked in October and was lost at the full flash.
- docs/design/support.md §1 says support never asks for remote access
  (line 19). It must be amended (§7).

## 3. Rules

1. **Hub access is full access.** Whoever can sign in to the hub can read
   every secret of the Home and can operate the gate. This scope does not
   pretend otherwise: the customer agrees to it in writing, and everything
   below exists to keep that access narrow, known and revocable.
2. **Secrets stay in the customer's house.** The installer keeps no copy
   of a customer's data folder, Home key or network key. Repairs use the
   copies on the hub.
3. **The customer knows.** Before each session the installer tells the
   customer (WhatsApp), and afterwards what was done. The agreement names
   this.
4. **It ends cleanly.** A customer who leaves the service is off the
   installer's network and keys the same day (§5.5).
5. **Nothing customer-specific in the public repo**: no names, addresses,
   Home ids, keys, tailnet names or prices. Records live in the installer's
   own files.

## 4. S0: install baseline, and knowing a hub is down

### 4.1 Baseline (installer guide, no app code)

Set on the hub before leaving, each with its check:

| Step | Against | Check |
|---|---|---|
| `factory-reset-button` service off | F3 | `rc-service factory-reset-button status` = stopped, not in runlevel |
| Node wrapper (`/opt/bin/node` → `LD_LIBRARY_PATH=/opt/lib`) | F1 | Zigbee2MQTT starts through the service, not only from the shell |
| OS and Zigbee2MQTT updates only by the installer | F1, F2 | automatic update off in the hub's settings, if it has one (T0) |
| Hub passwords changed from the defaults (web, SSH, sudo) | rule 1 | sign-in with the default fails |
| Broker with a login, Zigbee2MQTT given the same login | F4 | anonymous connect refused; Zigbee2MQTT online |
| Hub clock from the network | F12 | `date` right after a reboot |
| The app's hub backup on, on the customer's phone | F2 | a backup listed in the app |
| A **baseline copy** of the data folder on the hub itself, outside it (`/mnt/user/zigdash-baseline/`, root, 600), taken after the gate works | F2 | a restore drill on the owner's hub (T0) |
| Hub access (§5) working from outside the house | all | sign-in over mobile data before leaving |

The baseline copy never leaves the hub (rule 2). It is refreshed by the
installer after any re-pairing. Whether `/mnt/user` survives a reset and an
OS update is T0's first question; the reset's own
`/mnt/user/.factory-backup/` suggests it does.

### 4.2 Presence on the verifier

Only for Homes the installer installed.

- New table `installed_homes (home PRIMARY KEY, since, online, changed_at)`.
  Rows are added and removed by the admin CLI only (admin socket, as the
  `people …` commands): `homes install <home>`, `homes uninstall <home>`,
  `homes status`.
- A new broker login `zigdash-presence` with its own role: subscribe
  `homes/+/hub`, receive on it, nothing else (created at start like
  `zigdash-svc`, but **not** tied to `PEOPLE_KEY_FILE`). The broker cannot
  filter by a list, so the verifier receives every Home's presence; it
  **drops any message whose Home is not in `installed_homes` without
  storing or logging it**.
- For an installed Home it stores the state and the time it changed: one
  row, overwritten. No history.
- `homes status` prints: Home id, online/offline, since when. No names.
- New module `relay/verifier/presence.mjs` (not `support.mjs`, which is
  People's admin tooling).
- Start-up: retained messages give the current state at once. A Home with
  no message 60 s after the subscription is `unknown`, not offline.
- `homes uninstall` and a deleted Home (`deleteHome`,
  server.mjs:616-646) remove the row.

### 4.3 Alert

relay/deploy/monitor.sh gains one check, reading through the admin CLI:
an installed Home `offline` for more than 30 minutes → one Telegram message
to the owner with the Home id's first 6 characters, once per outage, and
"back" when it returns. `unknown` never alerts. A verifier restart does not
alert: the 30 minutes count from `changed_at`, which is stored.

### 4.4 Tests (S0)

Against the real local Mosquitto, as the verifier's tests run today:
presence stored for an installed Home and dropped for another; the
presence login cannot publish anywhere and cannot read `homes/+/s/#`,
`c`, `svc/*`; state survives a verifier restart; `unknown` after start;
`uninstall` and `deleteHome` remove the row; the CLI output carries no
contact data; monitor: one alert per outage, none for `unknown`.

## 5. S1: hub access (Channel B)

### 5.1 Shape

A mesh VPN on the hub and SSH over it, to the installer's computer only.

- **Tailnet**: one, holding only the installer's computer and customers'
  hubs. Hubs are tagged `tag:hub`. ACL: installer → `tag:hub:22` and
  nothing else; hubs → nothing. So the hub's broker (1883) and web pages
  (80, 8080) are **not** reachable over the tailnet, and hubs cannot reach
  each other.
- Hub side: `--accept-dns=false --accept-routes=false`, no exit node, no
  subnet routes, Tailscale SSH **off** (plain sshd, so access does not
  depend on the tailnet's identity provider alone).
- **SSH**: key-only if the hub keeps that across a reset (T0); a separate
  key per hub, each with a passphrase, on the installer's encrypted disk.
  The hub's sudo password is unique per hub and kept in the installer's
  password manager.
- **Expiry**: tagged nodes do not expire in Tailscale, so expiry is a
  record, not a mechanism: the installer's customer file has a "support
  until" date (the warranty), and the monthly check (§5.4) removes hubs
  past it.
- **Rejoining after a reset** is not automatic. No auth key is stored on
  the hub or in any backup. The installer makes a one-time, tagged,
  pre-approved key that expires in a day; the customer pastes it into the
  hub's Tailscale setting (or one console line), guided by phone. If the
  customer cannot, it is a visit.

Which Tailscale: the SMHUB's own settings switch if it meets the list
above (part of the OS, so it should survive an OS update); else the static
install in `/opt/bin` with an OpenRC service. T0 decides.

### 5.2 T0 spike (owner's hub; needs the owner at home with the sudo password)

1. The SMHUB's built-in Tailscale: can it take an auth key and the flags
   of §5.1; does it start at boot; does it survive a reboot, an OS update
   and a factory reset (state kept, or a clean rejoin with a new key)?
   Else the same questions for the static install.
2. Double NAT, no port forward: does it connect, direct or relayed, and is
   an SSH session usable when relayed?
3. What survives a factory reset: `/mnt/user/zigdash-baseline/`,
   `/opt/bin` additions, the OpenRC service, sshd settings and
   `authorized_keys`, the changed passwords.
4. Cold boot with a 1970 clock: does the clock set before the VPN starts,
   and does the VPN recover if not?
5. Idle memory and CPU on the Nano; free space on `/opt` and `/mnt/user`.
6. Restore drill: with Zigbee2MQTT stopped, restore the data folder from
   the baseline copy over SSH; Zigbee2MQTT logs "network matches config";
   the bench relay answers. **Bench relay only, never the real gate.**
7. Reaching it from the installer's computer only: a second device on the
   tailnet without the ACL grant is refused; ports 80, 1883, 8080 are
   refused over the tailnet.

T0 ends with a one-page result. If question 1 fails for both installs,
S1 stops and the owner decides between a visit-based pilot and building a
hub agent (out of scope here).

### 5.3 Runbooks (installer guide; the commands already proved on the owner's hub)

One per fault F1–F8, F12, F13: what to look at, the fix, the check after.
Each starts with "is a gate press in flight or the gate open?" (ask the
customer) and none sends a command to the gate's relay. Restoring uses the
baseline copy or the reset's own backup on the hub.

### 5.4 Keeping it honest

- Before a session: a message to the customer. After: what was found and
  done. The same two lines go into the installer's customer file with the
  time.
- Monthly: list the tailnet's hubs against the customer file; remove any
  past its date or not in the file; confirm each remaining hub's sshd
  still refuses passwords.
- The installer's computer: full-disk encryption, screen lock, the
  tailnet account with two-step sign-in.
- A lost or stolen computer: remove it from the tailnet at once (from a
  phone), then rotate each hub's SSH key at the next contact.

### 5.5 When a customer leaves

Same day: remove the hub from the tailnet; the customer turns Tailscale
off on the hub (guided) or the installer does it in a last session;
remove the installer's key from `authorized_keys`; hand the customer the
hub's sudo password; `homes uninstall <home>`; delete the installer's
records of the hub's passwords. The baseline copy stays on the hub: it is
the customer's.

## 6. What the pilots get from S0 + S1

Reached from away: F1–F6, F8 (diagnosis), F12, F13. Guided by phone: F7
for sensors, F8 (the customer's app updates the Engine), F9. Seen: F10.
A visit remains for: dead hardware, house power or Wi-Fi the customer
cannot fix, re-pairing the gate's relay, and a reset the customer cannot
help rejoin.

## 7. Privacy, consent, documents

Each is published only with the owner's OK.

- **store/PRIVACY.md**, the relay section: the "no connection or access
  logs" sentences gain an exception, and a short new section "Homes set
  up by an installer": for a Home an installer set up with the owner's
  agreement, the relay keeps whether the hub is connected and since when
  (one value, no history), to warn the installer when the hub goes
  offline; it is deleted when the installer's service for the Home ends
  or the Home is removed; the warning is sent to the installer through
  Telegram and carries part of the Home's id, nothing else; legal basis:
  the service contract. Homes without an installer are not recorded.
- **docs/design/support.md §1**: in-app support never asks for remote
  access; an installer's own service is separate and governed by its
  agreement.
- **Install agreement** (outside the repo): hub access in plain words,
  including that it could operate the gate and read the hub's settings;
  that Tailscale (a US company) carries the connection; the two messages
  per session; the "support until" date; how to end it.
- Nothing in the app changes in S0 or S1, so there are no strings and no
  release.

## 8. Stages and size

| Stage | What | Evenings |
|---|---|---|
| S0 | Baseline in the installer guide; `presence.mjs`, the broker login and role, CLI, monitor check, tests; PRIVACY.md text | 2–3 |
| S1 | T0 spike (one evening at the owner's home); runbooks; agreement text; set up on the owner's hub as install zero | 2–4, depending on T0 |

Total 4–7 evenings. The verifier change ships with a normal verifier
deploy (owner's OK, as always).

## 9. Risks

1. **A standing way into customers' hubs.** Mitigations: §5.1's ACL,
   per-hub keys with passphrases, §5.4, and option O2b (access off until
   the customer turns it on).
2. **A reset removes the VPN** and the customer cannot rejoin it → a
   visit. T0 measures how likely; the baseline removes the known cause of
   resets (F3).
3. **The built-in Tailscale changes with an SMHUB OS update.** OS updates
   are done only by the installer, one hub (the owner's) first.
4. **Presence for all Homes passes through the verifier's process.** It
   is dropped unread for Homes not installed; a test proves nothing is
   stored or logged.
5. **One installer.** Everything here assumes the owner alone. A second
   technician needs per-person tailnet users and keys, and is the point
   where §10 becomes necessary.

## 10. Later: support without hub access (Channel A)

Not built from this document. **Gate**: after three pilot installs and
three months, or when a second installer or a customer who refuses hub
access appears, whichever is first. Input: the installer's session log
(which faults, how often, how many could have been handled with less than
a shell).

Size, corrected by the review: 22–32 evenings (the Engine client, the
verifier, a new transport and screen in the app, customer screens, 13
languages, signing for Engine updates, tests).

Its own plan must be scored to 9 and must settle, at least:

- **Enrolment on the customer's phone**, at home, sealed with the Home
  key; the installer receives a one-time QR. A dedicated broker role per
  support login with receive denied by default; rows cleaned up in
  `switchHome` and `deleteHome`; bound to the Home's key hash so a
  re-paired hub drops it.
- **Default-deny verbs**, each argued against the gate; checks made
  directly (`gatesIsGate`, not `gatesHit`, which ignores `/get` and the
  settle); refused while `pending`, `offTimers` or a watched ON exist;
  limits kept on disk so a restart does not reset them.
- **Reads that cannot leak**: gate history without names or phone ids; a
  log filter that drops whole classes of lines (publish failures,
  `zigdash/` payloads, URLs with logins), not three words; size caps for
  the 64 KB relay limit.
- **Engine update** from a signed manifest with a pinned key, a raw
  release URL, strict version rules, a syntax check before install, and a
  proven way for an extension to replace itself without leaving the hub
  with none.
- **Joining** only for non-gate devices, with a sealed, one-time
  confirmation from the customer's phone and a screen for it; closed at
  once when support is switched off.
- **The customer's switch and log**, kept on disk, mirrored to the Home's
  phones; what the switch does and does not cover while hub access also
  exists.
- Hub backup and restore leaving the support file out
  (`hubBackupSecretFiles`, hub/zigdash-restore.js; `zigdash-chat.json` is
  missing from both today and should be fixed with it).
- iPhone on both sides; a second named installer; the house sold
  (`people move-owner`).

## 11. Owner decisions

- **O1** Build S0 + S1 now for the pilots and decide Channel A at the
  gate of §10 (recommended).
- **O2** Hub access for the pilots: (a) on all the time, with the
  agreement and §5.4 (recommended for three pilots: a dead hub can be
  repaired before the customer notices); or (b) off until the customer
  turns it on from the hub's own page when support is needed (narrower,
  but every repair starts with the customer at home).
- **O3** S0 changes the relay's privacy text for installed Homes (§7).
  OK to publish with the S0 deploy?

## 12. Where rev 1's findings went

| Finding | Where |
|---|---|
| B1 `device_ping` / `gatesHit` | §10 (verbs: direct checks) |
| B2 off-hub data folder vs "no secrets" | §3 rules 1–2, §4.1 (copy stays on the hub) |
| B3 enrolment and broker roles | §10 (enrolment) |
| B4 log and health leaks, sizes | §10 (reads) |
| B5 restart, update, joining | §10 (verbs, update, joining); F7 in §1 |
| B6 Tailscale expiry, stored auth key, ACL, passwords, keys, logging, offboarding | §5.1, §5.4, §5.5, §4.1, T0 4–5, 7 |
| B7 presence plumbing; request counting | §4.2, §4.3; counting dropped with Channel A |
| B8 privacy contradictions | §7; scope limited to installed Homes (§4.2); Engine-download and dormant-code lines belong to §10 |
| NB1 sizing | §8, §10 |
| NB2 fault table | §1 (F7–F9 corrected, F11–F13 added) |
| NB3 edge cases, naming, tests, path | §4.2 (`presence.mjs`), §4.4, §4.3 path, §9.5, §10 |
