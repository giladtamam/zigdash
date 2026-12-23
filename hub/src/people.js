// ---------- ZigGate people: the svc channel (P1) ----------
//
// Appended to hub/src/engine.js by hub/build.mjs after gates.js (before
// chat.js); it shares that scope (ROOT, ZigDashEngine, seal, unseal,
// gatesState, gateHasSensor) and wraps a few of the class's methods, as
// gates.js and chat.js do. Spec: docs/design/ziggate-features.md §4.1–§4.4
// and §10 (P1).
//
// People are phones that open a gate through our server (the verifier),
// never holding the Home key. The verifier speaks to this Engine only on
//   homes/<id>/svc/c  down: press, ping, state?, notice  signed with the service key
//   homes/<id>/svc/s  up:   pong, result, state, gates    signed with the Engine's key
// Each is {m, s}: m = base64url of the message JSON {v:1, t, at, n, b}, s =
// the Ed25519 signature over m's bytes. A down message is taken only when
// its signature checks with the service public key, its type is one of the
// four, it isn't retained, `at` is within 10 minutes of the hub's clock and
// its nonce `n` wasn't seen in the last 20. Everything else is dropped
// without an answer: junk on svc/* (the hub and full-home phones may post
// there) can only deny service, never press.
//
// Turning People on is done at home: a full-home phone publishes, on the
// home broker only, zigdash/people/set = base64 of a seal with the Home key
// (Zigbee2MQTT hands extensions text, as for chat.js's requests):
//   {servicePub, at, dir:"c"}  People on with that service key
//   {off:true, at, dir:"c"}    People off
// Only an `at` newer than the last one applied is taken (kept in the file),
// so a copied "on" can't be replayed after an "off". The Engine keeps
// zigdash-people.json {v:1, on, servicePub?, at} and its own Ed25519 pair in
// zigdash-people-key.json (both mode 600, written whole), and answers with
// the retained zigdash/people/state {v:1, on, enginePub?} for the phone to
// register the Engine's key with the verifier. The Engine's pair is made
// once and kept: turning People off and on again makes a new service pair
// on the verifier, not a new Engine pair. Turning remote off turns People
// off too (it needs the relay). The file also keeps a hash of the Home key
// it was turned on with: a backup restored onto another pairing starts off.
// The state also carries enginePub sealed with the Home key (`sealed`), so
// the phone takes the Engine's key only from someone holding the Home key.
//
// Down messages are looked at 20 a second at most (40 in a burst) before
// any signature is checked; one sent before this Engine started is refused
// (the nonces are only in memory), and a press must be under 60 s old.
//
// What a hacked verifier can learn is bounded here, not there: `state?` is
// answered freely only for 60 s after a service press this Engine accepted
// (P2 sets people.lastPressAt); otherwise at most 50 answers a day and one
// per 10 s, each kept in people.stateLog for the daily digest (P3), and past
// that "unavailable". Notices (P3) arrive through the peopleNotice hook.
// A gate that was set to tell (below) tells its state always, by that choice.
//
// Service presses (P2, §4.1): `expect: "closed"` (a person can open a
// closed gate, never stop or close one), only for a gate People may take
// (an OPEN input, or a sensor and the owner's confirmation that the gate
// closes by itself), within the caps (12 accepted presses an hour and 60 a
// day per gate by default; refused presses don't count), then exactly the
// gate press's own checks and path (gatesPress: late by the hub's clock,
// busy, the sensor closed and fresh, history "via People"). `at` is the
// moment of the tap in this hub's clock, so late counts from the tap.
// The one other press is `expect: "any"`, only for a step-by-step gate with no
// sensor (peopleTap), where a press may also stop or close it: the next step,
// as the gate's own remote, 3 s after any other and within the same caps. Such
// a gate stays `people: false`; it is told as `tap: true`, and only to a
// verifier whose last ping asked for it ({taps: true}). Settings, at
// home with zigdash/people/set (sealed, as above):
//   {caps:{hour, day}}           any values up to 60 an hour and 500 a day
//   {autoClose:{gate, on}}       the owner confirms (or withdraws) auto-close
//   {tell:{gate, on}}            the gate tells its state unasked (`states`, below)
// and from away (a sealed command through the relay, dir "c"): only the safe
// direction: {off:true}, lower caps, {autoClose:{gate, on:false}}, {tell:{gate, on:false}}.
//
// Notices (P3): the Engine tells the Home's full-home phones what people do,
// by a path the verifier doesn't control: the Alerts flow's push, one phone
// at a time (never ntfy or Pushover), to every phone in the gate phones map
// (zigdash/gate/phones) with gate notices on, as gatesNotice does. Kinds:
//   gateOpenedByPerson  every service press that sent an ON (ok or
//                       not_pressed), sensor or not: {device, name, by, via:"people"}.
//                       For a tap (peopleTap: the press may have closed the gate) it is
//                       gatePressed with the same fields, which every app words "pressed"
//   peopleCapReached    a cap refused a press: at most one per gate an hour
//   peopleDigest        once a day at the Home's 20:00, when the last 24 h had
//                       any: {gates:[{device, name, presses, capHits}], stateAnswers}
//   peopleOwnerMove     the verifier's ownership move: {masked, effective} only,
//                       each new move (the same one again tells nobody)
//   peopleOwnerPhone    the verifier's owner-phone move: {effective} only, kept,
//                       retried and told once as an ownership move is
//   peopleMoveCancelled the verifier's cancel of a move (or its void):
//                       {masked?, effective}, the move's own fields. Told only
//                       when that move was told; one still waiting is dropped
//                       instead (nobody hears of either); any other is ignored.
//                       The last 20 moves and the last 20 cancels told are
//                       kept in the file, so a cancel after a restart still
//                       finds its move, and a repeat still tells nobody
// The verifier's notice body is fixed fields only: {kind:"owner_move", masked,
// effective}, {kind:"owner_phone", effective} or {kind:"move_cancelled",
// masked?, effective} (masked only for an owner move's cancel).
// Only the press notice can be muted, per person, with
//   {mute:{person, on}}          at home or from away, either way
// in zigdash/people/set (a setting like caps). The digest's day and what it
// counts are kept in the file (cap refusals written at most once a minute),
// and a digest or ownership move that can't go out yet (the alerts flow
// passive) waits for the next tick, the moves and cancels kept in the file
// too, in one queue in arrival order (so a cancel never goes before its move,
// each entry with its kind: move, phone or cancel; an old file's [masked,
// effective] pair loads as an owner move, or as an owner-phone move when
// masked is "****", what the verifier sent for one before owner_phone); a cap
// notice that can't is not taken as told, so the next refusal tries again.
// A People press gets no gatePressed or gateOpened (gates.js): the press
// notice is its only one; its history rows carry `p: 1` (gatesIsPeople: the
// press peoplePress made, never anything in the request). People's state
// lists the phones that get them (`phones`: [{id, n?}]), so the app can ask
// "Is this everyone?".
//
// While People is on, a change to the gates the verifier may offer (a pong's
// `gates`: a gate added, set up again, renamed or removed, or auto-close
// confirmed or withdrawn) goes up unasked as `gates` {gates}, so a new link
// shows at once instead of after the verifier's cached pong. The first
// change goes at once; more within 2 s go out as one push when the 2 s end.
// A PIN, caps or mute change leaves the list as it was and sends nothing.
//
// A gate that we installed tells when it opens or closes (issue #83 of ZigGate).
// Off for every gate until {tell:{gate, on:true}} in zigdash/people/set at home
// (from away only on:false), so a hub that nobody set so sends nothing new. For
// such a gate the lists above also have sensor (one is counted on), link and tz,
// and `states` {gates:[{key, state, since?}]} goes up unasked, all that tell each
// time: on each connection to the relay, at each change (more within 2 s: the
// last, when they end) and every 60 s. Never kept or queued while the relay is
// away. state: open or closed only while the sensor is there, fresh, not offline
// and its battery not low, else unknown, said as soon as that is so. since: when
// it changed, if this Engine saw it. wrong: what the hub knows is wrong at the gate, when
// anything is: 'relay' or 'sensor' (Zigbee2MQTT says that it is offline, so only where its
// availability is on), 'battery' (the sensor's is low). What one press may do is none of this.

