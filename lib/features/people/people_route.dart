import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/analytics/analytics_events.dart' show ProFrom, RemoteFrom;
import '../../core/l10n/l10n_ext.dart';
import '../../core/router/last_dashboard_store.dart';
import '../../core/router/routes.dart';
import '../../data/database/database.dart' show Connection;
import '../../data/repositories/connection_repo.dart';
import '../../mqtt/endpoint.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../remote/founder.dart';
import '../../remote/founder_ui.dart' show PlanEndedLine;
import '../../remote/remote_home.dart';
import '../../remote/remote_setup.dart' show peopleFits, remoteSoldProvider;
import '../settings/providers/settings_controller.dart' show sharedPreferencesProvider;
import 'people_account.dart' show peopleSessionProvider;
import 'people_flow.dart';
import 'people_homes.dart' show PeopleHome;
import 'people_hub.dart';
import 'people_screen.dart';

/// What [PeopleRoutePage] shows, decided once.
enum _Shows { deciding, remoteControl, planEnded, notOffered, turnOn, people }

/// People for a Home at one address, `/connections/:id/people`: from the
/// gate page's People row and from People notifications. It decides once,
/// from what this phone keeps or hears from the hub, and keeps to it (the
/// hub says "on" in the middle of the steps that turn People on):
/// 1. no such connection: the start page;
/// 2. no remote login: one line, People is set up by an installer. Remote
///    control can't work here or isn't sold, or the Home ended or was
///    deleted: a People page with one "Remote control" button;
/// 3. straight on the hub's broker, and the hub says People is off: the
///    relay is asked about the Home (docs/design/people-prepared-hubs.md).
///    Ended or deleted, as row 2; People offered, the steps that turn it
///    on, then People; else the installer line. With no answer in time,
///    the status this phone keeps is judged the same way, however old;
/// 4. this phone owns the Home, and People is on: People;
/// 5. anything else: Remote control, where People can be turned off.
class PeopleRoutePage extends ConsumerStatefulWidget {
  const PeopleRoutePage({
    super.key,
    required this.connectionId,
    this.stateWait = const Duration(seconds: 5),
    this.statusWait = const Duration(seconds: 8),
  });

  final String connectionId;

  /// How long the hub's People state is waited for.
  final Duration stateWait;

  /// How long the relay's word on the Home is waited for, before People is
  /// turned on.
  final Duration statusWait;

  @override
  ConsumerState<PeopleRoutePage> createState() => _PeopleRoutePageState();
}

class _PeopleRoutePageState extends ConsumerState<PeopleRoutePage> {
  var _shows = _Shows.deciding;
  PeopleHome? _owned;

  /// The kept status of a plus Home whose plan ended, when that is why
  /// People can't open.
  FounderStatus? _planEnded;

  /// This phone has no remote login for the Home (or it can't be read).
  var _noLogin = false;

  /// Ends the wait under way when the page goes first: its timer stops, and
  /// [_decide] goes on to find the page gone.
  VoidCallback? _endWait;

  String get _id => widget.connectionId;

  @override
  void initState() {
    super.initState();
    unawaited(_decide());
  }

  @override
  void dispose() {
    _endWait?.call();
    super.dispose();
  }

  void _show(_Shows shows, [PeopleHome? owned]) {
    if (!mounted) return;
    setState(() {
      _shows = shows;
      _owned = owned;
    });
  }

  /// Remote control in this page's place, counted as reached from People:
  /// Back goes to the page under it. The page under it reads the sign-in
  /// again here, since a replace never hands its Back on: the owner check
  /// may have just found it ended.
  void _toRemote() {
    if (!mounted) return;
    ref.invalidate(peopleSessionProvider);
    context.replace(Routes.homeRemote(_id, from: RemoteFrom.people));
  }

