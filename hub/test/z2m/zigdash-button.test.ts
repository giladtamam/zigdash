// ZigDash B1: a virtual SONOFF SNZB-01P gate button inside the real Zigbee2MQTT.
//
// run.sh copies this file into a Zigbee2MQTT checkout (test/zigdash/) and runs
// it on Zigbee2MQTT's own test mocks. The radio (zigbee-herdsman), the broker,
// the clock, sleep and the logger are fake. The controller, every extension, the device definitions and
// converters (zigbee-herdsman-converters) and the built ZigDash Engine, loaded
// from external_extensions/ like on a hub, are the real ones.
//
// The button is the paired state of a real SNZB-01P: model SNZB-01P by SONOFF,
// endpoint 1, genOnOff and genPowerCfg bound to the coordinator only. A
// gesture is the ZCL command the button sends (lib/ewelink.ts ewelinkAction):
// Toggle for a click, On for a double click, Off for a long press. The relay is
// a SONOFF MINI-ZBD (the bench relay); the sensor is a SONOFF SNZB-04.
//
// "Pressed" is always what reached the relay: its genOnOff commands.
// biome-ignore assist/source/organizeImports: import mocks first
import {afterEach, beforeEach, describe, expect, it, vi} from "vitest";
import * as data from "../mocks/data";
import {mockLogger} from "../mocks/logger";
import {events as mockMQTTEvents, mockMQTTPublishAsync} from "../mocks/mqtt";
import * as mockSleep from "../mocks/sleep";
import {flushPromises} from "../mocks/utils";
import {Device, devices, Endpoint, events as mockZHEvents, returnDevices} from "../mocks/zigbeeHerdsman";

import fs from "node:fs";
import path from "node:path";
import {InterviewState} from "zigbee-herdsman/dist/controller/model/device";
import {Controller} from "../../lib/controller";
import * as settings from "../../lib/util/settings";

const ENGINE = process.env.ZIGDASH_ENGINE as string;
const FIXTURES = process.env.ZIGDASH_FIXTURES || "";
const Z2M_VERSION = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "..", "package.json"), "utf8")).version as string;

const BTN = "0x00124b0029b10b01";
const RELAY = "0x00124b0029b10a01";
const SENSOR = "0x00124b0029b10c01";
const BTN_NAME = "Gate button";
const RELAY_NAME = "Gate";
const GATE_FILE = path.join(data.mockDir, "zigdash-gates.json");

// ---------- the virtual devices ----------

const coordinator = devices.coordinator;
const button = new Device(
    "EndDevice",
    BTN,
    0x0b01,
    0x1286,
    [new Endpoint(1, [0, 1, 3, 32], [3, 6, 25], BTN)],
    InterviewState.Successful,
    "Battery",
    "SNZB-01P",
    "SONOFF",
);
const relay = new Device(
    "Router",
    RELAY,
    0x0a01,
    0x1286,
    [new Endpoint(1, [0, 3, 4, 5, 6, 64529], [25], RELAY)],
    InterviewState.Successful,
    "Mains (single phase)",
    "MINI-ZBD",
    "SONOFF",
);
const sensor = new Device(
    "EndDevice",
    SENSOR,
    0x0c01,
    0x1286,
    [new Endpoint(1, [0, 1, 3, 1280], [3], SENSOR)],
    InterviewState.Successful,
    "Battery",
    "SNZB-04",
    "SONOFF",
);
Object.assign(devices, {zigdash_button: button, zigdash_relay: relay, zigdash_sensor: sensor});

const toCoordinator = (name: string, ID: number) => ({cluster: {ID, name}, target: coordinator.endpoints[0]});
/** The binds a paired SNZB-01P has: its configure binds genOnOff (and battery reporting) to the coordinator. */
const PAIRED_BINDS = () => [toCoordinator("genOnOff", 6), toCoordinator("genPowerCfg", 1)];

let tsn = 1;
let relayFails = false;
/** What reached the relay: its genOnOff commands, in order. */
const relayGot: string[] = [];