const PEOPLE_FILE = 'zigdash-people.json';
const PEOPLE_KEY_FILE = 'zigdash-people-key.json';
const PEOPLE_SET = `${ROOT}/people/set`;
const PEOPLE_STATE = `${ROOT}/people/state`;
const PEOPLE_MAX_AGE_MS = 10 * 60000;
const PEOPLE_NONCE_KEEP_MS = 20 * 60000;
const PEOPLE_NONCE_MAX = 5000;
const PEOPLE_PING_GAP_MS = 1000;
const PEOPLE_GATES_PUSH_MS = 2000; // a gates push at most this often; changes in between go out together
const PEOPLE_TELL_MS = 60000; // `states` goes up this often though nothing changed
const PEOPLE_TELL_GAP_MS = 2000; // and at most this often
const PEOPLE_BATTERY_LOW = 20; // a sensor with less (%) isn't counted on
const PEOPLE_STATE_FREE_MS = 60000;
const PEOPLE_STATE_GAP_MS = 10000;
const PEOPLE_STATE_PER_DAY = 50;
const PEOPLE_DAY_MS = 24 * 3600000;
const PEOPLE_DOWN = new Set(['press', 'ping', 'state?', 'notice']);
const PEOPLE_NONCE_RE = /^[A-Za-z0-9_-]{16,64}$/;
const PEOPLE_KEY_RE = /^[A-Za-z0-9_-]{43}$/; // 32 bytes, base64url without padding
// A move's masked contact: a number with at least four hidden digits, or an
// email as n***@g***.com (one character of each part, the last label); never a
// whole number or address.
const PEOPLE_MASKED_RE = /^\+?[0-9]{0,6}\*{4,}[0-9]{0,4}$|^[a-z0-9*]\*{3}@[a-z0-9*]\*{3}\.[a-z0-9-]{1,63}$/;
const PEOPLE_PRESS_AGE_MS = 60000; // a press older (or further ahead) than this is refused
const PEOPLE_IN_PER_SECOND = 20; // svc/c messages looked at per second, before any signature check
const PEOPLE_IN_BURST = 40;
const PEOPLE_MAX_BYTES = 4096;
const PEOPLE_CAPS = { hour: 12, day: 60 };
const PEOPLE_CAPS_MAX = { hour: 60, day: 500 };
const PEOPLE_HOUR_MS = 3600000;
const PEOPLE_ID_RE = /^[A-Za-z0-9_-]{1,64}$/;
const PEOPLE_AFTER_PRESS_MS = 60000; // a step-by-step gate takes no People press this long after any press: it may be moving
const PEOPLE_ROW_MS = 60000; // one refused People row per gate in the history this often
const PEOPLE_NAME_STRIP = /[\u0000-\u001f\u007f-\u009f\u061c\u180e\u200b-\u200f\u202a-\u202e\u2060-\u2064\u2066-\u2069\ufeff]/g;
// DER header of an Ed25519 SubjectPublicKeyInfo; the raw 32-byte key follows.
const PEOPLE_SPKI = Buffer.from('302a300506032b6570032100', 'hex');
const PEOPLE_MUTED_MAX = 200;
const PEOPLE_NOTICE_KINDS = { owner_move: 'move', owner_phone: 'phone', move_cancelled: 'cancel' }; // the verifier's kind -> a queue entry's
const PEOPLE_MOVE_KINDS = { move: 'peopleOwnerMove', phone: 'peopleOwnerPhone', cancel: 'peopleMoveCancelled' }; // a queue entry's kind -> its notice
const PEOPLE_TOLD_MAX = 20; // moves told, and cancels told, remembered each (in the file) so a repeat tells nobody
const PEOPLE_MOVES_MAX = 50; // moves and cancels waiting for the alerts flow (past that the oldest is dropped, with a warning)
const PEOPLE_SENT_MAX = 5000; // presses kept for the digest (the last day, all gates)
const PEOPLE_CAP_HITS_MAX = 1000;
const PEOPLE_DIGEST_AT = '20:00'; // the Home's local time
const PEOPLE_CAP_SAVE_MS = 60000; // a cap refusal writes the file at most this often

const peopleBase = {
  start: ZigDashEngine.prototype.start,
  stop: ZigDashEngine.prototype.stop,
  onMqtt: ZigDashEngine.prototype.onMqtt,
  startRemote: ZigDashEngine.prototype.startRemote,
  onRemoteSet: ZigDashEngine.prototype.onRemoteSet,
  remoteApply: ZigDashEngine.prototype.remoteApply,
  gatesLogPress: ZigDashEngine.prototype.gatesLogPress,
  gatesHistoryChanged: ZigDashEngine.prototype.gatesHistoryChanged,
  gatesNotice: ZigDashEngine.prototype.gatesNotice,
  gatesPressRecord: ZigDashEngine.prototype.gatesPressRecord,
  gatesCommit: ZigDashEngine.prototype.gatesCommit,
  gatesAdopt: ZigDashEngine.prototype.gatesAdopt,
  onTick: ZigDashEngine.prototype.onTick,
  onDevice: ZigDashEngine.prototype.onDevice,
  onPublished: ZigDashEngine.prototype.onPublished,
};

function peopleState(engine) {
  if (!engine.people) {
    engine.people = {
      servicePub: null, // the service's public key (raw, base64url) while People is on
      setAt: 0, // `at` of the last zigdash/people/set applied (only newer ones are taken)
      pair: null, // {pub, priv}: the Engine's own (pub raw base64url, priv a KeyObject)
      nonces: new Map(), // nonce -> when, oldest first
      lastPing: 0,
      taps: false, // the verifier's last ping asked for the gates peopleTap allows
      lastPressAt: 0, // P2: when this Engine last accepted a service press
      stateLog: [], // when each limited state answer went up (the last 24 h), for P3's digest
      notices: [], // P3: notices taken, newest last
      moveTold: new Map(), // peopleMoveKey -> when that move was handed to the alerts flow (the last 20, kept in the file)
      cancelTold: new Map(), // peopleMoveKey -> when that move's cancel was (the last 20, kept in the file)
      movePending: [], // {kind: 'move'|'phone'|'cancel', masked?, effective} waiting for the alerts flow, in order, kept in the file
      caps: { ...PEOPLE_CAPS }, // accepted service presses per gate an hour and a day
      autoClose: {}, // gate key -> the gate's rev when the owner confirmed it closes by itself
      settingsAt: 0, // `at` of the last settings change (apart from on/off's setAt)
      pressIds: new Map(), // service press id -> its answer (null while pending), the last 10 minutes
      presses: new Map(), // gate key -> times of accepted service presses (the last day)
      capHits: [], // {gate, at} each time a cap refused a press (the last day, for the digest)
      capNoticeAt: new Map(), // gate key -> when its last peopleCapReached went out
      capSavedAt: 0, // when a cap refusal last wrote the file
      own: new WeakSet(), // the press requests peoplePress made, to know their history records
      muted: new Set(), // person ids whose presses send no press notice
      sent: [], // [gate key, at] of each service press that sent an ON (the last day, for the digest)
      digestOn: null, // the Home's local date the last digest went out
      phonesSent: null, // the phones list last published in the state
      rowAt: new Map(), // gate key -> when its last refused People row was written
      dropped: 0, // down messages refused, for the log
      startedAt: 0, // hub ms this Engine started: anything sent before is refused
      tokens: PEOPLE_IN_BURST, // the rate limit in front of the signature check
      tokensAt: 0,
      serviceKey: null, // the KeyObject for servicePub, made once
      pushAt: 0, // when the last gates push went up
      pushTimer: null, // the push waiting for the end of the 2 s
      pushStopped: false, // stop() began: no push timer is armed any more
      tells: new Set(), // the gates that tell when they open or close, kept in the file
      told: null, // what `states` said last on this connection, as text; null: nothing yet
      toldAt: -Infinity, // when, by peopleMono
      tellTimer: null, // the next look
      saw: new Map(), // gate key -> {state, sensor, at}: how it was at the last look, and since when (peopleMono; null: not seen)
      commitDepth: 0, // gatesCommit calls in progress: only the outermost carries and tells (peopleAfterCommit)
      commitMarked: new Set(), // the gates a setup step marked or removed in the commit in progress
    };
  }
  return engine.people;
}

// What may change under the owner's "closes by itself" confirmation without
// asking it again (docs/design/people-invite-simple.md step A4): a rename in
// Zigbee2MQTT, a put-right's rev, a Buttons save. Anything else, a field added
// later too, is compared.
const PEOPLE_CARRY_FREE = ['name', 'buttons', 'by', 'at', 'rev'];

/** A gate's fields the confirmation rests on, as text to compare: all but PEOPLE_CARRY_FREE, deep and canonical. */
function peopleCarryKey(gate) {
  const rest = {};
  for (const [k, v] of Object.entries(gate)) if (!PEOPLE_CARRY_FREE.includes(k)) rest[k] = v;
  return JSON.stringify(gateCanonical(rest));
}

/**
 * Whether the owner's confirmation for the gate as [was] still holds for it as
 * [is] after a commit: never for a gate a setup step marked in it ([setup],
 * which asks again, as before), else when nothing but PEOPLE_CARRY_FREE changed.
 * The cases are test/fixtures/people_carry.json, shared with the app's warning.
 */
function peopleCarries(was, is, setup) {
  if (setup || !was || !is || typeof was !== 'object' || typeof is !== 'object') return false;
  return peopleCarryKey(was) === peopleCarryKey(is);
}

/** Which move a queue entry is (or cancels): an owner move by its masked number and day, an owner-phone move by its day. */
function peopleMoveKey(m) {
  return m.masked !== undefined ? `${m.masked}|${m.effective}` : `phone|${m.effective}`;
}

/** A told map from the file: [[peopleMoveKey, at]], only keys a move can have (rebuilt), the last PEOPLE_TOLD_MAX. */
function peopleToldIn(a) {
  const told = new Map();
  if (!Array.isArray(a)) return told;
  for (const e of a) {
    if (!Array.isArray(e) || e.length !== 2 || typeof e[0] !== 'string' || typeof e[1] !== 'number' || !Number.isFinite(e[1])) continue;
    const bar = e[0].lastIndexOf('|');
    if (bar < 0) continue;
    const head = e[0].slice(0, bar);
    const tail = e[0].slice(bar + 1);
    const effective = Number(tail);
    if (!Number.isFinite(effective) || String(effective) !== tail) continue;
    if (head !== 'phone' && !PEOPLE_MASKED_RE.test(head)) continue;
    const key = peopleMoveKey(head === 'phone' ? { effective } : { masked: head, effective });
    told.delete(key);
    told.set(key, e[1]);
  }
  while (told.size > PEOPLE_TOLD_MAX) told.delete(told.keys().next().value);
  return told;
}

