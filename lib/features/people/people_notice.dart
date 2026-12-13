/// ZigGate people: a notice the verifier pushes to this phone (people P15;
/// relay/verifier/notices.mjs): `{v: 1, kind, home, at, ...}`, never a
/// gate's state or a phone number.
library;

import 'dart:convert';

import '../../l10n/app_localizations.dart';
import 'people_homes.dart' show peopleHomeIdOk;

class PeoplePushNotice {
  const PeoplePushNotice({
    required this.kind,
    required this.home,
    required this.at,
    this.fields = const {},
  });

  /// phone_waiting, invite_accepted, link_used or move_pending.
  final String kind;
  final String home;
  final DateTime at;
  final Map<String, Object?> fields;

  static const kinds = {'phone_waiting', 'invite_accepted', 'link_used', 'move_pending'};

  /// The push's text as a notice, or null when it isn't one this app shows
  /// (also when its Home id isn't one this app takes: it goes into the
  /// notification's payload).
  static PeoplePushNotice? decode(String text) {
    try {
      final j = jsonDecode(text);
      if (j is! Map<String, Object?> || j['v'] != 1) return null;
      final kind = j['kind'], home = j['home'], at = j['at'];
      if (kind is! String || !kinds.contains(kind) || home is! String || !peopleHomeIdOk(home)) return null;
      return PeoplePushNotice(
        kind: kind,
        home: home,
        at: at is int ? DateTime.fromMillisecondsSinceEpoch(at) : DateTime.now(),
        fields: j,
      );
    } catch (_) {
      return null;
    }
  }

  String? _text(String key) {
    final v = fields[key];
    if (v is! String || v.isEmpty) return null;
    return v.length > 40 ? '${v.substring(0, 39)}…' : v;
  }

  /// The notification's text.
  String text(AppLocalizations l10n) {
    switch (kind) {
      case 'phone_waiting':
        final name = _text('name');
        return name == null ? l10n.peopleNoticePhoneWaitingAnon : l10n.peopleNoticePhoneWaiting(name);
      case 'invite_accepted':
        final name = _text('name');
        return name == null ? l10n.peopleNoticeInviteAcceptedAnon : l10n.peopleNoticeInviteAccepted(name);
      case 'link_used':
        final label = _text('label') ?? l10n.peopleNoticeLink;
        final gate = _text('gate') ?? l10n.gateDefaultName;
        return switch (_text('result')) {
          'ok' => l10n.peopleNoticeLinkOpened(label, gate),
          'unconfirmed' => l10n.peopleNoticeLinkUnconfirmed(label, gate),
          _ => l10n.peopleNoticeLinkRefused(label, gate),
        };
      default: // move_pending
        // move: owner (to another person) or phone (the owner's new phone).
        final phone = fields['move'] == 'phone';
        final soon = phone ? l10n.peopleNoticePhonePendingSoon : l10n.peopleNoticeMovePendingSoon;
        final effective = fields['effective'];
        if (effective is! int) return soon;
        final date = DateTime.fromMillisecondsSinceEpoch(effective);
        try {
          return phone ? l10n.peopleNoticePhonePending(date) : l10n.peopleNoticeMovePending(date);
        } catch (_) {
          // The language's dates not loaded (a headless start).
          return soon;
        }
    }
  }
}
