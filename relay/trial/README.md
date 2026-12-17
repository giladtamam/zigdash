# The trial on the desk of a gate with no hub

A Shelly on the desk, nothing wired to a gate, on the mobile connection it will have
at the gate. A robot presses it for a week, the link is frozen on purpose and the power
is cut, and every closing of its contact has to be explained. What it is all about is in
`../shelly/README.md`.

| Part | What it does |
|---|---|
| `trial.mjs` | the server's part as it is (`../verifier/box.mjs`, `boxlink.mjs`), the robot, the report, a few commands |
| `link.mjs` | stands in front of the trial's broker: counts the bytes, and holds them back on command, as a mobile connection does that has frozen |
| `compare.mjs` | the judge: holds the server's list against the marks (the command `report`), and against a witness if there is one |
| `witness.sh` | only for a trial with a witness: on a small computer with pins, writes down each time the contact closes and opens |
| `docker-compose.yml`, `mosquitto.conf`, `Dockerfile` | a broker of its own beside the live one: same version, same settings, another port, other logins |
| `probe.mjs` | the questions of the first hour, asked of the Shelly by small programs of their own |
| `rehearse.mjs` | all of it on this computer with a simulated Shelly, in real time: `node relay/trial/rehearse.mjs 2` (about ten minutes; needs mosquitto and openssl) |

## On the server

Its own directory, project, network and port. **Never** a `docker compose` command in
the live relay's directory for this, and never `--remove-orphans`: the live broker
holds every hub. First look which ports are taken. Docker publishes a port past the
firewall (`ufw`): it is open to everybody as soon as it runs, and only `trial stop`
closes it.

```sh
# here, from relay/
rsync -rlt --relative ./verifier/package.json ./verifier/pnpm-lock.yaml ./verifier/box.mjs ./verifier/boxlink.mjs ./trial <host>:/opt/zigdash-trial/
# there. CERTS: the live relay's certificate directory, which is only read
cd /opt/zigdash-trial/trial && mkdir -p broker-data trial-data
(umask 077; printf 'ADMIN_PASSWORD=%s\nCERTS=/opt/zigdash-relay/deploy/certs\nPORT=8884\n' "$(openssl rand -hex 24)" > .env)
docker run --rm --env-file .env -v "$PWD/broker-data:/mosquitto/data" eclipse-mosquitto:2.1.2-alpine \
  sh -c 'mosquitto_ctrl dynsec init /mosquitto/data/dynsec.json admin "$ADMIN_PASSWORD"'
chown -R 1883:1883 broker-data && chown 1000:1000 trial-data && chmod 700 broker-data trial-data
alias trial='docker compose -p zigdash-trial -f /opt/zigdash-trial/trial/docker-compose.yml'
trial config | sed -E 's/(ADMIN_PASSWORD:).*/\1 (hidden)/'    # look first: one published port, the certificates read-only, no network of another project
trial build                      # at a quiet hour: the limits on memory and processor hold only once it runs
trial up -d
trial exec trial node trial.mjs help    # which commands there are
```

Between two trials: `trial stop`, and `trial start` brings it back with all it has noted.
Taken away for good: `trial down`, then the directory.

New files for a trial that is there already. Nothing hangs on it, so this is also where
the live one's way up and back is tried (`../README.md`): what runs gets a name, the new
image runs, the name brings the old one back.

```sh
trial start
docker tag "$(docker inspect --format '{{.Image}}' "$(trial ps -q trial)")" zigdash-trial-trial:before
runs() { [ "$(docker inspect --format '{{.Image}}' "$(trial ps -q trial)")" = "$(docker image inspect --format '{{.Id}}' "zigdash-trial-trial:$1")" ] && echo "$1 runs" || echo "$1 does not run"; }
# here, from relay/: the rsync above
trial build && trial up -d --no-deps --no-build trial && runs latest && runs before    # the new one runs, and the old one doesn't
docker tag zigdash-trial-trial:before zigdash-trial-trial:latest && trial up -d --no-deps --no-build trial && runs before    # it went back
trial build && trial up -d --no-deps --no-build trial && runs latest && runs before    # and the new one again
```

The live relay renews its certificate every two months, and tells only its own broker.
After that: `trial kill -s HUP mosquitto`, as the live one is told.

