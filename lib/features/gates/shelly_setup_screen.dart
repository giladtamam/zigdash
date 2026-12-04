import 'package:flutter/material.dart';

import '../../core/l10n/l10n_ext.dart';
import 'gate_setup_widgets.dart';
import 'shelly.dart';
import 'shelly_link.dart';
import 'shelly_setup.dart';

/// What the Shelly screens found and set, for the next ones: where it
/// answers, what it is, and its password.
typedef ShellyGateFound = ({String host, ShellyInfo info, String? password});

enum _Step { find, password, wifi, newPassword, join }

/// "Add a gate" › Wi-Fi (Shelly): find the Shelly by its address, its
/// password when it has one, the Wi-Fi at the gate; then a password when
/// it has none, and the Shelly set up on the Home's broker
/// ([ShellySetup]). Pops a [ShellyGateFound] once it is online there,
/// null when left.
class ShellySetupScreen extends StatefulWidget {
  const ShellySetupScreen({
    super.key,
    required this.link,
    required this.home,
    this.onlineWait = const Duration(seconds: 90),
  });

  final ShellyLink link;
  final ShellyHome home;

  /// How long the Shelly has to come online on the Home's broker.
  final Duration onlineWait;

  @override
  State<ShellySetupScreen> createState() => _ShellySetupScreenState();
}

class _ShellySetupScreenState extends State<ShellySetupScreen> {
  var _step = _Step.find;
  var _busy = false;
  String? _host;
  ShellyInfo? _info;
  String? _password;

  /// The Wi-Fi status the password check already read.
  Object? _wifi;

  /// The writes, for the Shelly found: one per Shelly, so a reboot a
  /// write asked for is still owed on Try again.
  ShellySetup? _setup;

  void _found(String host, ShellyInfo info) => setState(() {
    final same = _setup?.host == host && _setup?.id == info.id;
    _host = host;
    _info = info;
    _password = null;
    _wifi = null;
    // The same Shelly again: its setup still going, and a reboot owed, kept.
    if (same) {
      _setup!.password = null;
    } else {
      _setup = ShellySetup(
        link: widget.link,
        host: host,
        id: info.id,
        onlineWait: widget.onlineWait,
      );
    }
    _step = info.authEn ? _Step.password : _Step.wifi;
  });

  void _signedIn(String password, Object? wifi) => setState(() {
    _password = password;
    _setup!.password = password;
    _wifi = wifi;
    _step = _Step.wifi;
  });

  /// After the Wi-Fi: a password first when the Shelly has none.
  void _wifiDone() => setState(
    () => _step = _password == null ? _Step.newPassword : _Step.join,
  );

  void _passwordSet(String password) => setState(() {
    _password = password;
    _step = _Step.join;
  });

  /// The password stopped working: asked for again.
  void _locked() => setState(() {
    _password = null;
    _setup!.password = null;
    _wifi = null;
    _step = _Step.password;
  });

  void _back() {
    if (_busy) return;
    switch (_step) {
      case _Step.find:
        Navigator.of(context).pop();
      case _Step.password:
        setState(() => _step = _Step.find);
      case _Step.wifi:
        setState(
          () => _step = _info!.authEn || _password != null
              ? _Step.password
              : _Step.find,
        );
      case _Step.newPassword:
      case _Step.join:
        setState(() => _step = _Step.wifi);
    }
  }

