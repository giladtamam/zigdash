# ZigDash relay (3.1)

Remote control from away for Pro (docs/design/zigdash-3.0.md §5). Two parts:

- `verifier/` — admits a Home after a Pro purchase (Google Play, checked with
  Google's API; or the App Store, whose signed transaction is checked offline
  in `apple.mjs`; `APPLE_ENVIRONMENTS=Production,Sandbox` admits TestFlight
  purchases too) and creates its
  broker logins (one role per Home, a hub login, phone logins); paired phones
  add and remove phones. A founder's code admits a Home for a number of days
  instead of a purchase (below). Tests run against a real local Mosquitto:
  `cd relay/verifier && pnpm install && pnpm test`.
- `deploy/` — Docker Compose for one host: Mosquitto 2.1.2 with dynamic
  security (8883 for hubs, WebSocket behind Caddy for phones) and the verifier.

The relay never reads device data: hubs and phones seal it with the Home's key
(hub/src/engine.js). Topic names on the relay are opaque.

## Deploying (each step needs the owner's OK; nothing here has been run)

1. DNS: `relay.zigdash.app` A record to the host (GoDaddy, owner).
2. Caddy: the host's Caddy (the grocery app's, container
   `israel-grocery-shopper-caddy-1`) imports `/etc/caddy/sites/*.caddy`, the
   host folder `/opt/caddy-sites` mounted read-only (grocery repo
   `deploy/Caddyfile` and `compose.production.yml`, from its MR !624; until a
   grocery release with it, the live Caddyfile still holds these blocks
   inline). Nothing of ZigDash is in the grocery repo, and grocery deploys
   never write `/opt/caddy-sites`: whoever changes a ZigDash site file deploys
   it and reloads Caddy, from this checkout:

   ```sh
   scp relay/deploy/Caddyfile.snippet grocery-vps:/tmp/zigdash-relay.caddy
   scp tool/zigdash-chat/deploy/Caddyfile.snippet grocery-vps:/tmp/zigdash-chat.caddy
   ssh grocery-vps 'set -e; C=israel-grocery-shopper-caddy-1; cd /opt/caddy-sites
     rm -rf /root/caddy-sites.bak && mkdir -p /root/caddy-sites.bak && cp -rp ./. /root/caddy-sites.bak/
     install -m 644 /tmp/zigdash-relay.caddy /tmp/zigdash-chat.caddy . && rm /tmp/zigdash-*.caddy
     if docker exec $C caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile; then
       docker exec $C caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
     else rm -f ./*.caddy; cp -rp /root/caddy-sites.bak/. . && echo "invalid: rolled back"; exit 1; fi'
   ```

   A file that doesn't validate must never stay there: the next grocery
   deploy would restart Caddy on it and take all nine sites down. Caddy must
   be on the shared network named in `EDGE_NETWORK`; it obtains the
   certificates. Needs Caddy 2.8 or later (`log_skip` keeps the token paths
   `/l/*` and `/m/*` out of any access log).
3. Firewall: open 8883/tcp (ufw).
4. Broker admin: `mosquitto_ctrl dynsec init deploy/data/dynsec.json admin <pw>`.
5. Play: a service account with "View financial data" on the Play Console app,
   its JSON key in `deploy/secrets/play-service-account.json` (owner).
6. `deploy/.env`: `ADMIN_PASSWORD`, `EDGE_NETWORK`, `CADDY_CERT_DIR` (Caddy's
   `.../certificates/acme-v02.api.letsencrypt.org-directory/relay.zigdash.app`).
   Run `deploy/sync-certs.sh` once Caddy has the certificate, then
   `docker compose up -d --build` in `deploy/`.
7. Certificate renewals: `zigdash-relay-certs.timer` runs `sync-certs.sh` daily;
   it copies a renewed certificate and sends Mosquitto SIGHUP.
