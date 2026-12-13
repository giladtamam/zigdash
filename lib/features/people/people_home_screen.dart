/// ZigGate people: a Home this person opens gates in (people P15). Only its
/// gates, each in the gate tile's look; nothing of Zigbee. Waiting for the
/// owner's approval says so instead.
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

class PeopleHomeScreen extends ConsumerStatefulWidget {
  const PeopleHomeScreen({super.key, required this.home});

  final String home;

  @override
  ConsumerState<PeopleHomeScreen> createState() => _PeopleHomeScreenState();
}

class _PeopleHomeScreenState extends ConsumerState<PeopleHomeScreen> {
  /// A refresh on its way: with no gates to show, a spinner, not a line.
  /// True from the start, so a Home just added never flashes one.
  var _refreshing = true;

  /// The last refresh's answer.
  PeopleCall? _last;

  /// Counts the refreshes: only the last one's answer counts.
  var _loads = 0;

  @override
  void initState() {
    super.initState();
    _remember();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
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
    _refresh();
  }

  Future<void> _refresh() async {
    final load = ++_loads;
    if (!_refreshing) setState(() => _refreshing = true);
    final r = await ref.read(peopleHomesProvider.notifier).refresh();
    if (!mounted || load != _loads) return;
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
    // Scrollable whatever it shows, so a pull always asks again.
    final body = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (home != null && home.pending)
          line(l10n.peopleHomePending, const Key('people-home-pending'))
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
        else if (failed != null)
          line(failed, const Key('people-home-failed'))
        else if (home == null)
          // No longer this person's: the app is opening another.
          spinner
        else if (home.offline)
          line(l10n.peopleHomeOffline, const Key('people-home-offline'))
        else
          // The gate itself isn't ready (nothing is "shared" one by one);
          // an owner is not told to ask the owner.
          line(
            home.role == 'owner' ? l10n.peopleNoGateShareable : l10n.peopleHomeNoGateReady,
            const Key('people-home-no-gates'),
          ),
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
