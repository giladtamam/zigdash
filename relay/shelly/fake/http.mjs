// The web address of the stand-in: commands by POST /rpc, with the password as Shelly's docs have it (Authentication, since 2.0.0).
import crypto from 'node:crypto';
import http from 'node:http';
import { sha256 } from './shelly.mjs';

/** Serves [d]. While it restarts (d.away) it cuts every connection. [play]: what a POST /play does, with no password: what would be
 * done by hand to a real one. Returns the server, listening. */
export function serve(d, { port = 0, host = '127.0.0.1', play = null } = {}) {
  const nonces = new Map();            // nonce -> the last count used with it: each count once (docs)
  const passes = (req) => {
    const h = req.headers.authorization ?? '', part = (k) => new RegExp(`(?:^|[ ,])${k}="?([^",]*)`).exec(h)?.[1], { auth } = d.kept;
    const count = parseInt(part('nc'), 16), nonce = part('nonce');
    if (!h.startsWith('Digest ') || !nonces.has(nonce) || !(count > nonces.get(nonce)) || part('username') !== 'admin' || part('realm') !== auth.realm) return false;
    if (part('response') !== sha256(`${auth.ha1}:${nonce}:${part('nc')}:${part('cnonce')}:auth:${sha256(`${req.method}:${req.url}`)}`)) return false;
    nonces.set(nonce, count);
    return true;
  };
  const server = http.createServer((req, res) => {
    const parts = [];
    req.on('data', (x) => parts.push(x));
    req.on('end', () => {
      let b = null; try { b = JSON.parse(Buffer.concat(parts).toString()); } catch { /* below */ }
      if (play && b && req.url === '/play' && req.method === 'POST') { res.writeHead(200, { 'content-type': 'application/json' }); return res.end(JSON.stringify(play(b) ?? null)); }
      if (d.away) return req.socket.destroy();
      if (req.url !== '/rpc' || req.method !== 'POST' || !b) { res.writeHead(404); return res.end('Not Found'); }
      if (d.kept.auth && b.method !== 'Shelly.GetDeviceInfo' && !passes(req)) {
        const nonce = crypto.randomBytes(24).toString('base64');
        nonces.set(nonce, 0);
        res.writeHead(401, { 'www-authenticate': `Digest qop="auth", realm="${d.kept.auth.realm}", nonce="${nonce}", algorithm=SHA-256` });
        return res.end();
      }
      let out;
      try { out = { result: d.rpc(b.method, b.params ?? {}) }; } catch (e) { out = { error: { code: e.code ?? -1, message: e.message } }; }
      res.writeHead(200, { 'content-type': 'application/json' });
      return res.end(JSON.stringify({ id: b.id, src: d.kept.config.mqtt.client_id, ...out }));
    });
  });
  d.forgetNonces = () => nonces.clear(); // with each restart
  return new Promise((ok) => server.listen(port, host, () => ok(server)));
}
