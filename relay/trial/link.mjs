// What stands between the Shelly and the trial's broker: it passes on every byte as it is (TLS included), counts them, and can hold
// them back, as a mobile connection does that has frozen: nobody is told, and all of it comes when it goes on.
import net from 'node:net';

/** [to]: {host, port}. freeze('up' | 'down' | 'both', ms); up is from the Shelly. count: the bytes and pieces in each direction since
 * the start, and how often something connected. [delay]: the way between here and the Shelly, for a rehearsal with no real one. */
export function createLink(to, { delay = 0, log = () => {} } = {}) {
  const all = new Set(), count = { up: 0, down: 0, pieces: 0, connections: 0 }, until = { up: 0, down: 0 }, timers = { up: null, down: null };
  const frozen = (dir) => until[dir] > performance.now();
  /** One direction of one connection. What has been read since it froze waits here; the rest waits with the sender. */
  function pipe(dir, from, into) {
    const held = []; let over = false;
    const far = (f) => (delay ? (x) => setTimeout(f, delay, x) : f), [before, after] = dir === 'up' ? [far, (f) => f] : [(f) => f, far]; // it freezes on our side of the way
    const write = after((x) => { if (!into.write(x)) { from.pause(); into.once('drain', () => { if (!frozen(dir)) from.resume(); }); } });
    const end = after(() => { into.end(); setTimeout(() => into.destroy(), 5000).unref(); }); // what was sent last still arrives
    from.on('data', before((x) => { count[dir] += x.length; count.pieces++; if (frozen(dir)) { held.push(x); from.pause(); } else write(x); }));
    from.on('error', () => {});
    from.on('close', before(() => { over = true; if (!frozen(dir)) end(); })); // its end waits like the rest
    return { dir, from, goesOn() { for (const x of held.splice(0)) write(x); if (over) end(); else from.resume(); } };
  }
  const server = net.createServer((a) => {
    const b = net.connect(to), pair = [pipe('up', a, b), pipe('down', b, a)];
    count.connections++; a.setNoDelay(true); b.setNoDelay(true);
    for (const p of pair) { all.add(p); p.from.on('close', () => { if (a.destroyed && b.destroyed) for (const x of pair) all.delete(x); }); }
  });
  server.maxConnections = 64; // the Shelly, the robot and the owner's tile are a handful; the rest of the internet may knock too
  server.on('error', (e) => log(`link: ${e.message}`));
  const thaw = (dir) => { clearTimeout(timers[dir]); until[dir] = 0; for (const p of all) if (p.dir === dir) p.goesOn(); };
  return {
    count,
    listen: (port, host) => new Promise((ok, no) => { server.once('error', no); server.listen(port, host, () => ok(server.address().port)); }),
    freeze(which, ms) {
      for (const dir of which === 'both' ? ['up', 'down'] : [which]) {
        until[dir] = Math.max(until[dir], performance.now() + ms);
        clearTimeout(timers[dir]);
        timers[dir] = setTimeout(() => thaw(dir), until[dir] - performance.now());
      }
    },
    thaw() { thaw('up'); thaw('down'); },
    frozen: () => ['up', 'down'].filter(frozen),
    close() { for (const t of Object.values(timers)) clearTimeout(t); server.close(); for (const p of all) p.from.destroy(); },
  };
}
