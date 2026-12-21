/// A Home's gate history as the Engine keeps it (ziggate-history.md §1,
/// §2.1–2.2): the retained log `zigdash/gate/log` `{v, at, e}` and the
/// phones map `zigdash/gate/phones`, read here and turned into the rows
/// the history screen draws. The hub decides everything (which press
/// opened the gate, `r`/`z`); the app only draws, in the order the
/// entries were written (never sorted by time: a hub without a clock
/// writes a wrong `t` until NTP sets it).
library;

import 'dart:convert';

import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import 'gate.dart';

/// The log format this app reads.
const gateLogVersion = 1;

/// "Left open" fires after this long, fixed (D3).
const gateLeftOpenMinutes = 5;

/// One log entry, short keys as on the wire (gate_contract.json log.kinds).
class GateLogEntry {
  const GateLogEntry({
    required this.t,
    required this.g,
    required this.k,
    this.i,
    this.f,
    this.n,
    this.h,
    this.a = false,
    this.w,
    this.r,
    this.z = false,
    this.p = false,
  });

  /// Hub ms.
  final int t;

  /// The gate's ieee.
  final String g;

  /// p (a press), x (refused), o (opened), c (closed), l (left open).
  final String k;

  /// A press's counter.
  final int? i;

  /// The pressing phone's gate id, its name and how the press came.
  final String? f;
  final String? n;
  final String? h;

  /// From away (sealed through the relay).
  final bool a;

  /// Why: `no_answer` on a press, `may_be_open` on a refusal.
  final String? w;

  /// An opening's press (its `i`), or [z]: opened with no press.
  final int? r;
  final bool z;

  /// A People press (marked by the Engine only, never by the request).
  final bool p;

  static GateLogEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    final t = j['t'], g = j['g'], k = j['k'];
    if (t is! num || g is! String || k is! String) return null;
    String? text(Object? v) => v is String && v.isNotEmpty ? v : null;
    int? number(Object? v) => v is num ? v.toInt() : null;
    return GateLogEntry(
      t: t.toInt(),
      g: normalizeIeee(g),
      k: k,
      i: number(j['i']),
      f: text(j['f']),
      n: text(j['n']),
      h: text(j['h']),
      a: j['a'] == 1 || j['a'] == true,
      w: text(j['w']),
      r: number(j['r']),
      z: j['z'] == 1 || j['z'] == true,
      p: j['p'] == 1 || j['p'] == true,
    );
  }
}

/// The retained log: the last 300 entries for the whole hub, oldest first.
class GateLog {
  const GateLog(this.entries);

  final List<GateLogEntry> entries;

  /// Null for an empty payload (no log yet) or one this app can't read.
  static GateLog? decode(String payload) {
    try {
      final j = jsonDecode(payload);
      if (j is! Map || j['v'] != gateLogVersion || j['e'] is! List) {
        return null;
      }
      return GateLog([
        for (final e in j['e'] as List) ?GateLogEntry.fromJson(e),
      ]);
    } catch (_) {
      return null;
    }
  }
}

/// One phone in the hub's phones map: its name, its id in the Home's
/// Alerts config and whether it gets gate notices.
class GatePhone {
  const GatePhone({this.n, this.alerts, this.notify = false});

  final String? n;
  final String? alerts;
  final bool notify;

  /// The map `{<gate phone id>: {n, alerts, notify, seen}}`; empty when it
  /// can't be read.
  static Map<String, GatePhone> decodeMap(String payload) {
    try {
      final j = jsonDecode(payload);
      if (j is! Map) return const {};
      return {
        for (final MapEntry(:key, :value) in j.entries)
          if (key is String && value is Map)
            key: GatePhone(
              n: value['n'] is String && (value['n'] as String).isNotEmpty
                  ? value['n'] as String
                  : null,
              alerts: value['alerts'] is String
                  ? value['alerts'] as String
                  : null,
              notify: value['notify'] == true,
            ),
      };
    } catch (_) {
      return const {};
    }
  }
}

/// What a history row says (§1).
enum GateRowKind {
  /// The sensor saw it open: after a ZigDash press ([GateRow.remote]
  /// false, who from the press), or with none.
  opened,
  closed,
  leftOpen,

  /// A press with no sensor to confirm it.
  pressed,

