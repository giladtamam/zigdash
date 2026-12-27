# Converters for devices Zigbee2MQTT doesn't know

A Tuya device that Zigbee2MQTT shows as unsupported talks in numbered
datapoints. A converter here tells Zigbee2MQTT which datapoint is which light,
shutter or sensor, so the device shows up in ZigDash like any other. Each one
is an [external converter](https://www.zigbee2mqtt.io/advanced/more/external_converters.html):
one `.mjs` file, saved on a hub from Zigbee2MQTT's own page (Settings, Dev
console, External converters).

| File | Device |
| --- | --- |
| `nisko_panel.mjs` | Nisko glass panel, 4 lights and a shutter (`TS0601`, `_TZE200_mwtzi5dh`) |

## Adding one

1. Learn the datapoints: pair the device, press each button and read what it
   reports, or read the list from the Tuya developer platform. Write down the
   number, the type (bool, enum, value) and what it does.
2. `<name>.mjs`: the converter, one object as its default export, with a
   `fingerprint` (model ID and manufacturer name) and its datapoints in
   `meta.tuyaDatapoints`, each with a key, and `tuyaBase` as its only
   `extend`. Start from the one here that is nearest. Any other way in or out
   for a datapoint (`tuya.modernExtend.dpOnOff` and the like, its own
   `fromZigbee` or `toZigbee`, a datapoint with no key) can't be checked yet
   and fails.
3. `<name>.cases.json`: the proof.
   - `device`: the model ID and manufacturer name the device reports.
   - `model`: the converter's `model`, so the test knows Zigbee2MQTT picked it.
   - `set`: for each command, the datapoints that must go to the device, as
     `[dp, type, bytes...]` (type 1 is a bool, 2 a number in four bytes, 4 an
     enum), and the state Zigbee2MQTT must publish after it.
   - `refuse`: commands that must send nothing and leave an error in the log.
   - `report`: for each datapoint the device sends, the state that must be
     published.
   - `readOnly`: the datapoints the device only reports (a sensor's), by
     number. They need no `set` case.
   Every datapoint the converter names needs a `report` case, and a `set` case
   unless it is in `readOnly`. The check counts datapoints, not values: write
   a case for every value yourself (open, stop and close, not open alone).
4. Add the row to the table above.

## The check

```bash
hub/test/z2m/converters.sh           # Zigbee2MQTT 2.13.0 (the hubs) and 2.14.4
hub/test/z2m/converters.sh 2.13.0    # one version
```

It runs `hub/test/z2m/converters.test.ts` inside the real Zigbee2MQTT on its
own test mocks: the radio and the broker are fake, the controller and
zigbee-herdsman-converters are the real ones. A converter with no cases file
fails, and so does a datapoint with no case, a `set` case that names no
datapoint and a `report` case that names no state. So does a converter that
takes the same model ID from another maker, a datapoint that is in no expose
(the app would have no tile) or is settable there and `readOnly` in the cases,
a case about something the converter doesn't expose, a converter written
another way than step 2 says, and any other file in this folder. Every case starts from an
empty state, so none passes on what another left. CI runs it as the job
`converters`. The script stops if a Zigbee2MQTT tag no longer stands on the
commit written in it.

It was broken on purpose (2026-12-27): light 1 on the wrong datapoint failed
both its commands and its report; a datapoint with its cases deleted, a
converter that does nothing with empty cases, a report case that could only
pass on an earlier case's state, a converter for every `TS0601`, one with no
exposes, a light moved to a `dpOnOff` extend with its cases deleted, a second
`dpOnOff` or `fromZigbee` onto a light that is already there, a datapoint with
no key, and a stray file all failed too.

Each converter is loaded alone. Two converters for the same device would both
pass: keep one per device.

## What only the real device can show

The mock answers nothing by itself, and `configure` is never run. Whether the device needs a wake-up before
it reports, what it does after a power cut, and which button on the wall is
which light are checked on a hub, by the owner. Installing a converter on a hub
is never part of a factory task.
