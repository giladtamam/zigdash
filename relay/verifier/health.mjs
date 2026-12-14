// The verifier's private deep check, the admin command `health check`
// (cli.mjs health check --json; deploy/monitor.sh runs it as the check
// `verifier`): the database answers, each MQTT client the verifier keeps is
// connected, and the People key is loaded. /v1/health stays the public
// "it runs" answer it always was.

/** How long a client may be without its connection before it counts as down: a broker restart stays quiet. */
export const DOWN_AFTER_MS = 30000;

/**
 * The connections of the MQTT clients [names], as each client's own events
 * report them (set). A client counts as down only [downAfterMs] after it lost
 * its connection, or after start() when it never had one.
 */
export function createClientWatch(names, { now = Date.now, downAfterMs = DOWN_AFTER_MS } = {}) {
  const links = new Map();
  /** Every client not connected yet, counted from now: at verifier start. */
  function start() {
    const at = now();
    for (const name of names) links.set(name, { up: false, since: at });
  }
  start();
  return {
    start,
    /** [name]'s connection came up (true) or was lost (false); the same again changes nothing. */
    set(name, up) {
      const link = links.get(name);
      if (!link || link.up === up) return;
      link.up = up;
      link.since = now();
    },
    /** {name: whether it counts as connected}, in [names]' order. */
    report() {
      const at = now();
      return Object.fromEntries(names.map((name) => {
        const { up, since } = links.get(name);
        return [name, up || at - since < downAfterMs];
      }));
    },
  };
}
