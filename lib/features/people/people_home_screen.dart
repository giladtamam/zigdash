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

class PeopleHomeScreen extends ConsumerStatefulWidget {
  const PeopleHomeScreen({super.key, required this.home});

  final String home;

  @override
  ConsumerState<PeopleHomeScreen> createState() => _PeopleHomeScreenState();
}

class _PeopleHomeScreenState extends ConsumerState<PeopleHomeScreen> {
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
    if (old.home != widget.home) _remember();
  }

  Future<void> _refresh() async {
    final r = await ref.read(peopleHomesProvider.notifier).refresh();
    if (!mounted) return;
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
    final Widget body;
    if (home == null) {
      // Scrollable, so a pull asks again when the verifier wasn't reached.
      body = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
        ],
      );
    } else if (home.pending) {
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            l10n.peopleHomePending,
            key: const Key('people-home-pending'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ],
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final g in home.gates)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PeopleGateTile(
                key: ValueKey('people-gate-${home.home}-${g.key}'),
                home: home.home,
                gate: g,
                offline: home.offline,
              ),
            ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: HomeTitle(connectionId: peopleHomeKey(widget.home)),
        actions: const [SettingsAction()],
      ),
      body: SafeArea(child: RefreshIndicator(onRefresh: _refresh, child: body)),
    );
  }
}
