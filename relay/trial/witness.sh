#!/bin/sh
# The witness: writes down each time the Shelly's contact closes and opens, with the time to the microsecond. It knows nothing of the
# Shelly: a small computer with pins, its pin on one side of the contact and its ground (GND) on the other. Nothing else is on these
# two wires. For the gpiomon of libgpiod 2 (Debian 13, Ubuntu 24.10 and later: the package is called gpiod).
#
#   ./witness.sh GPIO17 >> contact.log
#
# Each line: the seconds since 1970, and "closed" or "open"; "start" when it begins. It goes on after a power cut when cron starts it
# (README.md): into the same file.
set -eu
pin=${1:?which pin? for example GPIO17, which is pin 11, with the ground next to it on pin 9}
gpiomon --version | head -n 1 | grep -Eq ' v?2\.' || { echo "this needs gpiomon of libgpiod 2; here is: $(gpiomon --version | head -n 1)" >&2; exit 1; }
echo "$(date +%s.%N) start"
# The pin is pulled up inside the computer, so a closed contact takes it down.
stdbuf -oL gpiomon --bias pull-up --edges both --event-clock realtime --format '%S %E' "$pin" | stdbuf -oL sed -e 's/falling$/closed/' -e 's/rising$/open/'
