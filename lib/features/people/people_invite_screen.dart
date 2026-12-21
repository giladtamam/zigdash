/// ZigGate people: an invite link, `https://zigdash.app/i/<token>`.
/// Signed out, the person signs in first (the notice, their email address, the
/// code); then the invite is accepted and its Home opens. Every invite that
/// no longer works reads the same, but someone who signed in with one gets to
/// the gates they have already. Without a token (the first screen's "Sign in
/// to open a gate"), only that: sign in, then their gates.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../core/router/routes.dart';
import '../../data/database/database.dart' show Connection;
import '../../data/repositories/connection_repo.dart' show connectionsStreamProvider;
import '../onboarding/demo_service.dart' show isDemoConnection;
import '../panels/widgets/device_tile_panel.dart' show ltr;
import 'people_client.dart';
import 'people_homes.dart';
import 'people_account.dart' show peopleAccountProvider, peopleSessionProvider;
import 'people_code_again.dart';
import 'people_push.dart';
import 'people_wait_poll.dart';

enum _Step { confirm, accepting, notice, email, code, gone, waiting, none }

/// Whether [connections] holds a hub of this phone's own: any connection
/// but the demo home. Not read within [within], or not at all: none, which
/// keeps the sign-in as it was (people-polish.md, change 4).
Future<bool> peopleHasHub(Future<List<Connection>> connections, {Duration within = const Duration(seconds: 2)}) async {
  try {
    final all = await connections.timeout(within);
    return all.any((c) => !isDemoConnection(c.host));
  } catch (_) {
    return false;
  }
}

/// Where a sign-in ends once its Homes are heard.
sealed class PeopleSignInEnd {
  const PeopleSignInEnd();
}

/// [home] opens, as a member's screen in place of the start.
final class PeopleSignInOpens extends PeopleSignInEnd {
  const PeopleSignInOpens(this.home);
  final String home;
}

/// Back where the sign-in was opened (Settings), the Homes listed.
final class PeopleSignInBack extends PeopleSignInEnd {
  const PeopleSignInBack();
}

/// The sign-in stays, saying why nothing opens.
final class PeopleSignInStays extends PeopleSignInEnd {
  const PeopleSignInStays(this.why);
  final PeopleSignInWhy why;
}

/// This phone waits for the owner; nothing is shared with this person; the
/// invite no longer works.
enum PeopleSignInWhy { waiting, none, gone }

/// Where the sign-in ends (people-polish.md, change 4): with an [invite],
/// only a Home shared with this person opens. Without one, a phone with a
/// [hub] of its own never opens its owner's own Home: it keeps its
/// dashboards and stays on "nothing shared". With [back] (Settings › Gate
/// access), such a phone goes back as soon as it has Homes. A phone with no
/// hub opens a shared Home first, else its own: it has no dashboards to
/// keep. [waiting]: the kept flag that this phone waits for an owner.
PeopleSignInEnd peopleSignInEnd({
  required bool invite,
  required bool back,
  required bool hub,
  required List<PeopleHome> homes,
  required bool waiting,
}) {
  if (!invite && back && hub && homes.isNotEmpty) return const PeopleSignInBack();
  // Their own Home is not what an invite is about: an owner trying an old
  // link stays with their dashboards.
  final shared = homes.where((h) => h.role != 'owner');
  final open = shared.where((h) => !h.pending).firstOrNull ?? shared.firstOrNull ?? (invite || hub ? null : homes.firstOrNull);
  if (open != null) return PeopleSignInOpens(open.home);
  return PeopleSignInStays(waiting
      ? PeopleSignInWhy.waiting
      : invite
          ? PeopleSignInWhy.gone
          : PeopleSignInWhy.none);
}

class PeopleInviteScreen extends ConsumerStatefulWidget {
  const PeopleInviteScreen({super.key, this.token, this.back = false});

  /// The sign-in without an invite at [uri], [Routes.peopleSignIn] or
  /// [Routes.peopleSignInBack].
  factory PeopleInviteScreen.signIn(Uri uri) => PeopleInviteScreen(back: uri.queryParameters['back'] == '1');

  /// The invite, or null to sign in without one.
  final String? token;

