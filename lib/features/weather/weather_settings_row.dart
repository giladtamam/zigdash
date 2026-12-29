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
/// picker first. While the card is on, °C or °F under it. Nothing here
/// reaches the hub.
class WeatherSettingsRow extends ConsumerWidget {
  const WeatherSettingsRow({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(weatherSettingsProvider(connectionId));
    final town = s.town;
    final row = ListTile(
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
    // Always the column, so the switch is the same one on and off: it slides
    // and keeps a screen reader's focus.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [row, if (s.on && town != null) const _UnitRow()],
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

/// °C or °F, for every Home's card on this phone. Until one is picked it
/// shows what the phone's region gives.
class _UnitRow extends ConsumerWidget {
  const _UnitRow();

  // "°C" on its own turns around in a right-to-left language.
  static Widget _label(String unit) => Text(unit, textDirection: TextDirection.ltr);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fahrenheit = ref.watch(weatherFahrenheitProvider) ?? weatherRegionFahrenheit();
    return Padding(
      // In line with the row's title and its switch. A wrap: with large text on a
      // small phone the buttons go under the word.
      padding: const EdgeInsetsDirectional.fromSTEB(56, 0, 24, 8),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 4,
          children: [
            Text(context.l10n.readingTemperature, style: Theme.of(context).textTheme.bodyLarge),
            SegmentedButton<bool>(
              key: const Key('home-weather-unit'),
              segments: [
                ButtonSegment(value: false, label: _label('°C')),
                ButtonSegment(value: true, label: _label('°F')),
              ],
              selected: {fahrenheit},
              onSelectionChanged: (s) => ref.read(weatherFahrenheitProvider.notifier).pick(s.first),
            ),
          ],
        ),
      ),
    );
  }
}
