import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/l10n/l10n_ext.dart';
import '../../../core/router/routes.dart';
import '../../../l10n/app_localizations.dart';
import '../../devices/device_profile.dart';
import '../../devices/device_tiles.dart';
import '../../devices/devices_providers.dart';
import '../../discovery/models/z2m_device.dart';
import '../../discovery/providers/discovery_provider.dart';
import '../../gates/gate_matcher.dart';
import '../../gates/gates_providers.dart' show homeGatesNow;
import '../../gates/gate_hub_tiles.dart';
import '../widgets/control_action.dart' show hubConfigRefusal;
import '../widgets/device_tile_panel.dart' show deviceClassIcon;
import '../widgets/signal_tile.dart' show QuickActionChip;
import '../../../core/theme/signal_icons.dart';
import '../../../data/database/tables/panels.dart';
import '../../../mqtt/json_path.dart';
import '../../../data/repositories/dashboard_repo.dart';
import '../../../data/repositories/panel_repo.dart';
import '../../discovery/models/device_panel_suggestion.dart';
import '../models/gauge_defaults.dart';
import '../models/panel_config.dart';
import '../providers/panel_value_provider.dart';
import '../services/auto_close_config_publisher.dart';
import '../services/automation_config_publisher.dart';

part 'panel_form_screen.fields.dart';
part 'panel_form_screen.topics.dart';

enum SliderPreset { brightness, position }

/// Editable row backing one colour band of a gauge reading tile.
class _BandRow {
  _BandRow({double? from, double? to, this.tone = GaugeTone.good})
      : from = TextEditingController(text: _num(from)),
        to = TextEditingController(text: _num(to));

  final TextEditingController from;
  final TextEditingController to;
  GaugeTone tone;

  static String _num(double? v) =>
      v == null ? '' : (v == v.roundToDouble() ? v.toInt().toString() : '$v');

  GaugeBand? toBand() {
    final f = double.tryParse(from.text.trim());
    final t = double.tryParse(to.text.trim());
    if (f == null || t == null || t < f) return null;
    return GaugeBand(from: f, to: t, tone: tone);
  }

  void dispose() {
    from.dispose();
    to.dispose();
  }
}

/// Editable row backing one entry of a Multi-State / Combo / Radio panel.
class _OptionRow {
  _OptionRow({String label = '', String payload = '', String match = ''})
      : label = TextEditingController(text: label),
        payload = TextEditingController(text: payload),
        match = TextEditingController(text: match);

  final TextEditingController label;
  final TextEditingController payload;
  final TextEditingController match;

  void dispose() {
    label.dispose();
    payload.dispose();
    match.dispose();
  }
}

class PanelFormScreen extends ConsumerStatefulWidget {
  const PanelFormScreen({
    super.key,
    required this.connectionId,
    required this.dashboardId,
    this.panelId,
    this.initialType,
    this.initialSliderPreset,
    this.suggestion,
  });

  final String connectionId;
  final String dashboardId;
  final String? panelId;
  final PanelType? initialType;
  final SliderPreset? initialSliderPreset;
  final PanelSuggestion? suggestion;

  @override
  ConsumerState<PanelFormScreen> createState() => _State();
}

