// What an iPhone must not offer (docs/design/ios-3.12.md §8): Android's
// push, NFC tags, and, on the App Store build, Chat and the founder's code.
// The flavor half runs with --dart-define=ZIGDASH_FLAVOR=appstore.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/alerts/alert_push.dart';
import 'package:zigdash/features/chat/chat_linker.dart' show chatOfferedProvider;
import 'package:zigdash/features/gates/gate_page_rows.dart';
import 'package:zigdash/features/nfc/nfc_tags.dart';
import 'package:zigdash/features/people/people_push.dart';
import 'package:zigdash/features/pro/pro.dart' show proFlavor;
import 'package:zigdash/features/pro/pro_trial.dart' show proTrialOfferedProvider;
import 'package:zigdash/remote/founder_ui.dart' show founderCodeOfferedProvider;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an iPhone: no push, so no Gate alerts row and no People notices', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(AlertPush.available, isFalse);
    final c = ProviderContainer();
    addTearDown(c.dispose);
    // gateNoticeRowProvider hides the row on this before it reads anything.
    expect(c.read(gateNoticesAvailableProvider), isFalse);
  });

  test('an iPhone: People registers no push and asks for no permission',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(await const PeoplePushChannel().usable, isFalse);
  });

  test('an iPhone: no NFC tags row (no channel answers)', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(await c.read(nfcStateProvider.future), NfcState.none);
  });

  test('the App Store build: no Chat, no founder\'s code, no Pro trial', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(chatOfferedProvider), isFalse);
    expect(c.read(founderCodeOfferedProvider), isFalse);
    expect(c.read(proTrialOfferedProvider), isFalse);
  }, skip: proFlavor != 'appstore');
}