/** A queue entry from the file, checked as the notice is: {kind, masked?, effective}, or null. */
function peopleMoveEntry(e) {
  if (!e || typeof e !== 'object' || typeof e.effective !== 'number' || !Number.isFinite(e.effective)) return null;
  const masked = typeof e.masked === 'string' && PEOPLE_MASKED_RE.test(e.masked) ? e.masked : undefined;
  if (e.masked !== undefined && masked === undefined) return null;
  if (e.kind === 'move' && masked !== undefined) return { kind: 'move', masked, effective: e.effective };
  if (e.kind === 'phone' && masked === undefined) return { kind: 'phone', effective: e.effective };
  if (e.kind === 'cancel') return { kind: 'cancel', ...(masked !== undefined ? { masked } : {}), effective: e.effective };
  return null;
}

function peopleB64(buf) {
  return Buffer.from(buf).toString('base64url');
}

/** {hour, day} as whole numbers within [max], or null. */
function peopleCaps(c, max) {
  if (!c || typeof c !== 'object') return null;
  const ok = (v, m) => Number.isInteger(v) && v >= 0 && v <= m;
  return ok(c.hour, max.hour) && ok(c.day, max.day) ? { hour: c.hour, day: c.day } : null;
}

/** A person's id as a gate phone id (GATE_PHONE_RE), distinct for long ids too. */
function peoplePhoneId(person) {
  const id = `p_${person}`;
  return id.length <= 64 ? id : `p_${require('crypto').createHash('sha256').update(person).digest('base64url').slice(0, 40)}`;
}

function peopleHomeHash(key) {
  return require('crypto').createHash('sha256').update('zigdash-people').update(key).digest('base64url').slice(0, 22);
}

function peoplePublicKey(raw) {
  const crypto = require('crypto');
  return crypto.createPublicKey({ key: Buffer.concat([PEOPLE_SPKI, Buffer.from(raw, 'base64url')]), format: 'der', type: 'spki' });
}

/** {m, s} for [msg], signed with [privKey]. */
function peopleSign(privKey, msg) {
  const crypto = require('crypto');
  const m = Buffer.from(JSON.stringify(msg));
  return JSON.stringify({ m: peopleB64(m), s: peopleB64(crypto.sign(null, m, privKey)) });
}

/** The message inside an {m, s} payload when [pubRaw] signed it, else null. */
function peopleOpen(pub, payload) {
  try {
    const crypto = require('crypto');
    const raw = Buffer.isBuffer(payload) ? payload : Buffer.from(String(payload));
    if (raw.length > PEOPLE_MAX_BYTES) return null;
    const env = JSON.parse(raw.toString());
    if (!env || typeof env.m !== 'string' || typeof env.s !== 'string') return null;
    const m = Buffer.from(env.m, 'base64url');
    const s = Buffer.from(env.s, 'base64url');
    const key = typeof pub === 'string' ? peoplePublicKey(pub) : pub;
    if (s.length !== 64 || !crypto.verify(null, m, key, s)) return null;
    const msg = JSON.parse(m.toString());
    return msg && typeof msg === 'object' && !Array.isArray(msg) ? msg : null;
  } catch (_) {
    return null;
  }
}

ZigDashEngine.prototype.start = async function () {
  const p = peopleState(this);
  const kept = this.peopleReadJson(PEOPLE_FILE);
  const ok = kept && kept.v === 1;
  p.servicePub = ok && kept.on === true && PEOPLE_KEY_RE.test(kept.servicePub || '') ? kept.servicePub : null;
  p.setAt = ok && typeof kept.at === 'number' && Number.isFinite(kept.at) ? kept.at : 0;
  p.homeHash = ok && typeof kept.home === 'string' ? kept.home : null;
  if (ok) {
    p.caps = peopleCaps(kept.caps, PEOPLE_CAPS_MAX) || { ...PEOPLE_CAPS };
    p.autoClose = {};
    if (kept.autoClose && typeof kept.autoClose === 'object') {
      for (const [k, v] of Object.entries(kept.autoClose)) if (Number.isInteger(v) && typeof k === 'string' && k.length <= 64) p.autoClose[k] = v;
    }
    p.settingsAt = typeof kept.settingsAt === 'number' && Number.isFinite(kept.settingsAt) ? kept.settingsAt : 0;
    p.presses = new Map();
    if (kept.presses && typeof kept.presses === 'object') {
      for (const [k, v] of Object.entries(kept.presses)) {
        if (typeof k === 'string' && k.length <= 64 && Array.isArray(v)) p.presses.set(k, v.filter((t) => typeof t === 'number' && Number.isFinite(t)).slice(-PEOPLE_CAPS_MAX.day));
      }
    }
    p.muted = new Set(Array.isArray(kept.muted) ? kept.muted.filter((id) => typeof id === 'string' && PEOPLE_ID_RE.test(id)).slice(-PEOPLE_MUTED_MAX) : []);
    p.sent = Array.isArray(kept.sent)
      ? kept.sent.filter((e) => Array.isArray(e) && typeof e[0] === 'string' && e[0].length <= 64 && typeof e[1] === 'number' && Number.isFinite(e[1])).slice(-PEOPLE_SENT_MAX)
      : [];
    const times = (a) => (Array.isArray(a) ? a.filter((t) => typeof t === 'number' && Number.isFinite(t)) : []);
    p.stateLog = times(kept.stateLog).slice(-PEOPLE_STATE_PER_DAY);
    p.capHits = Array.isArray(kept.capHits)
      ? kept.capHits.filter((e) => Array.isArray(e) && typeof e[0] === 'string' && e[0].length <= 64 && typeof e[1] === 'number' && Number.isFinite(e[1]))
        .slice(-PEOPLE_CAP_HITS_MAX).map(([gate, at]) => ({ gate, at }))
      : [];
    p.capNoticeAt = new Map();
    if (kept.capNoticeAt && typeof kept.capNoticeAt === 'object') {
      for (const [k, v] of Object.entries(kept.capNoticeAt)) if (k.length <= 64 && typeof v === 'number' && Number.isFinite(v)) p.capNoticeAt.set(k, v);
    }
    p.tells = new Set(Array.isArray(kept.tells) ? kept.tells.filter((k) => typeof k === 'string' && k.length <= 64) : []);
    p.digestOn = typeof kept.digestOn === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(kept.digestOn) ? kept.digestOn : null;
    // Each entry {kind, masked?, effective}; a [masked, effective] pair (before cancels) is an owner move,
    // or an owner-phone move when masked is "****" (the old verifier's owner_move for one).
    const pair = ([masked, effective]) => (masked === '****' ? { kind: 'phone', effective } : { kind: 'move', masked, effective });
    p.movePending = Array.isArray(kept.movePending)
      ? kept.movePending.map((e) => (Array.isArray(e) && e.length === 2 ? pair(e) : e))
        .map(peopleMoveEntry).filter(Boolean).slice(-PEOPLE_MOVES_MAX)
      : [];
    p.moveTold = peopleToldIn(kept.moveTold);
    p.cancelTold = peopleToldIn(kept.cancelTold);
  }
  // A rev a confirmation was given at is one its gate had: every rev from
  // this start on comes above it, whatever the gates file or the broker
  // lost (a no-file adopt, a gate set up from scratch) and whether or not a
  // later People save lands, so no confirmation meets a rev it wasn't given
  // for (docs/design/people-invite-simple.md step A4). Only revs that +1
  // keeps counting, as for the broker's copies.
  const seen = gatesState(this).seenRev;
  for (const [key, rev] of Object.entries(p.autoClose)) {
    const topic = `${ROOT}/gates/${key}`;
    if (gateRevOk(rev)) seen.set(topic, Math.max(seen.get(topic) || 0, rev));
  }
  p.startedAt = Date.now();
  p.pushStopped = false;
  await peopleBase.start.call(this);
  // On with another Home key (a restored backup, a new pairing): off.
  if (p.servicePub && (!this.remote || !this.remote.key || peopleHomeHash(this.remote.key) !== p.homeHash)) {
    try { this.peopleOff(Math.max(p.setAt, Date.now())); } catch (e) { this.log('warning', `people: off: ${e && e.message}`); }
  }
  const sub = this.mqtt.subscribe(PEOPLE_SET);
  if (sub && typeof sub.catch === 'function') sub.catch((e) => this.log('warning', `people: subscribe: ${e && e.message}`));
  try { this.peoplePublishState(); } catch (e) { this.log('warning', `people: start: ${e && e.message}`); }
};

ZigDashEngine.prototype.stop = async function () {
  const p = peopleState(this);
  p.pushStopped = true;
  clearTimeout(p.pushTimer);
  p.pushTimer = null;
  clearTimeout(p.tellTimer);
  p.tellTimer = null;
  try {
    const un = this.mqtt.unsubscribe(PEOPLE_SET);
    if (un && typeof un.catch === 'function') un.catch(() => {});
  } catch (_) {}
  return peopleBase.stop.call(this);
};

// Remote off (at home, or from away through the relay): People needs the
// relay, so it goes off too, and a later remote on doesn't bring back an
// old service key.
ZigDashEngine.prototype.onRemoteSet = function (message) {
  peopleBase.onRemoteSet.call(this, message);
  const p = peopleState(this);
  // Off, or re-paired with another Home key while running: People off.
  if (p.servicePub && (!this.remote || !this.remote.key || peopleHomeHash(this.remote.key) !== p.homeHash)) {
    try { this.peopleOff(Date.now()); } catch (e) { this.log('warning', `people: off: ${e && e.message}`); }
  }
};

