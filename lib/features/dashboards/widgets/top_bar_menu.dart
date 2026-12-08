import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/l10n/l10n_ext.dart';
import '../../../core/theme/signal_colors.dart';
import '../../../core/theme/signal_icons.dart';
import '../../../core/theme/tokens.dart';

/// One row of a [TopBarMenuButton]'s menu: a label and a trailing icon.
class TopBarMenuRow<T> {
  const TopBarMenuRow({
    required this.value,
    required this.label,
    required this.icon,
    this.key,
  });

  final T value;
  final String label;
  final IconData icon;
  final Key? key;
}

/// A top-bar button that opens a card of [rows] under the bar, at the end
/// side of the screen, over a scrim (add-menu-device-pages.md §1–2). While
/// it is open the button shows × above the scrim; a tap outside, × or Back
/// closes it. [onSelected] gets the row tapped.
class TopBarMenuButton<T> extends StatelessWidget {
  const TopBarMenuButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.rows,
    required this.onSelected,
    this.amber = false,
    this.menuKey,
  });

  final IconData icon;

  /// The button's tooltip, and the open menu's name for screen readers.
  final String tooltip;
  final List<TopBarMenuRow<T>> rows;
  final ValueChanged<T> onSelected;

  /// The ⊕ look: an amber circle (primaryContainer is amber in both themes).
  final bool amber;

  /// The open card's key, for tests.
  final Key? menuKey;

  Widget _button(
    BuildContext context,
    IconData icon,
    VoidCallback onPressed, {
    required bool open,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final tip = open ? context.l10n.topBarCloseMenu : tooltip;
    if (amber) {
      return IconButton.filled(
        tooltip: tip,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(44),
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
        ),
        icon: SignalIcon(icon),
        onPressed: onPressed,
      );
    }
    return IconButton(
      tooltip: tip,
      style: open
          ? IconButton.styleFrom(
              backgroundColor: SignalColors.of(context).raised,
            )
          : null,
      icon: SignalIcon(icon),
      onPressed: onPressed,
    );
  }

  Future<void> _open(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    final value = await navigator.push(
      _TopBarMenuRoute<T>(
        anchor: anchor,
        screen: MediaQuery.sizeOf(context),
        rows: rows,
        label: tooltip,
        menuKey: menuKey,
        closeButton: (routeContext) => _button(
          routeContext,
          Symbols.close,
          () => Navigator.of(routeContext).pop(),
          open: true,
        ),
        barrierLabel: MaterialLocalizations.of(
          context,
        ).modalBarrierDismissLabel,
        themes: InheritedTheme.capture(from: context, to: navigator.context),
      ),
    );
    if (value != null && context.mounted) onSelected(value);
  }

  @override
  Widget build(BuildContext context) =>
      Builder(builder: (c) => _button(c, icon, () => _open(c), open: false));
}

class _TopBarMenuRoute<T> extends PopupRoute<T> {
  _TopBarMenuRoute({
    required this.anchor,
    required this.screen,
    required this.rows,
    required this.label,
    required this.closeButton,
    required this.barrierLabel,
    required this.themes,
    this.menuKey,
  });

  /// Where the button that opened it is, in global coordinates.
  final Rect anchor;

  /// The screen's size when it opened: a rotation closes the menu, which
  /// would point at where the button was.
  final Size screen;
  final List<TopBarMenuRow<T>> rows;

  /// The menu's name, as Flutter's popup menus name theirs.
  final String label;
  final WidgetBuilder closeButton;
  final CapturedThemes themes;
  final Key? menuKey;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => Colors.black.withValues(alpha: 0.6);

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 150);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  );

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => themes.wrap(
    Builder(
      builder: (context) {
        final size = MediaQuery.sizeOf(context);
        if (size != screen) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (isCurrent) navigator?.pop();
          });
        }
        final scheme = Theme.of(context).colorScheme;
        final signal = SignalColors.of(context);
        final top = anchor.bottom;
        final bottom = MediaQuery.paddingOf(context).bottom + 12;
        return Stack(
          children: [
            PositionedDirectional(
              top: top,
              end: 12,
              width: math.min(264, size.width - 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: math.max(0, size.height - top - bottom),
                ),
                child: Semantics(
                  scopesRoute: true,
                  namesRoute: true,
                  explicitChildNodes: true,
                  label: label,
                  child: Material(
                    key: menuKey,
                    color: signal.raised,
                    elevation: 8,
                    shadowColor: Colors.black,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(SignalRadii.button),
                      side: BorderSide(color: scheme.outlineVariant),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (i, row) in rows.indexed) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: scheme.outlineVariant,
                              ),
                            ListTile(
                              key: row.key,
                              minTileHeight: 60,
                              contentPadding: const EdgeInsetsDirectional.only(
                                start: 20,
                                end: 16,
                              ),
                              title: Text(
                                row.label,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              trailing: Icon(
                                row.icon,
                                color: scheme.onSurfaceVariant,
                              ),
                              onTap: () => Navigator.of(context).pop(row.value),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // The button that opened it, as ×, above the scrim.
            Positioned.fromRect(rect: anchor, child: closeButton(context)),
          ],
        );
      },
    ),
  );
}
