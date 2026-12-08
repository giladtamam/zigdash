// Run: node --test hub/test/
// Zigbee2MQTT without its broker (2026-12-05: the owner's hub died with
// "Maximum call stack size exceeded" in the Engine's publish).
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const os = require('os');
const fs = require('fs');
const path = require('path');

process.env.ZIGBEE2MQTT_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'zigdash-offline-'));
const Engine = require('../zigdash-engine.js');

// Zigbee2MQTT 2.13's publish and bridge logging, as in its dist/mqtt.js and
// dist/extension/bridge.js: every publish is announced to extensions first;
// while the broker is away it then logs two errors, and each log line is
// published as bridge/logging (announced again, skipLog so no new log line).
function z2mWithoutBroker() {
  fs.writeFileSync(path.join(process.env.ZIGBEE2MQTT_DATA, 'zigdash-gates.json'), JSON.stringify({ v: 1, gates: {}, removed: {}, pin: null }));
  const listeners = { mqtt: [], entity: [], published: [] };
  const z = { connected: true, announced: 0, depth: 0, maxDepth: 0 };
  let lastLogging;
  const bridgeLogging = (message, level) => {
    const payload = JSON.stringify({ message, level });
    if (payload === lastLogging) return;
    lastLogging = payload;
    void mqtt.publish('bridge/logging', payload, { skipLog: true });
  };
  const logger = {
    info: (m) => bridgeLogging(String(m), 'info'),
    warning: (m) => bridgeLogging(String(m), 'warning'),
    error: (m) => bridgeLogging(String(m), 'error'),
    debug() {},
  };
  const mqtt = {
    async publish(topic, payload, options = {}) {
      const o = { clientOptions: {}, baseTopic: 'zigbee2mqtt', ...options };
      const full = `${o.baseTopic}/${topic}`;
      z.depth++;
      z.maxDepth = Math.max(z.maxDepth, z.depth);
      try {
        if (z.depth > 200) throw new RangeError('Maximum call stack size exceeded');
        z.announced++;
        if (z.announced > 5000) return; // runaway: stop feeding it, so the test can say so
        listeners.published.forEach((cb) => cb({ topic: full, payload, options: o }));
        if (!z.connected) {
          if (!o.skipLog) {
            logger.error('Not connected to MQTT server!');
            logger.error(`Cannot send message: topic: '${full}', payload: '${payload}`);
          }
          return;
        }
        if (!o.skipLog) logger.info(`MQTT publish: topic '${full}', payload '${payload}'`);
      } finally {
        z.depth--;
      }
    },
    subscribe: () => Promise.resolve(),
    unsubscribe: () => Promise.resolve(),
  };
  const eventBus = {
    onMQTTMessage: (k, cb) => listeners.mqtt.push(cb),
    onPublishEntityState: (k, cb) => listeners.entity.push(cb),
    onMQTTMessagePublished: (k, cb) => listeners.published.push(cb),
    removeListeners: () => { listeners.mqtt = []; listeners.entity = []; listeners.published = []; },
  };
  const devices = { '0xrelay': { name: 'Gate relay', ieeeAddr: '0xrelay', isDevice: () => true } };
  const zigbee = { resolveEntity: (k) => devices[k] };
  const settings = { get: () => ({ mqtt: { base_topic: 'zigbee2mqtt' } }) };
  z.engine = new Engine(zigbee, mqtt, {}, null, eventBus, null, null, null, settings, logger);
  z.mqtt = mqtt;
  z.device = (topic, payload) => mqtt.publish(topic, JSON.stringify(payload));
  return z;
}

test('without its broker, an Engine publish does not loop through bridge/logging', async () => {
  const z = z2mWithoutBroker();
  await z.engine.start();
  z.connected = false;
  z.announced = 0;
  z.engine.publishState();
  await z.device('Gate relay', { state: 'ON' });
  await z.engine.stop();
  assert.ok(z.maxDepth < 10, `publish nested ${z.maxDepth} deep`);
  assert.ok(z.announced < 50, `${z.announced} publishes for one state and one device message`);
});

test('without its broker, an error in the publish handler does not feed itself', async () => {
  const z = z2mWithoutBroker();
  await z.engine.start();
  // Any part of the handler that throws on what Zigbee2MQTT publishes.
  z.engine.remoteUp = () => { throw new Error('boom'); };
  z.connected = false;
  z.announced = 0;
  await z.device('Gate relay', { state: 'ON' });
  await z.engine.stop();
  assert.ok(z.maxDepth < 10, `publish nested ${z.maxDepth} deep`);
  assert.ok(z.announced < 50, `${z.announced} publishes for one device message`);
});

test('without its broker, a guarded handler that throws on every message does not loop through its own report', async () => {
  const z = z2mWithoutBroker();
  await z.engine.start();
  // A handler on every publish, log lines too, that always throws: only the
  // guard's own re-entry check stops its report coming back to it.
  const always = z.engine.guard('test', () => { throw new Error('boom'); });
  z.engine.eventBus.onMQTTMessagePublished(null, always);
  z.connected = false;
  z.announced = 0;
  await z.device('Gate relay', { state: 'ON' });
  await z.engine.stop();
  assert.ok(z.maxDepth < 10, `publish nested ${z.maxDepth} deep`);
  assert.ok(z.announced < 50, `${z.announced} publishes for one device message`);
});

test('connected, Zigbee2MQTT coming online does not start a publish loop', async () => {
  const z = z2mWithoutBroker();
  await z.engine.start();
  z.announced = 0;
  await z.mqtt.publish('bridge/state', JSON.stringify({ state: 'online' }), { clientOptions: { retain: true } });
  await z.device('Gate relay', { state: 'ON' });
  await z.engine.stop();
  assert.ok(z.maxDepth < 10, `publish nested ${z.maxDepth} deep`);
  assert.ok(z.announced < 50, `${z.announced} publishes after coming online`);
});
