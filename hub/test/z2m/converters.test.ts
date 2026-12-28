// Every converter in hub/converters/, inside the real Zigbee2MQTT on its own
// test mocks (a fake radio and broker; the controller and
// zigbee-herdsman-converters are the real ones). Run by converters.sh. Each
// <name>.mjs has a <name>.cases.json: the device it is for, what each command
// must put on the radio, and what each report from the device must publish.
// A datapoint is written [dp, type, bytes...]: type 1 is a bool, 2 a number in
// four bytes, 4 an enum.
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
import * as zhc from "zigbee-herdsman-converters";
import {Controller} from "../../lib/controller";
import * as settings from "../../lib/util/settings";

type Dp = [number, number, ...number[]];
type Cases = {
    device: {modelID: string; manufacturerName: string};
    model: string;
    set?: {send: Record<string, unknown>; dp: Dp[]; state: Record<string, unknown>}[];
    /** Datapoints the device only reports (a sensor's): they need no set case. */
    readOnly?: number[];
    refuse?: Record<string, unknown>[];
    report?: {dp: Dp; state: Record<string, unknown>}[];
};

// converters.sh copies hub/converters/ beside this file: from outside the
// clone a converter could not find Zigbee2MQTT's zigbee-herdsman-converters.
const DIR = path.join(__dirname, "converters");
const IEEE = "0xa4c13800deadbeef";
// Same model ID from another maker: the converter must leave it alone.
const OTHER_IEEE = "0xa4c13800deadbee0";
const OTHER_MAKER = "_TZE200_zigdash0";
const NAME = "Device";
// A report that repeats the sequence number of the one before is dropped as a
// radio repeat, so every report here gets a new one.
let seq = 0;
const names = fs
    .readdirSync(DIR)
    .filter((f) => f.endsWith(".mjs"))
    .map((f) => f.slice(0, -4))
    .sort();

it("there is a converter to check", () => {
    expect(names.length).toBeGreaterThan(0);
});

it("the folder holds converters, their cases and the README, nothing else", () => {
    const allowed = new Set(["README.md", ...names.flatMap((n) => [`${n}.mjs`, `${n}.cases.json`])]);
    const all = fs.readdirSync(DIR, {recursive: true}).map(String);
    expect(all.filter((f) => !allowed.has(f))).toEqual([]);
});

