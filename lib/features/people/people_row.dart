import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../remote/remote_home.dart';
import 'people_client.dart';
import 'people_homes.dart' show PeopleHome;
import 'people_hub.dart';
import 'people_on_screen.dart';
import 'people_screen.dart';

/// People on the Remote control page (People needs remote control): on
/// opens the steps that turn it on; off asks, then turns it off at home or
/// from away. On, on the owner's signed-in phone, the row opens the People
/// screen and its switch turns People off.
class PeopleRow extends ConsumerStatefulWidget {
  const PeopleRow({super.key, required this.connectionId});

  final String connectionId;

  @override
  ConsumerState<PeopleRow> createState() => _PeopleRowState();
}

class _PeopleRowState extends ConsumerState<PeopleRow> {
  var _busy = false;

  Future<void> _turnOn() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PeopleOnScreen(connectionId: widget.connectionId)),
    );
    if (mounted) ref.invalidate(peopleOnProvider(widget.connectionId));
  }

  Future<void> _turnOff() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.peopleTurnOff),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.peopleTurnOffYes)),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    final id = widget.connectionId;
    final login = await ref.read(remoteHomeStoreProvider).read(id);
    final mgr = await ref.read(mqttManagerProvider(id).future);
    final r = login == null
        ? null
        : await peopleTurnOff(
          mgr: mgr,
          login: login,
          client: ref.read(peopleClientProvider),
          prefs: ref.read(sharedPreferencesProvider),
          connectionId: id,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    final error = switch (r) {
      null when login == null => l10n.peopleRefused,
      null => l10n.peopleHubNoAnswer,
      // Off at the hub: a phone that isn't the owner's can't drop the keys, and needn't.
      PeopleCall.ok || PeopleCall.notOwner || PeopleCall.signedOut => null,
      // Kept: sent again at the next start; the row says so.
      PeopleCall.unreachable => null,
      _ => l10n.peopleRefused,
    };
    if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
    ref.invalidate(peopleOnProvider(id));
    ref.invalidate(peopleDropWaitingProvider(id));
  }

  Future<void> _open(PeopleHome home) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => PeopleScreen(home: home.home, connectionId: widget.connectionId, name: home.name)),
    );
    if (mounted) ref.invalidate(peopleOwnedHomeProvider(widget.connectionId));
  }

  @override
  Widget build(BuildContext context) {
    final on = ref.watch(peopleOnProvider(widget.connectionId));
    final waiting = ref.watch(peopleDropWaitingProvider(widget.connectionId)).valueOrNull ?? false;
    final owner = on ? ref.watch(peopleOwnedHomeProvider(widget.connectionId)) : null;
    final owned = owner?.valueOrNull;
    if (owned != null) {
      return ListTile(
        key: const Key('people-row'),
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.group_outlined),
        title: Text(context.l10n.peopleTitle),
        onTap: () => _open(owned),
        trailing: Switch(
          key: const Key('people-switch'),
          value: true,
          onChanged: _busy ? null : (v) => v ? null : _turnOff(),
        ),
      );
    }
    return SwitchListTile(
      key: const Key('people-row'),
      contentPadding: EdgeInsets.zero,
      secondary: const Icon(Icons.group_outlined),
      title: Text(context.l10n.peopleTitle),
      subtitle: waiting && !on ? Text(context.l10n.peopleDropLater, key: const Key('people-drop-later')) : null,
      value: on,
      // Not yet known whether it's the owner's: a tap meant for People
      // mustn't turn it off.
      onChanged: _busy || (owner?.isLoading ?? false) ? null : (v) => v ? _turnOn() : _turnOff(),
    );
  }
}
