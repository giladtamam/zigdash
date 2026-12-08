import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the assistant answers from (assistant-in-app-2026-11.md §How it
/// works): a Cloudflare Worker the developer runs, which adds the prompt and
/// the knowledge text, calls the model and keeps nothing.
const assistantUrl = 'https://assistant.giladha.com/v1/chat';

/// One overall limit for a whole call, longer than the Worker's own 25 s
/// with the model (help-chat-fixes.md A2), so a slow answer that was paid
/// for is never thrown away by the phone first.
const assistantTimeout = Duration(seconds: 30);

/// What the Worker accepts: at most this many turns, each at most this long;
/// the phone trims the oldest turns before sending.
const assistantMaxTurns = 12;

/// The home bubble keeps conversations shorter (revision 5).
const assistantMaxTurnsHome = 8;
const assistantMaxTurnChars = 1000;

int assistantTurnLimit(AssistantMode mode) =>
    mode == AssistantMode.home ? assistantMaxTurnsHome : assistantMaxTurns;

/// One turn of the conversation, the user's or the assistant's.
class AssistantTurn {
  const AssistantTurn.user(this.text, {this.display}) : fromUser = true;
  const AssistantTurn.assistant(this.text) : fromUser = false, display = null;

  /// What is sent. A chip sends its English wording so the Worker and the
  /// eval see one text in every language; the model still answers in the
  /// locale.
  final String text;

  /// What the person sees in their bubble when it differs (a chip's label
  /// in their language).
  final String? display;
  String get shown => display ?? text;
  final bool fromUser;

  Map<String, String> toJson() => {
    'role': fromUser ? 'user' : 'assistant',
    'content': text.length > assistantMaxTurnChars
        ? text.substring(0, assistantMaxTurnChars)
        : text,
  };
}

/// The triage answers the card is built on, as the Worker names them.
class AssistantTriage {
  const AssistantTriage({this.running, this.platform});

  /// 'yes' or 'not_sure'; null when the question was not asked.
  final String? running;
  final String? platform;

  Map<String, String?> toJson() => {'running': running, 'platform': platform};
}

/// Where the assistant was opened, as the Worker names it: Get help on a
/// setup screen, or the bubble on a connected home's dashboard (3.5.0,
/// assistant-in-app-2026-11.md revision 5). The mode sets the Worker's
/// scope; in home mode the phone never asks for a first answer on its own.
enum AssistantMode { setup, home }

/// Everything one call needs. [turns] is empty for the first answer.
class AssistantRequest {
  const AssistantRequest({
    required this.details,
    required this.triage,
    required this.locale,
    required this.appVersion,
    required this.build,
    this.mode = AssistantMode.setup,
    this.turns = const [],
  });

  final AssistantMode mode;
  final String details;
  final AssistantTriage triage;
  final String locale;
  final String appVersion;
  final String build;
  final List<AssistantTurn> turns;

  Map<String, Object?> toJson() {
    final limit = assistantTurnLimit(mode);
    final kept = turns.length > limit
        ? turns.sublist(turns.length - limit)
        : turns;
    return {
      'mode': mode.name,
      'details': details,
      'triage': triage.toJson(),
      'locale': locale,
      'app': appVersion,
      'build': build,
      'messages': [for (final t in kept) t.toJson()],
    };
  }
}

/// How a call ended. [text] is set on [AssistantOutcome.answered] only.
enum AssistantOutcome {
  answered,

  /// The Worker is over a limit or its budget (503): a person is still
  /// reachable, the assistant is not.
  resting,

  /// The model declined; the card says so and offers a person.
  refused,

  /// No network, a timeout, or the Worker failing.
  failed,
}

class AssistantReply {
  const AssistantReply(this.outcome, {this.text, this.truncated = false});
  final AssistantOutcome outcome;
  final String? text;
  final bool truncated;
}

/// One call in flight: its [reply], and [cancel] for when the panel goes
/// away. [reply] always completes, never with an error.
class AssistantCall {
  AssistantCall(this.reply, {void Function()? cancel})
    : _cancel = cancel ?? _noop;

  /// A call that is already answered: for fakes.
  AssistantCall.answered(AssistantReply reply) : this(Future.value(reply));

  final Future<AssistantReply> reply;
  final void Function() _cancel;

  /// Ends the call now: [reply] completes with [AssistantOutcome.failed]
  /// (the panel ignores it once it is gone) and the request is aborted.
  void cancel() => _cancel();

  static void _noop() {}
}

typedef AssistantCaller = AssistantCall Function(AssistantRequest request);

/// Calls the Worker. One [Completer] guarded by `isCompleted`: the first of
/// the answer, the [timeout] or [AssistantCall.cancel] wins, and anything
/// that arrives later (a socket error after the abort) is swallowed. The
/// timeout and cancel both force-close the client; cancel also completes
/// the reply itself, since closing may not unblock a DNS lookup or a
/// connect.
AssistantCall postAssistant(
  AssistantRequest request, {
  Uri? url,
  Duration timeout = assistantTimeout,
  HttpClient Function()? clientFactory,
}) {
  final done = Completer<AssistantReply>();
  final client = (clientFactory ?? HttpClient.new)();
  void finish(AssistantReply reply) {
    if (!done.isCompleted) done.complete(reply);
  }

  void abort() {
    try {
      client.close(force: true);
    } catch (_) {}
  }

  final timer = Timer(timeout, () {
    finish(const AssistantReply(AssistantOutcome.failed));
    abort();
  });

  () async {
    try {
      final http = await client.postUrl(url ?? Uri.parse(assistantUrl));
      http.headers.contentType = ContentType.json;
      http.write(jsonEncode(request.toJson()));
      final response = await http.close();
      final body = await response.transform(utf8.decoder).join();
      finish(_parse(response.statusCode, body));
    } catch (e) {
      if (!done.isCompleted) debugPrint('assistant call failed: $e');
      finish(const AssistantReply(AssistantOutcome.failed));
    } finally {
      timer.cancel();
      abort();
    }
  }();

  return AssistantCall(
    done.future,
    cancel: () {
      timer.cancel();
      finish(const AssistantReply(AssistantOutcome.failed));
      abort();
    },
  );
}

AssistantReply _parse(int status, String body) {
  if (status == 503) return const AssistantReply(AssistantOutcome.resting);
  if (status != 200) return const AssistantReply(AssistantOutcome.failed);
  final Object? json;
  try {
    json = jsonDecode(body);
  } catch (_) {
    return const AssistantReply(AssistantOutcome.failed);
  }
  if (json is! Map) return const AssistantReply(AssistantOutcome.failed);
  if (json['refused'] == true) {
    return const AssistantReply(AssistantOutcome.refused);
  }
  final text = json['text'];
  if (text is! String || text.trim().isEmpty) {
    return const AssistantReply(AssistantOutcome.failed);
  }
  return AssistantReply(
    AssistantOutcome.answered,
    text: text.trim(),
    truncated: json['truncated'] == true,
  );
}

/// Swapped for a fake in tests.
final assistantCallerProvider = Provider<AssistantCaller>(
  (_) =>
      (request) => postAssistant(request),
);
