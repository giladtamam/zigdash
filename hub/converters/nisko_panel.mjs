// Nisko glass panel: 4 lights + shutter (Tuya TS0601 _TZE200_mwtzi5dh).
// Datapoints learned by pressing each button, 2026-12-25. Its other datapoints
// (3, 7, 8, 102) are left out: what they do is not known.
import * as exposes from 'zigbee-herdsman-converters/lib/exposes';
import * as tuya from 'zigbee-herdsman-converters/lib/tuya';

const e = exposes.presets;
const ea = exposes.access;

// The panel takes ON and OFF only, so "toggle" is not offered to apps.
const light = (endpoint) => {
  const s = e.switch().setAccess('state', ea.STATE_SET).withEndpoint(endpoint);
  for (const f of s.features) delete f.value_toggle;
  return s;
};

export default {
  fingerprint: [{ modelID: 'TS0601', manufacturerName: '_TZE200_mwtzi5dh' }],
  model: 'NISKO-4L-SHUTTER',
  vendor: 'Nisko',
  description: 'Glass panel: 4 lights and a shutter',
  extend: [tuya.modernExtend.tuyaBase({ dp: true, queryOnConfigure: true })],
  exposes: [
    e.cover(),
    light('l1'), light('l2'), light('l3'), light('l4'),
  ],
  endpoint: () => ({ l1: 1, l2: 1, l3: 1, l4: 1 }),
  meta: {
    multiEndpoint: true,
    tuyaDatapoints: [
      [1, 'state', tuya.valueConverterBasic.lookup({ OPEN: tuya.enum(0), STOP: tuya.enum(1), CLOSE: tuya.enum(2) })],
      [107, 'state_l1', tuya.valueConverter.onOff],
      [101, 'state_l2', tuya.valueConverter.onOff],
      [108, 'state_l3', tuya.valueConverter.onOff],
      [103, 'state_l4', tuya.valueConverter.onOff],
    ],
  },
};
