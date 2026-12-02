import 'dart:ui';

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/anywhere_theme.dart';

/// Shared responsive horizontal gutter matching compact (<720dp) vs expanded (>=720dp) layout classes.
double instrumentGutter(BuildContext context) {
  return MediaQuery.sizeOf(context).width >= 720 ? 20 : 16;
}

/// Subtle Fluent 2 Mica top-edge ambient luminous backdrop adapting across all four themes.
class InstrumentMicaBackdrop extends StatelessWidget {
  const InstrumentMicaBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        RepaintBoundary(
          child: IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ColoredBox(color: tokens.bgCanvas),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 240,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        stops: const <double>[0.0, 0.45, 1.0],
                        colors: <Color>[
                          tokens.signalDone.withValues(
                            alpha: isLight ? 0.06 : 0.09,
                          ),
                          (isLight ? tokens.bgSurface : tokens.bgSurfaceRaised)
                              .withValues(alpha: isLight ? 0.45 : 0.24),
                          tokens.bgCanvas.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Fluent 2 short rounded vertical accent pill for active selections and callouts.
class InstrumentAccentPill extends StatelessWidget {
  const InstrumentAccentPill({
    super.key,
    this.color,
    this.width = 3,
    this.height = 18,
  });

  final Color? color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color ?? tokens.signalDone,
        borderRadius: BorderRadius.circular(999),
      ),
    );
  }
}

/// Shared Fluent 2 Acrylic modal bottom sheet frame respecting safe areas,
/// keyboard insets, light/dark elevation, and reduced-motion preferences.
class InstrumentSheetFrame extends StatelessWidget {
  const InstrumentSheetFrame({
    super.key,
    required this.title,
    this.subtitle,
    this.leadingIcon,
    this.actions = const <Widget>[],
    required this.child,
    this.bottomBar,
    this.maxHeightFactor = 0.9,
    this.frosted = true,
  });

