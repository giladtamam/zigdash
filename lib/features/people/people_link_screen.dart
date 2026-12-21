/// ZigGate people: the owner makes a one-time link to a gate (people P16b).
/// The gate (none to pick when the Home has one), then the label, days and
/// presses; once made, the link to share (relay/verifier/links.mjs).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n_ext.dart';
import '../../shortcuts/shortcut_service.dart' show appChannel;
import 'people_client.dart';
import 'people_homes.dart';

/// Opens Android's share sheet with [text]; false where there is none.
/// Replaced in tests.
@visibleForTesting
Future<bool> Function(String text, String title) shareLink = (text, title) async =>
    await appChannel.invokeMethod<bool>('shareText', {'text': text, 'title': title}) ?? false;

class PeopleLinkScreen extends ConsumerStatefulWidget {
  const PeopleLinkScreen({super.key, required this.home, required this.gates});

  /// The Home's id on the verifier.
  final String home;

  /// The Home's People gates.
  final List<PeopleGate> gates;

  @override
  ConsumerState<PeopleLinkScreen> createState() => _PeopleLinkScreenState();
}

class _PeopleLinkScreenState extends ConsumerState<PeopleLinkScreen> {
  final _label = TextEditingController();

  /// The gate picked; one gate: that one.
  late PeopleGate? _gate = widget.gates.length == 1 ? widget.gates.single : null;
  var _days = 1;
  var _presses = 1;
  var _busy = false;
  String? _error;

  /// The link, once made.
  String? _url;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _make() async {
    // One link at a time: a tap while one is being made is dropped.
    if (_busy) return;
    final l10n = context.l10n;
    final label = _label.text.trim();
    if (!peopleLinkLabel.hasMatch(label)) {
      setState(() => _error = l10n.peopleLinkBadLabel);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final (r, url) = await ref
        .read(peopleClientProvider)
        .makeLink(widget.home, gate: _gate!.key, label: label, days: _days, presses: _presses);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _url = url;
      _error = switch (r) {
        PeopleLinkMade.made => null,
        PeopleLinkMade.badLabel => l10n.peopleLinkBadLabel,
        PeopleLinkMade.notPeopleGate => l10n.peopleLinkNotPeopleGate,
        PeopleLinkMade.offline => l10n.peopleLinkOffline,
        PeopleLinkMade.planEnded => l10n.plusEndedNoDate,
        PeopleLinkMade.tooManyLive => l10n.peopleLinkTooManyLive,
        PeopleLinkMade.tooMany => l10n.peopleLinkTooMany,
        PeopleLinkMade.wait => l10n.peopleWaitMoment,
        PeopleLinkMade.signedOut => l10n.peopleSignedOut,
        PeopleLinkMade.unreachable => l10n.peopleUnreachable,
        PeopleLinkMade.refused => l10n.peopleRefused,
      };
    });
  }

  /// The share sheet; where there is none (or it fails), the link copied.
  Future<void> _share(String url) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    var shared = false;
    try {
      shared = await shareLink(url, l10n.peopleLinkShare);
    } catch (_) {}
    if (!shared) {
      await Clipboard.setData(ClipboardData(text: url));
      messenger.showSnackBar(SnackBar(content: Text(l10n.peopleLinkCopied)));
    }
  }

  /// Back from the details goes to the gates when there was a choice.
  // Not while a link is being made: its URL would be lost.
  bool get _canPop => !_busy && (_url != null || _gate == null || widget.gates.length == 1);

  Widget _chips(String title, int count, int value, String key, ValueChanged<int> pick) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var n = 1; n <= count; n++)
              ChoiceChip(
                key: ValueKey('$key-$n'),
                label: Text('$n'),
                selected: value == n,
                onSelected: _busy ? null : (_) => setState(() => pick(n)),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final url = _url;
    final gate = _gate;
    final List<Widget> body;
    if (url != null) {
      body = [
        SelectableText(url, key: const Key('people-link-url'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 16),
        Text(l10n.peopleLinkAnyone),
        const SizedBox(height: 4),
        Text(l10n.peopleLinkSendBy),
        const SizedBox(height: 24),
        FilledButton.icon(
          key: const Key('people-link-share'),
          icon: const Icon(Icons.share),
          label: Text(l10n.peopleLinkShare),
          onPressed: () => _share(url),
        ),
      ];
    } else if (gate == null) {
      body = [
        Text(l10n.peopleLinkGate, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final g in widget.gates)
          ListTile(
            key: ValueKey('people-link-gate-${g.key}'),
            leading: const Icon(Icons.door_sliding_outlined),
            title: Text(g.name ?? l10n.peopleLinkGateNoName),
            onTap: () => setState(() => _gate = g),
          ),
      ];
    } else {
      body = [
        TextField(
          key: const Key('people-link-label'),
          controller: _label,
          enabled: !_busy,
          autofocus: true,
          maxLength: 30,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: l10n.peopleLinkLabel, errorText: _error),
          onSubmitted: (_) => _make(),
        ),
        const SizedBox(height: 16),
        _chips(l10n.peopleLinkDays, 7, _days, 'people-link-days', (n) => _days = n),
        const SizedBox(height: 16),
        _chips(l10n.peopleLinkPresses, 10, _presses, 'people-link-presses', (n) => _presses = n),
        const SizedBox(height: 24),
        FilledButton(
          key: const Key('people-link-make'),
          onPressed: _busy ? null : _make,
          child: _busy
              ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(l10n.peopleLinkMake),
        ),
      ];
    }
    return PopScope(
      canPop: _canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) {
          setState(() {
            _gate = null;
            _error = null;
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(gate == null ? l10n.peopleLinkNew : gate.name ?? l10n.peopleLinkGateNoName)),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(16), children: body),
        ),
      ),
    );
  }
}
