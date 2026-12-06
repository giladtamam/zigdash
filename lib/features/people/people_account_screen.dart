import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/router/routes.dart';
import '../panels/widgets/device_tile_panel.dart' show ltr;
import 'people_account.dart';
import 'people_client.dart';

/// Settings › Gate access (people P15): the number this phone is signed in
/// with, sign out, and Delete my account.
class PeopleAccountScreen extends ConsumerStatefulWidget {
  const PeopleAccountScreen({super.key});

  @override
  ConsumerState<PeopleAccountScreen> createState() => _PeopleAccountScreenState();
}

class _PeopleAccountScreenState extends ConsumerState<PeopleAccountScreen> {
  var _busy = false;

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await ref.read(peopleAccountProvider).signOut();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) context.go(Routes.start);
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final account = ref.read(peopleAccountProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    // The Homes asked again first: who owns which may have changed.
    final (checked, owned) = await account.beforeDelete();
    if (!mounted) return;
    setState(() => _busy = false);
    if (checked != PeopleCall.ok) {
      messenger.showSnackBar(SnackBar(
        content: Text(switch (checked) {
          PeopleCall.signedOut => l10n.peopleDeleteSignedOut,
          PeopleCall.unreachable => l10n.peopleUnreachable,
          PeopleCall.tooMany => l10n.peopleWaitMoment,
          _ => l10n.peopleRefused,
        }),
      ));
      if (checked == PeopleCall.signedOut) context.go(Routes.start);
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.peopleDeleteConfirm),
        content: owned.isEmpty ? null : Text(l10n.peopleDeleteOwnerConfirm, key: const Key('people-delete-owner')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          TextButton(
            key: const Key('people-delete-yes'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    final r = await account.delete(owned: owned);
    if (!mounted) return;
    if (r == PeopleDelete.deleted) return context.go(Routes.start);
    setState(() => _busy = false);
    final text = switch (r) {
      PeopleDelete.pending => l10n.peopleDeletePending,
      PeopleDelete.owner => l10n.peopleDeleteOwner,
      PeopleDelete.signedOut => l10n.peopleDeleteSignedOut,
      PeopleDelete.unreachable => l10n.peopleUnreachable,
      _ => l10n.peopleRefused,
    };
    messenger.showSnackBar(SnackBar(content: Text(text)));
    // Signed out here too: nothing left on this screen.
    if (r == PeopleDelete.signedOut) context.go(Routes.start);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = ref.watch(peopleSessionProvider).valueOrNull;
    final error = Theme.of(context).colorScheme.error;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.peopleGateAccess)),
      body: ListView(
        children: [
          if (session?.contact case final contact?)
            ListTile(
              leading: Icon(contact.contains('@') ? Icons.email_outlined : Icons.phone_iphone),
              title: Text(ltr(contact), key: const Key('people-account-contact')),
            ),
          ListTile(
            key: const Key('people-sign-out'),
            enabled: !_busy,
            leading: const Icon(Icons.logout),
            title: Text(l10n.peopleSignOut),
            onTap: _signOut,
          ),
          ListTile(
            key: const Key('people-delete'),
            enabled: !_busy,
            leading: Icon(Icons.delete_outline, color: error),
            title: Text(l10n.peopleDeleteAccount, style: TextStyle(color: error)),
            onTap: _delete,
          ),
        ],
      ),
    );
  }
}
