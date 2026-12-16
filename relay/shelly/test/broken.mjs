// node --import ./broken.mjs … : with BROKEN set to a file {file, text}, the server's part is loaded with that fault in it (break.mjs).
import fs from 'node:fs';
import { registerHooks } from 'node:module';
const { file, text } = JSON.parse(fs.readFileSync(process.env.BROKEN, 'utf8'));
registerHooks({ load: (url, context, next) => (url.endsWith(`/relay/verifier/${file}`) ? { format: 'module', source: text, shortCircuit: true } : next(url, context)) });
