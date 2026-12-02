import 'dart:ui';

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/anywhere_theme.dart';

/// Shared responsive horizontal gutter matching compact (<720dp) vs expanded (>=720dp) layout classes.
double instrumentGutter(BuildContext context) {
  return MediaQuery.sizeOf(context).width >= 720 ? 20 : 16;
}

/// Shared frosted modal bottom sheet frame respecting safe areas, keyboard insets,
/// and reduced-motion preferences.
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
    this.frosted = false,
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
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final padding = MediaQuery.paddingOf(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final gutter = instrumentGutter(context);

    final surfaceColor = frosted ? tokens.bgGlass : tokens.bgSurface;
    final sheetBody = Container(
      constraints: BoxConstraints(
        maxHeight: (screenHeight * maxHeightFactor).clamp(320.0, screenHeight),
      ),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        border: Border.all(
          color: frosted ? tokens.borderTopHighlight : tokens.borderHairline,
        ),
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
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, 8, gutter - 8, 8),
            child: Row(
              children: <Widget>[
                if (leadingIcon != null) ...<Widget>[
                  ExcludeSemantics(
                    child: Icon(
                      leadingIcon,
                      size: 18,
                      color: tokens.fgSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        title,
                        style: AnywhereTypography.cardPrimary(tokens),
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
          if (bottomBar != null) ...<Widget>[
            Divider(height: 1, color: tokens.borderHairline),
            bottomBar!,
          ],
          SizedBox(height: viewInsets.bottom > 0 ? viewInsets.bottom : padding.bottom),
        ],
      ),
    );

    if (frosted && !disableAnim) {
      return ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: sheetBody,
        ),
      );
    }
    return sheetBody;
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

/// Inset grouped card with 12dp/16dp radius and hairline border.
class InstrumentCard extends StatelessWidget {
  const InstrumentCard({
    super.key,
    required this.child,
    this.padding,
    this.color,
    this.borderColor,
    this.radius = 12,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final Color? borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Material(
      color: color ?? tokens.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: borderColor ?? tokens.borderHairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: padding != null ? Padding(padding: padding!, child: child) : child,
    );
  }
}

/// Capsule status / metadata pill with tabular numbers and optional Lucide icon.
class InstrumentBadge extends StatelessWidget {
  const InstrumentBadge({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    this.borderColor,
    this.icon,
  });

  final String label;
  final Color foreground;
  final Color background;
  final Color? borderColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: borderColor ?? foreground.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            ExcludeSemantics(child: Icon(icon, size: 12, color: foreground)),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: AnywhereTypography.uiFontFamily,
              fontFamilyFallback: AnywhereTypography.uiFontFallback,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: foreground,
              fontFeatures: AnywhereTypography.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

/// Solid 7dp semantic status indicator dot.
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
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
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

/// Builds consistent input decoration using semantic theme tokens.
InputDecoration instrumentInputDecoration(
  AnywhereTokens tokens, {
  String? labelText,
  String? hintText,
  String? helperText,
  Widget? prefixIcon,
  Widget? suffixIcon,
}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(color: tokens.borderHairline),
  );
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    helperText: helperText,
    labelStyle: AnywhereTypography.cardSecondary(tokens),
    hintStyle: AnywhereTypography.microMeta(tokens),
    helperStyle: AnywhereTypography.microMeta(tokens),
    filled: true,
    fillColor: tokens.bgSurfaceRaised,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    border: border,
    enabledBorder: border,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: tokens.signalDone, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: tokens.signalDanger),
    ),
  );
}

/// Full-height callout banner for warnings, errors, or confirmations.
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
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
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
                  const SizedBox(height: 4),
                  Text(
                    body!,
                    style: AnywhereTypography.microMeta(
                      tokens,
                    ).copyWith(color: tokens.fgSecondary),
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