class _State extends ConsumerState<PanelFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _topic = TextEditingController();
  final _subscribeTopic = TextEditingController();

  // Toggle fields
  final _onPayload = TextEditingController(text: '{"state":"ON"}');
  final _offPayload = TextEditingController(text: '{"state":"OFF"}');
  final _onMatch = TextEditingController(text: 'ON');
  // A toggle's stored icons, kept through an edit (3.8.7): no picker sets
  // them, but older configs and imports carry them.
  int? _onIconCodepoint;
  int? _offIconCodepoint;
  final _toggleJsonPath = TextEditingController(text: 'state');

  // Slider fields
  final _sliderMin = TextEditingController(text: '0');
  final _sliderMax = TextEditingController(text: '254');
  final _sliderStep = TextEditingController(text: '1');
  final _sliderTemplate = TextEditingController(text: '{"brightness":{value}}');
  final _sliderJsonPath = TextEditingController(text: 'brightness');

  // Button fields
  final _buttonPayload = TextEditingController(text: 'PRESS');

  // Topic prefix override (optional)
  final _topicPrefixOverride = TextEditingController();

  // LED fields
  final _ledJsonPath = TextEditingController();
  final _ledOnMatch = TextEditingController(text: 'true');
  final _ledOnLabel = TextEditingController();
  final _ledOffLabel = TextEditingController();

  // Node-status fields
  final _nodeOnlinePayload = TextEditingController(text: 'online');
  final _nodeJsonPath = TextEditingController();

  // Progress fields
  final _progressMin = TextEditingController(text: '0');
  final _progressMax = TextEditingController(text: '100');
  final _progressJsonPath = TextEditingController();
  final _progressUnit = TextEditingController(text: '%');

  // Multi-State / Combo / Radio fields
  final _optionsJsonPath = TextEditingController(text: 'state');
  final List<_OptionRow> _optionRows = [];

  // Text Input fields
  final _textInputHint = TextEditingController();
  final _textInputTemplate = TextEditingController(text: '{value}');
  bool _textInputClearOnSend = false;

  // Text Log fields
  final _textLogMaxLines = TextEditingController(text: '50');
  final _textLogJsonPath = TextEditingController();

  // Cover fields
  final _coverPresets = TextEditingController(text: '0, 25, 50, 75, 100');
  bool _coverShowSlider = true;

  // Scene field — preserved across generic-form edits (no UI field here; scene
  // panels are created/edited from the Scenes screen).
  String _sceneId = '';
  // Device tile config — preserved as loaded; its topics and exposes are
  // managed from the device, so the form edits only name and size.
  DeviceTileConfig? _deviceConfig;

  // Reading fields
  final _readingJsonPath = TextEditingController(text: 'temperature');
  final _readingUnit = TextEditingController();
  ReadingStyle _readingStyle = ReadingStyle.value;
  final _readingMin = TextEditingController();
  final _readingMax = TextEditingController();
  final List<_BandRow> _bandRows = [];

  // Schedule fields
  final _scheduleOpenTime = TextEditingController(text: '07:00');
  final _scheduleCloseTime = TextEditingController(text: '19:00');
  final _scheduleOpenPayload = TextEditingController(text: '{"state":"OPEN"}');
  final _scheduleClosePayload = TextEditingController(text: '{"state":"CLOSE"}');
  bool _scheduleEnabled = true;

  // Auto-close fields
  final _autoCloseTriggerPath = TextEditingController(text: 'state');
  final _autoCloseTriggerValue = TextEditingController(text: 'ON');
  final _autoCloseClosePayload =
      TextEditingController(text: '{"state":"OFF"}');
  final _autoCloseDelaySeconds = TextEditingController(text: '60');
  bool _autoCloseEnabled = true;

  PanelType _type = PanelType.toggle;
  PanelWidth _width = PanelWidth.full;
  bool _retain = false;
  int _qos = 1;
  bool _loaded = false;
  bool _saving = false;
  String? _topicPrefixHint;

  /// The device this tile shows (`panels.deviceIeee`), set by "Pick a
  /// device" or kept from the tile; null for a plain MQTT tile.
  String? _deviceIeee;

  /// The command topic was typed by the user: stop deriving it from the
  /// state topic.
  bool _commandEdited = false;

  bool get _isEdit => widget.panelId != null;

  // Scene panels carry no MQTT topic of their own (they activate a saved
  // scene); marking scene both read- and write-only hides every topic field.
  bool get _isReadOnly =>
      _type == PanelType.led ||
      _type == PanelType.nodeStatus ||
      _type == PanelType.progress ||
      _type == PanelType.textLog ||
      _type == PanelType.scene ||
      _type == PanelType.device ||
      _type == PanelType.reading;

  bool get _isWriteOnly =>
      _type == PanelType.button ||
      _type == PanelType.textInput ||
      _type == PanelType.schedule ||
      _type == PanelType.scene ||
      _type == PanelType.autoClose ||
      _type == PanelType.device;

  /// Returns the json-path text for the current panel type, or '' for types
  /// without a json-path field (button, textInput, cover, schedule, autoClose).
  String get _currentJsonPath => switch (_type) {
        PanelType.toggle => _toggleJsonPath.text,
        PanelType.slider => _sliderJsonPath.text,
        PanelType.led => _ledJsonPath.text,
        PanelType.nodeStatus => _nodeJsonPath.text,
        PanelType.progress => _progressJsonPath.text,
        PanelType.multiState ||
        PanelType.combo ||
        PanelType.radio =>
          _optionsJsonPath.text,
        PanelType.textLog => _textLogJsonPath.text,
        PanelType.reading => _readingJsonPath.text,
        _ => '',
      };

  late final VoidCallback _onTopicChanged;

  @override
  void initState() {
    super.initState();
    _onTopicChanged = () => setState(() {});
    _topic.addListener(_onTopicChanged);
    _subscribeTopic.addListener(_onTopicChanged);
    _topicPrefixOverride.addListener(_onTopicChanged);
    _toggleJsonPath.addListener(_onTopicChanged);
    _sliderJsonPath.addListener(_onTopicChanged);
    _ledJsonPath.addListener(_onTopicChanged);
    _nodeJsonPath.addListener(_onTopicChanged);
    _progressJsonPath.addListener(_onTopicChanged);
    _optionsJsonPath.addListener(_onTopicChanged);
    _textLogJsonPath.addListener(_onTopicChanged);
    _readingJsonPath.addListener(_onTopicChanged);
    _type = widget.initialType ?? PanelType.toggle;
    _loadDashboardPrefix();
    if (_isEdit) {
      _loadPanel();
    } else {
      _seedDefaultsForType();
      if (_type == PanelType.slider &&
          widget.initialSliderPreset == SliderPreset.position) {
        _sliderMin.text = '0';
        _sliderMax.text = '100';
        _sliderStep.text = '1';
        _sliderTemplate.text = '{"position":{value}}';
        _sliderJsonPath.text = 'position';
      }
      _applySuggestion(widget.suggestion);
      _loaded = true;
    }
  }

  /// Pre-fills controllers from a [PanelSuggestion] when creating a new panel.
  /// No-op when [suggestion] is null or when editing an existing panel.
  void _applySuggestion(PanelSuggestion? suggestion) {
    if (suggestion == null) return;

    _type = suggestion.type;
    _name.text = suggestion.name;
    _topicPrefixOverride.text = suggestion.topicPrefixOverride;
    _topic.text = suggestion.publishTopicSuffix;
    _subscribeTopic.text = suggestion.subscribeTopicSuffix;

    switch (suggestion.type) {
      case PanelType.toggle:
        if (suggestion.jsonPath != null) {
          _toggleJsonPath.text = suggestion.jsonPath!;
        }
        if (suggestion.onMatch != null) {
          _onMatch.text = suggestion.onMatch!;
        }
      case PanelType.slider:
        if (suggestion.jsonPath != null) {
          _sliderJsonPath.text = suggestion.jsonPath!;
        }
        if (suggestion.sliderIsBrightness) {
          _sliderMin.text = '0';
          _sliderMax.text = '254';
          _sliderStep.text = '1';
          _sliderTemplate.text = '{"brightness":{value}}';
        } else {
          _sliderMin.text = '0';
          _sliderMax.text = '100';
          _sliderStep.text = '1';
          _sliderTemplate.text = '{"position":{value}}';
        }
      case PanelType.led:
        if (suggestion.jsonPath != null) {
          _ledJsonPath.text = suggestion.jsonPath!;
        }
        if (suggestion.onMatch != null) {
          _ledOnMatch.text = suggestion.onMatch!;
        }
      case PanelType.progress:
        if (suggestion.jsonPath != null) {
          _progressJsonPath.text = suggestion.jsonPath!;
        }
        if (suggestion.unit != null) {
          _progressUnit.text = suggestion.unit!;
        }
      case PanelType.cover:
        // cover panel has good defaults; topic suffix already set above
        break;
      case PanelType.combo:
        if (suggestion.jsonPath != null) {
          _optionsJsonPath.text = suggestion.jsonPath!;
        }
      case PanelType.textLog:
        if (suggestion.jsonPath != null) {
          _textLogJsonPath.text = suggestion.jsonPath!;
        }
      default:
        break;
    }
  }

  Future<void> _loadDashboardPrefix() async {
    final d = await ref.read(dashboardRepoProvider).getById(widget.dashboardId);
    if (!mounted) return;
    setState(() => _topicPrefixHint = d?.topicPrefix);
  }

  Future<void> _loadPanel() async {
    final p = await ref.read(panelRepoProvider).getById(widget.panelId!);
    if (p == null || !mounted) return;
    _type = p.type;
    _name.text = p.name;
    _topic.text = p.topic;
    _subscribeTopic.text = p.subscribeTopic ?? '';
    _topicPrefixOverride.text = p.topicPrefixOverride ?? '';
    _deviceIeee = p.deviceIeee;
    _commandEdited = p.topic != commandFor(p.subscribeTopic ?? p.topic);
    _width = p.width;
    _retain = p.retain;
    _qos = p.qos;
    final cfg = PanelConfig.decode(p.type, p.config);
    if (cfg is ToggleConfig) {
      _onPayload.text = cfg.onPayload;
      _offPayload.text = cfg.offPayload;
      _onMatch.text = cfg.onMatch;
      _toggleJsonPath.text = cfg.jsonPath ?? '';
      _onIconCodepoint = cfg.onIconCodepoint;
      _offIconCodepoint = cfg.offIconCodepoint;
    } else if (cfg is SliderConfig) {
      _sliderMin.text = cfg.min.toString();
      _sliderMax.text = cfg.max.toString();
      _sliderStep.text = cfg.step.toString();
      _sliderTemplate.text = cfg.valueTemplate;
      _sliderJsonPath.text = cfg.jsonPath ?? '';
    } else if (cfg is ButtonConfig) {
      _buttonPayload.text = cfg.payload;
    } else if (cfg is LedConfig) {
      _ledJsonPath.text = cfg.jsonPath ?? '';
      _ledOnMatch.text = cfg.onMatch;
      _ledOnLabel.text = cfg.onLabel ?? '';
      _ledOffLabel.text = cfg.offLabel ?? '';
    } else if (cfg is NodeStatusConfig) {
      _nodeOnlinePayload.text = cfg.onlinePayload;
      _nodeJsonPath.text = cfg.jsonPath ?? '';
    } else if (cfg is ProgressConfig) {
      _progressMin.text = cfg.min.toString();
      _progressMax.text = cfg.max.toString();
      _progressJsonPath.text = cfg.jsonPath ?? '';
      _progressUnit.text = cfg.unit ?? '';
    } else if (cfg is OptionsConfig) {
      _optionsJsonPath.text = cfg.jsonPath ?? '';
      _optionRows
        ..clear()
        ..addAll(cfg.options.map((o) => _OptionRow(
              label: o.label,
              payload: o.payload,
              match: o.match,
            )));
    } else if (cfg is TextInputConfig) {
      _textInputHint.text = cfg.hint;
      _textInputTemplate.text = cfg.template;
      _textInputClearOnSend = cfg.clearOnSend;
    } else if (cfg is TextLogConfig) {
      _textLogMaxLines.text = cfg.maxLines.toString();
      _textLogJsonPath.text = cfg.jsonPath ?? '';
    } else if (cfg is CoverConfig) {
      _coverPresets.text = cfg.presets.join(', ');
      _coverShowSlider = cfg.showSlider;
    } else if (cfg is ScheduleConfig) {
      _scheduleOpenTime.text = cfg.openTime;
      _scheduleCloseTime.text = cfg.closeTime;
      _scheduleOpenPayload.text = cfg.openPayload;
      _scheduleClosePayload.text = cfg.closePayload;
      _scheduleEnabled = cfg.enabled;
    } else if (cfg is AutoCloseConfig) {
      _autoCloseTriggerPath.text = cfg.triggerPath;
      _autoCloseTriggerValue.text = cfg.triggerValue;
      _autoCloseClosePayload.text = cfg.closePayload;
      _autoCloseDelaySeconds.text = cfg.delaySeconds.toString();
      _autoCloseEnabled = cfg.enabled;
    } else if (cfg is SceneConfig) {
      _sceneId = cfg.sceneId;
    } else if (cfg is DeviceTileConfig) {
      _deviceConfig = cfg;
    } else if (cfg is ReadingConfig) {
      _readingJsonPath.text = cfg.jsonPath;
      _readingUnit.text = cfg.unit ?? '';
      _readingStyle = cfg.style;
      _readingMin.text = _BandRow._num(cfg.min);
      _readingMax.text = _BandRow._num(cfg.max);
      for (final b in cfg.bands) {
        _bandRows.add(_BandRow(from: b.from, to: b.to, tone: b.tone));
      }
    }
    setState(() => _loaded = true);
  }

  void _seedDefaultsForType() {
    switch (_type) {
      case PanelType.toggle:
        _topic.text = 'set';
        _subscribeTopic.text = '';
        break;
      case PanelType.slider:
        _topic.text = 'set';
        _subscribeTopic.text = '';
        break;
      case PanelType.button:
        _topic.text = 'set';
        break;
      case PanelType.led:
        _topic.text = '';
        _subscribeTopic.text = '';
        break;
      case PanelType.nodeStatus:
        _topic.text = '';
        _subscribeTopic.text = 'availability';
        break;
      case PanelType.progress:
        _topic.text = '';
        _subscribeTopic.text = '';
        break;
      case PanelType.multiState:
      case PanelType.combo:
      case PanelType.radio:
        _topic.text = 'set';
        _subscribeTopic.text = '';
        final def = OptionsConfig.coverDefault();
        _optionsJsonPath.text = def.jsonPath ?? 'state';
        _optionRows
          ..clear()
          ..addAll(def.options.map((o) => _OptionRow(
                label: o.label,
                payload: o.payload,
                match: o.match,
              )));
        break;
      case PanelType.cover:
        _topic.text = 'set';
        _subscribeTopic.text = '';
        break;
      case PanelType.textInput:
        _topic.text = 'set';
        break;
      case PanelType.textLog:
        _topic.text = '';
        _subscribeTopic.text = '';
        break;
      case PanelType.schedule:
        _topic.text = 'set';
        break;
      case PanelType.scene:
        _topic.text = '';
        break;
      case PanelType.autoClose:
        _topic.text = '';
        break;
      case PanelType.device:
        _topic.text = 'set';
        _subscribeTopic.text = '';
        break;
      case PanelType.reading:
        _topic.text = '';
        _subscribeTopic.text = '';
        break;
    }
  }

  PanelConfig _buildConfig() {
    String? nullIfBlank(String s) => s.trim().isEmpty ? null : s.trim();
    return switch (_type) {
      PanelType.button => ButtonConfig(payload: _buttonPayload.text),
      PanelType.toggle => ToggleConfig(
          onPayload: _onPayload.text,
          offPayload: _offPayload.text,
          jsonPath: nullIfBlank(_toggleJsonPath.text),
          onMatch: _onMatch.text,
          onIconCodepoint: _onIconCodepoint,
          offIconCodepoint: _offIconCodepoint,
        ),
      PanelType.slider => SliderConfig(
          min: double.tryParse(_sliderMin.text) ?? 0,
          max: double.tryParse(_sliderMax.text) ?? 254,
          step: double.tryParse(_sliderStep.text) ?? 1,
          valueTemplate: _sliderTemplate.text,
          jsonPath: nullIfBlank(_sliderJsonPath.text),
        ),
      PanelType.led => LedConfig(
          jsonPath: nullIfBlank(_ledJsonPath.text),
          onMatch: _ledOnMatch.text,
          onLabel: nullIfBlank(_ledOnLabel.text),
          offLabel: nullIfBlank(_ledOffLabel.text),
        ),
      PanelType.nodeStatus => NodeStatusConfig(
          onlinePayload: _nodeOnlinePayload.text,
          jsonPath: nullIfBlank(_nodeJsonPath.text),
        ),
      PanelType.progress => ProgressConfig(
          min: double.tryParse(_progressMin.text) ?? 0,
          max: double.tryParse(_progressMax.text) ?? 100,
          jsonPath: nullIfBlank(_progressJsonPath.text),
          unit: nullIfBlank(_progressUnit.text),
        ),
      PanelType.multiState ||
      PanelType.combo ||
      PanelType.radio =>
        OptionsConfig(
          jsonPath: nullIfBlank(_optionsJsonPath.text),
          options: [
            for (final r in _optionRows)
              if (r.label.text.trim().isNotEmpty ||
                  r.payload.text.trim().isNotEmpty)
                SelectOption(
                  label: r.label.text.trim(),
                  payload: r.payload.text,
                  match: r.match.text.trim(),
                ),
          ],
        ),
      PanelType.cover => CoverConfig(
          presets: _parsePresets(_coverPresets.text),
          showSlider: _coverShowSlider,
        ),
      PanelType.textInput => TextInputConfig(
          hint: _textInputHint.text,
          template: _textInputTemplate.text.isEmpty
              ? '{value}'
              : _textInputTemplate.text,
          clearOnSend: _textInputClearOnSend,
        ),
      PanelType.textLog => TextLogConfig(
          maxLines: int.tryParse(_textLogMaxLines.text) ?? 50,
          jsonPath: nullIfBlank(_textLogJsonPath.text),
        ),
      PanelType.schedule => ScheduleConfig(
          openTime: _scheduleOpenTime.text.trim(),
          closeTime: _scheduleCloseTime.text.trim(),
          openPayload: _scheduleOpenPayload.text,
          closePayload: _scheduleClosePayload.text,
          enabled: _scheduleEnabled,
        ),
      PanelType.scene => SceneConfig(sceneId: _sceneId),
      PanelType.autoClose => AutoCloseConfig(
          triggerPath: _autoCloseTriggerPath.text.trim().isEmpty
              ? 'state'
              : _autoCloseTriggerPath.text.trim(),
          triggerValue: _autoCloseTriggerValue.text,
          closePayload: _autoCloseClosePayload.text,
          delaySeconds: int.tryParse(_autoCloseDelaySeconds.text) ?? 60,
          enabled: _autoCloseEnabled,
        ),
      PanelType.device => _deviceConfig ??
          PanelConfig.defaultFor(PanelType.device) as DeviceTileConfig,
      PanelType.reading => ReadingConfig(
          jsonPath: _readingJsonPath.text.trim().isEmpty
              ? 'value'
              : _readingJsonPath.text.trim(),
          unit: nullIfBlank(_readingUnit.text),
          style: _readingStyle,
          min: double.tryParse(_readingMin.text.trim()),
          max: double.tryParse(_readingMax.text.trim()),
          bands: [
            for (final r in _bandRows)
              if (r.toBand() case final b?) b,
          ],
        ),
    };
  }

  /// Switches the reading tile between a value and a gauge. The first time
  /// it becomes a gauge with no range yet (a tile from before gauges, or a
  /// custom-topic reading), the range and bands come from the preset for
  /// what the reading looks like.
  void _setReadingStyle(ReadingStyle style) {
    setState(() {
      _readingStyle = style;
      if (style == ReadingStyle.gauge &&
          double.tryParse(_readingMin.text.trim()) == null &&
          double.tryParse(_readingMax.text.trim()) == null) {
        final unit = _readingUnit.text.trim();
        final d = gaugeDefaults(
          property: _readingJsonPath.text.trim(),
          unit: unit.isEmpty ? null : unit,
        );
        _readingMin.text = _BandRow._num(d.min);
        _readingMax.text = _BandRow._num(d.max);
        if (_bandRows.isEmpty) {
          for (final b in d.bands) {
            _bandRows.add(_BandRow(from: b.from, to: b.to, tone: b.tone));
          }
        }
      }
    });
  }

  List<int> _parsePresets(String s) {
    final out = <int>[];
    for (final part in s.split(',')) {
      final n = int.tryParse(part.trim());
      if (n != null) out.add(n.clamp(0, 100));
    }
    return out;
  }

  Future<void> _pickTime(TextEditingController c) async {
    final parts = c.text.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.isNotEmpty ? parts[0] : '7') ?? 7,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      setState(() => c.text =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
    }
  }

  /// Where this tile sends, as a full topic: an auto-close tile's topic is
  /// the state it watches, and it closes through `<topic>/set`.
  String _commandTarget(String? prefixOverride) {
    final topic = composeTopic(prefixOverride ?? _topicPrefixHint, _topic.text);
    return _type == PanelType.autoClose ? '$topic/set' : topic;
  }

  /// The gate check on save (docs/design/gate-press.md §3.3), null when the
  /// tile may be saved. In a Home with gates no tile sends to ZigDash's own
  /// or the bridge's topics; an auto-close or schedule tile, which the hub
  /// runs without the app, never targets a gate (any other tile's tap is
  /// checked when it happens).
  Future<String Function(BuildContext)?> _gateRefusal(String target) async {
    if (_isReadOnly) return null;
    if (_type == PanelType.schedule || _type == PanelType.autoClose) {
      final container = ProviderScope.containerOf(context, listen: false);
      return hubConfigRefusal(await hubTileReachesGate(
          container.read, container.invalidate, widget.connectionId, target));
    }
    final gates = homeGatesNow(ref, widget.connectionId, listen: false).gates;
    final base = ref.read(homeBaseTopicProvider(widget.connectionId)) ?? '';
    if (gates.isEmpty ||
        !GateMatcher(base: base, gates: gates).reservedTopic(target)) {
      return null;
    }
    // An unreadable cache: every device may be a gate, as on a tap.
    return gates.suspect
        ? (BuildContext c) => c.l10n.controlNotSent
        : (BuildContext c) => c.l10n.panelFormGateTopic;
  }

  /// Says what a hub-run tile's publish did, when it wasn't sent.
  void _sayPublish(HubConfigPublish result, String offline) {
    final text = switch (result) {
      HubConfigPublish.sent => null,
      HubConfigPublish.offline => (BuildContext c) => offline,
      HubConfigPublish.reachesGate => hubConfigRefusal(true),
      HubConfigPublish.notChecked => hubConfigRefusal(null),
    };
    if (text == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text(context))));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    // Read before any wait: the gate check can take seconds, and the form
    // may be closed by then.
    final repo = ref.read(panelRepoProvider);
    final schedules = ref.read(automationConfigPublisherProvider);
    final autoCloses = ref.read(autoCloseConfigPublisherProvider);
    final analytics = ref.read(analyticsProvider);
    final subTopic =
        _subscribeTopic.text == _topic.text ? null : _subscribeTopic.text;
    final prefixOverride = _topicPrefixOverride.text.trim().isEmpty
        ? null
        : _topicPrefixOverride.text.trim();
    try {
      final refusal = await _gateRefusal(_commandTarget(prefixOverride));
      // Closed while checking: nothing is saved.
      if (!mounted) return;
      if (refusal != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(refusal(context))));
        return;
      }
      final l10n = context.l10n;
      String panelId;
      if (_isEdit) {
        await repo.update(
          id: widget.panelId!,
          name: _name.text.trim(),
          topic: _topic.text,
          subscribeTopic: subTopic,
          topicPrefixOverride: prefixOverride,
          qos: _qos,
          retain: _retain,
          width: _width,
          config: _buildConfig(),
        );
        panelId = widget.panelId!;
        await repo.setDevice(panelId, _deviceIeee);
      } else {
        panelId = await repo.create(
          dashboardId: widget.dashboardId,
          name: _name.text.trim(),
          type: _type,
          topic: _topic.text,
          subscribeTopic: subTopic,
          topicPrefixOverride: prefixOverride,
          qos: _qos,
          retain: _retain,
          width: _width,
          deviceIeee: _deviceIeee,
          config: _buildConfig(),
        );
        analytics.track(FeatureUsed(Feature.tileAdded, tile: _type));
      }
      if (_type == PanelType.schedule) {
        final target = _commandTarget(prefixOverride);
        _sayPublish(
          await schedules.publishConfig(
            connectionId: widget.connectionId,
            panelId: panelId,
            name: _name.text.trim(),
            target: target,
            config: _buildConfig() as ScheduleConfig,
            gateChecked: true,
          ),
          l10n.panelScheduleSavedOffline,
        );
      }
      if (_type == PanelType.autoClose) {
        final triggerTopic =
            composeTopic(prefixOverride ?? _topicPrefixHint, _topic.text);
        // Default target = triggerTopic + '/set' (Z2M convention). The v1
        // form does not expose a separate target override; the wire contract
        // supports it but the v1 UX assumes the Z2M target convention.
        final target = _commandTarget(prefixOverride);
        final cfg = _buildConfig() as AutoCloseConfig;
        _sayPublish(
          await autoCloses.publishConfig(
            connectionId: widget.connectionId,
            panelId: panelId,
            name: _name.text.trim(),
            triggerTopic: triggerTopic,
            target: target,
            config: cfg,
            gateChecked: true,
          ),
          l10n.panelAutoCloseSavedOffline,
        );
      }
      if (mounted) context.pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    for (final c in [
      _name, _topic, _subscribeTopic,
      _onPayload, _offPayload, _onMatch, _toggleJsonPath,
      _sliderMin, _sliderMax, _sliderStep, _sliderTemplate, _sliderJsonPath,
      _buttonPayload,
      _ledJsonPath, _ledOnMatch, _ledOnLabel, _ledOffLabel,
      _nodeOnlinePayload, _nodeJsonPath,
      _progressMin, _progressMax, _progressJsonPath, _progressUnit,
      _topicPrefixOverride,
      _optionsJsonPath,
      _textInputHint, _textInputTemplate,
      _textLogMaxLines, _textLogJsonPath,
      _coverPresets,
      _scheduleOpenTime, _scheduleCloseTime,
      _scheduleOpenPayload, _scheduleClosePayload,
      _autoCloseTriggerPath, _autoCloseTriggerValue,
      _autoCloseClosePayload, _autoCloseDelaySeconds,
      _readingJsonPath, _readingUnit, _readingMin, _readingMax,
    ]) {
      c.dispose();
    }
    for (final r in _optionRows) {
      r.dispose();
    }
    for (final r in _bandRows) {
      r.dispose();
    }
    _topic.removeListener(_onTopicChanged);
    _subscribeTopic.removeListener(_onTopicChanged);
    _topicPrefixOverride.removeListener(_onTopicChanged);
    _toggleJsonPath.removeListener(_onTopicChanged);
    _sliderJsonPath.removeListener(_onTopicChanged);
    _ledJsonPath.removeListener(_onTopicChanged);
    _nodeJsonPath.removeListener(_onTopicChanged);
    _progressJsonPath.removeListener(_onTopicChanged);
    _optionsJsonPath.removeListener(_onTopicChanged);
    _textLogJsonPath.removeListener(_onTopicChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final l10n = context.l10n;
    final typeLabel = switch (_type) {
      PanelType.button => l10n.panelTypeButton,
      PanelType.toggle => l10n.panelTypeToggle,
      PanelType.slider => l10n.panelTypeSlider,
      PanelType.led => l10n.panelTypeLed,
      PanelType.nodeStatus => l10n.panelTypeNodeStatus,
      PanelType.progress => l10n.panelTypeProgress,
      PanelType.multiState => l10n.panelTypeMultiState,
      PanelType.combo => l10n.panelTypeCombo,
      PanelType.radio => l10n.panelTypeRadio,
      PanelType.cover => l10n.panelTypeCover,
      PanelType.textInput => l10n.panelTypeTextInput,
      PanelType.textLog => l10n.panelTypeTextLog,
      PanelType.schedule => l10n.panelTypeSchedule,
      PanelType.scene => l10n.panelTypeScene,
      PanelType.autoClose => l10n.panelTypeAutoClose,
      PanelType.device => l10n.panelTypeDevice,
      PanelType.reading => l10n.panelTypeReading,
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit
            ? l10n.panelFormEdit(typeLabel)
            : l10n.panelFormNew(typeLabel)),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? l10n.saving : l10n.save),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: l10n.panelFormName),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? l10n.fieldRequired : null,
            ),
            const SizedBox(height: 12),
            if (_type != PanelType.scene) ..._topicBlock(),
            const SizedBox(height: 12),
            if (_loaded) _buildLivePreview(),
            ..._typeSpecificFields(),
            const SizedBox(height: 16),
            DropdownButtonFormField<PanelWidth>(
              key: ValueKey(_width),
              initialValue: _width,
              decoration: InputDecoration(labelText: l10n.tileSize),
              items: [
                DropdownMenuItem(
                    value: PanelWidth.small,
                    child: Text(l10n.tileSizeSmall)),
                DropdownMenuItem(
                    value: PanelWidth.wide,
                    child: Text(l10n.tileSizeWide)),
                DropdownMenuItem(
                    value: PanelWidth.full,
                    child: Text(l10n.tileSizeFull)),
              ],
              onChanged: (v) => v == null ? null : setState(() => _width = v),
            ),
            if (_type != PanelType.scene) _advanced(),
          ],
        ),
      ),
    );
  }

}
