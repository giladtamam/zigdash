// The web address of the stand-in: commands by POST /rpc, with the password as Shelly's docs have it (Authentication, since 2.0.0), and
// a new connection for each (RPC Channels). One that left the factory with firmware 2.0.0 or later has a certificate of Shelly's own
// making, and sends whoever asks over HTTP on to HTTPS (Sys, Enhanced Security).
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import https from 'node:https';
import os from 'node:os';
import path from 'node:path';
import { sha256 } from './shelly.mjs';

/** A certificate with its key, in one text, that nobody could check. Needs openssl. */
export function certificate() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'shelly-web-')), files = ['key.pem', 'crt.pem'].map((n) => path.join(dir, n));
  try {
    execFileSync('openssl', ['req', '-x509', '-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:prime256v1', '-nodes', '-days', '30', '-subj', '/CN=shelly', '-keyout', files[0], '-out', files[1]], { stdio: 'ignore' });
    return files.map((f) => fs.readFileSync(f, 'utf8')).join('');
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
}

/** Serves [d]. While it restarts (d.away) it cuts every connection. [play]: what a POST /play does, with no password: what would be
 * done by hand to a real one. [secure]: a certificate() to speak HTTPS with; over HTTP it answers [sends] then, and names itself
 * [name], as the docs say neither. [heard](over HTTPS or not, what came). {port, web: its HTTPS server, close}, listening. */
export async function serve(d, { port = 0, host = '127.0.0.1', play = null, secure = null, sends = 302, name = 'shelly1g4-0123456789ab.local', heard = () => {} } = {}) {
  const nonces = new Map();            // nonce -> the last count used with it: each once (docs), and here none left out
  const passes = (req) => {
    const h = req.headers.authorization ?? '', part = (k) => new RegExp(`(?:^|[ ,])${k}="?([^",]*)`).exec(h)?.[1], { auth } = d.kept;
    const count = parseInt(part('nc'), 16), nonce = part('nonce');
    if (!h.startsWith('Digest ') || !nonces.has(nonce) || count !== nonces.get(nonce) + 1 || part('username') !== 'admin' || part('realm') !== auth.realm) return false;
    if (part('response') !== sha256(`${auth.ha1}:${nonce}:${part('nc')}:${part('cnonce')}:auth:${sha256(`${req.method}:${req.url}`)}`)) return false;
    nonces.set(nonce, count);
    return true;
  };
  const answer = (over) => (req, res) => {
    const parts = [], say = (status, body, headers = {}) => { res.writeHead(status, { connection: 'close', ...headers }); res.end(body); }, json = (x) => say(200, JSON.stringify(x), { 'content-type': 'application/json' });
    req.on('data', (x) => parts.push(x));
    req.on('end', () => {
      const text = Buffer.concat(parts).toString(); let b = null; try { b = JSON.parse(text); } catch { /* below */ }
      if (play && b && req.url === '/play' && req.method === 'POST') return json(play(b) ?? null);
      if (d.away) return req.socket.destroy();
      heard(over, text);
      if (web && !over) return say(sends, '', { location: `https://${name}:${web.address().port}${req.url}` });
      if (req.url !== '/rpc' || req.method !== 'POST' || !b) return say(404, 'Not Found');
      if (d.kept.auth && b.method !== 'Shelly.GetDeviceInfo' && !passes(req)) {
        const nonce = crypto.randomBytes(24).toString('base64');
        nonces.set(nonce, 0);
        return say(401, '', { 'www-authenticate': `Digest qop="auth", realm="${d.kept.auth.realm}", nonce="${nonce}", algorithm=SHA-256` });
      }
      let out;
      try { out = { result: d.rpc(b.method, b.params ?? {}) }; } catch (e) { out = { error: { code: e.code ?? -1, message: e.message } }; }
      return json({ id: b.id, src: d.kept.config.mqtt.client_id, ...out });
    });
  };
  d.forgetNonces = () => nonces.clear(); // with each restart
  const web = secure && https.createServer({ key: secure, cert: secure }, answer(true)), plain = http.createServer(answer(false)), all = [web, plain].filter(Boolean);
  for (const [s, at] of [[web, 0], [plain, port]]) if (s) await new Promise((ok, no) => { s.once('error', no); s.listen(at, host, ok); });
  return { port: plain.address().port, web, close() { for (const s of all) { s.close(); s.closeAllConnections(); } } };
}