describe.each(names)("%s", (name) => {
    const casesFile = path.join(DIR, `${name}.cases.json`);
    const cases: Cases = {device: {modelID: "", manufacturerName: ""}, model: "", ...(fs.existsSync(casesFile) ? JSON.parse(fs.readFileSync(casesFile, "utf8")) : {})};
    const device = new Device(
        "Router",
        IEEE,
        0xbe01,
        0x1002,
        [new Endpoint(1, [0, 4, 5, 61184], [10, 25], IEEE)],
        InterviewState.Successful,
        "Mains (single phase)",
        cases.device.modelID,
        cases.device.manufacturerName,
    );
    const other = new Device(
        "Router",
        OTHER_IEEE,
        0xbe02,
        0x1002,
        [new Endpoint(1, [0, 4, 5, 61184], [10, 25], OTHER_IEEE)],
        InterviewState.Successful,
        "Mains (single phase)",
        cases.device.modelID,
        OTHER_MAKER,
    );
    const coordinator = devices.coordinator;
    let controller: Controller | undefined;
    const sent: Dp[] = [];
    let named: [number, string | null][] = [];
    let shape: string[] = [];

    async function settle(ms = 0): Promise<void> {
        for (let i = 0; i < 4; i++) await flushPromises();
        if (ms) {
            await vi.advanceTimersByTimeAsync(ms);
            for (let i = 0; i < 4; i++) await flushPromises();
        }
    }

    function published(): Record<string, unknown> {
        const all = mockMQTTPublishAsync.mock.calls.filter((c) => c[0] === `zigbee2mqtt/${NAME}`).map((c) => JSON.parse(String(c[1])));
        return all.at(-1) ?? {};
    }

    function errors(): string[] {
        return mockLogger.error.mock.calls.map((c) => String(typeof c[0] === "function" ? c[0]() : c[0]));
    }

    beforeEach(async () => {
        vi.useFakeTimers();
        mockSleep.mock();
        Object.assign(devices, {zigdashConverter: device, zigdashOther: other});
        returnDevices.splice(0, returnDevices.length, coordinator.ieeeAddr, IEEE, OTHER_IEEE);
        device.mockClear();
        device.getEndpoint(1)!.command.mockImplementation(async (cluster: string, _command: string, payload: {dpValues?: {dp: number; datatype: number; data: Buffer | {data: number[]}}[]}) => {
            if (cluster !== "manuSpecificTuya") return;
            for (const d of payload.dpValues ?? []) sent.push([d.dp, d.datatype, ...(Buffer.isBuffer(d.data) ? d.data : d.data.data)]);
        });
        // No state from the case before: a report would pass on what it left.
        data.writeEmptyState();
        data.writeDefaultConfiguration({...data.DEFAULT_CONFIGURATION, devices: {[IEEE]: {friendly_name: NAME}}, groups: {}});
        settings.reRead();
        zhc.removeExternalDefinitions("zigdash");
        const mod = await import(`./converters/${name}.mjs`);
        named = ((mod.default.meta?.tuyaDatapoints ?? []) as [number, string | null, ...unknown[]][]).map((d) => [d[0], d[1]]);
        // The one shape that is checked: datapoints in meta.tuyaDatapoints, carried
        // by tuyaBase alone. Anything else is a second way for a datapoint in or
        // out that no case here would have to cover.
        const def = mod.default;
        shape = [
            Array.isArray(def) ? "the default export is a list, not one converter" : "",
            def.fromZigbee ? "it has its own fromZigbee" : "",
            def.toZigbee ? "it has its own toZigbee" : "",
            (def.extend ?? []).length === 1 ? "" : "extend must hold tuyaBase and nothing else",
            def.zigbeeModel ? "it goes by zigbeeModel, not by fingerprint" : "",
            new Set(named.map((d) => d[0])).size === named.length ? "" : "a datapoint number is named twice",
        ].filter(Boolean);
        zhc.addExternalDefinition({...mod.default, externalConverterName: "zigdash"});
        controller = new Controller(vi.fn(), vi.fn());
        await controller.start();
        await settle();
        // Configured already, as a device that has been on the hub for a while.
        device.meta.configured = controller.zigbee.resolveEntity(IEEE)?.definition?.version ?? "0.0.0";
        await settle(1000);
        sent.length = 0;
        mockMQTTPublishAsync.mockClear();
        mockLogger.error.mockClear();
    });

    afterEach(async () => {
        await controller?.stop();
        await settle();
        controller = undefined;
        zhc.removeExternalDefinitions("zigdash");
        delete (devices as Record<string, unknown>).zigdashConverter;
        delete (devices as Record<string, unknown>).zigdashOther;
        mockSleep.restore();
        returnDevices.splice(0);
        vi.useRealTimers();
    });

    it("has cases that name its device and try it both ways", () => {
        expect(fs.existsSync(casesFile), `${name}.cases.json is missing`).toBe(true);
        expect(cases.device.modelID).not.toBe("");
        expect(cases.device.manufacturerName).not.toBe("");
        expect(cases.report?.length ?? 0, "no report cases").toBeGreaterThan(0);
        for (const c of cases.set ?? []) {
            expect(c.dp.length, `set ${JSON.stringify(c.send)} names no datapoint`).toBeGreaterThan(0);
            expect(Object.keys(c.state ?? {}).length, `set ${JSON.stringify(c.send)} names no state`).toBeGreaterThan(0);
        }
        for (const c of cases.report ?? []) expect(Object.keys(c.state).length, `report ${JSON.stringify(c.dp)} names no state`).toBeGreaterThan(0);
    });

    it("is written the one way that is checked", () => {
        expect(shape).toEqual([]);
    });

    it("has a case for every datapoint, each way", () => {
        expect(named.length, "the converter names no datapoint (meta.tuyaDatapoints)").toBeGreaterThan(0);
        const reported = new Set((cases.report ?? []).map((c) => c.dp[0]));
        const set = new Set((cases.set ?? []).flatMap((c) => c.dp.map((d) => d[0])));
        const readOnly = new Set(cases.readOnly ?? []);
        const dps = named.map((d) => d[0]);
        expect(dps.filter((dp) => !reported.has(dp)), "datapoints with no report case").toEqual([]);
        expect(dps.filter((dp) => !set.has(dp) && !readOnly.has(dp)), "datapoints with no set case (and not in readOnly)").toEqual([]);
    });

    it("shows every datapoint to apps, and only the settable ones as settable", () => {
        // What Zigbee2MQTT tells apps about the device (bridge/devices): with
        // nothing there, ZigDash has no tile to draw.
        type Expose = {property?: string; access?: number; features?: Expose[]};
        const access = new Map<string, number>();
        const walk = (list: Expose[]): void => {
            for (const x of list) {
                if (x.features) walk(x.features);
                else if (x.property) access.set(x.property, x.access ?? 0);
            }
        };
        walk(controller!.zigbee.resolveEntity(IEEE)!.exposes() as Expose[]);
        access.delete("linkquality"); // Zigbee2MQTT's own
        expect(access.size, "the converter exposes nothing").toBeGreaterThan(0);
        const readOnly = new Set(cases.readOnly ?? []);
        const SET = 2;
        const settable = (key: string): boolean => ((access.get(key) ?? 0) & SET) !== 0;
        const keys = new Set<string>();
        for (const [dp, key] of named) {
            // A datapoint with no key (an action, a raw value) can't be followed from here to an expose.
            expect(key, `datapoint ${dp} has no key: not checked yet, see the README`).toBeTruthy();
            keys.add(key as string);
            expect(access.has(key as string), `datapoint ${dp} (${key}) is in no expose`).toBe(true);
            expect(settable(key as string), `datapoint ${dp} (${key}): settable in the expose must match readOnly in the cases`).toBe(!readOnly.has(dp));
        }
        // Nothing shown to apps that came another way (a modernExtend with its own datapoint): no case would cover it.
        expect([...access.keys()].filter((k) => !keys.has(k)), "exposed, but not from meta.tuyaDatapoints").toEqual([]);
        for (const c of cases.set ?? []) {
            for (const k of Object.keys(c.send)) expect(settable(k), `set case sends ${k}, which apps can't set`).toBe(true);
            for (const k of Object.keys(c.state)) expect(access.has(k), `set case expects ${k}, which is not exposed`).toBe(true);
        }
        for (const c of cases.report ?? []) {
            for (const k of Object.keys(c.state)) expect(access.has(k), `report case expects ${k}, which is not exposed`).toBe(true);
        }
    });

    it("is the definition Zigbee2MQTT picks for the device", () => {
        expect(controller!.zigbee.resolveEntity(IEEE)?.definition?.model).toBe(cases.model);
    });

    it("leaves the same model ID from another maker alone", () => {
        expect(controller!.zigbee.resolveEntity(OTHER_IEEE)?.definition?.model).not.toBe(cases.model);
    });

    it.each((cases.set ?? []).map((c) => [JSON.stringify(c.send), c] as const))("set %s reaches the device", async (_title, c) => {
        await mockMQTTEvents.message(`zigbee2mqtt/${NAME}/set`, Buffer.from(JSON.stringify(c.send)));
        await settle(100);
        expect(errors()).toEqual([]);
        expect(sent).toEqual(c.dp);
        expect(published()).toMatchObject(c.state);
    });

    it.each((cases.refuse ?? []).map((c) => [JSON.stringify(c), c] as const))("set %s sends nothing", async (_title, c) => {
        await mockMQTTEvents.message(`zigbee2mqtt/${NAME}/set`, Buffer.from(JSON.stringify(c)));
        await settle(100);
        expect(sent).toEqual([]);
        // Refused, not ignored: Zigbee2MQTT says so in its log.
        expect(errors().length).toBeGreaterThan(0);
    });

    it.each((cases.report ?? []).map((c) => [JSON.stringify(c.dp), c] as const))("report %s is published", async (_title, c) => {
        const [dp, datatype, ...bytes] = c.dp;
        await mockZHEvents.message({
            type: "commandDataReport",
            device,
            endpoint: device.getEndpoint(1),
            cluster: "manuSpecificTuya",
            data: {seq: ++seq, dpValues: [{dp, datatype, data: Buffer.from(bytes)}]},
            linkquality: 100,
            groupID: 0,
            meta: {zclTransactionSequenceNumber: seq},
        });
        await settle(100);
        expect(errors()).toEqual([]);
        expect(published()).toMatchObject(c.state);
    });
});
