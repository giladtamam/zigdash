# Seed package for an installed hub

Scripts an installer runs on an SMHUB so that the hub repairs itself after
a factory reset: the support tunnel, the passwords, key-only SSH, the
broker login and the Zigbee data come back with nobody touching it.

| File | Where it runs | What it does |
|---|---|---|
| `baseline.sh` | on the hub, as root | Takes the baseline copy of the Zigbee data folder into `/mnt/user/.factory-backup/zigdash-baseline.tar.xz` (a reset keeps that folder). |
| `build.sh` | on the hub, as root | Saves the hub's current password hashes and broker files, packs them with the tunnel program, its token and the SSH host keys into `zigdash-tunnel_<version>_<cpu>.ipk`, tries the package in an empty root, and places it in `/mnt/user/.factory-seed/`. |
| `repair.sh` | by the hub itself after a reset; or by hand | The package's install script. Five blocks, each on its own: tunnel, passwords (with a fix that makes the hub's `passwd` work) and key-only SSH, broker, Zigbee data, library path. |
| `cutoff.sh` | on the hub, as root; the customer's own line | Ends the installer's access for good: removes the tunnel, its token and program, the installer's key, the reset package and the saved copies, and lets SSH take the password again. Leaves the Zigbee data, its baseline, the passwords and the broker. |
| `zigdash-tunnel.openrc` | — | The tunnel's service file. |
| `bench.sh` | on the hub, sent there by `../prepare-hub.sh` for each call | The hub's side of the one-command bench preparation: the program, token and key into place, the passwords set (and put back by the hub itself unless confirmed), the broker and device checks, and what `prepare-hub.sh check` reads. Not part of the reset package. |

## Order on a new hub

`../prepare-hub.sh new <hub address>` does these steps from the installer's
computer, checks each one and stops at the first that fails. By hand they
are:

1. Tunnel program in `/opt/bin/cloudflared`, token in
   `/opt/zigdash-tunnel/token`, the installer's public key in
   `/mnt/misc/factory/authorized_keys`.
2. Passwords changed, broker given a login, relay paired, clock right.
3. `sh baseline.sh`
4. `sh build.sh <sha256 of the tunnel program>`
5. Sign in with the key in a second session, then `sh repair.sh` (turns
   key-only SSH on and registers the tunnel's service).

Run `build.sh` again after anything in the package changes (token,
program, a password, the broker login), and `baseline.sh` again after
re-pairing or a change of the broker login. Write the lines both print
into the customer file.

The package is never installed or removed with `opkg` on a running hub.

## What `repair.sh` does by hand

Run without arguments it leaves the passwords and the broker alone: on a
running hub the live files are the current ones, and the saved copies may
be older. `repair.sh configure` is what the hub runs after a reset, and
does everything.

It writes one line per block to `/mnt/misc/factory/resets.log`.

`repair.sh libpath` runs the library-path block alone: a stock hub
cannot start Zigbee2MQTT without it, and pairing comes before the full
run. Any other word is refused, so a typing slip never turns key-only
SSH on.

## When Zigbee2MQTT has formed a new network

Its log says "Forming from config" and the devices are gone. As root:

    sh /opt/zigdash-tunnel/repair.sh recover

It stops Zigbee2MQTT, sets the data folder aside
(`data.before-recover.*`), puts the Home's data back the way the data
block does, raises the frame counter in the coordinator backup and starts
Zigbee2MQTT, whose log must then say "Forming from backup". A device
drops every frame whose counter is not above the last one it heard, so
the counter is raised by 1,000,000 for each day (or part of one) since
the copy was made; `repair.sh recover <n>` raises it by `n` instead (for
a hub whose clock is wrong). It refuses, and puts the folder back, when
the copy has no counter or the counter would pass 4,000,000,000.

When the gate answers: delete the folder set aside, then `baseline.sh`
again, so the next baseline starts from the raised counter.

## Tests

    sh test/docker.sh

Runs `test/run.sh` in a BusyBox container against a made-up hub. The
tests cover `repair.sh` and `baseline.sh` fully and `build.sh` with a
stand-in for `opkg`. `bench.sh` is tested there too, with BusyBox's own
`mkpasswd`. `../test/prepare.sh` and `../test/hub.sh` test
`prepare-hub.sh` against a stand-in Cloudflare account and a made-up hub. What only a real hub can show (the hub's own `opkg`
and `ar`, a real reset, sshd and the broker taking the restored files) is
checked on the installer's bench hub before any customer's.