  final String title;
  final String? subtitle;
  final IconData? leadingIcon;
  final List<Widget> actions;
  final Widget child;
  final Widget? bottomBar;
  final double maxHeightFactor;
  final bool frosted;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final padding = MediaQuery.paddingOf(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final gutter = instrumentGutter(context);
    final useAcrylic = frosted && !disableAnim;
    const sheetRadius = BorderRadius.vertical(top: Radius.circular(20));

    final surfaceColor = useAcrylic ? tokens.bgGlass : tokens.bgSurface;
    final handleColor = tokens.fgMuted.withValues(alpha: isLight ? 0.34 : 0.44);
    final shadowTint = isLight ? tokens.fgPrimary : tokens.bgCanvas;

    final sheetBorderColor = isLight
        ? tokens.borderHairline
        : (useAcrylic ? tokens.borderTopHighlight : tokens.borderHairline);

    final sheetBody = Container(
      constraints: BoxConstraints(
        maxHeight: (screenHeight * maxHeightFactor).clamp(320.0, screenHeight),
      ),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: sheetRadius,
        border: Border.all(color: sheetBorderColor, width: 1),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: sheetRadius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const <double>[0.0, 0.14, 1.0],
            colors: <Color>[
              tokens.borderTopHighlight.withValues(alpha: isLight ? 0.45 : 0.12),
              Colors.transparent,
              Colors.transparent,
            ],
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
              color: handleColor,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, 8, gutter - 8, 10),
            child: Row(
              children: <Widget>[
                if (leadingIcon != null) ...<Widget>[
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: tokens.bgSurfaceRaised.withValues(
                        alpha: isLight ? 0.85 : 0.9,
                      ),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: tokens.borderHairline),
                    ),
                    child: Center(
                      child: ExcludeSemantics(
                        child: Icon(
                          leadingIcon,
                          size: 16,
                          color: tokens.signalDone,
                        ),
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
                      Text(
                        title,
                        style: AnywhereTypography.cardPrimary(
                          tokens,
                        ).copyWith(fontSize: 15.5, letterSpacing: -0.15),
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
          Flexible(child: child),
          if (bottomBar != null)
            DecoratedBox(
              decoration: BoxDecoration(
                color: (useAcrylic ? tokens.bgGlass : tokens.bgSurfaceRaised)
                    .withValues(alpha: isLight ? 0.94 : 0.90),
                border: Border(
                  top: BorderSide(
                    color: isLight
                        ? tokens.borderHairline
                        : tokens.borderTopHighlight,
                    width: 1,
                  ),
                ),
              ),
              child: bottomBar!,
            ),
          SizedBox(
            height: viewInsets.bottom > 0 ? viewInsets.bottom : padding.bottom,
          ),
        ],
        ),
      ),
    );

    final content = useAcrylic
        ? RepaintBoundary(
            child: ClipRRect(
              borderRadius: sheetRadius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: sheetBody,
              ),
            ),
          )
        : ClipRRect(borderRadius: sheetRadius, child: sheetBody);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: sheetRadius,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: shadowTint.withValues(alpha: isLight ? 0.10 : 0.52),
            blurRadius: 28,
            offset: const Offset(0, -6),
          ),
          BoxShadow(
            color: shadowTint.withValues(alpha: isLight ? 0.05 : 0.30),
            blurRadius: 6,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: content,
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

/// Bespoke Fluent 2 segmented control with a recessed track, raised animated pill thumb,
/// subtle top specular rim, and centered bottom accent indicator.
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
        : const Duration(milliseconds: 180);

    final trackColor = isLight
        ? tokens.bgSurfaceRaised
        : tokens.bgCanvas.withValues(alpha: 0.78);
    final thumbColor = isLight ? tokens.bgSurface : tokens.bgSurfaceRaised;
    final thumbBorder = isLight
        ? tokens.borderHairline
        : tokens.borderTopHighlight;
    final shadowTint = isLight ? tokens.fgPrimary : tokens.bgCanvas;

    return Container(
      constraints: const BoxConstraints(minHeight: 54),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderHairline),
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
                borderRadius: BorderRadius.circular(9),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onChanged(seg.value),
                  borderRadius: BorderRadius.circular(9),
                  child: AnimatedContainer(
                    duration: animDuration,
                    curve: Curves.easeOutCubic,
                    constraints: const BoxConstraints(minHeight: 48),
                    decoration: BoxDecoration(
                      color: isSelected ? thumbColor : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      border: isSelected
                          ? Border.all(color: thumbBorder)
                          : Border.all(color: Colors.transparent),
                      boxShadow: isSelected
                          ? <BoxShadow>[
                              BoxShadow(
                                color: shadowTint.withValues(
                                  alpha: isLight ? 0.08 : 0.35,
                                ),
                                blurRadius: 6,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        Padding(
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
                        Positioned(
                          bottom: 2,
                          child: AnimatedContainer(
                            duration: animDuration,
                            curve: Curves.easeOutCubic,
                            width: isSelected ? 18 : 0,
                            height: 2.5,
                            decoration: BoxDecoration(
                              color: tokens.signalDone,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      ],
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

/// Icon button guaranteeing a >=48x48dp interactive hit area.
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

/// Uppercase Swiss section kicker header.
class InstrumentSectionKicker extends StatelessWidget {
  const InstrumentSectionKicker(
    this.label, {
    super.key,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(0, 16, 0, 8),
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
              label.toUpperCase(),
              style: AnywhereTypography.sectionKicker(tokens),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Fluent 2 layered inset card with 16dp default radius, hairline rim, subtle top
/// specular highlight sheen, and gentle theme-aware ambient shadow.
class InstrumentCard extends StatelessWidget {
  const InstrumentCard({
    super.key,
    required this.child,
    this.padding,
    this.color,
    this.borderColor,
    this.radius = 16,
    this.elevated = true,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final shadowTint = isLight ? tokens.fgPrimary : tokens.bgCanvas;
    final borderRadius = BorderRadius.circular(radius);

    final inner = padding != null ? Padding(padding: padding!, child: child) : child;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: elevated
            ? <BoxShadow>[
                BoxShadow(
                  color: shadowTint.withValues(alpha: isLight ? 0.055 : 0.30),
                  blurRadius: isLight ? 12 : 10,
                  offset: Offset(0, isLight ? 3 : 2),
                ),
                if (isLight)
                  BoxShadow(
                    color: shadowTint.withValues(alpha: 0.03),
                    blurRadius: 2,
                    offset: const Offset(0, 1),
                  ),
              ]
            : null,
      ),
      child: Material(
        color: color ?? tokens.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: borderRadius,
          side: BorderSide(color: borderColor ?? tokens.borderHairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const <double>[0.0, 0.04, 1.0],
              colors: <Color>[
                tokens.borderTopHighlight.withValues(
                  alpha: isLight ? 0.85 : 0.32,
                ),
                tokens.borderTopHighlight.withValues(alpha: 0.0),
                tokens.borderTopHighlight.withValues(alpha: 0.0),
              ],
            ),
          ),
          child: inner,
        ),
      ),
    );
  }
}

/// Capsule status / metadata pill with tabular numbers, single-line nowrap discipline,
/// and optional Lucide icon or semantic dot.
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
        border: Border.all(
          color: borderColor ?? foreground.withValues(alpha: 0.26),
        ),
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

/// Solid semantic status indicator dot with optional subtle halo.
class InstrumentStatusDot extends StatelessWidget {
  const InstrumentStatusDot({
    super.key,
    required this.color,
    this.size = 8,
    this.glow = false,
  });

  final Color color;
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: glow
            ? <BoxShadow>[
                BoxShadow(
                  color: color.withValues(alpha: 0.42),
                  blurRadius: 6,
                  spreadRadius: 1,
                ),
              ]
            : null,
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

/// Builds consistent Fluent 2 recessed input decoration using semantic theme tokens.
InputDecoration instrumentInputDecoration(
  AnywhereTokens tokens, {
  String? labelText,
  String? hintText,
  String? helperText,
  Widget? prefixIcon,
  Widget? suffixIcon,
  bool capsule = false,
}) {
  final radius = BorderRadius.circular(capsule ? 999 : 10);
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
    fillColor: tokens.bgSurfaceRaised.withValues(alpha: 0.85),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    contentPadding: EdgeInsets.symmetric(
      horizontal: capsule ? 16 : 12,
      vertical: 14,
    ),
    border: idleBorder,
    enabledBorder: idleBorder,
    focusedBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: tokens.signalDone, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: tokens.signalDanger, width: 1),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: tokens.signalDanger, width: 1.5),
    ),
  );
}

/// Calibrated Fluent 2 primary accent button style with hairline highlight rim
/// and verified high-contrast foreground across dark and light presets.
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
    side: BorderSide(
      color: tokens.borderTopHighlight.withValues(alpha: 0.55),
      width: 1,
    ),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    textStyle: AnywhereTypography.cardPrimary(tokens).copyWith(fontSize: 13.5),
  );
}

/// Calibrated Fluent 2 secondary control button style with subtle raised fill and hairline rim.
ButtonStyle instrumentSecondaryButtonStyle(
  BuildContext context, {
  Color? foreground,
  Color? borderColor,
  Size minimumSize = const Size(48, 48),
}) {
  final tokens = AnywhereTokens.of(context);
  return OutlinedButton.styleFrom(
    minimumSize: minimumSize,
    backgroundColor: tokens.bgSurfaceRaised.withValues(alpha: 0.65),
    foregroundColor: foreground ?? tokens.fgPrimary,
    side: BorderSide(color: borderColor ?? tokens.borderHairline, width: 1),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    textStyle: AnywhereTypography.cardPrimary(tokens).copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w500,
    ),
  );
}

/// Calibrated Fluent 2 danger button style preserving WCAG AA contrast in all themes.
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

/// Shared Fluent 2 modal dialog shape with crisp hairline border and 16dp radius.
RoundedRectangleBorder instrumentDialogShape(AnywhereTokens tokens) {
  return RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
    side: BorderSide(color: tokens.borderHairline),
  );
}

/// Fluent 2 left-accented callout banner for warnings, errors, or confirmations.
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
      padding: const EdgeInsets.fromLTRB(10, 11, 12, 11),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: isLight ? 0.08 : 0.11),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.30)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              width: 3.5,
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: 10),
            Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.only(top: 1),
                child: ExcludeSemantics(
                  child: Icon(icon, size: 16, color: accentColor),
                ),
              ),
            ),
            const SizedBox(width: 9),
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
                    const SizedBox(height: 4),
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
              Center(child: trailing!),
            ],
          ],
        ),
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
