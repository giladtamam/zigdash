// The gates with no hub ("boxes", box.mjs and boxlink.mjs) as Homes of the live server. A box is a row in `homes` of kind 'box', with
// the box's own id and no purchase: no hub login, no phone logins and no role home-<id>, so every /v1/homes/<id>/… route stays shut.
// People see it as any other gate: gates.mjs and press.mjs are given one object (svc) that sends a box's calls to box.mjs and every
// other Home's to the hub's (svc.mjs). Here too: the admin's `boxes add`, and the end of a box with its Home.

/** What gates.mjs and press.mjs ask of a Home's hub. */
const CALLS = ['isOn', 'lastPong', 'ping', 'stateOf', 'press'];

/**
 * The boxes' Homes on [db]: [boxLink] is createBoxLink's, [svc] createSvc's.
 */
export function createBoxHomes(db, { boxLink, svc }) {
  const kindOf = db.prepare('select kind from homes where id = ?');
  const isBox = (home) => kindOf.get(String(home))?.kind === 'box';

  return {
    isBox,
    /** svc for gates.mjs and press.mjs: each call, with every argument it was given, to the box or to the hub. */
    svc: Object.fromEntries(CALLS.map((f) => [f, (home, ...rest) => (isBox(home) ? boxLink.boxes.svc : svc)[f](home, ...rest)])),
  };
}