  void _onBusy(bool busy) {
    // A step whose wait outlived the screen (Back during the online wait).
    if (mounted) setState(() => _busy = busy);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final body = switch (_step) {
      _Step.find => _FindStep(
        link: widget.link,
        initial: _host,
        onBusy: _onBusy,
        onFound: _found,
      ),
      _Step.password => _PasswordStep(
        link: widget.link,
        host: _host!,
        realm: _info!.id,
        onBusy: _onBusy,
        onDone: _signedIn,
      ),
      _Step.wifi => _WifiStep(
        link: widget.link,
        host: _host!,
        realm: _info!.id,
        // A password set on it since Find.
        onLocked: _locked,
        password: _password,
        initial: _wifi,
        onBusy: _onBusy,
        onDone: _wifiDone,
      ),
      _Step.newPassword => _NewPasswordStep(
        setup: _setup!,
        home: widget.home,
        onBusy: _onBusy,
        onLocked: _locked,
        onDone: _passwordSet,
      ),
      _Step.join => _JoinStep(
        setup: _setup!,
        home: widget.home,
        onBusy: _onBusy,
        onLocked: _locked,
        onDone: () => Navigator.of(context).pop<ShellyGateFound>((
          host: _host!,
          info: _info!,
          password: _password,
        )),
      ),
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Spacer(),
                    TextButton(
                      onPressed: _busy ? null : _back,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: Text(l10n.gateSetupBack),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: KeyedSubtree(key: ValueKey(_step), child: body),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Find -----------------------------------------------------------------------

class _FindStep extends StatefulWidget {
  const _FindStep({
    required this.link,
    required this.initial,
    required this.onBusy,
    required this.onFound,
  });

  final ShellyLink link;
  final String? initial;
  final ValueChanged<bool> onBusy;
  final void Function(String host, ShellyInfo info) onFound;

  @override
  State<_FindStep> createState() => _FindStepState();
}

class _FindStepState extends State<_FindStep> {
  late final _address = TextEditingController(text: widget.initial);
  var _finding = false;
  ShellyRefusal? _refusal;
  // Text edits only: focus and cursor moves notify too.
  late var _seen = _address.text;

  @override
  void initState() {
    super.initState();
    _address.addListener(() {
      if (_address.text == _seen) return;
      _seen = _address.text;
      setState(() => _refusal = null);
    });
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final host = shellyHost(_address.text);
    if (_finding || host == null) return;
    setState(() => _finding = true);
    widget.onBusy(true);
    ShellyFind found;
    try {
      found = shellyFromInfo(await widget.link.info(host));
    } catch (_) {
      found = (info: null, refusal: ShellyRefusal.notShelly);
    }
    widget.onBusy(false);
    if (!mounted) return;
    setState(() {
      _finding = false;
      _refusal = found.refusal;
    });
    final info = found.info;
    if (info != null) widget.onFound(host, info);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final refusal = _refusal;
    return GateStepLayout(
      title: l10n.shellySetupFindTitle,
      action: GateMainButton(
        label: l10n.shellySetupFind,
        onPressed: !_finding && shellyHost(_address.text) != null
            ? _find
            : null,
      ),
      children: [
        TextField(
          controller: _address,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enabled: !_finding,
          style: Theme.of(context).textTheme.headlineSmall,
          decoration: InputDecoration(labelText: l10n.shellySetupAddress),
          onSubmitted: (_) => _find(),
        ),
        if (_finding) const LinearProgressIndicator(),
        if (refusal != null)
          GateStepStatus(switch (refusal) {
            ShellyRefusal.notShelly => l10n.shellySetupNotFound,
            ShellyRefusal.gen1 => l10n.shellySetupGen1,
            ShellyRefusal.model => l10n.shellySetupModel,
            ShellyRefusal.firmware => l10n.shellySetupFirmware,
          }),
      ],
    );
  }
}

// Password -------------------------------------------------------------------

class _PasswordStep extends StatefulWidget {
  const _PasswordStep({
    required this.link,
    required this.host,
    required this.realm,
    required this.onBusy,
    required this.onDone,
  });

  final ShellyLink link;
  final String host;

  /// The device id found: the digest realm.
  final String realm;
  final ValueChanged<bool> onBusy;

  /// The password worked; with the Wi-Fi status it was checked on.
  final void Function(String password, Object? wifi) onDone;

  @override
  State<_PasswordStep> createState() => _PasswordStepState();
}

class _PasswordStepState extends State<_PasswordStep> {
  final _password = TextEditingController();
  var _checking = false;
  String? _error;
  // Text edits only: focus and cursor moves notify too.
  var _seen = '';

  @override
  void initState() {
    super.initState();
    _password.addListener(() {
      if (_password.text == _seen) return;
      _seen = _password.text;
      setState(() => _error = null);
    });
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final password = _password.text;
    if (_checking || password.isEmpty) return;
    setState(() => _checking = true);
    widget.onBusy(true);
    Object? wifi;
    var ok = false;
    var wrong = false;
    try {
      // The Wi-Fi status needs the password: one read checks both.
      wifi = await widget.link.rpc(
        widget.host,
        'Wifi.GetStatus',
        password: password,
        realm: widget.realm,
      );
      ok = true;
    } on ShellyUnauthorized {
      wrong = true;
    } catch (_) {}
    widget.onBusy(false);
    if (!mounted) return;
    final l10n = context.l10n;
    setState(() {
      _checking = false;
      _error = ok
          ? null
          : wrong
          ? l10n.shellySetupWrongPassword
          : l10n.shellySetupNoAnswer;
    });
    if (ok) widget.onDone(password, wifi);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return GateStepLayout(
      title: l10n.shellySetupPasswordTitle,
      action: GateMainButton(
        label: l10n.gateSetupNext,
        onPressed: !_checking && _password.text.isNotEmpty ? _submit : null,
      ),
      children: [
        TextField(
          controller: _password,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          enabled: !_checking,
          style: Theme.of(context).textTheme.headlineSmall,
          decoration: InputDecoration(labelText: l10n.shellySetupPassword),
          onSubmitted: (_) => _submit(),
        ),
        if (_checking) const LinearProgressIndicator(),
        if (_error != null) GateStepStatus(_error!),
      ],
    );
  }
}

// Wi-Fi ----------------------------------------------------------------------

class _WifiStep extends StatefulWidget {
  const _WifiStep({
    required this.link,
    required this.host,
    required this.realm,
    required this.onLocked,
    required this.password,
    required this.initial,
    required this.onBusy,
    required this.onDone,
  });

  final ShellyLink link;
  final String host;
  final String realm;
  final String? password;
  final VoidCallback onLocked;

  /// Already read (by the password check): judged without asking again.
  final Object? initial;
  final ValueChanged<bool> onBusy;
  final VoidCallback onDone;

  @override
  State<_WifiStep> createState() => _WifiStepState();
}

class _WifiStepState extends State<_WifiStep> {
  var _checking = false;
  ShellyWifi? _wifi;

  /// No answer (or the password stopped working).
  var _noAnswer = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null) {
      _wifi = shellyWifi(initial);
    } else {
      // After the first frame: onBusy rebuilds the screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _check();
      });
    }
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _wifi = null;
      _noAnswer = false;
    });
    widget.onBusy(true);
    ShellyWifi? wifi;
    try {
      wifi = shellyWifi(
        await widget.link.rpc(
          widget.host,
          'Wifi.GetStatus',
          password: widget.password,
          realm: widget.realm,
        ),
      );
    } on ShellyUnauthorized {
      widget.onBusy(false);
      if (mounted) widget.onLocked();
      return;
    } catch (_) {}
    widget.onBusy(false);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _wifi = wifi;
      _noAnswer = wifi == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final wifi = _wifi;
    final good = wifi == ShellyWifi.good;
    return GateStepLayout(
      title: l10n.shellySetupWifiTitle,
      action: good
          ? GateMainButton(label: l10n.gateSetupNext, onPressed: widget.onDone)
          : GateMainButton(
              label: l10n.gateSetupCheckAgain,
              onPressed: _checking ? null : _check,
            ),
      children: [
        if (_checking) const LinearProgressIndicator(),
        if (wifi != null)
          GateStepStatus(switch (wifi) {
            ShellyWifi.good => l10n.shellySetupWifiGood,
            ShellyWifi.weak => l10n.shellySetupWifiWeak,
            ShellyWifi.notConnected => l10n.shellySetupWifiNotConnected,
          }, ok: good),
        if (_noAnswer) GateStepStatus(l10n.shellySetupNoAnswer),
      ],
    );
  }
}

