// Function node "watch devices". In: every message under the Home's
// Zigbee2MQTT base topic. Out 1: alert events to send. Out 2: retained
// state and recent-alerts publishes. Fires on changes, never on values:
// Zigbee2MQTT republishes a device's whole state whenever anything asks.
const index = flow.get('index') || {};
const index2 = flow.get('index2') || {};
const cfg = flow.get('cfg');
const topic = msg.topic;
if (!cfg || topic.endsWith('/set') || topic.endsWith('/get') || topic.includes('/bridge/')) return null;
const hits1 = index[topic];
const hits2 = index2[topic];
if (!hits1 && !hits2) return null;
let state;
try {
    const raw = msg.payload;
    state = (typeof raw === 'object' && !Buffer.isBuffer(raw)) ? raw : JSON.parse(raw.toString());
} catch (e) { return null; }
if (!state || typeof state !== 'object') return null;

const now = new Date();
const nowMs = now.getTime();
const events = [];
let changed = false;
const event = (h, kind, cleared, value, extra) => ({
    v: 1, kind, connection: cfg.connection || null, device: h.ieee, name: h.name, home: cfg.home, cleared,
    value: value === undefined ? null : value,
    ...(extra || {}),
    at: now.toISOString(),
});

const mem = flow.get('mem') || {};
if (hits1) {
    const fresh = !mem[topic]; // first sight since the flow (re)started with no memory
    const m = mem[topic] || (mem[topic] = {});
    const hhmm = now.toLocaleTimeString('en-GB', { timeZone: cfg.timeZone || 'UTC', hour12: false }).slice(0, 5);
    const within = (from, to) => {
        if (!from || !to) return true;
        return from <= to ? (hhmm >= from && hhmm < to) : (hhmm >= from || hhmm < to);
    };
    for (const h of hits1) {
        switch (h.kind) {
            case 'leak':
            case 'smoke': {
                const v = h.kind === 'leak' ? state.water_leak : state.smoke;
                if (typeof v !== 'boolean') break;
                const was = m[h.kind];
                if (was === undefined ? (fresh && v) : v !== was) events.push(event(h, h.kind, !v));
                if (was !== v) { m[h.kind] = v; changed = true; }
                break;
            }
            case 'opened': {
                const v = state.contact;
                if (typeof v !== 'boolean') break;
                // contact: true = closed. An opening is closed -> open.
                if (m.contact === true && v === false && within(h.from, h.to)) events.push(event(h, 'opened', false));
                if (m.contact !== v) { m.contact = v; changed = true; }
                break;
            }
            case 'battery': {
                const level = typeof state.battery === 'number' ? state.battery : undefined;
                const flag = state.battery_low;
                if (level === undefined && typeof flag !== 'boolean') break;
                const low = flag === true || (level !== undefined && level <= h.threshold);
                const was = m.batteryLow;
                if (low && (was === false || (was === undefined && fresh))) events.push(event(h, 'battery', false, level));
                if (was !== low) { m.batteryLow = low; changed = true; }
                break;
            }
        }
    }
    if (fresh) changed = true;
    flow.set('mem', mem);
}

const mem2 = flow.get('mem2') || {};
if (hits2) {
    const EPS = 1e-9;
    const LIMIT_COOLDOWN_MS = 5 * 60 * 1000;
    const deadband = (prop, limit, unit) => {
        if (prop === 'temperature') return unit === '°F' || unit === 'F' ? 1 : 0.5;
        if (prop === 'humidity' || prop === 'soil_moisture') return 2;
        const abs = Math.abs(limit);
        const minStep = abs < 1 ? 0.01 : abs < 10 ? 0.1 : 1;
        return Math.max(abs * 0.05, minStep);
    };
    for (const h of hits2) {
        const key = h.id + '\0' + topic;
        if (h.kind === 'co') {
            const v = state.carbon_monoxide;
            if (typeof v !== 'boolean') continue;
            const ppm = typeof state.co === 'number' && Number.isFinite(state.co) ? state.co : null;
            const prev = mem2[key];
            if (prev === undefined) {
                if (v) events.push(event(h, 'co', false, ppm));
                mem2[key] = { active: v };
                changed = true;
            } else if (v !== prev.active) {
                events.push(event(h, 'co', !v, ppm));
                mem2[key] = { active: v };
                changed = true;
            }
        } else if (h.kind === 'limit') {
            if (!Object.prototype.hasOwnProperty.call(state, h.property)) continue;
            const v = state[h.property];
            if (typeof v !== 'number' || !Number.isFinite(v)) continue;
            const sig = h.property + '|' + h.direction + '|' + h.limit;
            let m2 = mem2[key];
            if (m2 && m2.sig !== sig) m2 = undefined;
            const exceeded = h.direction === 'above' ? v > h.limit : v < h.limit;
            const extra = {
                property: h.property,
                reading: h.reading || h.property,
                direction: h.direction,
                limit: h.limit,
                unit: h.unit || '',
            };
            if (m2 === undefined) {
                if (exceeded) {
                    events.push(event(h, 'limit', false, v, extra));
                    mem2[key] = { active: true, sig, lastAt: nowMs };
                } else {
                    mem2[key] = { active: false, sig };
                }
                changed = true;
            } else if (!m2.active && exceeded) {
                const cooling = typeof m2.lastAt === 'number' && nowMs >= m2.lastAt && nowMs - m2.lastAt < LIMIT_COOLDOWN_MS;
                if (!cooling) {
                    events.push(event(h, 'limit', false, v, extra));
                    m2.active = true;
                    m2.lastAt = nowMs;
                    changed = true;
                }
            } else if (m2.active) {
                const band = deadband(h.property, h.limit, h.unit);
                let isReset;
                if (h.direction === 'above') {
                    let resetAt = h.limit - band;
                    if (h.limit >= 0 && h.property !== 'temperature' && resetAt < 0) resetAt = 0;
                    isReset = v <= resetAt + EPS;
                } else {
                    isReset = v >= (h.limit + band) - EPS;
                }
                if (isReset) {
                    m2.active = false;
                    changed = true;
                }
            }
        }
    }
    flow.set('mem2', mem2);
}

const out2 = [];
if (changed) {
    out2.push({ topic: 'zigdash/alerts/state', retain: true,
                payload: JSON.stringify({ mem, mem2, dead: flow.get('dead') || {} }) });
}
if (events.length) {
    const recent = [...events.slice().reverse(), ...(flow.get('recent') || [])].slice(0, 20);
    flow.set('recent', recent);
    out2.push({ topic: 'zigdash/alerts/recent', retain: true, payload: JSON.stringify(recent) });
}
return [events.map(e => ({ payload: e })), out2];