The commands: `box` makes the box and prints its login for the installer's file, `owner`
one for the owner's tile (both into a file, not onto the screen); `robot on` starts a
press every 10 minutes, and 50 a week more with the link frozen; `press`, `freeze` and
`frozen` by hand; `hand` notes what else we do ourselves (below); `report` says how it
stands, `report <time>` from then on; `data` is everything, for `compare.mjs`; `alerts`
and `seen`; `drop` takes the box away, with all that was noted of it.

## The owner's tile

In ZigDash as it is (tried with 3.16.2 on Android), a home of its own. The base topic
matters: ZigDash keeps a home only where it finds a device, and under `trial` it finds
one, `last`, which is the answer.

1. Settings, "Add a home", "Enter broker details (advanced)": TCP + SSL/TLS,
   `relay.zigdash.app`, port 8884, base topic `trial`, user and password as `owner` gave
   them. "Test & connect" says "Found 1 device"; then "Continue to dashboard".
2. "Add dashboard": a name is enough.
3. "Add tile", "Custom MQTT tile", "Button": command topic `trial/press`; under
   "Advanced" QoS 0, and Retain stays off.
4. "Add tile", "Custom MQTT tile", "Text Log": state topic `trial/last`. It shows
   `ok 0.2 s`, or why not: `offline`, `late`, `not_pressed`, `limit` (12 an hour, and
   the robot takes six or seven of them). A "Reading" doesn't: it only takes numbers.

The tile goes through the link too: while that is held, its press waits, and comes when
the link is free. The new home is the current one at first: Settings, "Homes" leads back
to the other. With the app from Google Play it counts as one more setup in our numbers.

## A witness, or none

**This trial has none** (the owner, 16 December). So all that is known of the contact is
what the Shelly tells, and its own count if it has one. What it doesn't know of itself, a
flash of the contact when the power comes back for instance, is looked for by hand: a
multimeter that beeps lies on the contact during the power cuts. It can miss a very short
one. So the gate itself is watched through some power cuts before it is trusted.

With a witness: two wires, a pin of a small computer to one side of the Shelly's contact,
its ground to the other, and nothing else on them. Its power comes from another plug than
the Shelly's and the router's: it has to see what their power cuts do. Its clock and the
server's set themselves over the internet; `compare.mjs` says how far apart they are.

```sh
crontab -e    # on the small computer: @reboot cd <its directory> && ./witness.sh GPIO17 >> contact.log 2>> witness.err
              # then restart it, touch the two wires together, and look: "closed" and "open" are the last lines of contact.log
node relay/trial/compare.mjs data.json contact.log    # data.json: what the command `data` says
```

## The first hour with the Shelly

Nothing is wired to its contact; a multimeter that beeps lies on it. On the newest
firmware that isn't a beta, the one for Matter. The box's file says `"sensor": "wired",
"locked": false`, so that the input is tried too. What its documentation doesn't say is
found out here, mostly by `probe.mjs`, which puts a small program of its own on the
Shelly for each question and takes it away again. **Our programs hold either way unless
it says otherwise.**

As long as it has never been on a Wi-Fi, its own network is open for a quarter of an
hour after it gets power, then it closes until the power was cut again.

1. `install.mjs`, then `check`: does it take every setting; the two programs' memory (they
   need about 14 to 17 KB, and up to 20.5 KB for a moment, of about 25 KB).
2. `probe.mjs … all`: which parts this model has, a count of its own, the switch for
   updating itself, and `enhanced_security`: true on one that left the factory with
   firmware 2.0 or later. That one speaks only HTTPS, and the installer goes along.
3. `probe.mjs … input`, **before anything else is tried with a wired sensor:** the wire
   touched quickly four times and more. Shelly's own "learning mode" may take that and
   close the contact unasked. Again with `"locked": true`, and within a minute after a
   start. If the contact moves in any of them: no wired sensor on any gate. And with the
   lock on, does the input still report.
4. `probe.mjs … contact`: how soon after its command the contact reads closed (**it must
   be well within half a second**); what is told first, the change or the answer; does
   `toggle_after` take 1 s; does `auto_off` open it whatever closed it, and also while a
   `toggle_after` of 5 s still runs. If not, a press that loses its `toggle_after` is
   opened by the program alone, after 3 s.
