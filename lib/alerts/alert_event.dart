import 'dart:convert';

import '../l10n/app_localizations.dart';

/// One alert as the hub sends it (docs/design/alerts-2.3.md, "What it
/// sends"): the kind, which device, in which Home, and whether it fired or
/// cleared. The phone writes the words (CONTEXT.md: Notification).
class AlertEvent {
  const AlertEvent({
    required this.kind,
    required this.connectionId,
    required this.device,
    required this.name,
    required this.home,
    required this.cleared,
    this.value,
    required this.at,
    this.by,
    this.masked,
    this.effective,
    this.gates = const [],
    this.stateAnswers = 0,
  });

  /// `leak`, `smoke`, `opened`, `battery` or `test`; from the gate
  /// history's Engine (ziggate-history.md §2.2) also [gateKinds].
  final String kind;
  final String? connectionId;
  final String? device;
  final String name;
  final String home;
  final bool cleared;
  final num? value;
  final DateTime at;

  /// Who pressed the gate (a gate notice): the phone's name, null when
  /// none is known ("a phone").
  final String? by;

  /// An ownership move's notices (people P19): the new owner's masked
  /// contact (an owner move and its cancel) and when the move takes effect.
  final String? masked;
  final DateTime? effective;

  /// The Engine's masked number (+97250****123) or email address
  /// (n***@g***.com), as hub/src/people.js's PEOPLE_MASKED_RE: any other
  /// [masked] is never shown, so never a whole address.
  static final maskedShape = RegExp(
      r'^\+?[0-9]{0,6}\*{4,}[0-9]{0,4}$|^[a-z0-9*]\*{3}@[a-z0-9*]\*{3}\.[a-z0-9-]{1,63}$');

  /// [masked] when it has the Engine's shape: checked again here, since
  /// the move screen builds an event from a tap's fields, not [decode].
  String? get _shownMasked {
    final m = masked;
    return m != null && maskedShape.hasMatch(m) ? m : null;
  }

  /// The People digest: each gate's day, and how often the gate's state
  /// was asked.
  final List<PeopleDigestGate> gates;
  final int stateAnswers;

  /// The People notices the Engine tells full-home phones (people.js).
  static const peopleKinds = {
    'gateOpenedByPerson',
    'peopleCapReached',
    'peopleDigest',
    'peopleOwnerMove',
    'peopleOwnerPhone',
    'peopleMoveCancelled',
  };

  /// The move notices whose tap opens the move's cancel screen.
  static const moveScreenKinds = {'peopleOwnerMove', 'peopleOwnerPhone'};

  /// An ownership move's notices, each tied to its move by [effective].
  static const moveKinds = {
    'peopleOwnerMove',
    'peopleOwnerPhone',
    'peopleMoveCancelled',
  };

  /// The gate notices: opened by a press, pressed (a gate with no door
  /// sensor), left open for 5 minutes.
  static const gateKinds = {
    'gateOpened',
    'gatePressed',
    'gateLeftOpen',
    'gateButtonBattery',
  };

  bool get isGate => gateKinds.contains(kind);

  /// [v] when it is an int within DateTime's range (ms); else null.
  static int? effectiveMs(Object? v) =>
      v is int && v.abs() <= 8640000000000000 ? v : null;

