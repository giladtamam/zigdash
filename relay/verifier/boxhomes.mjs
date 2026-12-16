// The gates with no hub ("boxes", box.mjs and boxlink.mjs) as Homes of the live server. A box is a row in `homes` of kind 'box', with
// the box's own id and no purchase: no hub login, no phone logins and no role home-<id>, so every /v1/homes/<id>/… route stays shut.
// People see it as any other gate: gates.mjs and press.mjs are given one object (svc) that sends a box's calls to box.mjs and every
// other Home's to the hub's (svc.mjs). Here too: the admin's `boxes add`, and the end of a box with its Home.
