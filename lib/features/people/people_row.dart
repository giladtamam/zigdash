import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../data/repositories/connection_repo.dart' show connectionByIdProvider;
import '../../remote/founder.dart' show remoteSoldForProvider;
import '../../remote/remote_setup.dart' show peopleFitsProvider, remoteHomeProvider;
import '../gates/gates_providers.dart' show homeGatesNow;
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import 'people_account.dart' show peopleSessionProvider;
import 'people_client.dart' show PeopleSession;
import 'people_homes.dart';
import 'people_hub.dart';
import 'people_off.dart';

/// People on the Remote control page (people-navigation.md, change 4): only
/// a way to stop it, on a phone that can't stop it from People (not the
/// owner's, signed out, remote control not sold here, or the Home has no
/// gate page left), and whenever People itself sent the phone here. Turning
/// People on, and everything else, is on the gate's page. Also the line
/// saying a People off still waits for the server.
class PeopleRow extends ConsumerStatefulWidget {
  const PeopleRow({super.key, required this.connectionId, this.fromPeople = false});

  final String connectionId;

  /// Reached from People's own address, which sends a phone here only when
  /// it couldn't open People (people_route.dart, rows 2 and 5): the switch
  /// whenever People is on, whatever this phone keeps.
  final bool fromPeople;

  @override
  ConsumerState<PeopleRow> createState() => _PeopleRowState();
}

class _PeopleRowState extends ConsumerState<PeopleRow> {
  var _busy = false;

  Future<void> _turnOff() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    if (!await peopleAskOff(context) || !mounted) return;
    setState(() => _busy = true);
    final PeopleOff r;
    try {
      r = await peopleOff(container, widget.connectionId);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    final error = switch (r) {
      PeopleOff.hubNoAnswer => l10n.peopleHubNoAnswer,
      PeopleOff.noLogin || PeopleOff.serverRefused => l10n.peopleRefused,
      // Kept: sent again at the next start; the line in the row's place says so.
      PeopleOff.serverLater || PeopleOff.done => null,
    };
    if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
  }

  /// Whether People can be stopped from People itself on this phone: the
  /// gate's page offers it (remote control sold for the Home and able to
  /// work for it, the gate row's first rule), signed in, the Home's owner as
  /// the kept list says, and a gate page to reach People from. From what the
  /// phone keeps, with no People server call; null while the sign-in isn't
  /// read yet.
  bool? _stoppableInPeople() {
    final id = widget.connectionId;
    if (widget.fromPeople) return false;
    // Remote control says on before it asks whether it is sold, so a phone
    // where Play can't sell Pro still gets here, with no gate row.
    if (!ref.watch(remoteSoldForProvider(id)) || !ref.watch(peopleFitsProvider(id))) return false;
    final session = ref.watch(peopleSessionProvider);
    // One that can't be read counts as signed out.
    if (session is AsyncError) return false;
    if (session is! AsyncData<PeopleSession?>) return null;
    if (session.value == null) return false;
    final homeId = ref.watch(remoteHomeProvider(id)).valueOrNull?.homeId;
    final owner = homeId != null &&
        ref.watch(peopleHomesProvider).any((h) => h.home == homeId && h.role == 'owner' && !h.pending);
    // No gate (or a gate list that can't be trusted): no gate page.
    return owner && homeGatesNow(ref, id).gates.gates.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.connectionId;
    final l10n = context.l10n;
    // Asked before People's state is watched: on a home People can't work
    // for (Zigbee2MQTT's page, Home Assistant) nothing subscribes, and only
    // what this phone keeps says whether there is something to turn off.
    final home = ref.watch(connectionByIdProvider(id));
    final fits = !home.hasValue || ref.watch(peopleFitsProvider(id));
    final on = fits
        ? ref.watch(peopleOnProvider(id))
        : peopleOnKept(ref.watch(sharedPreferencesProvider), id);
    if (!on) {
      final waiting = ref.watch(peopleDropWaitingProvider(id)).valueOrNull ?? false;
      if (!waiting) return const SizedBox.shrink();
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.group_outlined),
        title: Text(l10n.peopleDropLater, key: const Key('people-drop-later')),
      );
    }
    if (_stoppableInPeople() != false) return const SizedBox.shrink();
    return SwitchListTile(
      key: const Key('people-row'),
      contentPadding: EdgeInsets.zero,
      secondary: const Icon(Icons.group_outlined),
      title: Text(l10n.peopleTitle),
      value: true,
      onChanged: _busy ? null : (v) => v ? null : _turnOff(),
    );
  }
}
