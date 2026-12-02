import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/anywhere_theme.dart';

/// Shared timing tokens for quiet, tactile motion.
abstract final class AnywhereMotion {
  static const Duration press = Duration(milliseconds: 100);
  static const Duration fluent = Duration(milliseconds: 160);
  static const Duration exit = Duration(milliseconds: 180);
  static const Duration banner = Duration(milliseconds: 220);
  static const Duration enter = Duration(milliseconds: 240);
  static const Curve enterCurve = Curves.easeOutCubic;
  static const Curve exitCurve = Curves.easeInCubic;

  static Duration resolve(BuildContext context, Duration normal) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;
  }
}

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
    final isLight = Theme.of(context).brightness == Brightness.light;
    final enabled = onPressed != null;
    final radius = BorderRadius.circular(circular ? 999 : 10);
    final resolvedAccent = accentColor ?? tokens.signalDone;
    final bgColor = filled
        ? (fillColor ?? tokens.bgSurface)
        : (active ? tokens.navIndicator : Colors.transparent);
    final borderColor = active
        ? resolvedAccent.withValues(alpha: 0.45)
        : (filled
            ? (isLight ? tokens.borderHairline : tokens.borderTopHighlight)
            : Colors.transparent);
    final fgColor = !enabled
        ? tokens.fgMuted.withValues(alpha: 0.5)
        : (active ? resolvedAccent : (iconColor ?? tokens.fgPrimary));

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
            hoverColor: tokens.bgSurfaceHover,
            splashColor: tokens.bgSurfaceHover,
            highlightColor: tokens.bgSurfaceHover,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Center(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    AnimatedContainer(
                      duration: AnywhereMotion.resolve(
                        context,
                        AnywhereMotion.press,
                      ),
                      curve: AnywhereMotion.enterCurve,
                      width: visualSize,
                      height: visualSize,
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: radius,
                        border: borderColor != Colors.transparent
                            ? Border.all(color: borderColor, width: 1)
                            : null,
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
    final isLight = Theme.of(context).brightness == Brightness.light;
    final animDuration = AnywhereMotion.resolve(
      context,
      const Duration(milliseconds: 140),
    );

    final trackColor = isLight ? tokens.bgSurfaceRaised : tokens.bgSurface;
    final thumbColor = isLight ? tokens.bgSurface : tokens.bgSurfaceRaised;

    return Container(
      constraints: const BoxConstraints(minHeight: 54),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: tokens.borderHairline, width: 1),
      ),
      padding: const EdgeInsets.all(3.5),
      child: Row(
        children: segments.map((seg) {
          final isSelected = seg.value == selected;
          final fg = isSelected ? tokens.fgPrimary : tokens.fgSecondary;

          return Expanded(
            flex: seg.flex,
            child: Semantics(
              button: true,
              selected: isSelected,
              label: seg.semanticsLabel ?? seg.label,
              child: Material(
                key: seg.key,
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(9.5),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onChanged(seg.value),
                  borderRadius: BorderRadius.circular(9.5),
                  child: AnimatedContainer(
                    duration: animDuration,
                    curve: Curves.easeOutCubic,
                    constraints: const BoxConstraints(minHeight: 48),
                    decoration: BoxDecoration(
                      color: isSelected ? thumbColor : Colors.transparent,
                      borderRadius: BorderRadius.circular(9.5),
                      border: isSelected
                          ? Border.all(
                              color: isLight
                                  ? tokens.borderHairline
                                  : tokens.borderTopHighlight,
                              width: 1,
                            )
                          : null,
                      boxShadow: isSelected
                          ? <BoxShadow>[
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isLight ? 0.06 : 0.22,
                                ),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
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
                                            ? tokens.signalDone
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
                                        fontSize: 11.5,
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
                                            ? tokens.signalDone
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

/// Quiet Title-Case section header (`13sp w500 fgMuted`).
class InstrumentSectionHeader extends StatelessWidget {
  const InstrumentSectionHeader(
    this.label, {
    super.key,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(4, 18, 4, 8),
  });

  final String label;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Padding(
      padding: padding,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: AnywhereTypography.sectionKicker(tokens),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Anodized micro-gradient rounded-square (`28x28dp`, `radius: 8dp`) icon badge
/// with crisp inner specular highlight for Settings rows.
class SettingsBadgeIcon extends StatelessWidget {
  const SettingsBadgeIcon({
    super.key,
    required this.color,
    required this.icon,
    this.iconColor = Colors.white,
    this.size = 28,
    this.iconSize = 15,
  });

  final Color color;
  final IconData icon;
  final Color iconColor;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final topColor = Color.lerp(color, Colors.white, 0.14)!;
    final bottomColor = Color.lerp(color, Colors.black, 0.14)!;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[topColor, bottomColor],
          ),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.20),
            width: 0.75,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: color.withValues(alpha: 0.24),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Center(
          child: Icon(icon, size: iconSize, color: iconColor),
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
      constraints: const BoxConstraints(minHeight: 50),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                    style: AnywhereTypography.cardPrimary(tokens).copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: labelColor ?? tokens.fgPrimary,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AnywhereTypography.microMeta(tokens),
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
                        fontSize: 14,
                        color: tokens.fgMuted,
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
                fontFamily: AnywhereTypography.uiFontFamily,
                fontFamilyFallback: AnywhereTypography.uiFontFallback,
                fontSize: 11.5,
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
      label: 'Exit demo',
      child: Tooltip(
        message: 'Exit demo',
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
                    color: tokens.signalDone.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: tokens.signalDone.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        'Demo',
                        style: AnywhereTypography.microMeta(tokens).copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: tokens.signalDone,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        LucideIcons300.x,
                        size: 13,
                        color: tokens.signalDone,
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
  });

  final IconData icon;
  final String title;
  final String? body;
  final Color accentColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: isLight ? 0.08 : 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: ExcludeSemantics(
              child: Icon(icon, size: 16, color: accentColor),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  style: AnywhereTypography.cardPrimary(
                    tokens,
                  ).copyWith(fontSize: 13.5, color: tokens.fgPrimary),
                ),
                if (body != null && body!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(
                    body!,
                    style: AnywhereTypography.microMeta(
                      tokens,
                    ).copyWith(color: tokens.fgSecondary, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Builds flat matte input decoration using semantic theme tokens.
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
  final idleBorder = OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: tokens.borderHairline, width: 1),
  );
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    helperText: helperText,
    labelStyle: AnywhereTypography.cardSecondary(tokens),
    hintStyle: AnywhereTypography.microMeta(tokens),
    helperStyle: AnywhereTypography.microMeta(tokens),
    filled: true,
    fillColor: fillColor ?? tokens.bgSurfaceRaised,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    contentPadding: EdgeInsets.symmetric(
      horizontal: capsule ? 16 : 12,
      vertical: 13,
    ),
    border: idleBorder,
    enabledBorder: idleBorder,
    focusedBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: tokens.signalDone, width: 1.25),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: tokens.signalDanger, width: 1),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: tokens.signalDanger, width: 1.25),
    ),
  );
}

/// Jewel-toned primary accent button style preserving WCAG AA contrast in all presets.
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
    foregroundColor: Colors.white,
    disabledBackgroundColor: tokens.bgSurfaceRaised,
    disabledForegroundColor: tokens.fgMuted,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: AnywhereTypography.cardPrimary(tokens).copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
    ),
  );
}

/// Tactile secondary button style with raised fill and crisp `1px` border.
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
    backgroundColor: tokens.bgSurfaceRaised,
    foregroundColor: foreground ?? tokens.fgPrimary,
    side: BorderSide(
      color: borderColor ?? tokens.borderTopHighlight,
      width: 1,
    ),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: AnywhereTypography.cardPrimary(tokens).copyWith(
      fontSize: 13.5,
      fontWeight: FontWeight.w500,
    ),
  );
}

/// Danger button style preserving WCAG AA contrast in all presets.
ButtonStyle instrumentDangerButtonStyle(
  BuildContext context, {
  Size minimumSize = const Size(48, 48),
}) {
  final tokens = AnywhereTokens.of(context);
  return FilledButton.styleFrom(
    minimumSize: minimumSize,
    elevation: 0,
    backgroundColor: tokens.signalDanger,
    foregroundColor: Colors.white,
    disabledBackgroundColor: tokens.bgSurfaceRaised,
    disabledForegroundColor: tokens.fgMuted,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: AnywhereTypography.cardPrimary(tokens).copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
    ),
  );
}

/// Shared modal dialog shape with `1px` top-highlight border and `18dp` radius.
RoundedRectangleBorder instrumentDialogShape(AnywhereTokens tokens) {
  return RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(18),
    side: BorderSide(color: tokens.borderTopHighlight),
  );
}
