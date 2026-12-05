/// ZigGate people P19: a pending ownership move of a Home, opened only from
/// its notification. One action: cancel it, from any full-home phone with
/// the Home's relay phone login (support.mjs, `POST /v1/people/move/cancel
/// {home, effective}`: this move only, never a newer one).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../alerts/alert_event.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../remote/remote_home.dart' show remoteHomeStoreProvider;
import 'people_client.dart';

/// The move a notification tap opens [PeopleMoveScreen] on, as the route's
/// `extra`: never from the address (a link can open that).
class PeopleMove {
  const PeopleMove(this.kind, {this.masked, this.effective});

  /// peopleOwnerMove or peopleOwnerPhone.
  final String kind;
  final String? masked;
  final int? effective;

  /// [extra] when it is a move of a kind the screen shows, with a date in
  /// range (its cancel names that move only); else null.
  static PeopleMove? of(Object? extra) => extra is PeopleMove &&
          AlertEvent.moveScreenKinds.contains(extra.kind) &&
          AlertEvent.effectiveMs(extra.effective) != null
      ? extra
      : null;
}

class PeopleMoveScreen extends ConsumerStatefulWidget {
  const PeopleMoveScreen({
    super.key,
    required this.connectionId,
    required this.kind,
    this.masked,
    this.effective,
  });

  final String connectionId;

  /// peopleOwnerMove or peopleOwnerPhone.
  final String kind;
  final String? masked;

  /// When the move takes effect (ms).
  final int? effective;

  @override
  ConsumerState<PeopleMoveScreen> createState() => _PeopleMoveScreenState();
}

class _PeopleMoveScreenState extends ConsumerState<PeopleMoveScreen> {
  var _busy = false;

  /// The confirm is open: busy, with no spinner behind it.
  var _asking = false;
  PeopleMoveCancel? _outcome;

  Future<void> _cancel() async {
    final l10n = context.l10n;
    // Busy from the first tap: a second one opens no second confirm.
    if (_busy) return;
    setState(() {
      _busy = true;
      _asking = true;
    });
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.peopleMoveCancelConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.peopleMoveKeep),
          ),
          FilledButton(
            key: const Key('people-move-cancel-yes'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.peopleMoveCancel),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (yes != true) return setState(() => _busy = _asking = false);
    setState(() {
      _asking = false;
      _outcome = null;
    });
    final login = await ref.read(remoteHomeStoreProvider).read(widget.connectionId);
    final r = login == null ? PeopleMoveCancel.notPhone : await ref.read(peopleClientProvider).cancelMove(login, effective: widget.effective);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _outcome = r;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final line = AlertEvent(
      kind: widget.kind,
      connectionId: widget.connectionId,
      device: null,
      name: '',
      home: '',
      cleared: false,
      at: DateTime.now(),
      masked: widget.masked,
      effective: switch (AlertEvent.effectiveMs(widget.effective)) {
        null => null,
        final ms => DateTime.fromMillisecondsSinceEpoch(ms),
      },
    ).text(l10n, oneHome: true);
    final done = _outcome == PeopleMoveCancel.cancelled || _outcome == PeopleMoveCancel.nothing;
    final said = switch (_outcome) {
      null => null,
      PeopleMoveCancel.cancelled => l10n.peopleMoveCancelled,
      PeopleMoveCancel.nothing => l10n.peopleMoveNothing,
      PeopleMoveCancel.notPhone => l10n.peopleMoveNotPhone,
      PeopleMoveCancel.unreachable => l10n.peopleUnreachable,
      PeopleMoveCancel.refused => l10n.peopleRefused,
    };
    return Scaffold(
      appBar: AppBar(title: Text(l10n.peopleMoveTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(line, key: const Key('people-move-line'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            if (!done)
              FilledButton(
                key: const Key('people-move-cancel'),
                onPressed: _busy ? null : _cancel,
                child: Text(l10n.peopleMoveCancel),
              ),
            if (_busy && !_asking) const Padding(padding: EdgeInsets.only(top: 16), child: Center(child: CircularProgressIndicator())),
            if (said != null) ...[
              const SizedBox(height: 16),
              Text(
                said,
                key: const Key('people-move-outcome'),
                style: done ? theme.textTheme.titleMedium : TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