/// What a [ShellySetupStop] says on screen.
String _stopText(BuildContext context, ShellySetupStop stop) {
  final l10n = context.l10n;
  return switch (stop) {
    ShellySetupStop.noAnswer => l10n.shellySetupNoAnswer,
    ShellySetupStop.locked => l10n.shellySetupWrongPassword,
    ShellySetupStop.scripts => l10n.shellySetupHasScripts,
    ShellySetupStop.schedules => l10n.shellySetupHasSchedules,
    ShellySetupStop.webhooks => l10n.shellySetupHasWebhooks,
    ShellySetupStop.password => l10n.shellySetupPasswordNotKept,
    ShellySetupStop.cloud => l10n.shellySetupCloudOn,
    ShellySetupStop.ble => l10n.shellySetupBluetoothOn,
    ShellySetupStop.matter => l10n.shellySetupMatterOn,
    ShellySetupStop.mqtt => l10n.shellySetupMqttNotKept,
    // Said by the gate setup's test step (noStick never runs here).
    ShellySetupStop.output => l10n.gateSetupTestShellySettings,
    ShellySetupStop.noBroker => l10n.shellySetupNoBroker,
    ShellySetupStop.offline => l10n.shellySetupOffline,
  };
}

// New password ---------------------------------------------------------------