  Future<void> _decide() async {
    Connection? home;
    try {
      home = await ref.read(connectionByIdProvider(_id).future);
    } catch (_) {}
    if (!mounted) return;
    if (home == null) {
      context.go(ref.read(lastDashboardStoreProvider).startLocation);
      return;
    }
    if (!await _remoteWorks(home)) {
      // A plus Home whose plan ended: said here, with the way back.
      if (_planEnded != null) return _show(_Shows.planEnded);
      return _show(_noLogin ? _Shows.notOffered : _Shows.remoteControl);
    }
    final heard = await _hubState();
    if (!mounted) return;
    final atHome = ref.read(connectionEndpointProvider(_id)).asData?.value == MqttEndpoint.local;
    if (atHome && heard != null && !heard.on) {
      // What the relay says now can be news: row 2 looked only at what
      // was kept. So it is judged by row 2's rule before `people` is read.
      var status = await _status();
      if (!mounted) return;
      if (status == null) {
        // No answer in time, or a failure: what this phone keeps, however
        // old, so a slow relay doesn't hide People where it was offered.
        try {
          status = await ref.read(remoteHomeStoreProvider).readFounder(_id);
        } catch (_) {}
        if (!mounted) return;
      }
      if (status != null && (status.deleted || status.endedAt(ref.read(founderNowProvider)()))) {
        if (!status.plus || status.deleted) return _show(_Shows.remoteControl);
        _planEnded = status;
        return _show(_Shows.planEnded);
      }
      return _show(status?.people == true ? _Shows.turnOn : _Shows.notOffered);
    }
    final owned = await _ownedHome();
    if (!mounted) return;
    if (owned != null && _on(heard, owned)) return _show(_Shows.people, owned);
    _toRemote();
  }

  /// Row 2's opposite, from what this phone keeps only (no relay call):
  /// remote control fits the Home and is sold (or the kept founder's pass
  /// says so), there is a remote login, and the Home isn't ended or
  /// deleted. Unreadable secure storage counts as nothing kept.
  Future<bool> _remoteWorks(Connection home) async {
    final store = ref.read(remoteHomeStoreProvider);
    RemoteHome? login;
    FounderStatus? founder;
    try {
      login = await store.read(_id);
    } catch (_) {}
    try {
      founder = await store.readFounder(_id);
    } catch (_) {}
    if (!mounted) return false;
    final now = ref.read(founderNowProvider)();
    // A paired phone of a founder's or a plus Home needs no purchase of
    // its own, so nothing has to be sold here for remote control to work.
    final sold = ref.read(remoteSoldProvider) || (founder?.timed ?? false);
    final gone = founder != null && (founder.deleted || founder.endedAt(now));
    _planEnded = founder != null && founder.plus && !founder.deleted && founder.endedAt(now) && login != null
        ? founder
        : null;
    _noLogin = login == null;
    return peopleFits(home) && sold && login != null && !gone;
  }

  /// The Home's status as [founderStatusProvider] gives it: the kept one,
  /// or the relay's when nothing is kept (a phone paired by QR) or it is
  /// old. A failure, or no answer within [PeopleRoutePage.statusWait],
  /// counts as no status here: [_decide] then reads the kept one itself.
  Future<FounderStatus?> _status() async {
    final done = Completer<FounderStatus?>();
    void end(FounderStatus? status) {
      if (!done.isCompleted) done.complete(status);
    }

    final limit = Timer(widget.statusWait, () => end(null));
    _endWait = () {
      limit.cancel();
      end(null);
    };
    ProviderSubscription<AsyncValue<FounderStatus?>>? sub;
    try {
      sub = ref.listenManual<AsyncValue<FounderStatus?>>(
        founderStatusProvider(_id),
        (_, next) {
          if (next.isLoading) return;
          end(next.hasError ? null : next.valueOrNull);
        },
        fireImmediately: true,
      );
      return await done.future;
    } catch (_) {
      return null;
    } finally {
      _endWait = null;
      limit.cancel();
      sub?.close();
    }
  }

