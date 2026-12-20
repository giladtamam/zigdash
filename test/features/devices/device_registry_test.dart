import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/data/database/daos/dashboard_dao.dart';
import 'package:zigdash/data/database/daos/device_registry_dao.dart';
import 'package:zigdash/data/database/daos/panel_dao.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/database/tables/panels.dart';
import 'package:zigdash/data/repositories/dashboard_repo.dart';
import 'package:zigdash/data/repositories/panel_repo.dart';
import 'package:zigdash/features/devices/device_profile.dart';
import 'package:zigdash/features/devices/device_registry.dart';
import 'package:zigdash/features/devices/device_tiles.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/panels/models/panel_config.dart';

Z2mDevice _dev(String name, String ieee) =>
    Z2mDevice(friendlyName: name, type: 'Router', ieeeAddress: ieee);

void main() {
  late AppDatabase db;
  late DeviceRegistryDao dao;
  late DeviceRegistry registry;
  late PanelRepo panels;
  late String dash;

  setUp(() async {
    db = AppDatabase.test(NativeDatabase.memory());
    dao = DeviceRegistryDao(db);
    registry = DeviceRegistry(dao);
    panels = PanelRepo(PanelDao(db));
    final now = DateTime(2026);
    await db.into(db.connections).insert(ConnectionsCompanion.insert(
          id: 'c1',
          name: 'home',
          host: 'h',
          port: 1883,
          protocol: MqttProtocol.tcp,
          createdAt: now,
          updatedAt: now,
        ));
    dash = await DashboardRepo(DashboardDao(db)).create(
        connectionId: 'c1',
        name: 'Home',
        topicPrefix: 'zigbee2mqtt',
        colorSeed: 0,
        iconCodepoint: 0);
  });
  tearDown(() => db.close());

  Future<Set<String>> unassigned(List<Z2mDevice> devices) async =>
      unassignedDevices(
        devices,
        await dao.watchLinkedIeees('c1').first,
        await dao.watchDismissed('c1').first,
      ).map((d) => d.ieeeAddress!).toSet();

  test('an upgrade links old tiles and raises nothing for existing devices',
      () async {
    // A 1.11 custom tile on the lamp (topics as the panel form stores them).
    final lampTile = await panels.create(
      dashboardId: dash,
      name: 'Lamp',
      type: PanelType.toggle,
      topic: 'set',
      subscribeTopic: '',
      topicPrefixOverride: 'zigbee2mqtt/lamp',
      config: PanelConfig.defaultFor(PanelType.toggle),
    );
    final devices = [_dev('lamp', '0x1'), _dev('hall_sensor', '0x2')];

    await registry.sync('c1', 'zigbee2mqtt', devices);

    expect((await PanelDao(db).getById(lampTile))!.deviceIeee, '0x1');
    expect(await unassigned(devices), isEmpty,
        reason: 'the sensor existed before the upgrade');
    expect(await dao.devicesSeenAt('c1'), isNotNull);
  });

  test('a device paired after the first sync counts as new', () async {
    await registry.sync('c1', 'zigbee2mqtt', [_dev('lamp', '0x1')]);
    final later = [_dev('lamp', '0x1'), _dev('new_plug', '0x9')];

    await registry.sync('c1', 'zigbee2mqtt', later);

    expect(await unassigned(later), {'0x9'});
  });

  test('a rename in Zigbee2MQTT moves the device tile to the new topic',
      () async {
    final tile = await panels.create(
      dashboardId: dash,
      name: 'Bulb',
      type: PanelType.device,
      topic: 'set',
      subscribeTopic: '',
      topicPrefixOverride: 'zigbee2mqtt/0xc4d7fdbbfeba0000',
      deviceIeee: '0xc4d7fdbbfeba0000',
      config: PanelConfig.defaultFor(PanelType.device),
    );
    await registry.sync('c1', 'zigbee2mqtt',
        [_dev('0xc4d7fdbbfeba0000', '0xc4d7fdbbfeba0000')]);

    await registry.sync('c1', 'zigbee2mqtt',
        [_dev('living_room_bulb', '0xc4d7fdbbfeba0000')]);

    expect((await PanelDao(db).getById(tile))!.topicPrefixOverride,
        'zigbee2mqtt/living_room_bulb');
  });

  test('a tile named after the device takes the new name; a custom one stays',
      () async {
    Future<String> tile(String name) => panels.create(
          dashboardId: dash,
          name: name,
          type: PanelType.device,
          topic: 'set',
          subscribeTopic: '',
          topicPrefixOverride: 'zigbee2mqtt/0xc02cedfffec0b9d5',
          deviceIeee: '0xc02cedfffec0b9d5',
          config: PanelConfig.defaultFor(PanelType.device),
        );
    final plain = await tile('0xc02cedfffec0b9d5');
    final custom = await tile('Kids room');
    await registry.sync('c1', 'zigbee2mqtt',
        [_dev('Bedroom', '0xc02cedfffec0b9d5')]);
    expect((await PanelDao(db).getById(plain))!.name, 'Bedroom');
    expect((await PanelDao(db).getById(custom))!.name, 'Kids room');
  });

  test('a tile saved with a long name cut follows a rename too', () async {
    final long = 'Lamp ' * 14;
    final id = await panels.create(
      dashboardId: dash,
      name: long,
      type: PanelType.device,
      topic: 'set',
      subscribeTopic: '',
      topicPrefixOverride: 'zigbee2mqtt/$long',
      deviceIeee: '0x1',
      config: PanelConfig.defaultFor(PanelType.device),
    );
    expect((await PanelDao(db).getById(id))!.name, endsWith('…'));
    await registry.sync('c1', 'zigbee2mqtt', [_dev('Bedroom', '0x1')]);
    expect((await PanelDao(db).getById(id))!.name, 'Bedroom');
  });

  test('a nameless device never takes the save down', () async {
    final id = await panels.create(
      dashboardId: dash,
      name: '',
      type: PanelType.device,
      topic: 'set',
      subscribeTopic: '',
      config: PanelConfig.defaultFor(PanelType.device),
    );
    expect((await PanelDao(db).getById(id))!.name, '?');
  });

  test('a tile setup named "Motion sensor b9d5" follows a rename too',
      () async {
    final id = await panels.create(
      dashboardId: dash,
      name: 'Motion sensor b9d5',
      type: PanelType.device,
      topic: 'set',
      subscribeTopic: '',
      topicPrefixOverride: 'zigbee2mqtt/0xc02cedfffec0b9d5',
      deviceIeee: '0xc02cedfffec0b9d5',
      config: PanelConfig.defaultFor(PanelType.device),
    );
    await registry.sync('c1', 'zigbee2mqtt', [
      const Z2mDevice(
        friendlyName: 'Bedroom',
        type: 'EndDevice',
        ieeeAddress: '0xc02cedfffec0b9d5',
        description: 'Motion sensor',
      ),
    ]);
    expect((await PanelDao(db).getById(id))!.name, 'Bedroom');
  });

  test('tiles on the dashboard prefix link too; unrelated topics do not',
      () async {
    final viaDashboard = await panels.create(
      dashboardId: dash,
      name: 'Door',
      type: PanelType.led,
      topic: 'door',
      config: PanelConfig.defaultFor(PanelType.led),
    );
    final other = await panels.create(
      dashboardId: dash,
      name: 'Log',
      type: PanelType.textLog,
      topic: 'system/log',
      config: PanelConfig.defaultFor(PanelType.textLog),
    );

    await registry.sync('c1', 'zigbee2mqtt', [_dev('door', '0x5')]);

    expect((await PanelDao(db).getById(viaDashboard))!.deviceIeee, '0x5');
    expect((await PanelDao(db).getById(other))!.deviceIeee, isNull);
  });

  group('a device tile follows what its device can do', () {
    const ieee = '0x6083dafffe1c0000';
    const contact = <Object?>[
      {
        'type': 'binary',
        'name': 'contact',
        'property': 'contact',
        'access': 1,
        'value_on': false,
        'value_off': true,
      },
      {
        'type': 'numeric',
        'name': 'battery',
        'property': 'battery',
        'access': 1,
        'unit': '%',
        'category': 'diagnostic',
      },
    ];
    const linkOnly = <Object?>[
      {
        'type': 'numeric',
        'name': 'linkquality',
        'property': 'linkquality',
        'access': 1,
        'category': 'diagnostic',
      },
    ];
    Z2mDevice door(List<Object?> exposes, {String? model = 'SNZB-04P'}) =>
        Z2mDevice(
          friendlyName: 'main door',
          type: 'EndDevice',
          ieeeAddress: ieee,
          vendor: model == null ? null : 'SONOFF',
          model: model,
          supported: model != null,
          rawExposes: exposes,
        );
    Future<String> tileOf(Z2mDevice d) => createDeviceTile(
          panels,
          dashboardId: dash,
          base: 'zigbee2mqtt',
          device: d,
          sortOrder: 0,
        );
    Future<DeviceTileConfig> config(String id) async {
      final p = (await PanelDao(db).getById(id))!;
      return PanelConfig.decode(p.type, p.config) as DeviceTileConfig;
    }

    test('a tile made while the sensor was half-read shows it once read',
        () async {
      final id = await tileOf(door(const [], model: null));
      expect((await config(id)).profile.deviceClass, DeviceClass.generic);

      await registry.sync('c1', 'zigbee2mqtt', [door(contact)]);

      final c = await config(id);
      expect(c.profile.deviceClass, DeviceClass.contact);
      expect(c.profile.feature('contact'), isNotNull);
      expect(c.model, 'SONOFF SNZB-04P');
    });

    test('a device with nothing to show never empties a tile', () async {
      final id = await tileOf(door(contact));

      await registry.sync('c1', 'zigbee2mqtt', [door(const [], model: null)]);
      await registry.sync('c1', 'zigbee2mqtt', [door(linkOnly, model: null)]);

      final c = await config(id);
      expect(c.profile.deviceClass, DeviceClass.contact);
      expect(c.model, 'SONOFF SNZB-04P');
    });

    test('a tile that is right is not written again', () async {
      final id = await tileOf(door(contact));
      final tile = (await PanelDao(db).getById(id))!;

      expect(freshDeviceTileConfig(tile, door(contact)), isNull);
    });

    test('a rich device is right after one copy: no write at each message',
        () async {
      const rich = <Object?>[
        {
          'type': 'light',
          'features': [
            {'type': 'binary', 'name': 'state', 'property': 'state_l1', 'access': 7, 'value_on': 'ON', 'value_off': 'OFF', 'endpoint': 'l1'},
            {'type': 'numeric', 'name': 'brightness', 'property': 'brightness_l1', 'access': 7, 'value_min': 0, 'value_max': 254, 'endpoint': 'l1'},
            {'type': 'numeric', 'name': 'color_temp', 'property': 'color_temp', 'access': 7, 'unit': 'mired', 'value_min': 153.5, 'value_max': 500},
            {'type': 'composite', 'name': 'color_xy', 'property': 'color', 'access': 7, 'features': [
              {'type': 'numeric', 'name': 'x', 'property': 'x', 'access': 7},
              {'type': 'numeric', 'name': 'y', 'property': 'y', 'access': 7},
            ]},
          ],
        },
        {'type': 'enum', 'name': 'power_on_behavior', 'property': 'power_on_behavior', 'access': 7, 'values': ['off', 'on', 1, true], 'category': 'config'},
        {'type': 'cover', 'features': [
          {'type': 'enum', 'name': 'state', 'property': 'state', 'access': 3, 'values': ['OPEN', 'CLOSE', 'STOP']},
          {'type': 'numeric', 'name': 'position', 'property': 'position', 'access': 7, 'value_min': 0, 'value_max': 100, 'unit': '%'},
        ]},
        ...linkOnly,
      ];
      final id = await tileOf(door(const [], model: null));

      await registry.sync('c1', 'zigbee2mqtt', [door(rich)]);

      final tile = (await PanelDao(db).getById(id))!;
      expect((await config(id)).profile.normal, isNotEmpty);
      expect(freshDeviceTileConfig(tile, door(rich)), isNull);
    });

    test('only the model changed: the tile takes it', () async {
      final id = await tileOf(door(contact));

      await registry.sync(
          'c1', 'zigbee2mqtt', [door(contact, model: 'SNZB-04PR2')]);

      final c = await config(id);
      expect(c.model, 'SONOFF SNZB-04PR2');
      expect(c.profile.deviceClass, DeviceClass.contact);
    });

    test('a tile with no model takes it from a device with nothing to show',
        () async {
      final id = await tileOf(door(const [], model: null));

      await registry.sync('c1', 'zigbee2mqtt', [door(linkOnly)]);

      final c = await config(id);
      expect(c.model, 'SONOFF SNZB-04P');
      expect(c.profile.deviceClass, DeviceClass.generic);
      final tile = (await PanelDao(db).getById(id))!;
      expect(freshDeviceTileConfig(tile, door(linkOnly)), isNull);
    });

    for (final bad in ['not json', '[]', '{"model": 7}', '{"profile": 7}']) {
      test('a copy that cannot be read is replaced: $bad', () async {
        final id = await tileOf(door(contact));
        await dao.setConfig(id, bad);

        await registry.sync('c1', 'zigbee2mqtt', [door(contact)]);

        expect((await config(id)).profile.deviceClass, DeviceClass.contact);
      });
    }

    test('a button made half-read takes its battery once read', () async {
      const button = <Object?>[
        {'type': 'numeric', 'name': 'battery', 'property': 'battery', 'access': 1, 'unit': '%', 'category': 'diagnostic'},
        {'type': 'enum', 'name': 'action', 'property': 'action', 'access': 1, 'values': ['single', 'double', 'long'], 'category': 'diagnostic'},
        ...linkOnly,
      ];
      final id = await tileOf(door(const [], model: null));

      await registry.sync('c1', 'zigbee2mqtt', [door(button)]);

      final c = await config(id);
      expect(c.profile.feature('battery'), isNotNull);
      expect(c.model, 'SONOFF SNZB-04P');
      final tile = (await PanelDao(db).getById(id))!;
      expect(freshDeviceTileConfig(tile, door(button)), isNull);
      // Read again, with less to show: what the tile has stays.
      await registry.sync('c1', 'zigbee2mqtt', [door(linkOnly, model: null)]);
      expect((await config(id)).profile.feature('battery'), isNotNull);
    });

    test('a button seen first with its signal alone still takes its battery',
        () async {
      const button = <Object?>[
        {'type': 'numeric', 'name': 'battery', 'property': 'battery', 'access': 1, 'unit': '%', 'category': 'diagnostic'},
        {'type': 'enum', 'name': 'action', 'property': 'action', 'access': 1, 'values': ['single', 'double', 'long'], 'category': 'diagnostic'},
        ...linkOnly,
      ];
      final id = await tileOf(door(const [], model: null));

      await registry.sync('c1', 'zigbee2mqtt', [door(linkOnly, model: null)]);
      expect((await config(id)).profile.feature('linkquality'), isNotNull);
      await registry.sync('c1', 'zigbee2mqtt', [door(button)]);

      expect((await config(id)).profile.feature('battery'), isNotNull);
      var tile = (await PanelDao(db).getById(id))!;
      expect(freshDeviceTileConfig(tile, door(button)), isNull);
      // Back to its signal alone, and to nothing: the battery stays.
      await registry.sync('c1', 'zigbee2mqtt', [door(linkOnly)]);
      await registry.sync('c1', 'zigbee2mqtt', [door(const [])]);
      expect((await config(id)).profile.feature('battery'), isNotNull);
      tile = (await PanelDao(db).getById(id))!;
      expect(freshDeviceTileConfig(tile, door(linkOnly)), isNull);
    });

    test('a list that is longer but lacks what the tile has changes nothing',
        () async {
      const other = <Object?>[
        {'type': 'numeric', 'name': 'battery', 'property': 'battery', 'access': 1, 'unit': '%', 'category': 'diagnostic'},
        {'type': 'enum', 'name': 'action', 'property': 'action', 'access': 1, 'values': ['single'], 'category': 'diagnostic'},
      ];
      final id = await tileOf(door(linkOnly));

      await registry.sync('c1', 'zigbee2mqtt', [door(other)]);

      final c = await config(id);
      expect(c.profile.feature('linkquality'), isNotNull);
      expect(c.profile.feature('battery'), isNull);
    });

    test('the same properties with other details change nothing', () async {
      const changed = <Object?>[
        {'type': 'numeric', 'name': 'linkquality', 'property': 'linkquality', 'access': 1, 'unit': 'lqi', 'value_max': 255, 'category': 'diagnostic'},
      ];
      final id = await tileOf(door(linkOnly));
      final tile = (await PanelDao(db).getById(id))!;

      expect(freshDeviceTileConfig(tile, door(changed)), isNull);
    });

    test('a tile that shows a door keeps it when the list has it as a detail',
        () async {
      const demoted = <Object?>[
        {'type': 'binary', 'name': 'contact', 'property': 'contact', 'access': 1, 'value_on': false, 'value_off': true, 'category': 'diagnostic'},
        {'type': 'numeric', 'name': 'battery', 'property': 'battery', 'access': 1, 'unit': '%', 'category': 'diagnostic'},
        {'type': 'numeric', 'name': 'voltage', 'property': 'voltage', 'access': 1, 'unit': 'mV', 'category': 'diagnostic'},
      ];
      final id = await tileOf(door(contact));

      await registry.sync('c1', 'zigbee2mqtt', [door(demoted)]);

      final c = await config(id);
      expect(c.profile.deviceClass, DeviceClass.contact);
      expect(c.profile.feature('voltage'), isNull);
    });

    test('a copy that cannot be read is replaced by a button too', () async {
      final id = await tileOf(door(contact));
      await dao.setConfig(id, 'not json');

      await registry.sync('c1', 'zigbee2mqtt', [door(linkOnly)]);

      expect((await config(id)).profile.feature('linkquality'), isNotNull);
    });

    test('a device without its model writes nothing at each message',
        () async {
      final id = await tileOf(door(contact));
      final tile = (await PanelDao(db).getById(id))!;

      expect(freshDeviceTileConfig(tile, door(contact, model: null)), isNull);
    });

    test('a tile with no model keeps what it shows when it takes the model',
        () async {
      final id = await tileOf(door(contact, model: null));
      expect((await config(id)).model, isNull);

      await registry.sync('c1', 'zigbee2mqtt', [door(linkOnly)]);

      final c = await config(id);
      expect(c.model, 'SONOFF SNZB-04P');
      expect(c.profile.deviceClass, DeviceClass.contact);
    });

    test('a device that lost its model leaves the tile its model', () async {
      final id = await tileOf(door(contact));
      const withTamper = <Object?>[
        ...contact,
        {'type': 'binary', 'name': 'tamper', 'property': 'tamper', 'access': 1, 'value_on': true, 'value_off': false},
      ];

      await registry.sync(
          'c1', 'zigbee2mqtt', [door(withTamper, model: null)]);

      final c = await config(id);
      expect(c.profile.feature('tamper'), isNotNull);
      expect(c.model, 'SONOFF SNZB-04P');
    });

    test('an expose that cannot be read stops nothing', () async {
      final id = await tileOf(door(contact));
      const odd = <Object?>[
        {'type': 'numeric', 'name': 'x', 'property': 'x', 'access': 'one', 'value_min': 'low'},
        7,
        'text',
      ];
      final other = await panels.create(
        dashboardId: dash,
        name: 'Lamp',
        type: PanelType.toggle,
        topic: 'set',
        subscribeTopic: '',
        topicPrefixOverride: 'zigbee2mqtt/lamp',
        config: PanelConfig.defaultFor(PanelType.toggle),
      );

      await registry.sync(
          'c1', 'zigbee2mqtt', [door(odd), _dev('lamp', '0x1')]);

      expect((await config(id)).profile.deviceClass, DeviceClass.contact);
      expect((await PanelDao(db).getById(other))!.deviceIeee, '0x1');
    });

    test('two tiles of one device both take it', () async {
      final a = await tileOf(door(const [], model: null));
      final b = await tileOf(door(const [], model: null));

      await registry.sync('c1', 'zigbee2mqtt', [door(contact)]);

      expect((await config(a)).profile.deviceClass, DeviceClass.contact);
      expect((await config(b)).profile.deviceClass, DeviceClass.contact);
    });

    test('what the device can do changed: the tile takes it', () async {
      final id = await tileOf(door(contact));
      const withTamper = <Object?>[
        ...contact,
        {
          'type': 'binary',
          'name': 'tamper',
          'property': 'tamper',
          'access': 1,
          'value_on': true,
          'value_off': false,
        },
      ];

      await registry.sync('c1', 'zigbee2mqtt', [door(withTamper)]);

      expect((await config(id)).profile.feature('tamper'), isNotNull);
    });

    test('a tile of another kind keeps its own settings', () async {
      final id = await panels.create(
        dashboardId: dash,
        name: 'Door',
        type: PanelType.toggle,
        topic: 'set',
        subscribeTopic: '',
        topicPrefixOverride: 'zigbee2mqtt/main door',
        deviceIeee: ieee,
        config: PanelConfig.defaultFor(PanelType.toggle),
      );
      final before = (await PanelDao(db).getById(id))!.config;

      await registry.sync('c1', 'zigbee2mqtt', [door(contact)]);

      expect((await PanelDao(db).getById(id))!.config, before);
    });
  });
}