ZigDashEngine.prototype.onMqtt = function (data) {
  if (data && data.topic === PEOPLE_SET) {
    try { this.peopleSet(data.message); } catch (e) { this.log('warning', `people: set: ${e && e.message}`); }
    return undefined;
  }
  if (data && data.topic === `${ROOT}/automations/meta` && peopleState(this).tells.size) {
    const before = this.peopleGatesKey();
    try { return peopleBase.onMqtt.call(this, data); } finally { this.peopleGatesChanged(before); } // its time zone
  }
  return peopleBase.onMqtt.call(this, data);
};

// What a gate that tells depends on: a report of its sensor, Zigbee2MQTT's word
// that the relay or the sensor is offline or back, and its list of devices (one was removed).
ZigDashEngine.prototype.onDevice = function (data) {
  try { return peopleBase.onDevice.call(this, data); } finally {
    if (peopleState(this).tells.size) this.peopleStatesLook();
  }
};

ZigDashEngine.prototype.onPublished = function (data) {
  try {
    if (data && typeof data.topic === 'string' && (data.topic.endsWith('/availability') || data.topic === `${this.base()}/bridge/devices`) && peopleState(this).tells.size) this.peopleStatesLook();
  } catch (e) { this.log('warning', `people: ${e && e.message}`); }
  return peopleBase.onPublished.call(this, data);
};

ZigDashEngine.prototype.startRemote = function (cfg) {
  peopleBase.startRemote.call(this, cfg);
  const remote = this.remote;
  if (!remote || !remote.client) return;
  const current = () => this.remote === remote && !remote.stopped;
  remote.client.on('connect', this.guard('people relay connect', () => {
    if (!current()) return;
    this.peopleSubscribe();
    this.peopleStatesLook(true);
  }));
  remote.client.on('message', (topic, payload, packet) => {
    try {
      if (current() && topic === `${remote.prefix}/svc/c`) this.peopleDown(payload, packet);
    } catch (e) { this.log('warning', `people: ${e && e.message}`); }
  });
};

// From away, through the relay (sealed with the Home key, checked by
// gatesDown): only the safe direction of zigdash/people/set.
ZigDashEngine.prototype.remoteApply = function (msg) {
  if (msg && msg.topic === PEOPLE_SET) {
    try { this.peopleSetAway(msg); } catch (e) { this.log('warning', `people: away: ${e && e.message}`); }
    return undefined;
  }
  return peopleBase.remoteApply.call(this, msg);
};

// A refused People press writes at most one history row per gate a minute,
// whoever the verifier says it was: refusals can't push real rows out.
ZigDashEngine.prototype.gatesLogPress = function (ieee, r, why, rec, sealed) {
  // Only the rows a refusal writes (may_be_open, no ON sent): a press that
  // may have opened the gate is always written, and refusals that write no
  // row use nothing up.
  if (r && r.h === 'people' && why === 'may_be_open' && !rec) {
    const p = peopleState(this);
    const now = Date.now();
    const last = p.rowAt.get(ieee);
    if (last !== undefined && now - last >= 0 && now - last < PEOPLE_ROW_MS) return undefined;
    p.rowAt.set(ieee, now);
  }
  return peopleBase.gatesLogPress.call(this, ieee, r, why, rec, sealed);
};

// A People press is told by its own press notice (gateOpenedByPerson, which
// a mute silences), never again by the gate's: its gateOpened would tell the
// sensor's reading and ignore the mute.
ZigDashEngine.prototype.gatesNotice = function (kind, gate, rec) {
  if (rec && rec.people) return undefined;
  return peopleBase.gatesNotice.call(this, kind, gate, rec);
};

// A press peoplePress made is People's (not by its `h`, which a phone's own
// press may carry too): its history record and its rows (`p: 1`) say so.
ZigDashEngine.prototype.gatesIsPeople = function (r) {
  return !!r && typeof r === 'object' && peopleState(this).own.has(r);
};

ZigDashEngine.prototype.gatesPressRecord = function (ieee, r, sealed, at) {
  const rec = peopleBase.gatesPressRecord.call(this, ieee, r, sealed, at);
  if (rec && this.gatesIsPeople(r)) rec.people = true;
  return rec;
};

// The phones map changed (a phones/set, a copy taken back): People's state
// lists who gets the notices, so it follows.
ZigDashEngine.prototype.gatesHistoryChanged = function (write) {
  const out = peopleBase.gatesHistoryChanged.call(this, write);
  try {
    const p = peopleState(this);
    if (p.servicePub && JSON.stringify(this.peoplePhones()) !== p.phonesSent) this.peoplePublishState();
  } catch (e) { this.log('warning', `people: state: ${e && e.message}`); }
  return out;
};

// Every gate change (add, update, remove, rename, a rev bump, a late adopt)
// comes through here ([how].setup: the gate a setup step marks or removes,
// from gatesMark). After it, in peopleAfterCommit: the owner's "closes by
// itself" confirmation moves to a gate's new rev when nothing it rests on
// changed, People's retained state goes up again when the gates it lists
// changed, and the gates People may be offered are pushed when they changed.
// Only the outermost call does that: the base's publishGates commits a
// pending rename from inside it. A commit that throws before the gates are
// swapped in changed nothing and does nothing here; one that throws after
// (publishGates, gatesRecheckRules) still does it.
ZigDashEngine.prototype.gatesCommit = function (mutate, how = {}) {
  const p = peopleState(this);
  const g = gatesState(this);
  const outer = p.commitDepth === 0;
  const old = g.gates;
  let before = null, held = null;
  p.commitDepth += 1;
  try {
    if (how && how.setup != null) p.commitMarked.add(how.setup);
    if (outer) {
      // People's own reads never stop a gate commit: unread, both are told
      // again after it (undefined never matches peopleGatesKey's text or null).
      try {
        before = this.peopleGatesKey();
        held = this.peopleHeld();
      } catch (e) {
        before = undefined;
        held = null;
        this.log('warning', `people: gates: ${e && e.message}`);
      }
    }
    return peopleBase.gatesCommit.call(this, mutate, how);
  } finally {
    // Lowered whatever happened: a nested rename's throw is swallowed by publishGates.
    p.commitDepth -= 1;
    if (outer) {
      const marked = p.commitMarked;
      p.commitMarked = new Set();
      if (g.gates !== old) this.peopleAfterCommit(old, marked, before, held);
    }
  }
};

// The no-file settle (gates.js gatesAdopt) swaps every gate in at once, as a
// step-by-step copy from the broker, outside gatesCommit. The owner's "closes
// by itself" confirmations were for gates as they were set up, not for these
// copies, whose revs can come round to a confirmed one: all of them go
// (docs/design/people-invite-simple.md step A4), as a late adopt's do in
// peopleAfterCommit.
ZigDashEngine.prototype.gatesAdopt = function () {
  const g = gatesState(this);
  const was = g.ready;
  try {
    return peopleBase.gatesAdopt.call(this);
  } finally {
    if (!was && g.ready) {
      this.peopleAfterAdopt();
      this.peopleStatesLook();
    }
  }
};

// The daily digest and waiting ownership moves ride on the Engine's clock
// tick (every 20 s); they never count as a crash and run while the rules are
// stopped too.
ZigDashEngine.prototype.onTick = function () {
  try { this.peopleDigestTick(); } catch (e) { this.log('warning', `people: digest: ${e && e.message}`); }
  try { this.peopleMovesTell(); } catch (e) { this.log('warning', `people: owner move: ${e && e.message}`); }
  return peopleBase.onTick.call(this);
};

