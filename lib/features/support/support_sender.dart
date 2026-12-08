import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where an in-app support message goes (help-and-review-2026-11.md §2): a
/// Cloudflare Worker the developer runs (tool/support-worker/worker.js),
/// which forwards it to the developer's Telegram and keeps nothing.
const supportReceiverUrl = 'https://support.giladha.com/v1/message';

/// How long Send waits before giving up and offering Share.
const supportSendTimeout = Duration(seconds: 8);

/// A message the user typed on Get help, with the Support details the
/// screen built. The email is optional and only ever typed by the user.
class SupportMessage {
  const SupportMessage({
    required this.text,
    required this.details,
    required this.appVersion,
    required this.build,
    required this.locale,
    this.email,
    this.kind = 'support',
  });

  final String text;
  final String details;
  final String appVersion;
  final String build;
  final String locale;
  final String? email;

  /// 'support' for a request, 'ai_report' when "Did this help? No" sent an
  /// assistant answer back (3.5.0); the developer's read of Send volume
  /// excludes reports.
  final String kind;

  Map<String, Object?> toJson() => {
    'text': text,
    if (email != null && email!.isNotEmpty) 'email': email,
    'details': details,
    'app': appVersion,
    'build': build,
    'locale': locale,
    'kind': kind,
  };

  /// The same message as one text, for the share sheet when Send fails.
  String asText() => [
    text,
    if (email != null && email!.isNotEmpty) 'Reply to: $email',
    '',
    '— Support details —',
    details,
  ].join('\n');
}

/// How a post ended (help-chat-fixes.md A4). Not the analytics enum
/// `SupportSendResult`, which counts what the person did.
enum SupportPostResult {
  /// The receiver accepted it.
  ok,

  /// The receiver said 413: shorter, or Share, will do; trying again won't.
  tooLarge,

  /// Anything else, including the receiver's own limits (503): the screen
  /// offers Share and Try again; nothing is retried on its own.
  failed,
}

/// Posts a [SupportMessage].
typedef SupportSender =
    Future<SupportPostResult> Function(SupportMessage message);

Future<SupportPostResult> postSupportMessage(
  SupportMessage message, {
  Uri? url,
}) async {
  final client = HttpClient()..connectionTimeout = supportSendTimeout;
  try {
    final request = await client
        .postUrl(url ?? Uri.parse(supportReceiverUrl))
        .timeout(supportSendTimeout);
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(message.toJson()));
    final response = await request.close().timeout(supportSendTimeout);
    // Drain so the connection can close cleanly; the body says nothing new.
    await response.drain<void>().timeout(supportSendTimeout);
    return switch (response.statusCode) {
      200 => SupportPostResult.ok,
      413 => SupportPostResult.tooLarge,
      _ => SupportPostResult.failed,
    };
  } catch (e) {
    debugPrint('support send failed: $e');
    return SupportPostResult.failed;
  } finally {
    client.close(force: true);
  }
}

/// Swapped for a fake in tests.
final supportSenderProvider = Provider<SupportSender>(
  (_) =>
      (message) => postSupportMessage(message),
);
