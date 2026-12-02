import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/anywhere_theme.dart';

/// Shared responsive horizontal gutter matching compact (<720dp) vs expanded (>=720dp) layout classes.
double instrumentGutter(BuildContext context) {
  return MediaQuery.sizeOf(context).width >= 720 ? 20 : 16;
}

/// Flat matte canvas backdrop adapting cleanly across all theme presets.
class InstrumentMicaBackdrop extends StatelessWidget {
  const InstrumentMicaBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return ColoredBox(color: tokens.bgCanvas, child: child);
  }
}

/// Minimal quiet vertical accent bar (`3x16dp`) without glow or shadow.
class InstrumentAccentPill extends StatelessWidget {
  const InstrumentAccentPill({
    super.key,
    this.color,
    this.width = 3,
    this.height = 16,
  });

  final Color? color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return ExcludeSemantics(
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: color ?? tokens.signalDone,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}

/// Solid rounded-square (`28x28dp`, `radius: 7dp`) icon badge for Settings rows.
class SettingsBadgeIcon extends StatelessWidget {
  const SettingsBadgeIcon({
    super.key,
    required this.color,
    required this.icon,
    this.iconColor = Colors.white,
    this.size = 28,
    this.iconSize = 16,
  });

  final Color color;
  final IconData icon;
  final Color iconColor;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Center(
          child: Icon(icon, size: iconSize, color: iconColor),
        ),
      ),
    );
  }
}

/// Flat matte grouped card (`radius: 14dp`, `1px` hairline) separating rows with inset hairlines.
class HerdrGroupedListCard extends StatelessWidget {
  const HerdrGroupedListCard({
    super.key,
    required this.children,
    this.dividerIndent = 54,
    this.color,
    this.borderColor,
  });

  final List<Widget> children;
  final double dividerIndent;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Material(
      color: color ?? tokens.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor ?? tokens.borderHairline, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < children.length; i++) ...<Widget>[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: dividerIndent,
                color: tokens.borderHairline,
              ),
            children[i],
          ],
        ],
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

/// Matte modal bottom sheet frame respecting safe areas and keyboard insets,
/// with zero blur filter, zero specular gradient, and zero drop shadow.
class InstrumentSheetFrame extends StatelessWidget {
  const InstrumentSheetFrame({
    super.key,
    this.title,
    this.subtitle,
    this.leadingIcon,
    this.actions = const <Widget>[],
    required this.child,
    this.bottomBar,
    this.maxHeightFactor = 0.9,
  });

  final String? title;
  final String? subtitle;
  final IconData? leadingIcon;
  final List<Widget> actions;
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
    const sheetRadius = BorderRadius.vertical(top: Radius.circular(20));
    final hasHeader = title != null && title!.isNotEmpty;

