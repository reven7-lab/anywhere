import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/anywhere_theme.dart';
import 'controls.dart';
import 'motion.dart';
import '../l10n/l10n.dart';

/// Opens a matte modal bottom sheet framed with [HerdrSheetFrame].
Future<T?> showHerdrSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    sheetAnimationStyle: Motion.of(context).sheet,
    builder: builder,
  );
}

/// Matte modal bottom sheet frame respecting safe areas and keyboard insets,
/// with zero blur filter, zero specular gradient, and zero drop shadow.
class HerdrSheetFrame extends StatelessWidget {
  const HerdrSheetFrame({
    super.key,
    this.title,
    this.subtitle,
    this.leadingIcon,
    this.leading,
    this.actions = const <Widget>[],
    this.showCloseButton = true,
    this.closeTooltip,
    this.showHeaderDivider = false,
    required this.child,
    this.bottomBar,
    this.maxHeightFactor = 0.9,
  });

  final String? title;
  final String? subtitle;
  final IconData? leadingIcon;
  final Widget? leading;
  final List<Widget> actions;
  final bool showCloseButton;
  /// Defaults to the localized Close label.
  final String? closeTooltip;
  final bool showHeaderDivider;
  final Widget child;
  final Widget? bottomBar;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final gutter = instrumentGutter(context);
    const sheetRadius = BorderRadius.vertical(top: Radius.circular(20));
    final hasHeader =
        (title != null && title!.isNotEmpty) || leading != null;

    return ClipRRect(
      borderRadius: sheetRadius,
      child: Material(
        color: tokens.bgSidebar,
        child: Container(
          constraints: BoxConstraints(
            maxHeight:
                (screenHeight * maxHeightFactor).clamp(320.0, screenHeight),
          ),
          decoration: BoxDecoration(
            color: tokens.bgSidebar,
            borderRadius: sheetRadius,
            border: Border(top: BorderSide(color: tokens.borderHairline)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.borderTopHighlight,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              if (hasHeader) ...<Widget>[
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    gutter,
                    10,
                    showCloseButton ? gutter - 8 : gutter,
                    10,
                  ),
                  child: Row(
                    children: <Widget>[
                      if (leading != null) ...<Widget>[
                        leading!,
                        const SizedBox(width: 10),
                      ] else if (leadingIcon != null) ...<Widget>[
                        ExcludeSemantics(
                          child: Icon(
                            leadingIcon,
                            size: 20,
                            color: tokens.fgSecondary,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (title != null && title!.isNotEmpty)
                              Text(
                                title!,
                                style: AnywhereTypography.title(tokens),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            if (subtitle != null && subtitle!.isNotEmpty)
                              Text(
                                subtitle!,
                                style: AnywhereTypography.microMeta(tokens),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      ...actions,
                      if (showCloseButton)
                        InstrumentIconButton(
                          icon: LucideIcons300.x,
                          tooltip: closeTooltip ?? context.l10n.commonClose,
                          iconSize: 18,
                          iconColor: tokens.fgSecondary,
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                    ],
                  ),
                ),
                if (showHeaderDivider)
                  Divider(height: 1, color: tokens.borderHairline),
              ],
              Flexible(child: child),
              if (bottomBar != null)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.bgSidebar,
                    border: Border(
                      top: BorderSide(color: tokens.borderHairline, width: 1),
                    ),
                  ),
                  child: bottomBar!,
                ),
              const KeyboardInsetSpacer(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom clearance equal to `max(viewInsets.bottom, padding.bottom, viewPadding.bottom)`.
///
/// Isolates `MediaQuery` inset/padding subscriptions to a single leaf
/// `SizedBox` so per-frame IME animations never rebuild enclosing screens or
/// sheets. Including `viewPadding.bottom` prevents a downward dip while Android
/// shrinks `padding.bottom` (`viewPadding.bottom - viewInsets.bottom`) as the
/// keyboard crosses the navigation bar height.
class KeyboardInsetSpacer extends StatelessWidget {
  const KeyboardInsetSpacer({super.key});

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    final bottomViewPadding = MediaQuery.viewPaddingOf(context).bottom;
    return SizedBox(
      height: math.max(inset, math.max(bottomPadding, bottomViewPadding)),
    );
  }
}

/// Interactive action row for modal bottom sheets with `>=48dp` hit height.
class HerdrActionTile extends StatelessWidget {
  const HerdrActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.accentColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final color = accentColor ?? tokens.fgPrimary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              children: <Widget>[
                ExcludeSemantics(
                  child: Icon(
                    icon,
                    size: 20,
                    color: accentColor ?? tokens.fgSecondary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: AnywhereTypography.cardPrimary(tokens).copyWith(
                      color: color,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared matte rename dialog for Spaces, Tabs, and Panes.
class HerdrRenameDialog extends StatefulWidget {
  const HerdrRenameDialog({
    super.key,
    required this.title,
    required this.label,
    required this.initialName,
  });

  final String title;
  final String label;
  final String initialName;

  @override
  State<HerdrRenameDialog> createState() => _HerdrRenameDialogState();
}

class _HerdrRenameDialogState extends State<HerdrRenameDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return AlertDialog(
      title: Text(widget.title, style: AnywhereTypography.title(tokens)),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: instrumentInputDecoration(tokens, labelText: widget.label),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.commonCancel),
        ),
        FilledButton(
          style: instrumentPrimaryButtonStyle(context),
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          child: Text(context.l10n.commonSave),
        ),
      ],
    );
  }
}

/// Shows a Signal-styled confirmation dialog, returning `true` when confirmed.
Future<bool> showHerdrConfirmDialog({
  required BuildContext context,
  required String title,
  required String body,
  String? confirmLabel,
  String? cancelLabel,
  bool danger = true,
}) async {
  final tokens = AnywhereTokens.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogCtx) => AlertDialog(
      title: Text(title, style: AnywhereTypography.title(tokens)),
      content: Text(body, style: AnywhereTypography.cardSecondary(tokens)),
      actions: <Widget>[
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(dialogCtx).pop(false),
          child: Text(cancelLabel ?? dialogCtx.l10n.commonCancel),
        ),
        FilledButton(
          style: danger
              ? instrumentDangerButtonStyle(dialogCtx)
              : instrumentPrimaryButtonStyle(dialogCtx),
          onPressed: () => Navigator.of(dialogCtx).pop(true),
          child: Text(confirmLabel ?? dialogCtx.l10n.commonDelete),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Shows [HerdrRenameDialog] and returns the trimmed non-empty name, or `null`.
Future<String?> showHerdrRenameDialog({
  required BuildContext context,
  required String title,
  required String label,
  required String initialName,
}) async {
  final updated = await showDialog<String>(
    context: context,
    builder: (_) => HerdrRenameDialog(
      title: title,
      label: label,
      initialName: initialName,
    ),
  );
  final trimmed = updated?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}

/// Displays a floating SnackBar when [context] is mounted inside a [Scaffold].
void showHerdrSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
  Duration duration = const Duration(seconds: 3),
}) {
  if (!context.mounted || Scaffold.maybeOf(context) == null) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final tokens = AnywhereTokens.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: duration,
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? tokens.bgSurfaceRaised : null,
        content: isError
            ? Text(
                message,
                style: AnywhereTypography.microMeta(tokens).copyWith(
                  color: tokens.signalDanger,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              )
            : Text(message),
      ),
    );
}
