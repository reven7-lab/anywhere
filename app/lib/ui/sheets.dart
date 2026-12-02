import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/anywhere_theme.dart';
import 'controls.dart';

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
    this.closeTooltip = 'Close',
    this.showHeaderDivider = true,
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
  final String closeTooltip;
  final bool showHeaderDivider;
  final Widget child;
  final Widget? bottomBar;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final padding = MediaQuery.paddingOf(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final gutter = instrumentGutter(context);
    const sheetRadius = BorderRadius.vertical(top: Radius.circular(24));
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
            border: Border(
              top: BorderSide(color: tokens.borderTopHighlight, width: 1),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.fgMuted.withValues(alpha: 0.42),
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
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: tokens.signalDone.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: tokens.signalDone.withValues(
                                  alpha: 0.24,
                                ),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              leadingIcon,
                              size: 16,
                              color: tokens.signalDone,
                            ),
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
                                style: AnywhereTypography.cardPrimary(
                                  tokens,
                                ).copyWith(fontSize: 16, letterSpacing: -0.15),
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
                          tooltip: closeTooltip,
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
              SizedBox(
                height: viewInsets.bottom > 0
                    ? viewInsets.bottom
                    : padding.bottom,
              ),
            ],
          ),
        ),
      ),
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
                ExcludeSemantics(child: Icon(icon, size: 18, color: color)),
                const SizedBox(width: 12),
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
      backgroundColor: tokens.bgSurface,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(tokens),
      title: Text(
        widget.title,
        style: AnywhereTypography.cardPrimary(tokens),
      ),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: instrumentInputDecoration(tokens, labelText: widget.label),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: instrumentPrimaryButtonStyle(context),
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