  /// Opened from Settings › Gate access while signed out: on a phone with a
  /// hub of its own, back there once signed in (people-polish.md, D1 (a)).
  final bool back;

  @override
  ConsumerState<PeopleInviteScreen> createState() => _PeopleInviteScreenState();
}

class _PeopleInviteScreenState extends ConsumerState<PeopleInviteScreen> with WidgetsBindingObserver {
  var _step = _Step.accepting;
  var _busy = false;
  String? _error;
  Future<void> Function()? _retry;
  PeopleNotice? _notice;
  String? _signedInAs;
  final _email = TextEditingController();
  final _code = TextEditingController();

  /// Codes sent: "Send a new code" waits after each.
  var _sends = 0;

  /// While this phone waits for the owner: asks again by itself (people-invite-simple.md, step A1).
  late final _poll = PeopleWaitPoll(_openHomesQuietly);

  PeopleClient get _client => ref.read(peopleClientProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _run(_start));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll.dispose();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Back in the app while waiting: the owner may have approved meanwhile.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _poll.foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed && _step == _Step.waiting && !_busy) _run(_openHomes);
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
    if (widget.token == null) return _openHomes();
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
        // A new code replaces the last one.
        _code.clear();
        _sends++;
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
      // Never here: an invited sign-in sends no Home.
      case PeopleStart.refused || PeopleStart.notOffered:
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
        // Homes kept from a sign-in that ended by itself may be someone else's.
        await ref.read(peopleHomesProvider.notifier).clear();
        final session = await _client.session();
        if (!mounted) return;
        setState(() => _signedInAs = session?.contact);
        return widget.token == null ? _openHomes() : _accept(signedInNow: true);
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

  /// Opens a gate this person has already, or says why there is none: this
  /// phone waits for the owner, or nothing is shared with them (an invite
  /// that no longer works says that instead); [peopleSignInEnd] decides.
  Future<void> _openHomes() async {
    final l10n = context.l10n;
    final waited = _step == _Step.waiting;
    if (!waited) _go(_Step.accepting);
    final homes = ref.read(peopleHomesProvider.notifier);
    // Only a sign-in without an invite asks whether the phone has a hub.
    final hub = widget.token == null ? peopleHasHub(ref.read(connectionsStreamProvider.future)) : Future.value(false);
    final r = await homes.refresh();
    if (!mounted) return;
    switch (r) {
      case PeopleCall.ok:
        final hasHub = await hub;
        if (!mounted) return;
        final end = peopleSignInEnd(
          invite: widget.token != null,
          back: widget.back,
          hub: hasHub,
          homes: ref.read(peopleHomesProvider),
          waiting: homes.waiting,
        );
        switch (end) {
          // A wait that ended had push register again in the refresh.
          case PeopleSignInOpens(:final home):
            context.go(Routes.peopleHome(home));
          case PeopleSignInBack():
            _back();
          case PeopleSignInStays(:final why):
            _go(switch (why) {
              PeopleSignInWhy.waiting => _Step.waiting,
              PeopleSignInWhy.none => _Step.none,
              PeopleSignInWhy.gone => _Step.gone,
            });
        }
      case PeopleCall.signedOut:
        await _loadNotice();
      case PeopleCall.unreachable:
        _fail(l10n.peopleUnreachable, _openHomes);
      case PeopleCall.tooMany:
        _fail(l10n.peopleWaitMoment, _openHomes);
      default:
        _fail(l10n.peopleRefused, _openHomes);
    }
  }

  /// An ask of its own while waiting: moves on only when there is a Home to
  /// open (or Settings to go back to); otherwise nothing changes on screen.
  /// No spinner, no error, an error showing stays, and the button stays as
  /// it is. Nothing while the button's own ask runs.
  Future<void> _openHomesQuietly() async {
    bool moved() => _busy || _step != _Step.waiting;
    if (!mounted || moved()) return;
    final homes = ref.read(peopleHomesProvider.notifier);
    final hub = widget.token == null ? peopleHasHub(ref.read(connectionsStreamProvider.future)) : Future.value(false);
    final r = await homes.refresh();
    if (!mounted || moved() || r != PeopleCall.ok) return;
    final hasHub = await hub;
    if (!mounted || moved()) return;
    final end = peopleSignInEnd(
      invite: widget.token != null,
      back: widget.back,
      hub: hasHub,
      homes: ref.read(peopleHomesProvider),
      waiting: homes.waiting,
    );
    switch (end) {
      case PeopleSignInOpens(:final home):
        context.go(Routes.peopleHome(home));
      case PeopleSignInBack():
        _back();
      case PeopleSignInStays():
        break;
    }
  }

  /// Accepts the invite, then opens the Homes with the new one in them.
  /// [signedInNow]: the person came with this link to sign in, so one used
  /// already opens the gates they have.
  Future<void> _accept({bool signedInNow = false}) async {
    final l10n = context.l10n;
    _go(_Step.accepting);
    final homes = ref.read(peopleHomesProvider.notifier);
    final (r, home) = await _client.acceptInvite(widget.token!);
    // Kept also when the person went back meanwhile.
    if (r == PeopleAccept.accepted && home != null) await homes.added(home);
    if (!mounted) return;
    switch (r) {
      case PeopleAccept.accepted when home != null:
        // Signed out meanwhile: the Home went with the sign-in.
        if (await homes.refresh() == PeopleCall.signedOut) return _loadNotice();
        if (mounted) context.go(Routes.peopleHome(home));
      case PeopleAccept.gone:
        // Signed in before: said as it is when they have gates here (the
        // invite may be for someone else); with none, looked for too.
        if (!signedInNow && ref.read(peopleHomesProvider).isNotEmpty) return _go(_Step.gone);
        await _openHomes();
      case PeopleAccept.signedOut:
        await _loadNotice();
      case PeopleAccept.unreachable:
        _fail(l10n.peopleUnreachable, () => _accept(signedInNow: signedInNow));
      case PeopleAccept.accepted || PeopleAccept.refused:
        _fail(l10n.peopleRefused, () => _accept(signedInNow: signedInNow));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    _poll.waiting = _step == _Step.waiting;
    // Who is signed in here, and the way to be someone else.
    final signedInAs = [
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
    ];
    final body = <Widget>[
      ...switch (_step) {
        _Step.confirm => [
            Text(l10n.peopleInviteIntro, key: const Key('people-invite-intro'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-accept'),
              onPressed: _busy ? null : () => _run(_accept),
              child: Text(l10n.peopleInviteAccept),
            ),
            ...signedInAs,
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
              decoration: InputDecoration(
                labelText: l10n.peopleEmail,
                // No invite open: only an invited address gets a code. Not
                // said to someone back from Settings, who signed in before.
                helperText: widget.token == null && !widget.back ? l10n.peopleSignInEmailHint : null,
                helperMaxLines: 2,
              ),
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
            const SizedBox(height: 8),
            PeopleCodeAgain(sends: _sends, busy: _busy, onPressed: () => _run(_sendCode)),
          ],
        _Step.gone => [
            Text(l10n.peopleInviteGone, key: const Key('people-invite-gone'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-invite-continue'),
              onPressed: () => context.go(Routes.start),
              child: Text(l10n.peopleContinue),
            ),
            ...signedInAs,
          ],
        _Step.waiting => [
            Text(l10n.peopleHomePending, key: const Key('people-invite-waiting'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('people-invite-check'),
              onPressed: _busy ? null : () => _run(_openHomes),
              child: Text(l10n.peopleBrokerCheckAgain),
            ),
            ...signedInAs,
          ],
        _Step.none => [
            Text(l10n.peopleSignInNone, key: const Key('people-invite-none'), style: theme.textTheme.titleMedium),
            ...signedInAs,
          ],
      },
      if (_error != null) ...[
        const SizedBox(height: 16),
        Text(_error!, key: const Key('people-error'), style: TextStyle(color: theme.colorScheme.error)),
        if (_retry != null && _step != _Step.waiting) ...[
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
        title: Text(widget.token == null ? l10n.peopleGateAccess : l10n.peopleInviteTitle),
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: body),
      ),
      ),
    );
  }
}
