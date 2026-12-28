// Switch names (light-names plan): ZigDash keeps the names a user gives a
// wall panel's lights in a Zigbee2MQTT device option, `zigdash_names`. This
// proves on real Zigbee2MQTT that such an option is saved, valid, handed
// back in bridge/info, merged key by key, cleared with null, and that the
// answer echoes the request's transaction. The device is addressed by its
// IEEE address, as the app does. A Zigbee2MQTT that starts
// refusing unknown options fails here first.
// biome-ignore assist/source/organizeImports: import mocks first
import {beforeAll, describe, expect, it, vi} from "vitest";
import * as data from "../mocks/data";
import {events as mockMQTTEvents, mockMQTTPublishAsync} from "../mocks/mqtt";
import {flushPromises} from "../mocks/utils";
import {devices, returnDevices} from "../mocks/zigbeeHerdsman";
import {stringify} from "../../lib/util/stringify";
import {Controller} from "../../lib/controller";
import * as settings from "../../lib/util/settings";

returnDevices.push(devices.coordinator.ieeeAddr);
returnDevices.push(devices.bulb.ieeeAddr);

const IEEE = "0x000b57fffec6a5b2";
const lastInfo = () => {
    const calls = mockMQTTPublishAsync.mock.calls.filter((c: unknown[]) => c[0] === "zigbee2mqtt/bridge/info");
    return {n: calls.length, info: JSON.parse(calls[calls.length - 1][1] as string)};
};
const answers = () =>
    mockMQTTPublishAsync.mock.calls
        .filter((c: unknown[]) => c[0] === "zigbee2mqtt/bridge/response/device/options")
        .map((c: unknown[]) => JSON.parse(c[1] as string));
const send = async (options: unknown, more: object = {}) => {
    mockMQTTEvents.message("zigbee2mqtt/bridge/request/device/options", stringify({options, id: IEEE, ...more}));
    await flushPromises();
};

describe("ZigDash switch names as a device option", () => {
    beforeAll(async () => {
        vi.useFakeTimers();
        data.writeDefaultConfiguration();
        settings.reRead();
        const controller = new Controller(vi.fn(), vi.fn());
        await controller.start();
        await flushPromises();
    });

    it("is saved, valid, in bridge/info, merged, cleared with null", async () => {
        const before = lastInfo().n;
        const names = {state_l1: "Kitchen", state_l2: "Hall ״מטבח״"};
        await send({zigdash_names: names});
        expect(settings.getDevice("bulb")!.zigdash_names).toStrictEqual(names);
        const after = lastInfo();
        expect(after.n).toBeGreaterThan(before);
        expect(after.info.config.devices[IEEE].zigdash_names).toStrictEqual(names);
        expect(after.info.restart_required).toBe(false);
        expect(data.read().devices[IEEE].zigdash_names).toStrictEqual(names);

        // With the names in place: valid, and they survive a re-read.
        expect(settings.validate()).toStrictEqual([]);
        settings.reRead();
        expect(settings.validate()).toStrictEqual([]);
        expect(settings.getDevice("bulb")!.zigdash_names).toStrictEqual(names);

        // The transaction comes back, on an error too.
        await send({zigdash_names: {state_l1: "Kitchen"}}, {transaction: "t-1"});
        mockMQTTEvents.message(
            "zigbee2mqtt/bridge/request/device/options",
            stringify({options: {zigdash_names: {state_l1: "x"}}, id: "no-such-device", transaction: "t-2"}),
        );
        await flushPromises();
        expect(answers().find((a) => a.transaction === "t-1").status).toBe("ok");
        expect(answers().find((a) => a.transaction === "t-2").status).toBe("error");

        // One key changes, the other stays.
        await send({zigdash_names: {state_l1: "Sink"}});
        expect(settings.getDevice("bulb")!.zigdash_names).toStrictEqual({state_l1: "Sink", state_l2: names.state_l2});

        // Null clears one key, then all.
        await send({zigdash_names: {state_l1: null}});
        expect(settings.getDevice("bulb")!.zigdash_names).toStrictEqual({state_l2: names.state_l2});
        await send({zigdash_names: null});
        expect(settings.getDevice("bulb")!.zigdash_names).toBeUndefined();
        expect(lastInfo().info.config.devices[IEEE].zigdash_names).toBeUndefined();
        expect(settings.validate()).toStrictEqual([]);
    });
});
