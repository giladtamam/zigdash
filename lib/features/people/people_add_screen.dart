/// ZigGate people: the owner invites a person to a Home (people P16b). The
/// name, then the number; the verifier texts them the invite link
/// (relay/verifier/invites.mjs). Pops true once sent.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import 'people_client.dart';

class PeopleAddScreen extends ConsumerStatefulWidget {
  const PeopleAddScreen({super.key, required this.home});

  /// The Home's id on the verifier.
  final String home;

  @override
  ConsumerState<PeopleAddScreen> createState() => _PeopleAddScreenState();
}

class _PeopleAddScreenState extends ConsumerState<PeopleAddScreen> {
  final _name = TextEditingController();
  final _number = TextEditingController();

  /// The number step, once the name is in.
  var _numberStep = false;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _number.dispose();
    super.dispose();
  }

  void _next() {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = context.l10n.peopleInviteBadName);
      return;
    }
    setState(() {
      _numberStep = true;
      _error = null;
    });
  }

  Future<void> _send() async {
    // One invite at a time: a tap while one is sending is dropped.
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await ref.read(peopleClientProvider).invite(widget.home, _name.text.trim(), _number.text);
    if (!mounted) return;
    if (r == PeopleInvited.sent) {
      Navigator.of(context).pop(true);
      return;
    }
    final l10n = context.l10n;
    setState(() {
      _busy = false;
      // A refused name: back to it.
      if (r == PeopleInvited.badName) _numberStep = false;
      _error = switch (r) {
        PeopleInvited.badName => l10n.peopleInviteBadName,
        PeopleInvited.badNumber => l10n.peopleBadNumber,
        PeopleInvited.member => l10n.peopleInviteMember,
        PeopleInvited.tooMany => l10n.peopleInviteTooMany,
        PeopleInvited.wait => l10n.peopleWaitMoment,
        PeopleInvited.later => l10n.peopleTryLater,
        PeopleInvited.sendDown => l10n.peopleInviteSmsDown,
        PeopleInvited.unreachable => l10n.peopleUnreachable,
        _ => l10n.peopleRefused,
      };
    });
  }

  /// Back from the number goes to the name, not out.
  void _back() => setState(() {
        _numberStep = false;
        _error = null;
      });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final Widget field;
    final Widget button;
    if (!_numberStep) {
      field = TextField(
        key: const Key('people-add-name'),
        controller: _name,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: l10n.peopleInviteName, errorText: _error),
        onSubmitted: (_) => _next(),
      );
      button = FilledButton(key: const Key('people-add-next'), onPressed: _next, child: Text(l10n.peopleNext));
    } else {
      field = TextField(
        key: const Key('people-add-number'),
        controller: _number,
        autofocus: true,
        keyboardType: TextInputType.phone,
        decoration: InputDecoration(labelText: l10n.peopleInviteNumber, hintText: '05…', errorText: _error),
        onSubmitted: (_) => _send(),
      );
      button = FilledButton(
        key: const Key('people-add-send'),
        onPressed: _busy ? null : _send,
        child: _busy
            ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Text(l10n.peopleInviteSend),
      );
    }
    return PopScope(
      canPop: !_numberStep,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _back();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.peopleInviteAdd)),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [field, const SizedBox(height: 16), button],
          ),
        ),
      ),
    );
  }
}
