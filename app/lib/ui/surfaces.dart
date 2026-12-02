import 'package:material_ui/material_ui.dart';

import '../theme/anywhere_theme.dart';

/// Tactile layered card container with top-lit surface depth, foreground 1px
/// hairline (or semantic) border, optional warm urgent tint, and crisp elevation
/// shadow (zero `BackdropFilter` overhead).
///
/// Pass either [child] for a single-body card or [children] (via default or
/// [HerdrGroupCard.list]) for a grouped list separated by inset hairlines.
class HerdrGroupCard extends StatelessWidget {
  const HerdrGroupCard({
    super.key,
    this.child,
    this.children,
    this.padding,
    this.dividerIndent = 56,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.borderColor,
    this.borderWidth = 1.0,
    this.backgroundColor,
    this.urgent = false,
    this.elevated = true,
  }) : assert(
         (child != null) ^ (children != null),
         'Provide exactly one of child or children',
       );

  const HerdrGroupCard.list({
    super.key,
    required List<Widget> this.children,
    this.dividerIndent = 56,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.borderColor,
    this.borderWidth = 1.0,
    this.backgroundColor,
    this.urgent = false,
    this.elevated = true,
  })  : child = null,
        padding = null;

  final Widget? child;
  final List<Widget>? children;
  final EdgeInsetsGeometry? padding;
  final double dividerIndent;
  final BorderRadius borderRadius;
  final Color? borderColor;
  final double borderWidth;
  final Color? backgroundColor;
  final bool urgent;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = tokens.isLight;
    final Widget content;
    if (children != null) {
      final items = children!;
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: dividerIndent,
                color: urgent
                    ? tokens.signalNeedsYou.withValues(alpha: 0.16)
                    : tokens.borderHairline.withValues(
                        alpha: isLight ? 0.85 : 0.72,
                      ),
              ),
            items[i],
          ],
        ],
      );
    } else {
      content =
          padding != null ? Padding(padding: padding!, child: child!) : child!;
    }

    final resolvedBorder = borderColor ??
        (urgent
            ? tokens.signalNeedsYou.withValues(alpha: isLight ? 0.36 : 0.42)
            : tokens.borderHairline);

    final fillDecoration = backgroundColor != null
        ? BoxDecoration(color: backgroundColor, borderRadius: borderRadius)
        : BoxDecoration(
            gradient: urgent
                ? tokens.urgentSurfaceGradient()
                : tokens.surfaceGradient(),
            borderRadius: borderRadius,
          );

    // PhysicalModel (via Material elevation) adds crisp ceramic/obsidian depth
    // without introducing a background DecoratedBox ahead of the foreground border.
    final shadowColor = urgent
        ? tokens.signalNeedsYou.withValues(alpha: isLight ? 0.22 : 0.18)
        : (isLight
            ? const Color(0xFF0F172A).withValues(alpha: 0.16)
            : Colors.black.withValues(alpha: 0.48));

    return Material(
      color: Colors.transparent,
      elevation: elevated ? (isLight ? 1.5 : 2.5) : 0,
      shadowColor: shadowColor,
      borderRadius: borderRadius,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          border: Border.all(color: resolvedBorder, width: borderWidth),
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: Material(
            color: Colors.transparent,
            child: Ink(
              decoration: fillDecoration,
              child: Stack(
                children: <Widget>[
                  content,
                  if (!isLight && backgroundColor == null)
                    Positioned(
                      top: 0,
                      left: 12,
                      right: 12,
                      height: 1,
                      child: IgnorePointer(
                        child: ColoredBox(
                          color: urgent
                              ? tokens.signalNeedsYou.withValues(alpha: 0.22)
                              : Colors.white.withValues(alpha: 0.065),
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
  }
}

/// Tactile rounded pill container with subtle top-lit depth and zero blur filter.
class HerdrMattePill extends StatelessWidget {
  const HerdrMattePill({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.backgroundColor,
    this.borderColor,
    this.padding,
    this.elevated = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = tokens.isLight;
    final body =
        padding != null ? Padding(padding: padding!, child: child) : child;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        gradient: backgroundColor == null ? tokens.surfaceGradient() : null,
        borderRadius: borderRadius,
        border: Border.all(
          color: borderColor ??
              (isLight ? tokens.borderHairline : tokens.borderTopHighlight),
          width: 1,
        ),
        boxShadow: elevated
            ? <BoxShadow>[
                BoxShadow(
                  color: (isLight ? const Color(0xFF0F172A) : Colors.black)
                      .withValues(alpha: isLight ? 0.10 : 0.38),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: body,
      ),
    );
  }
}
