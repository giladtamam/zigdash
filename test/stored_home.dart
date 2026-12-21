// The stored Home for tests of screens that ask what kind of home they
// are in (lib/mqtt/providers/not_page_provider.dart): what belongs to a
// home on its broker is offered only once the stored Home says so.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';

/// A Home as it is stored: on its MQTT broker unless [transport] says
/// otherwise.
Connection storedHomeRow(String id, {ConnectionTransport transport = ConnectionTransport.mqtt}) => Connection(
  transport: transport,
  id: id,
  name: 'Home',
  host: '192.168.1.10',
  port: 1883,
  protocol: MqttProtocol.tcp,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

/// Every Home asked for is stored, and known from the first frame, as
/// under the app's shell.
Override storedHome({ConnectionTransport transport = ConnectionTransport.mqtt}) =>
    connectionByIdProvider.overrideWith((ref, id) => storedHomeRow(id, transport: transport));
