import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gate.dart';
import 'package:zigdash/features/gates/gate_store.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';

const _ieee = '0x00124b0012345678';

String _oneGate() => (HomeGates()
      ..apply(
        GateTopics.gate(_ieee),
        jsonEncode({
          'v': 1,
          'rev': 1,
          'ieee': _ieee,
          'name': 'Gate',
          'input': 'step',
          'kind': 'relay',
        }),
      ))
    .encode();

void main() {
  testWidgets('a gate the headless engine cached shows on coming back', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: Consumer(
          builder: (context, ref, _) {
            final n = ref
                    .watch(homeGatesCachedProvider('c1'))
                    .valueOrNull
                    ?.gates
                    .length ??
                -1;
            return Text('$n', textDirection: TextDirection.ltr);
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.text('0'), findsOneWidget);

    // Another isolate writes the store; this isolate's copy doesn't know.
    SharedPreferences.setMockInitialValues({homeGatesKey('c1'): _oneGate()});
    await tester.pump();
    expect(find.text('0'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
  });
}