8. Backups: the verifier's database holds email addresses and phone numbers, so it is only
   ever backed up encrypted: `deploy/backup-db.sh` runs daily from root's crontab
   (03:47) with its settings in `/etc/zigdash-verifier-backup.env` (root, 600):
   `BACKUP_DIR=/var/backups/zigdash-verifier`, `BACKUP_AGE_RECIPIENT` (an age
   public key; age authenticates the backup; the identity stays off the host),
   `BACKUP_KEEP_DAYS`, and for the off-box copy `R2_ENDPOINT`, `R2_BUCKET`,
   `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` (a write key for that bucket only;
   the bucket's 30-day lock refuses deletes). Each run encrypts the database
   and Mosquitto's `data/dynsec.json` (required, checked as JSON), uploads both,
   then touches `uploaded.stamp`. Its plain copies only sit in
   `/var/backups/zigdash-verifier/tmp` (root, 700) during a run. Cron line:
   `47 3 * * * set -a; . /etc/zigdash-verifier-backup.env; set +a; { sh /opt/zigdash-relay/deploy/backup-db.sh 2>&1 || echo "backup failed"; } | logger -t zigdash-backup`
   (output: `journalctl -t zigdash-backup`). Restoring: see "Restore drill" below.
   Monitoring: `deploy/monitor.sh` runs every 5 minutes from root's crontab,
   settings in `/etc/zigdash-monitor.env` (root, 600: `TELEGRAM_BOT_TOKEN`,
   `TELEGRAM_CHAT_ID`):
   `*/5 * * * * set -a; . /etc/zigdash-monitor.env; set +a; flock -n /run/zigdash-monitor.lock sh /opt/zigdash-relay/deploy/monitor.sh 2>&1 | logger -t zigdash-monitor`
   It checks `/v1/health` through Caddy, an MQTT connect on 8883, both
   certificates (443 and 8883, at least 10 days left), the verifier's own
   health check (`verifier`: its database, the MQTT clients it keeps and the
   People key; a client away for less than 30 s still counts as connected),
   email sending errors in the verifier's log, sign-in and invite emails at
   their cap (`email-cap`), push notices dropped at a phone's 30 a day
   (`notice-cap`), whether the verifier started with its email key, the
   upload stamp's age (< 26 h), the installed Homes' hubs and the gates with no
   hub offline for 30 minutes, and the open alerts of the gates with no hub
   (`boxes`, then a check `box-…` for each box and kind: see "Gates with no
   hub"). It messages the owner through @zigdash_bot: one
   alert per check an hour for `health`, `mqtt`, `verifier` and a box's
   `closing`, a day for the others (after a "recovered", 3 failing runs in a
   row of `health`, `mqtt` and `verifier` alert again at once), "recovered"
   after two passes (never for the log checks: `email`, `email-cap`,
   `notice-cap`, nor for a box's alert); a hub or a gate with no hub that is
   offline once, and once when it is back; and a daily "alive" message at
   09:00 Israel time. Its output, with an hourly "all checks ok", is in syslog
   (`journalctl -t zigdash-monitor`). The health check by hand:
   `docker compose exec verifier node cli.mjs health check` (not kept in the
   audit log). The `verifier` check needs a verifier that has that command, so
   deploy the verifier before this `monitor.sh`, and to roll back, put back the
   old `monitor.sh` before the old verifier image (under this `monitor.sh`, a
   verifier without the command fails `verifier` every hour; one without
   `boxes alerts` fails `boxes` once a day). On rolling back, also
   `rm -f /var/lib/zigdash-monitor/boxes.* /var/lib/zigdash-monitor/box-*`
   (a left `.failing` would stay in the daily message); an older `monitor.sh`
   tells a gate with no hub that is offline in a hub's words. `email-cap` reads
   the email cap's line only: SMS sign-in is off (`PEOPLE_CONTACTS` email), and
   its cap would need its own check. `MONITOR_ONLY` (`presence`, `verifier`,
   `logs`, `boxes` or `alive`, the daily message) runs one check alone. Tests,
   which call nothing real; in `dash`, which is the server's `sh`:
   `dash deploy/test/monitor-presence.sh` and `dash deploy/test/monitor-checks.sh`.
   No test runs the whole watch: it opens real connections to the relay from
   python, which no stub catches.
   From outside, the Cloudflare Worker
   `zigdash-uptime` (`tool/uptime-worker/`, cron every 5 minutes, KV
   `zigdash-uptime`, secrets `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID`) checks
   `/v1/health` the same way and sends its own 09:00 "alive", so the host being
   down alerts as well. Test: `node --test tool/uptime-worker/test/check.test.mjs`.
9. Before go-live: the legal groundwork (wayfinder ticket 11).

## Restore drill (repeat monthly)

Proves the off-box copy can be read back. Backups are only ever decrypted on
the owner's Mac (the age identity, `~/keys/verifier-backup-age.txt`, never goes
to the host); nothing here touches the running verifier or Mosquitto.

1. On the host, as root, with `/etc/zigdash-verifier-backup.env` loaded: list
   the bucket (`GET $R2_ENDPOINT/$R2_BUCKET?list-type=2`, `curl --aws-sigv4
   "aws:amz:auto:s3"`, the key passed in a `-K -` config on stdin) and download
   the newest `verifier-*.db.age` and `dynsec-*.json.age` into a root-only
   folder (e.g. `/var/backups/zigdash-verifier/drill`, mode 700). Their sha256
   should match the local copies of the same name.
2. Copy both to a private temporary folder on the Mac (`ssh host 'sudo cat …' >
   file`), then delete the host's drill folder.
3. On the Mac: `age -d -i ~/keys/verifier-backup-age.txt` each file;
   `sqlite3 verifier.db 'pragma integrity_check'` must print `ok`; count rows per
   table; parse `dynsec.json` and count `clients` and `roles` only. Print no
   names, addresses or numbers.
4. Delete the decrypted files and the `.age` copies from the Mac.

Last run 2026-12-06: integrity ok, 28 tables (people 2, homes 4, phones 8),
dynsec 15 clients and 7 roles.

To actually restore: see the header of `deploy/backup-db.sh`; restore the
database only when a migration broke it (a restore loses Homes made since).

## Founders' passes (docs/design/founders-pass.md)

Remote control and Chat for one Home, for 90 days from the day its code is
entered; then the Home is switched off (logins disabled, Chat ACLs removed),
and 90 days later deleted with its retained messages, unless upgraded to Pro.
The hourly sweep in the verifier does both.

Deploy order: the chat service first (its internal listener on 8791), then the
verifier, then the Worker.

1. The codes' key, once (mode 600, readable by the container's user, uid 1000;
   not in the database or its backups; keep a copy offline: without it no
   unused code can be entered, while Homes already admitted go on):
   `openssl rand -base64 32 | sudo install -m 600 -o 1000 -g 1000 /dev/stdin deploy/secrets/pass-secret`
2. `docker compose up -d --build` in `deploy/` (Compose sets `PASS_SECRET_FILE`,
   `CHAT_INTERNAL_URL` and `ADMIN_SOCKET`; the verifier adds its new columns
   and tables to an existing database by itself).
3. The owner's commands, from `deploy/` (codes are printed once and kept
   nowhere; dates are YYYY-MM-DD, the end of that day UTC):

   | command | what it does |
   | --- | --- |
   | `docker compose exec verifier node cli.mjs passes new --count N [--days 90] [--redeem-by D]` | N new codes (to be entered by D, default 60 days) |
   | `... passes list` | every pass by its hash prefix, with its state and Home |
   | `... passes revoke <prefix or code>` | ends the pass now; its Home is switched off at once |
   | `... passes unrevoke <prefix or code>` | its date back; the Home switched on if still in time |
   | `... passes extend <prefix or code> [--redeem-by D] [--days N]` | a later deadline, and/or N days from the day the code was entered; a Home in time again is switched on |
   | `... passes reissue <home id> [--redeem-by D]` | a new code for a lost founder's Home (same end) |
   | `... passes sweep` | the hourly sweep, now |
   | `... homes delete <home id>` | deletes any Home (a deletion request), its Chat links too |

   `--days N` counts from the day the code was entered: on a pass entered long
   ago, a small N ends it in the past, and 90 days past its end the next sweep
   deletes the Home.

