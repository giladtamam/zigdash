/// The pieces every gate setup step is built from (the Zigbee relay's and
/// the Shelly's), so both look the same.
library;

import 'package:flutter/material.dart';

import '../../core/theme/signal_colors.dart';
import '../../core/theme/tokens.dart';

/// The title, one line under it, the step's content, and its main button
/// at the bottom.
class GateStepLayout extends StatelessWidget {
  const GateStepLayout({
    super.key,
    required this.title,
    this.body,
    required this.children,
    this.action,
  });

  final String title;
  final String? body;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (body != null) ...[
                const SizedBox(height: 12),
                Text(
                  body!,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              ...children,
            ],
          ),
        ),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    );
  }
}

/// The amber 56 px main button of a step.
class GateMainButton extends StatelessWidget {
  const GateMainButton({super.key, required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final roles = SignalColors.of(context);
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(SignalRadii.button)),
        ),
        backgroundColor: roles.active,
        foregroundColor: roles.onActive,
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}

/// A one-line result under an action: healthy or attention.
class GateStepStatus extends StatelessWidget {
  const GateStepStatus(this.text, {super.key, this.ok = false});

  final String text;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final roles = SignalColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: ok ? roles.onHealthy : roles.onAttention,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
