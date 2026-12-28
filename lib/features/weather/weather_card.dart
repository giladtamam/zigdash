/// The weather card at the top of the dashboard (docs/design/weather-card.md,
/// "What the user sees", "Where it shows", "Measuring"): an icon, the
/// temperature now, one line with the condition and the town, and at most
/// two chips. Fixed height, so nothing moves when data arrives. No tap.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../../core/analytics/analytics.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/theme/signal_colors.dart';
import '../../core/theme/symbols.g.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/window_class.dart';
import '../../engine/town_picker.dart' show townShortName;
import '../../l10n/app_localizations.dart';
import 'weather_provider.dart';
import 'weather_source.dart';

/// The card's height at text scale 1.0, by window class: phone, medium,
/// tablet. Times the text scale clamped to 1.0–[weatherCardMaxScale].
const weatherCardHeights = [88.0, 104.0, 120.0];

/// The text scale the card's height and text stop growing at; from it on
/// there are no chips.
const weatherCardMaxScale = 1.6;

/// A window this high or lower (a phone in landscape) has no card.
const weatherCardMinWindowHeight = 480.0;

/// Platform countries that read °F (the platform locale's, not the app
/// language's, which may have no country).
const weatherFahrenheitCountries = {'US', 'BS', 'BZ', 'KY', 'PW', 'LR'};

/// The one place a weather look becomes an icon, so the font changes in one
/// place. No look (no value) and an unknown code get [Symbols.cloud].
IconData weatherIcon(WeatherLook? look) => switch (look?.kind) {
      WeatherKind.clear => look!.night ? Symbols.nightlight : Symbols.wbSunny,
      WeatherKind.partlyCloudy => look!.night ? Symbols.partlyCloudyNight : Symbols.partlyCloudyDay,
      WeatherKind.fog => Symbols.foggy,
      WeatherKind.rain => Symbols.rainy,
      WeatherKind.snow => Symbols.weatherSnowy,
      WeatherKind.sleet => Symbols.weatherMix,
      WeatherKind.thunder => Symbols.thunderstorm,
      WeatherKind.cloudy || WeatherKind.unknown || null => Symbols.cloud,
    };

/// The condition word, or null for a code MET added later.
String? weatherWord(AppLocalizations l10n, WeatherKind kind) => switch (kind) {
      WeatherKind.clear => l10n.weatherClear,
      WeatherKind.partlyCloudy => l10n.weatherPartlyCloudy,
      WeatherKind.cloudy => l10n.weatherCloudy,
      WeatherKind.fog => l10n.weatherFog,
      WeatherKind.rain => l10n.weatherRain,
      WeatherKind.snow => l10n.weatherSnow,
      WeatherKind.sleet => l10n.weatherSleet,
      WeatherKind.thunder => l10n.weatherThunder,
      WeatherKind.unknown => null,
    };

/// Whether this phone reads °F, by its platform locale's country.
bool weatherFahrenheit() =>
    weatherFahrenheitCountries.contains(WidgetsBinding.instance.platformDispatcher.locale.countryCode?.toUpperCase());

/// The days `weather_shown` was sent for in this process.
final _shownDaysProvider = Provider<Set<String>>((ref) => <String>{});

/// The card for a Home, when it is switched on with a town and the window
/// is higher than [weatherCardMinWindowHeight]; else nothing, and no fetch.
/// The dashboard leaves it out in Edit mode and in the demo home.
class WeatherCard extends ConsumerWidget {
  const WeatherCard({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(weatherSettingsProvider(connectionId).select((s) => s.on && s.town != null));
    if (!on || MediaQuery.sizeOf(context).height <= weatherCardMinWindowHeight) {
      return const SizedBox.shrink();
    }
    return _LiveWeatherCard(connectionId: connectionId);
  }
}

class _LiveWeatherCard extends ConsumerWidget {
  const _LiveWeatherCard({required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Rebuilt on the provider's 30-minute tick, which moves "now".
    final view = ref.watch(weatherProvider(connectionId));
    final offset = ref.watch(weatherOffsetProvider);
    final now = weatherNow(view.forecast, view.at);
    _countShown(context, ref, view.at, offset);
    return WeatherCardView(
      town: view.town?.name ?? '',
      look: now == null ? null : weatherLook(now.symbol),
      temperature: now?.temperature,
      humidity: now?.humidity,
      tomorrow: now == null ? null : weatherTomorrowHigh(view.forecast, view.at, offset),
    );
  }

  /// `weather_shown`, once per process per local day.
  void _countShown(BuildContext context, WidgetRef ref, DateTime at, UtcOffset offset) {
    // Under another route the tick still rebuilds the card: that is not
    // shown. Uncovered, it rebuilds and counts then.
    if (!TickerMode.valuesOf(context).enabled) return;
    final day = weatherLocalDate(at, offset);
    if (!ref.read(_shownDaysProvider).add(day)) return;
    final analytics = ref.read(analyticsProvider);
    final form = MediaQuery.sizeOf(context).shortestSide >= 600 ? FormFactor.tablet : FormFactor.phone;
    WidgetsBinding.instance.addPostFrameCallback((_) => analytics.track(WeatherShown(form)));
  }
}

/// What the card draws, from values in °C. Null [temperature]: no value,
/// "—" with no chips. A null [humidity] or [tomorrow] leaves its chip out.
class WeatherCardView extends StatelessWidget {
  const WeatherCardView({
    super.key,
    required this.town,
    this.look,
    this.temperature,
    this.humidity,
    this.tomorrow,
  });

