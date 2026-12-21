    // ---- ZigDash stage 0 (docs/design/plus-all-z2m.md): what the page socket carries ----
    // run.sh puts this after the setup of Zigbee2MQTT's own test/extensions/frontend.test.ts,
    // so the mocks are that version's own.
    const addClient = (): void => {
        mockWSClient.readyState = "open";
        // biome-ignore lint/suspicious/noExplicitAny: a Set in 2.14, an array in 2.13
        const clients = mockWS.clients as any;
        if (Array.isArray(clients)) clients.push(mockWSClient);
        else clients.add(mockWSClient);
    };
    const sent = (): {topic: string; payload: unknown}[] => mockWSClient.send.mock.calls.map(([m]) => JSON.parse(m));
    // Every log line of every level, lazy ones evaluated.
    const logged = (): string[] =>
        // biome-ignore lint/suspicious/noExplicitAny: the mock logger
        Object.entries(mockLogger as any).flatMap(([level, fn]: [string, any]) =>
            (fn?.mock?.calls ?? []).map((c: unknown[]) => {
                // logger.log(level, message) or logger.<level>(message); a lazy message is a function.
                const [lvl, msg] = level === "log" ? [String(c[0]), c[1]] : [level, c[0]];
                return `${lvl}: ${typeof msg === "function" ? msg() : String(msg)}`;
            }),
        );
    const start = async (): Promise<void> => {
        controller = new Controller(vi.fn(), vi.fn());
        await controller.start();
        addClient();
        await mockWSEvents.connection(mockWSClient);
    };

    it("zigdash in: a page frame reaches extensions, is not published, and is no error", async () => {
        await start();
        const seen: {topic: string; message: string}[] = [];
        // @ts-expect-error private
        controller.eventBus.onMQTTMessage("zigdash-test", (d: {topic: string; message: string}) => seen.push(d));
        mockMQTTPublishAsync.mockClear();
        // biome-ignore lint/suspicious/noExplicitAny: the mock logger
        for (const fn of Object.values(mockLogger as any)) (fn as any)?.mockClear?.();
        const frame = {t: "zigdash/remote/set", p: {key: "S3CRET"}, r: false};
        mockWSClientEvents.message(stringify({topic: "zigdash/in", payload: frame}), false);
        await flushPromises();
        expect(seen).toStrictEqual([{topic: "zigbee2mqtt/zigdash/in", message: stringify(frame)}]);
        expect(mockMQTTPublishAsync).not.toHaveBeenCalled();
        // The mock's debug() also goes through log(): one line, counted once.
        const lines = [...new Set(logged())];
        expect(lines.filter((l) => !l.startsWith("debug:"))).toStrictEqual([]);
        // The payload shows only in the debug line every incoming message gets.
        expect(lines.filter((l) => l.includes("S3CRET"))).toStrictEqual([
            `debug: Received MQTT message on 'zigbee2mqtt/zigdash/in' with data '${stringify(frame)}'`,
        ]);
    });

    it("zigdash in: the contrast, a topic that ends in /set is taken for a device", async () => {
        await start();
        mockLogger.error.mockClear();
        mockWSClientEvents.message(stringify({topic: "zigdash/remote/set", payload: {}}), false);
        await flushPromises();
        expect(mockLogger.error.mock.calls.map((c) => String(c[0]))).toStrictEqual(["Entity 'zigdash' is unknown"]);
    });

    it("zigdash out: published under the base topic reaches the page; at the broker's root it does not", async () => {
        await start();
        mockWSClient.send.mockClear();
        // @ts-expect-error private
        const mqtt = controller.mqtt;
        await mqtt.publish("zigdash/out/automations/state", stringify({v: 1}), {clientOptions: {retain: true, qos: 0}});
        await mqtt.publish("zigdash/out/automations/recent", stringify({n: 2}));
        await mqtt.publish("automations/state", stringify({v: 1}), {baseTopic: "zigdash"});
        await flushPromises();
        expect(sent()).toStrictEqual([
            {topic: "zigdash/out/automations/state", payload: {v: 1}},
            {topic: "zigdash/out/automations/recent", payload: {n: 2}},
        ]);
        expect(mockMQTTPublishAsync).toHaveBeenCalledWith("zigbee2mqtt/zigdash/out/automations/state", stringify({v: 1}), {retain: true, qos: 0});
    });

    it("zigdash out: a retained copy is replayed to a page that connects later, a cleared one is not", async () => {
        await start();
        // @ts-expect-error private
        const mqtt = controller.mqtt;
        await mqtt.publish("zigdash/out/automations/rules/r1", stringify({name: "x"}), {clientOptions: {retain: true, qos: 0}});
        await mqtt.publish("zigdash/out/automations/recent", stringify({n: 2}));
        mockWSClient.send.mockClear();
        await mockWSEvents.connection(mockWSClient);
        const replay = sent().filter((m) => m.topic.startsWith("zigdash/"));
        expect(replay).toStrictEqual([{topic: "zigdash/out/automations/rules/r1", payload: {name: "x"}}]);

        await mqtt.publish("zigdash/out/automations/rules/r1", "", {clientOptions: {retain: true, qos: 0}});
        mockWSClient.send.mockClear();
        await mockWSEvents.connection(mockWSClient);
        expect(sent().filter((m) => m.topic.startsWith("zigdash/"))).toStrictEqual([]);
    });

    it("zigdash out, rev 2: announced on the event bus it reaches the page and never the broker, and is not kept", async () => {
        await start();
        mockWSClient.send.mockClear();
        mockMQTTPublishAsync.mockClear();
        // biome-ignore lint/suspicious/noExplicitAny: the mock logger
        for (const fn of Object.values(mockLogger as any)) (fn as any)?.mockClear?.();
        const env = {t: "zigdash/alerts/config", p: "{\"vapid\":\"PRIVATE\"}", r: true};
        // @ts-expect-error private
        controller.eventBus.emitMQTTMessagePublished({topic: "zigbee2mqtt/bridge/zigdash/out", payload: stringify(env), options: {meta: {}, clientOptions: {}}});
        await flushPromises();
        expect(sent()).toStrictEqual([{topic: "bridge/zigdash/out", payload: env}]);
        expect(mockMQTTPublishAsync).not.toHaveBeenCalled();
        expect([...new Set(logged())].filter((l) => l.includes("PRIVATE"))).toStrictEqual([]);
        // @ts-expect-error private
        expect(Object.keys(controller.mqtt.retainedMessages).filter((t) => t.includes("zigdash"))).toStrictEqual([]);
        // A page that connects later gets nothing of it: the Engine answers a hello instead.
        mockWSClient.send.mockClear();
        await mockWSEvents.connection(mockWSClient);
        expect(sent().filter((m) => m.topic.startsWith("zigdash"))).toStrictEqual([]);
    });

    it("replay end: the answer to a health check asked at connect comes after the whole replay, with no Engine", async () => {
        controller = new Controller(vi.fn(), vi.fn());
        await controller.start();
        addClient();
        mockWSClient.send.mockClear();
        await mockWSEvents.connection(mockWSClient);
        const replay = sent().length;
        expect(replay).toBeGreaterThan(3);
        mockWSClientEvents.message(stringify({topic: "bridge/request/health_check", payload: {transaction: "zd-1"}}), false);
        await flushPromises();
        const all = sent();
        const at = all.findIndex((m) => m.topic === "bridge/response/health_check");
        expect(at).toBeGreaterThanOrEqual(replay);
        // biome-ignore lint/suspicious/noExplicitAny: the answer's body
        expect((all[at].payload as any).transaction).toBe("zd-1");
    });
});
