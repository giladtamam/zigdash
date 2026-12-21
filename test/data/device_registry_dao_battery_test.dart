import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/data/database/daos/device_registry_dao.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';

// gate-polish.md §3: the gate's door sensor row reads the devices whose last
// battery reading was low, seen or not (the Devices dot reads only the
// unseen ones).
void main() {
  late AppDatabase db;
  late DeviceRegistryDao dao;
  final t = DateTime(2026, 12, 18);
  const sensor = '0x00124b00dddddddd';

  setUp(() async {
    db = AppDatabase.test(NativeDatabase.memory());
    dao = DeviceRegistryDao(db);
    for (final id in ['home', 'other']) {
      await db.into(db.connections).insert(ConnectionsCompanion.insert(
            id: id,
            name: id,
            host: '192.168.1.20',
            port: 1883,
            protocol: MqttProtocol.tcp,
            createdAt: t,
            updatedAt: t,
          ));
    }
  });
  tearDown(() => db.close());

  Future<Set<String>> low([String home = 'home']) =>
      dao.watchBatteryLow(home).first;
  Future<Set<String>> alerts() => dao.watchBatteryAlerts('home').first;

  test('a first reading that is low puts it in (the dot stays off)', () async {
    await dao.observeBattery('home', sensor, true);
    expect(await low(), {sensor});
    expect(await alerts(), isEmpty);
  });

  test('going low puts it in; its page opened, it stays in', () async {
    await dao.observeBattery('home', sensor, false);
    expect(await low(), isEmpty);
    await dao.observeBattery('home', sensor, true);
    expect(await low(), {sensor});
    expect(await alerts(), {sensor});
    await dao.acknowledgeBattery('home', sensor);
    expect(await alerts(), isEmpty);
    expect(await low(), {sensor});
  });

  test('a reading above 20 % takes it out', () async {
    await dao.observeBattery('home', sensor, true);
    await dao.observeBattery('home', sensor, false);
    expect(await low(), isEmpty);
  });

  test("one Home's flags only", () async {
    await dao.observeBattery('other', sensor, true);
    expect(await low(), isEmpty);
    expect(await low('other'), {sensor});
  });

  test('the stream follows each change', () async {
    final seen = <Set<String>>[];
    final sub = dao.watchBatteryLow('home').listen(seen.add);
    await pumpEventQueue();
    await dao.observeBattery('home', sensor, true);
    await pumpEventQueue();
    await dao.observeBattery('home', sensor, false);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen, [<String>{}, {sensor}, <String>{}]);
  });
}
