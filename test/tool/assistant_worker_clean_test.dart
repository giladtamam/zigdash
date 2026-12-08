// build_knowledge.dart's text cleaner (docs/design/help-chat-fixes.md K4).
import 'package:flutter_test/flutter_test.dart';

import '../../tool/assistant-worker/src/clean.dart';

void main() {
  const dyn = {'host': 'the address', 'count': 'N'};

  test('a plural in mid-text, then a placeholder', () {
    expect(
      clean(
        'Zigbee in ZHA ({count, plural, =1{1 device} other{{count} devices}}) at {host}',
        dyn,
      ),
      'Zigbee in ZHA (N devices) at the address.',
    );
  });

  test('two plurals in one string', () {
    expect(
      clean(
        '{a, plural, =1{one tile} other{{a} tiles}} and {b,plural, =1{one scene} other{{b} scenes}}',
        dyn,
        punctuate: false,
      ),
      'N tiles and N scenes',
    );
  });

  test('a trailing plural, as before', () {
    expect(
      clean(
        '{count, plural, =1{Found 1 device} other{Found {count} devices}}',
        dyn,
      ),
      'Found N devices.',
    );
  });

  test('an other{ inside another branch is not the other branch', () {
    expect(
      replacePlurals('{n, plural, =1{one, not other{x}} other{many}}'),
      'many',
    );
    expect(
      replacePlurals('{n, plural, =1{see other{x} too}}'),
      '{n, plural, =1{see other{x} too}}',
    );
  });

  test('compact ICU: other{ right after the previous branch', () {
    expect(replacePlurals('{n, plural, =1{one}other{many}}'), 'many');
    expect(
      clean('{n,plural,=0{none}=1{one}other{{n} tiles}} at {host}', const {
        'host': 'the address',
        'n': 'N',
      }),
      'N tiles at the address.',
    );
  });

  test('no other branch or unbalanced braces: left as written', () {
    expect(replacePlurals('{n, plural, =1{x}}'), '{n, plural, =1{x}}');
    expect(replacePlurals('{n, plural, other{x'), '{n, plural, other{x');
    expect(replacePlurals('plain {host}'), 'plain {host}');
  });
}
