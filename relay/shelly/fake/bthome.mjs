// BTHome packets, sealed and opened as bthome.io/encryption says (AES-CCM), and what carries them over the air.
import crypto from 'node:crypto';

/** The example of bthome.io/encryption: never a real button's. */
export const ADDR = '54:48:e6:8f:80:a5', KEY = '231d39c1d7cc1ab1aee224cd096db932';
const nonce = (addr, info, c) => Buffer.concat([Buffer.from(addr.replaceAll(':', ''), 'hex'), Buffer.from('d2fc', 'hex'), Buffer.from([info]), c]);

/** [plainHex] sealed as packet number [counter]. */
export function seal(plainHex, counter, { key = KEY, addr = ADDR, info = 0x41 } = {}) {
  const c = Buffer.alloc(4);
  c.writeUInt32LE(counter);
  const e = crypto.createCipheriv('aes-128-ccm', Buffer.from(key, 'hex'), nonce(addr, info, c), { authTagLength: 4 });
  return Buffer.concat([Buffer.from([info]), e.update(Buffer.from(plainHex, 'hex')), e.final(), c, e.getAuthTag()]);
}
const hex = (n) => (n & 255).toString(16).padStart(2, '0');
/** One packet of single press [id]; of its status (battery); of the sensor on the closed gate. */
export const single = (id, counter, o) => seal(`00${hex(id)}01643a01`, counter, o);
export const status = (id, counter, o) => seal(`00${hex(id)}0164`, counter, o);
export const door = (open, id, counter, o) => seal(`00${hex(id)}015505e803002d${open ? '01' : '00'}3f0000`, counter, o);

const OBJECTS = { // id: [bytes, type, name, how its value is told]
  0x00: [1, 1, 'packet id'], 0x01: [1, 1, 'battery'], 0x05: [3, 1, 'illuminance', (n) => n / 100], 0x2d: [1, 2, 'window', (n) => n === 1],
  0x3a: [1, 4, 'button'], 0x3f: [2, 1, 'rotation', (n) => ((n << 16) >> 16) / 10],
};
/** BTHome.parseData of the docs: the values, or null if it can't be opened or read. [numbers]: yes and no as 1 and 0 (the docs say
 * "number or boolean or string"). */
export function parse(data, addr, key, numbers = false) {
  let p = Buffer.from(data, 'latin1');
  if (p.length < 1) return null;
  if (p[0] & 1) {
    if (p.length < 9 || addr === undefined || key === undefined) return null;
    const c = p.subarray(-8, -4), o = crypto.createDecipheriv('aes-128-ccm', Buffer.from(key, 'hex'), nonce(addr, p[0], c), { authTagLength: 4 });
    o.setAuthTag(p.subarray(-4));
    try { p = Buffer.concat([o.update(p.subarray(1, -8)), o.final()]); } catch { return null; }
  } else p = p.subarray(1);
  const out = [];
  for (let i = 0; i < p.length;) {
    const objID = p[i++], [size, type, name, f] = OBJECTS[objID] ?? [];
    if (!size || i + size > p.length) return null;
    let val = f ? f(p.readUIntLE(i, size)) : p.readUIntLE(i, size);
    if (numbers && typeof val === 'boolean') val = +val;
    out.push({ type, objID, name, idx: out.filter((x) => x.objID === objID).length, val });
    i += size;
  }
  return out;
}
/** What is on the air: flags, the service data [data] (a Buffer), and a name. */
export const advert = (data, uuid = 'fcd2') => Buffer.concat([Buffer.from([2, 1, 6, data.length + 3, 0x16]), Buffer.from(uuid, 'hex').reverse(), data, Buffer.from([5, 9]), Buffer.from('SBBT')]).toString('latin1');
/** BLE.GAP.parseServiceData of the docs. */
export function serviceData(adv, uuid) {
  const b = Buffer.from(adv, 'latin1'), want = Buffer.from(uuid, 'hex').reverse();
  for (let i = 0; i < b.length;) {
    const len = b[i], part = b.subarray(i + 1, i + 1 + len);
    if (!len || part.length < len) return null;
    if (part[0] === 0x16 && part.subarray(1, 3).equals(want)) return part.subarray(3).toString('latin1');
    i += len + 1;
  }
  return null;
}
