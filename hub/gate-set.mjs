// What a hub is told at an installation, and takes only at home: that people may open its gates through our server (People, with
// the server's public key), whether a gate tells the server when it opens and closes, and that it closes by itself (hub/src/people.js:
// {servicePub}, {tell}, {autoClose}). Such a message is sealed with the Home's own key. Our server never has it, on purpose:
// whoever took the server over could turn none of them on. So the message is made here, on the hub, where the key is; it
// leaves sealed, says nothing by itself, and is good for five minutes, once. Nothing here changes a file, or what ZigDash set.
//
//   node gate-set.mjs <Zigbee2MQTT's data folder> --people <the server's public key> | --people off
//   node gate-set.mjs <Zigbee2MQTT's data folder> <the gate's key> [--tell on|off] [--closes on|off]
//     each | mosquitto_pub -h localhost -u <user> -P <password> -t zigdash/people/set -s
//   node gate-set.mjs <Zigbee2MQTT's data folder> --engine        the hub's own public key, for `operators engine` on the server
//   mosquitto_sub -h localhost -u <user> -P <password> -t zigdash/people/state -C 1      what is set now: on, tells, autoClose
//
// --people <key>: from `operators install` on the server, on a hub where People is off; where it is on, its owner turned it on, and
// another key would end it for them, so it is refused.
// The gate's key is its relay's address (0x…). It has to be set up on the hub first, with its sensor, and People on: a
// gate that is set up again has to be told again, and so has a hub that went back to an Engine before 3.22.0 meanwhile. A gate with no sensor needs neither of the two.
//
// --closes on: only after it was seen to close by itself, left open and untouched. A step-by-step gate with a sensor is opened by
// people only with this: they can open it and never close it, so without it one that was opened from away would stay open.
//
// --tell on also has the hub tell when the gate's relay or sensor stopped answering. Zigbee2MQTT knows that only with its
// availability on, and it comes with it off: this says so. To turn it on, then start Zigbee2MQTT again:
//   mosquitto_pub -h localhost -u <user> -P <password> -t zigbee2mqtt/bridge/request/options -m '{"options":{"availability":{"enabled":true}}}'
//   mosquitto_pub -h localhost -u <user> -P <password> -t zigbee2mqtt/bridge/request/restart -m ''
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const USAGE = 'node gate-set.mjs <Zigbee2MQTT\'s data folder>, and one of: --people <key>|off; --engine; <the gate\'s key> and --tell on|off, --closes on|off or both';
const PUB_RE = /^[A-Za-z0-9_-]{43}$/;

/** The message [body] for zigdash/people/set, sealed with the Home's [key] as hub/src/engine.js's seal does. */
export function message(key, body, now = Date.now()) {
  const iv = crypto.randomBytes(12), c = crypto.createCipheriv('aes-256-gcm', key, iv);
  return Buffer.concat([iv, c.update(JSON.stringify({ ...body, at: now, dir: 'c' })), c.final(), c.getAuthTag()]).toString('base64');
}

/** Whether Zigbee2MQTT's settings in [folder] have its availability on. null: they can't be read. */
export function isAvailabilityOn(folder) {
  let text;
  try { text = fs.readFileSync(path.join(folder, 'configuration.yaml'), 'utf8'); } catch { return null; }
  return /^availability:[^\n]*\n(?:[ \t]+[^\n]*\n)*?[ \t]+enabled: *true\b/m.test(text);
}

export function main(argv) {
  const words = [], said = {};
  for (let i = 0; i < argv.length; i++) {
    const what = /^--(people|engine|tell|closes)$/.exec(argv[i])?.[1];
    if (what === undefined) words.push(argv[i]); else said[what] = what === 'engine' ? 'on' : argv[++i];
  }
  const [folder, gate] = words, { people, engine, tell, closes } = said, isSet = (x) => x === undefined || x === 'on' || x === 'off';
  const isGate = 'tell' in said || 'closes' in said;
  if (!folder || words.some((w) => !w || w.startsWith('-')) || words.length !== (isGate ? 2 : 1) || ('people' in said) + ('engine' in said) + isGate !== 1 ||
    !isSet(tell) || !isSet(closes) || ('tell' in said && !tell) || ('closes' in said && !closes) || ('people' in said && people !== 'off' && !PUB_RE.test(people ?? ''))) throw new Error(USAGE);
  const read = (name) => { try { return JSON.parse(fs.readFileSync(path.join(folder, name), 'utf8')); } catch { return null; } };
  const kept = read('zigdash-people.json');
  if (engine) {
    const pub = read('zigdash-people-key.json')?.pub;
    if (kept?.on !== true || !PUB_RE.test(pub ?? '')) throw new Error('People is off on this hub: turn it on first');
    return pub;
  }
  const key = Buffer.from(String(read('zigdash-remote.json')?.key ?? ''), 'base64');
  if (key.length !== 32) throw new Error('no Home key in that folder: is Remote control on at this hub?');
  if (people === 'off') return message(key, { off: true });
  if (people) {
    if (kept?.on === true && kept.servicePub !== people) throw new Error('People is on here already, with another key: its owner turned it on');
    return message(key, { servicePub: people });
  }
  return message(key, { ...(tell && { tell: { gate, on: tell === 'on' } }), ...(closes && { autoClose: { gate, on: closes === 'on' } }) });
}

if (import.meta.url === `file://${process.argv[1]}`) {
  try {
    const argv = process.argv.slice(2);
    process.stdout.write(main(argv));
    const folder = argv.find((word, i) => !word.startsWith('-') && !argv[i - 1]?.startsWith('-'));
    if (argv[argv.indexOf('--tell') + 1] === 'on' && isAvailabilityOn(folder) === false) {
      console.error('Zigbee2MQTT\'s availability is off here: a relay or a sensor that stops answering won\'t be told. How to turn it on is at the top of this file.');
    }
  } catch (e) { console.error(e.message); process.exit(1); }
}