/// The shortest password setup sets on a Shelly.
const shellyMinPassword = 8;

class _NewPasswordStep extends StatefulWidget {
  const _NewPasswordStep({
    required this.setup,
    required this.home,
    required this.onBusy,
    required this.onLocked,
    required this.onDone,
  });

  final ShellySetup setup;
  final ShellyHome home;
  final ValueChanged<bool> onBusy;
  final VoidCallback onLocked;
  final ValueChanged<String> onDone;

  @override
  State<_NewPasswordStep> createState() => _NewPasswordStepState();
}

class _NewPasswordStepState extends State<_NewPasswordStep> {
  final _password = TextEditingController();
  var _setting = false;
  ShellySetupStop? _stop;
  var _short = false;
  // Text edits only: focus and cursor moves notify too.
  var _seen = '';

  @override
  void initState() {
    super.initState();
    _password.addListener(() {
      if (_password.text == _seen) return;
      _seen = _password.text;
      setState(() {
        _stop = null;
        _short = false;
      });
    });
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final password = _password.text;
    if (_setting || password.isEmpty) return;
    if (password.length < shellyMinPassword) {
      setState(() => _short = true);
      return;
    }
    setState(() => _setting = true);
    widget.onBusy(true);
    // Nothing is written to a Shelly that will be refused.
    final stop =
        await widget.setup.refusal(widget.home) ??
        await widget.setup.setPassword(password);
    if (!mounted) return;
    widget.onBusy(false);
    if (stop == ShellySetupStop.locked) return widget.onLocked();
    setState(() {
      _setting = false;
      _stop = stop;
    });
    if (stop == null) widget.onDone(password);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final stop = _stop;
    return GateStepLayout(
      title: l10n.shellySetupNewPasswordTitle,
      action: GateMainButton(
        label: l10n.gateSetupNext,
        onPressed: !_setting && _password.text.isNotEmpty ? _submit : null,
      ),
      children: [
        TextField(
          controller: _password,
          // Shown while typed: it is chosen here, and needed again to set
          // the gate up later.
          autocorrect: false,
          enableSuggestions: false,
          enabled: !_setting,
          style: Theme.of(context).textTheme.headlineSmall,
          decoration: InputDecoration(labelText: l10n.shellySetupNewPassword),
          onSubmitted: (_) => _submit(),
        ),
        if (_setting) const LinearProgressIndicator(),
        if (_short)
          GateStepStatus(l10n.shellySetupPasswordShort(shellyMinPassword)),
        if (stop != null) GateStepStatus(_stopText(context, stop)),
      ],
    );
  }
}

// Broker ---------------------------------------------------------------------

/// Refusal check, Cloud, Bluetooth and Matter off, then the Home's broker:
/// runs on its own, Try again after a stop.
class _JoinStep extends StatefulWidget {
  const _JoinStep({
    required this.setup,
    required this.home,
    required this.onBusy,
    required this.onLocked,
    required this.onDone,
  });

  final ShellySetup setup;
  final ShellyHome home;
  final ValueChanged<bool> onBusy;
  final VoidCallback onLocked;
  final VoidCallback onDone;

  @override
  State<_JoinStep> createState() => _JoinStepState();
}

class _JoinStepState extends State<_JoinStep> {
  var _running = false;
  ShellySetupStop? _stop;

  @override
  void initState() {
    super.initState();
    // After the first frame: onBusy rebuilds the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run();
    });
  }

  Future<void> _run() async {
    if (_running) return;
    setState(() {
      _running = true;
      _stop = null;
    });
    widget.onBusy(true);
    final stop = await widget.setup.setUp(
      widget.home,
      // Only the wait is left: Back works again.
      onWaiting: () {
        if (mounted) widget.onBusy(false);
      },
    );
    if (!mounted) return;
    widget.onBusy(false);
    if (stop == ShellySetupStop.locked) return widget.onLocked();
    setState(() {
      _running = false;
      _stop = stop;
    });
    if (stop == null) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final stop = _stop;
    return GateStepLayout(
      title: l10n.shellySetupJoinTitle,
      action: stop == null
          ? null
          : GateMainButton(
              label: l10n.retry,
              onPressed: _running ? null : _run,
            ),
      children: [
        if (_running) const LinearProgressIndicator(),
        if (stop != null) GateStepStatus(_stopText(context, stop)),
      ],
    );
  }
}
