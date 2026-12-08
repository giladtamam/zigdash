// The text cleaner for build_knowledge.dart (help-chat-fixes.md K4): ICU
// plurals and placeholders become readable text. Its own file so
// test/tool/assistant_worker_clean_test.dart can test it under
// `flutter test`. Plain Dart, no imports.

/// Replaces ICU plurals and placeholders with readable text, and tidies.
String clean(String s, Map<String, String> dyn, {bool punctuate = true}) {
  var t = replacePlurals(s);
  t = t.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => dyn[m.group(1)] ?? 'N');
  t = t.replaceAll('…', '...').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (punctuate && t.isNotEmpty && !RegExp(r'[.!?:)"]$').hasMatch(t)) t = '$t.';
  return t;
}

/// Every `{name, plural, … other{…}}` becomes its `other` branch, wherever
/// it sits in the string, by counting braces: text and `{placeholders}`
/// after a plural stay as they are. A plural without an `other` branch, or
/// with unbalanced braces, is left untouched.
String replacePlurals(String s) {
  final head = RegExp(r'\{\s*\w+\s*,\s*plural\s*,');
  final out = StringBuffer();
  var i = 0;
  while (i < s.length) {
    final m = head.matchAsPrefix(s, i);
    if (m == null) {
      out.write(s[i]);
      i++;
      continue;
    }
    final end = _matching(s, i);
    if (end < 0) {
      out.write(s.substring(i));
      break;
    }
    final body = s.substring(m.end, end);
    final other = _branch(body, 'other');
    out.write(other == null ? s.substring(i, end + 1) : replacePlurals(other));
    i = end + 1;
  }
  return out.toString();
}

/// The index of the `}` that closes the `{` at [open], or -1.
int _matching(String s, int open) {
  var depth = 0;
  for (var i = open; i < s.length; i++) {
    if (s[i] == '{') depth++;
    if (s[i] == '}') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

/// The text inside `<name>{…}` at the top level of a plural's body: a
/// selector only counts at brace depth 0, so an `other{` inside another
/// branch's text is never taken.
String? _branch(String body, String name) {
  final selector = RegExp('${RegExp.escape(name)}\\s*\\{');
  var depth = 0;
  for (var i = 0; i < body.length; i++) {
    final c = body[i];
    if (c == '{') {
      depth++;
    } else if (c == '}') {
      depth--;
    } else if (depth == 0 &&
        // After a space, or right after the previous branch's `}` in
        // compact ICU (`=1{x}other{y}`).
        (i == 0 || RegExp(r'[\s}]').hasMatch(body[i - 1])) &&
        selector.matchAsPrefix(body, i) != null) {
      final open = selector.matchAsPrefix(body, i)!.end - 1;
      final close = _matching(body, open);
      return close < 0 ? null : body.substring(open + 1, close);
    }
  }
  return null;
}
