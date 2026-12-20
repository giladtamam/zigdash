/// ZigGate people: a Home this person opens gates in (people P15). Only its
/// gates, each in the gate tile's look; nothing of Zigbee. Waiting for the
/// owner's approval says so instead, and so does a gate not ready yet: both
/// ask again by themselves, and on "Check again" (people-invite-simple.md,
/// step A1).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/router/last_dashboard_store.dart';
import '../../core/router/routes.dart';
import '../home/home_shell.dart' show HomeTitle, SettingsAction;
import 'people_client.dart' show PeopleCall;
import 'people_gate_tile.dart';
import 'people_homes.dart';
import 'people_screen.dart' show peopleCallError;
import 'people_wait_poll.dart';

class PeopleHomeScreen extends ConsumerStatefulWidget {
  const PeopleHomeScreen({super.key, required this.home});

  final String home;

  @override
  ConsumerState<PeopleHomeScreen> createState() => _PeopleHomeScreenState();
}

class _PeopleHomeScreenState extends ConsumerState<PeopleHomeScreen> with WidgetsBindingObserver {
  /// A refresh on its way: with no gates to show, a spinner, not a line.
  /// True from the start, so a Home just added never flashes one.
  var _refreshing = true;

  /// The last refresh's answer.
  PeopleCall? _last;

  /// Counts the refreshes: only the last one's answer counts.
  var _loads = 0;

  /// Asks again by itself while a line that waits shows.
  late final _poll = PeopleWaitPoll(() => _refresh(quiet: true));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _remember();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll.dispose();
    super.dispose();
  }

  /// Back in the app: the owner may have approved, or readied the gate, meanwhile.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    _poll.foreground = resumed;
    if (resumed) _refresh(quiet: true);
  }

  /// The start location, only for a Home this person has (not any deep link).
  void _remember() {
    if (ref.read(peopleHomesProvider).any((h) => h.home == widget.home)) {
      ref.read(lastDashboardStoreProvider).remember(peopleHomeKey(widget.home));
    }
  }

  @override
  void didUpdateWidget(PeopleHomeScreen old) {
    super.didUpdateWidget(old);
    if (old.home == widget.home) return;
    _remember();
    // Another Home: its own refresh, nothing said of the last one's.
    _refreshing = true;
    _last = null;
    _poll.reset();
    _refresh();
  }

  /// Asks the verifier again. [quiet] (an ask of its own, not a pull or the
  /// button): no spinner, nothing while another refresh runs, and an answer
  /// that isn't heard changes nothing on screen.
  Future<void> _refresh({bool quiet = false}) async {
    if (quiet && _refreshing) return;
    final load = ++_loads;
    if (!quiet && !_refreshing) setState(() => _refreshing = true);
    final r = await ref.read(peopleHomesProvider.notifier).refresh();
    if (!mounted || load != _loads) return;
    if (quiet && r != PeopleCall.ok && r != PeopleCall.signedOut) return;
    setState(() {
      _refreshing = false;
      _last = r;
    });
    // No longer one of this person's Homes, as the verifier says: the app
    // opens another. Not reached, the Home stays.
    if ((r == PeopleCall.ok || r == PeopleCall.signedOut) &&
        !ref.read(peopleHomesProvider).any((h) => h.home == widget.home)) {
      await ref.read(lastDashboardStoreProvider).forget(peopleHomeKey(widget.home));
      if (mounted) context.go(Routes.start);
    } else {
      _remember();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final home = ref.watch(peopleHomesProvider).where((h) => h.home == widget.home).firstOrNull;
    final theme = Theme.of(context);
    Widget line(String text, Key key) => Text(text, key: key, style: theme.textTheme.titleMedium);
    const spinner = Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
    final last = _last;
    final failed = last == null || last == PeopleCall.ok || last == PeopleCall.signedOut ? null : peopleCallError(l10n, last);
    // Under a line that waits, an offline Home and a failure: one way to ask again.
    final check = Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton(
          key: const Key('people-home-check'),
          onPressed: _refreshing ? null : _refresh,
          child: Text(l10n.peopleBrokerCheckAgain),
        ),
      ),
    );
    final pending = home != null && home.pending;
    // The Home's plan ended (pro-subscription.md): said plainly, instead of
    // gates that can't be pressed or "offline".
    final planEnded = !pending && home != null && home.planEnded;
    final noGates = !pending &&
        home != null &&
        home.gates.isEmpty &&
        !_refreshing &&
        failed == null &&
        !home.offline &&
        !home.planEnded;
    // Asked again by itself only while it waits: never offline (the verifier
    // waits for an away hub on every ask), never once gates show.
    _poll.waiting = pending || noGates;
    // Scrollable whatever it shows, so a pull always asks again.
    final body = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (pending) ...[
          line(l10n.peopleHomePending, const Key('people-home-pending')),
          // A Check again or a pull that wasn't answered says so (never an
          // ask of its own): the line above is still the last word heard.
          if (failed != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(failed, key: const Key('people-home-failed'), style: TextStyle(color: theme.colorScheme.error)),
            ),
          check,
        ]
        else if (planEnded) ...[
          line(
            // An owner is not told to tell the owner.
            home.role == 'owner' ? l10n.plusEndedNoDate : l10n.peoplePlanEnded,
            const Key('people-home-plan-ended'),
          ),
          check,
        ]
        // Gates already known stay on screen while it asks again.
        else if (home != null && home.gates.isNotEmpty)
          for (final g in home.gates)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PeopleGateTile(
                key: ValueKey('people-gate-${home.home}-${g.key}'),
                home: home.home,
                gate: g,
                offline: home.offline,
              ),
            )
        else if (_refreshing)
          spinner
        else if (failed != null) ...[
          line(failed, const Key('people-home-failed')),
          check,
        ] else if (home == null)
          // No longer this person's: the app is opening another.
          spinner
        else if (home.offline) ...[
          line(l10n.peopleHomeOffline, const Key('people-home-offline')),
          check,
        ] else ...[
          // The gate itself isn't ready (nothing is "shared" one by one);
          // an owner is not told to ask the owner.
          line(
            home.role == 'owner' ? l10n.peopleNoGateShareable : l10n.peopleHomeNoGateReady,
            const Key('people-home-no-gates'),
          ),
          check,
        ],
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: HomeTitle(connectionId: peopleHomeKey(widget.home)),
        actions: const [SettingsAction()],
      ),
      body: SafeArea(child: RefreshIndicator(onRefresh: _refresh, child: body)),
    );
  }
}
