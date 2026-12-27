import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/l10n/l10n_ext.dart';
import '../device_profile.dart';
import '../z2m_bridge.dart';

/// What the user set in a [DeviceNamesDialog]: the device's name as typed
/// (trimmed; empty or unchanged means "leave it"), and the switch names
/// that changed, by property (null: cleared).
typedef DeviceNamesResult = ({
  String deviceName,
  Map<String, String?> changedNames,
});

/// A switch a [DeviceNamesDialog] offers a name field for.
typedef NamedSwitch = ({String property, String number, String? name});

/// The switches of [profile] that can be named, with their names from
/// [names]: those with a number, on a device with two or more of them.
List<NamedSwitch> namedSwitchesOf(
  DeviceProfile profile,
  Map<String, String>? names,
) {
  final all = [
    for (final (i, f) in profile.switches.indexed)
      if (profile.switchNumber(i) case final number?)
        (property: f.property, number: number, name: names?[f.property]),
  ];
  return all.length < 2 ? const [] : all;
}

/// The device's name and, with [switches], a name for each of them, in one
/// dialog with one button. Without [switches] it is the plain rename
/// dialog.
///
/// [staleKeys] are stored names of switches the device no longer has: they
/// are cleared along with a change, never alone.
class DeviceNamesDialog extends StatefulWidget {
  const DeviceNamesDialog({
    super.key,
    required this.deviceName,
    this.switches = const [],
    this.staleKeys = const [],
  });

  final String deviceName;
  final List<NamedSwitch> switches;
  final List<String> staleKeys;

  @override
  State<DeviceNamesDialog> createState() => _DeviceNamesDialogState();
}

class _DeviceNamesDialogState extends State<DeviceNamesDialog> {
  late final _device = TextEditingController(text: widget.deviceName);
  late final _switches = [
    for (final s in widget.switches) TextEditingController(text: s.name ?? ''),
  ];

  @override
  void dispose() {
    _device.dispose();
    for (final c in _switches) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final changed = <String, String?>{};
    for (final (i, s) in widget.switches.indexed) {
      final typed = cutSwitchName(_switches[i].text);
      // Its own number is no name.
      final name = typed.isEmpty || typed == s.number ? null : typed;
      if (name != s.name) changed[s.property] = name;
    }
    if (changed.isNotEmpty) {
      for (final key in widget.staleKeys) {
        changed[key] = null;
      }
    }
    Navigator.pop<DeviceNamesResult>(context, (
      deviceName: _device.text.trim(),
      changedNames: changed,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    final named = widget.switches.isNotEmpty;
    return AlertDialog(
      title: Text(named ? l10n.deviceNamesTitle : l10n.deviceRenameTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('device-name'),
            controller: _device,
            autofocus: true,
            textInputAction: named
                ? TextInputAction.next
                : TextInputAction.done,
            decoration: named
                // Among fields labelled 1, 2, 3 this one says what it is.
                ? InputDecoration(
                    labelText: l10n.connName,
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                  )
                : InputDecoration(helperText: l10n.deviceRenameHint),
            onSubmitted: named ? null : (_) => _save(),
          ),
          for (final (i, s) in widget.switches.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextField(
                key: ValueKey('switch-name-${s.property}'),
                controller: _switches[i],
                textInputAction: i == widget.switches.length - 1
                    ? TextInputAction.done
                    : TextInputAction.next,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(switchNameMaxLength),
                ],
                decoration: InputDecoration(
                  labelText: s.number,
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
                onSubmitted: i == widget.switches.length - 1
                    ? (_) => _save()
                    : null,
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(named ? material.saveButtonLabel : l10n.deviceRename),
        ),
      ],
    );
  }
}