  /// The ON went out but the relay never confirmed.
  notResponding,

  /// Refused: the gate may be open.
  notPressed,
}

class GateRow {
  const GateRow(
    this.kind,
    this.at, {
    this.who,
    this.how,
    this.away = false,
    this.remote = false,
    this.why,
    this.people = false,
  });

  final GateRowKind kind;

  /// The entry's hub time, on this phone's clock face.
  final DateTime at;

  /// The phone's name (the phones map's, then the press's); null: none
  /// known ("a phone"). Only on rows with a press.
  final String? who;

  /// How the press came, the wire word (`widget`); null when not said.
  /// Kept as the hub logs it, never shown.
  final String? how;
  final bool away;

  /// An opening with no ZigDash press: "Remote or gate button".
  final bool remote;

  /// Why a press wasn't pressed, the wire word (`busy`, `late`, …);
  /// null for a press, or a refusal the row's title already says.
  final String? why;

  /// Its press came through People (the entry's `p`); [who] is the
  /// person's or link's name.
  final bool people;

  /// Whether the row has a press behind it (its second line names it).
  bool get pressed => switch (kind) {
    GateRowKind.opened => !remote,
    GateRowKind.pressed ||
    GateRowKind.notResponding ||
    GateRowKind.notPressed => true,
    GateRowKind.closed || GateRowKind.leftOpen => false,
  };

  @override
  bool operator ==(Object other) =>
      other is GateRow &&
      other.kind == kind &&
      other.at == at &&
      other.who == who &&
      other.how == how &&
      other.away == away &&
      other.remote == remote &&
      other.why == why &&
      other.people == people;

  @override
  int get hashCode =>
      Object.hash(kind, at, who, how, away, remote, why, people);

  @override
  String toString() =>
      'GateRow($kind, $at, $who, $how, away: $away, '
      'remote: $remote, people: $people)';
}

/// The rows of gate [ieee], newest first. A press that an opening names
/// (`o` with `r`) is part of that Opened row, not a row of its own. A name
/// comes from the phones map first, then the press ([phones]; the same
/// order as the hub's notices, so both name a phone alike).
List<GateRow> gateRows(
  GateLog log,
  String ieee, {
  Map<String, GatePhone> phones = const {},
}) {
  final gate = normalizeIeee(ieee);
  final mine = [
    for (final e in log.entries)
      if (e.g == gate) e,
  ];
  final presses = <int, GateLogEntry>{
    for (final e in mine)
      if (e.k == 'p' && e.i != null) e.i!: e,
  };
  final opened = {
    for (final e in mine)
      if (e.k == 'o' && e.r != null) e.r!,
  };
  DateTime at(GateLogEntry e) => DateTime.fromMillisecondsSinceEpoch(e.t);
  String? who(GateLogEntry e) => phones[e.f]?.n ?? e.n;
  GateRow byPress(GateRowKind kind, GateLogEntry e, {DateTime? when}) =>
      GateRow(
        kind,
        when ?? at(e),
        who: who(e),
        how: e.h,
        away: e.a,
        people: e.p,
      );
  final rows = <GateRow>[];
  for (final e in mine.reversed) {
    switch (e.k) {
      case 'p':
        if (e.i != null && opened.contains(e.i)) continue;
        rows.add(
          byPress(
            e.w == null ? GateRowKind.pressed : GateRowKind.notResponding,
            e,
          ),
        );
      case 'x':
        rows.add(
          GateRow(
            GateRowKind.notPressed,
            at(e),
            who: who(e),
            how: e.h,
            away: e.a,
            people: e.p,
            why: e.w,
          ),
        );
      case 'o':
        final press = e.r == null ? null : presses[e.r];
        rows.add(
          press != null
              ? byPress(GateRowKind.opened, press, when: at(e))
              : GateRow(GateRowKind.opened, at(e), remote: e.r == null),
        );
      case 'c':
        rows.add(GateRow(GateRowKind.closed, at(e)));
      case 'l':
        rows.add(GateRow(GateRowKind.leftOpen, at(e)));
    }
  }
  return rows;
}

/// No hub wrote a gate log before this (the year gates came in): an entry
/// before it is from a hub with no clock yet.
final _gateLogStart = DateTime.utc(2026).millisecondsSinceEpoch;

