import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../engine/engine_providers.dart' show engineViewProvider;
import '../../engine/engine_setup.dart';
import '../../engine/engine_status.dart' show HubEnginePhase;
import '../../core/analytics/analytics.dart';
import '../../core/l10n/l10n_ext.dart';
import '../../core/review/review_prompt_controller.dart';
import '../../core/review/review_prompt_trigger.dart' show kReviewDelay;
import '../../core/theme/signal_colors.dart';
import '../../l10n/app_localizations.dart';
import '../panels/providers/panel_value_provider.dart';
import '../panels/widgets/device_tile_panel.dart' show formatReading;
import '../kiosk/kiosk.dart';
import '../../mqtt/providers/mqtt_manager_provider.dart';
import '../../mqtt/providers/not_page_provider.dart';
import '../../mqtt/providers/page_door_provider.dart';
import '../pro/pro.dart';
import '../pro/pro_trial.dart';
import '../pro/pro_screen.dart';
import 'history_chart.dart';
import 'history_config.dart' show decodeHistoryReadings;
import 'app_history_recorder.dart';
import 'history_record.dart';
import 'history_service.dart';
import 'history_setup_flow.dart'
    show markHistoryTurnedOn, pageHistoryRetry;

/// Opens a reading's history (docs/design/history-2.7.md): [ieee] and
/// [path] name the reading, [title] is shown on top.
///
/// 3.6.1: a week or month chart with at least two days of points is a happy
/// moment. The review is asked for after the sheet has closed, never over
/// the chart, and only if the screen underneath is still the one showing.
Future<void> showHistorySheet(
  BuildContext context, {
  required String connectionId,
  required String ieee,
  required String path,
  required String title,
  String? unit,
  String? topic,
}) async {
  var seen = false;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => HistorySheet(
      connectionId: connectionId,
      ieee: ieee,
      path: path,
      title: title,
      unit: unit,
      topic: topic,
      onRangeDataSeen: () => seen = true,
    ),
  );
  if (!seen || !context.mounted) return;
  await Future<void>.delayed(kReviewDelay);
  if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) return;
  await ProviderScope.containerOf(context, listen: false)
      .read(reviewPromptControllerProvider)
      .maybeRequest(trigger: ReviewTrigger.history);
}

