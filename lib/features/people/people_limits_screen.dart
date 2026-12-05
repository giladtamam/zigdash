/// ZigGate people P19: People's caps (accepted presses per gate an hour and
/// a day), on any full-home phone while People is on. One set of chips; a
/// tap sets them. At home sealed on `zigdash/people/set`, then the state's
/// caps must match within 10 s; away through the relay, where the Engine
/// takes only lower caps (people.js peopleSettings), so only those chips
/// are enabled.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../mqtt/endpoint.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../remote/remote_home.dart' show remoteHomeStoreProvider;
import '../gates/gates_providers.dart' show gateAtHomeProvider;
import 'people_hub.dart';

/// The chips, lower then higher (12/60 is the Engine's own).
const peopleCapChoices = [
  PeopleCaps(1, 5),
  PeopleCaps(3, 15),
  PeopleCaps(6, 30),
  PeopleCaps.standard,
  PeopleCaps(30, 250),
  PeopleCaps(60, 500),
];

/// The Limits row on the Remote control page, under People's: while People is on.
class PeopleLimitsRow extends ConsumerWidget {
  const PeopleLimitsRow({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(peopleOnProvider(connectionId))) return const SizedBox.shrink();
    return ListTile(
      key: const Key('people-limits-row'),
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.speed),
      title: Text(context.l10n.peopleLimits),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => PeopleLimitsScreen(connectionId: connectionId)),
      ),
    );
  }
}

enum _Outcome { saved, notSaved, sent }

class PeopleLimitsScreen extends ConsumerStatefulWidget {
  const PeopleLimitsScreen({super.key, required this.connectionId, this.wait = const Duration(seconds: 10)});

  final String connectionId;

  /// How long the state has to show the new caps, at home.
  final Duration wait;

  @override
  ConsumerState<PeopleLimitsScreen> createState() => _PeopleLimitsScreenState();
}

class _PeopleLimitsScreenState extends ConsumerState<PeopleLimitsScreen> {
  PeopleCaps? _sending;
  _Outcome? _outcome;

  Future<void> _set(PeopleCaps caps, {required bool away}) async {
    if (_sending != null) return;
    setState(() {
      _sending = caps;
      _outcome = null;
    });
    final id = widget.connectionId;
    final login = await ref.read(remoteHomeStoreProvider).read(id);
    final mgr = await ref.read(mqttManagerProvider(id).future);
    final body = {'caps': caps.toJson()};
    _Outcome outcome;
    if (login == null) {
      outcome = _Outcome.notSaved;
    } else if (away || mgr.activeEndpoint == MqttEndpoint.relay) {
      // The relay seals it; the Engine takes it only when lower.
      outcome = peoplePublishSet(mgr, login.key, body) ? _Outcome.sent : _Outcome.notSaved;
    } else {
      final s = await peopleSetAndWait(mgr, login.key, body, also: (s) => s.caps == caps, timeout: widget.wait);
      outcome = s == null ? _Outcome.notSaved : _Outcome.saved;
    }
    if (!mounted) return;
    setState(() {
      _sending = null;
      _outcome = outcome;
    });
    if (outcome == _Outcome.notSaved) return;
    await Future<void>.delayed(const Duration(seconds: 1));
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final id = widget.connectionId;
    final away = !ref.watch(gateAtHomeProvider(id));
    final current = ref.watch(peopleStateProvider(id)).valueOrNull?.caps ?? PeopleCaps.standard;
    final chips = [...peopleCapChoices, if (!peopleCapChoices.contains(current)) current];
    final busy = _sending != null || _outcome == _Outcome.saved || _outcome == _Outcome.sent;
    final said = switch (_outcome) {
      null => null,
      _Outcome.saved => l10n.peopleLimitsSaved,
      _Outcome.notSaved => l10n.peopleLimitsNotSaved,
      _Outcome.sent => l10n.peopleLimitsSent,
    };
    return Scaffold(
      appBar: AppBar(title: Text(l10n.peopleLimits)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in chips)
                  ChoiceChip(
                    key: Key('people-cap-${c.hour}-${c.day}'),
                    label: Text(l10n.peopleLimitsChip(c.hour, c.day)),
                    selected: (_sending ?? current) == c,
                    onSelected: busy || (away && !c.atOrBelow(current))
                        ? null
                        : (_) => c == current ? null : _set(c, away: away),
                  ),
              ],
            ),
            if (_sending != null) const Padding(padding: EdgeInsets.only(top: 16), child: Center(child: CircularProgressIndicator())),
            if (said != null) ...[
              const SizedBox(height: 16),
              Text(
                said,
                key: const Key('people-limits-outcome'),
                style: _outcome == _Outcome.notSaved ? TextStyle(color: theme.colorScheme.error) : theme.textTheme.titleMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