/// How many times gate [ieee] opened today, from local midnight to [now]
/// (gate-polish.md §4): its openings (`o`) with a sensor, else its presses
/// the relay confirmed (`p` with no `w`). An entry more than 10 minutes
/// ahead of [now] doesn't count (a hub with a wrong clock).
///
/// Null when the log can't be shown to hold all of today. The hub trims its
/// log only from the front, so the proof is its first entry as written (any
/// gate's): from before midnight, at a possible time. A young log and a cut
/// one look the same, and both give null.
int? gateOpensToday(
  GateLog log,
  String ieee, {
  required bool hasSensor,
  required DateTime now,
}) {
  if (log.entries.isEmpty) return null;
  final from = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
  final latest = now
      .add(const Duration(minutes: 10))
      .millisecondsSinceEpoch;
  final first = log.entries.first.t;
  if (first < _gateLogStart || first > latest || first >= from) return null;
  final gate = normalizeIeee(ieee);
  var n = 0;
  for (final e in log.entries) {
    if (e.g != gate || e.t < from || e.t > latest) continue;
    if (hasSensor ? e.k == 'o' : e.k == 'p' && e.w == null) n++;
  }
  return n;
}

/// A row's bold first line.
String gateRowTitle(GateRow row, AppLocalizations l10n) => switch (row.kind) {
  GateRowKind.opened => l10n.gateHistoryOpened,
  GateRowKind.closed => l10n.gateChipClosed,
  GateRowKind.leftOpen => l10n.gateHistoryLeftOpen,
  GateRowKind.pressed => l10n.gateActionPressed,
  GateRowKind.notResponding => l10n.gateChipNotResponding,
  // B1: a button's refusals say why (the button has no light to show it).
  GateRowKind.notPressed => switch (row.why) {
    'busy' => l10n.gateHistoryJustPressed,
    'late' => l10n.gateHistoryTooLate,
    'too_many' => l10n.gateHistoryTooMany,
    _ => l10n.gateChipNotPressed,
  },
};

/// A row's second line (who, "Remote or gate button", "5 min"); null for
/// none (Closed).
String? gateRowDetail(GateRow row, AppLocalizations l10n) {
  switch (row.kind) {
    case GateRowKind.closed:
      return null;
    case GateRowKind.leftOpen:
      return l10n.gateHistoryMinutes(gateLeftOpenMinutes);
    case GateRowKind.opened when row.remote:
      return l10n.gateHistoryRemote;
    // B1: a button's refusal is never about the sensor (its title says why).
    case GateRowKind.notPressed when row.how == 'button':
      return gateRowWho(row, l10n);
    case GateRowKind.notPressed:
      return '${gateRowWho(row, l10n)} · ${l10n.gateHistoryMayBeOpen}';
    case GateRowKind.opened || GateRowKind.pressed || GateRowKind.notResponding:
      return gateRowWho(row, l10n);
  }
}

/// Who pressed, never how (the hub keeps how): "Dana", "Dana · away", "a
/// phone"; through People "Noa · People", or "People" with no name.
String gateRowWho(GateRow row, AppLocalizations l10n) {
  if (row.people) {
    final who = row.who;
    return who == null
        ? l10n.gateHistoryPeople
        : l10n.gateHistoryNamePeople(who);
  }
  final name = row.who ?? l10n.gateHistoryAPhone;
  return row.away ? l10n.gateHistoryNameAway(name) : name;
}

/// The gate page's History preview: the newest row's title and its time
/// as [time] writes it (the phone's 12 or 24 h: "Closed · 18:21"), or its
/// date when it isn't from today.
String gateRowPreview(
  GateRow row,
  AppLocalizations l10n,
  DateTime now, {
  required String Function(DateTime) time,
}) {
  final local = row.at;
  final today =
      local.year == now.year &&
      local.month == now.month &&
      local.day == now.day;
  final when = today
      ? time(local)
      : DateFormat.MMMd(l10n.localeName).format(local);
  return '${gateRowTitle(row, l10n)} · $when';
}

/// A day header: "Dec 1 (Tuesday)".
String gateDayHeader(DateTime day, String locale) =>
    '${DateFormat.MMMd(locale).format(day)} '
    '(${DateFormat.EEEE(locale).format(day)})';
