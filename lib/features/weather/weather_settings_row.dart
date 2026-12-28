import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../engine/automations_repo.dart' show Town, automationsRepoProvider;
import '../../engine/town_picker.dart';
import 'weather_provider.dart';

/// Home settings' Weather row (docs/design/weather-card.md, "Switching it
/// on"): the switch turns the card on and off; a tap on the row changes its
/// town and nothing else. With no town for weather yet, both open the town
/// picker first. Nothing here reaches the hub.
class WeatherSettingsRow extends ConsumerWidget {
  const WeatherSettingsRow({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(weatherSettingsProvider(connectionId));
    final town = s.town;
    return ListTile(
      key: const Key('home-weather'),
      leading: const Icon(Icons.wb_sunny_outlined),
      title: Text(l10n.weatherTitle),
      subtitle: Text(
        town == null ? l10n.weatherSource : l10n.weatherSourceTown('\u2068${townShortName(town.name)}\u2069'),
      ),
      trailing: Switch(
        key: const Key('home-weather-switch'),
        value: s.on && town != null,
        onChanged: (on) => _switch(context, ref, on),
      ),
      onTap: () => _pick(context, ref, turnOn: false),
    );
  }

  Future<void> _switch(BuildContext context, WidgetRef ref, bool on) async {
    final settings = ref.read(weatherSettingsProvider(connectionId).notifier);
    if (!on) return settings.setOn(false);
    if (ref.read(weatherSettingsProvider(connectionId)).town == null) {
      return _pick(context, ref, turnOn: true);
    }
    final analytics = ref.read(analyticsProvider);
    await settings.setOn(true);
    analytics.track(const FeatureUsed(Feature.weatherCard));
  }

  /// The picker; [turnOn] when the switch opened it. Backing out changes
  /// nothing.
  Future<void> _pick(BuildContext context, WidgetRef ref, {required bool turnOn}) async {
    final current = ref.read(weatherSettingsProvider(connectionId)).town;
    // The first time, the town this phone knows for the Home's sunrise and
    // sunset is typed in, never taken without a tap.
    final Town? initial = current == null ? ref.read(automationsRepoProvider).town(connectionId) : null;
    // Taken before the picker: this row may be gone when it closes (scrolled
    // out of the list by the keyboard, or Home settings closed), and the
    // pick is still saved.
    final settings = ref.read(weatherSettingsProvider(connectionId).notifier);
    final analytics = ref.read(analyticsProvider);
    final picked = await pickTown(context, helper: context.l10n.weatherTownWhy, initial: initial);
    if (picked == null) return;
    await settings.setTown(picked, turnOn: turnOn);
    if (turnOn) analytics.track(const FeatureUsed(Feature.weatherCard));
  }
}
