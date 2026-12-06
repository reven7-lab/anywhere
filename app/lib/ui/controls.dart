import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/anywhere_theme.dart';
import 'motion.dart';
import '../l10n/l10n.dart';

/// Shared responsive horizontal gutter matching compact (<720dp) vs expanded (>=720dp) layouts.
double instrumentGutter(BuildContext context) {
  return MediaQuery.sizeOf(context).width >= 720 ? 20 : 16;
}

/// Interactive icon control enforcing a minimum 48x48dp hit target with tactile
/// haptics and flat matte styling.
class InstrumentIconButton extends StatelessWidget {
  const InstrumentIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.iconSize = 20,
    this.visualSize = 36,
    this.active = false,
    this.accentColor,
    this.iconColor,
    this.filled = false,
    this.fillColor,
    this.circular = true,
    this.badgeDotColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double iconSize;
  final double visualSize;
  final bool active;
  final Color? accentColor;
  final Color? iconColor;
  final bool filled;
  final Color? fillColor;
  final bool circular;
  final Color? badgeDotColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final enabled = onPressed != null;
    final radius = BorderRadius.circular(circular ? 999 : 12);
    final bgColor = filled
        ? (fillColor ?? tokens.bgSurface)
        : (active ? tokens.navIndicator : Colors.transparent);
    final fgColor = !enabled
        ? tokens.fgMuted.withValues(alpha: 0.5)
        : (active
              ? (accentColor ?? tokens.fgPrimary)
              : (iconColor ?? tokens.fgPrimary));

    return Semantics(
      button: true,
      enabled: enabled,
      selected: active,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled
                ? () {
                    HapticFeedback.selectionClick();
                    onPressed?.call();
                  }
                : null,
            borderRadius: radius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Center(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    AnimatedContainer(
                      duration: Motion.of(context).micro,
                      curve: Motion.change,
                      width: visualSize,
                      height: visualSize,
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: radius,
                      ),
                      child: Center(
                        child: Icon(
                          icon,
                          size: iconSize,
                          color: fgColor,
                          semanticLabel: '',
                        ),
                      ),
                    ),
                    if (badgeDotColor != null)
                      Positioned(
                        top: 2,
                        right: 2,
                        child: ExcludeSemantics(
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: badgeDotColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: tokens.bgCanvas,
                                width: 1.5,
                              ),
                            ),
                          ),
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

/// Segment descriptor for [InstrumentSegmentedControl].
class InstrumentSegment<T> {
  const InstrumentSegment({
    required this.value,
    required this.label,
    this.icon,
    this.key,
    this.semanticsLabel,
    this.flex = 1,
  });