class HistorySheet extends ConsumerStatefulWidget {
  const HistorySheet({
    super.key,
    required this.connectionId,
    required this.ieee,
    required this.path,
    required this.title,
    this.unit,
    this.topic,
    this.now,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 24),
    this.onRangeDataSeen,
  });

  /// Around the content: the sheet's margins, or none inside a card.
  final EdgeInsetsGeometry padding;

  final String connectionId;
  final String ieee;
  final String path;
  final String title;
  final String? unit;

  /// The device's state topic: the big number is its live value, like the
  /// tile's (decision 9). Without it, the newest recorded point.
  final String? topic;

  /// The clock, for tests.
  final DateTime Function()? now;

  /// Called once when a week or month chart showed points on at least two
  /// days (not locked), for the review ask after the sheet closes.
  final VoidCallback? onRangeDataSeen;

  @override
  ConsumerState<HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends ConsumerState<HistorySheet> {
  HistoryRange _range = HistoryRange.day;
  HistoryPoint? _scrub;
  bool _busy = false;

  /// 3.6.2: the hub is being checked (up to 20 s); this phone can be
  /// chosen meanwhile.
  bool _checking = false;
  bool _phoneChosen = false;

  /// Each set-up tap; an older one left behind (this phone was chosen,
  /// then set up tapped again) gives up after its check.
  int _setUpRun = 0;

  /// On a page home: the hub could not take the Engine or its door never
  /// came, so History needs the broker there (docs/design/plus-all-z2m.md
  /// §2).
  bool _needsBroker = false;
  bool _lockedSeen = false;
  bool _rangeDataSeen = false;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).track(const FeatureUsed(Feature.history));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // Not known yet which (the stored Home is being read): neither a page
    // home's side nor the recorder's.
    if (pageNotKnown(ref, widget.connectionId)) return const SizedBox.shrink();
    // A page home reads History through the page door (docs/design/
    // plus-all-z2m.md §2b): where the door stands is looked at before the
    // recorder's state and the days. Null on every other home.
    final page = !notPage(ref, widget.connectionId);
    final reach = page
        ? ref.watch(pageDoorReachProvider(widget.connectionId)).valueOrNull ??
              PageDoorReach.waiting
        : null;
    final signal = theme.extension<SignalColors>();
    final active = signal?.active ?? theme.colorScheme.primary;
    // On the light ground Signal's amber is a fill colour, too pale for a
    // 2-pixel line: darken it toward the ink. Dark mode keeps it as is.
    final accent = theme.brightness == Brightness.light
        ? Color.lerp(active, theme.colorScheme.onSurface, 0.45)!
        : active;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final now = (widget.now ?? DateTime.now)();
    // 3.6: open while the 14-day trial runs (pro_trial.dart).
    final visible = ref.watch(proVisibleProvider);
    final ranges = [
      for (final r in HistoryRange.values)
        if (!r.isPro || visible) r,
    ];
    final range = ranges.contains(_range) ? _range : HistoryRange.day;
    final locked = range.isPro && ref.watch(proLockedProvider);
    if (locked && !_lockedSeen) {
      _lockedSeen = true;
      ref
          .read(analyticsProvider)
          .track(
            ProEvent(
              ProStep.lockedShown,
              trial: proTrialProp(
                ref.read(proTrialOfferedProvider),
                ref.read(proTrialProvider),
                DateTime.now(),
              ),
            ),
          );
    }
    final online = ref
        .watch(historyRecorderOnlineProvider(widget.connectionId))
        .valueOrNull;
    // A recording home whose connection dropped, or is back and waits for
    // the door: not judged, what is shown stays, and the reconnect reads
    // the days again.
    final held =
        online == true &&
        (reach == PageDoorReach.offline || reach == PageDoorReach.waiting);
    final doorShut = reach != null && reach != PageDoorReach.open && !held;
    final HistoryKey daysKey = (
      connectionId: widget.connectionId,
      ieee: widget.ieee,
      attr: historyAttr(widget.path),
      range: range,
    );
    // With no open door the days are not watched at all.
    final daysRead = locked || doorShut
        ? null
        : ref.watch(historyDaysProvider(daysKey));
    final days = daysRead?.valueOrNull ?? const {};
    // Only a page home's read can fail or take its time (the provider
    // yields at once everywhere else).
    final daysLoading = page && daysRead != null && daysRead.isLoading;
    final daysFailed = page && daysRead != null && daysRead.hasError;
    final series = historySeries(range, now, days);
    // 3.6: a week or month view that showed data counts as used in the
    // trial (once; a purchase isn't a trial).
    if (range.isPro &&
        !locked &&
        !_rangeDataSeen &&
        series.map((p) => DateUtils.dateOnly(p.at)).toSet().length >= 2) {
      _rangeDataSeen = true;
      widget.onRangeDataSeen?.call();
    }
    if (range.isPro && !locked && series.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(proTrialProvider.notifier).used(ProTrialUse.history);
        }
      });
    }
    final from = now.subtract(range.span);
    final step = switch (range) {
      HistoryRange.day => const Duration(minutes: historySlotMinutes),
      HistoryRange.week => const Duration(hours: 1),
      HistoryRange.month => const Duration(days: 1),
    };
    String value(double v) => formatReading(v, widget.unit);
    String axisTime(DateTime t) => switch (range) {
      HistoryRange.day => DateFormat.Hm(locale).format(t),
      HistoryRange.week => DateFormat.E(locale).format(t),
      HistoryRange.month => DateFormat.MMMd(locale).format(t),
    };
    String scrubTime(DateTime t) => switch (range) {
      HistoryRange.day => DateFormat.Hm(locale).format(t),
      HistoryRange.week => DateFormat.MEd(locale).add_Hm().format(t),
      HistoryRange.month => DateFormat.MMMEd(locale).format(t),
    };
    final topic = widget.topic;
    final live = topic == null
        ? null
        : ref
              .watch(
                panelValueProvider(
                  PanelStreamKey(
                    connectionId: widget.connectionId,
                    topic: topic,
                    jsonPath: widget.path,
                  ),
                ),
              )
              .valueOrNull;
    final liveValue = live is num ? live.toDouble() : double.tryParse('$live');
    final double? shownValue =
        _scrub?.avg ?? liveValue ?? (series.isEmpty ? null : series.last.avg);

    final Widget body;
    if (reach == PageDoorReach.away) {
      // The relay carries no History, and a page home has no door there.
      body = _Note(key: const Key('history-away'), text: l10n.historyAway);
    } else if (reach == PageDoorReach.waiting && !held) {
      body = const _Reading();
    } else if (doorShut) {
      // No door: the set-up card, or the broker when the Engine cannot
      // serve this home. Never the retry.
      body =
          _needsBroker ||
              ref
                      .watch(engineViewProvider(widget.connectionId))
                      .valueOrNull
                      ?.phase ==
                  HubEnginePhase.needsBroker
          ? Text(
              l10n.historyNeedsBroker,
              key: const Key('history-needs-broker'),
              style: theme.textTheme.bodyLarge,
            )
          : _SetupCard(
              busy: _busy,
              checking: _checking,
              onSetUp: () => _install(l10n),
            );
    } else if (locked) {
      body = _LockedSample(accent: accent, label: theme.textTheme.labelSmall!);
    } else if (daysLoading) {
      body = const _Reading();
    } else if (daysFailed && online == true) {
      // Before "empty" and before the chart: a view of which one batch
      // failed shows this, not a chart with days missing.
      body = Column(
        key: const Key('history-load-failed'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Note(text: l10n.historyLoadFailed),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('history-retry'),
            onPressed: () => ref.invalidate(historyDaysProvider(daysKey)),
            child: Text(l10n.setupTryAgain),
          ),
        ],
      );
    } else if (series.isEmpty || daysFailed) {
      // A running recorder that doesn't have this reading on its list will
      // never fill the graph: say why instead of "no values yet".
      final recorded = decodeHistoryReadings(
        ref
                .watch(historyRetainedConfigProvider(widget.connectionId))
                .valueOrNull ??
            '',
      ).any((r) => r.ieee == widget.ieee && r.attr == historyAttr(widget.path));
      // A config on the broker but no heartbeat: installed, never
      // connected. Most often a broker login Node-RED doesn't have yet.
      final installed =
          (ref
                      .watch(historyRetainedConfigProvider(widget.connectionId))
                      .valueOrNull ??
                  '')
              .isNotEmpty;
      body = online != true
          ? _SetupCard(
              busy: _busy,
              checking: _checking,
              notConnected: installed,
              onSetUp: () => _install(l10n),
              // This phone's own recorder writes topics the page door
              // does not carry.
              onRecordHere: page
                  ? null
                  : () => _checking ? _usePhone(l10n) : _recordHere(l10n),
            )
          : _Note(text: recorded ? l10n.historyEmpty : l10n.historyNotRecorded);
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 220,
            child: HistoryChart(
              points: series,
              from: from,
              to: now,
              step: step,
              color: accent,
              gridColor: theme.colorScheme.outlineVariant,
              labelStyle: theme.textTheme.labelSmall!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              formatValue: value,
              formatTime: axisTime,
              onScrub: (p) => setState(() => _scrub = p),
            ),
          ),
          if (series.first.at.isAfter(from.add(step * 2))) ...[
            const SizedBox(height: 8),
            Text(
              l10n.historyRecordingSince(
                DateFormat.MMMd(locale).add_Hm().format(series.first.at),
              ),
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (online == false) ...[
            const SizedBox(height: 8),
            _Note(text: l10n.historyRecorderOffline),
          ],
        ],
      );
    }

    return SingleChildScrollView(
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            shownValue == null ? '–' : value(shownValue),
            style: theme.textTheme.displaySmall,
          ),
          // The time under the finger while scrubbing; the line keeps its
          // height so the graph doesn't jump.
          SizedBox(
            height: 20,
            child: _scrub == null
                ? null
                : Text(
                    scrubTime(_scrub!.at),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
          ),
          const SizedBox(height: 12),
          if (ranges.length > 1) ...[
            SegmentedButton<HistoryRange>(
              segments: [
                for (final r in ranges)
                  ButtonSegment(
                    value: r,
                    label: Text(switch (r) {
                      HistoryRange.day => l10n.historyRangeDay,
                      HistoryRange.week => l10n.historyRangeWeek,
                      HistoryRange.month => l10n.historyRangeMonth,
                    }),
                  ),
              ],
              selected: {range},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() {
                _range = s.first;
                _scrub = null;
              }),
            ),
            const SizedBox(height: 16),
          ],
          body,
        ],
      ),
    );
  }

  /// The recorder runs in the ZigDash Engine on the hub (zigdash-3.0.md §4):
  /// inside Zigbee2MQTT, so no Node-RED and no broker password.
  Future<void> _install(AppLocalizations l10n) async {
    final service = ref.read(historyServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    final run = ++_setUpRun;
    final page = !notPageNow(ref, widget.connectionId);
    setState(() {
      _busy = true;
      _checking = true;
      _phoneChosen = false;
    });
    EngineWhy? why;
    var noDoor = false;
    try {
      final r = await ensureEngine(
        context,
        ref,
        widget.connectionId,
        from: EngineFrom.history,
        onChecked: () {
          if (mounted) setState(() => _checking = false);
        },
        abandoned: () => !mounted || _phoneChosen || run != _setUpRun,
        failedWhy: (w) => why = w,
        installedNoDoor: () => noDoor = true,
      );
      if (!mounted || run != _setUpRun) return;
      switch (r) {
        case EngineSetup.ready when page:
          // Over the page History counts as on only once the Engine said
          // its config is on the broker.
          if (!await service.publishConfig(widget.connectionId)) {
            if (!mounted || run != _setUpRun) return;
            _pageFailed(l10n, messenger, EngineWhy.noAnswer);
            break;
          }
          if (!mounted || run != _setUpRun) return;
          _track(HistorySetupResult.installed);
          await markHistoryTurnedOn(ref, HistorySetupFrom.sheet);
          messenger.showSnackBar(SnackBar(content: Text(l10n.historyInstalled)));
          await ref.read(reviewPromptControllerProvider).recordSuccessfulSession();
        case EngineSetup.ready:
          _track(HistorySetupResult.installed);
          await markHistoryTurnedOn(ref, HistorySetupFrom.sheet);
          await service.publishConfig(widget.connectionId);
          messenger.showSnackBar(SnackBar(content: Text(l10n.historyInstalled)));
          // A happy moment (2.8.1): the review policy still decides.
          await ref.read(reviewPromptControllerProvider).recordSuccessfulSession();
        case EngineSetup.needsUser:
        case EngineSetup.cancelled:
          break;
        case EngineSetup.failed when page:
          _pageFailed(
            l10n,
            messenger,
            why,
            // The Engine it took has no door only while the page is
            // still there: a socket that dropped under the wait says
            // nothing about the hub.
            hubCant:
                why == EngineWhy.refused ||
                (noDoor && !_pageRetry()),
          );
        case EngineSetup.failed:
          _track(HistorySetupResult.failed, why: why);
          final here = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              content: Text('${l10n.alertsHubFailed}\n\n${l10n.historyRecordHereHint}'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(MaterialLocalizations.of(ctx).okButtonLabel),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(l10n.historyRecordHere),
                ),
              ],
            ),
          );
          if (here == true) await _recordHere(l10n);
      }
    } finally {
      if (mounted && !_phoneChosen && run == _setUpRun) {
        setState(() {
          _busy = false;
          _checking = false;
        });
      }
    }
  }

  /// Whether the page connection dropped (or is gone): try again.
  bool _pageRetry() {
    final mgr = ref
        .read(mqttManagerProvider(widget.connectionId))
        .valueOrNull;
    return mgr == null || pageHistoryRetry(mgr);
  }

  /// Setting up failed on a page home. [hubCant]: Zigbee2MQTT refused the
  /// install, or the Engine it took has no page door, so History needs the
  /// broker here. Everything else (a hub check or a save never answered, a
  /// config not kept) was not reached: "try again", with the set-up kept.
  /// Never this phone instead, and History is not marked on.
  void _pageFailed(
    AppLocalizations l10n,
    ScaffoldMessengerState messenger,
    EngineWhy? why, {
    bool hubCant = false,
  }) {
    _track(HistorySetupResult.failed, why: why);
    if (hubCant) {
      setState(() => _needsBroker = true);
    } else {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.historyHubNotReached)),
      );
    }
  }

  /// 3.6.2: "Use this phone instead" while the hub is checked.
  Future<void> _usePhone(AppLocalizations l10n) async {
    setState(() {
      _phoneChosen = true;
      _busy = false;
      _checking = false;
    });
    await _recordHere(l10n);
  }

  /// No Node-RED (2.9.1): this device records while ZigDash is open.
  Future<void> _recordHere(AppLocalizations l10n) async {
    final messenger = ScaffoldMessenger.of(context);
    await ref
        .read(historyRecordHereProvider(widget.connectionId).notifier)
        .set(true);
    _track(HistorySetupResult.thisDevice);
    await markHistoryTurnedOn(ref, HistorySetupFrom.sheet);
    messenger.showSnackBar(SnackBar(content: Text(l10n.historyRecordingHere)));
  }

  void _track(HistorySetupResult r, {EngineWhy? why}) =>
      ref.read(analyticsProvider).track(HistorySetup(r, why: why));

}

