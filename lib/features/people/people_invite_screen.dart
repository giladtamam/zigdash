/// ZigGate people: an invite link, `https://zigdash.app/i/<token>`.
/// Signed out, the person signs in first (the notice, their email address, the
/// code); then the invite is accepted and its Home opens. Every invite that
/// no longer works reads the same.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/router/routes.dart';
import '../panels/widgets/device_tile_panel.dart' show ltr;
import 'people_client.dart';
import 'people_homes.dart';
import 'people_account.dart' show peopleAccountProvider, peopleSessionProvider;
import 'people_push.dart';

enum _Step { confirm, accepting, notice, email, code, gone }

class PeopleInviteScreen extends ConsumerStatefulWidget {
  const PeopleInviteScreen({super.key, required this.token});

  final String token;

  @override
  ConsumerState<PeopleInviteScreen> createState() => _PeopleInviteScreenState();
}

class _PeopleInviteScreenState extends ConsumerState<PeopleInviteScreen> {
  var _step = _Step.accepting;
  var _busy = false;
  String? _error;
  Future<void> Function()? _retry;
  PeopleNotice? _notice;
  String? _signedInAs;
  final _email = TextEditingController();
  final _code = TextEditingController();

  PeopleClient get _client => ref.read(peopleClientProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run(_start));
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() step) async {
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _retry = null;
    });
    await step();
    if (mounted) setState(() => _busy = false);
  }

  void _fail(String error, [Future<void> Function()? retry]) {
    if (!mounted) return;
    setState(() {
      _error = error;
      _retry = retry;
    });
  }

  void _go(_Step step) {
    if (mounted) setState(() => _step = step);
  }

  Future<void> _start() async {
    final session = await _client.session();
    if (session == null) return _loadNotice();
    // Signed in already: the person accepts with a tap, never by a link alone.
    if (mounted) setState(() => _signedInAs = session.contact);
    _go(_Step.confirm);
  }

  /// The invite is for someone else than who is signed in on this phone.
  Future<void> _signInAgain() async {
    await ref.read(peopleAccountProvider).signOut();
    if (mounted) await _loadNotice();
  }

  /// The code step goes back to the address; any other leaves.
  void _back() {
    if (_step == _Step.code) {
      _code.clear();
      setState(() {
        _step = _Step.email;
        _error = null;
      });
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.start);
    }
  }

  Future<void> _loadNotice() async {
    final l10n = context.l10n;
    _go(_Step.notice);
    final notice = await _client.notice(lang: Localizations.localeOf(context).languageCode);
    if (notice == null) return _fail(l10n.peopleUnreachable, _loadNotice);
    if (mounted) setState(() => _notice = notice);
  }

  Future<void> _sendCode() async {
    final l10n = context.l10n;
    final r = await _client.startSignIn(_email.text, _notice!, lang: Localizations.localeOf(context).languageCode);
    switch (r) {
      case PeopleStart.sent:
        _go(_Step.code);
      case PeopleStart.badEmail:
        _fail(l10n.peopleBadEmail);
      case PeopleStart.badNumber:
        _fail(l10n.peopleBadNumber);
      case PeopleStart.tooMany:
        _fail(l10n.peopleTooMany);
      case PeopleStart.sendDown:
        _fail(l10n.peopleSendDown);
      case PeopleStart.unreachable:
        _fail(l10n.peopleUnreachable);
      case PeopleStart.refused:
        _fail(l10n.peopleRefused);
    }
  }

  Future<void> _signIn() async {
    final l10n = context.l10n;
    final r = await _client.verifySignIn(_email.text, _code.text);
    if (!mounted) return;
    switch (r) {
      case PeopleVerify.signedIn:
        ref.invalidate(peopleSessionProvider);
        unawaited(ref.read(peoplePushProvider).sync());
        return _accept();
      case PeopleVerify.wrongCode:
        _fail(l10n.peopleWrongCode);
      case PeopleVerify.deviceTaken:
        _code.clear();
        _go(_Step.email); // a new code works, with a new key
        _fail(l10n.peopleDeviceTaken);
      case PeopleVerify.revoked:
        _fail(l10n.peopleRevoked);
      case PeopleVerify.unreachable:
        _fail(l10n.peopleUnreachable);
      case PeopleVerify.refused:
        _fail(l10n.peopleRefused);
    }
  }

  /// Accepts the invite, then opens the Homes with the new one in them.
  Future<void> _accept() async {
    final l10n = context.l10n;
    _go(_Step.accepting);
    final homes = ref.read(peopleHomesProvider.notifier);
    final (r, home) = await _client.acceptInvite(widget.token);
    // Kept also when the person went back meanwhile.
    if (r == PeopleAccept.accepted && home != null) await homes.added(home);
    if (!mounted) return;
    switch (r) {
      case PeopleAccept.accepted when home != null:
        // Signed out meanwhile: the Home went with the sign-in.
        if (await homes.refresh() == PeopleCall.signedOut) return _loadNotice();
        if (mounted) context.go(Routes.peopleHome(home));
      case PeopleAccept.gone:
        _go(_Step.gone);
      case PeopleAccept.signedOut:
        await _loadNotice();
      case PeopleAccept.unreachable:
        _fail(l10n.peopleUnreachable, _accept);
      case PeopleAccept.accepted || PeopleAccept.refused:
        _fail(l10n.peopleRefused, _accept);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final body = <Widget>[
      ...switch (_step) {
        _Step.confirm => [
            Text(l10n.peopleInviteIntro, key: const Key('people-invite-intro'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-accept'),
              onPressed: _busy ? null : _accept,
              child: Text(l10n.peopleInviteAccept),
            ),
            if (_signedInAs case final contact?) ...[
              const SizedBox(height: 24),
              Text(l10n.peopleSignedInAs(ltr(contact)), key: const Key('people-signed-in')),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const Key('people-not-you'),
                  onPressed: _busy ? null : () => _run(_signInAgain),
                  child: Text(l10n.peopleNotYou),
                ),
              ),
            ],
          ],
        _Step.accepting => [
            if (_error == null) const Center(key: Key('people-busy'), child: CircularProgressIndicator()),
          ],
        _Step.notice => [
            if (_notice != null) ...[
              Text(_notice!.text, key: const Key('people-notice')),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('people-agree'),
                onPressed: _busy ? null : () => _go(_Step.email),
                child: Text(l10n.peopleAgree),
              ),
            ] else if (_error == null)
              const Center(child: CircularProgressIndicator()),
          ],
        _Step.email => [
            TextField(
              key: const Key('people-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(labelText: l10n.peopleEmail),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-send-code'),
              onPressed: _busy ? null : () => _run(_sendCode),
              child: Text(l10n.peopleSendCode),
            ),
          ],
        _Step.code => [
            TextField(
              key: const Key('people-code'),
              controller: _code,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              decoration: InputDecoration(labelText: l10n.peopleEmailCode),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-sign-in'),
              onPressed: _busy ? null : () => _run(_signIn),
              child: Text(l10n.peopleSignIn),
            ),
          ],
        _Step.gone => [
            Text(l10n.peopleInviteGone, key: const Key('people-invite-gone'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-invite-continue'),
              onPressed: () => context.go(Routes.start),
              child: Text(l10n.peopleContinue),
            ),
          ],
      },
      if (_error != null) ...[
        const SizedBox(height: 16),
        Text(_error!, key: const Key('people-error'), style: TextStyle(color: theme.colorScheme.error)),
        if (_retry != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              key: const Key('people-retry'),
              onPressed: _busy ? null : () => _run(_retry!),
              child: Text(l10n.retry),
            ),
          ),
        ],
      ],
    ];
    return PopScope(
      canPop: _step != _Step.code,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: Scaffold(
      appBar: AppBar(
        leading: BackButton(
          key: const Key('people-invite-back'),
          onPressed: _back,
        ),
        title: Text(l10n.peopleInviteTitle),
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: body),
      ),
      ),
    );
  }
}
