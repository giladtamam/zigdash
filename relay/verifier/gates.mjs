// ZigGate people: which gates a person's phone may open, and whether one is
// open. Reads the Engine's pong and state answers through svc.mjs (their
// format is hub/src/people.js's header); the person and their Homes are
// people.mjs's.
//
// Routes (server.mjs mounts them under /v1/people/), signed by the person's
// device key, approved phones only, but /home takes a pending one too (401
// {error: <reason>} for a refused signature, a revoked phone, or a pending one
// on /state); a Home counts only when the phone is approved for it:
//   GET /v1/people/home   -> {homes: [{home, name?, role, gates: [{key, name}]}]}: every Home the person
//                            belongs to, with only the gates People may take (`people` true in its
//                            last pong, refreshed by a ping when over 60 s old); a Home with no pong
//                            to be had (hub away, People off) is {home, role, gates: [], offline: true};
//                            a plus Home whose plan ended {home, role, gates: [], plan_ended: true} instead;
//                            one the phone waits on its owner's approval for {home, role, gates: [], pending: true};
//                            a phone approved for none gets {homes: [], pending: <count>}, no ids or roles;
//                            name is the owner's for the Home (invites.mjs), absent when they set none,
//                            and on a pending Home (a swapped SIM learns no more than its id)
//   GET /v1/people/state?home=…&gate=…
//                         -> {state: "open"|"closed"|"unknown"|"unavailable"}: unavailable when the
//                            Engine's budget is spent or the Home is offline; 400 home or gate
//                            missing, 403 not a member, pending (the phone not approved for the Home)
//                            or not a gate for People, 429 {retry_after}
//                            more than one ask in 10 s by the person (every ask in a Home of theirs
//                            counts, refused or not)
// The state route is the only thing that asks an Engine for a gate's state:
// the phone calls it while the person has the app or a link page open, and
// the verifier never asks on its own (the Engine counts every answer).

import { readBody } from './people.mjs';

export const PONG_FRESH_MS = 60000; // an older pong is refreshed by a ping
export const STATE_GAP_MS = 10000; // one state ask per person this often
const HOME_RE = /^[0-9a-f]{16}$/;
const STATES = new Set(['open', 'closed', 'unknown']);

/**
 * The gate routes on [people] (createPeople's) and [svc] (createSvc's).
 * [now] is the clock, the one svc's lastPong is kept in.
 */