/// No recorder yet: what it is, and the one-tap install.
class _SetupCard extends StatelessWidget {
  const _SetupCard({
    required this.busy,
    required this.onSetUp,
    this.onRecordHere,
    this.checking = false,
    this.notConnected = false,
  });

  final bool busy;

  /// The hub is being checked: says so, and offers this phone at once.
  final bool checking;

  /// The recorder was installed but never came online.
  final bool notConnected;
  final VoidCallback onSetUp;

  /// No Node-RED: record on this device instead (2.9.1). Null where this
  /// device cannot (a home reached through Zigbee2MQTT's page).
  final VoidCallback? onRecordHere;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.historySetupTitle, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Text(
              notConnected ? l10n.historyNotConnected : l10n.historySetupBody,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.historyPersistence,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: busy ? null : onSetUp,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.timeline),
              label: Text(l10n.historySetupAction),
            ),
            if (checking) ...[
              const SizedBox(height: 8),
              Text(l10n.engineChecking, style: theme.textTheme.bodyMedium),
            ],
            if (onRecordHere != null) ...[
              const SizedBox(height: 12),
              Text(
                l10n.historyRecordHereHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              TextButton.icon(
                key: checking ? const Key('history-use-phone') : null,
                onPressed: busy && !checking ? null : onRecordHere,
                icon: const Icon(Icons.tablet_android_outlined),
                label: Text(
                  checking
                      ? l10n.historyUsePhoneInstead
                      : l10n.historyRecordHere,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A page home's days are being read (a get takes up to 1.5 s).
class _Reading extends StatelessWidget {
  const _Reading();

  @override
  Widget build(BuildContext context) => const SizedBox(
    key: Key('history-reading'),
    height: 220,
    child: Center(child: CircularProgressIndicator()),
  );
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

/// A Pro view before Pro is bought (decision 8): a blurred made-up graph,
/// never the user's data, one line and Unlock.
class _LockedSample extends StatelessWidget {
  const _LockedSample({required this.accent, required this.label});

  final Color accent;
  final TextStyle label;

  static final _start = DateTime(2026);
  static final _sample = [
    for (var i = 0; i < 7 * 24; i++)
      () {
        final v = 21 + 2.5 * math.sin(i / 24 * 2 * math.pi) + (i % 5) * 0.1;
        return HistoryPoint(
          _start.add(Duration(hours: i)),
          v,
          v - 0.8,
          v + 0.8,
        );
      }(),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Stack(
      alignment: Alignment.center,
      children: [
        SizedBox(
          height: 220,
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
            child: IgnorePointer(
              child: HistoryChart(
                points: _sample,
                from: _start,
                to: _start.add(const Duration(days: 7)),
                step: const Duration(hours: 1),
                color: accent,
                gridColor: theme.colorScheme.outlineVariant,
                labelStyle: label,
                formatValue: (v) => '',
                formatTime: (t) => '',
              ),
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  plusSoldIn(context) ? l10n.plusHistoryLocked : l10n.historyLocked,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                const _UnlockButton(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Buys Pro. Wired to Play Billing in the Play build (pro_billing.dart).
class _UnlockButton extends ConsumerWidget {
  const _UnlockButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Kiosk guests (a child at the wall tablet) never reach Play's
    // purchase sheet: the sample stays, Unlock goes.
    if (ref.watch(kioskProvider).on) return const SizedBox.shrink();
    final buy = ref.watch(proBuyableProvider) ? true : null;
    return FilledButton(
      onPressed: buy == null
          ? null
          : () => openPro(context, from: ProFrom.history),
      child: Text(context.l10n.historyUnlock),
    );
  }
}