/** A frame from a virtual device, as zigbee-herdsman hands it to Zigbee2MQTT. */
async function frame(device: Device, cluster: string, type: string, payload: Record<string, unknown>, seq?: number): Promise<void> {
    device.lastSeen = Date.now();
    device.linkquality = 120;
    await mockZHEvents.message({
        type,
        cluster,
        data: payload,
        device,
        endpoint: device.getEndpoint(1),
        linkquality: 120,
        groupID: 0,
        meta: {zclTransactionSequenceNumber: seq ?? tsn++ % 256, manufacturerCode: undefined, frameControl: {disableDefaultResponse: true}},
    });
    await settle();
}

const GESTURE = {single: "commandToggle", double: "commandOn", long: "commandOff"} as const;
/** A gesture on the button: the ZCL command the SNZB-01P sends for it. */
const press = (gesture: keyof typeof GESTURE, seq?: number) => frame(button, "genOnOff", GESTURE[gesture], {}, seq);
/** The gate's SNZB-04: open is IAS zone status bit 0. */
const door = (open: boolean) => frame(sensor, "ssIasZone", "commandStatusChangeNotification", {zonestatus: open ? 1 : 0, extendedstatus: 0});
/** A genPowerCfg report: batteryPercentageRemaining is in half percent. */
const batteryReport = (halfPercent: number) => frame(button, "genPowerCfg", "attributeReport", {batteryPercentageRemaining: halfPercent, batteryVoltage: 28});

function wireRelay(): void {
    const ep = relay.getEndpoint(1)!;
    ep.command.mockImplementation(async (cluster: string, command: string) => {
        if (cluster !== "genOnOff") return;
        relayGot.push(command);
        if (relayFails) throw new Error(`Command 0x${RELAY}/1 genOnOff.${command}() failed (Delivery failed)`);
        // A MINI-ZBD reports its new state right after the command.
        setTimeout(() => void frame(relay, "genOnOff", "attributeReport", {onOff: command === "on" ? 1 : 0}), 80);
    });
}

// ---------- the hub ----------

let controller: Controller | undefined;

/** Lets every promise and immediate run, then [ms] of fake time pass. */
async function settle(ms = 0): Promise<void> {
    for (let i = 0; i < 4; i++) await flushPromises();
    if (ms) {
        await vi.advanceTimersByTimeAsync(ms);
        for (let i = 0; i < 4; i++) await flushPromises();
    }
}

function configuration(extra: Record<string, unknown> = {}, buttonOptions: Record<string, unknown> = {}): Record<string, unknown> {
    return {
        ...data.DEFAULT_CONFIGURATION,
        devices: {
            [BTN]: {friendly_name: BTN_NAME, ...buttonOptions},
            [RELAY]: {friendly_name: RELAY_NAME},
            [SENSOR]: {friendly_name: "Gate sensor"},
        },
        groups: {},
        ...extra,
    };
}

/** Starts Zigbee2MQTT with the Engine in external_extensions/, like a hub after the app installed it. */
async function startHub(extra: Record<string, unknown> = {}, buttonOptions: Record<string, unknown> = {}): Promise<void> {
    data.writeDefaultConfiguration(configuration(extra, buttonOptions));
    settings.reRead();
    const ext = path.join(data.mockDir, "external_extensions");
    fs.mkdirSync(ext, {recursive: true});
    fs.copyFileSync(ENGINE, path.join(ext, "zigdash-engine.js"));
    controller = new Controller(vi.fn(), vi.fn());
    await controller.start();
    await settle();
    // Paired and configured: the definition's configure already ran.
    for (const d of [button, relay, sensor]) {
        const def = controller.zigbee.resolveEntity(d.ieeeAddr)?.definition;
        d.meta.configured = def?.version ?? "0.0.0";
    }
    await settle(6000); // past the Engine's start-up windows
}

