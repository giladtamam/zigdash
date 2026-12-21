    // ---- ZigDash stage 1 (docs/design/plus-all-z2m.md §1, §2b): the page door ----
    // run.sh puts this after the setup of Zigbee2MQTT's own test/extensions/frontend.test.ts
    // (that version's mocks) and imports node:fs as zdFs. The frontend extension, mqtt.ts,
    // the event bus and the built ZigDash Engine (loaded from external_extensions/ as on a
    // hub) are the real ones; the broker is the mock, taught to hand back what Zigbee2MQTT
    // is subscribed to, as a broker does.
    const ENGINE = process.env.ZIGDASH_ENGINE as string;
    const OUT = "bridge/zigdash/out";
    const RULE = stringify({
        v: 1,
        enabled: true,
        conditions: [],
        trigger: {type: "time", at: "07:00"},
        action: {type: "device", commands: [{ieee: "0x000b57fffec6a5b2", payload: {state: "ON"}}]},
    });
    // biome-ignore lint/suspicious/noExplicitAny: frames are plain JSON
    type Frame = Record<string, any>;

    const addClient = (): void => {
        mockWSClient.readyState = "open";
        // biome-ignore lint/suspicious/noExplicitAny: a Set in 2.14, an array in 2.13
        const clients = mockWS.clients as any;
        if (Array.isArray(clients)) clients.push(mockWSClient);
        else clients.add(mockWSClient);
    };
    const sent = (): {topic: string; payload: unknown}[] => mockWSClient.send.mock.calls.map(([m]) => JSON.parse(m));
    /** What the page got from the door, in order. */
    const out = (): Frame[] => sent().filter((m) => m.topic === OUT).map((m) => m.payload as Frame);
    const answers = (id: string): Frame[] => out().filter((f) => f.id === id);
    // Every log line of every level, lazy ones evaluated.
    const logged = (): string[] =>
        // biome-ignore lint/suspicious/noExplicitAny: the mock logger
        Object.entries(mockLogger as any).flatMap(([level, fn]: [string, any]) =>
            (fn?.mock?.calls ?? []).map((c: unknown[]) => {
                const [lvl, msg] = level === "log" ? [String(c[0]), c[1]] : [level, c[0]];
                return `${lvl}: ${typeof msg === "function" ? msg() : String(msg)}`;
            }),
        );
    const clearLog = (): void => {
        // biome-ignore lint/suspicious/noExplicitAny: the mock logger
        for (const fn of Object.values(mockLogger as any)) (fn as any)?.mockClear?.();
    };
    const settle = async (ms = 0): Promise<void> => {
        for (let i = 0; i < 4; i++) await flushPromises();
        if (ms) {
            await vi.advanceTimersByTimeAsync(ms);
            for (let i = 0; i < 4; i++) await flushPromises();
        }
    };
    /** The broker's side: a message on a topic Zigbee2MQTT is subscribed to (the Engine's zigdash/... filters). */
    const fromBroker = async (topic: string, payload: string): Promise<void> => {
        await mockMQTTEvents.message(topic, Buffer.from(payload));
        await settle();
    };
    const brokerGot = (topic: string): string[] => mockMQTTPublishAsync.mock.calls.filter((c) => c[0] === topic).map((c) => String(c[1]));
    const extDir = (): string => path.join(data.mockDir, "external_extensions");
    const cleanHub = (): void => {
        zdFs.rmSync(extDir(), {recursive: true, force: true});
        for (const f of zdFs.readdirSync(data.mockDir)) if (f.startsWith("zigdash-")) zdFs.rmSync(path.join(data.mockDir, f), {force: true});
    };
    /** Zigbee2MQTT with the Engine installed and one page connected. [before] runs once the broker is up, before the page. */
    const startDoor = async (before?: () => Promise<void>): Promise<void> => {
        expect(ENGINE && zdFs.existsSync(ENGINE), "ZIGDASH_ENGINE names the built hub/zigdash-engine.js").toBeTruthy();
        cleanHub();
        zdFs.mkdirSync(extDir(), {recursive: true});
        zdFs.copyFileSync(ENGINE, path.join(extDir(), "zigdash-engine.js"));
        // No gates: without the file the Engine holds rule commands back for 5 s.
        zdFs.writeFileSync(path.join(data.mockDir, "zigdash-gates.json"), JSON.stringify({v: 1, gates: {}, removed: {}, pin: null}));
        mockMQTTPublishAsync.mockImplementation(async (topic: string, payload: string): Promise<void> => {
            if (topic.startsWith("zigdash/")) await mockMQTTEvents.message(topic, Buffer.from(payload));
        });
        controller = new Controller(vi.fn(), vi.fn());
        await controller.start();
        await settle();
        if (before) await before();
        addClient();
        await mockWSEvents.connection(mockWSClient);
        await settle();
        mockWSClient.send.mockClear();
        mockMQTTPublishAsync.mockClear();
        clearLog();
    };
    const endDoor = async (): Promise<void> => {
        await controller?.stop();
        await settle();
        mockMQTTPublishAsync.mockImplementation(async (): Promise<void> => {});
        cleanHub();
    };
    // biome-ignore lint/suspicious/noExplicitAny: the Engine is plain JS
    const engine = (): any => {
        // biome-ignore lint/suspicious/noExplicitAny: private
        for (const e of (controller as any).extensions) if (typeof e.doorIn === "function") return e;
        throw new Error("the ZigDash Engine did not load");
    };
    const frame = async (f: Frame): Promise<void> => {
        mockWSClientEvents.message(stringify({topic: "zigdash/in", payload: f}), false);
        await settle();
    };
    /** Nothing of the door ever reaches the broker, the log above debug, or Zigbee2MQTT's retained list. */
    const expectDoorPrivate = (): void => {
        expect(mockMQTTPublishAsync.mock.calls.filter((c) => String(c[0]).includes("zigdash/out") || String(c[0]).includes("zigdash/in"))).toStrictEqual([]);
        // biome-ignore lint/suspicious/noExplicitAny: private
        const retained = Object.keys((controller as any).mqtt.retainedMessages);
        expect(retained.filter((t) => t.includes("zigdash/out") || t.includes("zigdash/in"))).toStrictEqual([]);
        expect([...new Set(logged())].filter((l) => !l.startsWith("debug:") && (l.includes("zigdash/out") || l.includes("zigdash/in")))).toStrictEqual([]);
    };

    it("door: hello gets the whole cache with its id, then the ack; none of it reaches the broker", async () => {
        try {
            await startDoor();
            await fromBroker("zigdash/automations/rules/r1", RULE);
            await fromBroker("zigdash/automations/meta", stringify({timezone: "Europe/Berlin"}));
            mockWSClient.send.mockClear();
            await frame({id: "aaaaaaaa", hello: 1});
            const got = answers("aaaaaaaa");
            expect(got[got.length - 1]).toStrictEqual({id: "aaaaaaaa", ack: 1, engine: engine().constructor.ENGINE_VERSION});
            const rows = got.slice(0, -1);
            expect(rows.every((f) => f.r === true)).toBe(true);
            expect(rows.map((f) => f.t).sort()).toStrictEqual(["zigdash/automations/meta", "zigdash/automations/rules/r1", "zigdash/automations/state"]);
            expect(rows.find((f) => f.t === "zigdash/automations/rules/r1")?.p).toBe(RULE);
            expect(JSON.parse(rows.find((f) => f.t === "zigdash/automations/state")?.p).rules_loaded).toBe(1);
            expect(out().length, "a hello sends nothing else").toBe(got.length);
            expectDoorPrivate();
            // A page that connects later is replayed nothing of the door: it says hello itself.
            mockWSClient.send.mockClear();
            await mockWSEvents.connection(mockWSClient);
            expect(sent().filter((m) => m.topic.includes("zigdash"))).toStrictEqual([]);
        } finally {
            await endDoor();
        }
    });

    it("door: a removed rule is gone from the cache; a retained recent from before a restart is in it", async () => {
        const recent = stringify([{id: "r9", at: "2026-12-20T10:00:00.000Z", commands: 1}]);
        try {
            // The broker hands the retained last runs over with the Engine's subscribe.
            await startDoor(async () => fromBroker("zigdash/automations/recent", recent));
            await fromBroker("zigdash/automations/rules/r1", RULE);
            await fromBroker("zigdash/automations/rules/r2", RULE);
            await fromBroker("zigdash/automations/rules/r1", "");
            mockWSClient.send.mockClear();
            await frame({id: "aaaaaaaa", hello: 1});
            const got = answers("aaaaaaaa");
            expect(got.map((f) => f.t).filter(Boolean).sort()).toStrictEqual([
                "zigdash/automations/recent",
                "zigdash/automations/rules/r2",
                "zigdash/automations/state",
            ]);
            expect(got.find((f) => f.t === "zigdash/automations/recent")?.p).toBe(recent);
        } finally {
            await endDoor();
        }
    });

    it("door: an out frame causes no relay upload, no flow input and no second frame", async () => {
        try {
            await startDoor();
            const e = engine();
            const delivered: unknown[][] = [];
            const deliver = e.deliver;
            e.deliver = function (...a: unknown[]) {
                delivered.push(a);
                return deliver.apply(this, a);
            };
            const sealed: unknown[][] = [];
            e.remote = {
                connected: true,
                client: {publish: (...a: unknown[]) => sealed.push(a), disconnecting: false, end: () => {}},
                key: Buffer.alloc(32, 1),
                prefix: "homes/home-test-1",
                sent: new Set(),
                pending: new Map(),
            };
            mockWSClient.send.mockClear();
            e.doorOut({t: "zigdash/automations/recent", p: "[]", r: false});
            await settle();
            expect(out()).toStrictEqual([{t: "zigdash/automations/recent", p: "[]", r: false}]);
            expect(delivered).toStrictEqual([]);
            expect(sealed).toStrictEqual([]);
            expect(mockMQTTPublishAsync).not.toHaveBeenCalled();
            // The contrast: a device's state on the same event bus reaches the flows and the relay.
            // biome-ignore lint/suspicious/noExplicitAny: private
            await (controller as any).mqtt.publish("Lamp test", stringify({state: "ON"}));
            await settle();
            expect(delivered.length).toBeGreaterThan(0);
            expect(sealed.length).toBe(1);
            expectDoorPrivate();
            e.remote = null;
        } finally {
            await endDoor();
        }
    });

    it("door: remote/set never reaches mqtt.publish, an info line or bridge/logging, and is answered ok", async () => {
        try {
            await startDoor();
            const e = engine();
            const connects: {url: string; options: Frame}[] = [];
            // No relay in this test: the connection the Engine would open is recorded instead.
            e.mqttConnect = (url: string, options: Frame) => {
                connects.push({url, options});
                return {on: () => {}, publish: () => {}, subscribe: () => {}, end: () => {}, disconnecting: false};
            };
            // biome-ignore lint/suspicious/noExplicitAny: private
            const publish = vi.spyOn((controller as any).mqtt, "publish");
            const cfg = {url: "wss://relay.example.test", homeId: "home-test-1", username: "u-test", password: "S3CRET-PASS", key: Buffer.alloc(32, 7).toString("base64")};
            await frame({id: "aaaaaaaa", t: "zigdash/remote/set", p: stringify(cfg), r: false});
            expect(connects.length).toBe(1);
            expect(connects[0].options.password).toBe("S3CRET-PASS");
            expect(answers("aaaaaaaa")).toStrictEqual([{id: "aaaaaaaa", ok: 1}]);
            const secret = (s: unknown): boolean => String(s).includes("S3CRET-PASS") || String(s).includes(cfg.key);
            expect(publish.mock.calls.filter((c) => String(c[0]).includes("remote") || secret(c[1]))).toStrictEqual([]);
            expect(mockMQTTPublishAsync.mock.calls.filter((c) => String(c[0]).includes("remote") || secret(c[1]))).toStrictEqual([]);
            expect(mockMQTTPublishAsync.mock.calls.filter((c) => String(c[0]).endsWith("bridge/logging") && secret(c[1]))).toStrictEqual([]);
            expect(sent().filter((m) => secret(stringify(m)))).toStrictEqual([]);
            // The one place it shows: the debug line every incoming message gets, as on a broker home.
            const lines = [...new Set(logged())].filter(secret);
            expect(lines.length).toBeGreaterThan(0);
            expect(lines.filter((l) => !l.startsWith("debug:"))).toStrictEqual([]);
            // The file the Engine keeps it in is in Zigbee2MQTT's data folder.
            expect(JSON.parse(zdFs.readFileSync(path.join(data.mockDir, "zigdash-remote.json"), "utf8")).homeId).toBe("home-test-1");
            await frame({id: "bbbbbbbb", t: "zigdash/remote/set", p: stringify({off: true}), r: false});
            expect(answers("bbbbbbbb")).toStrictEqual([{id: "bbbbbbbb", ok: 1}]);
            expect(zdFs.existsSync(path.join(data.mockDir, "zigdash-remote.json"))).toBe(false);
            // One the handler cannot read: err at once, never ok, and not an Engine error.
            mockWSClient.send.mockClear();
            await frame({id: "cccccccc", t: "zigdash/remote/set", p: "{not json", r: false});
            expect(out()).toStrictEqual([{id: "cccccccc", err: "frame"}]);
            expect(e.crashTimes.length).toBe(0);
            publish.mockRestore();
        } finally {
            await endDoor();
        }
    });

    it("door: a broker row is handled exactly once, logs nothing at info, and a later broker write is still heard", async () => {
        try {
            await startDoor();
            const e = engine();
            await frame({id: "aaaaaaaa", t: "zigdash/automations/rules/r1", p: RULE, r: true});
            // On the real topic, retained, once.
            expect(mockMQTTPublishAsync.mock.calls.filter((c) => c[0] === "zigdash/automations/rules/r1")).toStrictEqual([
                ["zigdash/automations/rules/r1", RULE, {retain: true, qos: 1}],
            ]);
            expect(e.rules.size).toBe(1);
            // One live frame for the rule, then the state it changed, then the ok.
            expect(out().map((f) => (f.t ? `${f.t}${f.id ? " id" : ""}` : stringify(f)))).toStrictEqual([
                "zigdash/automations/rules/r1",
                "zigdash/automations/state",
                stringify({id: "aaaaaaaa", ok: 1}),
            ]);
            expect(out()[0]).toStrictEqual({t: "zigdash/automations/rules/r1", p: RULE, r: false});
            // Nothing above debug names the topic or the rule: not the info log, so not bridge/logging.
            expect([...new Set(logged())].filter((l) => !l.startsWith("debug:") && (l.includes("automations/rules") || l.includes("07:00")))).toStrictEqual([]);
            // biome-ignore lint/suspicious/noExplicitAny: private
            expect((controller as any).mqtt.publishedTopics.has("zigdash/automations/rules/r1")).toBe(false);
            // A phone on the broker changes the same rule later: still heard.
            const later = RULE.replace("07:00", "08:30");
            mockWSClient.send.mockClear();
            await fromBroker("zigdash/automations/rules/r1", later);
            expect(e.rules.get("r1").trigger.at).toBe("08:30");
            expect(out()[0]).toStrictEqual({t: "zigdash/automations/rules/r1", p: later, r: false});
            // A one-off (Start) is not retained; a delete empties the rule.
            await frame({id: "bbbbbbbb", t: "zigdash/automations/control", p: stringify({cmd: "start"}), r: false});
            expect(mockMQTTPublishAsync.mock.calls.filter((c) => c[0] === "zigdash/automations/control")).toStrictEqual([
                ["zigdash/automations/control", stringify({cmd: "start"}), {retain: false, qos: 1}],
            ]);
            expect(answers("bbbbbbbb")).toStrictEqual([{id: "bbbbbbbb", ok: 1}]);
            await frame({id: "cccccccc", t: "zigdash/automations/rules/r1", p: "", r: true});
            expect(answers("cccccccc")).toStrictEqual([{id: "cccccccc", ok: 1}]);
            expect(e.rules.size).toBe(0);
            expectDoorPrivate();
        } finally {
            await endDoor();
        }
    });

    it("door: a broker row with the broker stopped answers err, and nothing is kept for the reconnect", async () => {
        try {
            await startDoor();
            // biome-ignore lint/suspicious/noExplicitAny: private
            const mqtt = (controller as any).mqtt;
            mqtt.client.disconnected = true;
            await frame({id: "aaaaaaaa", t: "zigdash/automations/rules/r1", p: RULE, r: true});
            expect(answers("aaaaaaaa")).toStrictEqual([{id: "aaaaaaaa", err: "broker"}]);
            expect(brokerGot("zigdash/automations/rules/r1")).toStrictEqual([]);
            expect(Object.keys(mqtt.retainedMessages).filter((t) => t.includes("rules"))).toStrictEqual([]);
            expect(engine().rules.size).toBe(0);
            mqtt.client.disconnected = false;
            // A broker that takes the publish and never hands it back: err after 3 s.
            mockMQTTPublishAsync.mockImplementation(async (): Promise<void> => {});
            await frame({id: "bbbbbbbb", t: "zigdash/automations/rules/r1", p: RULE, r: true});
            await settle(2900);
            expect(answers("bbbbbbbb")).toStrictEqual([]);
            await settle(200);
            expect(answers("bbbbbbbb")).toStrictEqual([{id: "bbbbbbbb", err: "broker"}]);
        } finally {
            await endDoor();
        }
    });

    it("door: an unknown topic and a payload over 64 KB are refused and never published", async () => {
        try {
            await startDoor();
            for (const t of ["zigdash/people/set", "zigdash/gates/0x000b57fffec6a5b2", "zigdash/gate/0x000b57fffec6a5b2/press", "zigdash/alerts/config", "zigdash/chat/clients/c1", "zigdash/automations/state", "zigdash/automations/rules/+", "zigbee2mqtt/bulb/set"]) {
                mockWSClient.send.mockClear();
                await frame({id: "aaaaaaaa", t, p: "{}", r: true});
                expect(out(), t).toStrictEqual([{id: "aaaaaaaa", err: "topic"}]);
            }
            mockWSClient.send.mockClear();
            await frame({id: "bbbbbbbb", t: "zigdash/automations/meta", p: `{"a":"${"x".repeat(64 * 1024)}"}`, r: true});
            expect(out()).toStrictEqual([{id: "bbbbbbbb", err: "size"}]);
            await frame({id: "cccccccc", t: "zigdash/automations/meta", p: `{"a":"${"x".repeat(64 * 1024 - 8)}"}`, r: true});
            expect(answers("cccccccc")).toStrictEqual([{id: "cccccccc", ok: 1}]);
            expect(mockMQTTPublishAsync.mock.calls.map((c) => c[0]).filter((t) => String(t).startsWith("zigdash/") && t !== "zigdash/automations/meta" && t !== "zigdash/automations/state")).toStrictEqual([]);
            // A broker row that is not JSON is refused before it can reach the broker.
            await frame({id: "dddddddd", t: "zigdash/automations/rules/r1", p: "{not json", r: true});
            expect(answers("dddddddd")).toStrictEqual([{id: "dddddddd", err: "frame"}]);
            expect(brokerGot("zigdash/automations/rules/r1")).toStrictEqual([]);
            // Garbage is not an Engine error.
            mockWSClientEvents.message(stringify({topic: "zigdash/in", payload: "not a frame"}), false);
            mockWSClientEvents.message(stringify({topic: "zigdash/in", payload: [1, 2]}), false);
            mockWSClientEvents.message(stringify({topic: "zigdash/in", payload: {t: "zigdash/automations/meta", p: "{}"}}), false);
            await settle();
            expect(engine().crashTimes.length).toBe(0);
            expect(engine().stoppedSelf).toBe(false);
        } finally {
            await endDoor();
        }
    });
});
