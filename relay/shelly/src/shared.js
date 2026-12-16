// Both programs. Every way in catches its errors, since one that nobody catches stops a program (docs). What to call is handed
// to the Shelly as "userdata" and comes back with the call. failed() is each program's own.
function fire(f) { try { f(); } catch (e) { failed(e); } }                       // a timer, a new connection
function handle(x, f) { try { f(x); } catch (e) { failed(e); } }                 // a change, an event
function reply(r, code, msg, f) { try { f(r, code); } catch (e) { failed(e); } } // an answer

// What outlives a restart: the program's own store, 12 texts of 1,024 bytes.
function load(name) {                  // null: nothing is there, or nothing that can be read
  let x = null;
  try { x = JSON.parse(Script.storage.getItem(name)); } catch (e) { }
  return x;
}
function store(name, x) {              // says whether it's there now; a store that can't be written doesn't stop the gate
  let s = JSON.stringify(x);
  try { Script.storage.setItem(name, s); } catch (e) { }
  return Script.storage.getItem(name) === s;
}