## ZigGate people: support (verifier/support.mjs)

The installer's commands, from `deploy/`, each kept in the support audit log
with who ran it (`-e ZIGDASH_ADMIN=$USER` names them; without it they refuse to run):

| command | what it does |
| --- | --- |
| `docker compose exec -e ZIGDASH_ADMIN=$USER verifier node cli.mjs people show <email, number or person id>` | the person, their Homes, phones and sessions |
| `... people revoke <person, phone, email or number>` | ends their sessions; their phones wait for approval again |
| `... people delete <person, email or number>` | as Delete account in the app; not while they own a Home |
| `... people move-owner <home id> <email or number> [--remove-old] [--no-notice]` | after checking the customer's identity: that contact's person owns the Home 48 hours later, unless the owner (the warning's link) or a phone of the Home cancels; the owner gets a warning (by email, else SMS) and the Engine a notice at once. Refused while the Home's Engine doesn't answer, unless `--no-notice` (kept in the audit) |
| `... people owner-phone <home id> <phone id> [--no-notice]` | the owner's new phone (every old one lost) approved for the Home 48 hours later, told the same way and refused the same way while the Engine doesn't answer |
| `... people moves` | the pending moves |
| `... people audit [--limit N]` | the audit log, newest first |

The audit log keeps email addresses and phone numbers masked (n***@g***.com,
+97250****123); a finished move forgets the new owner's contact, and a deleted
person's contacts, id and phones leave the moves and the audit rows that name
them. Press log rows and link uses are kept 12 months; finished moves and audit
rows 24 months (the verifier deletes older ones daily).

## Installed Homes (verifier/presence.mjs, docs/design/installer-support.md)

For a Home the installer set up, with the customer's agreement, the verifier keeps
whether its hub is connected to the relay and since when, and the monitor tells
the installer when the hub has been offline for 30 minutes. Other Homes are not
recorded.

| command | what it does |
| --- | --- |
| `docker compose exec verifier node cli.mjs homes install <home id>` | adds the Home (an existing one; again changes nothing); kept in the audit log |
| `... homes uninstall <home id>` | removes it (the day the installer's service for the Home ends); kept in the audit log |
| `... homes status [--json]` | the installed Homes: online, offline or unknown, and since when. Not kept in the audit log (the monitor runs it every 5 minutes) |

What is stored: one row per installed Home in `installed_homes` (the Home's id,
when it was added, its hub's last state and when that changed); no history. The
row goes with `homes uninstall` or when the Home is deleted. The state comes
from the hub's own retained `homes/<id>/hub` message, read with a broker login
of its own (`zigdash-presence`: it may read `homes/+/hub` and nothing else, and
publish nowhere; made at start, with or without `PEOPLE_KEY_FILE`). `unknown`
means the hub has no presence on the relay (Remote control off, or nothing seen
since the verifier last connected).

The alert (`deploy/monitor.sh`, check g): one Telegram message with the first 6
characters of the Home's id when its hub has been offline for more than 30
minutes, and one when it is back; never for `unknown`. The Homes of one run
share one message (the first 10, then how many more). While the verifier's
presence client is not connected no Home is judged, and after 15 minutes of
that the monitor reports `presence failed` as its other checks do. Its test,
which calls nothing real: `dash deploy/test/monitor-presence.sh`.

Rollback: put back the old `deploy/monitor.sh` first (not required: against a
verifier without the command the new check stays silent), then the old verifier
image, and `rm -f /var/lib/zigdash-monitor/presence.* /var/lib/zigdash-monitor/presence-home.*`
(a left `presence.failing` would stay in the daily message). `installed_homes`
may stay in the database, unused. For good, also
delete the `zigdash-presence` login and role from dynamic security.

## Gates with no hub (verifier/boxhomes.mjs, shelly/README.md)

A gate on a Shelly with no hub ("a box") is a Home of its own on the server: no
purchase, no hub or phone logins, and no Chat. Its owner's phone sees it under
People like any other gate and opens it; the server does for it what a hub's
Engine does for its gates (`verifier/box.mjs`), and reaches it with its own
broker login (`zigdash-box`, which `health check` shows as `boxes`).

| command | what it does |
| --- | --- |
| `docker compose exec -e ZIGDASH_ADMIN=$USER verifier node cli.mjs boxes add <owner's email, number or person id> <phone id> --name "Parking gate" [--step] [--sensor wired\|bluetooth] [--button]` | the box, and its Home named like the gate, owned by that person on that phone (theirs, not revoked). `--step`: one contact opens, stops and closes; the app can't open such a gate without a wired sensor (it says so). Prints once what the box's file for `shelly/install.mjs` needs from here: `id`, `step`, `sensor`, `button` and `server` (host, user, password); the address and key of a Bluetooth button or sensor are its own, to be filled in. The password is kept nowhere (see "Its login", below). Refused while the broker can't be reached |
| `... homes delete <home id>` | ends the box at once and deletes its Home; its login, role and kept `online` go then, or within the hour if the broker is away. Deleting the owner's account does the same. Its own button goes on opening the gate, as a remote does: if it must not, `boxes button <home id> off` first, and the rest a minute later |
| `... boxes list` | each box: its id, the gate's name, whether one contact opens, stops and closes it, its sensor and button (`none`, `on`, `off`), connected or not and since when, when its program was last heard, how many alerts are open |
| `... boxes show <home id> [--json]` | the same for one, with its last status (signal, temperature, batteries, program and firmware versions, wrong settings, error), its open alerts, and the last 10 of: the taps and button presses we answered (when, `app` or `button`, the answer, how far the phone's clock was off, the person's id for `people show`), the presses that reached the Shelly (when, the answer, how long from the ask), the closings of its contact. And the counts of the last 14 days: taps by their answer (`offline` never reached the gate), and presses confirmed within 3 s of the ask and later; a tap that was `late` when it arrived is kept nowhere, so it isn't counted. `--json`: all of it, with every row that is kept |
| `... boxes button <home id> on\|off` | switches the button at the gate on or off; the gate hears of it with the answer to its next status, within a minute. An error if it has none. One that the gate was added without, but has by its last status, is known here from then on |
| `... boxes renew <home id>` | a new password for a Shelly that is set up again: printed once, as `boxes add` prints it. The old one stops working at once: a Shelly connected with it is cut off, and reads as offline until it is set up with the new one. Refused while the broker can't be reached; if it goes away in the middle, an error that says to run it again. A Shelly that was wiped, or another one in its place, begins with two alerts, as it should: `closing` (it has no list yet) and `settings` (its button isn't set up yet) |
| `... boxes alerts [--json]` | the open alerts of all boxes, the oldest first for each box and kind. `--json`: `{now, alerts: [{id, box, kind, text, began, ended}]}`. Like `homes status` it isn't kept in the audit log and runs without `ZIGDASH_ADMIN` (the monitor reads it) |
| `... boxes seen <home id> <kind>` | marks the open alerts of that kind seen, and prints exactly those it marked, also one that came in after `boxes alerts` was run |

**Its login** is only in the broker's `data/dynsec.json` and on the Shelly, and
nobody can give a Shelly another one from afar. So run the backup right after
`boxes add` and `boxes renew` (step 8 above, as cron does), and keep the box's
file, outside any git checkout. If the broker's file is put back from before
all the same: `boxes renew <home id>` makes the login again, and
`mosquitto_ctrl … dynsec setClientPassword box-<home id> <password>` gives it
the one from the box's file, which the Shelly has. No visit is needed then.

The other `boxes` commands are kept in the audit log and need `ZIGDASH_ADMIN`.
An unknown id, a Home on a hub and a box that has ended are refused in plain
words. Nothing printed names a person, their email or number. What a Shelly
sent is printed as the alerts carry it: printable characters only, and not too
many of them, so nothing in it can steer the terminal.

`homes status` lists each box beside the installed Homes, `kind: "box"` in
`--json` and `box (no hub)` in its table: `online` or `offline` as the broker
keeps it (the box's will says `offline`). Unknown (null) when the box was never
heard, while the server's own line to the broker is down, and in the first
minute after it came up. A box that has ended isn't listed.

Moving a box to another owner (`people move-owner`, `people owner-phone`) is a
move as for any Home, the warning, the 48 hours and the link that cancels it,
but there is no hub to tell: no ping and no `--no-notice` are needed, and no
Engine notice is sent or tried (`notice: null`, and the text says so). No
one-time link can be made for a box yet (403 `not a gate for people`): its page
can't tell when its button was pressed.

Its alerts (`verifier/box.mjs`). `closing`, `program` and `firmware` are one
for each time; the others are states, open from when they begin until marked
seen (their `ended` says when they stopped, or another took over). What goes
wrong in a state later is added to its alert, until that is marked seen or has no
room for it (300 characters). From then on what goes wrong in it, and wasn't
wrong a status before, for the first time or again, is another alert, with all
that is wrong by then; what just goes on stays quiet. And what still goes on 30
days after it was marked seen is told once more, as its row goes then. An alert
that begins with more than it has room for is cut at its end (`...`), where
`boxes show` has the rest: the settings' names and the error.

| kind | what it means | what to do |
| --- | --- | --- |
| `closing` | a closing of the contact that wasn't right: nobody asked for it, it lasted over 2.5 s, its end wasn't seen (the power went), or it came from a press the server never sent or the Shelly refused; or its list of closings was lost | `boxes show`'s closings. Again and again by nobody, or too long: look at the wiring to the gate's contact |
| `program` | its program had stopped and was started again, by its guard or by hand | once: nothing. Often: the error in `boxes show`, and its programs installed again (`shelly/install.mjs`) |
| `firmware` | its firmware is another one now; it may have updated itself | check that the gate still opens; if not, its programs installed again |
| `silent` | as far as the broker knows it is connected, but its program has said nothing for 3 minutes. (Where the broker itself broke off, also one that is away: nobody said so for it) | power the Shelly off and on; if that doesn't help, its programs installed again |
| `settings` | something it says of itself is wrong: a setting (named), settings it can't read, its list it can't store, its guard stopped, its button not set up (a new gate has a day for that), an error, a list of the wrong shape, over 100 closings in an hour; or it has a button or a sensor that it was added without, or the other way, or only one side has it as step-by-step | set it up again with `shelly/install.mjs` (`boxes renew` if its password is lost). A button that it was added without: `boxes button <home id> on`. Any other difference: its file is wrong, or it has to be added again |
| `heat` | over 80 °C inside the Shelly (`HEAT` in `verifier/box.mjs`, to be set by what the week on the desk shows); it ends 5 below | its housing: out of the sun, with air around it |
| `battery` | the battery of its button or Bluetooth sensor is below 20 %; it ends above 30 % | a new battery |
| `presses` | three presses in a row came to nothing: not confirmed though the gate was on, or refused because the tap came late | the gate itself: its power and the contact's wiring; `boxes show`'s presses. If it says late: this server's clock (`timedatectl`), since nobody can open such a gate while that is off; then the phone's |

To see each of them arrive, with a gate on the desk: `closing` by closing the
contact on the Shelly's own page, `presses` by three taps with the phone's clock
ten seconds slow, `silent` by stopping both programs there. The other five come
by one made-up status, sent with the box's own login (it is in its file):

```sh
mosquitto_pub --tls-use-os-certs -h <broker> -p 8883 -u box-<home id> -P '<password>' -t zg/<home id>/up/alive \
  -m '{"fw":"a try","from":99999,"bad":["a try"],"tC":99,"batteries":{"button":5},"list":[]}'
```

The Shelly's own next one, within a minute, ends `settings` and `heat`, and brings
`firmware` once more (and `program`, if its program was started by the guard or by
hand); `battery` ends once its button was pressed, as the Shelly knows the battery
only from the button. (For a gate with no button leave `batteries` out: nothing
would end it.) Then `boxes seen` for each kind.

The monitor (`deploy/monitor.sh`) tells the owner of them; nothing else does.
Its check `boxes` asks `boxes alerts --json` every 5 minutes: if it can't
(tried twice) or the answer isn't that JSON, `boxes failed`, once a day, and
nothing about a box is begun or ended by it. Each box and kind with something
open is a check of its own, named after its oldest open alert, `box-<first 6 of
the box's id>-<kind>-<id of that alert>`: told every hour for `closing`, once a
day for the others, with the gate (its first 6), the kind, that alert's text (a
line break or any other control character in it a space; 300 characters at
most), how long ago it began, and how many of that kind are open. For a state
the text is the newest one's, which has all that was wrong by then, and it says
whether the state is over: not while one of them goes on. Once `boxes seen` has marked them, the check ends without a
message and its files go, so the next alert of that kind is a new check and is
told at once, whatever was told earlier that day. A message Telegram didn't
take is sent in the next run. A box offline for over 30 minutes is told once,
and once when it is back, as an installed Home's hub is, but in words of its
own (its power, its Wi-Fi or its internet); unknown changes nothing for a box:
the server can't tell just now.

What the server can read for such a gate, and can't for a hub's gate: the
gate's name, who pressed it and when, its own button's presses, the sensor,
the batteries, the Wi-Fi signal and the Shelly's temperature.

No press comes late: a tap whose phone time is more than 5 s behind the
server's clock, or more than 2 s ahead, is answered `late` and nothing is
sent to the box (`verifier/press.mjs`). So the phone has to set its clock by
itself (automatic date and time): one that is off by more than that can't
open the gate at all. A refused tap is kept nowhere, so the next one is new;
the server's log has a line with how far it was off, and no one's name, and
the third in a row is an alert (`presses`). A hub's gate is not affected: its
Engine makes its own checks.

**Before a new version of this goes up:** `node relay/shelly/test/whole.mjs` on
it, here (shelly/README.md). Then on the host, block by block in one shell. Each
stops at the first line that fails, and then its last words are missing. First,
before the new files are there, what runs now gets a name, for going back: the
container's own image, since `latest` may be one that was built and never ran.

```sh
cd /opt/zigdash-relay/deploy && B=before-$(date +%Y%m%d-%H%M) &&
docker tag "$(docker inspect --format '{{.Image}}' "$(docker compose ps -q verifier)")" zigdash-relay-verifier:$B &&
tar -C .. --exclude=node_modules -czf /root/verifier.$B.tgz verifier && cp -p monitor.sh /root/monitor.sh.$B &&
echo "to go back: $B"
```

Then a backup (step 8), the new files of `../verifier` (`monitor.sh` not yet), and
the new image. It meets a copy of the database first, with no network, so that it
can reach nothing:

```sh
N=; docker compose build verifier &&                                # the old one goes on running
mkdir -m 700 /root/try && sqlite3 verifier-data/verifier.db ".timeout 5000" ".backup /root/try/verifier.db" && chown -R 1000:1000 /root/try &&
docker run --rm --network none -v /root/try:/data -e DB=/data/verifier.db zigdash-relay-verifier \
  node -e "import('./server.mjs').then(({ createVerifier }) => { const { db } = createVerifier(); console.log(db.prepare('pragma integrity_check').get().integrity_check, JSON.stringify(db.prepare('select kind, count(*) as n from homes group by kind').all())); })" &&
N=$(docker image inspect --format '{{.Id}}' zigdash-relay-verifier) # what was tried, and nothing else, goes up
rm -rf /root/try                                                    # the copy doesn't stay, whatever happened
```

It says `ok` and the number of Homes of each kind, and nothing else. Then the
verifier alone: never a bare `up`, `down` or `restart`, since the broker holds
every hub. (A client away for less than 30 s counts as connected, so the health
check waits for 40.)

```sh
runs() { docker inspect --format '{{.Image}}' "$(docker compose ps -q verifier)"; }
[ "${N:?the new image was not tried}" != "$(runs)" ] && docker compose up -d --no-deps --no-build verifier && [ "$N" = "$(runs)" ] &&
sleep 40 && docker compose exec -T verifier node cli.mjs health check && echo "the new one runs"
```

With its `ok`, the new `monitor.sh` goes up too.

**Going back** to the version before, the old `monitor.sh` first (step 8). Where the
image or the old files aren't there it stops before it has changed anything. It was
never needed, so nobody has run these lines on the host; what they hang on, the
image's name and the `up` after it, is tried on the trial (trial/README.md).

```sh
cd /opt/zigdash-relay/deploy && B=before-20270101-1200 &&           # the one it said
docker image inspect --format '{{.Id}}' zigdash-relay-verifier:$B && tar -tzf /root/verifier.$B.tgz > /dev/null &&
install -m 755 /root/monitor.sh.$B monitor.old && mv monitor.old monitor.sh &&
flock /run/zigdash-monitor.lock sh -c 'rm -f /var/lib/zigdash-monitor/boxes.* /var/lib/zigdash-monitor/box-*' &&
tar -C .. -xzf /root/verifier.$B.tgz &&                             # or the next build brings the new one back
docker tag zigdash-relay-verifier:$B zigdash-relay-verifier:latest &&
docker compose up -d --no-deps --no-build verifier &&
[ "$(docker inspect --format '{{.Image}}' "$(docker compose ps -q verifier)")" = "$(docker image inspect --format '{{.Id}}' zigdash-relay-verifier:$B)" ] &&
sleep 40 && docker compose exec -T verifier node cli.mjs health check && echo "it went back"
```

A version without these gates leaves their rows and logins alone. In the app such a
gate is offline; its own button and its remotes go on opening it. Nobody answers
its Shelly, so that restarts itself after 5 minutes, three times, ten minutes
apart, and then once an hour; its contact doesn't move by that. (It does so
whenever the verifier or the broker is away for over 5 minutes.) With the new
version again, each is back by itself; one whose owner's account was deleted
meanwhile is ended at the start. For good: `homes delete` each of them while the
new version still runs, which takes its login and role away too; then the
`zigdash-box` login and role may go from dynamic security. The tables `boxes`
and `box_…` may stay.
