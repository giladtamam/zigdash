import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'package:zigdash/shortcuts/shortcut_engine.dart';

RemoteHome relay(String homeId, String username) => RemoteHome(
  homeId: homeId,
  url: 'wss://r/mqtt',
  username: username,
  password: 'p',
  key: Uint8List(32),
);

void main() {
  final conn = Connection(
    id: 'c1',
    name: 'Home',
    host: '192.168.1.50',
    port: 1883,
    protocol: MqttProtocol.tcp,
    keepAliveSeconds: 60,
    autoConnect: true,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  test('widgets, tiles and NFC get the relay, after the broker', () {
    final kinds = [
      for (final c in endpointCandidates(
        shortcutBrokerConfig(conn, relay('h', 'u')),
      ))
        c.kind,
    ];
    expect(kinds, [MqttEndpoint.local, MqttEndpoint.relay]);
  });

  test('the candidate list is never empty', () {
    expect(endpointCandidates(shortcutBrokerConfig(conn, null)), isNotEmpty);
    final viaHa = conn.copyWith(
      transport: const Value(ConnectionTransport.homeAssistant),
    );
    expect(
      endpointCandidates(shortcutBrokerConfig(viaHa, relay('h', 'u'))),
      isNotEmpty,
    );
  });

  test('the cached manager is rebuilt when the relay login changes', () {
    final none = shortcutManagerKey(conn, 'pw', null);
    final one = shortcutManagerKey(conn, 'pw', relay('h', 'u'));
    expect(one, isNot(none), reason: 'Remote added');
    expect(shortcutManagerKey(conn, 'pw', relay('h', 'u')), one);
    expect(shortcutManagerKey(conn, 'pw', relay('h2', 'u')), isNot(one));
    expect(shortcutManagerKey(conn, 'pw', relay('h', 'u2')), isNot(one));
  });
}
