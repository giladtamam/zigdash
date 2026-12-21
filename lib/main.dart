import 'dart:async';

// Keeps the headless shortcut entrypoint in the build (2.1 §1).
// ignore: unused_import
import 'shortcuts/shortcut_engine.dart';
import 'package:flutter/foundation.dart'
    show
        PlatformDispatcher,
        TargetPlatform,
        debugPrint,
        defaultTargetPlatform,
        kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'alerts/alert_push.dart';
import 'app.dart';
import 'core/analytics/analytics.dart' show readTestDevice, testDeviceProvider;
import 'core/storage/secure_storage.dart' show clearKeychainOfOldInstall;
import 'data/database/database.dart' show appDatabaseProvider;
import 'features/onboarding/onboarding_provider.dart' show healFirstRun;
import 'mqtt/dropped_connection.dart';
import 'mqtt/net_switch.dart';
import 'core/theme/font_licenses.dart';
import 'core/storage/install_binding.dart';
import 'features/gates/gate_phone.dart' show rememberGatePhoneModel;
import 'features/gates/gate_store.dart' show forgetZigGateView;
import 'features/people/people_account.dart' show peopleAccountProvider;
import 'features/people/people_client.dart' show peopleClientProvider;
import 'features/people/people_homes.dart' show peopleHomesProvider;
import 'features/people/people_push.dart' show peoplePushProvider;
import 'features/pro/pro.dart' show migrateProKind, proFlavor;
import 'features/settings/providers/settings_controller.dart';

Future<void> main([List<String> args = const []]) async {
  WidgetsFlutterBinding.ensureInitialized();
  // A push arriving while ZigDash is closed starts this entrypoint headless
  // (--unifiedpush-bg) just to show the notification (alerts-2.3.md).
  final pushBackground = args.contains('--unifiedpush-bg');
  if (pushBackground) {
    await AlertPush.init(await SharedPreferences.getInstance(), background: true);
    return;
  }
  PlatformDispatcher.instance.onError = ignoreDroppedConnection;
  netLog = debugPrint;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    // Draw behind the system bars on every Android version, not only where
    // Android 15 enforces it. Scaffold/NavigationBar consume the insets.
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  registerFontLicenses();
  final prefs = await SharedPreferences.getInstance();
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    await clearKeychainOfOldInstall(prefs);
  }
  await forgetZigGateView(prefs);
  // The Play build's one-time migration (pro-subscription.md): an owned
  // Pro from before Plus is an owner, before any billing call.
  if (proFlavor == 'play') migrateProKind(prefs);
  // Before anything reads this phone's ids (a restored backup's are
  // another phone's): awaited in full, a small file read on the usual
  // start, so nothing reads an id it is about to renew.
  await bindPhoneIdsToInstall(prefs);
  // Gate presses carry the phone's own name until one is typed.
  unawaited(rememberGatePhoneModel(prefs));
  await AlertPush.init(prefs, background: false);
  final testDevice = await readTestDevice();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      testDeviceProvider.overrideWithValue(testDevice),
    ],
  );
  // First: reading the account wires the client's account-gone hook before any signed call.
  // A deleted account's Homes still waiting to hear People is off (people_account.dart).
  // Then, once it settled (their signed calls must not decide it first):
  // a People off the server didn't hear yet is sent again (until it is),
  // and People's notices (people P15) registered, or sent again, if signed in.
  if (!kIsWeb) {
    unawaited(container.read(peopleAccountProvider).finishAtStart().catchError((Object _) {}).whenComplete(() {
      unawaited(container.read(peopleClientProvider).finishDrops());
      unawaited(container.read(peoplePushProvider).sync());
      // A phone approved while the app was closed (people-polish.md, change 4).
      unawaited(container.read(peopleHomesProvider.notifier).refreshIfWaiting());
    }));
  }
  // 3.9.1: before the first redirect reads first run. The app's own
  // database, so the file is opened once.
  try {
    // A hang must not keep the first frame away.
    await healFirstRun(
      prefs,
      () => container.read(appDatabaseProvider),
    ).timeout(const Duration(seconds: 3));
  } catch (e) {
    debugPrint('first run heal skipped: $e');
  }
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const ZigDashApp(),
    ),
  );
}
