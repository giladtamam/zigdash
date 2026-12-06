import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `MqttManager.publish` fills `{value}` into a template; a finished payload
/// must go through `publishRaw`, or any `{value}` inside it (the Engine's
/// own code, alert texts, names) is stripped. Only these files fill a real
/// template (automation-reliability.md 1.1).
const _templates = {
  'lib/features/panels/widgets/slider_panel.dart',
  'lib/features/panels/widgets/cover_panel.dart',
  'lib/features/panels/widgets/text_input_panel.dart',
};

void main() {
  test('publish( is used only by the three template panels', () {
    final offenders = <String>[];
    // The names an MqttManager goes by in lib (every publishRaw caller uses
    // one of them); HubLink, the chat pipe and AlertsService have their own
    // publish and are left alone.
    final call = RegExp(r'\b(mgr|_mgr|m|manager|mqtt)\??\.publish\(');
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = f.path.replaceAll(r'\', '/');
      if (path == 'lib/mqtt/mqtt_manager.dart') continue;
      if (_templates.contains(path)) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (call.hasMatch(lines[i])) offenders.add('$path:${i + 1}');
      }
    }
    expect(offenders, isEmpty, reason: 'use publishRaw for finished payloads');
  });
}