export function createGates(people, svc, { now = Date.now, planEnded = () => false } = {}) {
  const asked = new Map(); // person -> when they last asked for a state

  /** The Home's gates from a pong at most 60 s old (pinging for one if needed), or null when none can be had. */
  async function gatesOf(home) {
    if (!svc.isOn(home)) return null;
    const last = svc.lastPong(home);
    if (last && now() - last.at <= PONG_FRESH_MS) return last.gates;
    try { return (await svc.ping(home)).gates; } catch { return null; }
  }
  /** Only the gates People may take, as {key, name}. */
  const forPeople = (gates) => gates
    .filter((g) => g && typeof g === 'object' && g.people === true && typeof g.key === 'string')
    .map((g) => ({ key: g.key, name: typeof g.name === 'string' ? g.name : null }));

  /** The Engine's state answer as the phone gets it. */
  async function stateOf(home, gate) {
    let b;
    try { b = await svc.stateOf(home, gate); } catch { return { state: 'unavailable' }; }
    if (b.unknownGate) return null;
    if (!b.unavailable && STATES.has(b.state)) return { state: b.state };
    return { state: 'unavailable' };
  }

  return {
    /** The /v1/people/ gate routes. [send] is server.mjs's. False when the request isn't for one of them. */
    async handle(req, res, { send }) {
      const url = new URL(req.url, 'http://x');
      const route = `${req.method} ${url.pathname}`;
      if (route !== 'GET /v1/people/home' && route !== 'GET /v1/people/state') return false;
      const body = await readBody(req);
      if (!body) {
        res.on('finish', () => req.destroy());
        return send(res, 413, { error: 'body too large' });
      }
      // A phone pending everywhere sees its Homes as pending; it opens nothing.
      const signed = people.verify({ method: req.method, path: req.url, headers: req.headers, body }, { pending: route === 'GET /v1/people/home' });
      if (!signed.ok) return send(res, signed.status, { error: signed.reason });

      if (route === 'GET /v1/people/home') {
        // Pending everywhere (a swapped SIM, perhaps): which Homes the person is in isn't told.
        if (!signed.homes.length && signed.pendingHomes.length) return send(res, 200, { homes: [], pending: signed.pendingHomes.length });
        const named = (home) => {
          const name = people.homeName(home);
          return name == null ? { home } : { home, name };
        };
        // A plus Home whose plan ended isn't asked: its hub's login is off.
        const asked = await Promise.all(signed.homes.map(async ({ home }) => ({ home, gates: planEnded(home) ? null : await gatesOf(home) })));
        // Read again after the hubs' waits: signed out, removed or no longer approved meanwhile.
        if (!people.stillSigned(signed)) return send(res, 401, { error: 'revoked' });
        const homes = [];
        for (const { home, gates } of asked) {
          const role = people.roleNow(signed, home);
          if (role !== 'owner' && role !== 'member') continue;
          if (planEnded(home)) homes.push({ ...named(home), role, gates: [], plan_ended: true });
          else homes.push(gates ? { ...named(home), role, gates: forPeople(gates) } : { ...named(home), role, gates: [], offline: true });
        }
        // Pending ones read again too: still waiting for approval in each.
        const pending = signed.pendingHomes.filter(({ home }) => people.roleNow(signed, home) === 'pending');
        // None approved left (removed meanwhile): as pending everywhere above, which Homes isn't told.
        if (!homes.length && pending.length) return send(res, 200, { homes: [], pending: pending.length });
        // The role read now, not the one from sign-in.
        for (const { home } of pending) homes.push({ home, role: people.membership(signed.person.id, home)?.role ?? 'pending', gates: [], pending: true });
        return send(res, 200, { homes });
      }

      const home = url.searchParams.get('home');
      const gate = url.searchParams.get('gate');
      if (!home || !HOME_RE.test(home)) return send(res, 400, { error: 'home missing' });
      if (!gate || gate.length > 200) return send(res, 400, { error: 'gate missing' });
      if (signed.pendingHomes.some((h) => h.home === home)) return send(res, 403, { error: 'pending' });
      if (!signed.homes.some((h) => h.home === home)) return send(res, 403, { error: 'not a member' });
      // Counted before the Home is asked anything, a ping too.
      const person = signed.person.id;
      const wait = (asked.get(person) ?? -Infinity) + STATE_GAP_MS - now();
      if (wait > 0) return send(res, 429, { error: 'too many', retry_after: Math.ceil(wait / 1000) });
      for (const [p, at] of asked) if (now() - at >= STATE_GAP_MS) asked.delete(p); // only the last 10 s kept
      asked.set(person, now());

      // After each wait for the hub: still signed in, and still in the Home on an approved phone.
      const still = () => {
        if (!people.stillSigned(signed)) return [401, { error: 'revoked' }];
        const role = people.roleNow(signed, home);
        if (role === 'pending') return [403, { error: 'pending' }];
        return role === 'owner' || role === 'member' ? null : [403, { error: 'not a member' }];
      };
      const gates = planEnded(home) ? null : await gatesOf(home);
      let refused = still();
      if (refused) return send(res, ...refused);
      if (!gates) return send(res, 200, { state: 'unavailable' });
      if (!forPeople(gates).some((g) => g.key === gate)) return send(res, 403, { error: 'not a gate for people' });
      const answer = await stateOf(home, gate);
      refused = still();
      if (refused) return send(res, ...refused);
      if (!answer) return send(res, 403, { error: 'not a gate for people' });
      return send(res, 200, answer);
    },
  };
}
