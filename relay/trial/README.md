# The trial on the desk of a gate with no hub

A Shelly on the desk, nothing wired to a gate, on the mobile connection it will have
at the gate. A robot presses it for a week, the link is frozen on purpose, the power
is cut, and a witness that knows nothing of the Shelly writes down what its contact
really did. What it is all about is in `../shelly/README.md`.

| Part | What it does |
|---|---|
| `trial.mjs` | the server's part as it is (`../verifier/box.mjs`, `boxlink.mjs`), the robot, the report, a few commands |
| `link.mjs` | stands in front of the trial's broker: counts the bytes, and holds them back on command, as a mobile connection does that has frozen |
| `witness.sh` | on a small computer with pins: writes down each time the contact closes and opens |
| `compare.mjs` | holds the witness against the server's list, and both against the marks |
| `docker-compose.yml`, `mosquitto.conf`, `Dockerfile` | a broker of its own beside the live one: same version, same settings, another port, other logins |
| `rehearse.mjs` | all of it on this computer with a simulated Shelly, in real time: `node relay/trial/rehearse.mjs 2` (about ten minutes; needs mosquitto and openssl) |

## On the server

Its own directory, project, network and port. **Never** a `docker compose` command in
the live relay's directory for this, and never `--remove-orphans`: the live broker
holds every hub. First look which ports are taken and what the firewall lets through.

```sh
rsync -a --relative ./verifier/package.json ./verifier/box.mjs ./verifier/boxlink.mjs ./trial <host>:/opt/zigdash-trial/   # from relay/
# there, in /opt/zigdash-trial/trial:
#   .env (mode 600): ADMIN_PASSWORD=…, CERTS=<the live relay's certificate directory, only read>, PORT=8884
#   mkdir -p broker-data trial-data, then the broker's admin (dynsec init) into broker-data/dynsec.json
#   broker-data for the broker's user (uid 1883), trial-data for node (uid 1000)
docker compose -p zigdash-trial -f /opt/zigdash-trial/trial/docker-compose.yml up -d --build
docker compose -p zigdash-trial -f /opt/zigdash-trial/trial/docker-compose.yml exec trial node trial.mjs          # which commands there are
```

Taken away again: the same with `down`, then the directory, then the firewall's rule.

The commands: `box` makes the box and says what its file for the installer needs;
`robot on` starts a press every 10 minutes, and 50 a week more with the link frozen;
`press`, `freeze` and `frozen` by hand; `report` says how it stands; `data` is
everything, for `compare.mjs`; `alerts` and `seen`.

## The witness

Two wires: a pin of the small computer to one side of the Shelly's contact, its ground
to the other. Nothing else is on them. Its clock and the server's set themselves over
the internet; `compare.mjs` says how far apart they are.

```sh
crontab -e    # on the small computer: @reboot cd <its directory> && ./witness.sh GPIO17 >> contact.log 2>> witness.err
              # then restart it, touch the two wires together, and look: "closed" and "open" are the last lines of contact.log
node relay/trial/compare.mjs data.json contact.log    # data.json: what the command `data` says
```

## The first hour with the Shelly

Nothing is wired but the witness. On the newest firmware that isn't a beta, the one
for Matter. What its documentation doesn't say is found out here. The programs hold
either way unless it says otherwise:

1. **The sensor's input, first:** `detached`, with nothing wired, the wire touched
   quickly four times and more. Shelly's own "learning mode" may take that and close
   the contact unasked. If it does: no wired sensor on any gate, and the input stays
   off and locked.
2. `install.mjs`, then `check`: does it take every setting; which of the parts does
   this model have; the two programs' memory (at rest and at most; they need about 14
   to 17 KB, and up to 20.5 KB for a moment, of about 25 KB).
3. Do programs still get MQTT with `enable_rpc` off. If not: stop, and think again.
4. `online`: is it `zg/<id>/online`, is it kept, does the will come; how often the
   Shelly lets the broker know that it's there (its keep-alive); does it start a clean
   session; does a refused subscription cut the connection; does a second subscription
   to the same topic add, replace or fail; does one outlive a new connection.
5. The certificate: does its own list accept our server, also right after a power cut,
   before the Shelly has the time.
6. How soon after its command the contact reads closed (it must be well within half a
   second); does `toggle_after` take 1 s; does `auto_off` open it whatever closed it.
7. What is told of a change first: the change or the command's answer.
8. Stored values: a number stored and sent ten times a second, the power cut, five
   times: how many of the last ones are lost. The same with a restart.
9. Its own count of closings: is there one, does it go up at once, does it last through
   a power cut.
10. A program that crashes it (functions nested too deep): is it switched off each time,
    which one when the guard started it; after how many comes the Safe Mode.
11. `Math.random` after two starts: other numbers?
12. How long after its own start the programs start (the server takes 20 s or less as
    normal).
13. Is there a switch for updating itself, and where.

With a button or a Bluetooth sensor: is a button event's value the number 1; what
`BTHome.parseData` gives for a changed packet and for another key; can the key be read
without Shelly's cloud; does the number go on after a new battery.

## The week

**The marks, all of them:** 98% of the robot's presses confirmed within 3 s. Each
closing that the witness saw is on the server's list and the other way round, and no
press closed the contact twice. None later than 8.5 s after its ask, also in the 50
with the link frozen. None longer than 2.5 s. 10 power cuts of the Shelly and its
router, 5 of them within two minutes: no closing, and both come back by themselves.
Every outage that we didn't cause ends by itself within 15 minutes. After a night with
the router off it is back within the hour.

By hand, at the Shelly's own web page: the contact closed while the link is held, and
the power cut soon after it, five times: all five are on the list once the link is back.
Each of the two programs stopped: running again by itself, within a minute once the
Shelly has run for ten, and the server tells of it.