async function stopHub(): Promise<void> {
    await controller?.stop();
    await settle();
    controller = undefined;
}

// biome-ignore lint/suspicious/noExplicitAny: the Engine is plain JS
function engine(): any {
    for (const e of controller!.extensions) if (typeof (e as unknown as {gatesButton?: unknown}).gatesButton === "function") return e;
    throw new Error("the ZigDash Engine did not load");
}

const published = (topic: string) => mockMQTTPublishAsync.mock.calls.filter((c) => c[0] === topic).map((c) => String(c[1]));
const last = (topic: string) => {
    const all = published(topic);
    return all.length ? JSON.parse(all[all.length - 1]) : undefined;
};

/** A request as the app sends it at home; resolves with the Engine's answer. */
async function ask(sub: string, body: Record<string, unknown>): Promise<Record<string, unknown>> {
    const answerTopic = `zigdash/gate/${RELAY}/result`;
    const before = published(answerTopic).length;
    await mockMQTTEvents.message(`zigdash/gate/${RELAY}/${sub}`, Buffer.from(JSON.stringify(body)));
    for (let i = 0; i < 50 && published(answerTopic).length === before; i++) await settle();
    const answers = published(answerTopic);
    expect(answers.length, `an answer to ${sub}`).toBeGreaterThan(before);
    return JSON.parse(answers[answers.length - 1]);
}

let markN = 0;
const mark = (gate: Record<string, unknown>) =>
    ask("mark", {id: `m${++markN}`, gate: {input: "step", kind: "relay", sensor: null, pressSeconds: 1, ...gate}});
const SENSOR_ROW = {ieee: SENSOR, property: "contact", closedValue: true};

/** The gate history's button rows (the Engine's own list, what the app's History reads). */
// biome-ignore lint/suspicious/noExplicitAny: the Engine is plain JS
const buttonRows = (): any[] => engine().gates.hist.e.filter((e: {h?: string}) => e.h === "button");
const ons = () => relayGot.filter((c) => c === "on").length;

/** What the app sees: every payload Zigbee2MQTT publishes on the button's topic, in order. */
const buttonMessages = () => published(`zigbee2mqtt/${BTN_NAME}`).map((p) => JSON.parse(p));

function writeFixture(name: string, value: unknown): void {
    if (!FIXTURES) return;
    fs.mkdirSync(FIXTURES, {recursive: true});
    fs.writeFileSync(path.join(FIXTURES, name), `${JSON.stringify({zigbee2mqtt: Z2M_VERSION, ...(value as object)}, null, 2)}\n`);
}