  static AlertEvent? decode(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      // An effective that isn't a date drops the notice.
      final effective = effectiveMs(j['effective']);
      if (j['effective'] != null && effective == null) return null;
      return AlertEvent(
        kind: j['kind'] as String? ?? '',
        connectionId: j['connection'] as String?,
        device: j['device'] as String?,
        name: j['name'] as String? ?? '',
        home: j['home'] as String? ?? '',
        cleared: j['cleared'] == true,
        value: j['value'] is num ? j['value'] as num : null,
        at:
            DateTime.tryParse(j['at'] as String? ?? '')?.toLocal() ??
            DateTime.now(),
        by: j['by'] is String && (j['by'] as String).isNotEmpty
            ? j['by'] as String
            : null,
        // Only the Engine's shape: anything else isn't shown or carried.
        masked: j['masked'] is String &&
                maskedShape.hasMatch(j['masked'] as String)
            ? j['masked'] as String
            : null,
        effective: effective == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(effective),
        gates: [
          if (j['gates'] is List)
            for (final g in j['gates'] as List)
              if (g is Map) PeopleDigestGate.fromJson(g),
        ],
        stateAnswers: j['stateAnswers'] is num
            ? (j['stateAnswers'] as num).toInt()
            : 0,
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, Object?> toJson() => {
        'v': 1,
        'kind': kind,
        'connection': connectionId,
        'device': device,
        'name': name,
        'home': home,
        'cleared': cleared,
        'value': value,
        'at': at.toUtc().toIso8601String(),
        'by': by,
        if (masked != null) 'masked': masked,
        if (effective != null) 'effective': effective!.millisecondsSinceEpoch,
        if (gates.isNotEmpty) 'gates': [for (final g in gates) g.toJson()],
        if (stateAnswers != 0) 'stateAnswers': stateAnswers,
      };

  /// Leak and smoke ring; the rest (People's too) just show.
  bool get urgent => (kind == 'leak' || kind == 'smoke') && !cleared;

  /// The notification's text, in the app's language. [oneHome]: leave the
  /// Home's name out.
  String text(AppLocalizations l10n, {bool oneHome = false}) {
    final body = switch (kind) {
      'leak' => cleared ? l10n.alertLeakCleared(name) : l10n.alertLeak(name),
      'smoke' => cleared ? l10n.alertSmokeCleared(name) : l10n.alertSmoke(name),
      'opened' => l10n.alertOpened(name),
      'battery' => l10n.alertBattery(name, value?.round().toString() ?? '?'),
      'test' => l10n.alertTest,
      // The gate's name is always in the text: the title is the Home's.
      'gateOpened' => l10n.alertGateOpened(name, by ?? l10n.gateHistoryAPhone),
      'gatePressed' => l10n.alertGatePressed(
        name,
        by ?? l10n.gateHistoryAPhone,
      ),
      'gateLeftOpen' => l10n.alertGateLeftOpen(name),
      'gateButtonBattery' => l10n.alertGateButtonBattery(name),
      'gateOpenedByPerson' => by == null
          ? l10n.alertGateOpenedViaPeople(_gate(l10n))
          : l10n.alertGateOpened(_gate(l10n), by!),
      'peopleCapReached' => l10n.alertPeopleCapReached(_gate(l10n)),
      'peopleDigest' => _digest(l10n),
      // A contact only in the Engine's shape; else the line without one.
      'peopleOwnerMove' => switch (_shownMasked) {
          null => _onDate(
              l10n.peopleNoticeMovePending, l10n.peopleNoticeMovePendingSoon),
          final m => _onDate((d) => l10n.alertPeopleOwnerMove(_ltr(m), d),
              l10n.alertPeopleOwnerMoveSoon(_ltr(m))),
        },
      'peopleOwnerPhone' =>
        _onDate(l10n.alertPeopleOwnerPhone, l10n.peopleNoticePhonePendingSoon),
      'peopleMoveCancelled' => l10n.alertPeopleMoveCancelled,
      _ => name,
    };
    return oneHome || home.isEmpty ? body : '$body ($home)';
  }

  String _gate(AppLocalizations l10n) =>
      name.isEmpty ? l10n.gateDefaultName : name;

  /// The first of the day's presses, cap hits and state answers that had any.
  String _digest(AppLocalizations l10n) {
    var presses = 0, capHits = 0;
    for (final g in gates) {
      presses += g.presses;
      capHits += g.capHits;
    }
    if (presses > 0) return l10n.alertPeopleDigestPresses(presses);
    if (capHits > 0) return l10n.alertPeopleDigestCapHits(capHits);
    return l10n.alertPeopleDigestStateAnswers(stateAnswers);
  }

  /// [dated] with the move's date; [soon] when it has none or the
  /// language's dates aren't loaded.
  String _onDate(String Function(DateTime) dated, String soon) {
    final d = effective;
    if (d == null) return soon;
    try {
      return dated(d);
    } catch (_) {
      return soon;
    }
  }
}

/// One gate's day in the People digest.
class PeopleDigestGate {
  const PeopleDigestGate({this.name, this.presses = 0, this.capHits = 0});

  factory PeopleDigestGate.fromJson(Map<dynamic, dynamic> j) =>
      PeopleDigestGate(
        name: j['name'] is String ? j['name'] as String : null,
        presses: j['presses'] is num ? (j['presses'] as num).toInt() : 0,
        capHits: j['capHits'] is num ? (j['capHits'] as num).toInt() : 0,
      );

  final String? name;
  final int presses;
  final int capHits;

  Map<String, Object?> toJson() =>
      {'name': name, 'presses': presses, 'capHits': capHits};
}

/// [s] isolated left-to-right (U+2066…U+2069), so a +972… or an address
/// keeps its order inside a Hebrew line. The same as the panels' `ltr`,
/// kept here so the alerts code (also run with the app closed) imports no
/// widget file.
String _ltr(String s) => '\u2066$s\u2069';