  /// The hub's People state, when this phone talks to the hub's own broker:
  /// the first state heard within [PeopleRoutePage.stateWait], else none.
  /// With no connection yet, the same wait covers the connection; on the
  /// relay, where the state never comes, it ends at once. The listener keeps
  /// the state's watcher on the broker for the whole wait.
  Future<PeopleHubState?> _hubState() async {
    final done = Completer<PeopleHubState?>();
    void end(PeopleHubState? state) {
      if (!done.isCompleted) done.complete(state);
    }

    final limit = Timer(widget.stateWait, () => end(null));
    _endWait = () {
      limit.cancel();
      end(null);
    };
    ProviderSubscription<AsyncValue<MqttEndpoint?>>? endpoint;
    ProviderSubscription<AsyncValue<PeopleHubState?>>? state;
    try {
      endpoint = ref.listenManual<AsyncValue<MqttEndpoint?>>(
        connectionEndpointProvider(_id),
        (_, next) {
          // Not a value carried over a rebuild, as for the state below.
          if (next.asData?.value == MqttEndpoint.relay) end(null);
        },
        fireImmediately: true,
      );
      // On the relay already: nothing to listen for.
      if (!done.isCompleted) {
        state = ref.listenManual<AsyncValue<PeopleHubState?>>(
          peopleStateProvider(_id),
          (_, next) {
            if (next is AsyncError<PeopleHubState?>) return end(null);
            // Settled, from this connection: not a value carried over a rebuild.
            if (next is AsyncData<PeopleHubState?> && !next.isLoading && next.value != null) end(next.value);
          },
          fireImmediately: true,
        );
      }
      return await done.future;
    } finally {
      _endWait = null;
      limit.cancel();
      endpoint?.close();
      state?.close();
    }
  }

  /// The Home this phone owns here, as [peopleOwnedHomeProvider] finds it
  /// (the People server asked, the kept list if it isn't reached). An error
  /// counts as not owned.
  Future<PeopleHome?> _ownedHome() async {
    final done = Completer<PeopleHome?>();
    void end(PeopleHome? owned) {
      if (!done.isCompleted) done.complete(owned);
    }

    _endWait = () => end(null);
    ProviderSubscription<AsyncValue<PeopleHome?>>? sub;
    try {
      sub = ref.listenManual<AsyncValue<PeopleHome?>>(
        peopleOwnedHomeProvider(_id),
        (_, next) {
          if (next.isLoading) return;
          end(next.hasError ? null : next.valueOrNull);
        },
        fireImmediately: true,
      );
      return await done.future;
    } finally {
      _endWait = null;
      sub?.close();
    }
  }

  /// People is on: the hub's state, when heard, decides alone. Otherwise
  /// what this phone keeps; or, on a phone that never turned People off
  /// itself (the owner's other phone), a Home the server doesn't list as off.
  bool _on(PeopleHubState? heard, PeopleHome owned) {
    if (heard != null) return heard.on;
    final prefs = ref.read(sharedPreferencesProvider);
    return peopleOnKept(prefs, _id) || (prefs.getBool(peopleOnKey(_id)) != false && !owned.offline);
  }

  /// "Get Plus" brought the Home back (or the relay says it runs again):
  /// the page decides once more. Only from the plan-ended line; every
  /// other state keeps to what was decided.
  void _planBack(FounderStatus? status) {
    if (_shows != _Shows.planEnded || status == null) return;
    if (status.deleted || status.endedAt(ref.read(founderNowProvider)())) return;
    _planEnded = null;
    _show(_Shows.deciding);
    unawaited(_decide());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Only on the plan-ended line: nothing else here asks for the status.
    if (_shows == _Shows.planEnded) {
      ref.listen<AsyncValue<FounderStatus?>>(founderStatusProvider(_id), (_, next) {
        if (!next.isLoading && next.hasValue) _planBack(next.value);
      });
    }
    return switch (_shows) {
      _Shows.turnOn => PeopleFlow(connectionId: _id),
      _Shows.people => PeopleScreen(home: _owned!.home, connectionId: _id, name: _owned!.name),
      _Shows.remoteControl => Scaffold(
          appBar: AppBar(title: Text(l10n.peopleTitle)),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.group_outlined, size: 64, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('people-route-remote'),
                  onPressed: _toRemote,
                  child: Text(l10n.remoteSetUp),
                ),
              ],
            ),
          ),
        ),
      _Shows.planEnded => Scaffold(
          appBar: AppBar(title: Text(l10n.peopleTitle)),
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: PlanEndedLine(
              key: const Key('people-route-plan-ended'),
              connectionId: _id,
              keptUntil: _planEnded?.keptUntil,
              from: ProFrom.remoteSettings,
            ),
          ),
        ),
      _Shows.notOffered => Scaffold(
          appBar: AppBar(title: Text(l10n.peopleTitle)),
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              l10n.peopleNotOffered,
              key: const Key('people-route-not-offered'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
      _Shows.deciding => Scaffold(
          appBar: AppBar(title: Text(l10n.peopleTitle)),
          body: const Center(child: CircularProgressIndicator(key: Key('people-route-deciding'))),
        ),
    };
  }
}