    return ClipRRect(
      borderRadius: sheetRadius,
      child: Container(
        constraints: BoxConstraints(
          maxHeight:
              (screenHeight * maxHeightFactor).clamp(320.0, screenHeight),
        ),
        decoration: BoxDecoration(
          color: tokens.bgSidebar,
          borderRadius: sheetRadius,
          border: Border(
            top: BorderSide(color: tokens.borderHairline, width: 1),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: tokens.fgMuted.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            if (hasHeader) ...<Widget>[
              Padding(
                padding: EdgeInsets.fromLTRB(gutter, 8, gutter - 8, 8),
                child: Row(
                  children: <Widget>[
                    if (leadingIcon != null) ...<Widget>[
                      ExcludeSemantics(
                        child: Icon(
                          leadingIcon,
                          size: 18,
                          color: tokens.signalDone,
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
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
                    InstrumentIconButton(
                      icon: LucideIcons300.x,
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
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
              height:
                  viewInsets.bottom > 0 ? viewInsets.bottom : padding.bottom,
            ),
          ],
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
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final animDuration = disableAnim
        ? Duration.zero
        : const Duration(milliseconds: 140);

    final trackColor = isLight ? tokens.bgSurfaceRaised : tokens.bgSurface;
    final thumbColor = isLight ? tokens.bgSurface : tokens.bgSurfaceRaised;

    return Container(
      constraints: const BoxConstraints(minHeight: 54),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderHairline, width: 1),
      ),
      padding: const EdgeInsets.all(3),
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
                borderRadius: BorderRadius.circular(8),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onChanged(seg.value),
                  borderRadius: BorderRadius.circular(8),
                  child: AnimatedContainer(
                    duration: animDuration,
                    curve: Curves.easeOutCubic,
                    constraints: const BoxConstraints(minHeight: 48),
                    decoration: BoxDecoration(
                      color: isSelected ? thumbColor : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: isSelected
                          ? Border.all(color: tokens.borderHairline, width: 1)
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

/// Icon button guaranteeing a `>=48x48dp` interactive hit area.
class InstrumentIconButton extends StatelessWidget {
  const InstrumentIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
    this.iconSize = 18,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      icon: Icon(
        icon,
        size: iconSize,
        color: onPressed == null
            ? tokens.fgMuted.withValues(alpha: 0.45)
            : (color ?? tokens.fgSecondary),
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

/// Title-Case section header alias kept for existing section call sites.
class InstrumentSectionKicker extends InstrumentSectionHeader {
  const InstrumentSectionKicker(
    super.label, {
    super.key,
    super.trailing,
    super.padding = const EdgeInsets.fromLTRB(4, 16, 4, 8),
  });
}

/// Flat matte surface card (`radius: 14dp`, `1px` hairline) with zero shadow or specular sheen.
class InstrumentCard extends StatelessWidget {
  const InstrumentCard({
    super.key,
    required this.child,
    this.padding,
    this.color,
    this.borderColor,
    this.radius = 14,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final Color? borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final inner =
        padding != null ? Padding(padding: padding!, child: child) : child;

    return Material(
      color: color ?? tokens.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: borderColor ?? tokens.borderHairline, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: inner,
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

/// Crisp solid semantic status dot without glow.
class InstrumentStatusDot extends StatelessWidget {
  const InstrumentStatusDot({
    super.key,
    required this.color,
    this.size = 8,
  });

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// Maps agent/terminal status strings into semantic design tokens.
Color statusColorFor(String? status, AnywhereTokens tokens) {
  return switch (status) {
    'blocked' || 'error' => tokens.signalNeedsYou,
    'done' => tokens.signalDone,
    'working' => tokens.signalWorking,
    _ => tokens.fgMuted,
  };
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

/// Flat matte primary accent button style preserving high contrast in all presets.
ButtonStyle instrumentPrimaryButtonStyle(
  BuildContext context, {
  Color? accent,
  Size minimumSize = const Size(48, 48),
}) {
  final tokens = AnywhereTokens.of(context);
  final scheme = Theme.of(context).colorScheme;
  final bg = accent ?? tokens.signalDone;
  return FilledButton.styleFrom(
    minimumSize: minimumSize,
    elevation: 0,
    backgroundColor: bg,
    foregroundColor: scheme.onPrimary,
    disabledBackgroundColor: tokens.bgSurfaceRaised,
    disabledForegroundColor: tokens.fgMuted,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    textStyle: AnywhereTypography.cardPrimary(tokens).copyWith(fontSize: 13.5),
  );
}

/// Flat matte secondary button style with raised fill and `1px` hairline border.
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
    side: BorderSide(color: borderColor ?? tokens.borderHairline, width: 1),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    textStyle: AnywhereTypography.cardPrimary(tokens).copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w500,
    ),
  );
}

/// Flat matte danger button style preserving WCAG AA contrast in all presets.
ButtonStyle instrumentDangerButtonStyle(
  BuildContext context, {
  Size minimumSize = const Size(48, 48),
}) {
  final tokens = AnywhereTokens.of(context);
  final scheme = Theme.of(context).colorScheme;
  return FilledButton.styleFrom(
    minimumSize: minimumSize,
    elevation: 0,
    backgroundColor: tokens.signalDanger,
    foregroundColor: scheme.onError,
    disabledBackgroundColor: tokens.bgSurfaceRaised,
    disabledForegroundColor: tokens.fgMuted,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    textStyle: AnywhereTypography.cardPrimary(tokens).copyWith(fontSize: 13.5),
  );
}

/// Shared flat matte modal dialog shape with `1px` hairline border and `14dp` radius.
RoundedRectangleBorder instrumentDialogShape(AnywhereTokens tokens) {
  return RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
    side: BorderSide(color: tokens.borderHairline),
  );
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

/// Splits a simple shell command string into argv tokens respecting quotes.
List<String> splitCommandArgv(String input) {
  final result = <String>[];
  final buffer = StringBuffer();
  String? quote;
  var escaping = false;
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    if (escaping) {
      buffer.write(ch);
      escaping = false;
      continue;
    }
    if (ch == r'\' && quote != "'") {
      escaping = true;
      continue;
    }
    if (quote != null) {
      if (ch == quote) {
        quote = null;
      } else {
        buffer.write(ch);
      }
      continue;
    }
    if (ch == '"' || ch == "'") {
      quote = ch;
      continue;
    }
    if (ch.trim().isEmpty) {
      if (buffer.isNotEmpty) {
        result.add(buffer.toString());
        buffer.clear();
      }
      continue;
    }
    buffer.write(ch);
  }
  if (buffer.isNotEmpty) {
    result.add(buffer.toString());
  }
  return result;
}