Object.assign(ZigDashEngine.prototype, {
  peopleFilePath(name) {
    const path = require('path');
    return path.join(process.env.ZIGBEE2MQTT_DATA || path.join(__dirname, '..'), name);
  },

  /** Written whole (temp file, then rename) and mode 600 also when the file was there before. */
  peopleWriteJson(name, obj) {
    const fs = require('fs');
    const file = this.peopleFilePath(name);
    const tmp = `${file}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify(obj), { mode: 0o600 });
    fs.chmodSync(tmp, 0o600);
    fs.renameSync(tmp, file);
  },

  peopleReadJson(name) {
    try {
      const fs = require('fs');
      const file = this.peopleFilePath(name);
      return fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : null;
    } catch (_) {
      return null;
    }
  },

  /** The Engine's own pair, made once and kept (mode 600). */
  peoplePair() {
    const p = peopleState(this);
    if (p.pair) return p.pair;
    const crypto = require('crypto');
    const kept = this.peopleReadJson(PEOPLE_KEY_FILE);
    if (kept && kept.v === 1 && PEOPLE_KEY_RE.test(kept.pub || '') && typeof kept.priv === 'string') {
      try {
        const priv = crypto.createPrivateKey({ key: Buffer.from(kept.priv, 'base64'), format: 'der', type: 'pkcs8' });
        p.pair = { pub: kept.pub, priv };
        return p.pair;
      } catch (_) { /* unreadable: make a new pair */ }
    }
    const { publicKey, privateKey } = crypto.generateKeyPairSync('ed25519');
    const pub = peopleB64(publicKey.export({ format: 'der', type: 'spki' }).subarray(PEOPLE_SPKI.length));
    const priv = privateKey.export({ format: 'der', type: 'pkcs8' }).toString('base64');
    this.peopleWriteJson(PEOPLE_KEY_FILE, { v: 1, pub, priv });
    p.pair = { pub, priv: privateKey };
    return p.pair;
  },

  /**
   * zigdash/people/set at home, sealed with the Home key: People on with a
   * service key, or off. Never through the relay (remoteApply doesn't allow
   * it), so turning People on needs the home network and the Home key.
   */
  peopleSet(message) {
    const r = this.remote;
    if (!r || !r.key) return; // People needs the relay pairing (remote)
    const msg = unseal(r.key, Buffer.from(String(message || ''), 'base64'));
    if (!msg || msg.dir !== 'c' || typeof msg.at !== 'number' || !Number.isFinite(msg.at) || Math.abs(Date.now() - msg.at) > REMOTE_MAX_AGE_MS) return;
    const p = peopleState(this);
    if (msg.caps !== undefined || msg.autoClose !== undefined || msg.mute !== undefined || msg.tell !== undefined) {
      if (msg.at > p.settingsAt) this.peopleSettings(msg, false);
      return;
    }
    if (msg.at <= p.setAt) return; // a copy of one already applied, or older
    if (msg.off === true) {
      this.peopleOff(msg.at);
      return;
    }
    if (!PEOPLE_KEY_RE.test(msg.servicePub || '')) return;
    try { peoplePublicKey(msg.servicePub); } catch (_) { return; }
    this.peoplePair();
    p.servicePub = msg.servicePub;
    p.serviceKey = null;
    p.homeHash = peopleHomeHash(r.key);
    p.setAt = msg.at;
    this.peopleSave();
    p.nonces.clear();
    this.log('info', 'people: on');
    this.peopleSubscribe();
    this.peoplePublishState();
    this.peopleStatesLook(true);
  },

  /** Off in memory first, so a failed write still leaves it off until a restart reads the file. */
  peopleOff(at) {
    const p = peopleState(this);
    p.servicePub = null;
    p.serviceKey = null;
    p.setAt = at;
    clearTimeout(p.pushTimer);
    p.pushTimer = null;
    clearTimeout(p.tellTimer);
    p.tellTimer = null;
    p.told = null;
    p.saw.clear(); // nobody looks while it is off
    this.peopleSave();
    const r = this.remote;
    try { if (this.remoteOpen(r) && r.connected && typeof r.client.unsubscribe === 'function') r.client.unsubscribe(`${r.prefix}/svc/c`); } catch (_) {}
    this.log('info', 'people: off');
    this.peoplePublishState();
  },

  /** The file: on/off, the service key and Home it belongs to, and the settings. */
  peopleSave() {
    const p = peopleState(this);
    const body = { v: 1, on: !!p.servicePub, at: p.setAt, settingsAt: p.settingsAt, caps: p.caps, autoClose: p.autoClose, presses: Object.fromEntries(p.presses) };
    if (p.muted.size) body.muted = [...p.muted];
    if (p.tells.size) body.tells = [...p.tells];
    if (p.sent.length) body.sent = p.sent;
    if (p.digestOn) body.digestOn = p.digestOn;
    if (p.movePending.length) body.movePending = p.movePending.map((m) => ({ ...m }));
    if (p.moveTold.size) body.moveTold = [...p.moveTold];
    if (p.cancelTold.size) body.cancelTold = [...p.cancelTold];
    if (p.stateLog.length) body.stateLog = p.stateLog;
    if (p.capHits.length) body.capHits = p.capHits.map((hit) => [hit.gate, hit.at]);
    if (p.capNoticeAt.size) body.capNoticeAt = Object.fromEntries(p.capNoticeAt);
    if (p.servicePub) Object.assign(body, { servicePub: p.servicePub, home: p.homeHash });
    this.peopleWriteJson(PEOPLE_FILE, body);
  },

  /**
   * {caps}, {autoClose}, {mute} and {tell} from zigdash/people/set ([away]:
   * through the relay, where only lowering caps, withdrawing auto-close and
   * telling no more are taken; a mute either way). The caller checked the
   * seal and that `at` is newer.
   */
  peopleSettings(msg, away) {
    const p = peopleState(this);
    const before = this.peopleGatesKey();
    // Both parts are checked before either is taken: all or nothing.
    let caps = null;
    if (msg.caps !== undefined) {
      caps = peopleCaps(msg.caps, PEOPLE_CAPS_MAX);
      if (!caps || (away && (caps.hour > p.caps.hour || caps.day > p.caps.day))) return;
    }
    let auto = null;
    if (msg.autoClose !== undefined) {
      auto = msg.autoClose;
      const gate = auto && typeof auto === 'object' && typeof auto.gate === 'string' ? gatesState(this).gates.get(auto.gate) : null;
      if (!gate || !Number.isInteger(gate.rev) || typeof auto.on !== 'boolean' || (away && auto.on)) return;
      auto = { gate: auto.gate, on: auto.on, rev: gate.rev };
    }
    let mute = null;
    if (msg.mute !== undefined) {
      mute = msg.mute;
      if (!mute || typeof mute !== 'object' || typeof mute.person !== 'string' || !PEOPLE_ID_RE.test(mute.person) || typeof mute.on !== 'boolean') return;
      if (mute.on && !p.muted.has(mute.person) && p.muted.size >= PEOPLE_MUTED_MAX) return;
      mute = { person: mute.person, on: mute.on };
    }
    let tell = null;
    if (msg.tell !== undefined) {
      tell = msg.tell;
      if (!tell || typeof tell !== 'object' || typeof tell.gate !== 'string' || !gatesState(this).gates.has(tell.gate) || typeof tell.on !== 'boolean' || (away && tell.on)) return;
      tell = { gate: tell.gate, on: tell.on };
    }
    if (!caps && !auto && !mute && !tell) return;
    if (caps) p.caps = caps;
    if (tell) { if (tell.on) p.tells.add(tell.gate); else this.peopleTellsNot(tell.gate); }
    if (mute) { if (mute.on) p.muted.add(mute.person); else p.muted.delete(mute.person); }
    // The confirmation holds for the gate as it was marked (its rev): a gate
    // set up again or changed needs the owner's confirmation again (a rename,
    // a put-right or a Buttons save moves it to the new rev: peopleAfterCommit).
    if (auto) { if (auto.on) p.autoClose[auto.gate] = auto.rev; else delete p.autoClose[auto.gate]; }
    p.settingsAt = msg.at;
    this.peopleSave();
    this.log('info', 'people: settings changed');
    this.peoplePublishState();
    this.peopleGatesChanged(before);
    if (tell) this.peopleStatesLook();
  },

  /** zigdash/people/set from away: off, lower caps, withdraw auto-close, tell no more, or a mute; never on. */
  peopleSetAway(msg) {
    const p = peopleState(this);
    if (msg.dir !== 'c' || typeof msg.at !== 'number' || !Number.isFinite(msg.at)) return;
    let body = msg.payload;
    if (typeof body === 'string') { try { body = JSON.parse(body); } catch (_) { return; } }
    if (!body || typeof body !== 'object') return;
    if (body.off === true) {
      // Off is the safe direction: taken whatever the order, except a copy of one already applied.
      if (p.servicePub) this.peopleOff(Math.max(msg.at, p.setAt + 1));
      return;
    }
    if (msg.at > p.settingsAt) this.peopleSettings({ ...body, at: msg.at }, true);
  },

  /** A gate People may take: an OPEN input, or a sensor and the owner's auto-close confirmation. */
  peopleCan(key, gate) {
    if (!gate) return false;
    return gate.input === 'open' || (gateHasSensor(gate) && Number.isInteger(gate.rev) && peopleState(this).autoClose[key] === gate.rev);
  },

  /** The confirmed gates People may take now: the state's autoClose list. */
  peopleHeld() {
    const gates = gatesState(this).gates;
    return Object.keys(peopleState(this).autoClose).filter((k) => this.peopleCan(k, gates.get(k)));
  },

  /**
   * After the outermost gate commit (docs/design/people-invite-simple.md step
   * A4): [old] is the gates Map before it, [marked] the gates a setup step
   * marked or removed in it, [before] and [held] peopleGatesKey's and
   * peopleHeld's from before it (undefined and null when unread). A
   * confirmation stays only while it holds: one at a gate's old rev moves to
   * the new one when peopleCarries says so, while People is off too (off
   * keeps the confirmations); any other goes (the gate gone, new in this
   * commit, set up again or changed, or at a rev it no longer has), so a
   * gate set up from scratch whose rev comes round to the same number is
   * never taken as confirmed (the no-file adopt: peopleAfterAdopt). A failed
   * save leaves the file as it was. Never throws.
   */
  peopleAfterCommit(old, marked, before, held) {
    const p = peopleState(this);
    try {
      const now = gatesState(this).gates;
      let changed = false;
      for (const [key, rev] of Object.entries(p.autoClose)) {
        const was = old.get(key), is = now.get(key);
        if (was && is && !marked.has(key) && was.rev === is.rev && rev === is.rev) continue;
        if (was && is && rev === was.rev && was.rev !== is.rev && Number.isInteger(is.rev) && peopleCarries(was, is, marked.has(key))) {
          p.autoClose[key] = is.rev;
        } else {
          delete p.autoClose[key];
        }
        changed = true;
      }
      for (const key of [...p.tells]) if (old.has(key) && !now.has(key)) { this.peopleTellsNot(key); changed = true; } // removed: another one later starts without
      if (changed) {
        try { this.peopleSave(); } catch (e) { this.log('warning', `people: save: ${e && e.message}`); }
      }
      if (p.servicePub && JSON.stringify(this.peopleHeld()) !== JSON.stringify(held)) {
        try { this.peoplePublishState(); } catch (e) { this.log('warning', `people: state: ${e && e.message}`); }
      }
    } catch (e) { this.log('warning', `people: gates: ${e && e.message}`); }
    this.peopleGatesChanged(before);
    this.peopleStatesLook();
  },

  /** After the no-file adopt: every confirmation goes (gatesAdopt above), saved and told. Never throws. */
  peopleAfterAdopt() {
    const p = peopleState(this);
    try {
      if (!Object.keys(p.autoClose).length) return;
      p.autoClose = {};
      try { this.peopleSave(); } catch (e) { this.log('warning', `people: save: ${e && e.message}`); }
      if (p.servicePub) {
        try { this.peoplePublishState(); } catch (e) { this.log('warning', `people: state: ${e && e.message}`); }
      }
    } catch (e) { this.log('warning', `people: gates: ${e && e.message}`); }
  },

  peoplePublishState() {
    const p = peopleState(this);
    const r = this.remote;
    let body = { v: 1, on: false };
    if (p.servicePub) {
      const enginePub = this.peoplePair().pub;
      const phones = this.peoplePhones();
      p.phonesSent = JSON.stringify(phones);
      body = { v: 1, on: true, enginePub, caps: p.caps, autoClose: this.peopleHeld(), phones };
      if (p.tells.size) body.tells = [...p.tells];
      if (r && r.key) body.sealed = seal(r.key, { enginePub, at: Date.now(), dir: 's' }).toString('base64');
    }
    this.publishFull(PEOPLE_STATE, JSON.stringify(body), true, false);
  },

  peopleSubscribe() {
    const r = this.remote;
    if (this.remoteOpen(r) && r.connected && peopleState(this).servicePub) r.client.subscribe(`${r.prefix}/svc/c`, { qos: 1, nl: true });
  },

  /** A message on homes/<id>/svc/c: checked, then handed on, else dropped. */
  peopleDown(payload, packet) {
    const p = peopleState(this);
    const drop = (why) => {
      p.dropped++;
      this.log('debug', `people: dropped (${why})`);
    };
    if (!p.servicePub) return drop('off');
    if (packet && packet.retain) return drop('retained');
    const t = Date.now();
    p.tokens = Math.min(PEOPLE_IN_BURST, p.tokens + (Math.max(0, t - p.tokensAt) / 1000) * PEOPLE_IN_PER_SECOND); // a clock stepped back adds none
    p.tokensAt = t;
    if (p.tokens < 1) {
      // Until the relay lets only the verifier post on svc/c (P8), a flood
      // from another relay member can crowd the verifier out: say so.
      if (t - (p.rateWarnedAt || 0) > 60000) {
        p.rateWarnedAt = t;
        this.log('warning', 'people: svc messages dropped for rate (a flood on the relay?)');
      }
      return drop('rate');
    }
    p.tokens -= 1;
    if (!p.serviceKey) p.serviceKey = peoplePublicKey(p.servicePub);
    const msg = peopleOpen(p.serviceKey, payload);
    if (!msg) return drop('signature');
    if (msg.v !== 1 || !PEOPLE_DOWN.has(msg.t)) return drop('type');
    const now = Date.now();
    if (typeof msg.at !== 'number' || !Number.isFinite(msg.at) || Math.abs(now - msg.at) > PEOPLE_MAX_AGE_MS) return drop('age');
    if (msg.at < p.startedAt) return drop('before start');
    if (msg.t === 'press' && Math.abs(now - msg.at) > PEOPLE_PRESS_AGE_MS) return drop('press age');
    if (typeof msg.n !== 'string' || !PEOPLE_NONCE_RE.test(msg.n)) return drop('nonce');
    for (const [n, at] of p.nonces) {
      if (now - at <= PEOPLE_NONCE_KEEP_MS && p.nonces.size <= PEOPLE_NONCE_MAX) break;
      p.nonces.delete(n);
    }
    if (p.nonces.has(msg.n)) return drop('replay');
    p.nonces.set(msg.n, now);
    const body = msg.b && typeof msg.b === 'object' && !Array.isArray(msg.b) ? msg.b : {};
    if (msg.t === 'ping') return this.peoplePing(msg.n, body.taps === true);
    if (msg.t === 'state?') return this.peopleStateAsk(msg.n, body);
    if (msg.t === 'notice') return this.peopleNoticeIn(body);
    return this.peoplePress(body, (answer) => this.peopleUp('result', { re: msg.n, ...answer }));
  },

  /** Up on homes/<id>/svc/s, signed with the Engine's key; never retained, dropped while the relay is away. */
  peopleUp(type, body) {
    const r = this.remote;
    if (!this.remoteOpen(r) || !r.connected) return;
    const crypto = require('crypto');
    // Strictly increasing per Engine: a pong and a gates push in the same
    // millisecond never tie in the verifier's `at` order.
    const p = peopleState(this);
    p.upAt = Math.max(Date.now(), (p.upAt || 0) + 1);
    const msg = { v: 1, t: type, at: p.upAt, n: peopleB64(crypto.randomBytes(16)), b: body };
    r.client.publish(`${r.prefix}/svc/s`, peopleSign(this.peoplePair().priv, msg), { qos: 1, retain: false });
  },

  peoplePing(nonce, taps) {
    const p = peopleState(this);
    const now = Date.now();
    p.taps = taps; // of a ping that gets no answer too: the pushes follow the last one
    if (now - p.lastPing < PEOPLE_PING_GAP_MS) return;
    p.lastPing = now;
    this.peopleUp('pong', { re: nonce, hub: now, gates: this.peopleGates() });
  },

  /**
   * A step-by-step gate with no sensor at all: nobody can tell what a press
   * will do. One with a sensor that isn't learnt yet isn't such a gate, nor
   * one with no name (gateAdopted: what it was can't be read).
   */
  peopleTap(gate) {
    return !!gate && gate.kind === 'relay' && gate.input === 'step' && !gate.sensor && !!gate.name;
  },

  /** The gates the verifier may offer: key, name, input and whether People can take it (a sensor or an OPEN input); `tap` as above; sensor, link and tz of one that tells. */
  peopleGates() {
    const out = [];
    const { taps, tells } = peopleState(this);
    const tz = this.meta && typeof this.meta.timezone === 'string' ? this.meta.timezone.slice(0, 60) : '';
    for (const [key, gate] of gatesState(this).gates) {
      out.push({ key, name: gate.name, input: gate.input, autoClose: gateHasSensor(gate) && this.peopleState().autoClose[key] === gate.rev, people: this.peopleCan(key, gate), ...(taps && this.peopleTap(gate) ? { tap: true } : {}), ...(tells.has(key) ? { sensor: gateHasSensor(gate), link: 'zigbee', ...(tz ? { tz } : {}) } : {}) });
    }
    return out;
  },

  /** The gates People may be offered, as text to compare; null while People is off. */
  peopleGatesKey() {
    return peopleState(this).servicePub ? JSON.stringify(this.peopleGates()) : null;
  },

  /**
   * [before] (peopleGatesKey's) differs from now: `gates` goes up, at once
   * or, within 2 s of the last push, once those 2 s end. Never throws.
   */
  peopleGatesChanged(before) {
    try {
      const p = peopleState(this);
      if (before === null || !p.servicePub || p.pushStopped || p.pushTimer) return;
      if (this.peopleGatesKey() === before) return;
      const since = Date.now() - p.pushAt;
      // A clock set back leaves pushAt ahead: never longer than the 2 s.
      if (since < 0 || since >= PEOPLE_GATES_PUSH_MS) return this.peopleGatesPush();
      p.pushTimer = this.gatesTimeout(() => {
        p.pushTimer = null;
        if (p.servicePub && !p.pushStopped) this.peopleGatesPush();
      }, PEOPLE_GATES_PUSH_MS - since);
    } catch (e) { this.log('warning', `people: gates push: ${e && e.message}`); }
  },

  peopleGatesPush() {
    peopleState(this).pushAt = Date.now();
    this.peopleUp('gates', { gates: this.peopleGates() });
  },

  // ----- the gates that tell (`states`, at the top) -----

  /** A clock that nobody sets, in ms: a hub's own may be hours off until the internet sets it. */
  peopleMono() {
    return performance.now();
  },

  peopleTellsNot(key) {
    const p = peopleState(this);
    p.tells.delete(key);
    p.saw.delete(key);
  },

  /** What each gate that tells reads now; notes since when, where the change was seen. */
  peopleStates() {
    const p = peopleState(this);
    const mono = this.peopleMono();
    const out = [];
    for (const key of p.tells) {
      const gate = gatesState(this).gates.get(key);
      if (!gate) continue;
      const s = gate.sensor;
      const sensor = s ? JSON.stringify([s.ieee, s.property, s.closedValue]) : null;
      const state = this.peopleCounted(gate) ? this.peopleGateState(gate) : 'unknown';
      const was = p.saw.get(key);
      let at = null;
      if (state !== 'unknown' && was && was.sensor === sensor && was.state !== 'unknown') at = was.state === state ? was.at : mono;
      p.saw.set(key, { state, sensor, at });
      const wrong = this.peopleWrong(key, gate);
      out.push({ key, state, ...(at === null ? {} : { since: Date.now() - Math.round(mono - at) }), ...(wrong.length ? { wrong } : {}) });
    }
    return out;
  },

  /** Whether the gate's sensor may be counted on, besides being fresh: not offline, its battery not low. */
  peopleCounted(gate) {
    return gateHasSensor(gate) && !this.peopleOffline(gate.sensor.ieee) && !this.peopleBatteryLow(gate.sensor.ieee);
  },

  peopleBatteryLow(ieee) {
    const entity = this.zigbee.resolveEntity(ieee);
    const seen = entity && this.stateCache && typeof this.stateCache.get === 'function' ? this.stateCache.get(entity) : null;
    return !!seen && ((typeof seen.battery === 'number' && seen.battery < PEOPLE_BATTERY_LOW) || seen.battery_low === true);
  },

  /**
   * Whether Zigbee2MQTT says that a device is offline: its <name>/availability, `{"state":"offline"}` or `offline`, as it keeps
   * it itself. It said so before this Engine started, too: then only a change is published again.
   * Of a sensor on a battery it says so by its defaults after 25 hours of silence.
   */
  peopleOffline(ieee) {
    const entity = this.zigbee.resolveEntity(ieee), kept = this.mqtt.retainedMessages;
    const said = entity && kept && kept[`${this.base()}/${entity.name}/availability`];
    return !!said && !gateOnline(said.payload);
  },

  /** What is wrong at the gate [key], as at the top of this file; [] when nothing is known to be. */
  peopleWrong(key, gate) {
    const sensor = gate.sensor && gate.sensor.ieee;
    return [this.peopleOffline(key) && 'relay', sensor && this.peopleOffline(sensor) && 'sensor', sensor && this.peopleBatteryLow(sensor) && 'battery'].filter(Boolean);
  },

  /**
   * Looks at the gates that tell, and sends `states` when it is due: [connected]
   * (nothing was said yet on this connection), a change, or 60 s since the last.
   * Looks again by itself when it may be due next or a sensor gets too old, also
   * while the relay is away, so `since` stays right. Never throws.
   */
  peopleStatesLook(connected) {
    const p = peopleState(this);
    try {
      if (!p.servicePub || p.pushStopped || (!p.tells.size && p.told === null)) return;
      clearTimeout(p.tellTimer);
      p.tellTimer = null;
      const up = this.remoteOpen(this.remote) && this.remote.connected;
      if (connected || !up) p.told = null;
      const gates = this.peopleStates();
      if (!gates.length && p.told === null) return; // and one last empty list when the last of them stops
      const text = JSON.stringify(gates.map((g) => [g.key, g.state, g.wrong]));
      const ago = this.peopleMono() - p.toldAt;
      let next = PEOPLE_TELL_MS;
      if (up && text === p.told && ago < PEOPLE_TELL_MS) next = PEOPLE_TELL_MS - ago;
      else if (up && ago < PEOPLE_TELL_GAP_MS) next = PEOPLE_TELL_GAP_MS - ago;
      else if (up) {
        p.toldAt = this.peopleMono();
        p.told = gates.length ? text : null;
        this.peopleUp('states', { gates });
        if (!gates.length) return;
      }
      for (const { key, state } of gates) {
        if (state !== 'unknown') next = Math.min(next, this.gatesSensorLeft(gatesState(this).gates.get(key).sensor.ieee) + 1);
      }
      p.tellTimer = this.gatesTimeout(() => this.peopleStatesLook(), Math.max(1, Math.ceil(next)));
    } catch (e) { this.log('warning', `people: states: ${e && e.message}`); }
  },

  /**
   * state? {gate}: open, closed or unknown, within the limits at the top of
   * this part; past them {unavailable: true}.
   */
  peopleStateAsk(nonce, body) {
    const p = peopleState(this);
    const key = typeof body.gate === 'string' ? body.gate : null;
    if (!this.peopleStateSpend()) return this.peopleUp('state', { re: nonce, gate: key, unavailable: true });
    const gate = key ? gatesState(this).gates.get(key) : null;
    // A gate People may not take is unknown here too: a stale list can't tell its state.
    if (!gate || !this.peopleCan(key, gate)) return this.peopleUp('state', { re: nonce, gate: key, unknownGate: true });
    this.peopleUp('state', { re: nonce, gate: key, state: this.peopleGateState(gate) });
  },

  /**
   * One answer that tells something about the gate's state (a state? answer,
   * or a press refused as may_be_open or busy): free for 60 s after an
   * accepted press, else from the budget (one per 10 s, 50 a day). False
   * when the budget is spent.
   */
  peopleStateSpend() {
    const p = peopleState(this);
    const now = Date.now();
    if (p.lastPressAt && now - p.lastPressAt >= 0 && now - p.lastPressAt <= PEOPLE_STATE_FREE_MS) return true;
    p.stateLog = p.stateLog.filter((at) => now - at < PEOPLE_DAY_MS);
    const last = p.stateLog[p.stateLog.length - 1];
    if (p.stateLog.length >= PEOPLE_STATE_PER_DAY || (last !== undefined && now - last < PEOPLE_STATE_GAP_MS)) return false;
    p.stateLog.push(now);
    try { this.peopleSave(); } catch (e) { this.log('warning', `people: save: ${e && e.message}`); }
    return true;
  },

  /** open, closed or unknown, from the gate's sensor as the guards see it (fresh or not). */
  peopleGateState(gate) {
    if (!gateHasSensor(gate)) return 'unknown';
    const s = gate.sensor;
    const v = gatesState(this).sensors.get(`${s.ieee}|${s.property}`);
    if (v === undefined || v === null || !this.gatesSensorFresh(s.ieee)) return 'unknown';
    return v === s.closedValue ? 'closed' : 'open';
  },

  /**
   * notice: fixed fields only (an ownership or owner-phone move, or a move's
   * cancel); free text is refused, so it can't carry a message to phish with.
   */
  peopleNoticeIn(body) {
    const keys = Object.keys(body).sort().join(',');
    const ok = typeof body.effective === 'number' && Number.isFinite(body.effective) && (
      (body.kind === 'owner_move' && keys === 'effective,kind,masked') ||
      (body.kind === 'owner_phone' && keys === 'effective,kind') ||
      (body.kind === 'move_cancelled' && (keys === 'effective,kind' || keys === 'effective,kind,masked'))) &&
      (!('masked' in body) || (typeof body.masked === 'string' && PEOPLE_MASKED_RE.test(body.masked)));
    if (!ok) {
      peopleState(this).dropped++;
      return;
    }
    this.peopleNotice({ kind: body.kind, ...('masked' in body ? { masked: body.masked } : {}), effective: body.effective });
  },

  /**
   * A move or a move's cancel from the verifier: kept, logged, and told to
   * every full-home phone (never muted). A cancel is told only for a move
   * that was; a cancel for a move still waiting drops it instead.
   */
  peopleNotice(notice) {
    const p = peopleState(this);
    p.notices.push({ ...notice, at: Date.now() });
    if (p.notices.length > 20) p.notices.shift();
    this.log('info', `people: notice ${notice.kind}`);
    const kind = PEOPLE_NOTICE_KINDS[notice.kind];
    if (!kind) return;
    const entry = { kind, ...(notice.masked !== undefined ? { masked: notice.masked } : {}), effective: notice.effective };
    const key = peopleMoveKey(entry);
    if (kind === 'cancel') {
      const waiting = p.movePending.findIndex((m) => m.kind !== 'cancel' && peopleMoveKey(m) === key);
      if (waiting >= 0) {
        // Nobody heard of it yet: nobody hears of either.
        p.movePending.splice(waiting, 1);
        try { this.peopleSave(); } catch (e) { this.log('warning', `people: save: ${e && e.message}`); }
        return;
      }
      if (!p.moveTold.has(key) || p.cancelTold.has(key) || p.movePending.some((m) => m.kind === 'cancel' && peopleMoveKey(m) === key)) return;
    } else if (p.moveTold.has(key) || p.movePending.some((m) => m.kind !== 'cancel' && peopleMoveKey(m) === key)) {
      // The same move again tells nobody; every new one is told, never
      // limited, so a harmless move can't hide a real one behind it.
      return;
    }
    p.movePending.push(entry);
    if (p.movePending.length > PEOPLE_MOVES_MAX) {
      p.movePending.shift(); // never a move with its cancel behind it: a cancel waits only for a move told
      this.log('warning', `people: ${PEOPLE_MOVES_MAX} notices waiting: the oldest was dropped`);
    }
    if (!this.peopleMovesTell(true)) {
      try { this.peopleSave(); } catch (e) { this.log('warning', `people: save: ${e && e.message}`); }
    }
  },

  /**
   * The ownership moves waiting, told once they can be (from the notice and
   * every clock tick). A move counts as told only when handed to the alerts
   * flow; until then it waits, in the file. [arrived]: from the notice (logs
   * the wait once). Returns whether any was told (the file then saved).
   */
  peopleMovesTell(arrived) {
    const p = peopleState(this);
    if (!p.movePending.length) return false;
    if (!this.peopleCanTell()) {
      if (arrived) this.log('info', `people: ${PEOPLE_MOVE_KINDS[p.movePending.at(-1).kind]} waits for the alerts flow and a phone with notices on`);
      return false;
    }
    const moves = p.movePending.splice(0);
    for (const move of moves) {
      const key = peopleMoveKey(move);
      const told = move.kind === 'cancel' ? p.cancelTold : p.moveTold;
      told.set(key, Date.now());
      if (told.size > PEOPLE_TOLD_MAX) told.delete(told.keys().next().value);
      const fields = { ...(move.masked !== undefined ? { masked: move.masked } : {}), effective: move.effective };
      this.peopleTell(PEOPLE_MOVE_KINDS[move.kind], fields);
    }
    try { this.peopleSave(); } catch (e) { this.log('warning', `people: save: ${e && e.message}`); }
    return true;
  },

  /** The phones map's phones with gate notices on: [{id, n?}], the ones a People notice goes to. */
  peoplePhones() {
    const out = [];
    for (const [id, ph] of gatesState(this).hist.phones) if (ph.notify && ph.alerts) out.push({ id, ...(ph.n ? { n: ph.n } : {}) });
    return out;
  },

  /** The Alerts ids of the phones with gate notices on, each once. */
  peopleTo() {
    const to = [];
    for (const ph of gatesState(this).hist.phones.values()) if (ph.notify && ph.alerts && !to.includes(ph.alerts)) to.push(ph.alerts);
    return to;
  },

  /** Whether a notice could go out now: a phone to tell, the alerts flow active and Alerts set up. */
  peopleCanTell() {
    const f = this.flowState && this.flowState.alerts;
    return !gatesState(this).hist.stopped && !!(f && f.active && f.store.cfg) && this.peopleTo().length > 0;
  },

  /**
   * A People notice to every phone with gate notices on, one phone at a time
   * through the Alerts flow's push (onlyPhone: never ntfy or Pushover), from
   * a timer as gatesNotice does; skipped with a log line while the alerts
   * flow is passive or Alerts aren't set up. [fields]: the kind's own.
   */
  peopleTell(kind, fields, gate) {
    const h = gatesState(this).hist;
    if (h.stopped) return;
    const to = this.peopleTo();
    if (!to.length) return;
    this.gatesTimeout(() => {
      if (h.stopped) return;
      const f = this.flowState && this.flowState.alerts;
      const cfg = f && f.active ? f.store.cfg : null;
      if (!cfg) {
        this.log('info', `people: ${kind} not sent: ${f && f.active ? 'Alerts are not set up on this hub' : 'the alerts flow is passive'}`);
        return;
      }
      const payload = {
        v: 1, kind, connection: cfg.connection || null, home: cfg.home, device: gate ? gate.ieee : null, name: gate ? gate.name : null,
        cleared: false, value: null, at: this.clock().toISOString(), ...fields,
      };
      for (const onlyPhone of to) {
        try { this.deliver('alerts', 'push', { onlyPhone, payload }); } catch (e) { this.log('warning', `people: ${kind}: ${e && e.message}`); }
      }
    }, 0);
  },

  /**
   * From the clock tick: at the Home's 20:00 (or the first tick after it
   * that day), once a day, the digest of the last 24 h when it had any
   * service press, cap refusal or limited state answer. Never muted. The
   * day is kept in the file, so a restart doesn't send it again; while it
   * can't go out (the alerts flow passive, no phone), the day stays open.
   */
  peopleDigestTick() {
    const p = peopleState(this);
    const parts = localParts(this.clock(), this.meta && this.meta.timezone);
    if (parts.hhmm < PEOPLE_DIGEST_AT || p.digestOn === parts.date) return;
    const now = Date.now();
    const day = (at) => now - at >= 0 && now - at < PEOPLE_DAY_MS;
    const counts = new Map();
    const of = (key) => counts.get(key) || counts.set(key, { presses: 0, capHits: 0 }).get(key);
    for (const [key, at] of p.sent) if (day(at)) of(key).presses++;
    for (const hit of p.capHits) if (day(hit.at)) of(hit.gate).capHits++;
    const stateAnswers = p.stateLog.filter(day).length;
    if (!counts.size && !stateAnswers) { p.digestOn = parts.date; return; } // nothing to tell: the day is taken in memory only
    if (!this.peopleCanTell()) return; // tried again on the next tick
    p.digestOn = parts.date;
    try { this.peopleSave(); } catch (e) { this.log('warning', `people: save: ${e && e.message}`); }
    const gates = gatesState(this).gates;
    this.peopleTell('peopleDigest', {
      gates: [...counts].map(([key, c]) => ({ device: key, name: (gates.get(key) || {}).name || null, ...c })),
      stateAnswers,
    });
  },

  peopleState() { return peopleState(this); },

  /**
   * A service press {gate, id, at (of the tap, in hub time from the
   * verifier's ping), expect?, person?, name?}: answered {id, ok:true, hub}
   * or {id, why}.
   */
  peoplePress(body, answer) {
    const id = typeof body.id === 'string' && PEOPLE_ID_RE.test(body.id) ? body.id : null;
    if (!id) return answer({ id: null, why: 'bad' });
    const p0 = peopleState(this);
    for (const [k, v] of p0.pressIds) { if (Date.now() - v.at <= 10 * 60000 && p0.pressIds.size <= 1000) break; p0.pressIds.delete(k); }
    const seen = p0.pressIds.get(id);
    if (seen) { if (seen.answer) answer(seen.answer); return undefined; } // the same press asked again: its answer, never a second press
    const first = { at: Date.now(), answer: null };
    p0.pressIds.set(id, first);
    const reply = answer;
    answer = (a) => { first.answer = a; reply(a); };
    const any = body.expect === 'any';
    if (body.expect !== undefined && body.expect !== 'closed' && !any) return answer({ id, why: 'refused' });
    const key = typeof body.gate === 'string' ? body.gate : null;
    const gate = key ? gatesState(this).gates.get(key) : null;
    // As the gate is now: one that got a sensor meanwhile is never pressed unseen.
    if (any && !this.peopleTap(gate)) return answer({ id, why: 'refused' });
    if (!any && !this.peopleCan(key, gate)) return answer({ id, why: 'not_people' });
    const p = peopleState(this);
    const now = Date.now();
    // Times ahead of the clock (it was set back) stay counted, up to a day ahead.
    const times = (p.presses.get(key) || []).filter((at) => now - at < PEOPLE_DAY_MS && at - now < PEOPLE_DAY_MS);
    p.presses.set(key, times);
    const lastHour = times.filter((at) => now - at < PEOPLE_HOUR_MS).length;
    if (lastHour >= p.caps.hour || times.length >= p.caps.day) {
      p.capHits = p.capHits.filter((hit) => now - hit.at >= 0 && now - hit.at < PEOPLE_DAY_MS);
      p.capHits.push({ gate: key, at: now });
      if (p.capHits.length > PEOPLE_CAP_HITS_MAX) p.capHits.shift();
      this.log('warning', `people: ${gate.name}: the cap refused a press`);
      // One notice per gate an hour, however often the cap refuses; taken as
      // told only when it can go out, else the next refusal tries again.
      const told = p.capNoticeAt.get(key);
      const tell = (told === undefined || now - told < 0 || now - told >= PEOPLE_HOUR_MS) && this.peopleCanTell();
      if (tell) {
        for (const [k, at] of p.capNoticeAt) if (now - at < 0 || now - at >= PEOPLE_HOUR_MS) p.capNoticeAt.delete(k);
        p.capNoticeAt.set(key, now);
      }
      if (tell || now - p.capSavedAt < 0 || now - p.capSavedAt >= PEOPLE_CAP_SAVE_MS) {
        p.capSavedAt = now;
        try { this.peopleSave(); } catch (e) { this.log('warning', `people: save: ${e && e.message}`); }
      }
      if (tell) this.peopleTell('peopleCapReached', {}, gate);
      return answer({ id, why: 'limit' });
    }
    // A step-by-step gate pressed in the last minute (by anyone) may be
    // moving with its sensor still reading closed: a second ON would stop it.
    // With no sensor (any) stopping it is what the press may be for: gatesPress's 3 s.
    const sinceAny = now - (gatesState(this).lastPress.get(key) || 0);
    if (!any && gate.input !== 'open' && sinceAny >= 0 && sinceAny < PEOPLE_AFTER_PRESS_MS) {
      return answer({ id, why: this.peopleStateSpend() ? 'busy' : 'refused' });
    }
    const person = typeof body.person === 'string' && PEOPLE_ID_RE.test(body.person) ? body.person : null;
    const r = {
      id,
      at: body.at,
      expect: any ? 'any' : 'closed',
      from: person ? peoplePhoneId(body.person) : 'people',
      // The press log's own bound (gateName: 24 units), before the press, its log and the tell.
      n: typeof body.name === 'string' ? gateName(body.name.replace(PEOPLE_NAME_STRIP, '')) : undefined,
      h: 'people',
    };
    p.own.add(r);
    this.gatesPress(key, r, (why) => {
      // An ON went out for ok and for not_pressed (no report in time, or
      // replaced): both may have opened the gate, so both count.
      if (!why || why === 'not_pressed') {
        const at = Date.now();
        (p.presses.get(key) || p.presses.set(key, []).get(key)).push(at);
        p.lastPressAt = at;
        p.sent = p.sent.filter(([, t]) => at - t >= 0 && at - t < PEOPLE_DAY_MS);
        p.sent.push([key, at]);
        if (p.sent.length > PEOPLE_SENT_MAX) p.sent.splice(0, p.sent.length - PEOPLE_SENT_MAX);
        try { this.peopleSave(); } catch (e) { this.log('warning', `people: save: ${e && e.message}`); }
        // Every press that may have opened the gate, sensor or not; never
        // its state beyond that. A muted person's press tells nobody.
        const g = gatesState(this).gates.get(key) || gate;
        if (!(person && p.muted.has(person))) this.peopleTell(any ? 'gatePressed' : 'gateOpenedByPerson', { by: r.n || null, via: 'people' }, g);
      }
      // Refusals that tell the gate's state spend the state budget; past it,
      // just "refused", and a may_be_open then also takes a cap slot, so
      // "still open" can't be asked for ever.
      if ((why === 'may_be_open' || why === 'busy') && !this.peopleStateSpend()) {
        if (why === 'may_be_open') {
          (p.presses.get(key) || p.presses.set(key, []).get(key)).push(Date.now());
          try { this.peopleSave(); } catch (_) {}
        }
        return answer({ id, why: 'refused' });
      }
      return answer(why ? { id, why } : { id, ok: true, hub: Date.now() });
    }, true);
    return undefined;
  },
});

ZigDashEngine.people = { PEOPLE_FILE, PEOPLE_KEY_FILE, PEOPLE_SPKI, peopleSign, peopleOpen, peoplePublicKey, peopleHomeHash, peopleCarries };
