// Function node "ingest config". In: retained zigdash/alerts/config (v1) and
// zigdash/alerts/rules (v2: co and limit). Keeps independent indexes and memory
// maps so startup arrival order never clobbers restored state. An empty config
// payload (ZigDash turned alerts off) stops all alerts.
const raw = msg.payload;
const isRules = msg.topic === 'zigdash/alerts/rules';
const empty = raw === undefined || raw === null ||
    (typeof raw === 'string' && raw.trim() === '') ||
    (Buffer.isBuffer(raw) && raw.length === 0);

const stateOut = (mem, mem2) => ({
    topic: 'zigdash/alerts/state', retain: true,
    payload: JSON.stringify({ mem, mem2, dead: flow.get('dead') || {} }),
});

if (empty) {
    if (isRules) {
        flow.set('v2', null);
        flow.set('index2', Object.create(null));
        const mem2 = flow.get('mem2') || {};
        if (Object.keys(mem2).length) {
            flow.set('mem2', {});
            return stateOut(flow.get('mem') || {}, {});
        }
        return null;
    }
    flow.set('cfg', null);
    flow.set('index', Object.create(null));
    return null;
}

let parsed;
try {
    parsed = (typeof raw === 'object' && !Buffer.isBuffer(raw)) ? raw : JSON.parse(raw.toString());
} catch (e) {
    node.warn('alerts: bad ' + (isRules ? 'rules ' : 'config ') + e);
    return null;
}
if (!parsed || typeof parsed !== 'object') {
    node.warn('alerts: bad ' + (isRules ? 'rules' : 'config') + ' payload');
    return null;
}

if (isRules) {
    const index2 = Object.create(null);
    const validKeys = new Set();
    for (const a of Array.isArray(parsed.alerts) ? parsed.alerts : []) {
        if (!a || typeof a !== 'object' || a.enabled === false) continue;
        if (typeof a.id !== 'string' || !a.id) {
            node.warn('alerts: skipped v2 rule without id');
            continue;
        }
        if (!Array.isArray(a.devices) || !a.devices.length) {
            node.warn('alerts: skipped v2 rule without devices: ' + a.id);
            continue;
        }
        if (a.kind === 'co') {
            for (const d of a.devices) {
                if (!d || typeof d.topic !== 'string' || !d.topic) continue;
                (index2[d.topic] = index2[d.topic] || []).push({
                    id: a.id, kind: 'co', ieee: d.ieee, name: d.name,
                });
                validKeys.add(a.id + '\0' + d.topic);
            }
        } else if (a.kind === 'limit') {
            if (typeof a.property !== 'string' || !a.property ||
                (a.direction !== 'above' && a.direction !== 'below') ||
                typeof a.limit !== 'number' || !Number.isFinite(a.limit)) {
                node.warn('alerts: skipped malformed limit rule ' + a.id);
                continue;
            }
            for (const d of a.devices) {
                if (!d || typeof d.topic !== 'string' || !d.topic) continue;
                (index2[d.topic] = index2[d.topic] || []).push({
                    id: a.id, kind: 'limit',
                    property: a.property,
                    reading: typeof a.reading === 'string' ? a.reading : '',
                    direction: a.direction,
                    limit: a.limit,
                    unit: typeof a.unit === 'string' ? a.unit : '',
                    ieee: d.ieee, name: d.name,
                });
                validKeys.add(a.id + '\0' + d.topic);
            }
        } else {
            node.warn('alerts: unknown v2 kind ' + a.kind);
        }
    }
    flow.set('v2', parsed);
    flow.set('index2', index2);
    // Forget only v2 entries that are no longer watched; never touch v1 mem.
    const mem2 = flow.get('mem2') || {};
    let changed = false;
    for (const k of Object.keys(mem2)) if (!validKeys.has(k)) { delete mem2[k]; changed = true; }
    if (changed) {
        flow.set('mem2', mem2);
        return stateOut(flow.get('mem') || {}, mem2);
    }
    return null;
}

const cfg = parsed;
const index = Object.create(null);
for (const a of Array.isArray(cfg.alerts) ? cfg.alerts : []) {
    if (!a || typeof a !== 'object' || a.enabled === false) continue;
    for (const d of Array.isArray(a.devices) ? a.devices : []) {
        if (!d || !d.topic) continue;
        (index[d.topic] = index[d.topic] || []).push({
            id: a.id, kind: a.kind, from: a.from, to: a.to,
            threshold: a.threshold === undefined ? 20 : a.threshold,
            ieee: d.ieee, name: d.name,
        });
    }
}
flow.set('cfg', cfg);
flow.set('index', index);
flow.set('jwts', {}); // a new config may carry new keys
// Forget v1 devices that are no longer watched; never touch v2 mem2.
const mem = flow.get('mem') || {};
let changed = false;
for (const t of Object.keys(mem)) if (!index[t]) { delete mem[t]; changed = true; }
if (changed) {
    flow.set('mem', mem);
    return stateOut(mem, flow.get('mem2') || {});
}
return null;
