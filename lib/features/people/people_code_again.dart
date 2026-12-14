/// "Send a new code" under a People code step (people-polish.md, change 3):
/// off for [peopleCodeAgainAfter] after each code sent, the one that opened
/// the step included. The verifier keeps its own limits on codes.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';

/// How long "Send a new code" stays off after a code is sent.
const peopleCodeAgainAfter = Duration(seconds: 30);

class PeopleCodeAgain extends StatefulWidget {
  const PeopleCodeAgain({super.key, required this.sends, required this.busy, required this.onPressed});

  /// Counts the codes sent: each new one turns the button off again.
  final int sends;

  /// A call is on its way: off as well.
  final bool busy;

  final VoidCallback onPressed;

  @override
  State<PeopleCodeAgain> createState() => _PeopleCodeAgainState();
}

class _PeopleCodeAgainState extends State<PeopleCodeAgain> {
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(PeopleCodeAgain old) {
    super.didUpdateWidget(old);
    if (widget.sends != old.sends) _start();
  }

  void _start() {
    _wait?.cancel();
    _wait = Timer(peopleCodeAgainAfter, () {
      if (mounted) setState(() => _wait = null);
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const Key('people-code-again'),
          onPressed: widget.busy || _wait != null ? null : widget.onPressed,
          child: Text(context.l10n.peopleCodeAgain),
        ),
      );
}
