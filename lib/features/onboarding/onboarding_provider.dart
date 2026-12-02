import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/database/database.dart';
import '../../features/settings/providers/settings_controller.dart';
import 'demo_service.dart' show isDemoConnection;

const _kOnboardingComplete = 'onboarding_complete';

class OnboardingState {
  final bool isComplete;
  final bool isDemo;

  const OnboardingState({required this.isComplete, this.isDemo = false});

  bool get needsOnboarding => !isComplete && !isDemo;
}

class OnboardingController extends Notifier<OnboardingState> {
  @override
  OnboardingState build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final complete = prefs.getBool(_kOnboardingComplete) ?? false;
    final isDemo = prefs.getBool('demo_mode') ?? false;
    return OnboardingState(isComplete: complete, isDemo: isDemo);
  }

  Future<void> completeOnboarding() async {
    state = OnboardingState(isComplete: true, isDemo: state.isDemo);
    await ref.read(sharedPreferencesProvider).setBool(_kOnboardingComplete, true);
  }

  Future<void> enableDemo() async {
    state = OnboardingState(isComplete: true, isDemo: true);
    await ref.read(sharedPreferencesProvider).setBool(_kOnboardingComplete, true);
    await ref.read(sharedPreferencesProvider).setBool('demo_mode', true);
  }

  Future<void> disableDemo() async {
    state = OnboardingState(isComplete: state.isComplete, isDemo: false);
    await ref.read(sharedPreferencesProvider).setBool('demo_mode', false);
  }
}

final onboardingProvider =
    NotifierProvider<OnboardingController, OnboardingState>(
        OnboardingController.new);

/// 3.9.1: a phone with a home saved but first run never ended (a shared
/// home joined on 3.1.7–3.9.0 whose screen closed during the dashboards
/// wait) opened on Welcome forever. With a real home saved, first run is
/// over. Runs before the app starts, so the router's first redirect sees
/// it; [db] is opened only when first run is still open. Not in demo, and
/// never before a home is saved. Returns whether first run was ended.
Future<bool> healFirstRun(
  SharedPreferences prefs,
  AppDatabase Function() db,
) async {
  if (prefs.getBool(_kOnboardingComplete) ?? false) return false;
  if (prefs.getBool('demo_mode') ?? false) return false;
  final database = db();
  final homes = await database.select(database.connections).get();
  if (!homes.any((c) => !isDemoConnection(c.host))) return false;
  await prefs.setBool(_kOnboardingComplete, true);
  return true;
}
