// ZigDash all-Z2M, the end-to-end proof (docs/design/plus-all-z2m.md): the real
// Zigbee2MQTT with its real `frontend` extension on a real 127.0.0.1 port,
// connected to a real broker, with the built ZigDash Engine loaded from
// external_extensions/ as on a hub. It serves until told to stop; the app's own
// page client talks to it from test/mqtt/page_door_real_z2m_test.dart, which
// copies this file into a Zigbee2MQTT checkout (test/zd-serve/) and starts it.
//
// Only the radio (zigbee-herdsman), the data folder and the logger are
// Zigbee2MQTT's test mocks. The web socket, the HTTP server, mqtt.js, the
// timers, the controller, every extension and the Engine are the real ones.
//
//   ZIGDASH_SERVE_PORT   the page's port on 127.0.0.1
//   ZIGDASH_SERVE_MQTT   the broker, mqtt://127.0.0.1:<port>
//   ZIGDASH_SERVE_READY  written (the data folder's path) once the page is up
//   ZIGDASH_SERVE_STOP   the page stops when this file appears
//   ZIGDASH_ENGINE       the Engine to load at start; empty: none
// biome-ignore assist/source/organizeImports: import mocks first
import {expect, it, vi} from "vitest";
import * as data from "../mocks/data";
import "../mocks/logger";
import "../mocks/zigbeeHerdsman";

import fs from "node:fs";
import path from "node:path";
import {Controller} from "../../lib/controller";
import * as settings from "../../lib/util/settings";

const PORT = Number(process.env.ZIGDASH_SERVE_PORT || 0);
const MQTT = process.env.ZIGDASH_SERVE_MQTT || "";
const READY = process.env.ZIGDASH_SERVE_READY || "";
const STOP = process.env.ZIGDASH_SERVE_STOP || "";
const ENGINE = process.env.ZIGDASH_ENGINE || "";
// Never left behind: the page closes by itself when nobody stops it.
const MAX_MS = 4 * 60 * 1000;

it.skipIf(!PORT || !MQTT || !READY || !STOP)(
    "serves Zigbee2MQTT's page with the ZigDash Engine until told to stop",
    async () => {
        data.writeDefaultConfiguration();
        data.writeDefaultState();
        settings.reRead();
        settings.set(["frontend"], {enabled: true, port: PORT, host: "127.0.0.1"});
        settings.set(["mqtt", "server"], MQTT);
        const extensions = path.join(data.mockDir, "external_extensions");
        fs.rmSync(extensions, {recursive: true, force: true});
        if (ENGINE) {
            fs.mkdirSync(extensions, {recursive: true});
            fs.copyFileSync(ENGINE, path.join(extensions, "zigdash-engine.js"));
        }
        // No gates: without the file the Engine holds rule commands back for 5 s.
        fs.writeFileSync(path.join(data.mockDir, "zigdash-gates.json"), JSON.stringify({v: 1, gates: {}, removed: {}, pin: null}));
        const controller = new Controller(vi.fn(), vi.fn());
        await controller.start();
        try {
            fs.writeFileSync(READY, data.mockDir);
            const until = Date.now() + MAX_MS;
            while (!fs.existsSync(STOP) && Date.now() < until) await new Promise((r) => setTimeout(r, 100));
            expect(fs.existsSync(STOP), "stopped by its caller, not by the clock").toBe(true);
        } finally {
            await controller.stop();
        }
    },
    MAX_MS + 30000,
);