5. `probe.mjs … power`, the power cut five times: how many of the last stored values are
   lost (**more than a second's worth: no Bluetooth button**); does its own count go on;
   does `Math.random` begin with another number each time (if not, a closing's name needs
   one from the server); how long after its own start the programs start (the server takes
   20 s or less as normal).
6. On the trial's broker, `press`: do programs still get MQTT with `enable_rpc` off. **If
   not: stop, and think again.** In its log (`… logs mosquitto`) how the Shelly connects:
   its keep-alive (`k`) and whether it begins anew (`c1`); is `online` kept, and does the
   will come. Does a refused subscription cut the connection. After `freeze both 60`: is
   `zg/…/down/#` there once or twice (one that outlives a connection, and a second one:
   each message may come twice then, which the program takes).
7. The certificate: does the Shelly's own list accept our server, also right after a power
   cut, before it has the time. If not: `"ca": "user_ca.pem"` with the issuer's roots.
8. With the link held, the contact closed ten times by hand: does a status with a full
   list get through. After a quarter of an hour with the link: it hasn't restarted
   itself, so what one program emits (`Shelly.emitEvent`) reaches the other. **If it has:
   stop, and think again:** the guard would restart a healthy Shelly over and over. The
   first program stopped: started again.
9. A program that crashes it (functions nested too deep): is it switched off each time,
   and which one when the guard started it. **If the guard is switched off too: stop, and
   think again.**

With a button, or a Bluetooth sensor: `probe.mjs … button`: is a button event's value the
number 1 (object 58); is there nothing when the same packet is read with another key; can
the key be read without Shelly's cloud; does the number go on after a new battery.

## The week

With the box that goes to the gate: its kind, its sensor, its button, its firmware. If
the gate isn't known yet, with the most that one can have: `box <name> step wired button`,
the wire on its input closed. A gate with another box: a day on the desk with that one.

The robot runs, and once a day `report <time>` is read, the time being that when the week
began. On a desk nothing happens by itself. So it says NOT RIGHT for each closing that
isn't by a press of the app, for each outage of more than 15 minutes, each start of the
program and each alert. Except what we have noted as ours:

```sh
trial exec trial node trial.mjs hand now 30 the power cut five times
trial exec trial node trial.mjs hand 2026-12-21T14:05 10 the button, from 10 m    # afterwards; the time is UTC
```

A few minutes more than the thing itself takes, and not a day: what happens meanwhile is
only listed, and read by a person. With the link held or the power cut, until the Shelly
has told it: a closing that comes only as a number has no time but that of its coming. The
robot waits by itself as long as a note lasts, and leaves its turn out when the hour's 12
presses are used up, by the tile for instance: so its 98% says something about the link.

**The marks, all of them:**

- 98% of the robot's presses confirmed within 3 s.
- Each closing on the server's list belongs to a press, to the button or to one of our own
  tries by hand, and no press closed the contact twice. The Shelly's own count, if it has
  one, went up by as many, through the power cuts too.
- None later than 8.5 s after its ask, also in the 50 with the link frozen for 5 to 60
  s. None longer than 2.5 s.
- 10 power cuts of the Shelly and its router, 5 of them within two minutes: the
  multimeter on the contact doesn't beep, and both come back by themselves.
- The link held, the contact closed at the Shelly's own web page, and the power cut soon
  after it, five times: all five are on the list once the link is back.
- Every outage that we didn't cause ends by itself, within 15 minutes. The Shelly didn't
  start anew by itself, and its free memory doesn't get less from day to day (`report`).
- After a night with the router off it is back within the hour, both programs run, and
  the guard has restarted the Shelly about ten times.
- Each of the two programs stopped by hand: running again by itself, within a minute
  once the Shelly has run for ten, and the server tells of it.
- The first program made to crash the Shelly at each start, and started again by hand
  at once until the Safe Mode comes, or 30 times without it: how many it took is written
  down, the server tells of it, and a power cut ends it. Then left to the guard for two
  hours: no Safe Mode, and with the fault taken out it runs within the hour.

*With a button,* all of: 49 of 50 presses from 10 m close the contact within 2 s, in
three sittings; it opens with the router off; a new battery in it opens nothing; a
packet played into the program again (`Script.Eval`), one it had missed, a changed one
and one without encryption never close the contact, also after a restart and after a
power cut a second after the press; and a minute after `button off` a press of it does
nothing, also after a power cut with the router off, until a minute after `button on`.
*With a Bluetooth sensor:* 20 changes, each told within a minute.

And two numbers for later: the data in a month (`report`; counted since the last `robot
on`), and how much warmer the Shelly says it is than a thermometer beside it: where that
one would show 40 °C, the heat alert belongs (`HEAT` in `box.mjs`).