  /// The stored name, with its country: cut here.
  final String town;
  final WeatherLook? look;
  final double? temperature;
  final double? humidity;
  final double? tomorrow;

  /// The card's height in this window at this text scale.
  static double heightOf(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, weatherCardMaxScale);
    return weatherCardHeights[WindowClass.of(context).index] * scale;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final signal = SignalColors.of(context);
    final locale = Localizations.localeOf(context).toString();
    final windowClass = WindowClass.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final scale = textScale.clamp(1.0, weatherCardMaxScale);
    final fahrenheit = weatherFahrenheit();

    int degrees(double c) => (fahrenheit ? c * 9 / 5 + 32 : c).round();
    final numbers = NumberFormat.decimalPattern(locale);
    String temp(double c) => '${numbers.format(degrees(c))}°';

    final name = townShortName(town);
    // A value that isn't a number (a broken cache) is no value.
    // Nor is one no weather has: converted to °F it would not round.
    double? finite(double? v) => v != null && v.isFinite && v.abs() < 1000 ? v : null;
    // The word form follows the number without its sign ("-1 градус", as
    // "1 градус"): the plural rules only know numbers from zero up.
    String spoken(int n) => '${n < 0 ? '-' : ''}${l10n.weatherA11yDegrees(n.abs())}';
    final value = finite(temperature);
    final humidity = finite(this.humidity);
    final tomorrow = finite(this.tomorrow);
    final word = value == null || look == null ? null : weatherWord(l10n, look!.kind);
    final isolated = '\u2068$name\u2069';
    final line = word == null ? isolated : '$word · $isolated';

    final chips = <String>[
      if (value != null && humidity != null)
        l10n.weatherHumidity(NumberFormat.percentPattern(locale).format(humidity / 100)),
      if (value != null && tomorrow != null) l10n.weatherTomorrow(temp(tomorrow)),
    ];

    final details = <String>[
      ?word,
      if (value != null) spoken(degrees(value)),
      if (value != null && humidity != null) l10n.weatherA11yHumidity(humidity.round()),
      if (value != null && tomorrow != null) l10n.weatherA11yTomorrow(degrees(tomorrow)),
    ];
    final label = value == null ? l10n.weatherA11yTown(isolated) : l10n.weatherA11y(isolated, details.join(', '));

    // headlineMedium, as the reading tile's value: the larger `reading` size
    // and the line under it don't fit in 88 dp.
    final tempStyle = theme.textTheme.headlineMedium?.copyWith(
      fontSize: const [28.0, 32.0, 36.0][windowClass.index],
      color: theme.colorScheme.onSurface,
    );
    // The tile grid's own side padding (8) and a tile Card's margin (4), so
    // the card's edges line up with the tiles under it in every window.
    const margin = 12.0;

    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(margin, 8, margin, 0),
      child: Semantics(
        container: true,
        excludeSemantics: true,
        label: label,
        child: SizedBox(
          key: const Key('weather-card'),
          height: heightOf(context),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: signal.idle,
              borderRadius: BorderRadius.circular(SignalRadii.tile),
              border: Border.all(color: signal.hairline),
            ),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: weatherCardMaxScale,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Icon(
                      weatherIcon(value == null ? null : look),
                      key: const Key('weather-icon'),
                      size: const [32.0, 40.0, 44.0][windowClass.index] * scale,
                      color: theme.colorScheme.onSurface,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _TopRow(
                            temperature: value == null ? '—' : temp(value),
                            style: tempStyle,
                            // From text scale 1.6 on there is no room for chips.
                            chips: textScale >= weatherCardMaxScale - 1e-6 ? const [] : chips,
                          ),
                          Text(
                            line,
                            key: const Key('weather-line'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The temperature, then the chips at the line's end, as many as fit in
/// order: "Tomorrow" is dropped first, then "Humidity".
class _TopRow extends StatelessWidget {
  const _TopRow({required this.temperature, required this.style, required this.chips});

  final String temperature;
  final TextStyle? style;
  final List<String> chips;

  static const _chipPad = 6.0;
  static const _gap = 6.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chipStyle = theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurface);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    double width(String text, TextStyle? s) {
      final p = TextPainter(
        text: TextSpan(text: text, style: s),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    return LayoutBuilder(builder: (context, box) {
      var room = box.maxWidth - width(temperature, style);
      final shown = <String>[];
      for (final c in chips) {
        final w = _gap + width(c, chipStyle) + 2 * _chipPad + 0.5;
        if (w > room) break;
        room -= w;
        shown.add(c);
      }
      return Row(
        children: [
          Expanded(
            child: Text(
              temperature,
              key: const Key('weather-temperature'),
              maxLines: 1,
              overflow: TextOverflow.clip,
              softWrap: false,
              style: style,
            ),
          ),
          for (final c in shown)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: _gap),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: SignalColors.of(context).raised,
                  borderRadius: BorderRadius.circular(SignalRadii.chip),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _chipPad, vertical: 4),
                  child: Text(c, maxLines: 1, softWrap: false, style: chipStyle),
                ),
              ),
            ),
        ],
      );
    });
  }
}
