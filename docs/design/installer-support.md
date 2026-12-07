# Remote support for installed Homes

Status: scope, rev 5.20 (2026-12-07). The hub half of `prepare-hub` is built and its code scored **9** on the fourth review (6, 8, 8, 9; Fable agents, Neon's quota out); the first real `new --step` and `check` on the bench hub are still to run. §5.6 scored 9 at rev 5.17 (Fable agent; Neon's quota was out), its four build notes are in; rev 5.19 says how the hub half of `prepare-hub` was built (§5.6, where it differs from rev 5.18's text). S0 is live; S1's scripts are built (`tool/installer/seed/`, branch `feat/installer-seed`) and nine T0b checks were run in whole or in part on the owner's hub. §2, §5.1, §5.2, §5.3 and §5.5 say what was built and measured; §5.2 "T0b results" says what each check did and did not show; §20 lists what changed from rev 5.3 and where rev 5.4's findings (7/10) went. Rev 5.5 scored 8/10; rev 5.6 8/10 (the recover code **9**); rev 5.7 8/10; rev 5.8 **9/10**, its two notes folded in; rev 5.9 7/10; rev 5.10 **9/10** (the password block **9**), its notes folded in. Before it: rev 5.3 (2026-12-07; rev 5 scored 7/10, rev 5.1 and 5.2 8/10, rev 5.3 **9/10**,
§18 and §19 list where the findings went; T0 was run the same day and §2, §4.1
and §5 now carry its results, to be scored again; hub access moved from a mesh VPN to a
Cloudflare Tunnel per hub, §5, at the owner's choice; rev 4's §5 scored
7/10, rev 4.1's and 4.2's 8/10, rev 4.3's **9/10**; §15 and §16 list where
the findings went). Rev 1 scored 5/10, rev 2 7/10, rev 3
8/10, rev 3.1 **9/10** (its four small notes are folded in here); §12–§14 list where each finding went. Owner agreed on 2026-12-07 to
O1 (build S0 + S1 now), O2a (hub access on all the time for the pilots)
and O3 (publish the privacy change with the S0 deploy).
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
| F2 | Reset regenerates Zigbee2MQTT's data folder (new network, no devices) | up, empty | hub access (restore, §5.3), once the tunnel is back, by itself (§5.1); the data is put back by the seed package (§5.3) |
| F3 | Reset button line stuck: the hub factory-resets itself (21 of 32 boots) | down | prevented by the baseline; if it happens anyway, as F1 + F2 |
| F4 | Broker closed to the LAN or its login changed (a reboot; or the customer turned Allow Anonymous off while Zigbee2MQTT has no login) | up, cut off | hub access |
| F5 | Broker restarted; retained bridge topics missing ("No devices found") | up | hub access (restart Zigbee2MQTT) |
| F6 | Coordinator firmware half-flashed; radio in bootloader | looping | hub access |
| F7 | A device stops answering (weak link, flat battery, left the network) | up | seen by hub access; a sensor can be re-paired with the customer on the phone; **the gate's relay is re-paired only on a visit** (a reset relay loses its inching and power-on settings, gate-press.md layer 1) |
| F8 | Engine out of date or stopped itself; or removed / external JS off / failed to load | up | out of date: the customer's app at home updates a **running** Engine to the version in that app build (engine_providers.dart:403-406). Stopped itself: "Start again" in the app, also from away. Removed, external JS off or failed to load: hub access (the setting, the stop file, the log). Hub access does not install Engine code by hand: installs stay with the app, so the hub always runs a released Engine |
| F9 | Customer changed People, caps or remote settings | up | the customer's app, guided by phone |
| F10 | Power or Wi-Fi at the house | – | seen as "offline"; the customer |
| F11 | Relay login refused | up | pass ended: the verifier's CLI (`passes extend`); revoked: `passes unrevoke`. Home deleted: set Remote control up again from the customer's app at home |
| F12 | Hub clock wrong after a reset (1970): presses, People and TLS fail | up | hub access **only if the clock recovers enough for the tunnel's TLS** (T0b item 5); else the customer reboots the hub, else a visit |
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
  (lines 822-823; 617-618 for People) and that relay data "is shared with
  no one; only the Google Play purchase check goes to Google"
  (837-839). S0 changes both for installed Homes only (§7).
- Every command on the verifier's admin socket is written to
  `people_audit` (server.mjs:1265-1282), kept 24 months
  (support.mjs:92).
- When Remote control is turned off, the Engine publishes an **empty**
  retained message on `homes/<id>/hub` and disconnects cleanly
  (engine.js:823, 831), so no will is sent.
- The verifier's database is backed up daily, encrypted, to an EU bucket
  with a 30-day lock (relay/deploy/backup-db.sh).
- A Zigbee network restored from an old `coordinator_backup.json` must
  have its frame counter moved forward, or devices drop the coordinator's
  commands; hub/zigdash-restore.js does this (`COUNTER_MARGIN`,
  docs/design/hub-backup.md:55-57) and leaves the `zigdash-*.json`
  secret files alone (hub/zigdash-restore.js:23-27).
- The monitor is relay/deploy/monitor.sh (Telegram to the owner).
- Zigbee2MQTT's data folder holds every secret of the Home:
  `zigdash-remote.json` (Home key, hub relay login), `configuration.yaml`
  (broker password, Zigbee network key), `zigdash-people-key.json`,
  `zigdash-gates.json` (PIN hash).
- The SMHUB (owner's unit, OS 1.0.2): OpenRC; SSH on 22; a web console that
  needs the sudo password; `/etc` is an overlay lost at a reset; a reset leaves a **full**
  backup of the data folder at `/mnt/user/.factory-backup/` (found
  2026-12-06, and used to repair the hub with nothing re-paired); logs are
  RAM-only; SSH host keys change at every reset; the settings UI has a
  Tailscale switch ("Not Enabled" on 2026-10-17); a hand-installed static
  Tailscale in `/opt/bin` worked in October and was lost at the full flash.
  Measured on 2026-12-07 (T0, §5.2): the CPU is `riscv64` with glibc;
  488 MB of memory; OpenSSH. `/opt`, `/home`, `/var` and the `/etc`
  overlay all live on one data partition, `/mnt/user`. **A reset deletes
  everything on it except two folders, `.factory-backup` and
  `.factory-seed`**; then it installs every package file (`*.ipk`) found
  in `.factory-seed`, and the first boot runs their install scripts. A
  second small partition, `/mnt/misc` (1.7 MB free), keeps its folders
  across a reset, and the stock sshd already reads keys from
  `/mnt/misc/factory/authorized_keys`. The owner already runs Cloudflare
  Tunnels for other services, one of them for SSH.
  Measured the same day with the built scripts (T0b): `passwd` and
  `chpasswd` **fail** on OS 1.0.2 ("Authentication token manipulation
  error"): the stock rules (`/etc/pam.d/system-auth`) have
  `use_authtok` on their only password line, so the tool waits for a
  password no module supplies. The install script writes saved hashes
  into `/etc/shadow` itself and takes that word out; with the word
  out by hand, `chpasswd` worked (§5.2 row 9); `root` has a stock password of its own and sshd lets
  `root` sign in; the stock `mosquitto.conf` is all comments; sshd has
  no reload command (a HUP to the process in `/run/sshd.pid`); there is
  no clock chip, the time is saved at shutdown and read back at boot;
  the time service (`ntpd -g`, after the network is up) steps a wrong
  clock once at its start and not again while it runs;
  the saved time survives a factory reset (the fourth reset's first
  boot was dated correctly before it had a network); the hub's clock
  runs on UTC, and both the reset's backup names and
  the baseline's stamp are written from it.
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
   installer's Cloudflare account and keys the same day (§5.5).
5. **Nothing customer-specific in the public repo**: no names, addresses,
   Home ids, keys, tunnel hostnames or prices. Records live in the installer's
   own files.

## 4. S0: install baseline, and knowing a hub is down

### 4.1 Baseline (installer guide, no app code)

**Done on the installer's bench, before the hub goes to the customer**
(owner, 2026-12-07): every hub is prepared and tested at the installer's
home first. On the bench: flash the known-good OS version, check the
reset button's line reads released (F3), apply every row below that does
not depend on the customer's house, set up the tunnel and sign in over mobile
data, pair the relay (and sensor) and set its inching, run one restore
drill from the baseline copy, and leave it running a day. At the house
only what belongs to the house is left: Wi-Fi or cable, the wiring, the
gate's input check, the customer's phone, the handover sheet, the
last sign-in test from outside, and **a fresh baseline copy** once the
customer's phone has turned on Remote control and set the PIN and People
(the bench copy does not hold them). A hub that fails on the bench never
reaches a customer.

Each row with its check:

| Step | Against | Check |
|---|---|---|
| `factory-reset-button` service off | F3 | `rc-service factory-reset-button status` = stopped, not in runlevel |
| The library path as the service's environment (`/etc/conf.d/zigbee2mqtt`: `LD_LIBRARY_PATH=/opt/lib`), not a wrapper around the node program, which a package update replaces | F1 | Zigbee2MQTT starts through the service, not only from the shell |
| OS and Zigbee2MQTT updates only by the installer | F1, F2 | automatic update off on the hub's update page (it has the setting, T0b 9); read by eye on the bench and again at the house |
| Hub passwords changed from the defaults (web, SSH, sudo, and `root`'s, which is locked or changed); **the customer gets them on the handover sheet**, the installer keeps a copy in a password manager. The hub's own password tool fails as shipped (§2); the install script repairs it (§5.2 row 9 says what of that was seen), after which it is `passwd` in the hub's Console | rule 1 | sign-in with each default fails; the customer signs in to the hub's page once before the installer leaves |
| Broker with a login, Zigbee2MQTT given the same login | F4 | anonymous connect refused; Zigbee2MQTT online |
| Hub clock from the network | F12 | `date` right after a reboot |
| The app's hub backup on, on the customer's phone | F2 | a backup listed in the app |
| A **baseline copy** of the data folder on the hub itself, outside it (one file, `/mnt/user/.factory-backup/zigdash-baseline.tar.xz`, root, 600, with a stamp file inside giving when it was made), taken after the gate works and the clock is right | F2 | the file lists `configuration.yaml`, `database.db`, `coordinator_backup.json`, the `zigdash-*.json` files and the stamp file; restore drills T0b 1–3 on the bench hub (§5.2 "What is left") |
| Hub access (§5) working from outside the house | all | sign-in over mobile data before leaving |

The baseline copy never leaves the hub (rule 2). It is refreshed by the
installer after any re-pairing or change of the broker login (it holds
Zigbee2MQTT's copy of that login). It lives inside `.factory-backup`, one of
the two folders a reset keeps (T0; anywhere else on `/mnt/user` it is
deleted). It is the **second** choice for a restore: it ages, and a
reset's own backup, taken seconds before the wipe, does not. The first
choice is the newest reset backup that is **valid**; the baseline is
used when none is (after two resets in a row the newest backup is a
copy of an empty hub). §5.3 has the rule.

### 4.2 Presence on the verifier

Only for Homes the installer installed.

**Data.** New table
`installed_homes (home PRIMARY KEY, since, state, changed_at)`;
`state` is `online`, `offline` or NULL (unknown).

**Admin commands** (admin socket, cli.mjs):

- `homes install <home>`: the id must match `^[0-9a-f]{16}$` and be an
  existing, not deleted Home. Runs under the Home's lock
  (`withLock(homeId)`, as `deleteHome` does, so the two cannot leave an
  orphan row; `homes uninstall` takes the same lock). Run again on an
  installed Home it changes nothing. Adds the row with state unknown, then asks the presence
  client for that Home's retained message (below).
- `homes uninstall <home>`: removes the row.
- `homes status [--json]`: the table, or
  `{connected, connected_since, now, homes: [{home, state, changed_at}]}`;
  every time is epoch milliseconds; `connected_since` is the time of the
  current connection's subscription, null while disconnected;
  `changed_at` is null when the state is unknown.
  **Not written to `people_audit`** (it is read-only and the monitor
  calls it every five minutes; 288 rows a day would bury the real
  entries). `install` and `uninstall` are audited as every command is.

**Broker login** `zigdash-presence`, with its own role, created at start
as `zigdash-svc` is but **not** tied to `PEOPLE_KEY_FILE`. ACLs, written
out because dynamic security allows receiving by default:

| ACL | Topic | Allow | Priority |
|---|---|---|---|
| `subscribePattern` | `homes/+/hub` | yes | 0 |
| `publishClientReceive` | `homes/+/hub` | yes | 0 |
| `publishClientReceive` | `#` | no | -1 |
| `publishClientSend` | `#` | no | -1 |
| `unsubscribePattern` | `homes/+/hub` | yes | 0 |

**Client** (new module `relay/verifier/presence.mjs`; `support.mjs` is
People's admin tooling). Its own MQTT connection, clean session, started
without blocking the HTTP server (as `svc.start()`); it reconnects by
itself and records `connected` and `connected_since` in memory, set
together only when the `homes/+/hub` subscription is acknowledged and
cleared together when the connection closes.

For each message on `homes/<id>/hub`:

1. Home not in the in-memory set of installed Homes → return. Nothing
   stored, nothing logged. (The broker cannot filter by a list, so every
   Home's presence reaches the process; this line is the whole handling
   of the others.)
2. Payload longer than 16 bytes, or not `online`, `offline` or empty →
   ignored.
3. `online` / `offline` → if it **differs** from the stored state, store
   it with `changed_at = now`; if it is the same (a retained message
   delivered again after a reconnect), leave `changed_at` alone.
4. Empty (Remote control was turned off) → state unknown,
   `changed_at` NULL (no time is kept for a Home that left the relay).
5. The Home is marked "seen on this connection".

60 s after each (re)connect's subscription: every installed Home not
seen on this connection becomes unknown with `changed_at` NULL (its
stored state can no longer be trusted). `homes status` runs the same
sweep itself when the 60 s have passed and the timer has not fired yet,
so a caller never sees an unswept row. The timer is cancelled on a
disconnect and started again at the next subscription.

`homes install` on a hub that is already online: the existing
subscription will not replay the retained message, so the client
subscribes to the literal `homes/<home>/hub` (covered by the pattern
ACL) and, as soon as the subscription is acknowledged, unsubscribes from
it **without waiting for a message**: the broker sends a retained message
between the two acknowledgements if there is one, and a Home with none
must not leave a second subscription behind. A message delivered twice
during the overlap is harmless (rule 3). While the client is
disconnected the step is skipped: the next connection's subscription
covers it.

`deleteHome` (server.mjs:616-646) calls `presence.dropHome(home)`.

### 4.3 Alert

relay/deploy/monitor.sh gains one block, separate from its `fail`/`pass`
helpers (those re-alert hourly and need two passes to recover, which is
wrong here):

- `timeout 20 docker exec "$verifier" node cli.mjs homes status --json`.
  If the call fails, the block does nothing (a dead verifier is already
  check (a)).
- `connected` false: note the first time it was seen in
  `$state/presence.down_since` (kept in `$state` so it survives a
  verifier that keeps restarting); **skip every per-Home check at once**
  (a stored row may be stale); when `now - down_since` passes 15 minutes,
  the existing `fail presence …` path.
- `connected` true: remove `presence.down_since`, call `pass presence`,
  and run the per-Home checks **only when `now - connected_since` is at
  least 60 s**, so a row not yet confirmed or cleared by the 60 s rule of
  §4.2 never alerts.
- Per Home, a state file in `$state`: `offline` with `now - changed_at`
  over 30 minutes → one Telegram message with the Home id's first 6
  characters, once per outage; when it is `online` again → "back".
  Unknown never alerts, and a Home that goes from alerted to unknown has
  its state file cleared without a message. Files of Homes no longer
  listed are removed.
- A verifier restart does not alert: `changed_at` is stored and a
  repeated retained message does not move it.

### 4.4 Tests (S0)

Verifier, against the real local Mosquitto as its tests run today:

- stored for an installed Home, dropped for another (no row, no log
  line);
- the ACLs: the presence login cannot publish anywhere and cannot read
  `homes/+/s/#`, `homes/+/c`, `homes/+/svc/#`;
- install on an already-online hub becomes `online` without a
  reconnect; on an already-offline hub, `offline`; on a hub with no
  retained message, unknown, and no literal subscription remains;
- install racing `deleteHome` leaves no row;
- a reconnect with the same retained state keeps `changed_at`;
- an empty payload → unknown; junk and oversized payloads ignored;
- a Home with no retained message 60 s after a reconnect → unknown;
- `uninstall` and `deleteHome` remove the row;
- `homes status` writes no audit row; `install`/`uninstall` do;
- `--json` shape; the output carries no contact data;
- the presence client failing to sign in leaves `/v1/health` at 200 and
  `connected: false`.

Monitor: a small harness (new: `relay/deploy/test/monitor-presence.sh`)
runs the block with stub `docker` and `curl` on a temporary `$state`:
one alert per outage, "back" once, none for unknown, none when the CLI
fails, no per-Home alert while `connected` is false (from the first
minute), `fail presence` after 15 minutes and `pass presence` on return,
no per-Home alert within 60 s of `connected_since`, state files cleaned
up.

### 4.5 Rollback (S0)

Revert monitor.sh first (the new block also treats an unknown command as
"CLI failed" and stays silent, so order is a courtesy, not a
requirement); then the verifier image. `installed_homes` may stay in the
database unused. For a permanent rollback, delete the `zigdash-presence`
login and role from dynamic security.

## 5. S1: hub access (Channel B)

### 5.1 Shape

**A Cloudflare Tunnel per hub, and SSH through it** (owner's choice,
2026-12-07, over a mesh VPN: the tunnel's token does not expire, nothing of
the installer's account is signed in on the hub, and a hub that kept its
token can come back by itself after a reset. The owner already runs two
such tunnels.)

**Hub side**

- `cloudflared tunnel --no-autoupdate run --token-file <file>` as an
  OpenRC service; the token file is root, 600. `--no-autoupdate` because
  the program updates itself by default, and updates on customers' hubs
  are the installer's alone (§4.1), one hub first.
- Outbound only (UDP 7844, falling back to TCP 7844); no port is opened
  at the house, so double NAT does not matter. `--protocol http2` (placed before
  `run`) if a customer's network blocks QUIC (T0: QUIC worked).
- **Which build.** `--token-file` needs `cloudflared` 2025.4.0 or later.
  The hub is `riscv64` (T0) and Cloudflare publishes no build for it, so
  the program is built by the installer from Cloudflare's source at a
  release tag: `CGO_ENABLED=0 GOOS=linux GOARCH=riscv64 go build
  -trimpath ./cmd/cloudflared`, in a `golang` container of the version
  `go.mod` asks for, with `-mod=mod` (modules checked against `go.sum`).
  The tag and the file's SHA-256 go in the installer's notes; the
  SHA-256 is checked again on the hub. Rebuilt only for a security
  notice, and tried on the bench hub first. T0: 24 MB, 37 MB of memory
  in use, connects by QUIC, back two minutes after a reboot. This is
  extra upkeep, accepted because it is one file, changed rarely, on a
  handful of hubs.
- **How it is installed: as a package in the reset's seed folder.**
  `zigdash-tunnel_<version>_riscv64.ipk` in `/mnt/user/.factory-seed/`
  (root, 600). A reset reinstalls every package it finds there and the
  first boot runs its install script, with nobody touching the hub (T0:
  tunnel healthy, same host key). On the running hub the same files are
  put in place by hand at the bench. Its contents, all root-owned:
  - the program; the service file (in the package's own folder and
    beside the install script: the install script copies it into
    `/etc/init.d`, because a reset unpacks a package onto `/mnt/user`
    only);
  - the token (600, in a 700 folder);
  - **the hub's SSH host keys** (private keys 600) under `ssh/`, which a
    reset unpacks to `/mnt/user/ssh/`, from where the stock sshd service
    restores them;
  - a 700 folder of what `/etc` loses: the broker's password file
    (hashed), the broker's **whole** settings file (the stock one is
    all comments, so there is nothing to merge into), and the password
    fields of the hub user and of `root` (a **hash**, or locked);
  - the install script, `repair.sh` (§5.3), and the cut-off script,
    `cutoff.sh` (§5.5). Neither holds a secret: opkg keeps install
    scripts readable by every user of the hub. The two key-only sshd
    lines are written by the install script itself, not saved.
- **One build script makes the package**, on the hub, from the live
  files (it first refreshes the 700 folder of `/etc` copies on the
  running hub, then packs it), with `umask 077` in a scratch folder on `/mnt/user` that it
  deletes; the private keys never leave the hub. The package is an `ar`
  archive with `data.tar.xz` (this hub's opkg fails on `data.tar.gz`).
  The script test-installs it into a scratch root (`opkg -o <scratch>
  --nodeps install`: files only, no install script is run, T0) before
  placing it.
- **The package is rebuilt, by that script, whenever anything in it
  changes**: a rotated token, a rebuilt program, a changed password or
  broker login. A package left behind would bring the old token or
  program back at the next reset. Rebuilding it is a step of
  every runbook that changes its contents, and its date and SHA-256
  are recorded in the customer file (§5.4).
- It is **never** installed or removed with opkg on a running hub
  (`opkg remove` would delete the host keys under `/mnt/user/ssh/`); it
  is only added to or deleted from the seed folder.

**What is published**

- One hostname → `ssh://localhost:22`, and the catch-all 404. The hub's
  web pages (80, 8080) and broker (1883) are never published.
- The hostname and the Access rule are set in the installer's Cloudflare
  account, not on the hub, so nothing on the hub can publish a second
  hostname or get around Access.
- Hostname: a random 16-character label **directly under the zone**
  (first level only). The zone's wildcard certificate then covers it and
  the name appears in no public certificate log. This holds only while
  Total TLS and per-hostname certificates are **off** on that zone (T0:
  the certificate presented was the wildcard one).
- Tunnels and Access applications carry an opaque name, `hub-<6
  characters>`, mapped to the customer only in the installer's own file
  and `~/.ssh/config`. Never a name or address.

**Cloudflare Access, in front of every hostname**

- A self-hosted application per hostname, **browser rendering off** (with
  it on, Cloudflare would end the SSH session itself and could read it).
- Policy: the installer's identity only, through a sign-in provider that
  enforces two-step sign-in. No service tokens.
- **One-time PIN by email is not offered** (it is a single factor): each
  application has "Accept all available identity providers" off and only
  the two-step provider selected, with instant sign-in, so no chooser
  appears. (Removing the PIN method from the whole account is the
  cleaner way, if the owner's two existing tunnels do not use it.)
- **Sessions: one hour, in both places.** The application's session, and
  the account's **global session** (Access settings; 24 hours by
  default). With the global one left at 24 hours, Access hands out a new
  application sign-in silently for a day, and the one hour means
  nothing. The global setting is account-wide, so it also shortens the
  sign-in of the owner's other Access pages; accepted.
- **Order, so a hostname is never reachable without Access**: when adding
  a hub, create the Access application first, then the tunnel's hostname;
  when removing one, remove the tunnel's hostname (and its DNS record)
  and delete the tunnel first, the Access application last.
- "Allow automatic cloudflared authentication" is on, so one sign-in in
  the browser serves the monthly check of all hubs (§5.4) for that hour.
- With more than a handful of hubs: a zone used for hubs only, with one
  wildcard Access application, so a new hostname is protected from its
  first second; and a small script on the installer's computer that
  creates the four objects per hub instead of clicks. The zone is not
  needed for the pilots; the script came early, as §5.6 (O8). (Never a wildcard application on a zone that serves
  anything else.)
- What an identity rule does not do: tie access to one computer. Any
  device on which the installer passes the two-step sign-in **and** holds
  the hub's SSH key gets in; the key, on one encrypted disk, is what ties
  it to the computer.

**Installer side**

- Plain `ssh` with `ProxyCommand cloudflared access ssh --hostname %h`.
- **SSH**: key-only (`PasswordAuthentication no` and
  `KbdInteractiveAuthentication no`; the hub has OpenSSH 10.3)
  whenever the hub is in service. A separate key per hub, each with a
  passphrase. SSH is encrypted from the installer's computer to the hub;
  Cloudflare carries it and sees when and from where, not what.
- **Passwords**: unique per hub. The customer holds them (handover
  sheet), so the customer can always sign in to their own hub or lock the
  installer out. The installer keeps a copy in a password manager for
  repairs.

**The hub's SSH host key**

- It does **not** change at a reset: the seed package carries it and
  the stock sshd service restores it before sshd starts (T0: the same
  fingerprint after a real reset). Unpacking the package changes nothing in
  sshd's settings; its install script puts key-only sign-in back at
  the first boot, and only when the installer's key file is there and
  `sshd -t` passes (§5.3 block 2).
- If a key changes anyway (the keys missing from the package, or an OS
  change in how sshd restores them), the new key is
  accepted only when all three hold: the customer or the hub's own page
  confirms a reset happened; Cloudflare shows **exactly one** connector
  on that tunnel; and the fingerprint is read from the hub's web console
  by the customer, or the token is rotated first. An offline-then-online
  blip is a power or Wi-Fi fault and never explains a new key.
- Until the key is trusted again, no password is typed in that session
  (not `sudo`, not a sign-in). This comes before every step of §5.3,
  the first sign-in after a reset included.

**The installer's SSH key** lives in `/mnt/misc/factory/authorized_keys`
(root, 644, folder 755), which the stock sshd reads and a reset keeps
(T0), not in the home folder, which a reset deletes.

**The token**

- One per hub, stored on it and inside the seed package.
- Someone who steals it can run that tunnel's hub end. Cloudflare allows
  up to 25 connectors on a tunnel and shares connections among them, so a
  thief could receive most of the installer's connection attempts, or
  fill the slots and block repairs. For a token taken **alone** (from the
  installer's notes, say) the host key check is what stops this from
  being a way in: a wrong key is refused, and with key sign-in nothing
  secret is sent before it.
- Someone who takes **the hub or its storage** has the token and the
  host keys together (and every other secret of that Home, §2), and
  could stand in for the hub. That is the loss of one hub: reported by
  the customer or seen as a second connector (§5.4), ended by deleting
  the tunnel. It gives nothing on another hub or the account, and no
  password is typed into a hub session before the connector count is
  checked (sign-in is by key; §5.3 puts the check before `sudo`).
- Cut off at once with **Rotate token** and "Also disconnect existing
  replicas" (or by deleting the tunnel); the hub then needs the new
  token.

**After a factory reset** (T0, a real reset on the owner's hub): the
tunnel, the host key and the installer's key are all back by
themselves, about eight minutes after the reset starts, and an SSH
sign-in through the tunnel works. The package's script then closes what
the reset opened and puts the Zigbee data back (§5.3); proven in three
real resets with the built script, the third cut short by a power cut (T0b 1, 3 and 5,
§5.2); the sub-checks dropped there are named there.

**Knowing a reset happened.** A hub that is back in ten minutes never
reaches S0's 30-minute alert. Two things tell the installer anyway:
Cloudflare's own tunnel health notification (to the installer's email,
when a tunnel goes down and when it is back; made and seen to arrive
on 2026-12-07, T0b 10), and a line the script appends to
`/mnt/misc/factory/resets.log` at every reset, read at the next announced
sign-in (§5.4).

**Expiry**: a tunnel does not expire, so expiry is a record: the
installer's customer file has a "support until" date (the warranty), and
the monthly check (§5.4) deletes tunnels past it.

**Fallback.** `cloudflared` passed T0, so none is planned. If a later
hub model or OS version cannot run it: Tailscale (it publishes static
builds for this CPU), hubs tagged, a rule from the installer's one
computer to port 22 only, a one-time non-ephemeral key; installed the
same way, as a seed package.

### 5.2 T0: what was measured (2026-12-07, owner's hub) and what is left

Done, on the owner's hub, with a real reboot and a real factory reset:

| Question | Result |
|---|---|
| CPU, C library, SSH server | `riscv64`, glibc 2.42, OpenSSH 10.3, no `Match` block |
| The program runs | self-built 2026.12.0, static; 37 MB in use of 488 MB; QUIC, no port forward (double NAT at this house) |
| Reboot | tunnel back by itself after two minutes |
| What a reset deletes | read from the hub's own reset script, then proven: everything on `/mnt/user` except `.factory-backup` and `.factory-seed`; `/mnt/misc` folders stay |
| Back by itself after a reset | yes: tunnel, host key (same fingerprint), `factory-reset-button` off; SSH through the tunnel with the key from `/mnt/misc/factory` |
| Access | an unsigned request goes only to the sign-in; the certificate is the zone's wildcard; one connector; the owner signs in with Google |
| Restore | the reset's backup put back with Zigbee2MQTT stopped: "network matches config", 4 devices, nothing re-paired; the relay showed the Home offline and online again (S0's first live test) |
| Free space | 5.2 GB on `/mnt/user`; 1.7 MB on `/mnt/misc` (the key and the reset log only) |

**Still open (T0b), each on the bench hub before the first customer hub:**

1. **Zigbee2MQTT after a reset.** In both resets so far it did not start
   only because of this hub's missing-library fault (F1); a hub without
   that fault would have started on an empty configuration
   and formed a new network. The fix to prove: the seed package's
   install script puts the data back **before** the hub reinstalls
   Zigbee2MQTT (§5.3). Test: a reset with nobody signing in; the log
   must say "network matches config", the bench relay must answer, an
   anonymous connection to the broker is refused and Zigbee2MQTT is
   connected with the restored login.
2. The hard case, if (1) ever fails: Zigbee2MQTT has formed a new
   network, then the restore with the frame counter moved forward:
   the coordinator is restored from the backup and the bench relay
   answers without re-pairing.
3. The baseline branch, forced. Before the reset: every reset backup in
   `.factory-backup` is replaced by one of an empty hub, and (with Zigbee2MQTT stopped) the live
   data folder is replaced by an empty hub's too (coordinator only),
   keeping `zigdash-remote.json` (it holds the Home id) and a
   `zigdash-gates.json` with a changed PIN. The reset then backs up
   that folder, so no reset backup is valid and the newest one carries
   the Home id and the changed PIN. Also: the baseline file is still
   there after two resets.
4. An OS update: the seed folder, `/mnt/misc/factory` and the service
   survive (an update keeps `/mnt/user`; to be seen).
5. Cold boot with a 1970 clock and the network late by two minutes.
6. Key-only sshd with a passphrase key: the web console and `sudo` still
   work; the §5.4 probe passes, and fails when passwords are turned on;
   the script's block 2 after a reset leaves the same state: the
   default password fails, the customer's works, and `root`'s password
   field is the saved one (seen after the fourth reset, §5.2).
7. Access settings: the two one-hour sessions; with two applications and
   all sessions revoked, one browser sign-in serves both; §5.4's
   lost-computer order; token rotation with "Also disconnect existing
   replicas" drops an open session. (At T0 the owner's browser held a
   24-hour session, so no sign-in was asked for: the default this item
   removes.)
8. The customer's cut-off line (§5.5), then a reboot and a reset: the
   tunnel stays gone.

9. Read once on the bench hub and written into §2: whether the hub's
   settings have an automatic update switch; whether the web console's
   sign-in, SSH and `sudo` use one password (T0: SSH and `sudo` are the
   one account `smlight`); whether the web console runs the cut-off
   line as root or asks for `sudo`; **how a customer changes the hub's
   password**, since `passwd` fails (§2): from the hub's web page, or
   not at all without the installer.
10. Cloudflare's tunnel health notification exists on this account and
    an email arrives when the bench hub is unplugged for six minutes
    (a reset's length) and when it is back.
11. §5.5 step 1's detached last command: after it, the tunnel is gone,
    the token and program are deleted and sshd takes the password; it
    is not killed when its own session drops.
12. Access, signed in as someone else and in a browser: another
    identity is refused, an email PIN is not offered, and a signed-in
    browser never shows the hub's page or a terminal.
13. Memory while a restore is copied over SSH and unpacked: nothing is
    killed for memory (kernel log), the tunnel and Zigbee2MQTT stay up,
    the restore finishes.

Pass marks for the items above: (1) "network matches config", the
right device count and the bench relay answering, with nobody signed
in, a changed PIN still the changed one, an anonymous connection to
the broker refused and Zigbee2MQTT connected with the restored login; (2) restored from a
baseline at least a day old, the bench relay answers without
re-pairing; (3) `resets.log` says the baseline copy was used, the network is the
Home's and the PIN is the changed one; (4) after an OS update: the seed package, the baseline
copy, `/mnt/misc/factory`, the service, key-only sshd, the password,
`factory-reset-button` off, the library path and the broker login are
all as before, or the list of what is not is added to the script;
(5) the tunnel is up within ten minutes of power-on with no help;
(6) as written; (8) also: the installer's key is refused and the
password signs in; (7) a connection made 61 minutes after the
last sign-in asks for a sign-in again, and after §5.4's lost-computer
steps a new connection asks for the full two-step sign-in.

A failed item changes the plan before a customer hub, never after. The bench hub keeps its test tunnel for
these.

**T0b results (2026-12-07, owner's hub, the built scripts).** "Passed"
is used only where the item's pass mark was met in full.
On 2026-12-07 the owner set the bar for what is left: **only what a
visit depends on**, nothing more.

| Item | Result | Not shown |
|---|---|---|
| 1 | **Partial: all but one sub-check.** Real reset, nobody signing in: `resets.log` has all five blocks ok and "restored from" the reset's own backup; "Adapter network matches config"; 4 devices; the bench relay pressed on and off; an anonymous broker connection refused and Zigbee2MQTT connected; key-only SSH with the same host key; the hub user's own password works and the stock one is refused; tunnel up in 8 minutes; the Home online on the relay. | A **changed PIN** was not set before the reset, so "the changed PIN is still the changed one" was not shown (dropped, O6). `root`'s stock password was not tried. |
| 2 | **Partial.** A new network was formed on purpose (new key and PAN, 0 devices). The baseline was put back by hand with the frame counter raised by 1,000,000: "Forming from backup", 4 devices; the bench relay pressed on and off and both shutters answered a read; nothing re-paired; the app's files of the folder as it was were copied over. | The baseline was **an hour** old, not a day. It was done **by hand**: `repair.sh recover` (§5.3) was built after it and has not run on a hub. The counter had moved about 16,000 in that hour (213,059 to 229,452, with several restarts). |
| 3 | **Partial: all but one sub-check.** A second reset with no valid reset backup: `resets.log` says "restored from the baseline copy with 6 app files from" the newest backup; the network is the Home's; the bench relay pressed on and off; the baseline file is there after three resets. | The **changed PIN** was not set, so that the newer app files win over the baseline's is shown by the log line and the tests only (dropped, O6). |
| 5 | **Partial (closed under O6).** Shown: a power cut at the hub with the network up. A fourth reset (15:19): the first boot ran the script at 15:21 with the **clock right** and no network needed (a reset does not wipe the saved time: `resets.log` is dated correctly). Half a minute later, before Zigbee2MQTT was reinstalled, the hub's **power was cut** for seven minutes. At power-on the clock was ten minutes behind (the saved time); the time service stepped it at its start; the tunnel registered six minutes after power-on; Zigbee2MQTT was reinstalled and started half a minute later on "Adapter network matches config", 4 devices; the bench relay pressed on and off; anonymous broker refused; key-only SSH; `root`'s field the saved one; the Home online. Reset to fully back: 15.5 minutes, seven of them without power. Before it, on a running hub: two minutes without internet, the tunnel registered 10 s after it came back. | Neither of the item's own conditions: a 1970 clock, and the network late (a boot with the cable out, or a power cut of the whole house where the router comes back after the hub). The parts are seen separately (the tunnel retries without end and registers when the internet is back; the time service steps the clock at its start), not together. A true 1970 clock was not seen at any boot: this hub keeps its time across a reset. |
| 8 | **Partial: all but the reset after it.** Run twice. First over SSH through the tunnel: every step printed; the session dropped about 20 s later; the tunnel still gone after a reboot. Then **by the owner in the hub's web Console** (`http://<hub>/console`, a shell as the hub user; `sudo` asked for the hub's password): all six steps printed and "The installer has no way in any more". Seen after each: the key refused; the password signs in; no tunnel, token, program, package or key left; sshd's settings and the hub's package list clean; the baseline kept; Zigbee2MQTT running. | The **reset after the cut-off** (owner's bar; the reset package was seen deleted both times, and a reset installs from nothing else). |
| 11 | **Passed** (the same run): the last step was not killed when its session dropped. | — |
| 13 | **Passed** (measured again the same day): a backup copied over SSH and unpacked on the hub with Zigbee2MQTT and the tunnel running; lowest free memory 289 MB; no out-of-memory line in the kernel log; both still running. | — |
| 6 | **Partial: all but the passphrase and the probe script.** With key-only sshd on: the web Console and `sudo` work (the cut-off above was run that way); a password sign-in is refused ("Permission denied (publickey)") and is accepted again once the key-only lines are out; after a reset the same state comes back (rows 1, 5), and `root`'s field is the saved one. | The installer's key had no passphrase (a property of the installer's own computer, not of the hub; the real key gets one, §5.4). §5.4's probe was not run as a script: what it tests, a password sign-in attempt, was made by hand in both states. |
| 9 | **Partial: answered but for the update switch and `passwd` typed in the Console.** The web Console is a shell as the hub user and runs the cut-off line with `sudo` and the hub's password. SSH, `sudo` and the Console use the one account. **How a customer changes the password**: the hub's web page has no such setting, and the stock `passwd` fails because its rules tell it to reuse a new password "from the module before" and there is none (`use_authtok` on the only password line). With that one word taken out by hand, `chpasswd` as root set a password on a throwaway account on the owner's hub, written as a `$5$` hash (the form the build and install scripts accept); the rules were then put back. The install script now takes the word out (after a reset and on a hand run). The script's block then ran on the hub (a hand run: "passwd works now" in the log, the rule without the word) and `chpasswd` set a `$5$` password on a throwaway account again. | Nobody has yet typed `passwd` as the hub user in the Console. (The update switch is answered: the hub does not update its OS by itself: automatic update is off and cannot be turned on, and the owner says this holds for every OS version, not only 1.0.2 (owner, 2026-12-07; not checked against SMLIGHT's notes). Where the hub stores it, so that a script could read it, is not known.) |
| 12 | **Passed** (owner, in private browser windows, 2026-12-07, on the bench hub's application, whose settings read field by field as `prepare-hub` writes them): the hostname went straight to Google's sign-in, with no chooser and no email code; a second Google account was refused ("That account does not have access", and the only method offered was Google); the allowed account, signed in, got an empty page: no hub page, no terminal. | — (Two-step sign-in, read the same evening: Google's has been on since 2024, with passkeys; the Cloudflare account's was **off** and was turned on that evening with an authenticator app, the backup codes saved.) |
| 7 | **Partial: the saved settings only** (read with the owner's API token): the application's session is one hour, the policy has none of its own, automatic `cloudflared` sign-in is on. | The account's **global session** was read by the owner (2026-12-07): "Same as application session timeout", not a fixed 24 hours. A sign-in made at one of the owner's other applications (24 hours) may therefore still renew the hub's one-hour session without a prompt; the dashboard's own text says a **policy** session duration forces the sign-in again. Done the same evening: the script writes a one-hour session on the hub's policy and reads it back, and the bench hub's policy was changed to match (`audit`: clean); the next SSH sign-in through the tunnel asked for the browser sign-in again. No other application was touched. Not verified by a timed 61-minute test. Not done, and not needed for a visit (O6): one sign-in serving two applications, the sign-in asked again after 61 minutes, the lost-computer order, the token rotation. |
| 10 | **Passed** (2026-12-07). Found missing at first (the account's one notification was a billing one); created with the owner's API token: tunnel health, every tunnel, to the owner's email. Then the bench hub's power was pulled: Cloudflare showed the tunnel down from 14:50:36 UTC and healthy at 14:58:38, two minutes after power-on; the owner reported "got emails" (asked for both, the down one and the back one). After it: Zigbee2MQTT and the tunnel running, the bench relay pressed on and off, 4 devices, anonymous broker refused. | The emails' times were not noted. The notification covers the owner's other tunnels too. |
| 4 | **Cannot be run yet.** The bench hub's update page says the latest is 1.0.2, the version it runs (owner, 2026-12-07), so there is no update to install. | Everything the item asks. It is run on the bench hub when a newer OS exists, **before** that OS goes onto any customer hub; until then §4.1's rule stands in for it: updates only by the installer. `prepare-hub` refuses a hub on any other version. |

**What is left, by the owner's bar.**

- *Dropped* (owner, 2026-12-07): the changed-PIN sub-checks of items 1
  and 3, and `root`'s stock password by sign-in. If the newer app files
  did not win, the customer would set a PIN again; no visit hangs on
  it. The tests cover the rule, and the reset's log names the files it
  took. `root`'s field was compared with the saved one after the fourth
  reset instead, and is the same.
- *Item 2 by the script*: **skipped by the owner** (2026-12-07, O7).
  `repair.sh recover` has not run on a hub. What stands in for it: the
  same steps done by hand passed on the owner's hub (row 2); the
  script's checks cover this path and its refusals; on the hub
  itself two of the things the script leans on were seen (its `date`
  reads the stamp's form, and the coordinator backup is one line with
  exactly one frame counter), a third was not (the way it sees that
  Zigbee2MQTT has stopped; the same pattern does find the running
  program there); and a refusal puts the folder back, after
  which the hand procedure is still there through the tunnel. Its
  first real run will be on a hub that needs it. The amount per day
  rests on one measured hour, not on a day-apart reading.
- *Item 5*: closed under O6, partial. Shown: a power cut at the hub,
  even in the middle of the first boot after a reset, with the network
  up. Not tested: the network arriving after the hub has booted. No
  visit hangs on it, for three reasons: a reset does not send the clock
  back to 1970, and after a power cut the hub starts from the time of
  its last clean shutdown (which can be months back on a hub that was
  never shut down), which the time service steps forward at its start
  when the network is there;
  the tunnel's service retries without end and registered 10 s after
  the internet came back on a running hub; and if a wrong clock ever
  stayed wrong (the time service corrects it only at its start: a
  clock set to 1970 by hand stayed wrong for 400 s and came right 10 s
  after the service was restarted), the customer's reboot of the hub
  fixes it (F12).
- *The handover sheet* can now be written: the cut-off is one line in
  the hub's web Console, and the password is changed there with
  `passwd`. One thing the sheet must say: while support runs, the hub
  user's password is also the installer's `sudo` password (the
  installer signs in with a key as that user), and the reset package
  holds it as it was at the last build. So a customer who changes it
  while support runs **gives the installer the new one** (the
  installer holds a copy anyway, §4.1), and the installer builds the
  package again; until then the installer cannot repair from away and
  a factory reset would bring the earlier password back. A customer
  who has cut the access changes it and tells no one: no package is
  left to bring an old one back. Drafts of the sheet and of the
  agreement are with the owner, outside the repo.
- Item 4 (no newer OS exists), the account's global session of
  item 7, and of item 9 the update switch and `passwd` typed
  once in the Console: as listed above. Item 10 passed.

Putting the tunnel and the package back onto this already set-up hub
after the cut-off took ten minutes from the installer's own files
(program, token, key, `build.sh`, `repair.sh` by hand). Preparing a new
hub (§4.1) is longer.

### 5.3 Runbooks (installer guide; proved on the owner's hub except where §5.2 says otherwise)

One per fault F1–F8, F12, F13: what to look at, the fix, the check after.
Each starts with the message to the customer (rule 3), which also asks
whether the gate is open or being used, checks the tunnel shows one
connector before any `sudo`, and none sends a command to the gate's
relay.

Restore (F2), in this order, with Zigbee2MQTT stopped and **before** it
is ever started on the regenerated folder (a start forms a new network):

1. The reset's own backup, `/mnt/user/.factory-backup/` (taken at the
   reset: the frame counter and the `zigdash-*.json` files are current).
2. Else the baseline copy, without overwriting any `zigdash-*.json`
   (gates, People, remote, Chat) that is newer than the baseline (PIN,
   People key, relay login and Chat clients may have changed since the
   install).

After a reset the package's script does this by itself (block 4
below). By hand it is one command, **`repair.sh recover`**, for the one
case the script cannot see: Zigbee2MQTT has already started on an empty
folder and formed a new network ("Forming from config" in its log, the
devices gone). The coordinator then has a new key and a counter near
zero, and a copy put back as it is makes Zigbee2MQTT form the Home's
network again with the copy's **old** frame counter; a device drops
every frame whose counter is not above the last one it heard, so the
gate's relay would stay deaf until the counter caught up, or a visit.
`recover`:

- stops Zigbee2MQTT and waits until it is seen stopped (on its way down
  it writes its files again); refuses if it does not stop;
- moves the data folder aside whole (`data.before-recover.<time>`);
- puts the data back exactly as block 4 does (the same choice of
  source), and over it the non-empty `zigdash-*.json` files of the
  folder set aside when that folder is the same Home;
- raises `network_key.frame_counter` in the copy's
  `coordinator_backup.json` by **1,000,000 for each day, or part of a
  day, since the copy was made** (the reset backup's name, or the
  baseline's stamp). Measured on the owner's hub: about 16,000 in an
  hour that held several restarts, so a million a day is some 2.5 times
  the worst hour kept up all day, and a year of it uses under a tenth of
  the counter's 32 bits. With the hub's clock wrong or the copy undated
  it refuses and asks for the amount (`repair.sh recover <n>`);
- refuses, and moves the folder back, if the copy has no coordinator
  backup with exactly one frame counter, or the result would pass
  4,000,000,000 (the counter is 32 bits and the adapter adds its own
  margin);
- writes the library path and starts Zigbee2MQTT, whose log must say
  "Forming from backup"; logs both numbers to `resets.log`.

Then, once the gate answers: delete the folder set aside and take the
baseline again (`baseline.sh`), so the next baseline starts from the
raised counter. The amount per day rests on one measured hour (O7).

**After a reset.** The tunnel, the host key and the installer's key are
back by themselves (§5.1). The package's install script runs at the
first boot, before the hub has a network and so before it downloads
and reinstalls Zigbee2MQTT. Its blocks, in this order, **each one
isolated** (a failing block is logged to `/mnt/misc/factory/resets.log`
and the next still runs):

1. Turn `factory-reset-button` off; copy the tunnel's service file into
   `/etc/init.d` and add it to the boot. It is **not started here**:
   after a reset the hub's own boot starts it once the network is up (a
   start from inside the first-boot step would pull the network up
   under the blocks below). Nothing below can stop this block.
2. Close what the reset opened, as three blocks that fail separately
   (between the two described next: `use_authtok` out of the hub's
   password rules, only when they have the stock shape of one password
   rule, so `passwd` works; also on a hand run).
   Passwords: the saved fields of the hub user and of `root` (a hash,
   or locked) are written into `/etc/shadow` through a checked copy
   (the hub's password tool fails, §2); a saved line that is empty or
   malformed changes nothing. sshd: **only if
   `/mnt/misc/factory/authorized_keys` holds a real key line** (a
   commented-out one does not count), two key-only lines are put at the
   top of sshd's settings between marker lines, checked with `sshd -t`
   against a saved host key (at the first boot sshd has not yet copied
   its keys back), then sshd is told to read them. Without a key it
   leaves sshd as the reset made it.
3. The broker: its password file (owned by the broker's own user,
   `mosquitto`, 600, as it runs on this hub; T0) and its whole saved
   settings file (the stock one kept beside it as `.stock`); saved
   settings that allow anyone, or name no password file, change
   nothing. Then a restart of the broker if it is running and
   something changed.
4. The Zigbee data, only if the data folder has no `configuration.yaml`:
   - the source is the **newest valid reset backup** in
     `.factory-backup`: one **made after the baseline** (by the same
     comparison as below; a backup from before the gate was set up
     would bring back an older broker login, PIN and device list),
     whose `configuration.yaml` has the same
     network key as the baseline copy and whose `database.db` lists at
     least one device that is not the coordinator (an empty network
     still lists the coordinator). A reset made while the clock stood
     at 1970, or a baseline with no stamp, therefore falls through to
     the baseline: older data, the same network, the safe side. The baseline file itself is never
     scanned as a reset backup. (T0: the hub's reset writes one
     `backup-<date>_<time>.tar.xz` per reset into `.factory-backup`
     and deletes none.) It holds the Home as it was seconds before the
     reset, with the current PIN, People and relay login;
   - if none is valid, the baseline copy, and over it the
     `zigdash-*.json` files of the newest reset backup that carries the
     same Home id and was made after the baseline. "After" compares
     the date in the backup's name with a stamp file inside the
     baseline, written in the same `<date>_<time>` form when the
     baseline is taken (§4.1 checks the clock first). A backup made
     while the hub's clock stood at 1970 carries 1970 in its name,
     sorts before the stamp and is skipped: the baseline's own files
     are then kept, which is the safe side;
   - unpacked into a scratch folder beside the data folder (created if
     missing, on the same partition), owned by
     the hub's user (`smlight`, uid 1000, which the stock image has),
     then moved into place with `configuration.yaml` last, so a
     half-done restore is never taken for a finished one.
   Zigbee2MQTT's own installer keeps an existing configuration, so its
   first start is on the customer's network. A reset does not touch
   the coordinator, so no frame counter work is needed on this path.
5. **Only if block 4 put the data back** (or found it there): the
   library path Zigbee2MQTT needs (F1), written as the service's
   environment (`/etc/conf.d/zigbee2mqtt`), which does not depend on
   the node program being installed yet and is safe to write twice. If
   block 4 failed, this is left out on purpose: on this hub Zigbee2MQTT
   then cannot start, which is better than a new network.

Every block is safe to run again. The script always ends with
success (a failed block is logged, never returned, so opkg does not
leave the package half-configured); a log line that cannot be written
is ignored (the log is cut back to its last 300 lines past 400: it shares
`/mnt/misc` with the installer's key); sshd is told to re-read and the broker restarted only if they are already
running. The files it restores from sit in the package's 700 folder,
which the build script (§5.1) refreshes on the running hub from the
live files each time it builds, after checking that a reset could put
each one back. **Run by hand on a running hub** (`repair.sh`, no
argument) the script leaves the passwords and the broker alone, since
the live files are the current ones and the saved copies may be older;
it does the tunnel (and starts it), the password tool's rules, key-only
sshd, the data (only if missing) and the library path.

**T0b items 1 to 3 must pass on the bench hub before a customer hub
gets this**, except what the owner dropped or skipped (O6, O7; §5.2 "What is left"). If
Zigbee2MQTT is ever found already started on a new network (block 4
failed and block 5's guard did not hold), `repair.sh recover` (above)
is run.

At the next sign-in after a reset:

1. **The host key first** (§5.1): if it changed, nothing is typed until
   the three conditions hold; and one connector on the tunnel before
   any `sudo`.
2. `resets.log`, and Zigbee2MQTT's log: "network matches config" and
   the right device count.
3. Anything from the baseline list (§4.1) the script does not cover.
4. A message to the customer: what happened and that nothing changed
   for them (the password on their sheet still works).

A package that is missing or too damaged to unpack means no tunnel
after a reset: the hub stays offline, S0's alert fires, and it is a
guided repair on the hub's local page or a visit.

### 5.4 Keeping it honest

- Before a session: a message to the customer. After: what was found and
  done. The same two lines go into the installer's customer file with the
  time.
- Every hub, before it leaves the bench, five checks: (1) without the
  sign-in the hostname leads only to the two-step sign-in, never the
  hub; (2) another identity is refused; (3) an email PIN is not offered;
  (4) signed in, a browser request still never shows the hub's web page
  or a terminal; (5) the saved settings read: application session 1
  hour (and the policy's own, one hour too, §5.6), global session
  1 hour, automatic cloudflared sign-in on, only the two-step provider
  (the defaults are the unsafe ones: 24-hour sessions, every sign-in
  method accepted). **With §5.6's script** the Access settings are no
  longer made by hand: the script writes them, makes checks 1 and 5 on
  every hub and reads back the settings checks 2 to 4 follow from;
  checks 2 to 4 themselves were made once in a browser on an
  application the script wrote (T0b 12, passed 2026-12-07) and are
  made again only when step 3's requests change. A hub prepared by
  hand keeps the five checks by hand.
- Monthly, at the installer's computer (not unattended: it needs one
  browser sign-in): list the account's tunnels and Access applications
  against the customer file; delete any past its date or not in the
  file; check each tunnel shows one connector; confirm each remaining
  hub's sshd still refuses passwords with an auth probe that never signs
  in to the hub:
  `ssh -N -o BatchMode=yes -o ControlMaster=no -o ControlPath=none
  -o PubkeyAuthentication=no -o PreferredAuthentications=none <hub> 2>&1`.
  (`-N` and the two Control options: it can never open a shell, and never
  rides on a connection that is already open.) The server answers with
  the methods it offers; the check passes only when the output has a
  line ending in `Permission denied (publickey).` (the tunnel program may print
  its own lines after it) and fails if `password` or
  `keyboard-interactive` is in the list, or if there is no such line. (Looking for the words
  "Permission denied" alone would pass on a hub that takes passwords
  again.) It is not a session and needs no message. Nothing in the monthly
  check signs in to a hub.
- `resets.log` is read at the next announced session after a tunnel
  notification (§5.1). The seed package cannot drift unseen because
  rebuilding it is a step of every runbook that changes its contents,
  and the rebuilt file's date and SHA-256 go into the customer file
  next to the change.
- The installer's computer: full-disk encryption, screen lock.
- The Cloudflare account and the sign-in provider used for Access: both
  with two-step sign-in; no second member; **offline recovery codes kept
  in a safe**, because this one account is the way to every customer's
  hub and losing its second step would lose them all.
- A lost or stolen computer, from a phone, at once: (1) sign out
  everywhere and change the sign-in at **both** the sign-in provider and
  the Cloudflare account, and **delete the API token of §5.6** in the
  Cloudflare account (a changed sign-in does not end it, and it can
  edit every Access policy, change every tunnel's routes, so publish a
  hub port other than SSH, and fetch every tunnel's token); (2) **then** revoke the installer's sessions
  in Cloudflare Zero Trust (in the other order, a still-open provider
  session gets a new Access sign-in without a prompt); (3) if it may
  have been taken unlocked, rotate each
  tunnel's token with "Also disconnect existing replicas", which also drops
  any open session (the hubs then need their new token: guided, or a
  visit), and with a new API token run §5.6's `audit`: it reads the
  account only, touches no hub and needs nothing that was on the lost
  computer but four values the dashboard shows, and compares every
  application, policy, route and DNS record against what the script
  writes, naming whatever it cannot match: what it can show is that
  the account holds nothing but clean hubs and the owner's known
  objects; (4) rotate each hub's SSH key at the next contact, and its passwords too
  (with a new handover sheet) if the password manager may have been open.

### 5.5 When a customer leaves

Same day, in this order:

1. In a last session (or guided by phone if the customer already stopped
   the tunnel): `sudo sh /opt/zigdash-tunnel/cutoff.sh`. It tries every
   step even if one before it fails and prints `NOT DONE:` for each
   that did. First, while the tunnel still runs: it deletes **the
   package in `.factory-seed`**, the folder `/mnt/misc/factory` (the
   installer's key and the reset log), the token, the 700 folder of
   `/etc` copies and the install script; takes the key-only lines out
   of sshd's settings (checked with `sshd -t`); takes the tunnel out of
   the boot; and removes the package's entry and files from the hub's
   package list, so an OS update cannot run its install script again.
   Then, **from a session of its own** (the sign-in rides on the tunnel
   and ends with it): it stops the tunnel, kills what is left of it,
   deletes the program, the service file and its own folder, and only
   then tells sshd to re-read its settings. Password sign-in so becomes
   live only when the tunnel is gone, and nothing is left that a reboot
   or a reset could start again. Never `opkg remove` (§5.1).
2. In the Cloudflare account, in this order: remove the tunnel's
   public hostname and check its DNS record is gone (deleting a tunnel
   does not remove it); delete the tunnel; then its Access application.
3. The customer changes the hub's passwords (guided: `passwd` in the hub's Console, §5.2 row 9); the installer
   deletes its copies and the hub's SSH key.
4. `homes uninstall <home>`.

The baseline copy stays on the hub: it is the customer's.

Cutting access alone, at any time, is on the customer's handover sheet:
the same one line, `sudo sh /opt/zigdash-tunnel/cutoff.sh`, in the
hub's web Console (`sudo` asks for the hub's password, which the
customer holds; run that way by the owner, §5.2 row 8), so neither a reboot nor a
factory reset brings the tunnel or the installer's key back. **Stopping the tunnel and removing
the key are what end the access**; changing the password alone does
not, because the installer signs in with a key.

### 5.6 Preparing a hub in one command (`prepare-hub`)

**Why.** §4.1 and §5.1 are some 25 steps by hand on the bench, and one
missed step is a visit later. One command on the installer's computer
does every step that needs no judgement, checks each one, and stops at
the first that fails, naming it.

**What it is not** (O6): no web page, no server, no new service on a
hub. One shell script, `tool/installer/prepare-hub.sh`, on the
installer's computer (`sh`, `curl`, `ssh`, `ssh-keygen`, `python3` for
JSON). The scripts of `tool/installer/seed/` do the work on the hub.
One file is added to them, `bench.sh`: the hub's side of each step
(the script copies it into a private folder on the hub for each call,
runs it with `sudo`, and the call deletes the folder; a remote command
is then one short line with no secret and nothing to quote; it is not
part of the reset package). And one line: `repair.sh libpath` runs block 5 alone (as
root, logged), because a stock hub with fault F1 cannot start
Zigbee2MQTT, and pairing comes before the full `repair.sh`. With it,
an argument `repair.sh` does not know is refused; today any unknown
word falls through to the full hand run, which turns key-only SSH on.

    prepare-hub.sh new <hub address>     a stock hub on the bench
    prepare-hub.sh new                   the Cloudflare side alone (steps 2, 3)
    prepare-hub.sh resume <label>        go on after a stop
    prepare-hub.sh check <label>         the checks only; changes nothing
    prepare-hub.sh audit                 the Cloudflare read-back of every hub; touches no hub
    prepare-hub.sh done <label>          delete the two plain files with the passwords
    prepare-hub.sh remove <label>        the Cloudflare side of §5.5 step 2

**What it reads, all outside the repo** (rule 5): a Cloudflare API
token (a standing secret, deleted first if the computer is lost,
§5.4; kept in the computer's Keychain, not in a plain file, and read
from it at each run: protected by the login, behind the disk's
encryption; made by
the owner 2026-12-07; four permissions:
tunnels, Access applications and policies, notifications, and DNS of
the one zone); a settings file with the account, the zone, the
installer's sign-in address and the one identity provider; the tunnel
program built for this CPU and its SHA-256.

**What it writes, all outside the repo**: one 700 folder per hub next
to the handover documents, made at step 2, holding the state file (the
hub's address and the finished steps), the record (label, hostname,
Cloudflare ids, dates, the lines `baseline.sh` and `build.sh` print;
**each line written the moment its value exists**, so `resume` and
`remove` work on a run that stopped anywhere),
a 600 file with the generated passwords, and at the end the filled
handover sheet (600), and the hub's SSH host key in a `known_hosts`
file of its own; the hub's own SSH key in the installer's key
folder; one block in `~/.ssh/config`, which names that file. The
repo holds no hostname, label, id, name or password, in code, tests or
this plan.

**`new`, in this order.** Each step is done, then checked, then
written to the state file. `resume <label>` reads the state file and
starts at the first unfinished step; step 1's "stock hub" conditions
are asked only of `new`. `resume` never makes a name, a key or a
password a second time: what the hub's folder already holds is used.
To sign in it tries the hub's key, then the saved password, then asks
for the stock one. Signing in is not `sudo`: for `sudo` it tries the
saved password and, if the hub does not take it, asks for the stock
one (a hub stopped between step 4's key and step 5's change still has
it). A resumed step 5 that finds the hub user's field in `/etc/shadow`
already the new hash does not set it again, and shows "the stock
password is gone" by that field instead of by a stock sign-in.

1. *Before anything is changed.* The token is valid and each of its
   four permissions answers; **the account has a tunnel health
   notification that is switched on** (§5.1 "Knowing a reset
   happened"; without it a hub's reset would pass unseen). The hub takes the stock sign-in (asked for
   once, not echoed). The hub's OS version is one the scripts were
   proven on (today `1.0.2`; any other: refuse). The CPU is the
   program's. `/opt/zigdash-tunnel` does not exist (a prepared hub is
   refused). The hub's clock is within two minutes of the computer's.
2. *Names, folder, key.* Label `hub-<6 hex>` and a hostname of 16
   random letters and digits, from the system's random source; refused
   if the account already has either. The hub's folder and state file,
   with the label and hostname in the record.
   **A key for this hub alone** (`ssh-keygen`, which asks the installer
   for its passphrase; §5.1: a separate key per hub, each with a
   passphrase; it is asked for once a run, the key going into an
   `ssh-agent` of the run's own that ends with it). The hub's SSH host
   key, read over the bench cable, is written to the hub folder's own
   `known_hosts` file under one fixed alias, so the same line serves
   the bench address and the tunnel, and the `~/.ssh/config` block
   (hostname, user, this key, that file and alias, the `cloudflared`
   proxy line) is added; every connection the script makes checks the
   host key against that file, takes nothing from the installer's own
   SSH settings, and names its one sign-in method (the key, or the
   password), so no check can pass by another route. The hub's address
   is written to the record before the key is made.
3. *Cloudflare*, in §5.1's order: the tunnel; the Access application
   with its one policy; **read back and compared** (list below); only
   then the tunnel's route; only then the DNS record; then the route
   and the record are read back. Each id goes into the record as it is
   made. A hostname so never exists without its Access application. If
   a step fails, the Cloudflare objects this run made are removed in
   `remove`'s order (the key and the SSH settings of step 2 stay), and
   the run stops.
4. *Onto the hub*: the seed scripts, the program (its SHA-256 checked on
   the hub), the tunnel's token (fetched by the tunnel's id, to a
   private temporary file), and this hub's public key as
   `/mnt/misc/factory/authorized_keys` (a folder a reset keeps). Then `repair.sh
   libpath`, and Zigbee2MQTT is restarted through its service and must
   be running.
5. *Passwords.* Two new ones, for the hub user and for `root` (20
   characters, none easy to misread), and a broker login. They are
   **written to the hub folder's 600 file first** (never written over:
   a file that is already there is the one used), and only then set,
   with the hub's own `mkpasswd` from standard input **as SHA-256**
   (the result must begin with `$5$`, the form seen on the hub;
   without the method it would be the old DES form, which has no `$`
   and which `build.sh` refuses). The owner's password on the bench
   hub was set this way on 2026-12-07 by a hand-written script; that
   run is not otherwise recorded in §5.2, so the first `--step` run is
   what proves it. The hash is written into
   `/etc/shadow`, the line count compared. **The way back is on the
   hub itself**: before the fields are changed the hub starts a
   watcher (a copy of `bench.sh` in `/run`, in a session of its own)
   that puts the two old fields back after two minutes unless a
   *confirm* arrives. The confirm is a **new** sign-in with the new
   password and `sudo` with it, and it checks both fields against the
   two passwords (sshd lets `root` sign in, §2, so its stock password
   must be gone); a lock lets only one of the two, confirm or watcher,
   win. The confirm is made **every time step 5 runs**, also when the
   fields already match: a run stopped between the change and the
   confirm, and resumed inside the two minutes, must not mark the step
   while the hub is still going to put the stock passwords back. Then
   the stock sign-in must be refused. (This replaces rev 5.18's "second
   connection before the first is closed": it also holds when the
   computer or the network dies.) Whether the watcher outlives real
   `sudo` is not known until a real hub: **a `--step` run drills it**,
   setting the passwords, not confirming, and going on only when the
   hub has put the old ones back. A passed drill is written, with the
   OS version, to a file next to the settings; **without such a line
   for the hub's OS version step 5 sets nothing**, and a plain run is
   sent to `--step`. A failed drill is recorded in the hub's record
   and stops every later run on that hub (it then has the new
   passwords, live and unconfirmed; the message says so and how to
   give the hub up); a hub that cannot be read after the wait decides
   nothing, and `resume --step` drills again.
6. *Pause*, one screen: "On the hub's page: give the broker the login
   in the passwords file and save; restart Zigbee2MQTT. Pair the relay
   (and the sensor), set its inching, press the bench button. Enter
   when it answers." The script writes no broker file (the hub's page
   also gives Zigbee2MQTT the login; doing that by script is more than
   the pilots need). Then it checks: an anonymous connection to the
   broker is refused, Zigbee2MQTT is online, and its device list has at
   least one device besides the coordinator.
7. `baseline.sh`, then `build.sh <SHA-256>` (which itself refuses a hub
   without passwords or a broker login; a missing key it only warns
   about, and step 8 proves the key). **From here a
   factory reset no longer gives a stock hub**: it puts these
   passwords back, which is why they were saved at step 5.
8. A sign-in **with the hub's key** in a second connection must work;
   only then `repair.sh`. It always ends with 0, so the script reads
   this run's lines in `resets.log` and stops on any `FAILED`.
9. *The checks* (below), through the tunnel; then the record and the
   handover sheet (the template next to the settings file, with the
   date and the hub's password filled in) are written. The terminal shows the label and one line per check, never
   a password, token or hostname.
10. The installer prints the sheet and puts the passwords into the
    password manager (§5.1), then runs `done <label>`, which asks for
    the hub user's password (not echoed, typed from the password
    manager), compares it with the file, and only when they match
    deletes the passwords file and the sheet: from step 7 a reset puts
    these passwords back, so a lost copy would be a lost hub. `check` says so while they are
    still there.

`homes install` is not part of it: a Home's id exists only after the
customer's phone has turned Remote control on, at the house. The record
carries the line to run then, and the other line the house needs: a
fresh `baseline.sh` once the gate works there (§4.1).

**What stays by hand on the bench** (§4.1), before or after the
command: flashing the known-good OS, reading the reset button's line,
the automatic-update setting on the hub's update page (off), one restore drill, and the day
left running. A hub is ready when those are done too; "prepared" here
means the command's part.

**Read back at step 3, and again by `check`.** The application: type
self-hosted (browser rendering exists only on the other types), the
hostname, session one hour, exactly the one identity provider,
automatic redirect to it, automatic `cloudflared` sign-in on, not in
the launcher; **exactly one policy**: allow, one include (the
installer's address), no exclude or require, **a session of its own
of one hour** (the account's global session follows whichever
application was signed in to, so without it a sign-in at another,
24-hour application could renew the hub's hour without a prompt).
The tunnel's routes: exactly two, the hostname to `ssh://localhost:22`
and the catch-all 404. The DNS record: one, proxied, to this tunnel.
Any other value: stop.

**`audit`** is the read-back alone, for every tunnel named `hub-…`
that the account holds (found there, not in the records): each must
have exactly one application for its hostname, one policy, the two
routes and the one DNS record, with the values above; an application
or record for such a hostname with no tunnel, or a second one, is
named. **It also names everything it could not match to a clean
hub**: every other tunnel, Access application and DNS record pointing
at a tunnel (a renamed object would otherwise drop out unseen; the
owner's own few are known and listed in the settings file). It prints
the number of hubs, the connectors of each tunnel, and whether the
tunnel health notification is still there and on. It signs in to no
hub, so it needs no message to a customer (rule 3) and no record or
key, only the settings file's four values, which the dashboard shows.
§5.4's monthly list starts with it (its labels are then compared with
the customer file by eye), and its lost-computer step uses it.

**The checks** (`check <label>` runs the same ones on a prepared hub;
it signs in to the hub, so on a customer's hub it is a session and
takes §5.4's message first):

- an unsigned request to the hostname is sent to the Access sign-in and
  nowhere else (§5.4 check 1);
- the read-back above (§5.4 check 5, but for the account's global
  session, which this token cannot read; the owner reads it once in
  the dashboard, T0b 7);
- the tunnel shows exactly one connector;
- §5.4's probe: the hub offers the key only;
- a sign-in through the tunnel with the hub's key (the installer signs
  in to Access in the browser once; the first connection waits up to
  three minutes for that);
- while the passwords file is still in the hub's folder: the hub
  user's and `root`'s fields are those passwords;
- (`check` on a hub after `done` asks for the hub's password for
  `sudo`, and takes "at least one device" where it has no count)
- anonymous broker refused; `/etc/conf.d/zigbee2mqtt` has the library
  line; Zigbee2MQTT, **restarted through its service by `new`** (not by
  `check`), is running, its log says "network matches config", and the
  device count is step 6's;
- `/opt/zigdash-tunnel/cutoff.sh` is there (the customer's one line
  on the handover sheet runs it);
- `factory-reset-button` stopped and out of the boot; the package is in
  `.factory-seed` with the SHA-256 `build.sh` printed; the baseline
  lists its files; the `passwd` rule is the repaired one.

**§5.4 changes with it.** Its checks 2 to 4 (another identity refused,
no email PIN, no page or terminal in a browser) each follow from
settings the read-back now covers on every hub: the one policy with
one include, the one identity provider, the type and the two routes.
What a read cannot show is that Cloudflare behaves as those settings
say. That is shown **once**, in a browser, on an application this
script made (T0b 12, on the bench hub after its application is
compared equal to the script's, field by field), and again whenever
step 3's requests change. Per hub the script makes checks 1 and 5 and
the read-back. §5.4's text is changed to say this when the script is
built; until T0b 12 has passed that way, the five checks stay per hub,
by hand.

**`remove <label>`, and the undo of step 3.** **First, before
anything is deleted: the tunnel must show no connector.** With one
attached, the hub is still on the tunnel and that tunnel is the way to
run `cutoff.sh` (§5.5 step 1); `remove` then changes nothing and says
so, and says the other case too: a stolen hub that is plugged in is
ended by rotating its tunnel's token with disconnect (§5.1), then
`remove`. With none attached, and **only when the state file says step 7
was reached** (before it the hub holds no package and a reset is the
way back; step 3's own undo and a run with no hub never ask), it asks
once, "was `cutoff.sh` run on this hub, or is the hub never coming
back (stolen, dead)?" (a hub that is only unplugged
also shows none), and goes on only on yes. Then, in this order, each
checked, **stopping at the first that fails**: the DNS record deleted
and seen gone; the tunnel's routes emptied; the tunnel deleted
and only when all of that is done, the Access application. **Each
id is taken out of the record when its object is seen gone.** Step 3,
on `new` or `resume`, starts only with no Cloudflare id in the record:
ids left by a run that was killed, or by an undo that stopped, are
cleared this way first, and if that fails the run stops. The record
alone is not trusted for this: step 3 also looks the label and the
hostname up in the account (a run killed between Cloudflare's answer
and the record's line leaves an object with no id written), and what
it finds under them is cleared the same way. So a second
pass never makes a second tunnel or application for one hub. A stop
therefore always leaves the application in front of whatever is left.
Then the hub's key, its `~/.ssh/config` block and `known_hosts` line.

**If it stops half way.** The message names the step; `resume` goes
on. A hub to be given up instead: through step 3 it is untouched;
from step 4 to 6 a factory reset and deleting `/mnt/misc/factory` (the
key of step 4; a reset keeps that folder) give a stock hub; from step
7 a reset puts the tunnel, the key and the new passwords back, so
`cutoff.sh` is run first, then the reset. `remove` then clears
Cloudflare and deletes what is left in the hub's folder, the passwords
file and the sheet included. Until step 8 the hub still takes a
password and after it the key. The one way to be held out is step 5
itself going wrong (a field written that no password matches: the key
still signs in, `sudo` does not): step 5's watcher on the hub
therefore puts the two old fields back unless a new sign-in **and**
`sudo` with the new password confirm them within two minutes; if
that fails too, the hub is reset (before step 7 a reset gives the
stock passwords). The state file gets a line when step 7 *begins*,
so `remove` asks about `cutoff.sh` also for a run that stopped inside
it.

**Secrets.** Read from files or asked for without echo. To `curl`
through a header file; to password SSH through `SSH_ASKPASS` (with
`SSH_ASKPASS_REQUIRE=force`) pointing
at a 700 helper that prints a 600 file; to `sudo -S` and `mkpasswd`
on standard input; never as arguments (another program on the computer
can read those). Temporary files in a private folder that is removed
when the script ends, however it ends. The passwords are in plain
form in two files of the hub's folder, the passwords file from step 5
and the filled sheet from step 9, both until `done`.

**Tests.**

- With stand-ins for `curl` and `ssh` (the way `test/run.sh` stands in
  for the hub): the Cloudflare calls come in step 3's order; a failure
  at each of them undoes exactly what was made, in `remove`'s order,
  and a failing undo step leaves the application; a wrong value in any
  read-back field stops the run; an OS version not on the list, an
  existing label and a prepared hub are refused before any change; the
  passwords file exists before the first call that changes a password;
  a run stopped inside step 5 and resumed keeps the same passwords
  file and signs in; a run stopped after step 4's key and before
  step 5's change is resumed and gets `sudo` with the stock password;
  `remove` after a stop at each of steps 3 to 8
  finds the ids and clears them; `remove` with a connector attached
  makes no call that deletes; `resume` after an undo that stopped half
  way clears the leftover ids and makes each object once; a missing
  tunnel notification stops step 1; a step 5 whose second connection
  cannot `sudo` puts the old fields back; `remove` asks about
  `cutoff.sh` only after step 7; `audit` makes no call to a hub and
  names a second application, a third route and a policy with two
  includes;
  a `FAILED` line from `repair.sh` stops the run; `resume` skips the
  finished steps; and neither the made-up token nor the made-up
  passwords appear in any argument, on the computer or on the hub, or
  in the output, on a good run and on failed ones. Added with the
  build: a run resumed while the hub still waits for the confirm keeps
  the new passwords; a stop at the key keeps the hub's address; the
  drill passes, and stops the run on a hub whose watcher does not run;
  the key refused while the password still works stops step 8 before
  `repair.sh`; a hub whose host key is not the saved one is not signed
  in to; `check` names each wrong thing and changes nothing; `done`
  deletes only with the password and only when finished; a folder
  whose call never ran is taken off the hub.
- `bench.sh` in `test/run.sh`, with BusyBox's own `mkpasswd`: the
  SHA-256 form, the watcher putting the fields back, the confirm
  keeping them, a second change refused while one waits.
- `repair.sh libpath` in `test/run.sh`: block 5 only, twice gives one
  line; an unknown argument changes nothing and ends with an error.
- Against the real account, with no hub: step 3 with a throwaway label,
  the read-back, then `remove`; the account is as before.
- On the owner's hub: `check <the bench label>` passes and changes
  nothing. That hub was prepared by hand, so its record is written by
  hand for this.
- **The first full `new`** is on the next new hub, on the bench, with a
  `--step` switch that waits after every step so each result is read
  before the next, and that drills step 5's way back first. Until that run has passed, the plan does not say
  `new` works. A failure there costs a factory reset of a hub that has
  never been at a customer's.

Size: about 500 lines and their tests; two days. No visit hangs on
the date.

## 6. What the pilots get from S0 + S1

Reached from away: F1, F4–F6, F8 (external JS, stop file, why it failed),
F13; F2 and F3 once the tunnel is back, by itself (§5.1); F12 if the clock recovers (T0b 5). Guided by
phone: F7 for sensors, F8 (Engine update, "Start again"), F9, F11 for a
deleted Home. From the verifier: F11 for a pass. Seen: F10.
A visit remains for: dead hardware, house power or Wi-Fi the customer
cannot fix, re-pairing the gate's relay, and a reset the customer cannot
help rejoin.

## 7. Privacy, consent, documents

Each is published only with the owner's OK.

- **store/PRIVACY.md**:
  - lines 822-823 ("keeps no connection or access logs") gain "except as
    described under Homes set up by an installer";
  - lines 837-839 ("shared with no one; only the Google Play purchase
    check…") gain the same exception;
  - "What the relay stores" (799-805) gains one line pointing to the new
    section;
  - new section "Homes set up by an installer": for a Home an installer
    set up with the owner's agreement, the relay keeps whether the hub is
    connected and since when (one value, no history), to warn the
    installer when the hub goes offline. The warning is sent to the
    installer through Telegram and carries part of the Home's id,
    nothing else. The value is deleted when the installer's service for
    the Home ends or the Home is removed; encrypted backups of the
    relay's database (EU, kept 30 days) hold it until they expire; the
    relay's admin record that the Home was added and removed by the
    installer is kept 24 months, as other admin actions are. Legal
    basis: the service contract. Homes without an installer are not
    recorded.
- **docs/design/support.md §1** (line 19): in-app support never asks for
  passwords or remote access; an installer's own service, where the
  installer set the hub's passwords and holds hub access, is separate
  and governed by its agreement.
- **Install agreement** (outside the repo): hub access in plain words,
  including that it could operate the gate and read the hub's settings;
  that Cloudflare (a US company) carries the encrypted connection, cannot
  read it, and does see when the hub is connected and from which
  internet address; the two messages
  per session; the "support until" date; how to end it.
- Nothing in the app changes in S0 or S1, so there are no strings and no
  release.

## 8. Stages and size

| Stage | What | Evenings |
|---|---|---|
| S0 | Baseline in the installer guide; `presence.mjs`, the broker login and role, CLI with `--json`, the audit exemption, monitor block and its harness, tests; PRIVACY.md text | 3–4 |
| S1 | T0 (done 2026-12-07); the package's build script and install script; T0b on the bench hub; runbooks; agreement text; `prepare-hub` (§5.6, two days) | 5–7 |

Total 8–11 evenings. The verifier change ships with a normal verifier
deploy (owner's OK, as always).

## 9. Risks

1. **A standing way into customers' hubs.** Mitigations: §5.1's Access rule and the single published port,
   per-hub keys with passphrases, §5.4, the customer's own off switch
   (§5.5), and, if it is ever needed, changing to access that is off
   until the customer turns it on.
2. **A reset removes the tunnel**: the seed package brings it back
   (proven, T0); a missing or damaged package means a guided repair or a
   visit. T0 found the mechanism (§5.2); the baseline removes the known cause of
   resets (F3).
3. **An SMHUB OS update removes or breaks the tunnel's program.** OS updates
   are done only by the installer, one hub (the owner's) first.
4. **Presence for all Homes passes through the verifier's process.** It
   is dropped unread for Homes not installed; a test proves nothing is
   stored or logged.
5. **One installer.** Everything here assumes the owner alone. A second
   technician needs their own identity in the Access policies and their
   own keys, and is the point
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
- store/PRIVACY.md: that the support code ships dormant in every Engine,
  that an Engine update is then downloaded by the hub, and what the
  support log shows and to whom.

## 11. Owner decisions

Decided 2026-12-07 (owner: "agree" to the three recommendations):

- **O1** Build S0 + S1 now for the pilots; Channel A is decided at the
  gate of §10.
- **O2a** Hub access is on all the time for the pilots, with the
  agreement and §5.4: a dead hub can be repaired as soon as the customer
  answers the message, without the customer being at home or touching
  the hub. (Not chosen: off until the customer turns it on.)
- **O4** (2026-12-07) Hub access goes through a Cloudflare Tunnel per
  hub, not Tailscale, which stays as the fallback (§5.1).
- **O5** (2026-12-07) Hubs are prepared on the installer's bench before
  they go to a customer (§4.1).
- **O6** (2026-12-07) Of the bench checks still open, only those a
  visit depends on are done; the changed-PIN sub-checks are dropped
  (§5.2 "What is left").
- **O7** (2026-12-07) The run of `repair.sh recover` on the bench hub
  is skipped (§5.2 "What is left").
- **O8** (2026-12-07, owner: "lets do it") The bench steps become one
  command, `prepare-hub` (§5.6), with the Cloudflare step by API; the
  owner made the API token for it the same day.
- **O3** The privacy text of §7 is published with the S0 deploy. The
  final wording is shown to the owner before it goes out.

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

## 13. Where rev 2's findings went

| Finding | Where |
|---|---|
| B1 audit flood, output contract, presence client health | §4.2 (`homes status` not audited, `--json`, `connected`), §4.3, §4.4 |
| B2 install on an online hub, `changed_at` on reconnect, empty payload, ACL default | §4.2 (ACL table, message rules 1–5, 60 s rule, install replay), §4.4 |
| B3 who holds the passwords, offboarding order, key-only SSH | §4.1, §5.1, §5.5, T0 3 |
| B4 privacy contradictions, backups, audit retention | §2, §7 |
| B5 frame counter and stale secrets on restore; T0 drill | §2, §4.1, §5.3, T0 6 |
| NB1 ACL source, non-ephemeral key, reboot after key expiry | §5.1, T0 1, T0 7 |
| NB2 "before the customer notices"; monthly check | §11 O2a, §5.4, §5.3 |
| NB3 F2/F3, F8, F11, F12 | §1, §6 |
| NB4 rollback, monitor harness, S0 size | §4.5, §4.4, §8 |
| NB5 privacy in the Channel A requirements | §10 |

## 14. Where rev 3's findings went

| Finding | Where |
|---|---|
| B1 disconnected time, `connected_since`, two false-alert windows, `pass presence`, units | §4.2 (`--json` fields), §4.3, §4.4 |
| B2 the monthly SSH probe always passed | §5.4, §5.1 (keyboard-interactive off) |
| NB1 install with no retained message | §4.2 (unsubscribe at once, ACL row, timer), §4.4 |
| NB2 offboarding leaves password SSH off; customer's own cut-off | §5.5, T0 3 |
| NB3 `zigdash-chat.json`; citation | §5.3, §2 |
| NB4 `passes unrevoke` | §1 F11 |
| NB5 stale O2b | §9 risk 1 |
| NB6 lock on install; no time kept for unknown | §4.2 |

## 15. Where rev 4's findings went (§5, 7/10)

| Finding | Where |
|---|---|
| B1 host key rule inverted; stolen token and 25 connectors | §5.1 "The hub's SSH host key", "The token"; T0 3; §5.4 monthly connector count |
| B2 monthly probe against one-hour sessions; hostname open before its Access application | §5.1 Access (order, automatic cloudflared sign-in, hub-only zone later); §5.4; T0 7 |
| B3 cut-off line and offboarding leave a start hook and the token | §5.5; T0 3 |
| B4 self-update, glibc or musl, memory in use, narrow fallback | §5.1 hub side, fallback; T0 1, 8 |
| B5 browser rendering, email PIN, lost computer | §5.1 Access; §5.4 |
| NB1 first-level hostname, Total TLS off | §5.1 "What is published"; T0 7 |
| NB2 "nothing on the hub can widen it" | §5.1 "What is published" (narrowed to what holds) |
| NB3 leftover VPN wording, baseline refreshed at the house, fallback keeps the static install, first sign-in after a reset | §9 risk 1, §4.1, §5.1 fallback, §5.3 |
| NB4 recovery codes, opaque names, script later, http2, connection metadata | §5.4, §5.1, §7 |

## 16. Where rev 4.1's findings went (§5, 8/10)

| Finding | Where |
|---|---|
| B1 global session of 24 hours undoes the one hour; bench check missed the settings; probe proven on one hub only | §5.1 Access (sessions, PIN); §5.4 bench line; T0 7 |
| B2 `HostKey` cannot survive the loss of `/etc` by itself; the after-reset sign-in skipped the host key rule and the lost baseline | §5.1 host key; §5.3 after a reset |
| B3 lost computer: order of the steps; passwords | §5.4 |
| B4 no Cloudflare build for `riscv64` | §5.1 "Which build" |
| Probe: stderr, shared connections, `-N`, `Match` blocks, Dropbear, a test that it can fail | §5.4; T0 3, 7 |
| Notes: DNS record left behind, `sshd -t`, flag order, "replicas", version | §5.5, §5.1 |

## 17. What T0 changed (rev 5)

| Before (rev 4.3) | After T0 |
|---|---|
| CPU and program unknown; fallback likely | `riscv64`; self-built `cloudflared` works; no fallback planned |
| No start hook known; the tunnel might need the customer's one line or a visit after a reset | a package in `.factory-seed` is reinstalled by the reset: tunnel, host key and reset-button-off come back hands-free (proven) |
| Host key kept by a hook to be found | carried by the same package, restored by the stock sshd service (proven) |
| Installer's key in the home folder (lost at a reset) | `/mnt/misc/factory/authorized_keys` (proven) |
| Baseline copy in `/mnt/user/zigdash-baseline/` | that folder is deleted by a reset: moved inside `.factory-backup` |
| Zigbee2MQTT after a reset: restore by hand | the package's script puts the data back before Zigbee2MQTT is reinstalled, from the newest valid reset backup, the baseline second: **designed, not yet proven** (T0b 1–3) |
| After a reset: password sign-in and the default password until the installer's next session | the script puts the customer's password hash and key-only sshd back at once (designed, T0b 6); Cloudflare's tunnel notification and `resets.log` tell the installer |

## 18. Where rev 5's findings went (7/10)

| Finding | Where |
|---|---|
| B1 the baseline rolled back newer secrets; §4.1 contradicted itself | §4.1 (row and prose), §5.3 block 4, T0b 1–3 |
| B2 a quiet reset left password sign-in and the default password | §5.3 block 2, §5.1 "Knowing a reset happened", T0b 6, 10 |
| B3 script order, running twice, one failure stopping the rest, the interim path | §5.3 blocks 1–5 and the T0b gate |
| B4 secrets in the script, permissions, drift after a rotation, the stray script, the cut-off line, the token wording | §5.1 package contents, build script, rebuild rule, "The token"; §5.4 monthly; §5.5 |
| B5 dropped checks and missing pass marks | §5.2 items 9–13 and the pass marks |
| Notes: leftovers of the old unknowns, `opkg remove`, a damaged package | §1 F2, §2, §4.1, §5.1, §5.3, §5.5, §8, §9 |

## 19. Where rev 5.1's findings went (8/10)

| Finding | Where |
|---|---|
| B1 the monthly check signed in to hubs | §5.4 (monthly check stays off the hub; the log and the package record) |
| B2 "never restores key-only sign-in" left behind | §5.1 host key |
| B3 the broker block: file owner, restart, no test | §5.3 block 3; T0b 1 and its pass mark |
| B4 the coordinator counted as a device; the baseline branch never tested; the backup folder's layout | §5.3 block 4; T0b 3 and its pass mark |
| B5 two fixes for the library path; baseline and broker login; the script by hand | §4.1, §5.1 build script, §5.3 |
| Notes | §5.3 (script end, connector check), §5.5, T0b 6, 8, 10, 13 |

Rev 5.2's three findings (8/10): leftover monthly-check sentences → §5.1;
"after the baseline" undefined → the stamp file, §4.1 and §5.3 block 4;
T0b 3 did not force the baseline branch → §5.2 item 3. Rev 5.3 scored
9/10 with no blocking finding.

## 20. What the build and T0b changed (rev 5.4 to 5.10)

The scripts are in `tool/installer/seed/` (branch `feat/installer-seed`;
379 checks; the install, build and baseline scripts scored 6, 8, **9**,
the cut-off script 6, 8, **9**; `repair.sh recover` is new in rev 5.5
and scored 8, then **9** with its three findings fixed in 5561f82e). The sections above now say what was built; this is
the list of what changed from rev 5.3, and why.

| Section | Rev 5.3 | Built | Why |
|---|---|---|---|
| §5.3 block 2 | the hub user's password hash is put back | written into `/etc/shadow` through a checked copy; `root`'s field too | the hub's password tool fails on OS 1.0.2; after a reset `root` has a stock password and may sign in over SSH |
| §5.3 block 2 | one block | passwords, the password tool's rules and sshd are three blocks; a key file counts only with a real key line; `sshd -t` is given a saved host key | one must not stop the other; at the first boot sshd's keys are not back yet |
| §5.1, §5.3 block 3 | the broker's listener lines are added | the whole saved settings file replaces the stock one (kept as `.stock`) | the stock file is all comments |
| §5.1 | the key-only sshd lines are saved in the 700 folder | written by the script | they are the same on every hub and hold no secret |
| §5.1 | the service file is in the package | the script copies it into `/etc/init.d` | a reset unpacks a package onto `/mnt/user` only |
| §5.3 | one way to run the script | `configure` (after a reset): every block, the tunnel not started. By hand: the tunnel started, passwords and broker left alone | the boot starts the tunnel after a reset; on a running hub the live files are newer than the saved copies |
| §5.3 block 4 | the newest valid reset backup | also made after the baseline's stamp; so a reset at a 1970 clock uses the baseline | a backup from before the gate was set up could otherwise win |
| §5.3 | the new-network case: a hand procedure, +1,000,000 | `repair.sh recover`: 1,000,000 a day since the copy, a ceiling, refusals that put the folder back | rev 5.4's finding B2: a flat million is too little for an old baseline, and hand-editing during an outage is error-prone |
| §5.5 | a list of commands, the init script deleted before the stop | one script, `cutoff.sh`, in the package; also clears the hub's package list; the service file goes after the stop | each step is tried and reported; an OS update must not run the install script again |
| §5.1 | — | `build.sh` checks that a reset could put each saved file back before it replaces the last good copies; `baseline.sh` runs with Zigbee2MQTT up, leaves the log folder out, refuses a wrong clock, a GENERATE key or a network with no device, and verifies the new file before it replaces the old | a bad copy is found at the bench, not at the reset |

**Where rev 5.4's findings went (7/10).** B1 results claimed more than
shown → §5.2's table now has a "Not shown" column, items 2, 5, 8 and 13
are partial, and one bench session is listed that closes them. B2 the
counter raise by hand, a flat amount → `repair.sh recover` and its rule,
§5.3; its first run on a hub is in that session. B3 the table against
the code → this table. B4 stale sections → the status line, §2, §4.1,
§5.1, §5.2 items 6 and 9, §5.3, §5.5. Notes: the ten minutes narrowed
(§5.2); the dashboard checks need no token if the owner makes them
(§5.2); the stamp and the backup names share the hub's UTC clock (§2).

**Where rev 5.5's findings went (8/10).** The bench-session paragraph
missed item 3 and mixed items 1 and 5 → §5.2 "What is left": the
changed-PIN sub-checks are dropped by the owner's decision, item 5 is
a reset with the clock right and the network late, item 2 by the
script. Notes: rows 1 and 3 say Partial; only `baseline.sh` after a
recover (§5.3); the §5.3 heading; the T0b 9 cross-reference in §5.5.

**Rev 5.9 (after rev 5.8's 9/10).** O7: the recover run on the bench
hub is skipped. The cut-off was run from the web Console (rows 8, 9);
item 6 is shown but for the passphrase; the cause of the failing
password tool was found and a block added to the install script.
Rev 5.9 scored 7/10 (the block 8): the sheet's password note could not
work (the installer needs that password for `sudo`), rows 6, 8 and 9
claimed more than seen, and three lines were stale after O7 and the
new block → rev 5.10: §5.2 "What is left" (the customer gives the new
password while support runs), rows 6, 8 and 9, §5.3. The block's guard
now counts `-password` and indented rules.

**Where rev 5.6's and 5.7's findings went (8/10 each; the recover code
9).** Rev 5.6: the item-5 check as written did not test what it meant
to, and §5.3's gate still said "in full" → the fourth reset's result
replaces it (§5.2 row 5), §5.3's gate names the dropped sub-checks, O6
in §11. Rev 5.7: row 5 said "Passed" for a partial result and argued
from a boot time that T0 contradicts → row 5 is Partial (closed under
O6) and "What is left" gives the real reasons no visit hangs on it.

**Not explained.** After some starts the Zigbee2MQTT log names an
unknown entity (`0xe8ca…0000`) that is in none of the data files, and
it was there again after "Forming from backup". It has not affected a
check; the coordinator backup's device list is empty, so it is not a
stored key. To look at in the next bench session.

Rev 5.11: §5.6 `prepare-hub` (one command for the bench steps, with
the Cloudflare step by API); §5.2 rows 7, 10, 12 with what the API read
showed (the tunnel notification is missing).

Rev 5.12 (5.11 scored 6): §5.6 saves the passwords before setting
them, `resume`, a key per hub with its SSH settings and pinned host
key, the full read-back, `remove` that stops with the application
still in place, no broker files by script, `repair.sh`'s result read
from its log, `repair.sh libpath`, no label in the plan; row 7, 12.

Rev 5.13 (5.12 scored 7): §5.6 record written as values appear,
`resume` reuses names, key and passwords, undo of step 3 leaves step
2, SHA-256 named for the hash, `root` checked by its field, what a
given-up hub needs at each step; row 7, 12 after the single-app read.

Rev 5.14 (5.13 scored 8): §5.6 `remove` refuses while a connector is
attached, before deleting anything; `sudo` on a resume; ids leave the
record as objects go and step 3 starts clean; step 1 checks the
tunnel notification; both plain files named.

Rev 5.15 (5.14 scored 8, by a Fable agent; Neon's quota was out):
the API token in §5.4's lost-computer list; step 3 also looks names
up in the account; `done` compares before it deletes; `remove` asks
about `cutoff.sh`; O8; §5.1 and §5.4 no longer say "by hand for the
pilots"; the `mkpasswd` claim worded as what it is.

Rev 5.16 (5.15 scored 8): the token's reach named and the token in
the Keychain; `check` on every hub after a computer taken unlocked;
the `cutoff.sh` question only after step 7; step 5 undoes itself;
what stays by hand; unknown arguments to `repair.sh` refused; item 10
no longer listed as open; §8's total.

Rev 5.17 (5.16 scored 8): `audit`, the account-only read-back, for
the monthly list and the lost computer; `check` on a customer's hub
is a session; the `remove` question covers a hub that is gone;
`cutoff.sh` among the checks; the Keychain claim; size.

Rev 5.18 (5.17 scored 9): the four build notes: `audit` names what
it cannot match and prints counts and the notification; `remove`'s
refusal names the stolen-hub case; the monthly list starts with
`audit`; what `audit` needs.

Rev 5.19 (the hub half of `prepare-hub` built; its first review
scored 6, the fixes are in the text): `bench.sh` as the hub's side;
step 5's way back as a watcher on the hub with a confirm that always
runs, and its drill on a `--step` run; the host key in a file of the
hub's own under one alias, one sign-in method per connection; `new`
with no address; the passwords compared by `check`; §5.4's five
checks with the script.

Rev 5.20 (the build's second review scored 8): the drill per OS
version, which no run can go round; its three outcomes.