describe(`ZigDash B1 on Zigbee2MQTT ${Z2M_VERSION}: a virtual SNZB-01P`, () => {
    beforeEach(async () => {
        expect(ENGINE && fs.existsSync(ENGINE), "ZIGDASH_ENGINE names the built hub/zigdash-engine.js").toBeTruthy();
        vi.useFakeTimers();
        vi.setSystemTime(new Date("2026-12-12T10:00:00Z"));
        mockSleep.mock();
        for (const f of ["zigdash-gates.json", "zigdash-gate-log.json", "state.json"]) fs.rmSync(path.join(data.mockDir, f), {force: true});
        for (const f of fs.readdirSync(data.mockDir)) if (f.startsWith("zigdash-")) fs.rmSync(path.join(data.mockDir, f), {force: true});
        returnDevices.splice(0, returnDevices.length, coordinator.ieeeAddr, BTN, RELAY, SENSOR);
        for (const d of [button, relay, sensor]) d.mockClear();
        button.endpoints[0].binds = PAIRED_BINDS();
        relayGot.length = 0;
        relayFails = false;
        wireRelay();
        mockMQTTPublishAsync.mockClear();
        mockLogger.warning.mockClear();
        mockLogger.error.mockClear();
    });

    afterEach(async () => {
        await stopHub();
        mockSleep.restore();
        returnDevices.splice(0);
        vi.useRealTimers();
    });

    it("pairs as SONOFF SNZB-01P with single, double and long; the app's picker sees that model", async () => {
        await startHub();
        const list = last("zigbee2mqtt/bridge/devices") as Array<Record<string, unknown>>;
        const entry = list.find((d) => d.ieee_address === BTN) as Record<string, unknown> & {definition: Record<string, unknown>};
        expect(entry.definition.model).toBe("SNZB-01P");
        expect(entry.definition.vendor).toBe("SONOFF");
        const exposes = entry.definition.exposes as Array<Record<string, unknown>>;
        expect(exposes.find((e) => e.property === "action")?.values).toStrictEqual(["single", "double", "long"]);
        expect(exposes.map((e) => e.property)).toEqual(expect.arrayContaining(["battery", "voltage"]));
        const relayEntry = list.find((d) => d.ieee_address === RELAY) as {definition: {model: string}};
        expect(relayEntry.definition.model).toBe("MINI-ZBD");
        writeFixture("snzb01p_bridge_device.json", {device: entry});
    });

    it("the app adds it with a mark: kept in Zigbee2MQTT's data folder and in the gate's copy", async () => {
        await startHub();
        expect(await mark({})).toMatchObject({ok: true});
        expect(await mark({buttons: [BTN]})).toMatchObject({ok: true});
        const file = JSON.parse(fs.readFileSync(GATE_FILE, "utf8"));
        expect(file.gates[RELAY].buttons).toStrictEqual([BTN]);
        expect(JSON.parse(published(`zigdash/gates/${RELAY}`).at(-1)!).buttons).toStrictEqual([BTN]);
        expect(relayGot, "adding a button moves no gate").toStrictEqual([]);
    });

    it("a click presses once and lets go: no sensor, the gate open, the gate closed", async () => {
        await startHub();
        await mark({buttons: [BTN]});
        await press("single");
        await settle(1500);
        expect(relayGot, "the ON goes at once").toStrictEqual(["on"]);
        await settle(1000);
        // The hub's own OFF, pressSeconds + 1 s after the ON (on the bench
        // the relay's inching pulse ends the press before it).
        expect(relayGot, "no sensor").toStrictEqual(["on", "off"]);
        expect(await mark({sensor: SENSOR_ROW})).toMatchObject({ok: true});
        await door(true);
        expect(last("zigbee2mqtt/Gate sensor").contact, "the real SNZB-04 converter: open").toBe(false);
        await settle(4000);
        await press("single");
        await settle(2500);
        expect(ons(), "open: the next step, like the gate's remote").toBe(2);
        await door(false);
        expect(last("zigbee2mqtt/Gate sensor").contact).toBe(true);
        await settle(4000);
        await press("single");
        await settle(2500);
        expect(ons(), "closed").toBe(3);
        expect(relayGot).toStrictEqual(["on", "off", "on", "off", "on", "off"]);
        const rows = buttonRows().filter((e) => e.k === "p");
        expect(rows.length).toBe(3);
        expect(rows.every((e) => e.w === undefined), "each confirmed (Zigbee2MQTT's state after the command, then the relay's report)").toBe(true);
        expect(rows.every((e) => e.n === BTN_NAME && e.f === `btn_${BTN}` && e.g === RELAY)).toBe(true);
        expect(buttonRows().some((e) => e.k === "x")).toBe(false);
    });

    it("double click and long press move nothing", async () => {
        await startHub();
        await mark({buttons: [BTN]});
        await press("double");
        await settle(4000);
        await press("long");
        await settle(4000);
        expect(relayGot).toStrictEqual([]);
        expect(buttonRows()).toStrictEqual([]);
        expect(buttonMessages().map((m) => m.action)).toStrictEqual(["double", "long"]);
    });

    it("what the app sees on the button's topic: click, double, long, a battery report, click", async () => {
        await startHub();
        await mark({buttons: [BTN]});
        await press("single");
        await settle(4000);
        await press("double");
        await settle(1000);
        await press("long");
        await settle(1000);
        await batteryReport(180);
        await settle(1000);
        await press("single");
        await settle(4000);
        const messages = buttonMessages();
        expect(messages.map((m) => m.action)).toStrictEqual(["single", "double", "long", undefined, "single"]);
        expect(messages[3].battery).toBe(90);
        expect(ons()).toBe(2);
        writeFixture("snzb01p_messages.json", {
            topic: `zigbee2mqtt/${BTN_NAME}`,
            gestures: ["single", "double", "long", "battery", "single"],
            messages,
        });
    });

    it("the same frame twice (a repeat on the radio) moves the gate once; the repeat leaves a busy row", async () => {
        await startHub();
        await mark({buttons: [BTN]});
        // Nothing on the way drops a repeat (ewelinkAction keeps no sequence
        // numbers): the Engine's 3 s busy window refuses the second click.
        await press("single", 77);
        await settle(50);
        await press("single", 77);
        await settle(4000);
        expect(ons()).toBe(1);
        expect(buttonRows().filter((e) => e.k === "x").map((e) => e.w)).toStrictEqual(["busy"]);
    });

    it("at most 20 clicks a gate an hour; the 21st is refused with too_many, then the cap frees up", async () => {
        await startHub();
        await mark({buttons: [BTN]});
        for (let i = 0; i < 25; i++) {
            await press("single");
            await settle(4000);
        }
        expect(ons()).toBe(20);
        expect(buttonRows().filter((e) => e.k === "x" && e.w === "too_many").length).toBe(1);
        const over = mockLogger.warning.mock.calls.filter((c) => String(c[0]).includes("presses in an hour, not pressed"));
        expect(over.length, "5 refused clicks in 20 s: one log line, with the row").toBe(1);
        await settle(3600000);
        await press("single");
        await settle(4000);
        expect(ons()).toBe(21);
    });

    it("a relay that never gets the command: no answer in history, and the safe OFF still goes", async () => {
        await startHub();
        await mark({buttons: [BTN]});
        relayFails = true;
        await press("single");
        await settle(5000);
        expect(relayGot).toStrictEqual(["on", "off"]);
        expect(buttonRows().filter((e) => e.k === "p").map((e) => e.w)).toStrictEqual(["no_answer"]);
    });

    it("a restart presses nothing, even with a click left in the state cache; the button works after it", async () => {
        await startHub();
        await mark({buttons: [BTN]});
        await stopHub();
        // A state.json that kept an action (a restored backup, a hand edit):
        // Zigbee2MQTT replays it at start with publishCached.
        const state = JSON.parse(fs.readFileSync(path.join(data.mockDir, "state.json"), "utf8"));
        state[BTN] = {...(state[BTN] ?? {}), action: "single", battery: 90, linkquality: 120};
        fs.writeFileSync(path.join(data.mockDir, "state.json"), JSON.stringify(state));
        mockMQTTPublishAsync.mockClear();
        await startHub();
        expect(buttonMessages().some((m) => m.action === "single"), "Zigbee2MQTT replayed the cached click").toBe(true);
        await settle(10000);
        expect(relayGot, "nothing pressed at start").toStrictEqual([]);
        expect(engine().gates.gates.get(RELAY).buttons).toStrictEqual([BTN]);
        await press("single");
        await settle(4000);
        expect(ons()).toBe(1);
    });

    for (const [what, extra, options] of [
        ["its own debounce option", {}, {debounce: 1}],
        ["its own throttle option", {}, {throttle: 2}],
        ["a global device_options debounce", {device_options: {debounce: 1}}, {}],
    ] as const) {
        it(`with ${what} (Zigbee2MQTT publishes it late): it can't be added, and its clicks get a blocked row`, async () => {
            // Added before the option was set: every click is refused, with a row.
            await startHub();
            await mark({buttons: [BTN]});
            await stopHub();
            await startHub(extra, options);
            await press("single");
            await settle(4000);
            expect(buttonMessages().some((m) => m.action === "single"), "the app's range test would see it").toBe(true);
            expect(relayGot, "never pressed late").toStrictEqual([]);
            expect(buttonRows().some((e) => e.k === "x" && e.w === "blocked"), "a refused row (the app's Not pressed)").toBe(true);
            // Adding it again is refused.
            expect(await mark({buttons: []})).toMatchObject({ok: true});
            expect(await mark({buttons: [BTN]})).toMatchObject({why: "blocked"});
        });
    }

    it("bound to the relay directly: refused when added, and its clicks are refused with a row", async () => {
        await startHub();
        await mark({buttons: [BTN]});
        button.endpoints[0].binds = [...PAIRED_BINDS(), {cluster: {ID: 6, name: "genOnOff"}, target: relay.endpoints[0]}];
        await press("single");
        await settle(4000);
        expect(relayGot).toStrictEqual([]);
        expect(buttonRows().some((e) => e.k === "x" && e.w === "blocked")).toBe(true);
        expect(await mark({buttons: []})).toMatchObject({ok: true});
        expect(await mark({buttons: [BTN]})).toMatchObject({why: "blocked"});
    });

    it("bound to a group with Zigbee2MQTT's own bind request: its clicks are refused with a row, and adding it again is refused", async () => {
        await startHub({groups: {"1": {friendly_name: "Gate group"}}});
        await mark({buttons: [BTN]});
        // zigbee-herdsman keeps a bind that worked in the endpoint's binds; the mock's bind() doesn't, so it does that here
        // (once: the request binds genOnOff only, and the shared mock must not keep this for later tests).
        const ep = button.endpoints[0];
        ep.bind.mockImplementationOnce(async (cluster: string, target: unknown) => {
            ep.binds.push({cluster: {ID: 6, name: cluster}, target} as (typeof ep.binds)[number]);
        });
        await mockMQTTEvents.message(
            "zigbee2mqtt/bridge/request/device/bind",
            Buffer.from(JSON.stringify({from: BTN_NAME, to: "Gate group", clusters: ["genOnOff"]})),
        );
        await settle();
        expect(last("zigbee2mqtt/bridge/response/device/bind"), "Zigbee2MQTT bound it").toMatchObject({status: "ok", data: {clusters: ["genOnOff"]}});
        expect(ep.binds.some((b) => (b.target as {groupID?: number}).groupID === 1), "a group target, as zigbee-herdsman gives it").toBe(true);
        await press("single");
        await settle(4000);
        expect(relayGot).toStrictEqual([]);
        expect(buttonRows().some((e) => e.k === "x" && e.w === "blocked")).toBe(true);
        expect(await mark({buttons: []})).toMatchObject({ok: true});
        expect(await mark({buttons: [BTN]})).toMatchObject({why: "blocked"});
    });

    it("battery under 20%: one notice a day, from the real genPowerCfg report", async () => {
        await startHub();
        await mark({buttons: [BTN]});
        const told: string[] = [];
        engine().gatesNotice = (kind: string) => told.push(kind);
        await batteryReport(60); // 30%
        expect(told).toStrictEqual([]);
        await batteryReport(30); // 15%
        await batteryReport(28);
        expect(told).toStrictEqual(["gateButtonBattery"]);
        expect(buttonMessages().at(-1)!.battery).toBe(14);
        await settle(25 * 3600000);
        await batteryReport(26);
        expect(told).toStrictEqual(["gateButtonBattery", "gateButtonBattery"]);
    });

    it("removed from the gate: its clicks move nothing", async () => {
        await startHub();
        await mark({buttons: [BTN]});
        expect(await mark({buttons: []})).toMatchObject({ok: true});
        await press("single");
        await settle(4000);
        expect(relayGot).toStrictEqual([]);
        expect(JSON.parse(fs.readFileSync(GATE_FILE, "utf8")).gates[RELAY].buttons).toBeUndefined();
    });

    // What a gate that tells says is wrong (people.js), by Zigbee2MQTT's own availability.
    describe("what is wrong at a gate", () => {
        const HOUR = 3600000;
        const wrong = () => {
            engine().people.tells.add(RELAY);
            return engine().peopleStates()[0].wrong ?? [];
        };
        const heard = (relayAgo: number, sensorAgo: number) => {
            relay.lastSeen = Date.now() - relayAgo;
            sensor.lastSeen = Date.now() - sensorAgo;
            relay.ping.mockRejectedValue(new Error("no answer"));
        };
        const availability = {availability: {enabled: true}};

        it("a relay that was dead before the Engine loaded: known from the start, over a restart, until it answers", async () => {
            heard(HOUR, 60000);
            await startHub(availability);
            await mark({sensor: SENSOR_ROW});
            expect(new Set(published(`zigbee2mqtt/${RELAY_NAME}/availability`))).toStrictEqual(new Set(['{"state":"offline"}']));
            expect(wrong()).toStrictEqual(["relay"]);
            await stopHub();
            await startHub(availability);
            expect(wrong()).toStrictEqual(["relay"]);
            await frame(relay, "genOnOff", "attributeReport", {onOff: 0});
            mockZHEvents.lastSeenChanged({device: relay, reason: "messageEmitted"});
            await settle(1000);
            expect(last(`zigbee2mqtt/${RELAY_NAME}/availability`)).toStrictEqual({state: "online"});
            expect(wrong()).toStrictEqual([]);
        });

        it("a sensor on a battery: gone after 25 hours of silence, not after 24; and low", async () => {
            heard(0, 0);
            await startHub(availability);
            await mark({sensor: SENSOR_ROW});
            sensor.lastSeen = Date.now();
            mockZHEvents.lastSeenChanged({device: sensor, reason: "messageEmitted"});
            const quiet = async (ms: number) => {
                for (let left = ms; left > 0; left -= HOUR / 6) {
                    relay.lastSeen = Date.now();
                    mockZHEvents.lastSeenChanged({device: relay, reason: "messageEmitted"});
                    await settle(Math.min(left, HOUR / 6));
                }
            };
            await quiet(24 * HOUR);
            expect(wrong()).toStrictEqual([]);
            await quiet(2 * HOUR);
            expect(wrong()).toStrictEqual(["sensor"]);
            await frame(sensor, "genPowerCfg", "attributeReport", {batteryPercentageRemaining: 30, batteryVoltage: 28});
            mockZHEvents.lastSeenChanged({device: sensor, reason: "messageEmitted"});
            await settle(1000);
            expect(wrong()).toStrictEqual(["battery"]);
        });

        it("availability off, as Zigbee2MQTT comes: a dead relay isn't known, until it is turned on as gate-set.mjs says", async () => {
            heard(HOUR, 60000);
            await startHub();
            await mark({sensor: SENSOR_ROW});
            expect(wrong()).toStrictEqual([]);
            const request = /bridge\/request\/options -m '(.*)'/.exec(fs.readFileSync(path.join(path.dirname(ENGINE), "gate-set.mjs"), "utf8"))![1];
            await mockMQTTEvents.message("zigbee2mqtt/bridge/request/options", Buffer.from(request));
            await settle();
            expect(last("zigbee2mqtt/bridge/response/options")).toMatchObject({status: "ok", data: {restart_required: true}});
            await controller!.stop();
            settings.reRead();
            controller = new Controller(vi.fn(), vi.fn());
            await controller.start();
            await settle(6000);
            expect(wrong()).toStrictEqual(["relay"]);
        });
    });

    it("leaves no warnings or errors from the Engine", async () => {
        await startHub();
        await mark({buttons: [BTN]});
        await press("single");
        await settle(4000);
        const bad = [...mockLogger.warning.mock.calls, ...mockLogger.error.mock.calls].map((c) => String(c[0])).filter((m) => /zigdash|gates|engine/i.test(m));
        expect(bad).toStrictEqual([]);
    });
});
