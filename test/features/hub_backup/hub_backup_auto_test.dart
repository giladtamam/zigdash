import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/hub_backup/hub_backup.dart';
import 'package:zigdash/features/hub_backup/hub_backup_providers.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

/// A connection whose state the test moves by hand.
class _Mgr extends MqttManager {
  _Mgr()
    : super(
        config: const BrokerConfig(
          id: 'home-a',
          host: 'h',
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
      );
  final _statuses = StreamController<MqttStatus>.broadcast(sync: true);
  var connected = false;
  var generation = 0;

  void up() {
    connected = true;
    generation++;
    _statuses.add(MqttStatus.connected);
  }

  void down() {
    connected = false;
    _statuses.add(MqttStatus.disconnected);
  }

  @override
  Stream<MqttStatus> get status$ => _statuses.stream;
  @override
  bool get isConnected => connected;
  @override
  int get connectionGeneration => generation;
}

/// No backups on the phone yet: always due.
class _EmptyStore extends HubBackupStore {
  _EmptyStore() : super(root: Directory('/nonexistent'), key: _noKey);
  static Future<Uint8List> _noKey() async => Uint8List(0);
  @override
  Future<List<HubBackupEntry>> list(String homeId) async => const [];
}

/// Records each run with its connection, answers [outcome].
class _Runner extends HubBackupRunner {
  _Runner(super.ref);
  final runs = <(int?, int?)>[];
  HubBackupOutcome Function(int? generation) outcome =
      (_) => HubBackupOutcome.made;

  @override
  Future<HubBackupOutcome> run(
    String connectionId, {
    required bool auto,
    int? attempt,
    DateTime? now,
    int? generation,
  }) async {
    runs.add((generation, attempt));
    return outcome(generation);
  }
}

void main() {
  late _Mgr mgr;
  late _Runner runner;
  late ProviderContainer container;

  void start(FakeAsync async) {
    resetHubBackupAutoTries();
    mgr = _Mgr();
    container = ProviderContainer(
      overrides: [
        mqttManagerProvider.overrideWith((ref, _) async => mgr),
        hubBackupStoreProvider.overrideWith((ref) async => _EmptyStore()),
        hubBackupRunnerProvider.overrideWith((ref) => runner = _Runner(ref)),
      ],
    );
    container.listen(hubBackupAutoProvider('home-a'), (_, _) {});
    container.read(hubBackupRunnerProvider);
    async.flushMicrotasks();
  }

  test('one run, on the connection it started on, after the delay', () {
    fakeAsync((async) {
      start(async);
      mgr.up();
      async.elapse(hubBackupAutoDelay - const Duration(seconds: 2));
      expect(runner.runs, isEmpty);
      async.elapse(const Duration(seconds: 5));
      expect(runner.runs, [(1, 1)]);
      async.elapse(const Duration(hours: 1));
      expect(runner.runs, hasLength(1));
      container.dispose();
    });
  });

  test('a reconnect during the delay runs once, on the new connection', () {
    fakeAsync((async) {
      start(async);
      mgr.up();
      async.elapse(const Duration(seconds: 5));
      mgr.down();
      mgr.up();
      async.elapse(const Duration(minutes: 1));
      expect(runner.runs, [(2, 1)]);
      container.dispose();
    });
  });

  test('a run that asked nothing (away) does not hold back the next', () {
    fakeAsync((async) {
      start(async);
      runner.outcome = (g) =>
          g == 1 ? HubBackupOutcome.away : HubBackupOutcome.made;
      mgr.up();
      async.elapse(const Duration(seconds: 25));
      mgr.down();
      mgr.up();
      async.elapse(const Duration(seconds: 25));
      expect(runner.runs, [(1, 1), (2, 1)]);
      container.dispose();
    });
  });

  test('no answer: a second try 3 min later; a reconnect waits 10 min', () {
    fakeAsync((async) {
      start(async);
      runner.outcome = (_) => HubBackupOutcome.noAnswer;
      mgr.up();
      async.elapse(const Duration(seconds: 25));
      async.elapse(hubBackupRetryAfter);
      expect(runner.runs, [(1, 1), (1, 2)]);
      mgr.down();
      mgr.up();
      async.elapse(const Duration(minutes: 5));
      expect(runner.runs, hasLength(2));
      async.elapse(const Duration(minutes: 6));
      expect(runner.runs, [(1, 1), (1, 2), (2, 1)]);
      container.dispose();
    });
  });

  test('a drop during the retry wait ends that run at once', () {
    fakeAsync((async) {
      start(async);
      runner.outcome = (_) => HubBackupOutcome.noAnswer;
      mgr.up();
      async.elapse(const Duration(seconds: 25));
      mgr.down();
      async.elapse(hubBackupRetryAfter * 2);
      expect(runner.runs, [(1, 1)]);
      container.dispose();
    });
  });
}