  final T value;
  final String label;
  final IconData? icon;
  final Key? key;
  final String? semanticsLabel;
  final int flex;
}

/// Flat matte segmented control enforcing `>=48dp` hit height and zero clipping across 4 tabs.
class InstrumentSegmentedControl<T> extends StatelessWidget {
  const InstrumentSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.compact = false,
  });

  final List<InstrumentSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final animDuration = Motion.of(context).micro;
    final trackColor = tokens.bgSurface;
    final thumbColor = tokens.bgSurfaceHover;

    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(12),
        border: tokens.isLight
            ? Border.all(color: tokens.borderHairline)
            : null,
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        children: segments.map((seg) {
          final isSelected = seg.value == selected;
          final fg = isSelected ? tokens.fgPrimary : tokens.fgMuted;

          return Expanded(
            flex: seg.flex,
            child: Semantics(
              button: true,
              selected: isSelected,
              label: seg.semanticsLabel ?? seg.label,
              child: Material(
                key: seg.key,
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    if (!isSelected) {
                      HapticFeedback.selectionClick();
                    }
                    onChanged(seg.value);
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: animDuration,
                    curve: Curves.easeOutCubic,
                    constraints: const BoxConstraints(minHeight: 48),
                    decoration: BoxDecoration(
                      color: isSelected ? thumbColor : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 6 : 10,
                          vertical: compact ? 6 : 8,
                        ),
                        child: compact
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  if (seg.icon != null) ...<Widget>[
                                    ExcludeSemantics(
                                      child: Icon(
                                        seg.icon,
                                        size: 15,
                                        color: isSelected
                                            ? tokens.fgPrimary
                                            : tokens.fgMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                  ],
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      seg.label,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: AnywhereTypography.cardPrimary(
                                        tokens,
                                      ).copyWith(
                                        fontSize: 12,
                                        fontWeight: isSelected
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                        color: fg,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  if (seg.icon != null) ...<Widget>[
                                    ExcludeSemantics(
                                      child: Icon(
                                        seg.icon,
                                        size: 15,
                                        color: isSelected
                                            ? tokens.fgPrimary
                                            : tokens.fgMuted,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Flexible(
                                    child: Text(
                                      seg.label,
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.ellipsis,
                                      style: AnywhereTypography.cardPrimary(
                                        tokens,
                                      ).copyWith(
                                        fontSize: 13,
                                        fontWeight: isSelected
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                        color: fg,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(growable: false),
      ),
    );
  }
}

/// Uppercase mono group label (`11 w600 +0.8 fgMuted`).
class InstrumentSectionHeader extends StatelessWidget {
  const InstrumentSectionHeader(
    this.label, {
    super.key,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(4, 24, 4, 8),
    this.color,
  });

  final String label;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Padding(
      padding: padding,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                label.toUpperCase(),
                style: AnywhereTypography.sectionKicker(
                  tokens,
                ).copyWith(color: color),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Monochrome line icon for Settings rows and compact sheet tiles.
class SettingsBadgeIcon extends StatelessWidget {
  const SettingsBadgeIcon({
    super.key,
    required this.icon,
    this.iconColor,
    this.size = 24,
    this.iconSize = 19,
  });

  final IconData icon;
  final Color? iconColor;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: Center(
          child: Icon(
            icon,
            size: iconSize,
            color: iconColor ?? tokens.fgSecondary,
          ),
        ),
      ),
    );
  }
}

/// Native grouped settings row with `>=48dp` hit height, optional leading badge/dot,
/// label, muted current value, and subtle trailing chevron or custom control.
class HerdrSettingsRow extends StatelessWidget {
  const HerdrSettingsRow({
    super.key,
    this.leading,
    required this.label,
    this.subtitle,
    this.labelColor,
    this.value,
    this.trailing,
    this.showChevron = true,
    this.onTap,
  });

  final Widget? leading;
  final String label;
  final String? subtitle;
  final Color? labelColor;
  final String? value;
  final Widget? trailing;
  final bool showChevron;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final rowContent = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: <Widget>[
            if (leading != null) ...<Widget>[
              leading!,
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AnywhereTypography.cardPrimary(
                      tokens,
                    ).copyWith(color: labelColor ?? tokens.fgPrimary),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AnywhereTypography.caption(tokens),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...<Widget>[
              const SizedBox(width: 8),
              trailing!,
            ] else ...<Widget>[
              if (value != null && value!.isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                Flexible(
                  flex: 0,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                      value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AnywhereTypography.microMeta(tokens).copyWith(
                        fontSize: 12.5,
                        color: tokens.fgSecondary,
                      ),
                    ),
                  ),
                ),
              ],
              if (showChevron) ...<Widget>[
                const SizedBox(width: 4),
                ExcludeSemantics(
                  child: Icon(
                    LucideIcons300.chevronRight,
                    size: 16,
                    color: tokens.fgMuted,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );

    if (onTap == null) return rowContent;
    return InkWell(
      onTap: onTap,
      child: rowContent,
    );
  }
}

/// Compact capsule status pill with tabular numbers and single-line nowrap discipline.
class InstrumentBadge extends StatelessWidget {
  const InstrumentBadge({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    this.borderColor,
    this.icon,
    this.dotColor,
  });

  final String label;
  final Color foreground;
  final Color background;
  final Color? borderColor;
  final IconData? icon;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (dotColor != null) ...<Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ] else if (icon != null) ...<Widget>[
            ExcludeSemantics(child: Icon(icon, size: 12, color: foreground)),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AnywhereTypography.defaultMonoFontFamily,
                fontFamilyFallback: AnywhereTypography.monoFontFallback,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: foreground,
                fontFeatures: AnywhereTypography.tabular,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact `Demo ×` pill shown beside a screen title while demo data is
/// loaded; tapping it leaves demo mode. Keeps a 48dp hit target.
class DemoModeChip extends StatelessWidget {
  const DemoModeChip({super.key, required this.onExit});

  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Semantics(
      button: true,
      label: context.l10n.uiExitDemo,
      child: Tooltip(
        message: context.l10n.uiExitDemo,
        child: InkWell(
          key: const Key('demo-mode-chip'),
          onTap: () {
            HapticFeedback.selectionClick();
            onExit();
          },
          borderRadius: BorderRadius.circular(999),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: ExcludeSemantics(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(9, 4, 7, 4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: tokens.borderTopHighlight),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        context.l10n.uiDemo.toUpperCase(),
                        style: AnywhereTypography.sectionKicker(
                          tokens,
                        ).copyWith(color: tokens.fgSecondary),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        LucideIcons300.x,
                        size: 13,
                        color: tokens.fgSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quiet flat matte callout banner for warnings, errors, or confirmations.
class InstrumentCallout extends StatelessWidget {
  const InstrumentCallout({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    required this.accentColor,
    this.trailing,
    this.onDismiss,
  });

  final IconData icon;
  final String title;
  final String? body;
  final Color accentColor;
  final Widget? trailing;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final effectiveTrailing = trailing ??
        (onDismiss != null
            ? InstrumentIconButton(
                icon: LucideIcons300.x,
                tooltip: context.l10n.commonClose,
                iconSize: 16,
                iconColor: tokens.fgMuted,
                onPressed: onDismiss,
              )
            : null);

    return Container(
      padding: EdgeInsets.fromLTRB(
        12,
        effectiveTrailing != null ? 4 : 11,
        effectiveTrailing != null ? 4 : 12,
        effectiveTrailing != null ? 4 : 11,
      ),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: accentColor, width: 2)),
      ),
      child: Row(
        crossAxisAlignment: effectiveTrailing != null && (body == null || body!.isEmpty)
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.only(
              top: effectiveTrailing != null
                  ? ((body == null || body!.isEmpty) ? 0 : 8)
                  : 1,
            ),
            child: ExcludeSemantics(
              child: Icon(icon, size: 16, color: accentColor),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: effectiveTrailing != null ? 7 : 0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    style: AnywhereTypography.cardPrimary(
                      tokens,
                    ).copyWith(fontSize: 14, color: tokens.fgPrimary),
                  ),
                  if (body != null && body!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      body!,
                      style: AnywhereTypography.cardSecondary(tokens),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (effectiveTrailing != null) ...<Widget>[
            const SizedBox(width: 4),
            effectiveTrailing,
          ],
        ],
      ),
    );
  }
}

/// Filled input with its label always visible above the value.
InputDecoration instrumentInputDecoration(
  AnywhereTokens tokens, {
  String? labelText,
  String? hintText,
  String? helperText,
  Widget? prefixIcon,
  Widget? suffixIcon,
  bool capsule = false,
  Color? fillColor,
}) {
  final radius = BorderRadius.circular(capsule ? 999 : 12);
  OutlineInputBorder edge(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    helperText: helperText,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    labelStyle: AnywhereTypography.cardSecondary(
      tokens,
    ).copyWith(color: tokens.fgSecondary),
    floatingLabelStyle: AnywhereTypography.cardSecondary(
      tokens,
    ).copyWith(color: tokens.fgSecondary, fontWeight: FontWeight.w500),
    hintStyle: AnywhereTypography.cardSecondary(
      tokens,
    ).copyWith(color: tokens.fgMuted),
    helperStyle: AnywhereTypography.caption(tokens),
    helperMaxLines: 3,
    errorMaxLines: 3,
    filled: true,
    fillColor: fillColor ?? tokens.bgSurface,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    contentPadding: EdgeInsets.fromLTRB(capsule ? 16 : 14, 14, 14, 14),
    border: edge(tokens.borderHairline),
    enabledBorder: edge(tokens.borderHairline),
    focusedBorder: edge(tokens.fgPrimary, 1.25),
    errorBorder: edge(tokens.signalDanger),
    focusedErrorBorder: edge(tokens.signalDanger, 1.25),
  );
}

/// Primary action: solid ink block (inverted against the canvas).
ButtonStyle instrumentPrimaryButtonStyle(
  BuildContext context, {
  Color? accent,
  Size minimumSize = const Size(48, 48),
}) {
  final tokens = AnywhereTokens.of(context);
  final bg = accent ?? tokens.accentButton;
  return FilledButton.styleFrom(
    minimumSize: minimumSize,
    elevation: 0,
    backgroundColor: bg,
    foregroundColor: accent == null ? tokens.onAccent : tokens.bgCanvas,
    disabledBackgroundColor: tokens.bgSurfaceHover,
    disabledForegroundColor: tokens.fgMuted,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: AnywhereTypography.cardPrimary(
      tokens,
    ).copyWith(fontSize: 15, fontWeight: FontWeight.w600),
  );
}

/// Secondary action: quiet surface fill, no outline.
ButtonStyle instrumentSecondaryButtonStyle(
  BuildContext context, {
  Color? foreground,
  Color? borderColor,
  Size minimumSize = const Size(48, 48),
}) {
  final tokens = AnywhereTokens.of(context);
  return OutlinedButton.styleFrom(
    minimumSize: minimumSize,
    elevation: 0,
    backgroundColor: tokens.bgSurface,
    foregroundColor: foreground ?? tokens.fgPrimary,
    side: BorderSide(color: borderColor ?? Colors.transparent),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: AnywhereTypography.cardPrimary(
      tokens,
    ).copyWith(fontSize: 14.5, fontWeight: FontWeight.w500),
  );
}

/// Destructive action in the danger signal colour.
ButtonStyle instrumentDangerButtonStyle(
  BuildContext context, {
  Size minimumSize = const Size(48, 48),
}) {
  final tokens = AnywhereTokens.of(context);
  return FilledButton.styleFrom(
    minimumSize: minimumSize,
    elevation: 0,
    backgroundColor: tokens.signalDanger,
    foregroundColor: tokens.onAccent,
    disabledBackgroundColor: tokens.bgSurfaceHover,
    disabledForegroundColor: tokens.fgMuted,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: AnywhereTypography.cardPrimary(
      tokens,
    ).copyWith(fontSize: 15, fontWeight: FontWeight.w600),
  );
}

/// Builds a single-ink popup menu item with a decorative leading icon.
PopupMenuItem<T> herdrPopupMenuItem<T>(
  AnywhereTokens tokens, {
  required T value,
  required IconData icon,
  required String label,
}) {
  return PopupMenuItem<T>(
    value: value,
    child: Row(
      children: <Widget>[
        ExcludeSemantics(
          child: Icon(icon, size: 16, color: tokens.fgSecondary),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            style: AnywhereTypography.cardSecondary(tokens).copyWith(
              color: tokens.fgPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}

/// 48x48dp vertical-ellipsis overflow menu styled by `ThemeData.popupMenuTheme`.
class HerdrOverflowMenuButton<T> extends StatelessWidget {
  const HerdrOverflowMenuButton({
    super.key,
    required this.tooltip,
    required this.itemBuilder,
    required this.onSelected,
    this.iconColor,
  });

  final String tooltip;
  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T> onSelected;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return PopupMenuButton<T>(
      tooltip: tooltip,
      onSelected: onSelected,
      itemBuilder: itemBuilder,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Center(
          child: Icon(
            LucideIcons300.ellipsisVertical,
            size: 20,
            color: iconColor ?? tokens.fgSecondary,
          ),
        ),
      ),
    );
  }
}
