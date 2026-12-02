import 'package:material_ui/material_ui.dart';

import '../theme/anywhere_theme.dart';

/// Flat matte container with a foreground 1px hairline (or accent) border so
/// child surfaces and ink ripples never overpaint card outlines.
///
/// Pass either [child] for a single-body card or [children] (via default or
/// [HerdrGroupCard.list]) for a grouped list separated by inset hairlines.
class HerdrGroupCard extends StatelessWidget {
  const HerdrGroupCard({
    super.key,
    this.child,
    this.children,
    this.padding,
    this.dividerIndent = 54,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.borderColor,
    this.borderWidth = 1.0,
    this.backgroundColor,
  }) : assert(
         (child != null) ^ (children != null),
         'Provide exactly one of child or children',
       );

  const HerdrGroupCard.list({
    super.key,
    required List<Widget> this.children,
    this.dividerIndent = 54,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.borderColor,
    this.borderWidth = 1.0,
    this.backgroundColor,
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

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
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
                color: tokens.borderHairline,
              ),
            items[i],
          ],
        ],
      );
    } else {
      content =
          padding != null ? Padding(padding: padding!, child: child!) : child!;
    }

    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(
          color: borderColor ?? tokens.borderHairline,
          width: borderWidth,
        ),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Material(
          color: backgroundColor ?? tokens.bgSurface,
          child: content,
        ),
      ),
    );
  }
}

/// Flat matte rounded pill container with a 1px hairline border and no blur filter.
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
    final isLight = Theme.of(context).brightness == Brightness.light;
    final body =
        padding != null ? Padding(padding: padding!, child: child) : child;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor ?? tokens.bgSurface,
        borderRadius: borderRadius,
        border: Border.all(
          color: borderColor ?? tokens.borderHairline,
          width: 1,
        ),
        boxShadow: elevated
            ? <BoxShadow>[
                BoxShadow(
                  color: (isLight ? tokens.fgPrimary : Colors.black)
                      .withValues(alpha: isLight ? 0.08 : 0.28),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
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
